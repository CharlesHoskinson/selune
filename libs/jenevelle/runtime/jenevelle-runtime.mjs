// Single-Source Unified GPU Runtime for Jenevelle v6.0 (`JenevelleRuntime`).
// Integrates:
// - Authoritative MoonBit v6 bridge (production shaders, SHA-256 source-digest gate,
//   multi-stage texture unit budget validation, canonical 64-light 5,152-byte UBO ABI,
//   canonical inverse-square point falloff, shadow layer budget + CSM planner,
//   atomic single-crossing FrameEnvelope admission, RGBE HDR decode, strict adapter classifier)
// - Honest async backend selection (`createAsync`): retained hardware WebGPU device,
//   qualified WebGL2 fallback, or deterministic `static_checkpoint` with explicit `fallbackReason`
// - Generation-fenced context/device loss recovery with committed-asset replay
// - Live GPU object handle accounting with zero-leak `dispose()` (`total === 0`)
// - HiDPI devicePixelRatio backing store + dynamic resize across all FBO chains
// - 4x MSAA Linear RGBA16F HDR FBO + 4-level Restrained HDR Bloom + AgX/ACES/Neutral Tonemap + Post-Tonemap FXAA 3.11
// - GPU-Prefiltered 256px / 8-Mip High-Contrast Studio Room PMREM + Equirectangular HDR Input + L2 SH Diffuse Irradiance
// - Depth + View-Normal Prepass + Horizon-Based GTAO (bilateral denoised, applied to indirect light only)
// - Planar Floor Reflection (mirrored camera, roughness blur) + Deep Jet-Obsidian Zero-Edge Ground
// - Tight Auto-Fitted Shadow Frustum + Real PCSS Contact-Hardening Soft Shadows (8-tap blocker + 16-tap rotated Vogel PCF)
// - Screen-Space Transmission with Mipped Opaque Copy + KHR_materials_volume Beer-Lambert Attenuation
// - 3D Atmospheric Depth Haze with Split-Screen Support matching parallax sky curve
// - Premultiplied Luminance-Capped 3D Protocol Flow System (`JenevelleFlowSystem`)
// - Native MoonBit `v5_parallax` UBO + premultiplied linear shader interoperability
// - Integrated v6 subsystems: scene graph, raycaster, animation mixer, spatial audio,
//   geometry factories, shader node IR / slot hooks, pipeline cache, async compiler,
//   debug helpers, gizmo, live inspector, replay diagnostics, transactional asset loader,
//   and provenance receipt builder.

import {
  hexToLinearRgb,
  mat4FromTRS,
  mat4Identity,
  mat4Invert,
  mat4LookAt,
  mat4Multiply,
  mat4Ortho,
  mat4Perspective,
  normalMat3FromMat4,
  sha256HexSync,
} from "./math.mjs";
import {
  GlbAdmissionError,
  admitAndParseGlb,
  computeModelWorldMatrices,
  computeUvTransformMatrix3,
  disposeGlbModel,
  parseAndUploadGlb,
} from "./gltf-pbr.mjs";
import { createEquirectIbl, createStudioIbl } from "./ibl-pmrem.mjs";
import { PostFxPipeline } from "./postfx-bloom-agx.mjs";
import { JenevelleFlowSystem } from "./flow-system.mjs";
import {
  emitProductionShader,
  verifyShaderDigest,
  validateMultiStageUnits,
  packLights5152,
  canonicalPointFalloff,
  planShadowBudget,
  admitFrameEnvelope,
  classifyAdapter,
  getLightAbiConstants,
  decodeRgbeHdr,
  admitGlbAsset,
  decodeGlbPayload,
  loadPinnedShaderDigests,
  verifyAgainstPinnedManifest,
  validateAndLowerNodeIR,
} from "./moonbit-bridge.mjs";
import {
  JenevelleScene,
  JenevelleRaycaster,
  DynamicBVH,
  PointerEventDispatcher,
  RationalClock,
  WebGLStateCache,
  aabbIntersectsFrustum,
  createProjectionMatrix,
  cullSceneForView,
  extractFrustumPlanes,
  sortDrawList,
  transformAabbMat4,
} from "./scene-graph.mjs";
import {
  InstancedMesh,
  BatchedMesh,
  Line2Geometry,
  createPlaneGeometry,
  createBoxGeometry,
  createSphereGeometry,
  createCylinderGeometry,
  createConeGeometry,
  createTorusGeometry,
  createTubeGeometry,
  createEdgesGeometry,
  validateVertexLayout,
} from "./geometry.mjs";
import {
  AnimationClipSampler,
  AnimationMixer,
  SkinningRig,
  MorphTargetSet,
  PoseCoherenceState,
  JenevelleAudioManager,
  SpatialAudioEmitter,
  JenevelleAudioAnalyser,
  V4_CORE_MAX_JOINTS,
  V6_MAX_MORPH_TARGETS,
  createRefusal,
  JenevelleRefusalError,
} from "./animation-audio.mjs";
import {
  selectQualifiedBackend,
  classifyWebGPUAdapter,
  JenevelleWebGPUBackend,
  WebGPUComputeExecutor,
  WebGL2ComputeSubset,
  createCanonicalPbrWgslBundle,
  packCanonicalUniformBuffers,
} from "./webgpu-backend.mjs";
import {
  ShaderSourceGate,
  ShaderNodeGraph,
  SHADER_SLOT_HOOKS,
  PipelineVariantCache,
  AsyncShaderCompiler,
  detectScaffoldStub,
  verifyShaderSourceDigest,
  validateNodeGraph,
  lowerNodeGraphDual,
} from "./shader-node-ir.mjs";
import {
  DebugHelperOverlay,
  TransformGizmoController,
  LiveSceneInspector,
  ReplayDiagnosticsEngine,
  ProvenanceReceiptBuilder,
  LikeForLikeComparator,
  HELPER_ISOLATION_CONTRACT,
  REQUIRED_GPU_RESOURCE_KEYS,
} from "./devtools-helpers.mjs";
import {
  TransactionalAssetLoader,
  OfflineCspPolicyGuard,
  Ktx2BasisLoader,
  DracoOptionalDecoder,
  OpenExrScanlineDecoder,
  EXR_MAGIC,
} from "./asset-pipeline.mjs";

// Module-private authority tokens (never exported; prevents caller spoofing of prevalidated envelopes)
const ADMITTED_ENVELOPE_TOKEN = Symbol("jenevelle.admittedEnvelope");
const PREPACKED_LIGHTS_TOKEN = Symbol("jenevelle.prepackedLights");

const LIGHT_ABI_CONSTANTS = Object.freeze(getLightAbiConstants());
const MAX_LIGHTS = LIGHT_ABI_CONSTANTS.maxLights || 64;
const LIGHT_UBO_BYTE_LENGTH = LIGHT_ABI_CONSTANTS.totalBytes || 5152;
// Canonical v5_shader/abi.mbt UBO binding points
const FRAME_UBO_BINDING_POINT = 0;
const LIGHT_UBO_BINDING_POINT = 2; // Canonical abi.mbt:111 LightBuffer binding point
const SHADOW_MATRIX_UBO_BINDING_POINT = 3;
const MATERIAL_UBO_BINDING_POINT = 4;
const UV_TABLE_UBO_BINDING_POINT = 5;
const OBJECT_UBO_BINDING_POINT = 6;
const FRAME_UBO_BYTE_LENGTH = 224;
const SHADOW_MATRIX_UBO_BYTE_LENGTH = 1280;
const MATERIAL_UBO_BYTE_LENGTH = 256;
const UV_TABLE_UBO_BYTE_LENGTH = 672;
const OBJECT_UBO_BYTE_LENGTH = 336;
const ABSENT_SLOT_U32 = 0xffffffff;
const PRESENCE_INF_ATTEN = 0x4000;
const PRESENCE_HAS_TANGENTS = 0x8000;
// Vertex texture image units disjoint from fragment units 0..15
const SKIN_JOINT_TEX_UNIT = 16;
const MORPH_DELTA_TEX_UNIT = 17;
const PREV_SKIN_JOINT_TEX_UNIT = 18;
// Auxiliary floor / parallax binding points
const UNIT_LTC_MAT = 9;
const UNIT_LTC_AMP = 10;
const SHADOW_TEX_UNIT = 9;
const GTAO_TEX_UNIT = 10;
const FLOOR_REFLECTION_TEX_UNIT = 11;
const FLOOR_LTC_AMP_TEX_UNIT = 13;
const PARALLAX_FRAME_UBO_POINT = 0;
const PARALLAX_LAYER_UBO_POINT = 4; // Matches v5_shader MATERIAL_UBO_GLSL_BINDING_POINT
const MAX_SHADOW_LAYERS = 16;
const LTC_LUT_SIZE = 64;

const JENEVELLE_GEOMETRY_FACTORIES = Object.freeze({
  InstancedMesh,
  BatchedMesh,
  Line2Geometry,
  createPlaneGeometry,
  createBoxGeometry,
  createSphereGeometry,
  createCylinderGeometry,
  createConeGeometry,
  createTorusGeometry,
  createTubeGeometry,
  createEdgesGeometry,
  validateVertexLayout,
});

const JENEVELLE_V6_MODULES = Object.freeze({
  DynamicBVH,
  PointerEventDispatcher,
  RationalClock,
  WebGLStateCache,
  SkinningRig,
  MorphTargetSet,
  PoseCoherenceState,
  SpatialAudioEmitter,
  JenevelleAudioAnalyser,
  createRefusal,
  JenevelleRefusalError,
  WebGPUComputeExecutor,
  WebGL2ComputeSubset,
  createCanonicalPbrWgslBundle,
  packCanonicalUniformBuffers,
  ShaderNodeGraph,
  SHADER_SLOT_HOOKS,
  LikeForLikeComparator,
  HELPER_ISOLATION_CONTRACT,
  REQUIRED_GPU_RESOURCE_KEYS,
  OfflineCspPolicyGuard,
  Ktx2BasisLoader,
  DracoOptionalDecoder,
  OpenExrScanlineDecoder,
});

const ADMITTED_LIGHT_TYPES = new Set([
  "directional",
  "point",
  "spot",
  "ambient",
  "hemisphere",
  "rectarea",
  "rect_area",
]);

const DEFAULT_LIGHTS = Object.freeze([
  {
    type: "directional",
    direction: [-0.52, -0.76, -0.39],
    color: [1.0, 0.94, 0.85],
    intensity: 2.8,
    castShadow: true,
    csmEnabled: false,
    shadowRadius: 8.5,
  },
  {
    type: "directional",
    direction: [0.75, -0.38, 0.54],
    color: [0.35, 0.78, 1.0],
    intensity: 1.45,
    castShadow: false,
  },
  {
    type: "point",
    position: [-2.6, 2.2, 2.8],
    color: [1.0, 0.68, 0.38],
    intensity: 4.5,
    range: 14.0,
    castShadow: false,
  },
]);

// --- Shaders ---

// Studio auxiliary shaders (floor, GTAO, blur, depth haze, view-normal conversion,
// stable-ID target, selective bloom mask, and isolated debug helper lines).
// ALL 3D geometry shading (PBR, unlit, clearcoat, sheen, specular, transmission,
// shadow depth, depth-normal prepass, planar reflection, velocity, skinning, morphs,
// and GPU instancing) is compiled directly from MoonBit `v5_shader` emitted GLSL
// verified against the external pinned manifest (`generated/shader-digests.json`).

const FULLSCREEN_VS = `#version 300 es
precision highp float;
out vec2 v_uv;
void main() {
  vec2 corners[6] = vec2[6](
    vec2(0.0, 0.0), vec2(1.0, 0.0), vec2(0.0, 1.0),
    vec2(0.0, 1.0), vec2(1.0, 0.0), vec2(1.0, 1.0)
  );
  vec2 c = corners[gl_VertexID];
  gl_Position = vec4(c.x * 2.0 - 1.0, c.y * 2.0 - 1.0, 0.0, 1.0);
  v_uv = c;
}
`;

const PREPASS_FLOOR_VS = `#version 300 es
precision highp float;
layout(location = 0) in vec2 a_xz;

uniform mat4 u_viewProj;
uniform float u_floorY;
uniform float u_floorExtent;

void main() {
  vec2 xz = a_xz * u_floorExtent;
  vec4 wp = vec4(xz.x, u_floorY, xz.y, 1.0);
  gl_Position = u_viewProj * wp;
}
`;

const PREPASS_FLOOR_FS = `#version 300 es
precision highp float;
uniform float u_floorRoughness;
out vec4 fragColor;

void main() {
  // World-space +Y normal matching MoonBit DepthNormalPrepass encoding (n * 0.5 + 0.5, roughness)
  fragColor = vec4(0.5, 1.0, 0.5, clamp(u_floorRoughness, 0.045, 1.0));
}
`;

// Real Horizon-Based GTAO (6 opposing directions = 3 slices x 2 sides, 4 steps each)
// Consumes MoonBit DepthNormalPrepass world normals converted to view space via u_viewNormalMat.
const GTAO_FS = `#version 300 es
precision highp float;
uniform sampler2D u_depthTex;
uniform sampler2D u_normalTex;
uniform mat4 u_invProj;
uniform mat3 u_viewNormalMat;
uniform vec2 u_projScale;  // (0.5 * proj[0][0], 0.5 * proj[1][1])
uniform vec2 u_aoInvRes;
uniform float u_radius;
uniform float u_intensity;
uniform float u_bias;

in vec2 v_uv;
out vec4 fragColor;

const float PI = 3.14159265359;
const float HALF_PI = 1.57079632679;

float ignHash(vec2 p) {
  return fract(52.9829189 * fract(dot(p, vec2(0.06711056, 0.00583715))));
}

vec3 viewPosFromDepth(vec2 uv, float depth) {
  vec4 ndc = vec4(uv * 2.0 - 1.0, depth * 2.0 - 1.0, 1.0);
  vec4 vp = u_invProj * ndc;
  return vp.xyz / max(vp.w, 1e-6);
}

void main() {
  float centerDepth = texture(u_depthTex, v_uv).r;
  if (centerDepth >= 0.99999) {
    fragColor = vec4(1.0, 1.0, 1.0, 1.0);
    return;
  }

  vec4 nData = texture(u_normalTex, v_uv);
  vec3 P = viewPosFromDepth(v_uv, centerDepth);
  vec3 worldN = nData.xyz * 2.0 - 1.0;
  vec3 viewN = u_viewNormalMat * worldN;
  vec3 N = dot(viewN, viewN) > 1e-8 ? normalize(viewN) : vec3(0.0, 0.0, 1.0);
  vec3 V = normalize(-P);
  float linearZ = max(-P.z, 0.05);

  // Bias sample origin along surface normal to eliminate self-occlusion on flat/tilted planes.
  vec3 Pbiased = P + N * (u_bias * (0.22 + 0.035 * linearZ));

  // Project world radius to UV radius; clamp to avoid excessive screen-wide fetches.
  vec2 radiusUv = clamp((u_radius * u_projScale) / linearZ, u_aoInvRes * 2.0, vec2(0.22));
  float invR2 = 1.0 / max(u_radius * u_radius, 1e-4);

  float rotJitter = ignHash(gl_FragCoord.xy) * (PI / 3.0);
  float stepJitter = ignHash(gl_FragCoord.xy + vec2(19.0, 47.0));

  float visSum = 0.0;
  float maxSum = 0.0;

  // 3 full slices = 6 opposing horizon directions, 4 march steps per direction
  for (int s = 0; s < 3; s++) {
    float phi = rotJitter + float(s) * (PI / 3.0);
    vec2 sliceDir = vec2(cos(phi), sin(phi));

    vec3 dirVec = vec3(sliceDir.x, sliceDir.y, 0.0);
    vec3 orthoDir = dirVec - dot(dirVec, V) * V;
    float orthoLen = length(orthoDir);
    if (orthoLen < 1e-5) continue;
    vec3 sliceX = orthoDir / orthoLen;
    vec3 sliceAxis = normalize(cross(sliceX, V));

    vec3 projN = N - sliceAxis * dot(N, sliceAxis);
    float projNLen = length(projN);
    if (projNLen < 1e-4) continue;

    float nCos = max(dot(projN, V), 0.0);
    float nSin = dot(projN, sliceX);
    float nAngle = atan(nSin, nCos); // in [-PI/2, +PI/2]

    float h1Max = nAngle + HALF_PI; // >= 0
    float h2Min = nAngle - HALF_PI; // <= 0
    float h1 = h1Max;
    float h2 = h2Min;

    for (int stepIdx = 0; stepIdx < 4; stepIdx++) {
      float t = (float(stepIdx) + 0.25 + 0.55 * stepJitter) * 0.25;
      t = t * t * 0.85 + t * 0.15; // concentrate samples near crevices for crisp contact AO
      vec2 duv = sliceDir * radiusUv * t;

      // +sliceDir horizon
      vec2 uvPos = v_uv + duv;
      if (uvPos.x >= 0.0 && uvPos.x <= 1.0 && uvPos.y >= 0.0 && uvPos.y <= 1.0) {
        float dPos = texture(u_depthTex, uvPos).r;
        if (dPos < 0.99999) {
          vec3 S = viewPosFromDepth(uvPos, dPos);
          vec3 D = S - Pbiased;
          float d2 = dot(D, D);
          if (d2 > 1e-6) {
            float falloff = clamp(1.0 - d2 * invR2, 0.0, 1.0);
            if (falloff > 0.0) {
              float cosH = clamp(dot(D, V) * inversesqrt(d2), -1.0, 1.0);
              float hSample = acos(cosH);
              h1 = min(h1, mix(h1Max, hSample, falloff));
            }
          }
        }
      }

      // -sliceDir horizon
      vec2 uvNeg = v_uv - duv;
      if (uvNeg.x >= 0.0 && uvNeg.x <= 1.0 && uvNeg.y >= 0.0 && uvNeg.y <= 1.0) {
        float dNeg = texture(u_depthTex, uvNeg).r;
        if (dNeg < 0.99999) {
          vec3 S = viewPosFromDepth(uvNeg, dNeg);
          vec3 D = S - Pbiased;
          float d2 = dot(D, D);
          if (d2 > 1e-6) {
            float falloff = clamp(1.0 - d2 * invR2, 0.0, 1.0);
            if (falloff > 0.0) {
              float cosH = clamp(dot(D, V) * inversesqrt(d2), -1.0, 1.0);
              float hSample = -acos(cosH);
              h2 = max(h2, mix(h2Min, hSample, falloff));
            }
          }
        }
      }
    }

    h1 = clamp(h1, 0.0, h1Max);
    h2 = clamp(h2, h2Min, 0.0);

    float sinN = sin(nAngle);
    float cosNA = cos(nAngle);
    float arc1 = 0.25 * (-cos(2.0 * h1 - nAngle) + cosNA + 2.0 * h1 * sinN);
    float arc2 = 0.25 * (-cos(2.0 * h2 - nAngle) + cosNA + 2.0 * h2 * sinN);
    float sliceVis = max(arc1 + arc2, 0.0);
    float sliceMax = max(cosNA + nAngle * sinN, 1e-4);

    visSum += projNLen * sliceVis;
    maxSum += projNLen * sliceMax;
  }

  float ao = maxSum > 1e-4 ? clamp(visSum / maxSum, 0.0, 1.0) : 1.0;
  ao = pow(ao, max(u_intensity, 0.0));
  fragColor = vec4(ao, ao, ao, 1.0);
}
`;

// Depth-aware bilateral spatial blur for GTAO (separable 7-tap H then V).
const GTAO_BLUR_FS = `#version 300 es
precision highp float;
uniform sampler2D u_aoTex;
uniform sampler2D u_depthTex;
uniform mat4 u_invProj;
uniform vec2 u_texelStep;

in vec2 v_uv;
out vec4 fragColor;

float linearDepthAt(vec2 uv) {
  float d = texture(u_depthTex, uv).r;
  vec4 vp = u_invProj * vec4(0.0, 0.0, d * 2.0 - 1.0, 1.0);
  return -vp.z / max(vp.w, 1e-6);
}

void main() {
  const float spatialW[4] = float[4](0.32, 0.22, 0.09, 0.03);
  float centerAo = texture(u_aoTex, v_uv).r;
  float centerZ = linearDepthAt(v_uv);
  float depthScale = 1.0 / max(centerZ * 0.08, 0.04);

  float acc = centerAo * spatialW[0];
  float wSum = spatialW[0];

  for (int k = 1; k < 4; k++) {
    vec2 off = u_texelStep * float(k);
    vec2 uvA = clamp(v_uv + off, vec2(0.001), vec2(0.999));
    vec2 uvB = clamp(v_uv - off, vec2(0.001), vec2(0.999));

    float zA = linearDepthAt(uvA);
    float wA = spatialW[k] * exp(-abs(centerZ - zA) * depthScale);
    acc += texture(u_aoTex, uvA).r * wA;
    wSum += wA;

    float zB = linearDepthAt(uvB);
    float wB = spatialW[k] * exp(-abs(centerZ - zB) * depthScale);
    acc += texture(u_aoTex, uvB).r * wB;
    wSum += wB;
  }

  float ao = clamp(acc / max(wSum, 1e-5), 0.0, 1.0);
  fragColor = vec4(ao, ao, ao, 1.0);
}
`;

// Separable 9-tap Gaussian roughness blur for the planar floor reflection target (preserves alpha).
const REFL_BLUR_FS = `#version 300 es
precision highp float;
uniform sampler2D u_src;
uniform vec2 u_texelStep;
in vec2 v_uv;
out vec4 fragColor;

void main() {
  const float weights[5] = float[5](
    0.2270270270, 0.1945945946, 0.1216216216, 0.0540540541, 0.0162162162
  );
  vec4 acc = texture(u_src, v_uv) * weights[0];
  for (int k = 1; k < 5; k++) {
    vec2 off = u_texelStep * float(k);
    acc += (texture(u_src, clamp(v_uv + off, vec2(0.001), vec2(0.999))) +
            texture(u_src, clamp(v_uv - off, vec2(0.001), vec2(0.999)))) * weights[k];
  }
  fragColor = acc;
}
`;

// Deep jet-obsidian studio floor with true Fresnel planar reflections, PCSS contact shadows,
// GTAO grounding, 3D depth haze, and seamless exponential zero-edge distance fade.
const FLOOR_VS = `#version 300 es
precision highp float;
layout(location = 0) in vec2 a_xz;

uniform mat4 u_viewProj;
uniform mat4 u_lightViewProj;
uniform float u_floorY;
uniform float u_floorExtent;

out vec3 v_worldPos;
out vec2 v_localXZ;
out vec4 v_shadowCoord;

void main() {
  vec2 xz = a_xz * u_floorExtent;
  vec4 wp = vec4(xz.x, u_floorY, xz.y, 1.0);
  v_worldPos = wp.xyz;
  v_localXZ = xz;
  v_shadowCoord = u_lightViewProj * wp;
  gl_Position = u_viewProj * wp;
}
`;

const FLOOR_FS = `#version 300 es
precision highp float;
precision highp sampler2DArrayShadow;
uniform vec3 u_cameraPos;
uniform vec2 u_viewport;
uniform vec3 u_floorColor;
uniform float u_floorRadius;
uniform float u_floorRoughness;
uniform float u_floorSpecular;
uniform float u_reflectionStrength;
uniform float u_planarEnabled;
uniform float u_reticleOpacity;
uniform float u_shadowOpacity;
uniform float u_iblIntensity;
uniform float u_iblMaxMip;
uniform float u_gtaoEnabled;
uniform float u_shadowsEnabled;
uniform float u_shadowBias;
uniform float u_shadowTexelSize;
uniform vec3 u_shadowPcssParams; // (frustumSize, depthRange, lightSize)
uniform vec4 u_hazeParams;       // (effectiveStrength, near, far, splitX)
uniform vec3 u_hazeColor;

uniform samplerCube u_prefilterMap;
uniform sampler2DArrayShadow u_shadowMap;
uniform sampler2D u_gtaoTex;
uniform sampler2D u_reflectionTex;
uniform sampler2D u_ltcAmp;

in vec3 v_worldPos;
in vec2 v_localXZ;
in vec4 v_shadowCoord;
out vec4 fragColor;

float ignHash(vec2 p) {
  return fract(52.9829189 * fract(dot(p, vec2(0.06711056, 0.00583715))));
}

float sampleFloorShadowPcss(vec4 sc) {
  if (u_shadowsEnabled < 0.5) return 1.0;
  vec3 proj = sc.xyz / max(sc.w, 1e-6);
  proj = proj * 0.5 + 0.5;
  if (proj.z > 1.0 || proj.z < 0.0 || proj.x < 0.0 || proj.x > 1.0 || proj.y < 0.0 || proj.y > 1.0) {
    return 1.0;
  }

  float rot = ignHash(gl_FragCoord.xy) * 6.2831853;
  float cr = cos(rot);
  float sr = sin(rot);
  mat2 rotM = mat2(cr, sr, -sr, cr);

  float penumbraUv = clamp(
    u_shadowPcssParams.z / max(u_shadowPcssParams.x, 0.5),
    u_shadowTexelSize * 0.85,
    u_shadowTexelSize * 10.0
  );

  const vec2 pcfVogel[16] = vec2[16](
    vec2( 0.177,  0.000),
    vec2(-0.226,  0.207),
    vec2( 0.035, -0.394),
    vec2( 0.311,  0.349),
    vec2(-0.525, -0.077),
    vec2( 0.460, -0.363),
    vec2(-0.141,  0.621),
    vec2(-0.341, -0.593),
    vec2( 0.692,  0.227),
    vec2(-0.694,  0.335),
    vec2( 0.289, -0.752),
    vec2( 0.316,  0.793),
    vec2(-0.795, -0.398),
    vec2( 0.872, -0.258),
    vec2(-0.468,  0.829),
    vec2(-0.233, -0.940)
  );

  float cmpZ = clamp(proj.z - u_shadowBias, 0.0, 1.0);
  float lit = 0.0;
  for (int i = 0; i < 16; i++) {
    vec2 off = (rotM * pcfVogel[i]) * penumbraUv;
    vec2 uv = clamp(proj.xy + off, vec2(0.0005), vec2(0.9995));
    lit += texture(u_shadowMap, vec4(uv, 0.0, cmpZ));
  }
  return lit * 0.0625;
}

vec3 applyDepthHaze(vec3 col, vec3 worldPos) {
  float effStrength = u_hazeParams.x;
  if (effStrength <= 0.0001) return col;
  float splitX = u_hazeParams.w;
  if (splitX >= 0.0 && (gl_FragCoord.x / max(u_viewport.x, 1.0)) < splitX) {
    return col;
  }
  float dist = length(u_cameraPos - worldPos);
  float fogT = max(0.0, (dist - u_hazeParams.y) / max(u_hazeParams.z - u_hazeParams.y, 0.1));
  float fogFactor = (1.0 - exp(-fogT * 1.85)) * effStrength;
  return mix(col, u_hazeColor, clamp(fogFactor, 0.0, 1.0));
}

void main() {
  float dist = length(v_localXZ);
  // Seamless Gaussian radial falloff: reaches ~0 smoothly long before geometry edge (zero horizon seam).
  float fadeR = max(u_floorRadius * 0.55, 4.0);
  float radialFade = exp(-(dist * dist) / (fadeR * fadeR));
  if (radialFade <= 0.0005) discard;

  vec3 N = vec3(0.0, 1.0, 0.0);
  vec3 V = normalize(u_cameraPos - v_worldPos);
  float NoV = clamp(dot(N, V), 0.01, 1.0);
  vec3 R = reflect(-V, N);

  // Sample numerically-fitted Heitz 2016 LTC Fresnel/amplitude LUT for dielectric grazing reflectance
  vec2 ltcUv = vec2(clamp(u_floorRoughness, 0.04, 1.0), sqrt(clamp(1.0 - NoV, 0.0, 1.0)));
  vec2 ltcAmp = texture(u_ltcAmp, ltcUv * (63.0 / 64.0) + (0.5 / 64.0)).xy;
  float ltcNorm = clamp(0.04 * ltcAmp.x + 0.96 * ltcAmp.y, 0.04, 1.0);
  float fresnel = mix(0.04 + 0.96 * pow(1.0 - NoV, 5.0), ltcNorm, 0.25);

  vec2 screenUv = gl_FragCoord.xy / max(u_viewport, vec2(1.0));
  float screenAo = u_gtaoEnabled > 0.5 ? texture(u_gtaoTex, screenUv).r : 1.0;

  // Restrained obsidian environment reflection (keeps open floor deep < 8% sRGB)
  float envLod = clamp(u_floorRoughness + 0.16, 0.0, 1.0) * u_iblMaxMip;
  vec3 envRefl = textureLod(u_prefilterMap, R, envLod).rgb * u_iblIntensity;
  vec3 envTerm = envRefl * (u_floorSpecular * (0.035 + 0.28 * fresnel));

  // Crisp mirrored planar reflection of stage props + flows, weighted by Fresnel + reflectionStrength
  vec3 planarTerm = vec3(0.0);
  float planarCov = 0.0;
  if (u_planarEnabled > 0.5) {
    vec4 reflSample = texture(u_reflectionTex, clamp(screenUv, vec2(0.001), vec2(0.999)));
    planarCov = clamp(reflSample.a, 0.0, 1.0);
    float planarWeight = u_reflectionStrength * (0.38 + 0.62 * fresnel);
    planarTerm = reflSample.rgb * planarWeight;
  }

  float shadow = sampleFloorShadowPcss(v_shadowCoord);
  float shadowFactor = mix(1.0 - u_shadowOpacity, 1.0, shadow);

  // Deep jet-obsidian base (no grey keyBounce washout)
  vec3 base = u_floorColor * (0.65 + 0.35 * exp(-dist * dist * 0.03));
  vec3 col = (base + envTerm * (1.0 - planarCov * 0.65)) * shadowFactor * screenAo;
  col += planarTerm * mix(0.55, 1.0, shadow) * mix(0.65, 1.0, screenAo);

  // Optional astrolabe reticle rings (off by default: reticleOpacity = 0.0)
  if (u_reticleOpacity > 0.001) {
    float ringSpacing = 1.75;
    float ringCoord = dist / ringSpacing;
    float ringFrac = abs(fract(ringCoord + 0.5) - 0.5);
    float ringFw = max(fwidth(ringCoord), 0.003);
    float ringLine = 1.0 - smoothstep(ringFw * 0.6, ringFw * 1.8, ringFrac);

    float axisX = 1.0 - smoothstep(fwidth(v_localXZ.x) * 0.6, fwidth(v_localXZ.x) * 1.8, abs(v_localXZ.x));
    float axisZ = 1.0 - smoothstep(fwidth(v_localXZ.y) * 0.6, fwidth(v_localXZ.y) * 1.8, abs(v_localXZ.y));
    float axes = max(axisX, axisZ) * 0.45 * smoothstep(0.6, 1.4, dist);

    float reticle = clamp(ringLine + axes, 0.0, 1.0) * u_reticleOpacity * radialFade;
    col += vec3(0.24, 0.56, 0.88) * reticle * (0.5 + 0.5 * shadowFactor);
  }

  col = applyDepthHaze(col, v_worldPos);
  fragColor = vec4(max(col, vec3(0.0)), clamp(radialFade, 0.0, 1.0));
}
`;

// Unified post-scene 3D atmospheric depth haze pass (blends over MoonBit PBR scene without
// mutating MoonBit emitted PBR fragment shaders or their pinned SHA-256 digests).
const DEPTH_HAZE_FS = `#version 300 es
precision highp float;
uniform sampler2D u_depthTex;
uniform mat4 u_invViewProj;
uniform vec3 u_cameraPos;
uniform vec4 u_hazeParams; // (strength, near, far, splitX)
uniform vec3 u_hazeColor;

in vec2 v_uv;
out vec4 fragColor;

void main() {
  float strength = u_hazeParams.x;
  if (strength <= 0.0001) discard;
  float splitX = u_hazeParams.w;
  if (splitX >= 0.0 && v_uv.x < splitX) discard;

  float rawDepth = texture(u_depthTex, v_uv).r;
  if (rawDepth >= 0.99999) discard;

  vec4 ndc = vec4(v_uv * 2.0 - 1.0, rawDepth * 2.0 - 1.0, 1.0);
  vec4 wp = u_invViewProj * ndc;
  vec3 worldPos = wp.xyz / max(wp.w, 1e-6);

  float dist = length(u_cameraPos - worldPos);
  float fogT = max(0.0, (dist - u_hazeParams.y) / max(u_hazeParams.z - u_hazeParams.y, 0.1));
  float fogFactor = clamp((1.0 - exp(-fogT * 1.85)) * strength, 0.0, 1.0);
  if (fogFactor <= 0.0001) discard;
  fragColor = vec4(u_hazeColor, fogFactor);
}
`;

// Converts MoonBit DepthNormalPrepass world-space normal (n*0.5+0.5) to signed view-space normal for SSR.
const VIEW_NORMAL_CONVERT_FS = `#version 300 es
precision highp float;
uniform sampler2D u_worldNormalTex;
uniform sampler2D u_depthTex;
uniform mat3 u_viewNormalMat;

in vec2 v_uv;
out vec4 fragColor;

void main() {
  float d = texture(u_depthTex, v_uv).r;
  if (d >= 0.99999) {
    fragColor = vec4(0.0, 0.0, 1.0, 0.0);
    return;
  }
  vec4 wn = texture(u_worldNormalTex, v_uv);
  vec3 n = u_viewNormalMat * (wn.xyz * 2.0 - 1.0);
  n = dot(n, n) > 1e-8 ? normalize(n) : vec3(0.0, 0.0, 1.0);
  fragColor = vec4(n, wn.a);
}
`;

// Deformed auxiliary vertex shader sharing exact MoonBit FrameUbo (0), ObjectUbo (6),
// 256-joint palette (unit 16), 32-target morph delta texture (unit 17), and instancing (loc 8..12)
// for stable object-ID and selective bloom mask targets.
const DEFORMED_AUX_VS = `#version 300 es
precision highp float;
precision highp int;
precision highp sampler2D;

const uint JENEVELLE_MAX_JOINTS = 256u;
const uint JENEVELLE_MAX_MORPH_TARGETS = 32u;

layout(std140) uniform FrameUbo {
  mat4 view_proj;
  mat4 prev_view_proj;
  vec4 camera_pos_exposure;
  vec4 viewport_inv_and_light_scale;
  vec4 env_yaw_and_clip_plane;
  vec4 shadow_pcss_params;
  vec4 shadow_bias_and_cascades;
  vec4 cascade_splits;
} u_frame;

layout(std140) uniform ObjectUbo {
  mat4 model;
  mat4 normal_mat;
  mat4 prev_model;
  uvec4 deform_params;
  vec4 morph_weights[8];
} u_object;

uniform sampler2D u_skin_joint_tex;
uniform sampler2D u_morph_delta_tex;

layout(location = 0) in vec3 a_pos;
layout(location = 6) in uvec4 a_joints;
layout(location = 7) in vec4 a_weights;
layout(location = 8) in vec4 a_inst_col0;
layout(location = 9) in vec4 a_inst_col1;
layout(location = 10) in vec4 a_inst_col2;
layout(location = 11) in vec4 a_inst_col3;

float read_morph_weight(uint idx) {
  vec4 v = u_object.morph_weights[idx >> 2u];
  uint lane = idx & 3u;
  if (lane == 0u) return v.x;
  if (lane == 1u) return v.y;
  if (lane == 2u) return v.z;
  return v.w;
}

mat4 fetch_skin_joint(uint joint_idx) {
  int row = int(min(joint_idx, JENEVELLE_MAX_JOINTS - 1u));
  vec4 c0 = texelFetch(u_skin_joint_tex, ivec2(0, row), 0);
  vec4 c1 = texelFetch(u_skin_joint_tex, ivec2(1, row), 0);
  vec4 c2 = texelFetch(u_skin_joint_tex, ivec2(2, row), 0);
  vec4 c3 = texelFetch(u_skin_joint_tex, ivec2(3, row), 0);
  return mat4(c0, c1, c2, c3);
}

void main() {
  vec3 pos = a_pos;
  uint target_count = min(u_object.deform_params.y, JENEVELLE_MAX_MORPH_TARGETS);
  if (target_count > 0u) {
    int vid = gl_VertexID;
    for (uint mt = 0u; mt < target_count; mt++) {
      float w = read_morph_weight(mt);
      if (abs(w) > 1e-6) {
        pos += texelFetch(u_morph_delta_tex, ivec2(vid, int(mt) * 3), 0).xyz * w;
      }
    }
  }
  vec4 local_pos = vec4(pos, 1.0);
  if (u_object.deform_params.x > 0u) {
    mat4 skin_m = fetch_skin_joint(a_joints.x) * a_weights.x +
      fetch_skin_joint(a_joints.y) * a_weights.y +
      fetch_skin_joint(a_joints.z) * a_weights.z +
      fetch_skin_joint(a_joints.w) * a_weights.w;
    local_pos = skin_m * local_pos;
  }
  mat4 model_m = u_object.model;
  if (u_object.deform_params.z > 1u) {
    mat4 inst_m = mat4(a_inst_col0, a_inst_col1, a_inst_col2, a_inst_col3);
    model_m = model_m * inst_m;
  }
  gl_Position = u_frame.view_proj * (model_m * local_pos);
}
`;

// Stable object-ID attachment: .r carries exact float ID for MoonBit stable_id_outline,
// while .gba carry the 24-bit encoded integer ID bytes.
const OBJECT_ID_FS = `#version 300 es
precision highp float;
uniform vec4 u_objectIdEncoded;
out vec4 fragColor;
void main() {
  fragColor = u_objectIdEncoded;
}
`;

// Selective bloom emitter mask target.
const SELECTIVE_MASK_FS = `#version 300 es
precision highp float;
uniform float u_maskWeight;
out vec4 fragColor;
void main() {
  fragColor = vec4(u_maskWeight, u_maskWeight, u_maskWeight, 1.0);
}
`;

// Isolated post-overlay debug helper lines (depthWrite=false, zero bloom input).
const HELPER_LINE_VS = `#version 300 es
precision highp float;
layout(location = 0) in vec3 a_pos;
layout(location = 1) in vec3 a_color;
uniform mat4 u_viewProj;
out vec3 v_color;
void main() {
  v_color = a_color;
  gl_Position = u_viewProj * vec4(a_pos, 1.0);
}
`;

const HELPER_LINE_FS = `#version 300 es
precision highp float;
in vec3 v_color;
out vec4 fragColor;
void main() {
  fragColor = vec4(v_color, 1.0);
}
`;

// Auxiliary studio-utility shaders (floor, GTAO, blur, haze, view-normal, object-ID, selective mask, helpers).
// Zero circular self-digesting: all 3D PBR / shadow / prepass / reflection / velocity programs come strictly
// from MoonBit `emitProductionShader` verified against external `generated/shader-digests.json`!
const STUDIO_AUX_SHADERS = Object.freeze({
  floor: Object.freeze({ vs: FLOOR_VS, fs: FLOOR_FS, role: "floor" }),
  prepass_floor: Object.freeze({ vs: PREPASS_FLOOR_VS, fs: PREPASS_FLOOR_FS, role: "prepass" }),
  gtao: Object.freeze({ vs: FULLSCREEN_VS, fs: GTAO_FS, role: "gtao" }),
  gtao_blur: Object.freeze({ vs: FULLSCREEN_VS, fs: GTAO_BLUR_FS, role: "utility" }),
  refl_blur: Object.freeze({ vs: FULLSCREEN_VS, fs: REFL_BLUR_FS, role: "utility" }),
  depth_haze: Object.freeze({ vs: FULLSCREEN_VS, fs: DEPTH_HAZE_FS, role: "utility" }),
  view_normal_convert: Object.freeze({ vs: FULLSCREEN_VS, fs: VIEW_NORMAL_CONVERT_FS, role: "utility" }),
  object_id: Object.freeze({ vs: DEFORMED_AUX_VS, fs: OBJECT_ID_FS, role: "utility" }),
  selective_mask: Object.freeze({ vs: DEFORMED_AUX_VS, fs: SELECTIVE_MASK_FS, role: "utility" }),
  helper_line: Object.freeze({ vs: HELPER_LINE_VS, fs: HELPER_LINE_FS, role: "utility" }),
});

const MOONBIT_PRODUCTION_VARIANTS = Object.freeze([
  { id: "moonbit:pbr_unlit", variantId: 0, passKind: 0, flags: 0, role: "unlit" },
  { id: "moonbit:pbr_core", variantId: 1, passKind: 0, flags: 0, role: "pbr" },
  { id: "moonbit:pbr_ssao", variantId: 2, passKind: 0, flags: 0, role: "pbr" },
  { id: "moonbit:pbr_clearcoat", variantId: 3, passKind: 0, flags: 0, role: "pbr" },
  { id: "moonbit:pbr_clearcoat_ssao", variantId: 4, passKind: 0, flags: 0, role: "pbr" },
  { id: "moonbit:pbr_transmission", variantId: 5, passKind: 0, flags: 0, role: "pbr" },
  { id: "moonbit:pbr_extended_transmission", variantId: 6, passKind: 0, flags: 0, role: "pbr" },
  { id: "moonbit:pbr_extended_ssao", variantId: 7, passKind: 0, flags: 0, role: "pbr" },
  { id: "moonbit:shadow_depth", variantId: 1, passKind: 1, flags: 0, role: "depth" },
  { id: "moonbit:depth_normal_prepass", variantId: 1, passKind: 2, flags: 0, role: "prepass" },
  { id: "moonbit:planar_reflection", variantId: 1, passKind: 3, flags: 0, role: "pbr" },
  { id: "moonbit:velocity", variantId: 1, passKind: 4, flags: 0, role: "utility" },
  // Deformed manifest-pinned variants (skin256, skin256+morph32, skin256+morph32+inst)
  { id: "moonbit:pbr_core_skin", variantId: 1, passKind: 0, flags: 8, role: "pbr" },
  { id: "moonbit:pbr_core_skin_morph", variantId: 1, passKind: 0, flags: 24, role: "pbr" },
  { id: "moonbit:pbr_core_deformed_inst", variantId: 1, passKind: 0, flags: 56, role: "pbr" },
  { id: "moonbit:shadow_depth_deformed_inst", variantId: 1, passKind: 1, flags: 56, role: "depth" },
  { id: "moonbit:prepass_deformed_inst", variantId: 1, passKind: 2, flags: 56, role: "prepass" },
  { id: "moonbit:planar_reflection_deformed_inst", variantId: 1, passKind: 3, flags: 56, role: "pbr" },
  { id: "moonbit:velocity_deformed_inst", variantId: 1, passKind: 4, flags: 56, role: "utility" },
]);

const B64_TABLE = (() => {
  const table = new Int16Array(128).fill(-1);
  const chars = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";
  for (let i = 0; i < chars.length; i += 1) {
    table[chars.charCodeAt(i)] = i;
  }
  return table;
})();

function decodeBase64ToBytes(b64) {
  if (typeof b64 !== "string" || b64.length === 0) return new Uint8Array(0);
  let pad = 0;
  if (b64.charCodeAt(b64.length - 1) === 61) pad += 1;
  if (b64.length >= 2 && b64.charCodeAt(b64.length - 2) === 61) pad += 1;
  const out = new Uint8Array(((b64.length * 3) >> 2) - pad);
  let o = 0;
  for (let i = 0; i < b64.length; i += 4) {
    const c0 = B64_TABLE[b64.charCodeAt(i)];
    const c1 = B64_TABLE[b64.charCodeAt(i + 1)];
    const c2 = i + 2 < b64.length && b64.charCodeAt(i + 2) !== 61 ? B64_TABLE[b64.charCodeAt(i + 2)] : 0;
    const c3 = i + 3 < b64.length && b64.charCodeAt(i + 3) !== 61 ? B64_TABLE[b64.charCodeAt(i + 3)] : 0;
    const triple = (c0 << 18) | (c1 << 12) | (c2 << 6) | c3;
    if (o < out.length) out[o++] = (triple >> 16) & 0xff;
    if (o < out.length) out[o++] = (triple >> 8) & 0xff;
    if (o < out.length) out[o++] = triple & 0xff;
  }
  return out;
}

function nowMs() {
  if (typeof performance !== "undefined" && typeof performance.now === "function") {
    return performance.now();
  }
  return Date.now();
}

function makeTypedRefusal(code, message, extra = {}) {
  return {
    ok: false,
    refused: true,
    code,
    error: message,
    gpuCallsPermitted: 0,
    gpuCallsIssued: 0,
    ...extra,
  };
}

function normalizeLightsForBridge(rawLights) {
  if (!Array.isArray(rawLights)) return [];
  const out = [];
  for (let i = 0; i < rawLights.length; i += 1) {
    const l = rawLights[i];
    if (!l || typeof l !== "object") {
      out.push({ stableId: i + 1, type: "" });
      continue;
    }
    const rawType = typeof l.type === "string" ? l.type : "";
    const lowerType = rawType.toLowerCase();
    const isDirectional = lowerType === "directional";
    const col = resolveColor3(l.color, [1, 1, 1]);
    const castsShadow =
      l.castsShadow !== undefined
        ? Boolean(l.castsShadow)
        : l.castShadow !== undefined
          ? Boolean(l.castShadow)
          : isDirectional;

    const rec = {
      ...l,
      stableId: Number.isInteger(l.stableId) && l.stableId > 0 ? l.stableId : i + 1,
      // NEVER coerce an unknown or missing type to directional!
      type: rawType,
      color: col,
      intensity: typeof l.intensity === "number" && Number.isFinite(l.intensity) ? l.intensity : 1.0,
      castsShadow,
    };
    if (isDirectional && !Array.isArray(rec.direction)) {
      rec.direction = Array.isArray(l.position) ? l.position : [0.5, 0.8, 0.4];
    }
    if (lowerType === "hemisphere" && l.groundColor !== undefined) {
      rec.groundColor = resolveColor3(l.groundColor, [0.1, 0.1, 0.1]);
    }
    if (lowerType === "point" || lowerType === "spot") {
      if (!Array.isArray(rec.position)) rec.position = [0, 3, 0];
      if (rec.range === undefined) rec.range = 14.0;
    }
    out.push(rec);
  }
  return out;
}

function normalizeEnvelopeSpans(spans, fallbackGen) {
  if (!Array.isArray(spans)) return spans;
  return spans.map((s) => {
    if (!s || typeof s !== "object" || Array.isArray(s)) {
      return s;
    }
    return {
      destBufferId: s.destBufferId ?? s.bufferId ?? 1,
      handleGen: s.handleGen ?? s.generation ?? fallbackGen,
      arenaOffset: s.arenaOffset ?? s.byteOffset ?? s.offset ?? 0,
      byteLen: s.byteLen ?? s.byteLength ?? s.length ?? 0,
      align: s.align ?? 4,
      destOffset: s.destOffset ?? 0,
    };
  });
}

function unpackCreateArgs(canvasOrOptions, maybeOptions) {
  if (
    canvasOrOptions &&
    typeof canvasOrOptions === "object" &&
    typeof canvasOrOptions.getContext !== "function"
  ) {
    const { canvas = null, ...rest } = canvasOrOptions;
    const merged = maybeOptions && typeof maybeOptions === "object" ? { ...rest, ...maybeOptions } : rest;
    return { canvas, options: merged };
  }
  return {
    canvas: canvasOrOptions ?? null,
    options: maybeOptions && typeof maybeOptions === "object" ? maybeOptions : {},
  };
}

function compileGlShader(gl, type, src, label) {
  const sh = gl.createShader(type);
  gl.shaderSource(sh, src);
  gl.compileShader(sh);
  if (!gl.getShaderParameter(sh, gl.COMPILE_STATUS)) {
    const log = gl.getShaderInfoLog(sh) || "shader compile error";
    gl.deleteShader(sh);
    throw new Error(`JenevelleRuntime shader error (${label}): ${log}`);
  }
  return sh;
}

function linkGlProgram(gl, vsSrc, fsSrc, label) {
  const vs = compileGlShader(gl, gl.VERTEX_SHADER, vsSrc, `${label}:vs`);
  const fs = compileGlShader(gl, gl.FRAGMENT_SHADER, fsSrc, `${label}:fs`);
  const prog = gl.createProgram();
  gl.attachShader(prog, vs);
  gl.attachShader(prog, fs);
  gl.linkProgram(prog);
  gl.deleteShader(vs);
  gl.deleteShader(fs);
  if (!gl.getProgramParameter(prog, gl.LINK_STATUS)) {
    const log = gl.getProgramInfoLog(prog) || "program link error";
    gl.deleteProgram(prog);
    throw new Error(`JenevelleRuntime link error (${label}): ${log}`);
  }
  return prog;
}

function verifyStageBeforeCompile(gate, stageId, src, expectedSha256, role) {
  const gateRes = gate.verify(stageId, src, {
    expectedSha256: expectedSha256 || undefined,
    role,
  });
  if (!gateRes.ok) {
    const err = new Error(
      `JenevelleRuntime shader digest gate refused '${stageId}' (${gateRes.code}): ${gateRes.reason || "digest/stub check failed"}`,
    );
    err.code = gateRes.code || "SHADER_DIGEST_MISMATCH";
    err.refusal = { ...gateRes, gpuCallsIssued: 0 };
    throw err;
  }
  const bridgeCheck = verifyShaderDigest({
    source: src,
    expectedSha256: gateRes.sha256,
  });
  if (!bridgeCheck.ok || !bridgeCheck.valid) {
    const err = new Error(
      `JenevelleRuntime MoonBit shader digest verification failed for '${stageId}'`,
    );
    err.code = "SHADER_DIGEST_MISMATCH";
    err.refusal = {
      ok: false,
      code: "SHADER_DIGEST_MISMATCH",
      programId: stageId,
      expectedSha256: gateRes.sha256,
      gpuCallsIssued: 0,
    };
    throw err;
  }
  return gateRes;
}

function linkVerifiedGlProgram(gl, gate, label, vsSrc, fsSrc, options = {}) {
  const role = options.role || "auto";
  const vsId = `${label}:vs`;
  const fsId = `${label}:fs`;
  // Verify BOTH stages BEFORE issuing the very first gl.createShader call!
  verifyStageBeforeCompile(gate, vsId, vsSrc, options.expectedVsSha256, "vertex");
  verifyStageBeforeCompile(gate, fsId, fsSrc, options.expectedFsSha256, role);
  return linkGlProgram(gl, vsSrc, fsSrc, label);
}

function makeSolidTexture(gl, r, g, b, a, isSrgb = false) {
  const tex = gl.createTexture();
  gl.bindTexture(gl.TEXTURE_2D, tex);
  gl.pixelStorei(gl.UNPACK_FLIP_Y_WEBGL, 0);
  gl.pixelStorei(gl.UNPACK_ALIGNMENT, 1);
  gl.texImage2D(
    gl.TEXTURE_2D,
    0,
    isSrgb ? gl.SRGB8_ALPHA8 : gl.RGBA8,
    1,
    1,
    0,
    gl.RGBA,
    gl.UNSIGNED_BYTE,
    new Uint8Array([r, g, b, a]),
  );
  gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, gl.LINEAR);
  gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MAG_FILTER, gl.LINEAR);
  gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE);
  gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE);
  gl.bindTexture(gl.TEXTURE_2D, null);
  return tex;
}

function createTargetTex(gl, width, height, internalFormat, format, type, filter, mipmapped = false) {
  const tex = gl.createTexture();
  gl.bindTexture(gl.TEXTURE_2D, tex);
  gl.texImage2D(gl.TEXTURE_2D, 0, internalFormat, width, height, 0, format, type, null);
  gl.texParameteri(
    gl.TEXTURE_2D,
    gl.TEXTURE_MIN_FILTER,
    mipmapped ? gl.LINEAR_MIPMAP_LINEAR : filter,
  );
  gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MAG_FILTER, filter);
  gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE);
  gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE);
  gl.bindTexture(gl.TEXTURE_2D, null);
  return tex;
}

function resolveColor3(c, fallback = [1, 1, 1]) {
  if (typeof c === "string") return hexToLinearRgb(c);
  if (Array.isArray(c) && c.length >= 3) return [c[0], c[1], c[2]];
  return fallback;
}

function normalize3(v, fallback = [0, 1, 0]) {
  const len = Math.hypot(v[0], v[1], v[2]);
  if (len < 1e-8) return fallback;
  return [v[0] / len, v[1] / len, v[2] / len];
}

function transformPoint3(m, x, y, z, out) {
  out[0] = m[0] * x + m[4] * y + m[8] * z + m[12];
  out[1] = m[1] * x + m[5] * y + m[9] * z + m[13];
  out[2] = m[2] * x + m[6] * y + m[10] * z + m[14];
  return out;
}

function cubeFaceDir(face, u, v, out) {
  let x = 0, y = 0, z = 0;
  switch (face) {
    case 0: x = 1; y = -v; z = -u; break;  // +X
    case 1: x = -1; y = -v; z = u; break;  // -X
    case 2: x = u; y = 1; z = v; break;    // +Y
    case 3: x = u; y = -1; z = -v; break;  // -Y
    case 4: x = u; y = -v; z = 1; break;   // +Z
    default: x = -u; y = -v; z = -1; break; // -Z
  }
  const inv = 1.0 / Math.hypot(x, y, z);
  out[0] = x * inv;
  out[1] = y * inv;
  out[2] = z * inv;
  return out;
}

function createIrradianceCubemapFromSH(gl, sh, size = 16) {
  const tex = gl.createTexture();
  gl.bindTexture(gl.TEXTURE_CUBE_MAP, tex);
  const faceBuf = new Float32Array(size * size * 4);
  const dir = [0, 0, 0];
  const hasSh = sh && sh.length >= 27;
  for (let face = 0; face < 6; face += 1) {
    let o = 0;
    for (let y = 0; y < size; y += 1) {
      const v = ((y + 0.5) / size) * 2.0 - 1.0;
      for (let x = 0; x < size; x += 1) {
        const u = ((x + 0.5) / size) * 2.0 - 1.0;
        cubeFaceDir(face, u, v, dir);
        const dx = dir[0], dy = dir[1], dz = dir[2];
        if (hasSh) {
          const b4 = dx * dy;
          const b5 = dy * dz;
          const b6 = 3.0 * dz * dz - 1.0;
          const b7 = dx * dz;
          const b8 = dx * dx - dy * dy;
          for (let c = 0; c < 3; c += 1) {
            const val =
              sh[c] +
              sh[3 + c] * dy +
              sh[6 + c] * dz +
              sh[9 + c] * dx +
              sh[12 + c] * b4 +
              sh[15 + c] * b5 +
              sh[18 + c] * b6 +
              sh[21 + c] * b7 +
              sh[24 + c] * b8;
            faceBuf[o + c] = Math.max(0.0, Number.isFinite(val) ? val : 0.0);
          }
        } else {
          faceBuf[o] = 0.08;
          faceBuf[o + 1] = 0.09;
          faceBuf[o + 2] = 0.12;
        }
        faceBuf[o + 3] = 1.0;
        o += 4;
      }
    }
    gl.texImage2D(
      gl.TEXTURE_CUBE_MAP_POSITIVE_X + face,
      0,
      gl.RGBA16F,
      size,
      size,
      0,
      gl.RGBA,
      gl.FLOAT,
      faceBuf,
    );
  }
  gl.texParameteri(gl.TEXTURE_CUBE_MAP, gl.TEXTURE_MIN_FILTER, gl.LINEAR);
  gl.texParameteri(gl.TEXTURE_CUBE_MAP, gl.TEXTURE_MAG_FILTER, gl.LINEAR);
  gl.texParameteri(gl.TEXTURE_CUBE_MAP, gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE);
  gl.texParameteri(gl.TEXTURE_CUBE_MAP, gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE);
  if (gl.TEXTURE_WRAP_R !== undefined) {
    gl.texParameteri(gl.TEXTURE_CUBE_MAP, gl.TEXTURE_WRAP_R, gl.CLAMP_TO_EDGE);
  }
  gl.bindTexture(gl.TEXTURE_CUBE_MAP, null);
  return tex;
}

const _HEITZ_LTC_TABLE_CACHE = new Map();

function _ggxLambdaSmith(a2, mu) {
  const m2 = mu * mu > 1e-8 ? mu * mu : 1e-8;
  return 0.5 * (-1.0 + Math.sqrt(1.0 + (a2 * (1.0 - m2)) / m2));
}

function _ggxBrdfCosNoFresnel(vx, vz, lx, ly, lz, a2) {
  if (lz <= 1e-6 || vz <= 1e-6) return 0.0;
  const hx = vx + lx;
  const hz = vz + lz;
  const hlen2 = hx * hx + ly * ly + hz * hz;
  if (hlen2 < 1e-12) return 0.0;
  const hz2 = (hz * hz) / hlen2;
  const f = hz2 * (a2 - 1.0) + 1.0;
  const d = a2 / (Math.PI * (f * f > 1e-12 ? f * f : 1e-12));
  const ggxV = lz * Math.sqrt(vz * vz * (1.0 - a2) + a2);
  const ggxL = vz * Math.sqrt(lz * lz * (1.0 - a2) + a2);
  return (d * 0.5 * lz) / (ggxV + ggxL > 1e-12 ? ggxV + ggxL : 1e-12);
}

function _ggxPdfVndf(vx, vz, lx, ly, lz, a2, g1v) {
  if (lz <= 1e-6 || vz <= 1e-6) return 0.0;
  const hx = vx + lx;
  const hz = vz + lz;
  const hlen2 = hx * hx + ly * ly + hz * hz;
  if (hlen2 < 1e-12) return 0.0;
  const hz2 = (hz * hz) / hlen2;
  const f = hz2 * (a2 - 1.0) + 1.0;
  const d = a2 / (Math.PI * (f * f > 1e-12 ? f * f : 1e-12));
  return (d * g1v) / (4.0 * vz);
}

function _catmullRom1D(p0, p1, p2, p3, t) {
  const t2 = t * t;
  const t3 = t2 * t;
  return (
    0.5 *
    (2.0 * p1 +
      (-p0 + p2) * t +
      (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2 +
      (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3)
  );
}

/**
 * Numerically fits Heitz (2016) GGX Linearly Transformed Cosines (LTC1 inverse
 * matrix M^-1 normalized with M^-1[1][1]=1 and LTC2 [ggx_norm, fresnel_norm,
 * 0, sphere_clip]) against the exact height-correlated Smith GGX BRDF using
 * deterministic stratified 2D VNDF + cosine-hemisphere MIS Hellinger-L2
 * optimization over a coarse (roughness, sqrt(1 - NoV)) grid with bicubic
 * Catmull-Rom upsampling to `size x size`.
 */
function _computeFittedHeitzGgxLtcTables(size) {
  const cached = _HEITZ_LTC_TABLE_CACHE.get(size);
  if (cached) return cached;

  const NR = 4;
  const NA = 6;
  const NS = NR * NA;
  const vt1 = new Float64Array(NS);
  const vt2 = new Float64Array(NS);
  const vr1 = new Float64Array(NS);
  const cxArr = new Float64Array(NS);
  const cyArr = new Float64Array(NS);
  const czArr = new Float64Array(NS);
  for (let r = 0; r < NR; r += 1) {
    const u1 = (r + 0.5) / NR;
    const rad = Math.sqrt(u1);
    const cz = Math.sqrt(Math.max(0.0, 1.0 - u1));
    for (let c = 0; c < NA; c += 1) {
      const idx = r * NA + c;
      const u2 = (c + 0.5) / NA;
      const phiV = (u2 - 0.5) * Math.PI;
      const t1 = rad * Math.cos(phiV);
      vt1[idx] = t1;
      vt2[idx] = rad * Math.sin(phiV);
      vr1[idx] = Math.sqrt(Math.max(0.0, 1.0 - t1 * t1));
      const phiC = u2 * Math.PI;
      cxArr[idx] = rad * Math.cos(phiC);
      cyArr[idx] = rad * Math.sin(phiC);
      czArr[idx] = cz;
    }
  }

  const gx = new Float64Array(NS);
  const gy = new Float64Array(NS);
  const gz = new Float64Array(NS);
  const gfs = new Float64Array(NS);
  const gp = new Float64Array(NS);
  const invPi = 1.0 / Math.PI;

  const fitCell = (alpha, ndotv, warm) => {
    const vz = ndotv < 0.002 ? 0.002 : ndotv > 1.0 ? 1.0 : ndotv;
    const vx = Math.sqrt(Math.max(0.0, 1.0 - vz * vz));
    const a2 = alpha * alpha;
    const lv = _ggxLambdaSmith(a2, vz);
    const g1v = 1.0 / (1.0 + lv);

    let vhx = alpha * vx;
    let vhz = vz;
    const invVh = 1.0 / Math.sqrt(vhx * vhx + vhz * vhz);
    vhx *= invVh;
    vhz *= invVh;
    const sBlend = 0.5 * (1.0 + vhz);
    const oneMinusS = 1.0 - sBlend;

    let norm = 0.0;
    let fresnel = 0.0;
    let mx = 0.0;
    let mz = 0.0;
    let gn = 0;
    for (let i = 0; i < NS; i += 1) {
      const t1 = vt1[i];
      const t2 = oneMinusS * vr1[i] + sBlend * vt2[i];
      const tz = Math.sqrt(Math.max(0.0, 1.0 - t1 * t1 - t2 * t2));
      let hx = alpha * (-vhz * t2 + vhx * tz);
      let hy = alpha * t1;
      let hz = Math.max(0.0, vhx * t2 + vhz * tz);
      const invH = 1.0 / Math.sqrt(hx * hx + hy * hy + hz * hz);
      hx *= invH;
      hy *= invH;
      hz *= invH;
      const voh = vx * hx + vz * hz;
      const lx = 2.0 * voh * hx - vx;
      const ly = 2.0 * voh * hy;
      const lz = 2.0 * voh * hz - vz;
      if (lz <= 1e-6) continue;
      const w = (1.0 + lv) / (1.0 + lv + _ggxLambdaSmith(a2, lz));
      norm += w;
      const u = voh < 1.0 ? 1.0 - voh : 0.0;
      const u2 = u * u;
      fresnel += w * (u2 * u2 * u);
      mx += w * lx;
      mz += w * lz;
      gx[gn] = lx;
      gy[gn] = ly;
      gz[gn] = lz;
      gfs[gn] = _ggxBrdfCosNoFresnel(vx, vz, lx, ly, lz, a2);
      gp[gn] = _ggxPdfVndf(vx, vz, lx, ly, lz, a2, g1v);
      gn += 1;
    }
    norm /= NS;
    fresnel /= NS;
    const safeNorm = norm > 1e-5 ? norm : 1e-5;
    for (let i = 0; i < gn; i += 1) {
      gfs[i] = Math.sqrt(gfs[i] / safeNorm);
    }

    let m1 = warm ? warm.m1 : Math.min(1.0, Math.max(0.015, alpha * 1.35));
    let m2 = warm ? warm.m2 : m1;
    let ang = warm
      ? warm.ang
      : Math.max(0.0, Math.min(1.5, Math.atan2(-mx, Math.max(mz, 1e-6))));
    let skew = warm ? warm.skew : 0.0;
    const iso = vz > 0.999;
    if (iso) {
      ang = 0.0;
      skew = 0.0;
    }

    const loss = (pm1, pm2, pang, ps) => {
      if (pm1 <= 0.0015 || pm2 <= 0.0015 || pm1 > 3.5 || pm2 > 3.5) return 1e9;
      if (pang < -0.02 || pang > 1.56 || Math.abs(ps) > 1.5) return 1e9;
      const xb = -Math.sin(pang);
      const zb = Math.cos(pang);
      const invM1 = 1.0 / pm1;
      const invM2 = 1.0 / pm2;
      const i00 = (zb - ps * xb) * invM1;
      const i02 = (-xb - ps * zb) * invM1;
      const detInvPi = Math.abs((i00 * zb - i02 * xb) * invM2) * invPi;
      const m00 = zb * pm1;
      const m02 = zb * ps + xb;
      const m20 = -xb * pm1;
      const m22 = -xb * ps + zb;

      let err = 0.0;
      for (let i = 0; i < gn; i += 1) {
        const lx = gx[i];
        const ly = gy[i];
        const lz = gz[i];
        const ox = i00 * lx + i02 * lz;
        const oy = invM2 * ly;
        const oz = xb * lx + zb * lz;
        let g = 0.0;
        if (oz > 0.0) {
          const l2 = ox * ox + oy * oy + oz * oz;
          g = (oz * detInvPi) / (l2 * l2);
        }
        const d = gfs[i] - Math.sqrt(g);
        const mis = gp[i] + g;
        if (mis > 1e-9) err += (d * d) / mis;
      }
      for (let i = 0; i < NS; i += 1) {
        const cx = cxArr[i];
        const cy = cyArr[i];
        const cz = czArr[i];
        let lx = m00 * cx + m02 * cz;
        let ly = pm2 * cy;
        let lz = m20 * cx + m22 * cz;
        const invLen = 1.0 / Math.sqrt(lx * lx + ly * ly + lz * lz);
        lx *= invLen;
        ly *= invLen;
        lz *= invLen;
        const ox = i00 * lx + i02 * lz;
        const oy = invM2 * ly;
        const oz = xb * lx + zb * lz;
        const l2 = ox * ox + oy * oy + oz * oz;
        const g = oz > 0.0 ? (oz * detInvPi) / (l2 * l2) : 0.0;
        const f = lz > 1e-6 ? _ggxBrdfCosNoFresnel(vx, vz, lx, ly, lz, a2) / safeNorm : 0.0;
        const p = lz > 1e-6 ? _ggxPdfVndf(vx, vz, lx, ly, lz, a2, g1v) : 0.0;
        const d = Math.sqrt(f) - Math.sqrt(g);
        const mis = p + g;
        if (mis > 1e-9) err += (d * d) / mis;
      }
      return err;
    };

    let best = loss(m1, m2, ang, skew);
    let stepM = warm
      ? Math.max(0.008, 0.16 * Math.max(m1, m2))
      : Math.max(0.015, 0.32 * Math.max(m1, m2));
    let stepA = warm ? 0.05 : 0.12;
    let stepS = warm ? 0.05 : 0.12;
    for (let it = 0; it < 8; it += 1) {
      let imp = false;
      if (iso) {
        for (let sgn = -1; sgn <= 1; sgn += 2) {
          const nm = m1 + sgn * stepM;
          const c = loss(nm, nm, 0.0, 0.0);
          if (c < best) {
            m1 = nm;
            m2 = nm;
            best = c;
            imp = true;
          }
        }
      } else {
        for (let sgn = -1; sgn <= 1; sgn += 2) {
          let c = loss(m1 + sgn * stepM, m2, ang, skew);
          if (c < best) {
            m1 += sgn * stepM;
            best = c;
            imp = true;
          }
          c = loss(m1, m2 + sgn * stepM, ang, skew);
          if (c < best) {
            m2 += sgn * stepM;
            best = c;
            imp = true;
          }
          c = loss(m1, m2, ang + sgn * stepA, skew);
          if (c < best) {
            ang += sgn * stepA;
            best = c;
            imp = true;
          }
          c = loss(m1, m2, ang, skew + sgn * stepS);
          if (c < best) {
            skew += sgn * stepS;
            best = c;
            imp = true;
          }
        }
      }
      if (!imp) {
        stepM *= 0.5;
        stepA *= 0.5;
        stepS *= 0.5;
      }
    }

    const xb = -Math.sin(ang);
    const zb = Math.cos(ang);
    // Column-major entries for GLSL/WGSL:
    //   mat3(vec3(t1.x, 0.0, t1.y), vec3(0.0, 1.0, 0.0), vec3(t1.z, 0.0, t1.w))
    // Normalized by M^-1[1][1] = 1 (scaled by m2).
    const t1x = (m2 / m1) * (zb - skew * xb);
    const t1y = m2 * xb;
    const t1z = (m2 / m1) * (-xb - skew * zb);
    const t1w = m2 * zb;
    return {
      t1: [t1x, t1y, t1z, t1w],
      t2: [
        Math.min(1.0, Math.max(0.0, norm)),
        Math.min(1.0, Math.max(0.0, fresnel)),
        0.0,
        vz,
      ],
      m1,
      m2,
      ang,
      skew,
    };
  };

  const G = 9;
  const grid = new Array(G * G);
  for (let ix = 0; ix < G; ix += 1) {
    const r = Math.max(0.02, ix / (G - 1));
    const alpha = r * r;
    let warm = null;
    for (let iy = 0; iy < G; iy += 1) {
      const t = iy / (G - 1);
      const ndotv = Math.max(0.002, 1.0 - t * t);
      warm = fitCell(alpha, ndotv, warm);
      grid[iy * G + ix] = warm;
    }
  }

  const matTable = new Float32Array(size * size * 4);
  const ampTable = new Float32Array(size * size * 4);
  const denom = Math.max(1, size - 1);
  for (let iy = 0; iy < size; iy += 1) {
    const gy = (iy / denom) * (G - 1);
    const y1 = Math.min(G - 2, Math.floor(gy));
    const fy = gy - y1;
    const y0 = Math.max(0, y1 - 1);
    const y2 = y1 + 1;
    const y3 = Math.min(G - 1, y1 + 2);
    const t = iy / denom;
    const sphereClip = Math.max(0.0, Math.min(1.0, 1.0 - t * t));
    for (let ix = 0; ix < size; ix += 1) {
      const gxPos = (ix / denom) * (G - 1);
      const x1 = Math.min(G - 2, Math.floor(gxPos));
      const fx = gxPos - x1;
      const x0 = Math.max(0, x1 - 1);
      const x2 = x1 + 1;
      const x3 = Math.min(G - 1, x1 + 2);
      const o = (iy * size + ix) * 4;
      for (let ch = 0; ch < 4; ch += 1) {
        const r0 = _catmullRom1D(
          grid[y0 * G + x0].t1[ch],
          grid[y0 * G + x1].t1[ch],
          grid[y0 * G + x2].t1[ch],
          grid[y0 * G + x3].t1[ch],
          fx,
        );
        const r1 = _catmullRom1D(
          grid[y1 * G + x0].t1[ch],
          grid[y1 * G + x1].t1[ch],
          grid[y1 * G + x2].t1[ch],
          grid[y1 * G + x3].t1[ch],
          fx,
        );
        const r2 = _catmullRom1D(
          grid[y2 * G + x0].t1[ch],
          grid[y2 * G + x1].t1[ch],
          grid[y2 * G + x2].t1[ch],
          grid[y2 * G + x3].t1[ch],
          fx,
        );
        const r3 = _catmullRom1D(
          grid[y3 * G + x0].t1[ch],
          grid[y3 * G + x1].t1[ch],
          grid[y3 * G + x2].t1[ch],
          grid[y3 * G + x3].t1[ch],
          fx,
        );
        matTable[o + ch] = _catmullRom1D(r0, r1, r2, r3, fy);
      }
      for (let ch = 0; ch < 2; ch += 1) {
        const r0 = _catmullRom1D(
          grid[y0 * G + x0].t2[ch],
          grid[y0 * G + x1].t2[ch],
          grid[y0 * G + x2].t2[ch],
          grid[y0 * G + x3].t2[ch],
          fx,
        );
        const r1 = _catmullRom1D(
          grid[y1 * G + x0].t2[ch],
          grid[y1 * G + x1].t2[ch],
          grid[y1 * G + x2].t2[ch],
          grid[y1 * G + x3].t2[ch],
          fx,
        );
        const r2 = _catmullRom1D(
          grid[y2 * G + x0].t2[ch],
          grid[y2 * G + x1].t2[ch],
          grid[y2 * G + x2].t2[ch],
          grid[y2 * G + x3].t2[ch],
          fx,
        );
        const r3 = _catmullRom1D(
          grid[y3 * G + x0].t2[ch],
          grid[y3 * G + x1].t2[ch],
          grid[y3 * G + x2].t2[ch],
          grid[y3 * G + x3].t2[ch],
          fx,
        );
        ampTable[o + ch] = Math.min(1.0, Math.max(0.0, _catmullRom1D(r0, r1, r2, r3, fy)));
      }
      ampTable[o + 2] = 0.0;
      ampTable[o + 3] = sphereClip;
    }
  }

  const out = { matTable, ampTable };
  _HEITZ_LTC_TABLE_CACHE.set(size, out);
  return out;
}

/**
 * Generates numerically-fitted Heitz 2016 Linearly Transformed Cosines (LTC)
 * 64x64 RGBA16F lookup textures (`u_ltc_mat` on UNIT_LTC_MAT=9 and `u_ltc_amp`
 * on UNIT_LTC_AMP=10) parameterized by `(roughness, sqrt(1 - cosTheta))` for
 * rectangular area light GGX shading.
 */
function createHeitzLtcTextures(gl, size = LTC_LUT_SIZE) {
  const fitted = _computeFittedHeitzGgxLtcTables(size);
  const matData = new Float32Array(fitted.matTable);
  const ampData = new Float32Array(fitted.ampTable);

  const uploadLut = (data) => {
    const tex = gl.createTexture();
    gl.bindTexture(gl.TEXTURE_2D, tex);
    gl.pixelStorei(gl.UNPACK_FLIP_Y_WEBGL, 0);
    gl.pixelStorei(gl.UNPACK_ALIGNMENT, 1);
    gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA16F, size, size, 0, gl.RGBA, gl.FLOAT, data);
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, gl.LINEAR);
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MAG_FILTER, gl.LINEAR);
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE);
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE);
    gl.bindTexture(gl.TEXTURE_2D, null);
    return tex;
  };

  return {
    ltcMatTex: uploadLut(matData),
    ltcAmpTex: uploadLut(ampData),
    ltcMatData: matData,
    ltcAmpData: ampData,
    size,
  };
}

function createIdentitySkinPaletteData() {
  const out = new Float32Array(V4_CORE_MAX_JOINTS * 16);
  for (let j = 0; j < V4_CORE_MAX_JOINTS; j += 1) {
    const o = j * 16;
    out[o] = 1;
    out[o + 5] = 1;
    out[o + 10] = 1;
    out[o + 15] = 1;
  }
  return out;
}

function createRgba32fTexture(gl, width, height, data) {
  const tex = gl.createTexture();
  gl.bindTexture(gl.TEXTURE_2D, tex);
  gl.pixelStorei(gl.UNPACK_FLIP_Y_WEBGL, 0);
  gl.pixelStorei(gl.UNPACK_ALIGNMENT, 1);
  gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA32F, width, height, 0, gl.RGBA, gl.FLOAT, data);
  gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, gl.NEAREST);
  gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MAG_FILTER, gl.NEAREST);
  gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE);
  gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE);
  gl.bindTexture(gl.TEXTURE_2D, null);
  return tex;
}

function parseGlslDeclaredSamplers(glslSrc) {
  const out = [];
  if (typeof glslSrc !== "string") return out;
  const re = /\/\/\s*@glsl_unit\s+(\d+)\s*\n\s*uniform\s+(sampler[A-Za-z0-9_]+)\s+([A-Za-z0-9_]+)\s*;/g;
  let m;
  while ((m = re.exec(glslSrc)) !== null) {
    out.push({ unit: Number(m[1]), type: m[2], name: m[3] });
  }
  return out;
}

function slerpQuat4(a, b, t) {
  let bx = b[0], by = b[1], bz = b[2], bw = b[3];
  let dot = a[0] * bx + a[1] * by + a[2] * bz + a[3] * bw;
  if (dot < 0) {
    dot = -dot;
    bx = -bx; by = -by; bz = -bz; bw = -bw;
  }
  let rx, ry, rz, rw;
  if (dot > 0.9995) {
    rx = a[0] + t * (bx - a[0]);
    ry = a[1] + t * (by - a[1]);
    rz = a[2] + t * (bz - a[2]);
    rw = a[3] + t * (bw - a[3]);
  } else {
    const theta0 = Math.acos(Math.min(1, Math.max(-1, dot)));
    const sinTheta0 = Math.sin(theta0);
    const s0 = Math.sin((1 - t) * theta0) / sinTheta0;
    const s1 = Math.sin(t * theta0) / sinTheta0;
    rx = s0 * a[0] + s1 * bx;
    ry = s0 * a[1] + s1 * by;
    rz = s0 * a[2] + s1 * bz;
    rw = s0 * a[3] + s1 * bw;
  }
  const inv = 1.0 / Math.max(1e-8, Math.hypot(rx, ry, rz, rw));
  return [rx * inv, ry * inv, rz * inv, rw * inv];
}

function sampleAnimChannelValue(sampler, timeSec) {
  const times = sampler.input || sampler.inputTimes;
  const values = sampler.output || sampler.outputValues;
  if (!times || times.length === 0 || !values || values.length === 0) return null;
  const stride =
    sampler.outputComponents ||
    sampler.strideFloats ||
    Math.max(1, Math.floor(values.length / times.length));
  const n = times.length;
  const isCubic = sampler.interpolation === "CUBICSPLINE";
  const valueStride = isCubic ? stride * 3 : stride;
  const valOffset = isCubic ? stride : 0;

  if (n === 1 || timeSec <= times[0]) {
    return Array.from(values.subarray(valOffset, valOffset + stride));
  }
  if (timeSec >= times[n - 1]) {
    const base = (n - 1) * valueStride + valOffset;
    return Array.from(values.subarray(base, base + stride));
  }

  let lo = 0;
  let hi = n - 1;
  while (lo + 1 < hi) {
    const mid = (lo + hi) >> 1;
    if (times[mid] <= timeSec) lo = mid;
    else hi = mid;
  }
  const t0 = times[lo];
  const t1 = times[hi];
  const dt = Math.max(1e-7, t1 - t0);
  const alpha = Math.min(1.0, Math.max(0.0, (timeSec - t0) / dt));

  if (sampler.interpolation === "STEP") {
    const base = lo * valueStride + valOffset;
    return Array.from(values.subarray(base, base + stride));
  }
  const b0 = lo * valueStride + valOffset;
  const b1 = hi * valueStride + valOffset;
  if (isCubic) {
    const t2 = alpha * alpha;
    const t3 = t2 * alpha;
    const h00 = 2 * t3 - 3 * t2 + 1;
    const h10 = t3 - 2 * t2 + alpha;
    const h01 = -2 * t3 + 3 * t2;
    const h11 = t3 - t2;
    const out = new Array(stride);
    const outTanBase = lo * valueStride + stride * 2;
    const inTanBase = hi * valueStride;
    for (let k = 0; k < stride; k += 1) {
      out[k] =
        h00 * values[b0 + k] +
        h10 * dt * values[outTanBase + k] +
        h01 * values[b1 + k] +
        h11 * dt * values[inTanBase + k];
    }
    return out;
  }
  if (stride === 4) {
    return slerpQuat4(values.subarray(b0, b0 + 4), values.subarray(b1, b1 + 4), alpha);
  }
  const out = new Array(stride);
  for (let k = 0; k < stride; k += 1) {
    out[k] = values[b0 + k] + alpha * (values[b1 + k] - values[b0 + k]);
  }
  return out;
}

function evaluateModelAnimations(model, inst, timeSec) {
  if (!model || !Array.isArray(model.animations) || model.animations.length === 0) return null;
  if (inst && inst.playAnimation === false) return null;
  const animSel = inst && (inst.animation ?? inst.clip);
  let anim = null;
  if (typeof animSel === "number" && model.animations[animSel]) {
    anim = model.animations[animSel];
  } else if (typeof animSel === "string") {
    anim = model.animations.find((a) => a.name === animSel || a.clipId === animSel) || model.animations[0];
  } else if (inst && (inst.animationTime !== undefined || timeSec !== undefined)) {
    anim = model.animations[0];
  }
  if (!anim || !Array.isArray(anim.channels) || anim.channels.length === 0) return null;

  const rawT = inst && inst.animationTime !== undefined ? Number(inst.animationTime) : Number(timeSec ?? 0);
  const dur = Number(anim.durationSec) || 0;
  const shouldLoop = Boolean(inst && inst.loop === true);
  const t =
    dur > 0
      ? shouldLoop && rawT > dur
        ? ((rawT % dur) + dur) % dur
        : Math.max(0, Math.min(dur, rawT))
      : Math.max(0, rawT);

  const overrides = new Map();
  for (let ci = 0; ci < anim.channels.length; ci += 1) {
    const ch = anim.channels[ci];
    const smpIdx = ch.sampler !== undefined ? ch.sampler : ch.samplerIndex;
    const sampler = anim.samplers && anim.samplers[smpIdx];
    if (!sampler || ch.targetNode < 0) continue;
    const val = sampleAnimChannelValue(sampler, t);
    if (!val) continue;
    let ov = overrides.get(ch.targetNode);
    if (!ov) {
      ov = {};
      overrides.set(ch.targetNode, ov);
    }
    const chPath = ch.targetPath || ch.path || "";
    if (chPath === "translation" && val.length >= 3) ov.translation = val.slice(0, 3);
    else if (chPath === "rotation" && val.length >= 4) ov.rotation = val.slice(0, 4);
    else if (chPath === "scale" && val.length >= 3) ov.scale = val.slice(0, 3);
    else if (chPath === "weights") ov.weights = val;
  }
  return overrides;
}

function computeSkinPaletteForNode(model, skinIndex, worldMatrices, meshWorldMat, explicitJoints, outF32) {
  // Initialize all 256 joints to identity
  for (let j = 0; j < V4_CORE_MAX_JOINTS; j += 1) {
    const o = j * 16;
    outF32[o] = 1; outF32[o + 1] = 0; outF32[o + 2] = 0; outF32[o + 3] = 0;
    outF32[o + 4] = 0; outF32[o + 5] = 1; outF32[o + 6] = 0; outF32[o + 7] = 0;
    outF32[o + 8] = 0; outF32[o + 9] = 0; outF32[o + 10] = 1; outF32[o + 11] = 0;
    outF32[o + 12] = 0; outF32[o + 13] = 0; outF32[o + 14] = 0; outF32[o + 15] = 1;
  }
  if (explicitJoints) {
    if (explicitJoints instanceof SkinningRig && explicitJoints.paletteFloat32) {
      outF32.set(explicitJoints.paletteFloat32.subarray(0, V4_CORE_MAX_JOINTS * 16));
      return Math.min(V4_CORE_MAX_JOINTS, Math.max(1, explicitJoints.jointCount || V4_CORE_MAX_JOINTS));
    }
    if (ArrayBuffer.isView(explicitJoints) && explicitJoints.length >= 16) {
      const count = Math.min(V4_CORE_MAX_JOINTS, Math.floor(explicitJoints.length / 16));
      outF32.set(explicitJoints.subarray(0, count * 16));
      return count;
    }
    if (Array.isArray(explicitJoints) && explicitJoints.length > 0) {
      const count = Math.min(V4_CORE_MAX_JOINTS, explicitJoints.length);
      for (let j = 0; j < count; j += 1) {
        const m = explicitJoints[j];
        if (m && m.length >= 16) {
          for (let k = 0; k < 16; k += 1) outF32[j * 16 + k] = m[k];
        }
      }
      return count;
    }
  }
  const skin =
    model && Array.isArray(model.skins)
      ? model.skins[skinIndex >= 0 ? skinIndex : 0] || null
      : null;
  if (!skin || !Array.isArray(skin.joints) || skin.joints.length === 0) {
    return 0;
  }
  const invMesh = mat4Invert(meshWorldMat) || mat4Identity();
  const count = Math.min(V4_CORE_MAX_JOINTS, skin.joints.length);
  const ibms = skin.inverseBindMatrices;
  const tmp1 = new Float32Array(16);
  const tmp2 = new Float32Array(16);
  for (let j = 0; j < count; j += 1) {
    const jointNodeIdx = skin.joints[j];
    const jointWorld =
      jointNodeIdx >= 0 && worldMatrices && worldMatrices[jointNodeIdx]
        ? worldMatrices[jointNodeIdx]
        : mat4Identity();
    if (ibms && ibms.length >= (j + 1) * 16) {
      mat4Multiply(jointWorld, ibms.subarray(j * 16, (j + 1) * 16), tmp1);
    } else {
      tmp1.set(jointWorld);
    }
    mat4Multiply(invMesh, tmp1, tmp2);
    outF32.set(tmp2, j * 16);
  }
  return count;
}

const POINT_CUBE_FACES = Object.freeze([
  { dir: [1, 0, 0], up: [0, -1, 0] },   // +X (face 0)
  { dir: [-1, 0, 0], up: [0, -1, 0] },  // -X (face 1)
  { dir: [0, 1, 0], up: [0, 0, 1] },    // +Y (face 2)
  { dir: [0, -1, 0], up: [0, 0, -1] },  // -Y (face 3)
  { dir: [0, 0, 1], up: [0, -1, 0] },   // +Z (face 4)
  { dir: [0, 0, -1], up: [0, -1, 0] },  // -Z (face 5)
]);

function computePointLightFaceViewProjs(pos, range) {
  const far = Math.max(1.0, Number.isFinite(range) && range > 0 ? range : 25.0);
  const near = Math.min(0.1, far * 0.01);
  const proj = mat4Perspective(Math.PI * 0.5, 1.0, near, far);
  return POINT_CUBE_FACES.map(({ dir, up }) => {
    const view = mat4LookAt(pos, [pos[0] + dir[0], pos[1] + dir[1], pos[2] + dir[2]], up);
    return {
      lightViewProj: mat4Multiply(proj, view),
      frustumSize: far * 2.0,
      depthRange: far - near,
    };
  });
}

function computeSpotLightViewProj(pos, dir, outerConeCos, range) {
  const d = normalize3(dir || [0, -1, 0], [0, -1, 0]);
  const far = Math.max(1.0, Number.isFinite(range) && range > 0 ? range : 25.0);
  const near = Math.min(0.1, far * 0.01);
  const clampedCos = Math.max(-0.98, Math.min(0.995, Number.isFinite(outerConeCos) ? outerConeCos : 0.707));
  const outerAngle = Math.acos(clampedCos);
  const fovY = Math.min(Math.PI * 0.92, Math.max(0.18, outerAngle * 2.05));
  const up = Math.abs(d[1]) > 0.95 ? [0, 0, 1] : [0, 1, 0];
  const view = mat4LookAt(pos, [pos[0] + d[0], pos[1] + d[1], pos[2] + d[2]], up);
  const proj = mat4Perspective(fovY, 1.0, near, far);
  return {
    lightViewProj: mat4Multiply(proj, view),
    frustumSize: Math.tan(fovY * 0.5) * far * 2.0,
    depthRange: far - near,
  };
}

function computeCsmCascadeViewProj(invViewProj, toLightDir, nearFrac, farFrac, casters, shadowMapSize) {
  const ndcZNear = nearFrac * 2.0 - 1.0;
  const ndcZFar = farFrac * 2.0 - 1.0;
  const corners = [];
  const xs = [-1, 1];
  const ys = [-1, 1];
  const zs = [ndcZNear, ndcZFar];
  let cx = 0, cy = 0, cz = 0;
  for (let iz = 0; iz < 2; iz += 1) {
    for (let iy = 0; iy < 2; iy += 1) {
      for (let ix = 0; ix < 2; ix += 1) {
        const x = xs[ix], y = ys[iy], z = zs[iz];
        const wx = invViewProj[0] * x + invViewProj[4] * y + invViewProj[8] * z + invViewProj[12];
        const wy = invViewProj[1] * x + invViewProj[5] * y + invViewProj[9] * z + invViewProj[13];
        const wz = invViewProj[2] * x + invViewProj[6] * y + invViewProj[10] * z + invViewProj[14];
        const ww = invViewProj[3] * x + invViewProj[7] * y + invViewProj[11] * z + invViewProj[15];
        const invW = Math.abs(ww) > 1e-6 ? 1.0 / ww : 1.0;
        const px = wx * invW, py = wy * invW, pz = wz * invW;
        corners.push([px, py, pz]);
        cx += px; cy += py; cz += pz;
      }
    }
  }
  cx /= 8; cy /= 8; cz /= 8;
  let radius = 1.0;
  for (let i = 0; i < 8; i += 1) {
    const d = Math.hypot(corners[i][0] - cx, corners[i][1] - cy, corners[i][2] - cz);
    if (d > radius) radius = d;
  }
  radius = Math.min(radius, 80.0);
  const lightUp = Math.abs(toLightDir[1]) > 0.95 ? [0, 0, 1] : [0, 1, 0];
  const eyeDist = radius * 2.5 + 8.0;
  const lightEye = [
    cx + toLightDir[0] * eyeDist,
    cy + toLightDir[1] * eyeDist,
    cz + toLightDir[2] * eyeDist,
  ];
  const lightView = mat4LookAt(lightEye, [cx, cy, cz], lightUp);

  let lMinX = Infinity, lMinY = Infinity, lMinZ = Infinity;
  let lMaxX = -Infinity, lMaxY = -Infinity, lMaxZ = -Infinity;
  const lp = [0, 0, 0];
  for (let i = 0; i < 8; i += 1) {
    transformPoint3(lightView, corners[i][0], corners[i][1], corners[i][2], lp);
    if (lp[0] < lMinX) lMinX = lp[0];
    if (lp[1] < lMinY) lMinY = lp[1];
    if (lp[2] < lMinZ) lMinZ = lp[2];
    if (lp[0] > lMaxX) lMaxX = lp[0];
    if (lp[1] > lMaxY) lMaxY = lp[1];
    if (lp[2] > lMaxZ) lMaxZ = lp[2];
  }
  // Expand light Z range to cover all casters so off-cascade blockers still cast shadows into this cascade
  for (let i = 0; i < casters.length; i += 1) {
    const wb = casters[i].worldBounds;
    if (!wb || !wb.min) continue;
    for (let c = 0; c < 8; c += 1) {
      transformPoint3(
        lightView,
        c & 1 ? wb.max[0] : wb.min[0],
        c & 2 ? wb.max[1] : wb.min[1],
        c & 4 ? wb.max[2] : wb.min[2],
        lp,
      );
      if (lp[2] < lMinZ) lMinZ = lp[2];
      if (lp[2] > lMaxZ) lMaxZ = lp[2];
    }
  }

  const span = Math.max(1.0, Math.max(lMaxX - lMinX, lMaxY - lMinY));
  const halfExtent = span * 0.52 + 0.25;
  const texelWorld = (halfExtent * 2.0) / Math.max(1, shadowMapSize);
  const midX = Math.floor(((lMinX + lMaxX) * 0.5) / texelWorld) * texelWorld;
  const midY = Math.floor(((lMinY + lMaxY) * 0.5) / texelWorld) * texelWorld;
  const nearZ = Math.max(0.25, -lMaxZ - 1.0);
  const farZ = Math.max(nearZ + 2.0, -lMinZ + 2.0);
  const lightProj = mat4Ortho(
    midX - halfExtent,
    midX + halfExtent,
    midY - halfExtent,
    midY + halfExtent,
    nearZ,
    farZ,
  );
  return {
    lightViewProj: mat4Multiply(lightProj, lightView),
    frustumSize: halfExtent * 2.0,
    depthRange: farZ - nearZ,
  };
}

function encodeObjectIdVec4(id) {
  const u = (id >>> 0) & 0xffffff;
  return [
    u,
    (u & 0xff) / 255.0,
    ((u >> 8) & 0xff) / 255.0,
    ((u >> 16) & 0xff) / 255.0,
  ];
}

export async function probeWebGpu(options = {}) {
  const gpuApi =
    options && options.webgpuFactory && typeof options.webgpuFactory.requestAdapter === "function"
      ? options.webgpuFactory
      : typeof navigator !== "undefined" && navigator.gpu
        ? navigator.gpu
        : null;

  if (!gpuApi) {
    return {
      available: false,
      classification: "unavailable",
      adapterClass: "unavailable",
      isHardware: false,
      isFallbackAdapter: false,
      deviceDestroyed: false,
      reason: "navigator.gpu absent",
      adapterInfo: null,
      bridgeClassification: null,
    };
  }

  try {
    let adapter = await gpuApi.requestAdapter({ powerPreference: "high-performance" });
    if (!adapter) {
      adapter = await gpuApi.requestAdapter();
    }
    if (!adapter) {
      return {
        available: false,
        classification: "unavailable",
        adapterClass: "unavailable",
        isHardware: false,
        isFallbackAdapter: false,
        deviceDestroyed: false,
        reason: "requestAdapter returned null",
        adapterInfo: null,
        bridgeClassification: null,
      };
    }

    // Classify strictly from adapter metadata without creating/discarding a GPUDevice.
    let rawInfo = adapter.info || null;
    if (!rawInfo && typeof adapter.requestAdapterInfo === "function") {
      try {
        rawInfo = await adapter.requestAdapterInfo();
      } catch (_) {
        rawInfo = null;
      }
    }
    const cls = classifyWebGPUAdapter(rawInfo ? { ...adapter, info: rawInfo } : adapter);
    const info = cls.info;
    const bridgeClassification = classifyAdapter({
      vendor: info.vendor || "",
      arch: info.architecture || "",
      desc: `${info.device || ""} ${info.description || ""}`.trim(),
      isFallback: Boolean(info.isFallbackAdapter || !cls.qualifiedHardware),
      shadedOk: Boolean(cls.qualifiedHardware),
    });

    const isHardware = Boolean(cls.qualifiedHardware && bridgeClassification.ok && bridgeClassification.isHardware);
    const classification = isHardware ? "hardware_webgpu" : "software_webgpu";
    return {
      available: true,
      classification,
      adapterClass: classification,
      isHardware,
      isFallbackAdapter: !isHardware,
      deviceDestroyed: false,
      reason: isHardware
        ? "Qualified hardware WebGPU adapter available (no device probe-and-destroy)"
        : `WebGPU adapter classified as software/fallback (${bridgeClassification.reason || cls.reason})`,
      adapterInfo: info,
      bridgeClassification,
    };
  } catch (err) {
    return {
      available: false,
      classification: "unavailable",
      adapterClass: "unavailable",
      isHardware: false,
      isFallbackAdapter: false,
      deviceDestroyed: false,
      reason: err && err.message ? err.message : String(err),
      adapterInfo: null,
      bridgeClassification: null,
    };
  }
}

export class JenevelleRuntime {
  static getLightAbiConstants() {
    return getLightAbiConstants();
  }

  static create(canvasOrOptions, maybeOptions = {}) {
    const { canvas, options } = unpackCreateArgs(canvasOrOptions, maybeOptions);
    return new JenevelleRuntime(canvas, options);
  }

  static async createAsync(optionsOrCanvas = {}, maybeOptions = {}) {
    const { canvas, options } = unpackCreateArgs(optionsOrCanvas, maybeOptions);
    const preferWebGPU = options.preferWebGPU !== false;
    const allowSoftwareWebGPU = options.allowSoftwareWebGPU === true;

    const selection = await selectQualifiedBackend({
      canvas,
      preferWebGPU,
      allowSoftwareWebGPU,
      webgpuFactory: options.webgpuFactory ?? null,
      webgl2Factory: options.webgl2Factory ?? null,
      staticCheckpointFactory: options.staticCheckpointFactory ?? null,
      requiredFeatures: options.requiredFeatures ?? [],
      requiredLimits: options.requiredLimits,
      generation: 1,
    });

    // Cross-verify WebGPU selection with MoonBit strict adapter classifier.
    // Software WebGPU is NEVER accepted as qualified hardware evidence.
    if (selection.backend === "webgpu" && selection.device) {
      const info = selection.adapterInfo || {};
      const bridgeCls = classifyAdapter({
        vendor: info.vendor || "",
        arch: info.architecture || "",
        desc: `${info.device || ""} ${info.description || ""}`.trim(),
        isFallback: Boolean(info.isFallbackAdapter || !selection.qualifiedHardware),
        shadedOk: Boolean(selection.qualifiedHardware),
      });
      const isQualifiedHardware = Boolean(
        selection.qualifiedHardware && bridgeCls.ok && bridgeCls.isHardware,
      );

      if (!isQualifiedHardware && !allowSoftwareWebGPU) {
        // Software WebGPU rejected: fall back to qualified WebGL2 or static_checkpoint.
        const fallbackSel = await selectQualifiedBackend({
          canvas,
          preferWebGPU: false,
          allowSoftwareWebGPU: false,
          webgl2Factory: options.webgl2Factory ?? null,
          staticCheckpointFactory: options.staticCheckpointFactory ?? null,
          generation: 1,
        });
        const reason = `WEBGPU_SOFTWARE_ADAPTER_REJECTED:${bridgeCls.reason || selection.adapterClass}`;
        if (fallbackSel.backend === "webgl2" && fallbackSel.gl) {
          return new JenevelleRuntime(canvas, {
            ...options,
            _backendMode: "webgl2",
            _preselectedGl: fallbackSel.gl,
            _backendSelection: {
              ...fallbackSel,
              fallbackReason: reason,
              bridgeClassification: bridgeCls,
            },
          });
        }
        return new JenevelleRuntime(canvas, {
          ...options,
          _backendMode: "static_checkpoint",
          _backendSelection: {
            ...fallbackSel,
            adapterClass: "static_checkpoint",
            qualifiedHardware: false,
            fallbackReason: `${reason};${fallbackSel.fallbackReason || "WEBGL2_UNAVAILABLE"}`,
            bridgeClassification: bridgeCls,
          },
        });
      }

      const cssWidth = Math.max(1, Math.round(options.width ?? canvas?.width ?? 1280));
      const cssHeight = Math.max(1, Math.round(options.height ?? canvas?.height ?? 720));
      const dpr =
        typeof options.pixelRatio === "number" && Number.isFinite(options.pixelRatio) && options.pixelRatio > 0
          ? Math.max(0.25, Math.min(4, options.pixelRatio))
          : 1;
      const bw = Math.max(1, Math.round(cssWidth * dpr));
      const bh = Math.max(1, Math.round(cssHeight * dpr));

      // Retain the qualified GPUDevice inside JenevelleWebGPUBackend (NEVER destroy on init!).
      const webgpuBackend = new JenevelleWebGPUBackend({
        canvas,
        adapter: selection.adapter,
        device: selection.device,
        context: selection.context,
        adapterClass: isQualifiedHardware ? "hardware_webgpu" : "software_webgpu",
        webgpuFactory: options.webgpuFactory ?? null,
        width: bw,
        height: bh,
        generation: 1,
      });

      return new JenevelleRuntime(canvas, {
        ...options,
        _backendMode: "webgpu",
        _webgpuBackend: webgpuBackend,
        _backendSelection: {
          ...selection,
          adapterClass: isQualifiedHardware ? "hardware_webgpu" : "software_webgpu",
          qualifiedHardware: isQualifiedHardware,
          fallbackReason: null,
          bridgeClassification: bridgeCls,
        },
      });
    }

    if (selection.backend === "webgl2" && selection.gl) {
      return new JenevelleRuntime(canvas, {
        ...options,
        _backendMode: "webgl2",
        _preselectedGl: selection.gl,
        _backendSelection: selection,
      });
    }

    return new JenevelleRuntime(canvas, {
      ...options,
      _backendMode: "static_checkpoint",
      _backendSelection: selection,
    });
  }

  static probeWebGpu(options = {}) {
    return probeWebGpu(options);
  }

  constructor(canvasOrOptions, maybeOptions = {}) {
    const { canvas, options } = unpackCreateArgs(canvasOrOptions, maybeOptions);
    const backendMode = options._backendMode || "webgl2";
    const selection = options._backendSelection || null;

    if (backendMode === "webgl2" && (!canvas || typeof canvas.getContext !== "function") && !options._preselectedGl) {
      throw new Error("JenevelleRuntime requires an HTMLCanvasElement or OffscreenCanvas");
    }

    this.canvas = canvas;
    this.backend = backendMode;
    this.adapterClass =
      selection?.adapterClass ||
      (backendMode === "static_checkpoint"
        ? "static_checkpoint"
        : backendMode === "webgpu"
          ? "hardware_webgpu"
          : "webgl2_unknown");
    this.qualifiedHardware = Boolean(selection?.qualifiedHardware);
    this.fallbackReason = selection?.fallbackReason ?? null;
    this.adapterInfo = selection?.adapterInfo ?? null;
    this.backendSelection = selection;
    this.checkpoint = selection?.checkpoint ?? (backendMode === "static_checkpoint" ? { mode: "static_checkpoint", ready: true, deterministic: true } : null);

    // Authoritative MoonBit ABI + generation & submission invariants
    this.abiConstants = getLightAbiConstants();
    this.abiDigest = this.abiConstants.abiDigest;
    this.generation = 1;
    this.frameRev = 0;
    this.lastSubmissionCrossings = 0;
    this.lastEnvelopeAdmission = null;
    this.lastRefusal = null;
    this.isContextLost = false;
    this.disposed = false;
    this.contextLossCount = 0;
    this.contextRestoreCount = 0;
    this._committedAssets = new Map();
    this._materialSlotHooks = new Map();
    this._frameTimesMs = [];
    this._customPrograms = new Set();

    // Live GPU handle tracking (buffers, textures, framebuffers, renderbuffers, vaos, programs, shaders)
    this._gpuHandles = {
      buffers: new Set(),
      textures: new Set(),
      framebuffers: new Set(),
      renderbuffers: new Set(),
      vaos: new Set(),
      programs: new Set(),
      shaders: new Set(),
    };
    this._origGlMethods = null;
    this._trackedGl = null;

    const defaultDpr =
      typeof window !== "undefined" && typeof window.devicePixelRatio === "number"
        ? Math.min(window.devicePixelRatio || 1, 2)
        : 1;
    const pixelRatio =
      typeof options.pixelRatio === "number" && Number.isFinite(options.pixelRatio) && options.pixelRatio > 0
        ? Math.max(0.25, Math.min(4, options.pixelRatio))
        : defaultDpr;

    this.cssWidth = Math.max(1, Math.round(options.width ?? canvas?.width ?? 1280));
    this.cssHeight = Math.max(1, Math.round(options.height ?? canvas?.height ?? 720));
    this.pixelRatio = pixelRatio;
    this.drawingBufferWidth = Math.max(1, Math.round(this.cssWidth * this.pixelRatio));
    this.drawingBufferHeight = Math.max(1, Math.round(this.cssHeight * this.pixelRatio));
    this.width = this.drawingBufferWidth;
    this.height = this.drawingBufferHeight;
    if (canvas) {
      canvas.width = this.drawingBufferWidth;
      canvas.height = this.drawingBufferHeight;
    }

    // Default runtime configuration (refined studio showcase defaults)
    this.bloomConfig = {
      enabled: options.bloom?.enabled ?? true,
      threshold: options.bloom?.threshold ?? 1.05,
      knee: options.bloom?.knee ?? 0.35,
      intensity: options.bloom?.intensity ?? 0.24,
      maxLuminance: options.bloom?.maxLuminance ?? 6.0,
    };
    this.tonemap = options.tonemap ?? "AgX";
    this.exposure = options.exposure ?? 1.08;
    this.vignette = options.vignette ?? 0.16;
    this.fxaa = options.fxaa ?? true;
    this.clearColor = options.clearColor ?? [0.006, 0.010, 0.022, 1.0];
    this._msaaSamplesRequested = options.msaaSamples ?? 4;
    this._preserveDrawingBuffer = options.preserveDrawingBuffer ?? true;
    this._iblOptions = options.ibl || {};

    this.shadowConfig = {
      enabled: options.shadows?.enabled ?? true,
      size: Math.max(256, Math.min(4096, (options.shadows?.size ?? 2048) | 0)),
      maxShadowLayers: Math.max(
        1,
        Math.min(MAX_SHADOW_LAYERS, (options.shadows?.maxShadowLayers ?? MAX_SHADOW_LAYERS) | 0),
      ),
      bias: options.shadows?.bias ?? 0.0008,
      normalBias: options.shadows?.normalBias ?? 0.018,
      lightSize: options.shadows?.lightSize ?? 0.24,
      pcfRadius: options.shadows?.pcfRadius ?? 1.5,
    };

    this.floorConfig = {
      enabled: options.floor?.enabled ?? true,
      y: options.floor?.y ?? 0.0,
      radius: options.floor?.radius ?? 18.0,
      color: options.floor?.color ?? [0.0015, 0.0025, 0.006],
      specular: options.floor?.specular ?? 0.42,
      reflectionStrength: options.floor?.reflectionStrength ?? 0.52,
      planarReflection: options.floor?.planarReflection ?? true,
      roughness: options.floor?.roughness ?? 0.18,
      reticleOpacity: options.floor?.reticleOpacity ?? 0.0,
      shadowOpacity: options.floor?.shadowOpacity ?? 0.72,
    };

    this.gtaoConfig = {
      enabled: options.gtao?.enabled ?? true,
      radius: options.gtao?.radius ?? 0.55,
      intensity: options.gtao?.intensity ?? 1.15,
      bias: options.gtao?.bias ?? 0.025,
    };

    this.hazeConfig = {
      enabled: options.haze?.enabled ?? false,
      strength: options.haze?.strength ?? 0.0,
      splitX: options.haze?.splitX ?? -1.0,
      near: options.haze?.near ?? 6.0,
      far: options.haze?.far ?? 26.0,
      color: options.haze?.color ?? [0.018, 0.032, 0.068],
    };

    this.iblIntensity = options.ibl?.intensity ?? 1.0;

    // Diagnostics & lighting state
    this.models = new Map();
    this.glErrors = [];
    this.drawCallsLastFrame = 0;
    this.triangleCountLastFrame = 0;
    this._shadowPassRanLastFrame = false;
    this._gtaoRanLastFrame = false;
    this._planarReflRanLastFrame = false;
    this._transmissionRanLastFrame = false;
    this._hazeActiveLastFrame = false;
    this._lastFxaa = this.fxaa;
    this.lights = DEFAULT_LIGHTS.map((l) => ({ ...l }));
    this.lastPackedLights = packLights5152({
      lights: normalizeLightsForBridge(this.lights),
      backend: this.backend,
      activeGeneration: this.generation,
      ownerGeneration: this.generation,
    });
    this.lastShadowPlan = null;
    this.lastShadowDegradations = [];

    // Authoritative MoonBit Shader Source-Digest Gate + External Pinned Manifest Registry (SWB6-037)
    this.pinnedShaderManifest = loadPinnedShaderDigests();
    this.shaderGate = new ShaderSourceGate({ strictStubCheck: true });
    this.shaderRegistry = new Map();
    this.linkedShaderDigests = {};
    this._lastFrameLinkedShaders = new Map();
    this._moonbitProgramCache = new Map();
    this._dynamicInstancedCache = new Map();
    this._prevViewProj = null;
    this._prevModelMatrices = new Map();
    this._prevSkinPalettes = new Map();
    this._lastCullingStats = {
      evaluated: 0,
      visible: 0,
      culled: 0,
      shadowEvaluated: 0,
      shadowVisible: 0,
      shadowCulled: 0,
    };
    this._lastShadowLayersRendered = 0;
    this._lastWebGpuFrameResult = null;
    this._webgpuUploadSeq = 0;
    this._populateShaderRegistry();

    // Integrated v6 Engine Subsystems
    this.scene = new JenevelleScene();
    this.raycaster = new JenevelleRaycaster();
    this.mixer = new AnimationMixer();
    this.audio = new JenevelleAudioManager();
    this.helpers = new DebugHelperOverlay();
    this.gizmo = new TransformGizmoController();
    this.inspector = new LiveSceneInspector(this);
    this.replay = new ReplayDiagnosticsEngine();
    this.assetLoader = new TransactionalAssetLoader({
      cspGuard: new OfflineCspPolicyGuard({ strict: false }),
      ...(options.assetLoader || {}),
    });
    this.shaderCache = new PipelineVariantCache({ activeGeneration: this.generation });
    this.geometry = JENEVELLE_GEOMETRY_FACTORIES;
    this.v6Modules = JENEVELLE_V6_MODULES;

    // Backend-specific GPU resource initialization
    this.gl = null;
    this.webgpuBackend = options._webgpuBackend || null;
    this.webgpuDevice = this.webgpuBackend ? this.webgpuBackend.device : null;
    this.deviceRetained = Boolean(this.webgpuBackend && this.webgpuBackend.deviceRetained);
    this.postfx = null;
    this.ibl = null;
    this.flowSystem = null;
    this.lightUbo = null;
    this.frameUbo = null;
    this.shadowMatrixUbo = null;
    this.materialUbo = null;
    this.uvTableUbo = null;
    this.objectUbo = null;
    this.pbrLightBlockIndex = -1;
    this._sharedBrdfLutTex = null;
    this._iblIrradianceCubemap = null;
    this.ltcLuts = null;
    this.ltcMatTex = null;
    this.ltcAmpTex = null;
    this.ltcLutSize = LTC_LUT_SIZE;
    this._identitySkinTex = null;
    this._skinPaletteTex = null;
    this._prevSkinPaletteTex = null;
    this._emptyMorphTex = null;
    this.blackLinearTex = null;
    this.shadowArrayTex = null;
    this.shadowArrayLayers = 0;
    this.shadowArraySize = 0;

    // Size-dependent offscreen render targets
    this.prepassFbo = null;
    this.prepassDepthTex = null;
    this.prepassNormalTex = null;
    this.viewNormalFbo = null;
    this.viewNormalTex = null;
    this.velocityFbo = null;
    this.velocityTex = null;
    this.objectIdFbo = null;
    this.objectIdTex = null;
    this.selectiveMaskFbo = null;
    this.selectiveMaskTex = null;
    this.auxDepthRb = null;
    this.aoWidth = 1;
    this.aoHeight = 1;
    this.gtaoFboA = null;
    this.gtaoTexA = null;
    this.gtaoFboB = null;
    this.gtaoTexB = null;
    this.reflWidth = 1;
    this.reflHeight = 1;
    this.reflectionFbo = null;
    this.reflectionTex = null;
    this.reflectionDepthRb = null;
    this.reflectionBlurFbo = null;
    this.reflectionBlurTex = null;
    this.transmissionFbo = null;
    this.transmissionTex = null;
    this.transmissionMaxMip = 0;

    // Validate multi-stage texture unit budgets through MoonBit bridge
    this.textureUnitBudgetValidation = {
      opaquePass: validateMultiStageUnits({
        fragUnits: 12,
        vertUnits: 0,
        maxFrag: 16,
        maxVert: 8,
        maxCombined: 24,
        hasAo: true,
        hasTransmissionCopy: false,
      }),
      transmissionPass: validateMultiStageUnits({
        fragUnits: 12,
        vertUnits: 0,
        maxFrag: 16,
        maxVert: 8,
        maxCombined: 24,
        hasAo: false,
        hasTransmissionCopy: true,
      }),
    };

    if (backendMode === "webgl2") {
      const gl =
        options._preselectedGl ||
        canvas.getContext("webgl2", {
          alpha: false,
          antialias: false, // MSAA happens in our RGBA16F linear HDR renderbuffer.
          depth: false,
          stencil: false,
          powerPreference: "high-performance",
          preserveDrawingBuffer: this._preserveDrawingBuffer,
        });
      if (!gl) {
        throw new Error("WebGL2 context unavailable");
      }
      this._initWebGl2Resources(gl);
      if (!selection) {
        this._classifyActiveWebGl2Adapter(gl);
      }
    }

    this.asyncCompiler = new AsyncShaderCompiler({
      backend: this.backend === "webgpu" ? "webgpu" : "webgl2",
      gl: this.gl,
      device: this.webgpuDevice,
    });

    // Attach canvas context-loss / restoration listeners (SWB6-032)
    this._onWebglContextLost = (ev) => {
      if (ev && typeof ev.preventDefault === "function") {
        ev.preventDefault();
      }
      this._handleContextLoss("webglcontextlost");
    };
    this._onWebglContextRestored = () => {
      this.restoreContext();
    };
    if (this.canvas && typeof this.canvas.addEventListener === "function") {
      this.canvas.addEventListener("webglcontextlost", this._onWebglContextLost, false);
      this.canvas.addEventListener("webglcontextrestored", this._onWebglContextRestored, false);
    }
  }

  _populateShaderRegistry() {
    this.shaderRegistry.clear();
    const manifest = this.pinnedShaderManifest || loadPinnedShaderDigests();
    this.pinnedShaderManifest = manifest;

    // 1. Register ALL externally pinned MoonBit production shaders from generated/shader-digests.json (zero self-hashing!)
    for (const [variantKey, pinned] of Object.entries(manifest.production || {})) {
      const record = {
        id: variantKey,
        source: "moonbit",
        role: pinned.passKind === 1 ? "depth" : pinned.passKind === 2 ? "prepass" : pinned.variantId === 0 ? "unlit" : "pbr",
        variantId: pinned.variantId,
        passKind: pinned.passKind,
        flags: pinned.flags || 0,
        variantKey,
        glslVertexSha256: pinned.glslVertexSha256,
        glslFragmentSha256: pinned.glslFragmentSha256,
        glslSha256: pinned.glslCombinedSha256,
        wgslVertexSha256: pinned.wgslVertexSha256,
        wgslFragmentSha256: pinned.wgslFragmentSha256,
        wgslSha256: pinned.wgslCombinedSha256,
        abiDigest: manifest.abiDigest || this.abiDigest,
        manifestPinned: true,
      };
      this.shaderRegistry.set(variantKey, record);
      this.shaderGate.register(`${variantKey}:vs`, {
        sha256: pinned.glslVertexSha256,
        role: "vertex",
        stage: "vertex",
      });
      this.shaderGate.register(`${variantKey}:fs`, {
        sha256: pinned.glslFragmentSha256,
        role: record.role,
        stage: "fragment",
      });
      if (pinned.wgslCombinedSha256) {
        this.shaderGate.register(`${variantKey}:wgsl`, {
          sha256: pinned.wgslCombinedSha256,
          role: record.role,
          stage: "fragment",
        });
      }
    }

    // 2. Populate canonical named MoonBit aliases and verify every emitted source against external shader-digests.json
    for (let i = 0; i < MOONBIT_PRODUCTION_VARIANTS.length; i += 1) {
      const spec = MOONBIT_PRODUCTION_VARIANTS[i];
      const emitted = emitProductionShader({
        variantId: spec.variantId,
        passKind: spec.passKind,
        flags: spec.flags || 0,
      });
      if (emitted && emitted.ok) {
        const vsPinned = verifyAgainstPinnedManifest({
          key: emitted.variantKey,
          backend: "glsl_vertex",
          source: emitted.glslVertex,
          manifest,
        });
        const fsPinned = verifyAgainstPinnedManifest({
          key: emitted.variantKey,
          backend: "glsl_fragment",
          source: emitted.glslFragment,
          manifest,
        });
        if (!vsPinned.ok || !fsPinned.ok) {
          throw new Error(
            `Pinned shader manifest mismatch for '${spec.id}' (${emitted.variantKey}): vs=${vsPinned.code || "ok"} fs=${fsPinned.code || "ok"}`,
          );
        }
        const record = {
          id: spec.id,
          source: "moonbit",
          role: spec.role,
          variantId: spec.variantId,
          passKind: spec.passKind,
          flags: spec.flags || 0,
          variantKey: emitted.variantKey,
          glslVertex: emitted.glslVertex,
          glslFragment: emitted.glslFragment,
          wgsl: emitted.wgsl,
          glslVertexSha256: vsPinned.expectedSha256,
          glslFragmentSha256: fsPinned.expectedSha256,
          glslSha256: emitted.glslSha256,
          wgslSha256: emitted.wgslSha256,
          abiDigest: emitted.abiDigest,
          manifestPinned: true,
        };
        this.shaderRegistry.set(spec.id, record);
        this.shaderRegistry.set(emitted.variantKey, record);
        this.shaderGate.register(`${spec.id}:vs`, {
          sha256: vsPinned.expectedSha256,
          role: "vertex",
          stage: "vertex",
        });
        this.shaderGate.register(`${spec.id}:fs`, {
          sha256: fsPinned.expectedSha256,
          role: spec.role,
          stage: "fragment",
        });
      }
    }
  }

  _installGpuObjectTracker(gl) {
    if (!gl || this._trackedGl === gl) return;
    this._uninstallGpuObjectTracker();
    const handles = this._gpuHandles;
    const orig = {};
    const pairs = [
      ["createBuffer", "deleteBuffer", "buffers"],
      ["createTexture", "deleteTexture", "textures"],
      ["createFramebuffer", "deleteFramebuffer", "framebuffers"],
      ["createRenderbuffer", "deleteRenderbuffer", "renderbuffers"],
      ["createVertexArray", "deleteVertexArray", "vaos"],
      ["createProgram", "deleteProgram", "programs"],
      ["createShader", "deleteShader", "shaders"],
    ];

    for (let i = 0; i < pairs.length; i += 1) {
      const [createFn, deleteFn, bucket] = pairs[i];
      if (typeof gl[createFn] === "function") {
        const rawCreate = gl[createFn].bind(gl);
        orig[createFn] = gl[createFn];
        try {
          gl[createFn] = (...args) => {
            const obj = rawCreate(...args);
            if (obj) handles[bucket].add(obj);
            return obj;
          };
        } catch (_) {
          // Non-writable host object; ignore gracefully
        }
      }
      if (typeof gl[deleteFn] === "function") {
        const rawDelete = gl[deleteFn].bind(gl);
        orig[deleteFn] = gl[deleteFn];
        try {
          gl[deleteFn] = (obj, ...rest) => {
            if (obj) handles[bucket].delete(obj);
            return rawDelete(obj, ...rest);
          };
        } catch (_) {
          // Non-writable host object; ignore gracefully
        }
      }
    }
    this._origGlMethods = orig;
    this._trackedGl = gl;
  }

  _uninstallGpuObjectTracker() {
    if (!this._trackedGl || !this._origGlMethods) return;
    const gl = this._trackedGl;
    for (const [k, fn] of Object.entries(this._origGlMethods)) {
      try {
        gl[k] = fn;
      } catch (_) {
        // Ignore non-writable host properties
      }
    }
    this._origGlMethods = null;
    this._trackedGl = null;
  }

  _classifyActiveWebGl2Adapter(gl) {
    let renderer = "";
    let vendor = "";
    try {
      const dbg = gl.getExtension("WEBGL_debug_renderer_info");
      renderer = String(
        (dbg ? gl.getParameter(dbg.UNMASKED_RENDERER_WEBGL) : gl.getParameter(gl.RENDERER)) || "",
      );
      vendor = String(
        (dbg ? gl.getParameter(dbg.UNMASKED_VENDOR_WEBGL) : gl.getParameter(gl.VENDOR)) || "",
      );
    } catch (_) {
      renderer = "";
      vendor = "";
    }
    const bridgeCls = classifyAdapter({
      vendor,
      arch: "",
      desc: renderer,
      isFallback: /swiftshader|llvmpipe|softpipe|lavapipe|warp|microsoft basic render|cpu/i.test(
        `${vendor} ${renderer}`,
      ),
      shadedOk: true,
    });
    this.qualifiedHardware = Boolean(bridgeCls.ok && bridgeCls.isHardware);
    this.adapterClass = this.qualifiedHardware ? "hardware_webgl2" : "software_webgl2";
    this.adapterInfo = {
      vendor,
      architecture: "",
      device: renderer,
      description: renderer,
      isFallbackAdapter: !this.qualifiedHardware,
    };
  }

  _rebuildIrradianceCubemap() {
    const gl = this.gl;
    if (!gl || this.isContextLost || !this.ibl) return;
    if (this._iblIrradianceCubemap) {
      gl.deleteTexture(this._iblIrradianceCubemap);
      this._iblIrradianceCubemap = null;
    }
    this._iblIrradianceCubemap = createIrradianceCubemapFromSH(gl, this.ibl.irradianceSH, 16);
    this._lastIrradianceYaw =
      this.ibl && Number.isFinite(this.ibl.prefilterBakedYaw)
        ? this.ibl.prefilterBakedYaw
        : 0.0;
  }

  _initWebGl2Resources(gl) {
    this.gl = gl;
    this._installGpuObjectTracker(gl);
    this._moonbitProgramCache.clear();
    this._dynamicInstancedCache.clear();
    this.linkedShaderDigests = {};
    this._lastFrameLinkedShaders.clear();

    // Core GPU subsystems
    this.postfx = new PostFxPipeline(gl, {
      width: this.drawingBufferWidth,
      height: this.drawingBufferHeight,
      msaaSamples: this._msaaSamplesRequested,
    });
    this.ibl = createStudioIbl(gl, this._iblOptions);
    this._sharedBrdfLutTex = this.ibl ? this.ibl.brdfLutTexture : null;
    this._rebuildIrradianceCubemap();
    this.flowSystem = new JenevelleFlowSystem(gl);

    // Fallback 1x1 textures + 256-joint identity/active skin palettes + empty morph texture
    this.whiteSrgbTex = makeSolidTexture(gl, 255, 255, 255, 255, true);
    this.whiteLinearTex = makeSolidTexture(gl, 255, 255, 255, 255, false);
    this.blackLinearTex = makeSolidTexture(gl, 0, 0, 0, 255, false);
    this.flatNormalTex = makeSolidTexture(gl, 128, 128, 255, 255, false);

    const idSkinData = createIdentitySkinPaletteData();
    this._identitySkinTex = createRgba32fTexture(gl, 4, V4_CORE_MAX_JOINTS, idSkinData);
    this._skinPaletteTex = createRgba32fTexture(gl, 4, V4_CORE_MAX_JOINTS, idSkinData);
    this._prevSkinPaletteTex = createRgba32fTexture(gl, 4, V4_CORE_MAX_JOINTS, idSkinData);
    this._skinScratchF32 = new Float32Array(V4_CORE_MAX_JOINTS * 16);
    this._emptyMorphTex = createRgba32fTexture(gl, 1, 3, new Float32Array(12));

    // Numerically-fitted Heitz 2016 64x64 RGBA16F LTC lookup textures (u_ltc_mat on unit 9, u_ltc_amp on unit 10)
    const ltc = createHeitzLtcTextures(gl, LTC_LUT_SIZE);
    this.ltcLuts = ltc;
    this.ltcMatTex = ltc.ltcMatTex;
    this.ltcAmpTex = ltc.ltcAmpTex;
    this.ltcLutSize = ltc.size;

    // Canonical MoonBit ABI UBOs (binding points 0, 2, 3, 4, 5, 6 matching v5_shader/abi.mbt!)
    this._frameUboF32 = new Float32Array(FRAME_UBO_BYTE_LENGTH / 4);
    this.frameUbo = gl.createBuffer();
    gl.bindBuffer(gl.UNIFORM_BUFFER, this.frameUbo);
    gl.bufferData(gl.UNIFORM_BUFFER, FRAME_UBO_BYTE_LENGTH, gl.DYNAMIC_DRAW);

    // Canonical 64-light 5,152-byte UBO at binding point 2 (abi.mbt:111)
    this.lightUbo = gl.createBuffer();
    gl.bindBuffer(gl.UNIFORM_BUFFER, this.lightUbo);
    const initialLightBytes =
      this.lastPackedLights && this.lastPackedLights.ok && this.lastPackedLights.bufferBytes
        ? this.lastPackedLights.bufferBytes
        : new Uint8Array(LIGHT_UBO_BYTE_LENGTH);
    gl.bufferData(gl.UNIFORM_BUFFER, initialLightBytes, gl.DYNAMIC_DRAW);
    this._lightUboScratch = new Uint8Array(LIGHT_UBO_BYTE_LENGTH);

    this._shadowMatrixUboF32 = new Float32Array(SHADOW_MATRIX_UBO_BYTE_LENGTH / 4);
    this.shadowMatrixUbo = gl.createBuffer();
    gl.bindBuffer(gl.UNIFORM_BUFFER, this.shadowMatrixUbo);
    gl.bufferData(gl.UNIFORM_BUFFER, SHADOW_MATRIX_UBO_BYTE_LENGTH, gl.DYNAMIC_DRAW);

    this._materialUboBuf = new ArrayBuffer(MATERIAL_UBO_BYTE_LENGTH);
    this._materialUboF32 = new Float32Array(this._materialUboBuf);
    this._materialUboU32 = new Uint32Array(this._materialUboBuf);
    this.materialUbo = gl.createBuffer();
    gl.bindBuffer(gl.UNIFORM_BUFFER, this.materialUbo);
    gl.bufferData(gl.UNIFORM_BUFFER, MATERIAL_UBO_BYTE_LENGTH, gl.DYNAMIC_DRAW);

    this._uvTableUboBuf = new ArrayBuffer(UV_TABLE_UBO_BYTE_LENGTH);
    this._uvTableUboF32 = new Float32Array(this._uvTableUboBuf);
    this._uvTableUboU32 = new Uint32Array(this._uvTableUboBuf);
    this.uvTableUbo = gl.createBuffer();
    gl.bindBuffer(gl.UNIFORM_BUFFER, this.uvTableUbo);
    gl.bufferData(gl.UNIFORM_BUFFER, UV_TABLE_UBO_BYTE_LENGTH, gl.DYNAMIC_DRAW);

    this._objectUboBuf = new ArrayBuffer(OBJECT_UBO_BYTE_LENGTH);
    this._objectUboF32 = new Float32Array(this._objectUboBuf);
    this._objectUboU32 = new Uint32Array(this._objectUboBuf);
    this.objectUbo = gl.createBuffer();
    gl.bindBuffer(gl.UNIFORM_BUFFER, this.objectUbo);
    gl.bufferData(gl.UNIFORM_BUFFER, OBJECT_UBO_BYTE_LENGTH, gl.DYNAMIC_DRAW);
    gl.bindBuffer(gl.UNIFORM_BUFFER, null);

    // Compile live 3D PBR, shadow, prepass, planar reflection & velocity programs strictly from MoonBit v5_shader
    // verified against external generated/shader-digests.json!
    this._pbrCoreProgRec = this._getOrCompileMoonBitProgram({ variantId: 2, passKind: 0, flags: 0 });
    this._shadowProgRec = this._getOrCompileMoonBitProgram({ variantId: 1, passKind: 1, flags: 0 });
    this._prepassProgRec = this._getOrCompileMoonBitProgram({ variantId: 1, passKind: 2, flags: 0 });
    this._planarReflProgRec = this._getOrCompileMoonBitProgram({ variantId: 1, passKind: 3, flags: 0 });
    this._velocityProgRec = this._getOrCompileMoonBitProgram({ variantId: 1, passKind: 4, flags: 0 });
    this.pbrProg = this._pbrCoreProgRec.program;
    this.shadowProg = this._shadowProgRec.program;
    this.prepassProg = this._prepassProgRec.program;

    // Compile auxiliary studio utility programs (floor, GTAO, blur, haze, view-normal, object-ID, selective mask, helpers)
    this.floorProg = this._compileAuxProgram("floor");
    this.prepassFloorProg = this._compileAuxProgram("prepass_floor");
    this.gtaoProg = this._compileAuxProgram("gtao");
    this.gtaoBlurProg = this._compileAuxProgram("gtao_blur");
    this.reflBlurProg = this._compileAuxProgram("refl_blur");
    this.depthHazeProg = this._compileAuxProgram("depth_haze");
    this.viewNormalConvertProg = this._compileAuxProgram("view_normal_convert");
    this.objectIdProg = this._compileAuxProgram("object_id");
    this.selectiveMaskProg = this._compileAuxProgram("selective_mask");
    this.helperLineProg = this._compileAuxProgram("helper_line");
    this.fullscreenVao = gl.createVertexArray();

    this._initUniformLocations();
    this._initShadowMap(1, this.shadowConfig.size);
    this._initFloorGeometry();
    this._initHelperGeometry();
    this._allocateSizeTargets(this.drawingBufferWidth, this.drawingBufferHeight);

    // MoonBit v5_parallax interop state
    this.parallaxProg = null;
    this.parallaxVao = gl.createVertexArray();
    this.parallaxFrameUbo = gl.createBuffer();
    this.parallaxLayerUbo = gl.createBuffer();
    this.parallaxLoc = { layerTex: null, skyLutTex: null };
    this._parallaxFrameScratch = new Float32Array(16);
    this._parallaxLayerScratch = new Float32Array(16);
    gl.bindBuffer(gl.UNIFORM_BUFFER, this.parallaxFrameUbo);
    gl.bufferData(gl.UNIFORM_BUFFER, 64, gl.DYNAMIC_DRAW);
    gl.bindBuffer(gl.UNIFORM_BUFFER, this.parallaxLayerUbo);
    gl.bufferData(gl.UNIFORM_BUFFER, 64, gl.DYNAMIC_DRAW);
    gl.bindBuffer(gl.UNIFORM_BUFFER, null);

    this._drainGlErrors("init");
  }

  _compileAuxProgram(name) {
    const spec = STUDIO_AUX_SHADERS[name];
    if (!spec) {
      throw new Error(`Unknown auxiliary studio shader: ${name}`);
    }
    return linkGlProgram(this.gl, spec.vs, spec.fs, `studio:${name}`);
  }

  _getOrCompileMoonBitProgram(spec) {
    const variantId = spec.variantId | 0;
    const passKind = spec.passKind | 0;
    let flags = spec.flags !== undefined ? spec.flags | 0 : 0;
    if (spec.alphaMode !== undefined) flags = (flags & ~3) | (spec.alphaMode & 3);
    if (spec.doubleSided) flags |= 4;
    if (spec.skinned) flags |= 8;
    if (spec.morphed) flags |= 16;
    if (spec.instanced) flags |= 32;
    if (spec.enableClipPlane) flags |= 64;

    const cacheKey = `v${variantId}:p${passKind}:f${flags}`;
    const cached = this._moonbitProgramCache.get(cacheKey);
    if (cached) return cached;

    if ((flags & ~127) !== 0) {
      const refusal = {
        ok: false,
        refused: true,
        code: "PINNED_SHADER_MANIFEST_MISSING",
        variantKey: cacheKey,
        gpuCallsPermitted: 0,
        gpuCallsIssued: 0,
      };
      this.lastRefusal = refusal;
      const err = new Error(
        `Pinned shader-digests.json verification refused unlisted flag combination '${cacheKey}'`,
      );
      err.code = "PINNED_SHADER_MANIFEST_MISSING";
      err.gpuCallsPermitted = 0;
      err.refusal = refusal;
      throw err;
    }

    const emitted = emitProductionShader({ variantId, passKind, flags });
    if (!emitted || !emitted.ok) {
      const refusal = {
        ok: false,
        refused: true,
        code: "PINNED_SHADER_MANIFEST_MISSING",
        variantKey: cacheKey,
        gpuCallsPermitted: 0,
        gpuCallsIssued: 0,
      };
      this.lastRefusal = refusal;
      const err = new Error(
        `MoonBit emitProductionShader refused ${cacheKey}: ${emitted?.error || emitted?.code || "unknown error"}`,
      );
      err.code = "PINNED_SHADER_MANIFEST_MISSING";
      err.gpuCallsPermitted = 0;
      err.refusal = refusal;
      throw err;
    }

    // Strict external shader-digests.json verification for BOTH vertex and fragment stages
    // BEFORE calling gl.createShader or gl.createProgram (zero unpinned fallback path).
    const manifest = this.pinnedShaderManifest || loadPinnedShaderDigests();
    const vsCheck = verifyAgainstPinnedManifest({
      key: emitted.variantKey,
      backend: "glsl_vertex",
      source: emitted.glslVertex,
      manifest,
    });
    const fsCheck = verifyAgainstPinnedManifest({
      key: emitted.variantKey,
      backend: "glsl_fragment",
      source: emitted.glslFragment,
      manifest,
    });
    if (!vsCheck.ok || !vsCheck.valid || !fsCheck.ok || !fsCheck.valid) {
      const isMissing =
        vsCheck.code === "PINNED_SHADER_KEY_UNKNOWN" ||
        fsCheck.code === "PINNED_SHADER_KEY_UNKNOWN";
      const code = isMissing
        ? "PINNED_SHADER_MANIFEST_MISSING"
        : "PINNED_SHADER_MANIFEST_MISMATCH";
      const refusal = {
        ok: false,
        refused: true,
        code,
        variantKey: emitted.variantKey,
        vsCode: vsCheck.code || null,
        fsCode: fsCheck.code || null,
        gpuCallsPermitted: 0,
        gpuCallsIssued: 0,
      };
      this.lastRefusal = refusal;
      const err = new Error(
        `Pinned shader-digests.json verification refused '${emitted.variantKey}': vs=${vsCheck.code || "ok"} fs=${fsCheck.code || "ok"}`,
      );
      err.code = code;
      err.gpuCallsPermitted = 0;
      err.refusal = refusal;
      throw err;
    }

    const gl = this.gl;
    const prog = linkGlProgram(gl, emitted.glslVertex, emitted.glslFragment, emitted.variantKey);

    // Bind every canonical MoonBit ABI UBO block to its exact v5_shader/abi.mbt binding point!
    const uboBindings = [
      ["FrameUbo", FRAME_UBO_BINDING_POINT],
      ["LightBuffer", LIGHT_UBO_BINDING_POINT],
      ["ShadowMatrixUbo", SHADOW_MATRIX_UBO_BINDING_POINT],
      ["MaterialUbo", MATERIAL_UBO_BINDING_POINT],
      ["UvTableUbo", UV_TABLE_UBO_BINDING_POINT],
      ["ObjectUbo", OBJECT_UBO_BINDING_POINT],
    ];
    for (let i = 0; i < uboBindings.length; i += 1) {
      const [blockName, point] = uboBindings[i];
      const idx = gl.getUniformBlockIndex(prog, blockName);
      if (idx !== gl.INVALID_INDEX && idx !== -1 && idx !== undefined) {
        gl.uniformBlockBinding(prog, idx, point);
      }
    }

    // Bind every declared fragment sampler to its exact @glsl_unit N and vertex samplers to 16..18
    gl.useProgram(prog);
    const declaredSamplers = parseGlslDeclaredSamplers(emitted.glslFragment);
    const materialSamplers = [];
    const globalSamplers = {
      ltcMatUnit: -1,
      ltcAmpUnit: -1,
      iblIrradianceUnit: -1,
      iblPmremUnit: -1,
      iblBrdfUnit: -1,
      shadowArrayUnit: -1,
      ssaoUnit: -1,
      opaqueSnapshotUnit: -1,
    };
    for (let i = 0; i < declaredSamplers.length; i += 1) {
      const s = declaredSamplers[i];
      const loc = gl.getUniformLocation(prog, s.name);
      if (loc !== null) {
        gl.uniform1i(loc, s.unit);
      }
      if (s.name === "u_ltc_mat") globalSamplers.ltcMatUnit = s.unit;
      else if (s.name === "u_ltc_amp") globalSamplers.ltcAmpUnit = s.unit;
      else if (s.name === "u_ibl_irradiance") globalSamplers.iblIrradianceUnit = s.unit;
      else if (s.name === "u_ibl_pmrem") globalSamplers.iblPmremUnit = s.unit;
      else if (s.name === "u_ibl_brdf_lut") globalSamplers.iblBrdfUnit = s.unit;
      else if (s.name === "u_shadow_depth_array") globalSamplers.shadowArrayUnit = s.unit;
      else if (s.name === "u_ssao_result") globalSamplers.ssaoUnit = s.unit;
      else if (s.name === "u_opaque_snapshot") globalSamplers.opaqueSnapshotUnit = s.unit;
      else materialSamplers.push(s);
    }

    const skinLoc = gl.getUniformLocation(prog, "u_skin_joint_tex");
    if (skinLoc !== null) gl.uniform1i(skinLoc, SKIN_JOINT_TEX_UNIT);
    const prevSkinLoc = gl.getUniformLocation(prog, "u_prev_skin_joint_tex");
    if (prevSkinLoc !== null) gl.uniform1i(prevSkinLoc, PREV_SKIN_JOINT_TEX_UNIT);
    const morphLoc = gl.getUniformLocation(prog, "u_morph_delta_tex");
    if (morphLoc !== null) gl.uniform1i(morphLoc, MORPH_DELTA_TEX_UNIT);
    gl.useProgram(null);

    const rec = {
      cacheKey,
      variantId,
      passKind,
      flags,
      variantKey: emitted.variantKey,
      program: prog,
      glslVertexSha256: vsCheck.expectedSha256,
      glslFragmentSha256: fsCheck.expectedSha256,
      glslSha256: emitted.glslSha256,
      abiDigest: emitted.abiDigest || this.abiDigest,
      manifestVerified: true,
      skinned: (flags & 8) !== 0,
      morphed: (flags & 16) !== 0,
      instanced: (flags & 32) !== 0,
      materialSamplers,
      globalSamplers,
    };
    this._moonbitProgramCache.set(cacheKey, rec);
    this.linkedShaderDigests[emitted.variantKey] = {
      variantKey: emitted.variantKey,
      variantId,
      passKind,
      flags,
      glslVertexSha256: vsCheck.expectedSha256,
      glslFragmentSha256: fsCheck.expectedSha256,
      glslSha256: emitted.glslSha256,
      manifestVerified: true,
      abiDigest: rec.abiDigest,
    };
    return rec;
  }

  _initUniformLocations() {
    const gl = this.gl;
    const p = this.pbrProg;
    this.pbrLightBlockIndex =
      p && typeof gl.getUniformBlockIndex === "function"
        ? gl.getUniformBlockIndex(p, "LightBuffer")
        : -1;
    if (
      p &&
      this.pbrLightBlockIndex !== gl.INVALID_INDEX &&
      this.pbrLightBlockIndex !== -1 &&
      this.pbrLightBlockIndex !== undefined &&
      typeof gl.uniformBlockBinding === "function"
    ) {
      gl.uniformBlockBinding(p, this.pbrLightBlockIndex, LIGHT_UBO_BINDING_POINT);
    }

    const fp = this.floorProg;
    this.floorLoc = {
      viewProj: gl.getUniformLocation(fp, "u_viewProj"),
      lightViewProj: gl.getUniformLocation(fp, "u_lightViewProj"),
      floorY: gl.getUniformLocation(fp, "u_floorY"),
      floorExtent: gl.getUniformLocation(fp, "u_floorExtent"),
      cameraPos: gl.getUniformLocation(fp, "u_cameraPos"),
      viewport: gl.getUniformLocation(fp, "u_viewport"),
      floorColor: gl.getUniformLocation(fp, "u_floorColor"),
      floorRadius: gl.getUniformLocation(fp, "u_floorRadius"),
      floorRoughness: gl.getUniformLocation(fp, "u_floorRoughness"),
      floorSpecular: gl.getUniformLocation(fp, "u_floorSpecular"),
      reflectionStrength: gl.getUniformLocation(fp, "u_reflectionStrength"),
      planarEnabled: gl.getUniformLocation(fp, "u_planarEnabled"),
      reticleOpacity: gl.getUniformLocation(fp, "u_reticleOpacity"),
      shadowOpacity: gl.getUniformLocation(fp, "u_shadowOpacity"),
      iblIntensity: gl.getUniformLocation(fp, "u_iblIntensity"),
      iblMaxMip: gl.getUniformLocation(fp, "u_iblMaxMip"),
      gtaoEnabled: gl.getUniformLocation(fp, "u_gtaoEnabled"),
      shadowsEnabled: gl.getUniformLocation(fp, "u_shadowsEnabled"),
      shadowBias: gl.getUniformLocation(fp, "u_shadowBias"),
      shadowTexelSize: gl.getUniformLocation(fp, "u_shadowTexelSize"),
      shadowPcssParams: gl.getUniformLocation(fp, "u_shadowPcssParams"),
      hazeParams: gl.getUniformLocation(fp, "u_hazeParams"),
      hazeColor: gl.getUniformLocation(fp, "u_hazeColor"),
      prefilterMap: gl.getUniformLocation(fp, "u_prefilterMap"),
      shadowMap: gl.getUniformLocation(fp, "u_shadowMap"),
      gtaoTex: gl.getUniformLocation(fp, "u_gtaoTex"),
      reflectionTex: gl.getUniformLocation(fp, "u_reflectionTex"),
      ltcAmp: gl.getUniformLocation(fp, "u_ltcAmp"),
    };

    const pfp = this.prepassFloorProg;
    this.prepassFloorLoc = {
      viewProj: gl.getUniformLocation(pfp, "u_viewProj"),
      floorY: gl.getUniformLocation(pfp, "u_floorY"),
      floorExtent: gl.getUniformLocation(pfp, "u_floorExtent"),
      floorRoughness: gl.getUniformLocation(pfp, "u_floorRoughness"),
    };

    const gp = this.gtaoProg;
    this.gtaoLoc = {
      depthTex: gl.getUniformLocation(gp, "u_depthTex"),
      normalTex: gl.getUniformLocation(gp, "u_normalTex"),
      invProj: gl.getUniformLocation(gp, "u_invProj"),
      viewNormalMat: gl.getUniformLocation(gp, "u_viewNormalMat"),
      projScale: gl.getUniformLocation(gp, "u_projScale"),
      aoInvRes: gl.getUniformLocation(gp, "u_aoInvRes"),
      radius: gl.getUniformLocation(gp, "u_radius"),
      intensity: gl.getUniformLocation(gp, "u_intensity"),
      bias: gl.getUniformLocation(gp, "u_bias"),
    };

    const gbp = this.gtaoBlurProg;
    this.gtaoBlurLoc = {
      aoTex: gl.getUniformLocation(gbp, "u_aoTex"),
      depthTex: gl.getUniformLocation(gbp, "u_depthTex"),
      invProj: gl.getUniformLocation(gbp, "u_invProj"),
      texelStep: gl.getUniformLocation(gbp, "u_texelStep"),
    };

    const rbp = this.reflBlurProg;
    this.reflBlurLoc = {
      src: gl.getUniformLocation(rbp, "u_src"),
      texelStep: gl.getUniformLocation(rbp, "u_texelStep"),
    };

    const hp = this.depthHazeProg;
    this.depthHazeLoc = {
      depthTex: gl.getUniformLocation(hp, "u_depthTex"),
      invViewProj: gl.getUniformLocation(hp, "u_invViewProj"),
      cameraPos: gl.getUniformLocation(hp, "u_cameraPos"),
      hazeParams: gl.getUniformLocation(hp, "u_hazeParams"),
      hazeColor: gl.getUniformLocation(hp, "u_hazeColor"),
    };

    const vnp = this.viewNormalConvertProg;
    this.viewNormalConvertLoc = {
      worldNormalTex: gl.getUniformLocation(vnp, "u_worldNormalTex"),
      depthTex: gl.getUniformLocation(vnp, "u_depthTex"),
      viewNormalMat: gl.getUniformLocation(vnp, "u_viewNormalMat"),
    };

    const bindDeformedAuxUbos = (prog) => {
      const fIdx = gl.getUniformBlockIndex(prog, "FrameUbo");
      if (fIdx !== gl.INVALID_INDEX && fIdx !== -1) gl.uniformBlockBinding(prog, fIdx, FRAME_UBO_BINDING_POINT);
      const oIdx = gl.getUniformBlockIndex(prog, "ObjectUbo");
      if (oIdx !== gl.INVALID_INDEX && oIdx !== -1) gl.uniformBlockBinding(prog, oIdx, OBJECT_UBO_BINDING_POINT);
      gl.useProgram(prog);
      const sLoc = gl.getUniformLocation(prog, "u_skin_joint_tex");
      if (sLoc !== null) gl.uniform1i(sLoc, SKIN_JOINT_TEX_UNIT);
      const mLoc = gl.getUniformLocation(prog, "u_morph_delta_tex");
      if (mLoc !== null) gl.uniform1i(mLoc, MORPH_DELTA_TEX_UNIT);
      gl.useProgram(null);
    };
    bindDeformedAuxUbos(this.objectIdProg);
    bindDeformedAuxUbos(this.selectiveMaskProg);
    this.objectIdLoc = {
      objectIdEncoded: gl.getUniformLocation(this.objectIdProg, "u_objectIdEncoded"),
    };
    this.selectiveMaskLoc = {
      maskWeight: gl.getUniformLocation(this.selectiveMaskProg, "u_maskWeight"),
    };
    this.helperLineLoc = {
      viewProj: gl.getUniformLocation(this.helperLineProg, "u_viewProj"),
    };
  }

  _initShadowMap(layers = 1, size = this.shadowConfig.size) {
    const gl = this.gl;
    const targetLayers = Math.max(1, Math.min(MAX_SHADOW_LAYERS, layers | 0));
    const targetSize = Math.max(256, Math.min(4096, size | 0));
    if (
      this.shadowArrayTex &&
      this.shadowFbo &&
      this.shadowArrayLayers === targetLayers &&
      this.shadowArraySize === targetSize
    ) {
      return;
    }
    if (this.shadowArrayTex) gl.deleteTexture(this.shadowArrayTex);
    if (this.shadowFbo) gl.deleteFramebuffer(this.shadowFbo);

    this.shadowArrayTex = gl.createTexture();
    this.shadowTex = this.shadowArrayTex;
    this.shadowArrayLayers = targetLayers;
    this.shadowArraySize = targetSize;

    gl.bindTexture(gl.TEXTURE_2D_ARRAY, this.shadowArrayTex);
    gl.texStorage3D(gl.TEXTURE_2D_ARRAY, 1, gl.DEPTH_COMPONENT24, targetSize, targetSize, targetLayers);
    gl.texParameteri(gl.TEXTURE_2D_ARRAY, gl.TEXTURE_MIN_FILTER, gl.LINEAR);
    gl.texParameteri(gl.TEXTURE_2D_ARRAY, gl.TEXTURE_MAG_FILTER, gl.LINEAR);
    gl.texParameteri(gl.TEXTURE_2D_ARRAY, gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE);
    gl.texParameteri(gl.TEXTURE_2D_ARRAY, gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE);
    gl.texParameteri(gl.TEXTURE_2D_ARRAY, gl.TEXTURE_COMPARE_MODE, gl.COMPARE_REF_TO_TEXTURE);
    gl.texParameteri(gl.TEXTURE_2D_ARRAY, gl.TEXTURE_COMPARE_FUNC, gl.LEQUAL);
    gl.bindTexture(gl.TEXTURE_2D_ARRAY, null);

    this.shadowFbo = gl.createFramebuffer();
    gl.bindFramebuffer(gl.FRAMEBUFFER, this.shadowFbo);
    gl.framebufferTextureLayer(
      gl.FRAMEBUFFER,
      gl.DEPTH_ATTACHMENT,
      this.shadowArrayTex,
      0,
      0,
    );
    gl.drawBuffers([gl.NONE]);
    gl.readBuffer(gl.NONE);
    const status = gl.checkFramebufferStatus(gl.FRAMEBUFFER);
    if (status !== gl.FRAMEBUFFER_COMPLETE) {
      this.shadowConfig.enabled = false;
    }
    gl.bindFramebuffer(gl.FRAMEBUFFER, null);
  }

  _initHelperGeometry() {
    const gl = this.gl;
    this._helperVao = gl.createVertexArray();
    this._helperPosVbo = gl.createBuffer();
    this._helperColVbo = gl.createBuffer();
    gl.bindVertexArray(this._helperVao);
    gl.bindBuffer(gl.ARRAY_BUFFER, this._helperPosVbo);
    gl.enableVertexAttribArray(0);
    gl.vertexAttribPointer(0, 3, gl.FLOAT, false, 0, 0);
    gl.bindBuffer(gl.ARRAY_BUFFER, this._helperColVbo);
    gl.enableVertexAttribArray(1);
    gl.vertexAttribPointer(1, 3, gl.FLOAT, false, 0, 0);
    gl.bindVertexArray(null);
    gl.bindBuffer(gl.ARRAY_BUFFER, null);
  }

  _initFloorGeometry() {
    const gl = this.gl;
    const quad = new Float32Array([
      -1, -1, 1, -1, -1, 1,
      -1, 1, 1, -1, 1, 1,
    ]);
    this.floorVao = gl.createVertexArray();
    this.floorVbo = gl.createBuffer();
    gl.bindVertexArray(this.floorVao);
    gl.bindBuffer(gl.ARRAY_BUFFER, this.floorVbo);
    gl.bufferData(gl.ARRAY_BUFFER, quad, gl.STATIC_DRAW);
    gl.enableVertexAttribArray(0);
    gl.vertexAttribPointer(0, 2, gl.FLOAT, false, 0, 0);
    gl.bindVertexArray(null);
    gl.bindBuffer(gl.ARRAY_BUFFER, null);
  }

  _freeSizeTargets() {
    const gl = this.gl;
    if (!gl || this.isContextLost) return;
    if (this.prepassFbo) gl.deleteFramebuffer(this.prepassFbo);
    if (this.prepassDepthTex) gl.deleteTexture(this.prepassDepthTex);
    if (this.prepassNormalTex) gl.deleteTexture(this.prepassNormalTex);
    if (this.viewNormalFbo) gl.deleteFramebuffer(this.viewNormalFbo);
    if (this.viewNormalTex) gl.deleteTexture(this.viewNormalTex);
    if (this.velocityFbo) gl.deleteFramebuffer(this.velocityFbo);
    if (this.velocityTex) gl.deleteTexture(this.velocityTex);
    if (this.objectIdFbo) gl.deleteFramebuffer(this.objectIdFbo);
    if (this.objectIdTex) gl.deleteTexture(this.objectIdTex);
    if (this.selectiveMaskFbo) gl.deleteFramebuffer(this.selectiveMaskFbo);
    if (this.selectiveMaskTex) gl.deleteTexture(this.selectiveMaskTex);
    if (this.auxDepthRb) gl.deleteRenderbuffer(this.auxDepthRb);
    if (this.gtaoFboA) gl.deleteFramebuffer(this.gtaoFboA);
    if (this.gtaoTexA) gl.deleteTexture(this.gtaoTexA);
    if (this.gtaoFboB) gl.deleteFramebuffer(this.gtaoFboB);
    if (this.gtaoTexB) gl.deleteTexture(this.gtaoTexB);
    if (this.reflectionFbo) gl.deleteFramebuffer(this.reflectionFbo);
    if (this.reflectionTex) gl.deleteTexture(this.reflectionTex);
    if (this.reflectionDepthRb) gl.deleteRenderbuffer(this.reflectionDepthRb);
    if (this.reflectionBlurFbo) gl.deleteFramebuffer(this.reflectionBlurFbo);
    if (this.reflectionBlurTex) gl.deleteTexture(this.reflectionBlurTex);
    if (this.transmissionFbo) gl.deleteFramebuffer(this.transmissionFbo);
    if (this.transmissionTex) gl.deleteTexture(this.transmissionTex);

    this.prepassFbo = null;
    this.prepassDepthTex = null;
    this.prepassNormalTex = null;
    this.viewNormalFbo = null;
    this.viewNormalTex = null;
    this.velocityFbo = null;
    this.velocityTex = null;
    this.objectIdFbo = null;
    this.objectIdTex = null;
    this.selectiveMaskFbo = null;
    this.selectiveMaskTex = null;
    this.auxDepthRb = null;
    this.gtaoFboA = null;
    this.gtaoTexA = null;
    this.gtaoFboB = null;
    this.gtaoTexB = null;
    this.reflectionFbo = null;
    this.reflectionTex = null;
    this.reflectionDepthRb = null;
    this.reflectionBlurFbo = null;
    this.reflectionBlurTex = null;
    this.transmissionFbo = null;
    this.transmissionTex = null;
  }

  _allocateSizeTargets(w, h) {
    const gl = this.gl;
    this._freeSizeTargets();

    const hdrInternal = this.postfx.hdrInternalFormat;
    const hdrType = this.postfx.hdrType;

    // 1. Depth (DEPTH_COMPONENT24) + View-Space Normal (RGBA16F/RGBA8) Prepass
    this.prepassDepthTex = createTargetTex(
      gl,
      w,
      h,
      gl.DEPTH_COMPONENT24,
      gl.DEPTH_COMPONENT,
      gl.UNSIGNED_INT,
      gl.NEAREST,
      false,
    );
    this.prepassNormalTex = createTargetTex(
      gl,
      w,
      h,
      hdrInternal,
      gl.RGBA,
      hdrType,
      gl.NEAREST,
      false,
    );
    this.prepassFbo = gl.createFramebuffer();
    gl.bindFramebuffer(gl.FRAMEBUFFER, this.prepassFbo);
    gl.framebufferTexture2D(
      gl.FRAMEBUFFER,
      gl.COLOR_ATTACHMENT0,
      gl.TEXTURE_2D,
      this.prepassNormalTex,
      0,
    );
    gl.framebufferTexture2D(
      gl.FRAMEBUFFER,
      gl.DEPTH_ATTACHMENT,
      gl.TEXTURE_2D,
      this.prepassDepthTex,
      0,
    );

    // 2. Half-res GTAO + Bilateral Denoise ping-pong targets (RGBA8 LINEAR)
    this.aoWidth = Math.max(1, Math.ceil(w * 0.5));
    this.aoHeight = Math.max(1, Math.ceil(h * 0.5));
    this.gtaoTexA = createTargetTex(
      gl,
      this.aoWidth,
      this.aoHeight,
      gl.RGBA8,
      gl.RGBA,
      gl.UNSIGNED_BYTE,
      gl.LINEAR,
      false,
    );
    this.gtaoTexB = createTargetTex(
      gl,
      this.aoWidth,
      this.aoHeight,
      gl.RGBA8,
      gl.RGBA,
      gl.UNSIGNED_BYTE,
      gl.LINEAR,
      false,
    );
    this.gtaoFboA = gl.createFramebuffer();
    gl.bindFramebuffer(gl.FRAMEBUFFER, this.gtaoFboA);
    gl.framebufferTexture2D(gl.FRAMEBUFFER, gl.COLOR_ATTACHMENT0, gl.TEXTURE_2D, this.gtaoTexA, 0);
    this.gtaoFboB = gl.createFramebuffer();
    gl.bindFramebuffer(gl.FRAMEBUFFER, this.gtaoFboB);
    gl.framebufferTexture2D(gl.FRAMEBUFFER, gl.COLOR_ATTACHMENT0, gl.TEXTURE_2D, this.gtaoTexB, 0);

    // 3. Half-res Planar Floor Reflection (RGBA16F + DEPTH24_STENCIL8 + blur ping-pong)
    this.reflWidth = Math.max(1, Math.ceil(w * 0.5));
    this.reflHeight = Math.max(1, Math.ceil(h * 0.5));
    this.reflectionTex = createTargetTex(
      gl,
      this.reflWidth,
      this.reflHeight,
      hdrInternal,
      gl.RGBA,
      hdrType,
      gl.LINEAR,
      false,
    );
    this.reflectionBlurTex = createTargetTex(
      gl,
      this.reflWidth,
      this.reflHeight,
      hdrInternal,
      gl.RGBA,
      hdrType,
      gl.LINEAR,
      false,
    );
    this.reflectionDepthRb = gl.createRenderbuffer();
    gl.bindRenderbuffer(gl.RENDERBUFFER, this.reflectionDepthRb);
    gl.renderbufferStorage(
      gl.RENDERBUFFER,
      gl.DEPTH24_STENCIL8,
      this.reflWidth,
      this.reflHeight,
    );
    this.reflectionFbo = gl.createFramebuffer();
    gl.bindFramebuffer(gl.FRAMEBUFFER, this.reflectionFbo);
    gl.framebufferTexture2D(
      gl.FRAMEBUFFER,
      gl.COLOR_ATTACHMENT0,
      gl.TEXTURE_2D,
      this.reflectionTex,
      0,
    );
    gl.framebufferRenderbuffer(
      gl.FRAMEBUFFER,
      gl.DEPTH_STENCIL_ATTACHMENT,
      gl.RENDERBUFFER,
      this.reflectionDepthRb,
    );
    this.reflectionBlurFbo = gl.createFramebuffer();
    gl.bindFramebuffer(gl.FRAMEBUFFER, this.reflectionBlurFbo);
    gl.framebufferTexture2D(
      gl.FRAMEBUFFER,
      gl.COLOR_ATTACHMENT0,
      gl.TEXTURE_2D,
      this.reflectionBlurTex,
      0,
    );

    // 4. Full-res Mipped Opaque Copy for Screen-Space Transmission
    this.transmissionTex = createTargetTex(
      gl,
      w,
      h,
      hdrInternal,
      gl.RGBA,
      hdrType,
      gl.LINEAR,
      true,
    );
    this.transmissionMaxMip = Math.max(1, Math.floor(Math.log2(Math.max(w, h))));
    this.transmissionFbo = gl.createFramebuffer();
    gl.bindFramebuffer(gl.FRAMEBUFFER, this.transmissionFbo);
    gl.framebufferTexture2D(
      gl.FRAMEBUFFER,
      gl.COLOR_ATTACHMENT0,
      gl.TEXTURE_2D,
      this.transmissionTex,
      0,
    );

    // 5. Full-res Velocity (RGBA16F), Stable Object-ID (RGBA16F/RGBA8), View-Space Normal (SSR), & Selective Bloom Mask
    this.auxDepthRb = gl.createRenderbuffer();
    gl.bindRenderbuffer(gl.RENDERBUFFER, this.auxDepthRb);
    gl.renderbufferStorage(gl.RENDERBUFFER, gl.DEPTH_COMPONENT24, w, h);

    this.velocityTex = createTargetTex(gl, w, h, hdrInternal, gl.RGBA, hdrType, gl.NEAREST, false);
    this.velocityFbo = gl.createFramebuffer();
    gl.bindFramebuffer(gl.FRAMEBUFFER, this.velocityFbo);
    gl.framebufferTexture2D(gl.FRAMEBUFFER, gl.COLOR_ATTACHMENT0, gl.TEXTURE_2D, this.velocityTex, 0);
    gl.framebufferRenderbuffer(gl.FRAMEBUFFER, gl.DEPTH_ATTACHMENT, gl.RENDERBUFFER, this.auxDepthRb);

    this.objectIdTex = createTargetTex(gl, w, h, hdrInternal, gl.RGBA, hdrType, gl.NEAREST, false);
    this.objectIdFbo = gl.createFramebuffer();
    gl.bindFramebuffer(gl.FRAMEBUFFER, this.objectIdFbo);
    gl.framebufferTexture2D(gl.FRAMEBUFFER, gl.COLOR_ATTACHMENT0, gl.TEXTURE_2D, this.objectIdTex, 0);
    gl.framebufferRenderbuffer(gl.FRAMEBUFFER, gl.DEPTH_ATTACHMENT, gl.RENDERBUFFER, this.auxDepthRb);

    this.viewNormalTex = createTargetTex(gl, w, h, hdrInternal, gl.RGBA, hdrType, gl.NEAREST, false);
    this.viewNormalFbo = gl.createFramebuffer();
    gl.bindFramebuffer(gl.FRAMEBUFFER, this.viewNormalFbo);
    gl.framebufferTexture2D(gl.FRAMEBUFFER, gl.COLOR_ATTACHMENT0, gl.TEXTURE_2D, this.viewNormalTex, 0);

    this.selectiveMaskTex = createTargetTex(gl, w, h, gl.RGBA8, gl.RGBA, gl.UNSIGNED_BYTE, gl.LINEAR, false);
    this.selectiveMaskFbo = gl.createFramebuffer();
    gl.bindFramebuffer(gl.FRAMEBUFFER, this.selectiveMaskFbo);
    gl.framebufferTexture2D(gl.FRAMEBUFFER, gl.COLOR_ATTACHMENT0, gl.TEXTURE_2D, this.selectiveMaskTex, 0);
    gl.framebufferRenderbuffer(gl.FRAMEBUFFER, gl.DEPTH_ATTACHMENT, gl.RENDERBUFFER, this.auxDepthRb);

    gl.bindRenderbuffer(gl.RENDERBUFFER, null);
    gl.bindFramebuffer(gl.FRAMEBUFFER, null);
  }

  _drainGlErrors(phase) {
    const gl = this.gl;
    if (!gl || this.isContextLost || typeof gl.getError !== "function") return;
    let err = gl.getError();
    let guard = 0;
    while (err !== gl.NO_ERROR && guard < 16) {
      this.glErrors.push(`${phase}:0x${err.toString(16)}`);
      err = gl.getError();
      guard += 1;
    }
  }

  resize(cssWidth, cssHeight, pixelRatio = this.pixelRatio) {
    const cw = Math.max(1, Math.round(cssWidth));
    const ch = Math.max(1, Math.round(cssHeight));
    const dpr =
      typeof pixelRatio === "number" && Number.isFinite(pixelRatio) && pixelRatio > 0
        ? Math.max(0.25, Math.min(4, pixelRatio))
        : this.pixelRatio;
    const bw = Math.max(1, Math.round(cw * dpr));
    const bh = Math.max(1, Math.round(ch * dpr));

    this.cssWidth = cw;
    this.cssHeight = ch;
    this.pixelRatio = dpr;
    if (bw === this.drawingBufferWidth && bh === this.drawingBufferHeight) return;

    this.drawingBufferWidth = bw;
    this.drawingBufferHeight = bh;
    this.width = bw;
    this.height = bh;
    if (this.canvas) {
      this.canvas.width = bw;
      this.canvas.height = bh;
    }
    if (this.webgpuBackend) {
      this.webgpuBackend.width = bw;
      this.webgpuBackend.height = bh;
    }
    if (this.gl && !this.isContextLost && !this.disposed) {
      if (this.postfx) this.postfx.resize(bw, bh);
      this._allocateSizeTargets(bw, bh);
      this._drainGlErrors("resize");
    }
  }

  setEnvironmentEquirect(float32Rgba, width, height, options = {}) {
    if (this.disposed) {
      return makeTypedRefusal("RUNTIME_DISPOSED", "Cannot set environment on a disposed runtime", {
        generation: this.generation,
      });
    }
    const dataCopy =
      float32Rgba instanceof Float32Array ? new Float32Array(float32Rgba) : float32Rgba;
    this._committedAssets.set("environment", {
      kind: "env_equirect",
      data: dataCopy,
      width,
      height,
      options: { ...options },
      generation: this.generation,
    });
    if (!this.gl || this.isContextLost) {
      return {
        ok: true,
        source: "equirect",
        width,
        height,
        deferredUntilRestore: this.isContextLost,
        backend: this.backend,
      };
    }
    const prevIbl = this.ibl;
    const nextIbl = createEquirectIbl(this.gl, float32Rgba, width, height, {
      ...options,
      existingBrdfLut: prevIbl ? prevIbl.brdfLutTexture : this._sharedBrdfLutTex,
    });
    if (prevIbl && prevIbl.prefilterCubemap) {
      this.gl.deleteTexture(prevIbl.prefilterCubemap);
    }
    this.ibl = nextIbl;
    this._rebuildIrradianceCubemap();
    this._drainGlErrors("setEnvironmentEquirect");
    return nextIbl;
  }

  setEnvironmentStudio(options = {}) {
    if (this.disposed) {
      return makeTypedRefusal("RUNTIME_DISPOSED", "Cannot set environment on a disposed runtime", {
        generation: this.generation,
      });
    }
    this._committedAssets.set("environment", {
      kind: "env_studio",
      options: { ...options },
      generation: this.generation,
    });
    if (!this.gl || this.isContextLost) {
      return {
        ok: true,
        source: "studio_room",
        deferredUntilRestore: this.isContextLost,
        backend: this.backend,
      };
    }
    const prevIbl = this.ibl;
    const nextIbl = createStudioIbl(this.gl, {
      ...options,
      existingBrdfLut: prevIbl ? prevIbl.brdfLutTexture : this._sharedBrdfLutTex,
    });
    if (prevIbl && prevIbl.prefilterCubemap) {
      this.gl.deleteTexture(prevIbl.prefilterCubemap);
    }
    this.ibl = nextIbl;
    this._rebuildIrradianceCubemap();
    this._drainGlErrors("setEnvironmentStudio");
    return nextIbl;
  }

  loadHdrEnvironmentBytes(bytes, options = {}) {
    if (this.disposed) {
      return makeTypedRefusal("RUNTIME_DISPOSED", "Cannot load HDR environment on a disposed runtime", {
        generation: this.generation,
      });
    }
    const u8 =
      bytes instanceof Uint8Array
        ? bytes
        : bytes instanceof ArrayBuffer
          ? new Uint8Array(bytes)
          : ArrayBuffer.isView(bytes)
            ? new Uint8Array(bytes.buffer, bytes.byteOffset, bytes.byteLength)
            : null;
    if (!u8 || u8.byteLength < 8) {
      const refusal = makeTypedRefusal(
        "INVALID_HDR_BYTES",
        "loadHdrEnvironmentBytes requires a non-empty Uint8Array or ArrayBuffer",
        { generation: this.generation },
      );
      this.lastRefusal = refusal;
      return refusal;
    }

    const isExr =
      u8.byteLength >= 4 &&
      u8[0] === EXR_MAGIC[0] &&
      u8[1] === EXR_MAGIC[1] &&
      u8[2] === EXR_MAGIC[2] &&
      u8[3] === EXR_MAGIC[3];

    if (isExr) {
      const decoder = new OpenExrScanlineDecoder();
      const exr = decoder.decode(u8, options);
      if (!exr || !exr.ok) {
        const refusal = makeTypedRefusal(
          exr?.code || "EXR_DECODE_FAILED",
          exr?.message || exr?.error || "OpenEXR decode failed",
          { generation: this.generation },
        );
        this.lastRefusal = refusal;
        return refusal;
      }
      const ibl = this.setEnvironmentEquirect(exr.rgbaFloat32, exr.width, exr.height, options);
      return {
        ok: true,
        format: "openexr",
        width: exr.width,
        height: exr.height,
        digest: exr.digest || sha256HexSync(u8),
        ibl,
      };
    }

    const decoded = decodeRgbeHdr({ hdrBytes: u8 });
    if (!decoded || !decoded.ok) {
      const refusal = makeTypedRefusal(
        decoded?.code || "HDR_DECODE_FAILED",
        decoded?.error || "Radiance RGBE HDR decode failed",
        { generation: this.generation },
      );
      this.lastRefusal = refusal;
      return refusal;
    }

    const width = decoded.width;
    const height = decoded.height;
    const pixelCount = width * height;
    const rgbRawBytes = decodeBase64ToBytes(decoded.rgbBase64 || "");
    const rgbView = new DataView(
      rgbRawBytes.buffer,
      rgbRawBytes.byteOffset,
      rgbRawBytes.byteLength,
    );
    const rgba = new Float32Array(pixelCount * 4);
    for (let i = 0; i < pixelCount; i += 1) {
      const byteOff = i * 12;
      const r = byteOff + 4 <= rgbRawBytes.byteLength ? rgbView.getFloat32(byteOff, true) : 0;
      const g = byteOff + 8 <= rgbRawBytes.byteLength ? rgbView.getFloat32(byteOff + 4, true) : 0;
      const b = byteOff + 12 <= rgbRawBytes.byteLength ? rgbView.getFloat32(byteOff + 8, true) : 0;
      rgba[i * 4] = Number.isFinite(r) ? r : 0;
      rgba[i * 4 + 1] = Number.isFinite(g) ? g : 0;
      rgba[i * 4 + 2] = Number.isFinite(b) ? b : 0;
      rgba[i * 4 + 3] = 1.0;
    }

    const ibl = this.setEnvironmentEquirect(rgba, width, height, options);
    return {
      ok: true,
      format: "rgbe_hdr",
      width,
      height,
      digest: decoded.digest,
      hdrSha256: decoded.hdrSha256,
      halfFloatSha256: decoded.halfFloatSha256,
      exposure: decoded.exposure,
      orientation: decoded.orientation,
      clampedCount: decoded.clampedCount,
      ibl,
    };
  }

  async uploadGlb(name, uint8Array, options = {}) {
    if (this.disposed) {
      const refusal = makeTypedRefusal(
        "RUNTIME_DISPOSED",
        `Refused uploadGlb('${name}'): runtime is disposed`,
        { generation: this.generation },
      );
      this.lastRefusal = refusal;
      return refusal;
    }
    if (this.isContextLost) {
      const refusal = makeTypedRefusal(
        "CONTEXT_LOST",
        `Refused uploadGlb('${name}'): GPU context is currently lost`,
        { generation: this.generation },
      );
      this.lastRefusal = refusal;
      return refusal;
    }
    const requestedGen = options.expectedGeneration ?? options.generation;
    if (requestedGen !== undefined && requestedGen !== this.generation) {
      const refusal = makeTypedRefusal(
        "STALE_GENERATION",
        `Refused uploadGlb('${name}'): stale generation ${requestedGen} !== active ${this.generation}`,
        {
          expectedGeneration: requestedGen,
          activeGeneration: this.generation,
        },
      );
      this.lastRefusal = refusal;
      return refusal;
    }

    const bytes =
      uint8Array instanceof Uint8Array
        ? uint8Array
        : uint8Array instanceof ArrayBuffer
          ? new Uint8Array(uint8Array)
          : ArrayBuffer.isView(uint8Array)
            ? new Uint8Array(uint8Array.buffer, uint8Array.byteOffset, uint8Array.byteLength)
            : null;
    if (!bytes) {
      const refusal = makeTypedRefusal(
        "INVALID_GLB_BYTES",
        `uploadGlb('${name}') requires a Uint8Array or ArrayBuffer`,
        { generation: this.generation },
      );
      this.lastRefusal = refusal;
      return refusal;
    }
    const bytesCopy = new Uint8Array(bytes);

    if (this.backend !== "webgl2" || !this.gl) {
      // Transactional pre-GPU MoonBit decode: NEVER mutate existing model or GPU state before admission passes!
      const decoded = decodeGlbPayload({ bytes: bytesCopy });
      if (!decoded || !decoded.ok) {
        const refusal = makeTypedRefusal(
          decoded?.code || decoded?.refusal?.code || "GLB_ADMISSION_REFUSED",
          decoded?.error || decoded?.refusal?.reason || `MoonBit GLB decode refused '${name}'`,
          {
            generation: this.generation,
            refusal: decoded?.refusal || null,
          },
        );
        this.lastRefusal = refusal;
        if (options.throwOnRefusal) {
          throw new GlbAdmissionError(refusal.message, {
            code: refusal.code,
            refusal,
            fileName: name,
          });
        }
        return refusal;
      }

      const uploadGen = this.generation;
      const seq = (this._webgpuUploadSeq += 1);
      const stagedWebGpuMeshIds = [];
      const parsed = admitAndParseGlb(bytesCopy, { ...options, fileName: name });

      try {
        const uploadedMeshes = [];
        for (let mi = 0; mi < parsed.meshes.length; mi += 1) {
          const m = parsed.meshes[mi];
          const uploadedPrims = [];
          for (let pi = 0; pi < m.primitives.length; pi += 1) {
            const prim = m.primitives[pi];
            const mat = prim.material || parsed.defaultMaterial;
            let webgpuMeshId = null;
            if (
              this.backend === "webgpu" &&
              this.webgpuBackend &&
              typeof this.webgpuBackend.uploadMesh === "function"
            ) {
              const gpuId = `${name}__u${seq}_m${mi}_p${pi}`;
              const up = this.webgpuBackend.uploadMesh({
                id: gpuId,
                positions: prim.positions,
                normals: prim.normals,
                uvs: prim.uv0 || prim.texCoords,
                indices: prim.indexed ? prim.indices : null,
                material: {
                  baseColorFactor: mat.baseColorFactor,
                  metallic: mat.metallicFactor,
                  roughness: mat.roughnessFactor,
                  emissiveRgbStrength: [
                    mat.emissiveFactor[0] ?? 0,
                    mat.emissiveFactor[1] ?? 0,
                    mat.emissiveFactor[2] ?? 0,
                    mat.emissiveStrength ?? 1.0,
                  ],
                },
              });
              if (!up || !up.ok) {
                throw new Error(up?.error || `WebGPU uploadMesh failed for '${gpuId}'`);
              }
              webgpuMeshId = up.id;
              stagedWebGpuMeshIds.push(webgpuMeshId);
            }
            uploadedPrims.push({
              ...prim,
              webgpuMeshId,
              material: mat,
            });
          }
          uploadedMeshes.push({
            ...m,
            primitives: uploadedPrims,
          });
        }

        if (this.disposed || this.isContextLost || this.generation !== uploadGen) {
          if (this.webgpuBackend && typeof this.webgpuBackend.removeMesh === "function") {
            for (const id of stagedWebGpuMeshIds) this.webgpuBackend.removeMesh(id);
          }
          const refusal = makeTypedRefusal(
            this.isContextLost ? "CONTEXT_LOST" : "STALE_GENERATION",
            `Discarded uploadGlb('${name}'): generation changed during WebGPU upload`,
            { expectedGeneration: uploadGen, activeGeneration: this.generation },
          );
          this.lastRefusal = refusal;
          return refusal;
        }

        const model = {
          ok: true,
          name,
          backend: this.backend,
          generation: this.generation,
          canonicalDigest: parsed.canonicalDigest || decoded.canonicalDigest || sha256HexSync(bytesCopy),
          artifactDigest: parsed.artifactDigest || decoded.artifactDigest || null,
          admitted: decoded,
          decoded,
          meshes: uploadedMeshes,
          materials: parsed.materials,
          defaultMaterial: parsed.defaultMaterial,
          nodes: parsed.nodes,
          rootNodes: parsed.rootNodes,
          nodeByName: new Map(parsed.nodes.map((n) => [n.name, n])),
          skins: parsed.skins,
          animations: parsed.animations,
          aabb: parsed.aabb,
          bounds: parsed.bounds,
          textureCount: parsed.textures ? parsed.textures.length : 0,
          _webgpuMeshIds: stagedWebGpuMeshIds,
        };

        const prev = this.models.get(name);
        this.models.set(name, model);
        this._committedAssets.set(`glb:${name}`, {
          kind: "glb",
          name,
          bytes: bytesCopy,
          generation: this.generation,
        });
        if (this.webgpuBackend && typeof this.webgpuBackend.commitAsset === "function") {
          this.webgpuBackend.commitAsset(`glb:${name}`, { name, bytes: bytesCopy, admitted: decoded });
        }
        // Release previous model's WebGPU buffers ONLY after new model committed!
        if (prev && prev !== model && Array.isArray(prev._webgpuMeshIds) && this.webgpuBackend && typeof this.webgpuBackend.removeMesh === "function") {
          for (const oldId of prev._webgpuMeshIds) this.webgpuBackend.removeMesh(oldId);
          prev._webgpuMeshIds = [];
        }
        return model;
      } catch (err) {
        if (this.webgpuBackend && typeof this.webgpuBackend.removeMesh === "function") {
          for (const id of stagedWebGpuMeshIds) this.webgpuBackend.removeMesh(id);
        }
        if (err instanceof GlbAdmissionError) {
          this.lastRefusal = err.refusal || makeTypedRefusal(err.code, err.message, { generation: this.generation });
          if (options.throwOnRefusal) throw err;
          return this.lastRefusal;
        }
        const refusal = makeTypedRefusal(
          "WEBGPU_UPLOAD_FAILED",
          err && err.message ? err.message : String(err),
          { generation: this.generation },
        );
        this.lastRefusal = refusal;
        return refusal;
      }
    }

    // Transactional WebGL2 upload (S-12): validate & stage the new model COMPLETELY BEFORE
    // disposing any existing model under `name`. On admission failure, 0 GL calls are issued
    // and the existing `getModel(name)` remains 100% intact and rendering!
    const uploadGen = this.generation;
    let model;
    try {
      model = await parseAndUploadGlb(this.gl, bytesCopy, name, options);
    } catch (err) {
      if (err instanceof GlbAdmissionError) {
        this.lastRefusal = err.refusal || makeTypedRefusal(err.code, err.message, { generation: this.generation });
      }
      throw err;
    }

    // Re-check generation fence after async image decode so lost/stale uploads never commit.
    if (this.disposed || this.isContextLost || this.generation !== uploadGen) {
      if (this.gl && !this.isContextLost) {
        disposeGlbModel(this.gl, model);
      }
      const refusal = makeTypedRefusal(
        this.isContextLost ? "CONTEXT_LOST" : "STALE_GENERATION",
        `Discarded uploadGlb('${name}'): generation changed during async upload (${uploadGen} -> ${this.generation})`,
        { expectedGeneration: uploadGen, activeGeneration: this.generation },
      );
      this.lastRefusal = refusal;
      return refusal;
    }

    const prev = this.models.get(name);
    model.generation = this.generation;
    this.models.set(name, model);
    this._committedAssets.set(`glb:${name}`, {
      kind: "glb",
      name,
      bytes: bytesCopy,
      generation: this.generation,
    });
    // Dispose the previous model ONLY AFTER the new model has been fully validated & committed!
    if (prev && prev !== model && prev._ownedVaos) {
      disposeGlbModel(this.gl, prev);
    }
    this._drainGlErrors(`uploadGlb:${name}`);
    return model;
  }

  getModel(name) {
    return this.models.get(name) || null;
  }

  removeModel(name) {
    this._committedAssets.delete(`glb:${name}`);
    const m = this.models.get(name);
    if (m) {
      if (this.gl && !this.isContextLost && m._ownedVaos) {
        disposeGlbModel(this.gl, m);
      }
      if (
        this.webgpuBackend &&
        typeof this.webgpuBackend.removeMesh === "function" &&
        Array.isArray(m._webgpuMeshIds)
      ) {
        for (const id of m._webgpuMeshIds) this.webgpuBackend.removeMesh(id);
        m._webgpuMeshIds = [];
      }
      this.models.delete(name);
      return true;
    }
    return false;
  }

  createLinearTexture(width, height, data, opts = {}) {
    const gl = this.gl;
    if (!gl || this.isContextLost || this.disposed) return null;
    const tex = gl.createTexture();
    gl.bindTexture(gl.TEXTURE_2D, tex);
    gl.pixelStorei(gl.UNPACK_FLIP_Y_WEBGL, 0);
    gl.pixelStorei(gl.UNPACK_ALIGNMENT, 1);
    const isFloat16 = opts.format === "RGBA16F";
    const isSrgb = Boolean(opts.srgb);
    const internalFormat = isFloat16
      ? gl.RGBA16F
      : isSrgb
        ? gl.SRGB8_ALPHA8
        : gl.RGBA8;
    const type = isFloat16 ? gl.HALF_FLOAT : gl.UNSIGNED_BYTE;
    gl.texImage2D(gl.TEXTURE_2D, 0, internalFormat, width, height, 0, gl.RGBA, type, data);
    const filter = opts.linear ? gl.LINEAR : gl.NEAREST;
    const wrap = opts.repeat ? gl.REPEAT : gl.CLAMP_TO_EDGE;
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, filter);
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MAG_FILTER, filter);
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_S, wrap);
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_T, wrap);
    gl.bindTexture(gl.TEXTURE_2D, null);
    return tex;
  }

  setParallaxProgram(vertSrc, fragSrc, options = {}) {
    const gl = this.gl;
    this._committedAssets.set("parallax_program", {
      kind: "parallax_program",
      vertSrc,
      fragSrc,
      options: { ...options },
      generation: this.generation,
    });
    if (!gl || this.isContextLost || this.disposed) return null;

    // Register or verify digests through ShaderSourceGate + MoonBit verifyShaderDigest before compiling
    const vsSha = options.expectedVsSha256 || sha256HexSync(vertSrc);
    const fsSha = options.expectedFsSha256 || sha256HexSync(fragSrc);
    if (!options.expectedVsSha256) {
      this.shaderGate.register("v5_parallax:vs", { sha256: vsSha, role: "vertex", stage: "vertex" });
    }
    if (!options.expectedFsSha256) {
      this.shaderGate.register("v5_parallax:fs", { sha256: fsSha, role: "utility", stage: "fragment" });
    }
    const prog = linkVerifiedGlProgram(gl, this.shaderGate, "v5_parallax", vertSrc, fragSrc, {
      expectedVsSha256: vsSha,
      expectedFsSha256: fsSha,
      role: "utility",
    });

    if (this.parallaxProg) {
      gl.deleteProgram(this.parallaxProg);
      this.parallaxProg = null;
    }
    const frameBlockIdx = gl.getUniformBlockIndex(prog, "ParallaxFrameUniforms");
    if (frameBlockIdx !== gl.INVALID_INDEX) {
      gl.uniformBlockBinding(prog, frameBlockIdx, PARALLAX_FRAME_UBO_POINT);
    }
    const layerBlockIdx = gl.getUniformBlockIndex(prog, "ParallaxLayerUniforms");
    if (layerBlockIdx !== gl.INVALID_INDEX) {
      gl.uniformBlockBinding(prog, layerBlockIdx, PARALLAX_LAYER_UBO_POINT);
    }
    this.parallaxProg = prog;
    this.parallaxLoc = {
      layerTex: gl.getUniformLocation(prog, "u_layer_tex"),
      skyLutTex: gl.getUniformLocation(prog, "u_sky_lut_tex"),
    };
    this._drainGlErrors("setParallaxProgram");
    return prog;
  }

  // --- Authoritative MoonBit Shader Gate, Light ABI, Envelope, Recovery & v6 Engine APIs ---

  getLightAbiConstants() {
    return getLightAbiConstants();
  }

  evaluatePointFalloff(distance, range) {
    return canonicalPointFalloff({ distance, range });
  }

  verifyShaderSource(programId, source, expectedSha256 = null, options = {}) {
    const gateRes = this.shaderGate.verify(programId, source, {
      expectedSha256: expectedSha256 || undefined,
      role: options.role,
      skipStubCheck: options.skipStubCheck,
    });
    if (!gateRes.ok) {
      const refusal = { ...gateRes, refused: true, gpuCallsPermitted: 0, gpuCallsIssued: 0 };
      this.lastRefusal = refusal;
      return refusal;
    }
    const bridgeRes = verifyShaderDigest({
      source,
      expectedSha256: gateRes.sha256,
    });
    if (!bridgeRes.ok || !bridgeRes.valid) {
      const refusal = makeTypedRefusal(
        "SHADER_DIGEST_MISMATCH",
        `MoonBit verifyShaderDigest failed for '${programId}'`,
        { programId, expectedSha256: gateRes.sha256 },
      );
      this.lastRefusal = refusal;
      return refusal;
    }
    return {
      ok: true,
      programId,
      sha256: gateRes.sha256,
      role: gateRes.role,
      bridgeVerified: true,
    };
  }

  compileVerifiedShaderProgram(programId, vsSrc, fsSrc, options = {}) {
    if (this.disposed || this.isContextLost) {
      return makeTypedRefusal(
        this.disposed ? "RUNTIME_DISPOSED" : "CONTEXT_LOST",
        `Cannot compile '${programId}' while runtime is unavailable`,
        { programId, generation: this.generation },
      );
    }
    const role = options.role || "auto";
    const vsCheck = this.verifyShaderSource(`${programId}:vs`, vsSrc, options.expectedVsSha256, {
      role: "vertex",
    });
    if (!vsCheck.ok) return vsCheck;
    const fsCheck = this.verifyShaderSource(`${programId}:fs`, fsSrc, options.expectedFsSha256, {
      role,
    });
    if (!fsCheck.ok) return fsCheck;

    const cacheDesc = {
      programId,
      vsSha256: vsCheck.sha256,
      fsSha256: fsCheck.sha256,
      backend: this.backend,
      deviceGeneration: this.generation,
    };
    const cached = this.shaderCache.get(cacheDesc);
    if (cached && cached.pipeline) {
      return {
        ok: true,
        cached: true,
        programId,
        program: cached.pipeline,
        vsSha256: vsCheck.sha256,
        fsSha256: fsCheck.sha256,
      };
    }
    if (!this.gl) {
      const handle = { programId, vsSha256: vsCheck.sha256, fsSha256: fsCheck.sha256, backend: this.backend };
      this.shaderCache.set(cacheDesc, handle);
      return { ok: true, cached: false, programId, program: handle, vsSha256: vsCheck.sha256, fsSha256: fsCheck.sha256 };
    }
    const program = linkGlProgram(this.gl, vsSrc, fsSrc, programId);
    this._customPrograms.add(program);
    this.shaderCache.set(cacheDesc, program);
    return {
      ok: true,
      cached: false,
      programId,
      program,
      vsSha256: vsCheck.sha256,
      fsSha256: fsCheck.sha256,
    };
  }

  _packAndValidateLights(rawLights) {
    if (!Array.isArray(rawLights)) {
      const refusal = makeTypedRefusal(
        "INVALID_LIGHT_LIST",
        "lights must be an array of light descriptors",
        { generation: this.generation },
      );
      this.lastRefusal = refusal;
      return refusal;
    }
    const normalized = normalizeLightsForBridge(rawLights);
    // Strict pre-check ensures unknown light types are NEVER routed to directional
    for (let i = 0; i < normalized.length; i += 1) {
      const rawTag = normalized[i].type;
      if (typeof rawTag !== "string" || !ADMITTED_LIGHT_TYPES.has(rawTag.toLowerCase())) {
        // Confirm refusal through MoonBit packLights5152 as authoritative source of truth
        const bridgeRes = packLights5152({
          lights: normalized,
          backend: this.backend,
          activeGeneration: this.generation,
          ownerGeneration: this.generation,
        });
        const refusal = makeTypedRefusal(
          "UNKNOWN_LIGHT_TYPE",
          bridgeRes.error || `Unknown light type '${String(rawTag)}' outside admitted {directional, point, spot, ambient, hemisphere, rectArea} set`,
          {
            bridgeCode: bridgeRes.code || "UNKNOWN_LIGHT_TYPE_TAG",
            rejectedTypeTag: bridgeRes.rejectedTypeTag ?? String(rawTag),
            stableId: bridgeRes.stableId ?? normalized[i].stableId,
            generation: this.generation,
          },
        );
        this.lastRefusal = refusal;
        return refusal;
      }
    }

    const packed = packLights5152({
      lights: normalized,
      backend: this.backend,
      activeGeneration: this.generation,
      ownerGeneration: this.generation,
    });
    if (!packed || !packed.ok) {
      const code =
        packed?.code === "UNKNOWN_LIGHT_TYPE_TAG"
          ? "UNKNOWN_LIGHT_TYPE"
          : packed?.code || "LIGHT_PACK_REFUSED";
      const refusal = makeTypedRefusal(
        code,
        packed?.error || "MoonBit packLights5152 refused light payload",
        {
          bridgeCode: packed?.code || null,
          rejectedTypeTag: packed?.rejectedTypeTag,
          stableId: packed?.stableId,
          generation: this.generation,
        },
      );
      this.lastRefusal = refusal;
      return refusal;
    }
    return { ok: true, packed, normalized };
  }

  setLights(lights, options = {}) {
    if (this.disposed) {
      const refusal = makeTypedRefusal("RUNTIME_DISPOSED", "Cannot set lights on a disposed runtime", {
        generation: this.generation,
      });
      this.lastRefusal = refusal;
      return refusal;
    }
    if (this.isContextLost) {
      const refusal = makeTypedRefusal("CONTEXT_LOST", "Cannot set lights while context is lost", {
        generation: this.generation,
      });
      this.lastRefusal = refusal;
      return refusal;
    }
    const requestedGen = options.expectedGeneration ?? options.generation;
    if (requestedGen !== undefined && requestedGen !== this.generation) {
      const refusal = makeTypedRefusal(
        "STALE_GENERATION",
        `Refused setLights: stale generation ${requestedGen} !== active ${this.generation}`,
        { expectedGeneration: requestedGen, activeGeneration: this.generation },
      );
      this.lastRefusal = refusal;
      return refusal;
    }

    const res = this._packAndValidateLights(lights);
    if (!res.ok) return res;

    this.lights = lights.map((l) => ({ ...l }));
    this.lastPackedLights = res.packed;

    if (this.gl && this.lightUbo && !this.isContextLost && res.packed.bufferBytes) {
      this.gl.bindBuffer(this.gl.UNIFORM_BUFFER, this.lightUbo);
      this.gl.bufferSubData(this.gl.UNIFORM_BUFFER, 0, res.packed.bufferBytes);
      this.gl.bindBuffer(this.gl.UNIFORM_BUFFER, null);
    }

    return {
      ok: true,
      byteLength: res.packed.byteLength,
      activeCount: res.packed.activeCount,
      visibleCount: res.packed.visibleCount,
      overflowCount: res.packed.overflowCount,
      effectiveCapacity: res.packed.effectiveCapacity,
      sentinelsVerified: res.packed.sentinelsVerified,
      selectedIds: res.packed.selectedIds,
      bufferSha256: res.packed.bufferSha256,
      abiDigest: res.packed.abiDigest,
    };
  }

  planShadows(req = {}) {
    const rawLights = Array.isArray(req.lights) ? req.lights : this.lights;
    const normalized = normalizeLightsForBridge(rawLights);
    const plan = planShadowBudget({
      ...req,
      lights: normalized,
      backend: req.backend || this.backend,
      activeGeneration: req.activeGeneration ?? this.generation,
      ownerGeneration: req.ownerGeneration ?? this.generation,
    });
    if (plan && plan.ok) {
      this.lastShadowPlan = plan;
    }
    return plan;
  }

  _validateEnvelopeAtomic(envelope) {
    if (this.disposed) {
      const refusal = makeTypedRefusal("RUNTIME_DISPOSED", "Runtime is disposed; 0 GPU calls permitted", {
        generation: this.generation,
      });
      this.lastRefusal = refusal;
      this.lastEnvelopeAdmission = refusal;
      this.lastSubmissionCrossings = 0;
      return refusal;
    }
    if (this.isContextLost) {
      const refusal = makeTypedRefusal("CONTEXT_LOST", "GPU context lost; 0 GPU calls permitted", {
        generation: this.generation,
      });
      this.lastRefusal = refusal;
      this.lastEnvelopeAdmission = refusal;
      this.lastSubmissionCrossings = 0;
      return refusal;
    }
    if (!envelope || typeof envelope !== "object" || Array.isArray(envelope)) {
      const refusal = makeTypedRefusal(
        "INVALID_OPTIONS_RECORD",
        "FrameEnvelope must be a plain object",
        { generation: this.generation },
      );
      this.lastRefusal = refusal;
      this.lastEnvelopeAdmission = refusal;
      this.lastSubmissionCrossings = 0;
      return refusal;
    }

    // S-13: Runtime-owned generation & device liveness are authoritative!
    // ALWAYS pass actualGen: this.generation to MoonBit; reject both matching bogus claims
    // (e.g. { expectedGen: 7, actualGen: 7 } on gen 1) AND mismatched claims ({ expectedGen: 1, actualGen: 2 }).
    const actualGen = this.generation;
    const expectedGen = envelope.expectedGen ?? envelope.generation ?? this.generation;
    const claimedActualGen = envelope.actualGen;
    const effectiveExpectedGen =
      claimedActualGen !== undefined && claimedActualGen !== actualGen
        ? claimedActualGen
        : expectedGen;
    const frameRev = envelope.frameRev ?? this.frameRev + 1;
    const arenaBytes = envelope.arenaBytes ?? LIGHT_UBO_BYTE_LENGTH;
    const rawSpans = envelope.spans !== undefined ? envelope.spans : [];
    const spans = Array.isArray(rawSpans) ? normalizeEnvelopeSpans(rawSpans, actualGen) : rawSpans;

    const admitted = admitFrameEnvelope({
      abiDigest: envelope.abiDigest !== undefined ? envelope.abiDigest : this.abiDigest,
      frameRev,
      expectedGen: effectiveExpectedGen,
      actualGen,
      arenaBytes,
      spans,
      draws: Array.isArray(envelope.draws) ? envelope.draws : [],
      frameIndex: envelope.frameIndex ?? frameRev,
      deviceLive: !this.isContextLost && !this.disposed,
    });

    if (!admitted || !admitted.ok) {
      const isStaleGen =
        effectiveExpectedGen !== actualGen ||
        expectedGen !== actualGen ||
        (typeof admitted?.error === "string" && /StaleRendererGeneration/i.test(admitted.error));
      const code = isStaleGen ? "STALE_GENERATION" : admitted?.code || "FRAME_ENVELOPE_REFUSED";
      const refusal = makeTypedRefusal(
        code,
        admitted?.error || "Atomic FrameEnvelope pre-GPU admission refused",
        {
          bridgeCode: admitted?.code || null,
          expectedGen,
          actualGen,
          generation: this.generation,
          spanCount: admitted?.spanCount ?? 0,
          drawCount: admitted?.drawCount ?? 0,
        },
      );
      this.lastRefusal = refusal;
      this.lastEnvelopeAdmission = refusal;
      this.lastSubmissionCrossings = 0;
      this.drawCallsLastFrame = 0;
      this.triangleCountLastFrame = 0;
      return refusal;
    }

    this.lastEnvelopeAdmission = admitted;
    return admitted;
  }

  submitFrameEnvelope(envelope) {
    const admitted = this._validateEnvelopeAtomic(envelope);
    if (!admitted.ok) {
      return admitted;
    }

    // Validate lights before any GPU call if supplied in envelope or envelope.params
    const lightsInput =
      envelope.lights !== undefined
        ? envelope.lights
        : envelope.params && envelope.params.lights !== undefined
          ? envelope.params.lights
          : undefined;
    let prepackedLights = null;
    if (lightsInput !== undefined) {
      const packedRes = this._packAndValidateLights(lightsInput);
      if (!packedRes.ok) {
        this.lastSubmissionCrossings = 0;
        return packedRes;
      }
      prepackedLights = packedRes;
    }

    // If caller attached frame render parameters, execute renderFrame under this single crossing
    const renderParams =
      envelope.params && typeof envelope.params === "object"
        ? envelope.params
        : envelope.camera || envelope.meshes || envelope.flows
          ? envelope
          : null;

    if (renderParams) {
      const renderRes = this.renderFrame({
        ...renderParams,
        [ADMITTED_ENVELOPE_TOKEN]: {
          runtime: this,
          generation: this.generation,
          admitted,
        },
        [PREPACKED_LIGHTS_TOKEN]: prepackedLights,
      });
      if (renderRes && renderRes.ok === false) {
        return renderRes;
      }
      if (renderRes && typeof renderRes.then === "function") {
        return renderRes;
      }
      return {
        ok: true,
        refused: false,
        hostCrossings: this.lastSubmissionCrossings,
        frameRev: this.frameRev,
        generation: this.generation,
        abiDigest: admitted.abiDigest,
        spanCount: admitted.spanCount ?? 0,
        drawCount: this.drawCallsLastFrame,
        backend: this.backend,
      };
    }

    // Pure envelope admission / command submission without explicit scene params
    if (prepackedLights && prepackedLights.packed) {
      this.lights = lightsInput.map((l) => ({ ...l }));
      this.lastPackedLights = prepackedLights.packed;
      if (this.gl && this.lightUbo && !this.isContextLost && prepackedLights.packed.bufferBytes) {
        this.gl.bindBuffer(this.gl.UNIFORM_BUFFER, this.lightUbo);
        this.gl.bufferSubData(this.gl.UNIFORM_BUFFER, 0, prepackedLights.packed.bufferBytes);
        this.gl.bindBuffer(this.gl.UNIFORM_BUFFER, null);
      }
    }
    this.frameRev = envelope.frameRev ?? this.frameRev + 1;
    this.lastSubmissionCrossings = admitted.hostCrossings ?? 1;
    return {
      ok: true,
      refused: false,
      hostCrossings: this.lastSubmissionCrossings,
      frameRev: this.frameRev,
      generation: this.generation,
      abiDigest: admitted.abiDigest,
      spanCount: admitted.spanCount ?? 0,
      drawCount: admitted.drawCount ?? 0,
      backend: this.backend,
    };
  }

  _handleContextLoss(reason = "context_lost") {
    this.isContextLost = true;
    this.generation += 1;
    this.contextLossCount += 1;
    this.lastSubmissionCrossings = 0;

    // Lost GPU context invalidates all existing WebGL2 handles
    for (const set of Object.values(this._gpuHandles)) {
      set.clear();
    }
    this._customPrograms.clear();
    this._moonbitProgramCache.clear();
    this._dynamicInstancedCache.clear();
    this._lastFrameLinkedShaders.clear();
    this._prevViewProj = null;
    this._prevModelMatrices.clear();
    this._prevSkinPalettes.clear();
    this.shadowArrayTex = null;
    this.shadowArrayLayers = 0;
    this._iblIrradianceCubemap = null;
    this.ltcLuts = null;
    this.ltcMatTex = null;
    this.ltcAmpTex = null;
    this._identitySkinTex = null;
    this._skinPaletteTex = null;
    this._prevSkinPaletteTex = null;
    this._emptyMorphTex = null;
    this.blackLinearTex = null;
    this._helperVao = null;
    this._helperPosVbo = null;
    this._helperColVbo = null;
    this.prepassFbo = null;
    this.prepassDepthTex = null;
    this.prepassNormalTex = null;
    this.viewNormalFbo = null;
    this.viewNormalTex = null;
    this.velocityFbo = null;
    this.velocityTex = null;
    this.objectIdFbo = null;
    this.objectIdTex = null;
    this.selectiveMaskFbo = null;
    this.selectiveMaskTex = null;
    this.auxDepthRb = null;
    this.gtaoFboA = null;
    this.gtaoTexA = null;
    this.gtaoFboB = null;
    this.gtaoTexB = null;
    this.reflectionFbo = null;
    this.reflectionTex = null;
    this.reflectionDepthRb = null;
    this.reflectionBlurFbo = null;
    this.reflectionBlurTex = null;
    this.transmissionFbo = null;
    this.transmissionTex = null;
    this._uninstallGpuObjectTracker();
    this.shaderCache.setDeviceGeneration(this.generation);

    return {
      ok: true,
      lost: true,
      reason,
      generation: this.generation,
      contextLossCount: this.contextLossCount,
      committedAssetsPreserved: this._committedAssets.size,
    };
  }

  simulateContextLoss(reason = "simulated_context_loss") {
    return this._handleContextLoss(reason);
  }

  async restoreContext(options = {}) {
    if (this.disposed) {
      return makeTypedRefusal("RUNTIME_DISPOSED", "Cannot restore context on a disposed runtime", {
        generation: this.generation,
      });
    }
    this.isContextLost = false;
    this.contextRestoreCount += 1;

    if (this.backend === "webgpu" && this.webgpuBackend) {
      if (typeof this.webgpuBackend.recoverFromDeviceLoss === "function" && options.webgpuFactory) {
        await this.webgpuBackend.recoverFromDeviceLoss({
          webgpuFactory: options.webgpuFactory,
        });
        this.webgpuDevice = this.webgpuBackend.device;
        this.deviceRetained = Boolean(this.webgpuBackend.deviceRetained);
      }
    } else if (this.backend === "webgl2") {
      const nextGl =
        options.gl ||
        (this.canvas && typeof this.canvas.getContext === "function"
          ? this.canvas.getContext("webgl2", {
              alpha: false,
              antialias: false,
              depth: false,
              stencil: false,
              powerPreference: "high-performance",
              preserveDrawingBuffer: this._preserveDrawingBuffer,
            })
          : this.gl);
      if (nextGl) {
        this._initWebGl2Resources(nextGl);
      }
    }

    // Replay committed asset state deterministically under the new generation
    const replayedAssets = [];
    const envAsset = this._committedAssets.get("environment");
    if (envAsset) {
      if (envAsset.kind === "env_equirect") {
        this.setEnvironmentEquirect(envAsset.data, envAsset.width, envAsset.height, envAsset.options);
        replayedAssets.push("environment:equirect");
      } else if (envAsset.kind === "env_studio") {
        this.setEnvironmentStudio(envAsset.options);
        replayedAssets.push("environment:studio");
      }
    }

    const parallaxAsset = this._committedAssets.get("parallax_program");
    if (parallaxAsset && this.gl) {
      this.setParallaxProgram(parallaxAsset.vertSrc, parallaxAsset.fragSrc, parallaxAsset.options);
      replayedAssets.push("parallax_program");
    }

    // Clear stale model references and replay committed GLBs
    this.models.clear();
    for (const [key, entry] of this._committedAssets.entries()) {
      if (entry.kind === "glb") {
        const res = await this.uploadGlb(entry.name, entry.bytes, {
          expectedGeneration: this.generation,
        });
        if (res && !res.refused) {
          replayedAssets.push(key);
        }
      }
    }

    // Re-upload canonical 5,152-byte lights UBO
    if (this.lights && this.lights.length > 0) {
      this.setLights(this.lights, { expectedGeneration: this.generation });
    }

    return {
      ok: true,
      restored: true,
      generation: this.generation,
      contextRestoreCount: this.contextRestoreCount,
      replayedAssets,
    };
  }

  attachMaterialSlotHook(hook) {
    if (!hook || typeof hook !== "object" || Array.isArray(hook)) {
      const refusal = makeTypedRefusal(
        "INVALID_MATERIAL_SLOT_HOOK",
        "attachMaterialSlotHook requires a plain hook descriptor object",
        { generation: this.generation },
      );
      this.lastRefusal = refusal;
      return refusal;
    }
    const slotName = hook.slot;
    const spec = SHADER_SLOT_HOOKS[slotName];
    if (!spec) {
      const refusal = makeTypedRefusal(
        "UNKNOWN_MATERIAL_SLOT",
        `Unknown material slot '${String(slotName)}'; expected one of ${Object.keys(SHADER_SLOT_HOOKS).join(", ")}`,
        { slot: slotName, generation: this.generation },
      );
      this.lastRefusal = refusal;
      return refusal;
    }
    if (hook.stage !== undefined && hook.stage !== spec.stage) {
      const refusal = makeTypedRefusal(
        "SLOT_STAGE_MISMATCH",
        `Slot '${slotName}' requires stage '${spec.stage}', got '${hook.stage}'`,
        { slot: slotName, expectedStage: spec.stage, actualStage: hook.stage },
      );
      this.lastRefusal = refusal;
      return refusal;
    }
    if (hook.type !== undefined && hook.type !== spec.type) {
      const refusal = makeTypedRefusal(
        "SLOT_TYPE_MISMATCH",
        `Slot '${slotName}' requires type '${spec.type}', got '${hook.type}'`,
        { slot: slotName, expectedType: spec.type, actualType: hook.type },
      );
      this.lastRefusal = refusal;
      return refusal;
    }

    const codeStr = String(hook.glsl || hook.wgsl || hook.code || "");
    if (
      !spec.allowSrgbEncode &&
      (hook.srgbEncode === true || /\b(linearToSrgb|encodeSrgb)\b|pow\s*\([^)]*1\.0\s*\/\s*2\.2/i.test(codeStr))
    ) {
      const refusal = makeTypedRefusal(
        "ILLEGAL_SRGB_IN_LINEAR_SLOT",
        `Slot '${slotName}' is linear-space and refuses sRGB encoding`,
        { slot: slotName, stage: spec.stage },
      );
      this.lastRefusal = refusal;
      return refusal;
    }

    let lowered = null;
    if (hook.graph) {
      const val = validateNodeGraph(hook.graph);
      if (!val.ok) {
        const refusal = makeTypedRefusal(
          val.code || "INVALID_SHADER_NODE_GRAPH",
          val.reason || "ShaderNodeGraph validation failed",
          { slot: slotName, validation: val },
        );
        this.lastRefusal = refusal;
        return refusal;
      }
      lowered = lowerNodeGraphDual(hook.graph);
      if (Array.isArray(hook.graph.nodes)) {
        const bridgeLower = validateAndLowerNodeIR({ graph: hook.graph });
        if (bridgeLower && bridgeLower.ok === false) {
          const refusal = makeTypedRefusal(
            bridgeLower.code || "MOONBIT_NODE_IR_REFUSED",
            bridgeLower.error || "MoonBit node IR lowering refused graph",
            { slot: slotName, bridge: bridgeLower },
          );
          this.lastRefusal = refusal;
          return refusal;
        }
      }
    }

    const hookId = hook.id || slotName;
    const digest = sha256HexSync(
      JSON.stringify({
        slot: slotName,
        stage: spec.stage,
        type: spec.type,
        code: codeStr,
        graphDigest: lowered?.graphDigest || null,
      }),
    );
    const record = {
      id: hookId,
      slot: slotName,
      stage: spec.stage,
      type: spec.type,
      allowSrgbEncode: spec.allowSrgbEncode,
      code: codeStr,
      lowered,
      digest,
      generation: this.generation,
    };
    this._materialSlotHooks.set(slotName, record);
    return {
      ok: true,
      id: hookId,
      slot: slotName,
      stage: spec.stage,
      type: spec.type,
      digest,
      lowered,
      hooksCount: this._materialSlotHooks.size,
    };
  }

  getLiveGpuObjectCounts() {
    if (this.backend === "webgpu" && this.webgpuBackend && typeof this.webgpuBackend.getLiveObjectCounts === "function") {
      const c = this.webgpuBackend.getLiveObjectCounts();
      const pipelines = (c.renderPipelines || 0) + (c.computePipelines || 0);
      const total =
        (c.buffers || 0) +
        (c.textures || 0) +
        (c.samplers || 0) +
        (c.shaderModules || 0) +
        (c.bindGroupLayouts || 0) +
        (c.bindGroups || 0) +
        pipelines;
      return {
        buffers: c.buffers || 0,
        textures: c.textures || 0,
        framebuffers: 0,
        renderbuffers: 0,
        vaos: 0,
        vertexArrays: 0,
        programs: 0,
        shaders: c.shaderModules || 0,
        pipelines,
        samplers: c.samplers || 0,
        bindGroupLayouts: c.bindGroupLayouts || 0,
        bindGroups: c.bindGroups || 0,
        total,
      };
    }

    const buffers = this._gpuHandles.buffers.size;
    const textures = this._gpuHandles.textures.size;
    const framebuffers = this._gpuHandles.framebuffers.size;
    const renderbuffers = this._gpuHandles.renderbuffers.size;
    const vaos = this._gpuHandles.vaos.size;
    const programs = this._gpuHandles.programs.size;
    const shaders = this._gpuHandles.shaders.size;
    return {
      buffers,
      textures,
      framebuffers,
      renderbuffers,
      vaos,
      vertexArrays: vaos,
      programs,
      shaders,
      pipelines: 0,
      total: buffers + textures + framebuffers + renderbuffers + vaos + programs + shaders,
    };
  }

  _getEnabledPasses() {
    const passes = [];
    if (this.shadowConfig.enabled) passes.push("shadow_pcss");
    if (this.gtaoConfig.enabled) passes.push("depth_normal_prepass", "gtao");
    if (this.floorConfig.enabled && this.floorConfig.planarReflection) passes.push("planar_reflection");
    passes.push("pbr_hdr");
    if (this._transmissionRanLastFrame) passes.push("transmission");
    if (this.bloomConfig.enabled) passes.push("bloom");
    passes.push(`tonemap_${String(this.tonemap).toLowerCase()}`);
    if (this.fxaa) passes.push("fxaa");
    return passes;
  }

  getInspectorState() {
    const hierarchy = [];
    const nodeMap =
      this.scene?.nodes instanceof Map
        ? this.scene.nodes
        : this.scene?._nodes instanceof Map
          ? this.scene._nodes
          : null;
    if (nodeMap) {
      for (const node of nodeMap.values()) {
        hierarchy.push({
          objectId: node.id,
          name: node.name || "",
          parentId: node.parentId ?? null,
          visible: node.visible !== false,
          translation: Array.from(node.translation || [0, 0, 0]),
          rotation: Array.from(node.rotation || [0, 0, 0, 1]),
          scale: Array.from(node.scale || [1, 1, 1]),
        });
      }
    }
    const gpuCounts = this.getLiveGpuObjectCounts();
    return {
      frameId: this.frameRev,
      sceneRevision: this.scene?.revision ?? 0,
      rendererGeneration: this.generation,
      backend: this.backend,
      adapterClass: this.adapterClass,
      adapterVerbatim: this.adapterInfo,
      hierarchy,
      materials: Array.from(this._materialSlotHooks.values()).map((h) => ({
        materialId: h.id,
        name: h.slot,
        params: { slot: h.slot, stage: h.stage, type: h.type, digest: h.digest },
      })),
      passes: this._getEnabledPasses(),
      liveGpuObjects: gpuCounts,
      liveGpuResources: gpuCounts,
    };
  }

  getTelemetry() {
    const medianFrameTimeMs =
      this._frameTimesMs.length > 0
        ? ProvenanceReceiptBuilder.computeMedian(this._frameTimesMs)
        : 0;
    const lastFrameTimeMs =
      this._frameTimesMs.length > 0 ? this._frameTimesMs[this._frameTimesMs.length - 1] : 0;
    return {
      backend: this.backend,
      adapterClass: this.adapterClass,
      qualifiedHardware: this.qualifiedHardware,
      fallbackReason: this.fallbackReason,
      deviceRetained: this.deviceRetained,
      generation: this.generation,
      frameRev: this.frameRev,
      isContextLost: this.isContextLost,
      disposed: this.disposed,
      lastSubmissionCrossings: this.lastSubmissionCrossings,
      drawCallsLastFrame: this.drawCallsLastFrame,
      triangleCountLastFrame: this.triangleCountLastFrame,
      medianFrameTimeMs,
      lastFrameTimeMs,
      frameTimesCount: this._frameTimesMs.length,
      abiDigest: this.abiDigest,
      lightAbiConstants: this.abiConstants,
      activeLightCount: this.lastPackedLights?.activeCount ?? 0,
      packedLightsByteLength: this.lastPackedLights?.byteLength ?? LIGHT_UBO_BYTE_LENGTH,
      packedLightsSha256: this.lastPackedLights?.bufferSha256 ?? null,
      shadowPlan: this.lastShadowPlan,
      shadowLayersRendered: this._lastShadowLayersRendered,
      cullingStats: { ...this._lastCullingStats },
      ltcLuts: {
        width: this.ltcLutSize,
        height: this.ltcLutSize,
        format: "RGBA16F",
        uploaded: Boolean(this.ltcMatTex && this.ltcAmpTex),
      },
      linkedShaders: {
        all: { ...this.linkedShaderDigests },
        lastFrame: Array.from(this._lastFrameLinkedShaders.values()),
      },
      postfx: this.postfx
        ? {
            aaMode: this.postfx.aaMode,
            lastPassDrawCounts: { ...(this.postfx.lastPassDrawCounts || {}) },
            smaaDraws: this.postfx.lastSmaaDrawCount || 0,
            traaDraws: this.postfx.lastTraaDrawCount || 0,
            bloomDraws: this.postfx.lastBloomDrawCount || 0,
            lastSmaaDrawCount: this.postfx.lastSmaaDrawCount || 0,
            lastTraaDrawCount: this.postfx.lastTraaDrawCount || 0,
            lastBloomDrawCount: this.postfx.lastBloomDrawCount || 0,
            lastDrawSummary: this.postfx.lastDrawSummary || null,
          }
        : null,
      liveGpuObjects: this.getLiveGpuObjectCounts(),
      shaderRegistryCount: this.shaderRegistry.size,
      verifiedShaderDigests: this.shaderGate.getVerifiedDigests(),
      materialSlotHooksCount: this._materialSlotHooks.size,
      pipelineCacheStats: this.shaderCache.getStats(),
      asyncCompilerMetrics: this.asyncCompiler.getMetrics(),
      assetLoaderMetrics: { ...this.assetLoader.metrics },
      committedAssetCount: this._committedAssets.size,
      contextLossCount: this.contextLossCount,
      contextRestoreCount: this.contextRestoreCount,
      lastRefusal: this.lastRefusal,
      textureUnitBudgetValidation: this.textureUnitBudgetValidation,
      glErrors: this.glErrors.slice(),
    };
  }

  buildProvenanceReceipt(opts = {}) {
    const adapterVerbatim =
      opts.adapterVerbatim !== undefined ? opts.adapterVerbatim : this.adapterInfo;
    const receipt = ProvenanceReceiptBuilder.build({
      gitTree: opts.gitTree ?? "",
      engine: opts.engine ?? "jenevelle-v6",
      sceneId: opts.sceneId ?? "runtime",
      backend: this.backend,
      adapterVerbatim,
      adapterClass: opts.adapterClass ?? this.adapterClass,
      isHardware: opts.isHardware !== undefined ? opts.isHardware : this.qualifiedHardware,
      frameTimesMs: opts.frameTimesMs ?? this._frameTimesMs,
      medianFrameTimeMs: opts.medianFrameTimeMs,
      enabledPasses: opts.enabledPasses ?? this._getEnabledPasses(),
      liveGpuObjectsAfterDispose: opts.liveGpuObjectsAfterDispose ?? this.getLiveGpuObjectCounts(),
      moduleSources: opts.moduleSources,
      moduleDigests: opts.moduleDigests ?? this.shaderGate.getVerifiedDigests(),
    });
    return {
      ...receipt,
      abiDigest: this.abiDigest,
      generation: this.generation,
      fallbackReason: this.fallbackReason,
    };
  }

  drawParallaxDraws(draws, texMap, skyTex, frameUboData = null) {
    if (!this.parallaxProg || !Array.isArray(draws) || draws.length === 0) return;
    const gl = this.gl;

    gl.bindBuffer(gl.UNIFORM_BUFFER, this.parallaxFrameUbo);
    if (frameUboData instanceof Float32Array && frameUboData.length >= 16) {
      gl.bufferSubData(gl.UNIFORM_BUFFER, 0, frameUboData.subarray(0, 16));
    } else if (frameUboData instanceof Uint8Array && frameUboData.byteLength >= 64) {
      gl.bufferSubData(gl.UNIFORM_BUFFER, 0, frameUboData.subarray(0, 64));
    } else {
      const f = this._parallaxFrameScratch;
      const w = (frameUboData && frameUboData.width) || this.drawingBufferWidth;
      const h = (frameUboData && frameUboData.height) || this.drawingBufferHeight;
      const skyH = (frameUboData && frameUboData.skyLutHeight) || h;
      const clipZ = (frameUboData && frameUboData.clipZ) ?? 0.0;
      f.fill(0);
      f[0] = w;
      f[1] = h;
      f[2] = 1.0 / Math.max(1, w);
      f[3] = 1.0 / Math.max(1, h);
      f[4] = skyH;
      f[5] = 0.0;
      f[6] = 0.0;
      f[7] = clipZ;
      gl.bufferSubData(gl.UNIFORM_BUFFER, 0, f);
    }
    gl.bindBufferBase(gl.UNIFORM_BUFFER, PARALLAX_FRAME_UBO_POINT, this.parallaxFrameUbo);
    gl.bindBufferBase(gl.UNIFORM_BUFFER, PARALLAX_LAYER_UBO_POINT, this.parallaxLayerUbo);

    gl.useProgram(this.parallaxProg);
    gl.disable(gl.DEPTH_TEST);
    gl.depthMask(false);
    gl.disable(gl.CULL_FACE);
    gl.enable(gl.BLEND);
    gl.blendFuncSeparate(gl.ONE, gl.ONE_MINUS_SRC_ALPHA, gl.ONE, gl.ONE_MINUS_SRC_ALPHA);

    gl.activeTexture(gl.TEXTURE1);
    gl.bindTexture(gl.TEXTURE_2D, skyTex || this.whiteLinearTex);
    if (this.parallaxLoc.skyLutTex) gl.uniform1i(this.parallaxLoc.skyLutTex, 1);
    if (this.parallaxLoc.layerTex) gl.uniform1i(this.parallaxLoc.layerTex, 0);

    gl.bindVertexArray(this.parallaxVao);
    gl.bindBuffer(gl.UNIFORM_BUFFER, this.parallaxLayerUbo);

    for (let i = 0; i < draws.length; i += 1) {
      const d = draws[i];
      if (!d) continue;
      const tex =
        texMap instanceof Map
          ? texMap.get(d.layer_id)
          : texMap && d.layer_id
            ? texMap[d.layer_id]
            : null;
      if (!tex) continue;

      if (d.ubo_bytes instanceof Uint8Array && d.ubo_bytes.byteLength >= 64) {
        gl.bufferSubData(gl.UNIFORM_BUFFER, 0, d.ubo_bytes.subarray(0, 64));
      } else if (Array.isArray(d.ubo_floats) && d.ubo_floats.length >= 16) {
        const lf = this._parallaxLayerScratch;
        for (let k = 0; k < 16; k += 1) lf[k] = d.ubo_floats[k];
        gl.bufferSubData(gl.UNIFORM_BUFFER, 0, lf);
      } else {
        const lf = this._parallaxLayerScratch;
        lf[0] = d.local_x ?? 0;
        lf[1] = d.local_y ?? 0;
        lf[2] = d.draw_w ?? this.drawingBufferWidth;
        lf[3] = d.draw_h ?? this.drawingBufferHeight;
        lf[4] = d.uv_off_x ?? 0;
        lf[5] = d.uv_off_y ?? 0;
        lf[6] = d.uv_scale_x ?? 1;
        lf[7] = d.uv_scale_y ?? 1;
        lf[8] = d.haze_amount ?? 0;
        lf[9] = d.haze_mist ?? 0;
        lf[10] = d.haze_strength ?? 0;
        lf[11] = d.haze_mode ?? 0;
        lf[12] = d.art_top ?? 0;
        lf[13] = d.art_bottom ?? this.drawingBufferHeight;
        lf[14] = d.art_height ?? this.drawingBufferHeight;
        lf[15] = d.repeat_flags ?? 0;
        gl.bufferSubData(gl.UNIFORM_BUFFER, 0, lf);
      }

      gl.activeTexture(gl.TEXTURE0);
      gl.bindTexture(gl.TEXTURE_2D, tex);
      gl.drawArrays(gl.TRIANGLES, 0, 6);
      this.drawCallsLastFrame += 1;
      this.triangleCountLastFrame += 2;
    }

    gl.bindVertexArray(null);
    gl.bindBuffer(gl.UNIFORM_BUFFER, null);
    gl.disable(gl.BLEND);
    gl.depthMask(true);
  }

  _resolveDynamicInstancedVao(prim, instMatrices, instColors, instCount) {
    const gl = this.gl;
    if (!gl || !prim || !instMatrices || instCount <= 1) return null;
    let entry = this._dynamicInstancedCache.get(prim);
    if (!entry) {
      const vao = gl.createVertexArray();
      const matBuf = gl.createBuffer();
      const colBuf = gl.createBuffer();
      gl.bindVertexArray(vao);

      gl.bindBuffer(gl.ARRAY_BUFFER, prim.posBuf);
      gl.enableVertexAttribArray(0);
      gl.vertexAttribPointer(0, 3, gl.FLOAT, false, 0, 0);

      gl.bindBuffer(gl.ARRAY_BUFFER, prim.normalBuf);
      gl.enableVertexAttribArray(1);
      gl.vertexAttribPointer(1, 3, gl.FLOAT, false, 0, 0);

      if (prim.tangentBuf) {
        gl.bindBuffer(gl.ARRAY_BUFFER, prim.tangentBuf);
        gl.enableVertexAttribArray(2);
        gl.vertexAttribPointer(2, 4, gl.FLOAT, false, 0, 0);
      } else {
        gl.disableVertexAttribArray(2);
      }

      if (prim.uv0Buf) {
        gl.bindBuffer(gl.ARRAY_BUFFER, prim.uv0Buf);
        gl.enableVertexAttribArray(3);
        gl.vertexAttribPointer(3, 2, gl.FLOAT, false, 0, 0);
      } else {
        gl.disableVertexAttribArray(3);
      }

      if (prim.uv1Buf) {
        gl.bindBuffer(gl.ARRAY_BUFFER, prim.uv1Buf);
        gl.enableVertexAttribArray(4);
        gl.vertexAttribPointer(4, 2, gl.FLOAT, false, 0, 0);
      } else {
        gl.disableVertexAttribArray(4);
      }

      if (prim.colorBuf) {
        gl.bindBuffer(gl.ARRAY_BUFFER, prim.colorBuf);
        gl.enableVertexAttribArray(5);
        gl.vertexAttribPointer(5, 4, gl.FLOAT, false, 0, 0);
      } else {
        gl.disableVertexAttribArray(5);
      }

      if (prim.jointsBuf) {
        gl.bindBuffer(gl.ARRAY_BUFFER, prim.jointsBuf);
        gl.enableVertexAttribArray(6);
        if (typeof gl.vertexAttribIPointer === "function") {
          gl.vertexAttribIPointer(6, 4, gl.UNSIGNED_SHORT, 0, 0);
        } else {
          gl.vertexAttribPointer(6, 4, gl.UNSIGNED_SHORT, false, 0, 0);
        }
      } else {
        gl.disableVertexAttribArray(6);
      }

      if (prim.weightsBuf) {
        gl.bindBuffer(gl.ARRAY_BUFFER, prim.weightsBuf);
        gl.enableVertexAttribArray(7);
        gl.vertexAttribPointer(7, 4, gl.FLOAT, false, 0, 0);
      } else {
        gl.disableVertexAttribArray(7);
      }

      gl.bindBuffer(gl.ARRAY_BUFFER, matBuf);
      for (let col = 0; col < 4; col += 1) {
        const loc = 8 + col;
        gl.enableVertexAttribArray(loc);
        gl.vertexAttribPointer(loc, 4, gl.FLOAT, false, 64, col * 16);
        if (typeof gl.vertexAttribDivisor === "function") {
          gl.vertexAttribDivisor(loc, 1);
        }
      }

      gl.bindBuffer(gl.ARRAY_BUFFER, colBuf);
      gl.enableVertexAttribArray(12);
      gl.vertexAttribPointer(12, 4, gl.FLOAT, false, 16, 0);
      if (typeof gl.vertexAttribDivisor === "function") {
        gl.vertexAttribDivisor(12, 1);
      }

      if (prim.indexBuf) {
        gl.bindBuffer(gl.ELEMENT_ARRAY_BUFFER, prim.indexBuf);
      }
      gl.bindVertexArray(null);
      gl.bindBuffer(gl.ARRAY_BUFFER, null);

      entry = { vao, matBuf, colBuf };
      this._dynamicInstancedCache.set(prim, entry);
    }

    const matData =
      instMatrices instanceof Float32Array
        ? instMatrices.subarray(0, instCount * 16)
        : Float32Array.from(instMatrices).subarray(0, instCount * 16);
    gl.bindBuffer(gl.ARRAY_BUFFER, entry.matBuf);
    gl.bufferData(gl.ARRAY_BUFFER, matData, gl.DYNAMIC_DRAW);

    let colData;
    if (instColors && instColors.length >= instCount * 4) {
      colData =
        instColors instanceof Float32Array
          ? instColors.subarray(0, instCount * 4)
          : Float32Array.from(instColors).subarray(0, instCount * 4);
    } else {
      colData = new Float32Array(instCount * 4);
      colData.fill(1.0);
    }
    gl.bindBuffer(gl.ARRAY_BUFFER, entry.colBuf);
    gl.bufferData(gl.ARRAY_BUFFER, colData, gl.DYNAMIC_DRAW);
    gl.bindBuffer(gl.ARRAY_BUFFER, null);
    return entry.vao;
  }

  _cullItemsForView(items, viewProj, opts = {}) {
    if (!Array.isArray(items) || items.length === 0 || !viewProj || opts.cull === false) {
      return { visible: items || [], evaluated: items ? items.length : 0, culled: 0 };
    }
    const backend = opts.backend || this.backend || "webgl2";
    const planes = extractFrustumPlanes(viewProj, backend);
    const ids = new Array(items.length);
    const nodeById = new Map();
    for (let i = 0; i < items.length; i += 1) {
      const it = items[i];
      const id = `item_${i}`;
      ids[i] = id;
      nodeById.set(id, {
        id,
        name: it.stableKey || id,
        visible: true,
        isHelper: false,
        castShadow: it.castShadow !== false,
        layers: it.layers ?? 0xffffffff,
        worldMatrix: it.worldMat,
        worldBounds: it.worldBounds,
      });
    }
    const cullAdapter = {
      revision: this.frameRev,
      getNodeIds: () => ids,
      getNode: (id) => nodeById.get(id),
    };
    const cullRes = cullSceneForView(cullAdapter, viewProj, {
      backend,
      planes,
      viewType: opts.viewType || "camera",
      shadowCastersOnly: Boolean(opts.shadowCastersOnly),
      cullEnabled: true,
    });
    const visSet = new Set(cullRes.visibleNodeIds);
    const visible = [];
    for (let i = 0; i < items.length; i += 1) {
      if (visSet.has(ids[i])) visible.push(items[i]);
    }
    return {
      visible,
      evaluated: cullRes.stats.totalEvaluated,
      culled: cullRes.stats.culledCount,
    };
  }

  _collectDrawItems(meshes, viewProj = null, opts = {}) {
    const allCandidates = [];
    const allCasters = [];
    const opaqueItems = [];
    const transmissiveItems = [];
    const blendItems = [];
    if (!Array.isArray(meshes) || meshes.length === 0) {
      this._lastCullingStats.evaluated = 0;
      this._lastCullingStats.visible = 0;
      this._lastCullingStats.culled = 0;
      return { opaqueItems, transmissiveItems, blendItems, allCasters, allCandidates };
    }

    const timeSec = opts.time ?? 0;
    const camPos = opts.camPos || [0, 0, 0];

    for (let i = 0; i < meshes.length; i += 1) {
      const inst = meshes[i];
      if (!inst || inst.visible === false) continue;
      const model =
        typeof inst.model === "string"
          ? this.models.get(inst.model)
          : inst.model;
      if (!model) continue;

      let rootMat = null;
      if (inst.matrix) {
        rootMat = new Float32Array(inst.matrix);
      } else if (inst.translation || inst.rotation || inst.scale) {
        rootMat = mat4FromTRS(
          inst.translation || [0, 0, 0],
          inst.rotation || [0, 0, 0, 1],
          inst.scale || [1, 1, 1],
        );
      } else {
        rootMat = mat4Identity();
      }

      // Evaluate glTF animations (merged beneath explicit caller nodeOverrides)
      const animOverrides = evaluateModelAnimations(model, inst, timeSec);
      let effectiveOverrides = inst.nodeOverrides || null;
      if (animOverrides && animOverrides.size > 0) {
        const merged = new Map();
        for (const [k, v] of animOverrides.entries()) merged.set(k, { ...v });
        if (inst.nodeOverrides) {
          const entries =
            inst.nodeOverrides instanceof Map
              ? Array.from(inst.nodeOverrides.entries())
              : Object.entries(inst.nodeOverrides);
          for (let e = 0; e < entries.length; e += 1) {
            const [k, v] = entries[e];
            const nodeObj = typeof k === "string" && model.nodeByName ? model.nodeByName.get(k) : null;
            const prev = merged.get(k) || (nodeObj ? merged.get(nodeObj.index) : null) || {};
            merged.set(k, { ...prev, ...v });
            if (nodeObj) merged.set(nodeObj.index, { ...prev, ...v });
          }
        }
        effectiveOverrides = merged;
      }

      const { worldMatrices, visibility } = computeModelWorldMatrices(
        model,
        rootMat,
        effectiveOverrides,
      );
      const castShadow = inst.castShadow !== false;
      const baseObjectId = Number.isInteger(inst.stableId)
        ? inst.stableId
        : Number.isInteger(inst.objectId)
          ? inst.objectId
          : i + 1;

      // Dynamic runtime instancing (InstancedMesh or explicit instanceMatrices)
      const dynInstMesh = inst.instancedMesh || null;
      const dynInstMatrices =
        dynInstMesh && dynInstMesh.transformBufferHandle && dynInstMesh.transformBufferHandle.data
          ? dynInstMesh.transformBufferHandle.data
          : dynInstMesh && dynInstMesh.matrices
            ? dynInstMesh.matrices
            : inst.instanceMatrices || null;
      const dynInstColors =
        dynInstMesh && dynInstMesh.colorBufferHandle && dynInstMesh.colorBufferHandle.data
          ? dynInstMesh.colorBufferHandle.data
          : dynInstMesh && dynInstMesh.colors
            ? dynInstMesh.colors
            : inst.instanceColors || null;
      const dynInstCount =
        dynInstMesh && Number.isInteger(dynInstMesh.visibleCount)
          ? dynInstMesh.visibleCount
          : dynInstMesh && Number.isInteger(dynInstMesh.count)
            ? dynInstMesh.count
            : dynInstMatrices
              ? Math.floor(dynInstMatrices.length / 16)
              : 0;

      const explicitJoints = inst.skinningRig || inst.jointMatrices || inst.skinPalette || null;
      const explicitMorphWeights = Array.isArray(inst.morphWeights) || ArrayBuffer.isView(inst.morphWeights)
        ? inst.morphWeights
        : null;

      for (let ni = 0; ni < model.nodes.length; ni += 1) {
        if (!visibility[ni]) continue;
        const node = model.nodes[ni];
        if (node.meshIndex < 0) continue;
        const mesh = model.meshes[node.meshIndex];
        if (!mesh) continue;
        const worldMat = worldMatrices[ni];
        const normalMat = normalMat3FromMat4(worldMat);

        // Resolve node-level morph weights (caller override > node override > animation > node > mesh defaults)
        let nodeOverride = null;
        if (effectiveOverrides instanceof Map) {
          nodeOverride = effectiveOverrides.get(node.name) || effectiveOverrides.get(node.index) || null;
        } else if (effectiveOverrides) {
          nodeOverride = effectiveOverrides[node.name] || effectiveOverrides[node.index] || null;
        }
        const activeMorphWeights =
          explicitMorphWeights ||
          (nodeOverride && (nodeOverride.morphWeights || nodeOverride.weights)) ||
          node.weights ||
          mesh.weights ||
          null;

        // Compute 256-joint skin palette once per skinned node
        let skinPaletteF32 = null;
        let jointCount = 0;
        const nodeHasSkin =
          Boolean(explicitJoints) ||
          node.skinIndex >= 0 ||
          (Array.isArray(model.skins) && model.skins.length > 0 && mesh.primitives.some((p) => p.hasSkinning));
        if (nodeHasSkin) {
          const pal = new Float32Array(V4_CORE_MAX_JOINTS * 16);
          jointCount = computeSkinPaletteForNode(
            model,
            node.skinIndex,
            worldMatrices,
            worldMat,
            explicitJoints,
            pal,
          );
          if (jointCount > 0) skinPaletteF32 = pal;
        }

        // Resolve per-node GPU instancing (dynamic override > node EXT_mesh_gpu_instancing > prim)
        const nodeInstMatrices = dynInstCount > 1 ? dynInstMatrices : node.instanceMatrices || null;
        const nodeInstCount =
          dynInstCount > 1
            ? dynInstCount
            : node.meshInstancing && node.meshInstancing.instanceCount > 1
              ? node.meshInstancing.instanceCount
              : 0;

        for (let pi = 0; pi < mesh.primitives.length; pi += 1) {
          const prim = mesh.primitives[pi];
          const mat = inst.materialOverride
            ? { ...prim.material, ...inst.materialOverride }
            : prim.material;
          const instanceCount =
            nodeInstCount > 1
              ? nodeInstCount
              : prim.instanceCount > 1
                ? prim.instanceCount
                : 1;
          const instancedVao =
            dynInstCount > 1 && this.gl
              ? this._resolveDynamicInstancedVao(prim, dynInstMatrices, dynInstColors, dynInstCount)
              : null;

          // Compute exact world-space AABB for per-view frustum culling
          const localAabb =
            prim.aabb && Number.isFinite(prim.aabb.min?.[0])
              ? prim.aabb
              : { min: [-0.5, -0.5, -0.5], max: [0.5, 0.5, 0.5] };
          let worldBounds = transformAabbMat4(localAabb, worldMat);

          // Expand bounds across all instance transforms so instanced clouds cull accurately
          if (instanceCount > 1 && nodeInstMatrices && nodeInstMatrices.length >= instanceCount * 16) {
            let mnX = Infinity, mnY = Infinity, mnZ = Infinity;
            let mxX = -Infinity, mxY = -Infinity, mxZ = -Infinity;
            const combined = new Float32Array(16);
            for (let ii = 0; ii < instanceCount; ii += 1) {
              mat4Multiply(worldMat, nodeInstMatrices.subarray(ii * 16, (ii + 1) * 16), combined);
              const ib = transformAabbMat4(localAabb, combined);
              if (ib.min[0] < mnX) mnX = ib.min[0];
              if (ib.min[1] < mnY) mnY = ib.min[1];
              if (ib.min[2] < mnZ) mnZ = ib.min[2];
              if (ib.max[0] > mxX) mxX = ib.max[0];
              if (ib.max[1] > mxY) mxY = ib.max[1];
              if (ib.max[2] > mxZ) mxZ = ib.max[2];
            }
            if (Number.isFinite(mnX)) {
              worldBounds = { min: [mnX, mnY, mnZ], max: [mxX, mxY, mxZ] };
            }
          }

          // Conservative deformation expansion when skinned or morphed so posed vertices are not clipped
          const morphCount = Math.min(
            V6_MAX_MORPH_TARGETS,
            prim.morphCount || (prim.morphTargets ? prim.morphTargets.length : 0),
          );
          if ((jointCount > 0 && prim.hasSkinning) || morphCount > 0) {
            const cx = (worldBounds.min[0] + worldBounds.max[0]) * 0.5;
            const cy = (worldBounds.min[1] + worldBounds.max[1]) * 0.5;
            const cz = (worldBounds.min[2] + worldBounds.max[2]) * 0.5;
            const ext = Math.max(
              2.5,
              Math.hypot(
                worldBounds.max[0] - worldBounds.min[0],
                worldBounds.max[1] - worldBounds.min[1],
                worldBounds.max[2] - worldBounds.min[2],
              ) * 2.5,
            );
            worldBounds = {
              min: [cx - ext, cy - ext, cz - ext],
              max: [cx + ext, cy + ext, cz + ext],
            };
          }

          const centerWorld = [
            (worldBounds.min[0] + worldBounds.max[0]) * 0.5,
            (worldBounds.min[1] + worldBounds.max[1]) * 0.5,
            (worldBounds.min[2] + worldBounds.max[2]) * 0.5,
          ];
          const stableKey = `${typeof inst.model === "string" ? inst.model : model.name || "m"}:${i}:${ni}:${pi}`;
          const isTransmissive = mat.transmissionFactor > 0.01;
          const isBlended = !isTransmissive && mat.alphaMode === "BLEND";

          const item = {
            stableKey,
            stableId: baseObjectId,
            id: baseObjectId,
            prim,
            mat,
            worldMat,
            normalMat,
            worldBounds,
            bounds: worldBounds,
            centerWorld,
            position: centerWorld,
            castShadow,
            layers: inst.layers ?? 0xffffffff,
            blended: isBlended || isTransmissive,
            transparent: isBlended || isTransmissive,
            isTransmissive,
            isBlended,
            skinPaletteF32: prim.hasSkinning ? skinPaletteF32 : null,
            jointCount: prim.hasSkinning ? jointCount : 0,
            morphCount,
            morphWeights: activeMorphWeights,
            instanceCount,
            instancedVao,
            selectiveBloom: Boolean(
              inst.selectiveBloom ||
                (mat.emissiveFactor &&
                  (mat.emissiveFactor[0] > 0.01 ||
                    mat.emissiveFactor[1] > 0.01 ||
                    mat.emissiveFactor[2] > 0.01) &&
                  (mat.emissiveStrength ?? 1.0) >= 1.0),
            ),
          };
          allCandidates.push(item);
          if (castShadow && !isBlended && !isTransmissive) {
            allCasters.push(item);
          }
        }
      }
    }

    // Per-view camera frustum culling via scene-graph extractFrustumPlanes + cullSceneForView!
    const cullResult = this._cullItemsForView(allCandidates, viewProj, {
      backend: opts.backend || this.backend,
      viewType: "camera",
      cull: opts.cull !== false && Boolean(viewProj),
    });
    this._lastCullingStats.evaluated = cullResult.evaluated;
    this._lastCullingStats.visible = cullResult.visible.length;
    this._lastCullingStats.culled = cullResult.culled;

    // Sort visible draws deterministically via scene-graph sortDrawList (opaque front-to-back, blended back-to-front)
    const sorted = sortDrawList(cullResult.visible, camPos);
    for (let i = 0; i < sorted.length; i += 1) {
      const item = sorted[i];
      if (item.isTransmissive) transmissiveItems.push(item);
      else if (item.isBlended) blendItems.push(item);
      else opaqueItems.push(item);
    }

    return { opaqueItems, transmissiveItems, blendItems, allCasters, allCandidates };
  }

  _fitShadowFrustum(shadowLightDir, fallbackTarget, fallbackRadius, floorY, casters) {
    let wMinX = Infinity,
      wMinY = Infinity,
      wMinZ = Infinity;
    let wMaxX = -Infinity,
      wMaxY = -Infinity,
      wMaxZ = -Infinity;
    const pt = [0, 0, 0];
    let casterCount = 0;

    for (let i = 0; i < casters.length; i += 1) {
      const item = casters[i];
      if (!item.castShadow || !item.worldBounds) continue;
      const mn = item.worldBounds.min;
      const mx = item.worldBounds.max;
      if (!Number.isFinite(mn[0])) continue;
      casterCount += 1;
      if (mn[0] < wMinX) wMinX = mn[0];
      if (mn[1] < wMinY) wMinY = mn[1];
      if (mn[2] < wMinZ) wMinZ = mn[2];
      if (mx[0] > wMaxX) wMaxX = mx[0];
      if (mx[1] > wMaxY) wMaxY = mx[1];
      if (mx[2] > wMaxZ) wMaxZ = mx[2];
    }

    const lightUp = Math.abs(shadowLightDir[1]) > 0.95 ? [0, 0, 1] : [0, 1, 0];
    if (casterCount === 0) {
      const dist = fallbackRadius * 2.1;
      const eye = [
        fallbackTarget[0] + shadowLightDir[0] * dist,
        fallbackTarget[1] + shadowLightDir[1] * dist,
        fallbackTarget[2] + shadowLightDir[2] * dist,
      ];
      const lv = mat4LookAt(eye, fallbackTarget, lightUp);
      const near = 0.5;
      const far = dist * 2.4;
      const lp = mat4Ortho(
        -fallbackRadius,
        fallbackRadius,
        -fallbackRadius,
        fallbackRadius,
        near,
        far,
      );
      return {
        lightViewProj: mat4Multiply(lp, lv),
        frustumSize: fallbackRadius * 2.0,
        depthRange: far - near,
      };
    }

    const cx = (wMinX + wMaxX) * 0.5;
    const cy = (wMinY + wMaxY) * 0.5;
    const cz = (wMinZ + wMaxZ) * 0.5;
    const rad = Math.max(0.75, 0.5 * Math.hypot(wMaxX - wMinX, wMaxY - wMinY, wMaxZ - wMinZ));
    const eyeDist = rad * 2.5 + 4.0;
    const lightEye = [
      cx + shadowLightDir[0] * eyeDist,
      cy + shadowLightDir[1] * eyeDist,
      cz + shadowLightDir[2] * eyeDist,
    ];
    const lightView = mat4LookAt(lightEye, [cx, cy, cz], lightUp);

    let lMinX = Infinity,
      lMinY = Infinity,
      lMinZ = Infinity;
    let lMaxX = -Infinity,
      lMaxY = -Infinity,
      lMaxZ = -Infinity;
    const lp3 = [0, 0, 0];

    for (let i = 0; i < casters.length; i += 1) {
      const item = casters[i];
      if (!item.castShadow || !item.worldBounds) continue;
      const mn = item.worldBounds.min;
      const mx = item.worldBounds.max;
      if (!Number.isFinite(mn[0])) continue;
      for (let c = 0; c < 8; c += 1) {
        pt[0] = c & 1 ? mx[0] : mn[0];
        pt[1] = c & 2 ? mx[1] : mn[1];
        pt[2] = c & 4 ? mx[2] : mn[2];
        transformPoint3(lightView, pt[0], pt[1], pt[2], lp3);
        if (lp3[0] < lMinX) lMinX = lp3[0];
        if (lp3[1] < lMinY) lMinY = lp3[1];
        if (lp3[2] < lMinZ) lMinZ = lp3[2];
        if (lp3[0] > lMaxX) lMaxX = lp3[0];
        if (lp3[1] > lMaxY) lMaxY = lp3[1];
        if (lp3[2] > lMaxZ) lMaxZ = lp3[2];

        if (shadowLightDir[1] > 0.05 && pt[1] > floorY) {
          const tFloor = (pt[1] - floorY) / shadowLightDir[1];
          const fx = pt[0] - shadowLightDir[0] * tFloor;
          const fz = pt[2] - shadowLightDir[2] * tFloor;
          transformPoint3(lightView, fx, floorY, fz, lp3);
          if (lp3[2] < lMinZ) lMinZ = lp3[2];
        }
      }
    }

    const spanX = lMaxX - lMinX;
    const spanY = lMaxY - lMinY;
    const halfExtent = Math.max(0.5, Math.max(spanX, spanY) * 0.54 + 0.16);
    const midX = (lMinX + lMaxX) * 0.5;
    const midY = (lMinY + lMaxY) * 0.5;
    const nearZ = Math.max(0.25, -lMaxZ - 0.5);
    const farZ = Math.max(nearZ + 2.0, -lMinZ + 1.0);

    const lightProj = mat4Ortho(
      midX - halfExtent,
      midX + halfExtent,
      midY - halfExtent,
      midY + halfExtent,
      nearZ,
      farZ,
    );
    return {
      lightViewProj: mat4Multiply(lightProj, lightView),
      frustumSize: halfExtent * 2.0,
      depthRange: farZ - nearZ,
    };
  }

  _uploadFrameUbo(frame) {
    const gl = this.gl;
    const f = this._frameUboF32;
    f.set(frame.viewProj, 0);
    f.set(frame.prevViewProj || frame.viewProj, 16);
    f[32] = frame.camPos[0];
    f[33] = frame.camPos[1];
    f[34] = frame.camPos[2];
    f[35] = frame.exposure ?? this.exposure;
    f[36] = 1.0 / Math.max(1, frame.viewportW);
    f[37] = 1.0 / Math.max(1, frame.viewportH);
    f[38] = this.iblIntensity;
    f[39] = this.ibl ? this.ibl.maxMipLevel : 7.0;
    const envYaw = this.ibl && Number.isFinite(this.ibl.environmentRotation) ? this.ibl.environmentRotation : 0.0;
    const bakedYaw = this.ibl && Number.isFinite(this.ibl.prefilterBakedYaw) ? this.ibl.prefilterBakedYaw : 0.0;
    if (this.ibl && Math.abs(bakedYaw - (this._lastIrradianceYaw ?? 0.0)) > 1e-9) {
      this._rebuildIrradianceCubemap();
    }
    const shaderEnvYaw = envYaw - bakedYaw;
    f[40] = Math.cos(shaderEnvYaw);
    f[41] = Math.sin(shaderEnvYaw);
    f[42] = frame.clipPlaneY ?? -1e6;
    f[43] = frame.clipPlaneEnabled ? 1.0 : 0.0;
    f[44] = frame.shadowFrustumSize ?? 16.0;
    f[45] = frame.shadowDepthRange ?? 32.0;
    f[46] = this.shadowConfig.lightSize;
    f[47] = 1.0 / Math.max(1, this.shadowArraySize || this.shadowConfig.size);
    f[48] = this.shadowConfig.bias;
    f[49] = this.shadowConfig.normalBias;
    f[50] = frame.cascadeCount ?? 1;
    f[51] = this.transmissionMaxMip || 1;
    const splits = frame.cascadeSplits || [1e6, 1e6, 1e6, 1e6];
    f[52] = splits[0] ?? 1e6;
    f[53] = splits[1] ?? 1e6;
    f[54] = splits[2] ?? 1e6;
    f[55] = splits[3] ?? 1e6;

    gl.bindBuffer(gl.UNIFORM_BUFFER, this.frameUbo);
    gl.bufferSubData(gl.UNIFORM_BUFFER, 0, f);
    gl.bindBufferBase(gl.UNIFORM_BUFFER, FRAME_UBO_BINDING_POINT, this.frameUbo);
  }

  _uploadShadowMatrixUbo(matrices16, layerParams16) {
    const gl = this.gl;
    const f = this._shadowMatrixUboF32;
    f.fill(0);
    for (let i = 0; i < MAX_SHADOW_LAYERS; i += 1) {
      const m = matrices16[i];
      if (m) {
        f.set(m, i * 16);
      } else {
        f[i * 16] = 1; f[i * 16 + 5] = 1; f[i * 16 + 10] = 1; f[i * 16 + 15] = 1;
      }
      const lp = layerParams16[i];
      const base = 256 + i * 4;
      if (lp) {
        f[base] = lp[0];
        f[base + 1] = lp[1];
        f[base + 2] = lp[2];
        f[base + 3] = lp[3];
      }
    }
    gl.bindBuffer(gl.UNIFORM_BUFFER, this.shadowMatrixUbo);
    gl.bufferSubData(gl.UNIFORM_BUFFER, 0, f);
    gl.bindBufferBase(gl.UNIFORM_BUFFER, SHADOW_MATRIX_UBO_BINDING_POINT, this.shadowMatrixUbo);
  }

  _uploadMaterialAndUvUbos(mat, hasTangent) {
    const gl = this.gl;
    const mf = this._materialUboF32;
    const mu = this._materialUboU32;
    const uf = this._uvTableUboF32;
    const uu = this._uvTableUboU32;
    mf.fill(0);
    uf.fill(0);

    const bc = mat.baseColorFactor || [1, 1, 1, 1];
    mf[0] = bc[0] ?? 1; mf[1] = bc[1] ?? 1; mf[2] = bc[2] ?? 1; mf[3] = bc[3] ?? 1;
    const em = mat.emissiveFactor || [0, 0, 0];
    mf[4] = em[0] ?? 0; mf[5] = em[1] ?? 0; mf[6] = em[2] ?? 0; mf[7] = mat.emissiveStrength ?? 1.0;
    mf[8] = mat.metallicFactor ?? 0.0;
    mf[9] = mat.roughnessFactor ?? 1.0;
    mf[10] = mat.normalScale ?? 1.0;
    // Only apply occlusionStrength when an occlusionTexture is present (prevents packed u_mr_ao R channel darkening)
    mf[11] = mat.occlusionTexture ? (mat.occlusionStrength ?? 1.0) : 0.0;
    mf[12] = mat.alphaCutoff ?? 0.5;
    mf[13] = mat.ior ?? 1.5;
    mf[14] = mat.transmissionFactor ?? 0.0;
    mf[15] = mat.thicknessFactor ?? 0.0;

    const attCol = mat.attenuationColor || [1, 1, 1];
    const attDist = mat.attenuationDistance ?? 1e6;
    const isInfAtten = !(attDist > 0 && attDist < 1e5);
    mf[16] = attCol[0] ?? 1; mf[17] = attCol[1] ?? 1; mf[18] = attCol[2] ?? 1; mf[19] = isInfAtten ? 1e6 : attDist;

    mf[20] = mat.clearcoatFactor ?? 0.0;
    mf[21] = mat.clearcoatRoughnessFactor ?? 0.0;
    mf[22] = mat.clearcoatNormalScale ?? 1.0;
    mf[23] = mat.specularFactor ?? 1.0;

    const specCol = mat.specularColorFactor || [1, 1, 1];
    mf[24] = specCol[0] ?? 1; mf[25] = specCol[1] ?? 1; mf[26] = specCol[2] ?? 1;
    mf[27] = mat.sheenRoughnessFactor ?? 0.0;

    const sheenCol = mat.sheenColorFactor || [0, 0, 0];
    mf[28] = sheenCol[0] ?? 0; mf[29] = sheenCol[1] ?? 0; mf[30] = sheenCol[2] ?? 0; mf[31] = 0.0;

    const slotDescs = [
      mat.baseColorTexture || null,          // 0: slots_0.x
      mat.metallicRoughnessTexture || null,  // 1: slots_0.y
      mat.normalTexture || null,             // 2: slots_0.z
      mat.occlusionTexture || null,          // 3: slots_0.w
      mat.emissiveTexture || null,           // 4: slots_1.x
      mat.clearcoatTexture || null,          // 5: slots_1.y
      mat.clearcoatRoughnessTexture || null, // 6: slots_1.z
      mat.clearcoatNormalTexture || null,    // 7: slots_1.w
      mat.transmissionTexture || null,       // 8: slots_2.x
      mat.thicknessTexture || null,          // 9: slots_2.y
      mat.specularTexture || null,           // 10: slots_2.z
      mat.specularColorTexture || null,      // 11: slots_2.w
      mat.sheenColorTexture || null,         // 12: slots_3.x
      mat.sheenRoughnessTexture || null,     // 13: slots_3.y
    ];

    const alphaId = mat.alphaMode === "MASK" ? 1 : mat.alphaMode === "BLEND" ? 2 : 0;
    let presenceFlags = 0;
    for (let s = 0; s < 14; s += 1) {
      if (slotDescs[s]) presenceFlags |= 1 << s;
    }
    if (isInfAtten) presenceFlags |= PRESENCE_INF_ATTEN;
    if (hasTangent) presenceFlags |= PRESENCE_HAS_TANGENTS;
    mu[32] = alphaId;
    mu[33] = mat.doubleSided ? 1 : 0;
    mu[34] = presenceFlags >>> 0;
    mu[35] = 0;

    for (let s = 0; s < 14; s += 1) {
      const desc = slotDescs[s];
      mu[36 + s] = desc ? s : ABSENT_SLOT_U32;
      const base = s * 12; // 48 bytes = 12 floats/u32 per UvTableEntry
      if (desc) {
        const m = (desc.transform && desc.transform.matrix) || computeUvTransformMatrix3(desc.transform);
        // Column-major 3x3 m -> affine_row0 = (m0, m3, m6, 0), affine_row1 = (m1, m4, m7, 0)
        uf[base] = m[0];
        uf[base + 1] = m[3];
        uf[base + 2] = m[6];
        uf[base + 3] = 0.0;
        uf[base + 4] = m[1];
        uf[base + 5] = m[4];
        uf[base + 6] = m[7];
        uf[base + 7] = 0.0;
        const uvSet = (desc.uvSet ?? desc.texCoord ?? desc.transform?.texCoord ?? 0) >>> 0;
        uu[base + 8] = uvSet;
        uu[base + 9] = 0;
        uu[base + 10] = 0;
        uu[base + 11] = s;
      } else {
        uf[base] = 1.0;
        uf[base + 5] = 1.0;
      }
    }
    mu[50] = ABSENT_SLOT_U32;
    mu[51] = ABSENT_SLOT_U32;

    gl.bindBuffer(gl.UNIFORM_BUFFER, this.materialUbo);
    gl.bufferSubData(gl.UNIFORM_BUFFER, 0, this._materialUboBuf);
    gl.bindBufferBase(gl.UNIFORM_BUFFER, MATERIAL_UBO_BINDING_POINT, this.materialUbo);

    gl.bindBuffer(gl.UNIFORM_BUFFER, this.uvTableUbo);
    gl.bufferSubData(gl.UNIFORM_BUFFER, 0, this._uvTableUboBuf);
    gl.bindBufferBase(gl.UNIFORM_BUFFER, UV_TABLE_UBO_BINDING_POINT, this.uvTableUbo);
  }

  _uploadObjectUbo(item, isVelocityPass = false) {
    const gl = this.gl;
    const f = this._objectUboF32;
    const u = this._objectUboU32;
    f.fill(0);

    f.set(item.worldMat, 0);
    // Pack mat3 normalMat into std140 mat4 columns (floats 16..31)
    const nm = item.normalMat;
    f[16] = nm[0]; f[17] = nm[1]; f[18] = nm[2]; f[19] = 0;
    f[20] = nm[3]; f[21] = nm[4]; f[22] = nm[5]; f[23] = 0;
    f[24] = nm[6]; f[25] = nm[7]; f[26] = nm[8]; f[27] = 0;
    f[28] = 0;     f[29] = 0;     f[30] = 0;     f[31] = 1;

    const prevModel = this._prevModelMatrices.get(item.stableKey) || item.worldMat;
    f.set(prevModel, 32);

    const jointCount = item.jointCount || 0;
    const morphCount = Math.min(V6_MAX_MORPH_TARGETS, item.morphCount || 0);
    const instanceCount = item.instanceCount || 1;
    u[48] = jointCount >>> 0;
    u[49] = morphCount >>> 0;
    u[50] = instanceCount >>> 0;
    u[51] = 0;

    if (morphCount > 0 && item.morphWeights) {
      const wLen = Math.min(V6_MAX_MORPH_TARGETS, item.morphWeights.length);
      for (let m = 0; m < wLen; m += 1) {
        f[52 + m] = Number(item.morphWeights[m]) || 0.0;
      }
    }

    gl.bindBuffer(gl.UNIFORM_BUFFER, this.objectUbo);
    gl.bufferSubData(gl.UNIFORM_BUFFER, 0, this._objectUboBuf);
    gl.bindBufferBase(gl.UNIFORM_BUFFER, OBJECT_UBO_BINDING_POINT, this.objectUbo);

    // Bind vertex deformation textures on dedicated units 16, 17, 18 (disjoint from fragment units 0..15)
    if (jointCount > 0 && item.skinPaletteF32) {
      gl.activeTexture(gl.TEXTURE0 + SKIN_JOINT_TEX_UNIT);
      gl.bindTexture(gl.TEXTURE_2D, this._skinPaletteTex);
      gl.texSubImage2D(gl.TEXTURE_2D, 0, 0, 0, 4, V4_CORE_MAX_JOINTS, gl.RGBA, gl.FLOAT, item.skinPaletteF32);
    } else {
      gl.activeTexture(gl.TEXTURE0 + SKIN_JOINT_TEX_UNIT);
      gl.bindTexture(gl.TEXTURE_2D, this._identitySkinTex);
    }

    gl.activeTexture(gl.TEXTURE0 + MORPH_DELTA_TEX_UNIT);
    gl.bindTexture(gl.TEXTURE_2D, item.prim.morphTex || this._emptyMorphTex);

    if (isVelocityPass) {
      const prevPal = this._prevSkinPalettes.get(item.stableKey) || item.skinPaletteF32;
      if (prevPal) {
        gl.activeTexture(gl.TEXTURE0 + PREV_SKIN_JOINT_TEX_UNIT);
        gl.bindTexture(gl.TEXTURE_2D, this._prevSkinPaletteTex);
        gl.texSubImage2D(gl.TEXTURE_2D, 0, 0, 0, 4, V4_CORE_MAX_JOINTS, gl.RGBA, gl.FLOAT, prevPal);
      } else {
        gl.activeTexture(gl.TEXTURE0 + PREV_SKIN_JOINT_TEX_UNIT);
        gl.bindTexture(gl.TEXTURE_2D, this._identitySkinTex);
      }
    }
  }

  _selectMoonBitProgramForItem(item, passKind, opts = {}) {
    const mat = item.mat;
    const gtaoActive = Boolean(opts.gtaoActive);
    const isTransPass = Boolean(opts.isTransmissionPass);

    let variantId = 1;
    if (passKind === 0 || passKind === 3) {
      const hasSpec = Boolean(
        mat.specular ||
          mat.specularTexture ||
          mat.specularColorTexture ||
          Math.abs((mat.specularFactor ?? 1.0) - 1.0) > 1e-4 ||
          (mat.specularColorFactor &&
            (Math.abs(mat.specularColorFactor[0] - 1.0) > 1e-4 ||
              Math.abs(mat.specularColorFactor[1] - 1.0) > 1e-4 ||
              Math.abs(mat.specularColorFactor[2] - 1.0) > 1e-4)),
      );
      const hasCoatOrSheen = Boolean(
        mat.clearcoat ||
          (mat.clearcoatFactor ?? 0) > 0.001 ||
          mat.clearcoatTexture ||
          mat.clearcoatRoughnessTexture ||
          mat.clearcoatNormalTexture ||
          mat.sheen ||
          mat.sheenColorTexture ||
          mat.sheenRoughnessTexture ||
          (mat.sheenColorFactor &&
            (mat.sheenColorFactor[0] > 0.001 ||
              mat.sheenColorFactor[1] > 0.001 ||
              mat.sheenColorFactor[2] > 0.001)),
      );
      if (mat.unlit) {
        variantId = 0;
      } else if (isTransPass || (mat.transmissionFactor ?? 0) > 0.01) {
        variantId = hasSpec ? 6 : 5;
      } else if (hasSpec) {
        variantId = 7;
      } else if (hasCoatOrSheen) {
        variantId = gtaoActive && passKind === 0 ? 4 : 3;
      } else {
        variantId = gtaoActive && passKind === 0 ? 2 : 1;
      }
    }

    const alphaMode = mat.alphaMode === "MASK" ? 1 : mat.alphaMode === "BLEND" ? 2 : 0;
    const doubleSided = Boolean(mat.doubleSided);
    const needsSkin = item.jointCount > 0 && Boolean(item.prim.hasSkinning);
    const needsMorph = item.morphCount > 0 && Boolean(item.prim.morphTex);
    const needsInst = item.instanceCount > 1;

    return this._getOrCompileMoonBitProgram({
      variantId,
      passKind,
      alphaMode,
      doubleSided,
      skinned: needsSkin,
      morphed: needsMorph,
      instanced: needsInst,
    });
  }

  _bindMoonBitProgramAndSamplers(progRec, mat, frameUniforms) {
    const gl = this.gl;
    gl.useProgram(progRec.program);

    // Record exact linked MoonBit SHA-256 digests actually executed in live draws
    this._lastFrameLinkedShaders.set(progRec.variantKey, {
      variantKey: progRec.variantKey,
      variantId: progRec.variantId,
      passKind: progRec.passKind,
      flags: progRec.flags,
      glslVertexSha256: progRec.glslVertexSha256,
      glslFragmentSha256: progRec.glslFragmentSha256,
      manifestVerified: progRec.manifestVerified,
    });

    // Bind global PBR / Heitz LTC (UNIT_LTC_MAT=9 & UNIT_LTC_AMP=10) / shadow / IBL / SSAO / transmission samplers
    const gs = progRec.globalSamplers;
    const ltcMatTex = (this.ltcLuts && this.ltcLuts.ltcMatTex) || this.ltcMatTex;
    const ltcAmpTex = (this.ltcLuts && this.ltcLuts.ltcAmpTex) || this.ltcAmpTex;
    if (gs.ltcMatUnit >= 0 && ltcMatTex) {
      gl.activeTexture(gl.TEXTURE0 + (gs.ltcMatUnit >= 0 ? gs.ltcMatUnit : UNIT_LTC_MAT));
      gl.bindTexture(gl.TEXTURE_2D, ltcMatTex);
    }
    if (gs.ltcAmpUnit >= 0 && ltcAmpTex) {
      gl.activeTexture(gl.TEXTURE0 + (gs.ltcAmpUnit >= 0 ? gs.ltcAmpUnit : UNIT_LTC_AMP));
      gl.bindTexture(gl.TEXTURE_2D, ltcAmpTex);
    }
    if (gs.iblIrradianceUnit >= 0) {
      gl.activeTexture(gl.TEXTURE0 + gs.iblIrradianceUnit);
      gl.bindTexture(gl.TEXTURE_CUBE_MAP, this._iblIrradianceCubemap || this.ibl.prefilterCubemap);
    }
    if (gs.iblPmremUnit >= 0) {
      gl.activeTexture(gl.TEXTURE0 + gs.iblPmremUnit);
      gl.bindTexture(gl.TEXTURE_CUBE_MAP, this.ibl.prefilterCubemap);
    }
    if (gs.iblBrdfUnit >= 0) {
      gl.activeTexture(gl.TEXTURE0 + gs.iblBrdfUnit);
      gl.bindTexture(gl.TEXTURE_2D, this.ibl.brdfLutTexture);
    }
    if (gs.shadowArrayUnit >= 0) {
      gl.activeTexture(gl.TEXTURE0 + gs.shadowArrayUnit);
      gl.bindTexture(gl.TEXTURE_2D_ARRAY, this.shadowArrayTex);
    }
    if (gs.ssaoUnit >= 0) {
      gl.activeTexture(gl.TEXTURE0 + gs.ssaoUnit);
      gl.bindTexture(
        gl.TEXTURE_2D,
        frameUniforms && frameUniforms.gtaoEnabled ? this.gtaoTexA : this.whiteLinearTex,
      );
    }
    if (gs.opaqueSnapshotUnit >= 0) {
      gl.activeTexture(gl.TEXTURE0 + gs.opaqueSnapshotUnit);
      gl.bindTexture(
        gl.TEXTURE_2D,
        frameUniforms && frameUniforms.hasTransmissionScene ? this.transmissionTex : this.whiteLinearTex,
      );
    }

    // Bind exact per-variant material samplers declared in MoonBit GLSL
    const ms = progRec.materialSamplers;
    for (let i = 0; i < ms.length; i += 1) {
      const s = ms[i];
      let tex = this.whiteLinearTex;
      switch (s.name) {
        case "u_base_color":
          tex = mat.baseColorTexture ? mat.baseColorTexture.texture : this.whiteSrgbTex;
          break;
        case "u_mr":
          tex = mat.metallicRoughnessTexture ? mat.metallicRoughnessTexture.texture : this.whiteLinearTex;
          break;
        case "u_mr_ao":
          tex = mat.metallicRoughnessTexture
            ? mat.metallicRoughnessTexture.texture
            : mat.occlusionTexture
              ? mat.occlusionTexture.texture
              : this.whiteLinearTex;
          break;
        case "u_normal":
          tex = mat.normalTexture ? mat.normalTexture.texture : this.flatNormalTex;
          break;
        case "u_occlusion":
          tex = mat.occlusionTexture ? mat.occlusionTexture.texture : this.whiteLinearTex;
          break;
        case "u_emissive":
          tex = mat.emissiveTexture ? mat.emissiveTexture.texture : this.whiteSrgbTex;
          break;
        case "u_clearcoat":
          tex = mat.clearcoatTexture ? mat.clearcoatTexture.texture : this.whiteLinearTex;
          break;
        case "u_clearcoat_rough":
          tex = mat.clearcoatRoughnessTexture ? mat.clearcoatRoughnessTexture.texture : this.whiteLinearTex;
          break;
        case "u_clearcoat_normal":
          tex = mat.clearcoatNormalTexture ? mat.clearcoatNormalTexture.texture : this.flatNormalTex;
          break;
        case "u_sheen_color":
          tex = mat.sheenColorTexture ? mat.sheenColorTexture.texture : this.whiteSrgbTex;
          break;
        case "u_sheen_rough":
          tex = mat.sheenRoughnessTexture ? mat.sheenRoughnessTexture.texture : this.whiteLinearTex;
          break;
        case "u_sheen_packed":
          tex = mat.sheenColorTexture
            ? mat.sheenColorTexture.texture
            : mat.sheenRoughnessTexture
              ? mat.sheenRoughnessTexture.texture
              : this.whiteLinearTex;
          break;
        case "u_specular_color":
          tex = mat.specularColorTexture ? mat.specularColorTexture.texture : this.whiteSrgbTex;
          break;
        case "u_specular_factor":
          tex = mat.specularTexture ? mat.specularTexture.texture : this.whiteLinearTex;
          break;
        case "u_specular_packed":
          tex = mat.specularColorTexture
            ? mat.specularColorTexture.texture
            : mat.specularTexture
              ? mat.specularTexture.texture
              : this.whiteLinearTex;
          break;
        case "u_transmission":
          tex = mat.transmissionTexture ? mat.transmissionTexture.texture : this.whiteLinearTex;
          break;
        case "u_thickness":
          tex = mat.thicknessTexture ? mat.thicknessTexture.texture : this.whiteLinearTex;
          break;
        default:
          tex = this.whiteLinearTex;
          break;
      }
      gl.activeTexture(gl.TEXTURE0 + s.unit);
      gl.bindTexture(gl.TEXTURE_2D, tex);
    }

    if (mat.doubleSided) {
      gl.disable(gl.CULL_FACE);
    } else {
      gl.enable(gl.CULL_FACE);
      gl.cullFace(gl.BACK);
    }
  }

  _drawPrimitive(itemOrPrim) {
    const gl = this.gl;
    const isItem = Boolean(itemOrPrim && itemOrPrim.prim);
    const prim = isItem ? itemOrPrim.prim : itemOrPrim;
    const instanceCount = isItem ? itemOrPrim.instanceCount || 1 : prim.instanceCount || 1;
    const vao = (isItem && itemOrPrim.instancedVao) || prim.v6Vao || prim.vao;

    // Ensure WebGL2 context-global constant vertex attributes match canonical MoonBit v6 layout
    // (location 2=tangent, 3=uv0, 4=uv1, 5=color=white, 6=joints=0, 7=weights=(1,0,0,0), 8..11=I, 12=white)
    if (!prim.hasColor) gl.vertexAttrib4f(5, 1, 1, 1, 1);
    if (!prim.hasTangent) gl.vertexAttrib4f(2, 1, 0, 0, 1);
    if (!prim.hasTexCoord) gl.vertexAttrib2f(3, 0, 0);
    if (!prim.hasTexCoord1) gl.vertexAttrib2f(4, 0, 0);
    if (!prim.hasSkinning) {
      if (typeof gl.vertexAttribI4ui === "function") gl.vertexAttribI4ui(6, 0, 0, 0, 0);
      gl.vertexAttrib4f(7, 1, 0, 0, 0);
    }
    if (instanceCount <= 1) {
      gl.vertexAttrib4f(8, 1, 0, 0, 0);
      gl.vertexAttrib4f(9, 0, 1, 0, 0);
      gl.vertexAttrib4f(10, 0, 0, 1, 0);
      gl.vertexAttrib4f(11, 0, 0, 0, 1);
      gl.vertexAttrib4f(12, 1, 1, 1, 1);
    }

    gl.bindVertexArray(vao);
    if (instanceCount > 1) {
      if (prim.indexed) {
        gl.drawElementsInstanced(prim.mode, prim.count, prim.indexType, 0, instanceCount);
      } else {
        gl.drawArraysInstanced(prim.mode, 0, prim.count, instanceCount);
      }
      this.drawCallsLastFrame += 1;
      this.triangleCountLastFrame += prim.triangleCount * instanceCount;
    } else {
      if (prim.indexed) {
        gl.drawElements(prim.mode, prim.count, prim.indexType, 0);
      } else {
        gl.drawArrays(prim.mode, 0, prim.count);
      }
      this.drawCallsLastFrame += 1;
      this.triangleCountLastFrame += prim.triangleCount;
    }
  }

  _drawMoonBitList(items, passKind, frameUniforms, opts = {}) {
    if (!Array.isArray(items) || items.length === 0) return;
    const isVel = passKind === 4;
    for (let i = 0; i < items.length; i += 1) {
      const item = items[i];
      const progRec = this._selectMoonBitProgramForItem(item, passKind, opts);
      this._uploadMaterialAndUvUbos(item.mat, item.prim.hasTangent);
      this._uploadObjectUbo(item, isVel);
      this._bindMoonBitProgramAndSamplers(progRec, item.mat, frameUniforms);
      this._drawPrimitive(item);
    }
  }

  _runPrepassAndGtao(viewMat, projMat, viewProj, opaqueItems, floorCfg, gtaoCfg, runGtaoPasses = true, baseFrameUniforms = null) {
    const gl = this.gl;
    const invProj = mat4Invert(projMat);
    if (!invProj) return false;

    // 1. Depth + World-Space Normal Prepass using live MoonBit DepthNormalPrepass (passKind=2)
    gl.bindFramebuffer(gl.FRAMEBUFFER, this.prepassFbo);
    gl.viewport(0, 0, this.drawingBufferWidth, this.drawingBufferHeight);
    gl.colorMask(true, true, true, true);
    gl.depthMask(true);
    gl.enable(gl.DEPTH_TEST);
    gl.depthFunc(gl.LESS);
    gl.disable(gl.BLEND);
    gl.disable(gl.SCISSOR_TEST);
    gl.clearColor(0.5, 0.5, 1.0, 0.0);
    gl.clearDepth(1.0);
    gl.clear(gl.COLOR_BUFFER_BIT | gl.DEPTH_BUFFER_BIT);

    if (floorCfg.enabled !== false) {
      const floorExtent = Math.max(floorCfg.radius ?? 18.0, 18.0) * 2.6;
      gl.useProgram(this.prepassFloorProg);
      gl.disable(gl.CULL_FACE);
      gl.uniformMatrix4fv(this.prepassFloorLoc.viewProj, false, viewProj);
      gl.uniform1f(this.prepassFloorLoc.floorY, floorCfg.y ?? 0.0);
      gl.uniform1f(this.prepassFloorLoc.floorExtent, floorExtent);
      gl.uniform1f(this.prepassFloorLoc.floorRoughness, floorCfg.roughness ?? 0.18);
      gl.bindVertexArray(this.floorVao);
      gl.drawArrays(gl.TRIANGLES, 0, 6);
      gl.bindVertexArray(null);
    }

    if (opaqueItems.length > 0) {
      const prepassFrame = {
        ...(baseFrameUniforms || {}),
        viewProj,
        prevViewProj: this._prevViewProj || viewProj,
        camPos: baseFrameUniforms?.camPos || [0, 0, 0],
        viewportW: this.drawingBufferWidth,
        viewportH: this.drawingBufferHeight,
        clipPlaneEnabled: false,
      };
      this._uploadFrameUbo(prepassFrame);
      this._drawMoonBitList(opaqueItems, 2, prepassFrame, { gtaoActive: false });
      gl.bindVertexArray(null);
    }

    if (!runGtaoPasses) {
      gl.bindFramebuffer(gl.FRAMEBUFFER, null);
      return false;
    }

    // 2. Horizon-Based GTAO Pass (half-res -> gtaoFboA), transforming world normal -> view normal
    const viewNrmMat = normalMat3FromMat4(viewMat);
    gl.disable(gl.DEPTH_TEST);
    gl.depthMask(false);
    gl.disable(gl.CULL_FACE);
    gl.disable(gl.BLEND);
    gl.bindVertexArray(this.fullscreenVao);

    gl.bindFramebuffer(gl.FRAMEBUFFER, this.gtaoFboA);
    gl.viewport(0, 0, this.aoWidth, this.aoHeight);
    gl.useProgram(this.gtaoProg);
    gl.activeTexture(gl.TEXTURE0);
    gl.bindTexture(gl.TEXTURE_2D, this.prepassDepthTex);
    gl.uniform1i(this.gtaoLoc.depthTex, 0);
    gl.activeTexture(gl.TEXTURE1);
    gl.bindTexture(gl.TEXTURE_2D, this.prepassNormalTex);
    gl.uniform1i(this.gtaoLoc.normalTex, 1);
    gl.uniformMatrix4fv(this.gtaoLoc.invProj, false, invProj);
    gl.uniformMatrix3fv(this.gtaoLoc.viewNormalMat, false, viewNrmMat);
    gl.uniform2f(this.gtaoLoc.projScale, 0.5 * projMat[0], 0.5 * projMat[5]);
    gl.uniform2f(this.gtaoLoc.aoInvRes, 1.0 / this.aoWidth, 1.0 / this.aoHeight);
    gl.uniform1f(this.gtaoLoc.radius, gtaoCfg.radius ?? 0.55);
    gl.uniform1f(this.gtaoLoc.intensity, gtaoCfg.intensity ?? 1.15);
    gl.uniform1f(this.gtaoLoc.bias, gtaoCfg.bias ?? 0.025);
    gl.drawArrays(gl.TRIANGLES, 0, 6);

    // 3. Two-Pass Separable Depth-Aware Bilateral Spatial Blur (H -> B, V -> A)
    gl.useProgram(this.gtaoBlurProg);
    gl.uniformMatrix4fv(this.gtaoBlurLoc.invProj, false, invProj);
    gl.activeTexture(gl.TEXTURE1);
    gl.bindTexture(gl.TEXTURE_2D, this.prepassDepthTex);
    gl.uniform1i(this.gtaoBlurLoc.depthTex, 1);
    gl.uniform1i(this.gtaoBlurLoc.aoTex, 0);

    gl.bindFramebuffer(gl.FRAMEBUFFER, this.gtaoFboB);
    gl.activeTexture(gl.TEXTURE0);
    gl.bindTexture(gl.TEXTURE_2D, this.gtaoTexA);
    gl.uniform2f(this.gtaoBlurLoc.texelStep, 1.0 / this.aoWidth, 0.0);
    gl.drawArrays(gl.TRIANGLES, 0, 6);

    gl.bindFramebuffer(gl.FRAMEBUFFER, this.gtaoFboA);
    gl.activeTexture(gl.TEXTURE0);
    gl.bindTexture(gl.TEXTURE_2D, this.gtaoTexB);
    gl.uniform2f(this.gtaoBlurLoc.texelStep, 0.0, 1.0 / this.aoHeight);
    gl.drawArrays(gl.TRIANGLES, 0, 6);

    gl.bindVertexArray(null);
    gl.bindFramebuffer(gl.FRAMEBUFFER, null);
    gl.depthMask(true);
    return true;
  }

  _runViewNormalConvertPass(viewMat) {
    const gl = this.gl;
    const viewNrmMat = normalMat3FromMat4(viewMat);
    gl.bindFramebuffer(gl.FRAMEBUFFER, this.viewNormalFbo);
    gl.viewport(0, 0, this.drawingBufferWidth, this.drawingBufferHeight);
    gl.disable(gl.DEPTH_TEST);
    gl.depthMask(false);
    gl.disable(gl.CULL_FACE);
    gl.disable(gl.BLEND);
    gl.useProgram(this.viewNormalConvertProg);
    gl.activeTexture(gl.TEXTURE0);
    gl.bindTexture(gl.TEXTURE_2D, this.prepassNormalTex);
    gl.uniform1i(this.viewNormalConvertLoc.worldNormalTex, 0);
    gl.activeTexture(gl.TEXTURE1);
    gl.bindTexture(gl.TEXTURE_2D, this.prepassDepthTex);
    gl.uniform1i(this.viewNormalConvertLoc.depthTex, 1);
    gl.uniformMatrix3fv(this.viewNormalConvertLoc.viewNormalMat, false, viewNrmMat);
    gl.bindVertexArray(this.fullscreenVao);
    gl.drawArrays(gl.TRIANGLES, 0, 6);
    gl.bindVertexArray(null);
    gl.bindFramebuffer(gl.FRAMEBUFFER, null);
    gl.depthMask(true);
  }

  _runVelocityPass(viewProj, items, baseFrameUniforms) {
    const gl = this.gl;
    gl.bindFramebuffer(gl.FRAMEBUFFER, this.velocityFbo);
    gl.viewport(0, 0, this.drawingBufferWidth, this.drawingBufferHeight);
    gl.colorMask(true, true, true, true);
    gl.depthMask(true);
    gl.enable(gl.DEPTH_TEST);
    gl.depthFunc(gl.LESS);
    gl.disable(gl.BLEND);
    gl.clearColor(0.0, 0.0, 0.0, 1.0);
    gl.clearDepth(1.0);
    gl.clear(gl.COLOR_BUFFER_BIT | gl.DEPTH_BUFFER_BIT);

    if (items.length > 0) {
      const velFrame = {
        ...baseFrameUniforms,
        viewProj,
        prevViewProj: this._prevViewProj || viewProj,
        clipPlaneEnabled: false,
      };
      this._uploadFrameUbo(velFrame);
      this._drawMoonBitList(items, 4, velFrame, { gtaoActive: false });
      gl.bindVertexArray(null);
    }
    gl.bindFramebuffer(gl.FRAMEBUFFER, null);
  }

  _runObjectIdPass(viewProj, items, baseFrameUniforms) {
    const gl = this.gl;
    gl.bindFramebuffer(gl.FRAMEBUFFER, this.objectIdFbo);
    gl.viewport(0, 0, this.drawingBufferWidth, this.drawingBufferHeight);
    gl.colorMask(true, true, true, true);
    gl.depthMask(true);
    gl.enable(gl.DEPTH_TEST);
    gl.depthFunc(gl.LESS);
    gl.disable(gl.BLEND);
    gl.clearColor(0.0, 0.0, 0.0, 0.0);
    gl.clearDepth(1.0);
    gl.clear(gl.COLOR_BUFFER_BIT | gl.DEPTH_BUFFER_BIT);

    if (items.length > 0) {
      this._uploadFrameUbo({ ...baseFrameUniforms, viewProj, clipPlaneEnabled: false });
      gl.useProgram(this.objectIdProg);
      for (let i = 0; i < items.length; i += 1) {
        const item = items[i];
        this._uploadObjectUbo(item, false);
        const enc = encodeObjectIdVec4(item.stableId);
        gl.uniform4f(this.objectIdLoc.objectIdEncoded, enc[0], enc[1], enc[2], enc[3]);
        if (item.mat.doubleSided) {
          gl.disable(gl.CULL_FACE);
        } else {
          gl.enable(gl.CULL_FACE);
          gl.cullFace(gl.BACK);
        }
        this._drawPrimitive(item);
      }
      gl.bindVertexArray(null);
    }
    gl.bindFramebuffer(gl.FRAMEBUFFER, null);
  }

  _runSelectiveMaskPass(viewProj, items, baseFrameUniforms) {
    const gl = this.gl;
    gl.bindFramebuffer(gl.FRAMEBUFFER, this.selectiveMaskFbo);
    gl.viewport(0, 0, this.drawingBufferWidth, this.drawingBufferHeight);
    gl.colorMask(true, true, true, true);
    gl.depthMask(true);
    gl.enable(gl.DEPTH_TEST);
    gl.depthFunc(gl.LESS);
    gl.disable(gl.BLEND);
    gl.clearColor(0.0, 0.0, 0.0, 1.0);
    gl.clearDepth(1.0);
    gl.clear(gl.COLOR_BUFFER_BIT | gl.DEPTH_BUFFER_BIT);

    if (items.length > 0) {
      this._uploadFrameUbo({ ...baseFrameUniforms, viewProj, clipPlaneEnabled: false });
      gl.useProgram(this.selectiveMaskProg);
      for (let i = 0; i < items.length; i += 1) {
        const item = items[i];
        this._uploadObjectUbo(item, false);
        gl.uniform1f(this.selectiveMaskLoc.maskWeight, item.selectiveBloom ? 1.0 : 0.0);
        if (item.mat.doubleSided) gl.disable(gl.CULL_FACE);
        else { gl.enable(gl.CULL_FACE); gl.cullFace(gl.BACK); }
        this._drawPrimitive(item);
      }
      gl.bindVertexArray(null);
    }
    gl.bindFramebuffer(gl.FRAMEBUFFER, null);
  }

  _runDepthHazePass(viewProj, camPos, hazeStrength, hazeNear, hazeFar, hazeSplitX, hazeColor) {
    const gl = this.gl;
    const invViewProj = mat4Invert(viewProj);
    if (!invViewProj) return;
    gl.disable(gl.DEPTH_TEST);
    gl.depthMask(false);
    gl.disable(gl.CULL_FACE);
    gl.enable(gl.BLEND);
    gl.blendFunc(gl.SRC_ALPHA, gl.ONE_MINUS_SRC_ALPHA);
    gl.useProgram(this.depthHazeProg);
    gl.activeTexture(gl.TEXTURE0);
    gl.bindTexture(gl.TEXTURE_2D, this.prepassDepthTex);
    gl.uniform1i(this.depthHazeLoc.depthTex, 0);
    gl.uniformMatrix4fv(this.depthHazeLoc.invViewProj, false, invViewProj);
    gl.uniform3f(this.depthHazeLoc.cameraPos, camPos[0], camPos[1], camPos[2]);
    gl.uniform4f(this.depthHazeLoc.hazeParams, hazeStrength, hazeNear, hazeFar, hazeSplitX);
    gl.uniform3f(this.depthHazeLoc.hazeColor, hazeColor[0], hazeColor[1], hazeColor[2]);
    gl.bindVertexArray(this.fullscreenVao);
    gl.drawArrays(gl.TRIANGLES, 0, 6);
    gl.bindVertexArray(null);
    gl.disable(gl.BLEND);
    gl.depthMask(true);
  }

  _runHelperOverlayPass(viewProj, helpersCfg, visibleItems = []) {
    const gl = this.gl;
    if (!this.helpers || !this._helperVao) return;
    let batch = this.helpers.buildBatch();
    if ((!batch || batch.vertexCount <= 0) && helpersCfg && typeof helpersCfg === "object") {
      const transient = new DebugHelperOverlay({ visible: true });
      const anyExplicit =
        helpersCfg.axes !== undefined ||
        helpersCfg.grid !== undefined ||
        helpersCfg.bounds !== undefined;
      if (helpersCfg.axes || (!anyExplicit && helpersCfg.enabled)) {
        transient.addAxes(typeof helpersCfg.axes === "object" ? helpersCfg.axes : { size: 1.5 });
      }
      if (helpersCfg.grid || (!anyExplicit && helpersCfg.enabled)) {
        transient.addGrid(
          typeof helpersCfg.grid === "object" ? helpersCfg.grid : { size: 6.0, divisions: 12 },
        );
      }
      if (helpersCfg.bounds && Array.isArray(visibleItems)) {
        for (let i = 0; i < visibleItems.length; i += 1) {
          const b = visibleItems[i]?.worldBounds;
          if (b && b.min && b.max) {
            transient.addBounds({ min: b.min, max: b.max });
          }
        }
      }
      batch = transient.buildBatch();
    }
    if (!batch || batch.vertexCount <= 0) return;

    // Isolated post-overlay pass: depthWrite=false, zero bloom input (HELPER_ISOLATION_CONTRACT)
    gl.bindFramebuffer(gl.FRAMEBUFFER, null);
    gl.viewport(0, 0, this.drawingBufferWidth, this.drawingBufferHeight);
    gl.disable(gl.DEPTH_TEST);
    gl.depthMask(false);
    gl.disable(gl.CULL_FACE);
    gl.disable(gl.BLEND);

    gl.bindVertexArray(this._helperVao);
    gl.bindBuffer(gl.ARRAY_BUFFER, this._helperPosVbo);
    gl.bufferData(gl.ARRAY_BUFFER, batch.positions, gl.DYNAMIC_DRAW);
    gl.bindBuffer(gl.ARRAY_BUFFER, this._helperColVbo);
    gl.bufferData(gl.ARRAY_BUFFER, batch.colors, gl.DYNAMIC_DRAW);

    gl.useProgram(this.helperLineProg);
    gl.uniformMatrix4fv(this.helperLineLoc.viewProj, false, viewProj);
    gl.drawArrays(gl.LINES, 0, batch.vertexCount);
    gl.bindVertexArray(null);
    gl.bindBuffer(gl.ARRAY_BUFFER, null);
    gl.depthMask(true);
    this.drawCallsLastFrame += 1;
  }

  _runPlanarReflectionPass(
    viewProj,
    camPos,
    floorCfg,
    opaqueItems,
    transmissiveItems,
    blendItems,
    params,
    baseFrameUniforms,
  ) {
    const gl = this.gl;
    const floorY = floorCfg.y ?? 0.0;
    const reflMat = new Float32Array([
      1, 0, 0, 0,
      0, -1, 0, 0,
      0, 0, 1, 0,
      0, 2.0 * floorY, 0, 1,
    ]);
    const reflViewProj = mat4Multiply(viewProj, reflMat);
    const reflCamPos = [camPos[0], 2.0 * floorY - camPos[1], camPos[2]];

    gl.bindFramebuffer(gl.FRAMEBUFFER, this.reflectionFbo);
    gl.viewport(0, 0, this.reflWidth, this.reflHeight);
    gl.colorMask(true, true, true, true);
    gl.depthMask(true);
    gl.disable(gl.SCISSOR_TEST);
    gl.clearColor(0.0, 0.0, 0.0, 0.0);
    gl.clearDepth(1.0);
    gl.clear(gl.COLOR_BUFFER_BIT | gl.DEPTH_BUFFER_BIT);

    // Mirror transform flips clip-space winding; switch frontFace so culling & gl_FrontFacing stay exact.
    gl.frontFace(gl.CW);

    const reflUniforms = {
      ...baseFrameUniforms,
      viewProj: reflViewProj,
      prevViewProj: reflViewProj,
      camPos: reflCamPos,
      viewportW: this.reflWidth,
      viewportH: this.reflHeight,
      gtaoEnabled: false,
      hasTransmissionScene: false,
      clipPlaneEnabled: true,
      clipPlaneY: floorY - 0.003,
    };
    this._uploadFrameUbo(reflUniforms);

    if (opaqueItems.length > 0 || transmissiveItems.length > 0) {
      gl.enable(gl.DEPTH_TEST);
      gl.depthFunc(gl.LESS);
      gl.depthMask(true);
      gl.disable(gl.BLEND);
      this._drawMoonBitList(opaqueItems, 3, reflUniforms, { gtaoActive: false });
      this._drawMoonBitList(transmissiveItems, 3, reflUniforms, { gtaoActive: false });
      gl.bindVertexArray(null);
    }

    if (params.flows) {
      const stats = this.flowSystem.render(
        params.flows,
        reflViewProj,
        reflCamPos,
        this.reflHeight,
        params.time ?? 0,
        { clipPlaneEnabled: true, clipPlaneY: floorY - 0.003 },
      );
      this.drawCallsLastFrame += stats.drawCalls;
      this.triangleCountLastFrame += stats.triangles;
    }

    if (blendItems.length > 0) {
      this._uploadFrameUbo(reflUniforms);
      gl.enable(gl.DEPTH_TEST);
      gl.depthFunc(gl.LEQUAL);
      gl.depthMask(false);
      gl.enable(gl.BLEND);
      gl.blendFunc(gl.SRC_ALPHA, gl.ONE_MINUS_SRC_ALPHA);
      this._drawMoonBitList(blendItems, 3, reflUniforms, { gtaoActive: false });
      gl.bindVertexArray(null);
      gl.disable(gl.BLEND);
      gl.depthMask(true);
    }

    gl.frontFace(gl.CCW);

    // Dense Multi-Pass Separable Gaussian Roughness Blur (H -> blurFbo, V -> reflectionFbo).
    const roughness = Math.max(0.0, Math.min(1.0, floorCfg.roughness ?? 0.18));
    const totalBlur = Math.min(4.0, roughness * 8.5);
    const passCount = totalBlur <= 0.08 ? 0 : Math.min(4, Math.max(1, Math.ceil(totalBlur / 1.1)));
    if (passCount > 0) {
      gl.disable(gl.DEPTH_TEST);
      gl.depthMask(false);
      gl.disable(gl.CULL_FACE);
      gl.disable(gl.BLEND);
      gl.useProgram(this.reflBlurProg);
      gl.uniform1i(this.reflBlurLoc.src, 0);
      gl.bindVertexArray(this.fullscreenVao);

      for (let p = 0; p < passCount; p += 1) {
        const stride = Math.min(1.25, (totalBlur / passCount) * (0.85 + 0.15 * p));
        gl.bindFramebuffer(gl.FRAMEBUFFER, this.reflectionBlurFbo);
        gl.viewport(0, 0, this.reflWidth, this.reflHeight);
        gl.activeTexture(gl.TEXTURE0);
        gl.bindTexture(gl.TEXTURE_2D, this.reflectionTex);
        gl.uniform2f(this.reflBlurLoc.texelStep, stride / this.reflWidth, 0.0);
        gl.drawArrays(gl.TRIANGLES, 0, 6);

        gl.bindFramebuffer(gl.FRAMEBUFFER, this.reflectionFbo);
        gl.viewport(0, 0, this.reflWidth, this.reflHeight);
        gl.activeTexture(gl.TEXTURE0);
        gl.bindTexture(gl.TEXTURE_2D, this.reflectionBlurTex);
        gl.uniform2f(this.reflBlurLoc.texelStep, 0.0, stride / this.reflHeight);
        gl.drawArrays(gl.TRIANGLES, 0, 6);
      }

      gl.bindVertexArray(null);
      gl.depthMask(true);
    }

    gl.bindFramebuffer(gl.FRAMEBUFFER, null);
    return true;
  }

  _renderMultiLightShadowArray(
    normalizedLights,
    packedLights,
    allCasters,
    viewProj,
    near,
    far,
    fovY,
    aspect,
    floorY,
    params,
  ) {
    const gl = this.gl;
    const shadowMatrices16 = new Array(MAX_SHADOW_LAYERS).fill(null);
    const layerParams16 = new Array(MAX_SHADOW_LAYERS).fill(null);
    const cascadeSplits = [1e6, 1e6, 1e6, 1e6];
    let primaryCascadeCount = 1;
    let primaryLightViewProj = mat4Identity();
    let primaryFrustumSize = 16.0;
    let primaryDepthRange = 32.0;

    // Always start from the MoonBit-packed 5,152-byte light buffer
    const lightBytes = this._lightUboScratch;
    if (packedLights.bufferBytes && packedLights.bufferBytes.byteLength === LIGHT_UBO_BYTE_LENGTH) {
      lightBytes.set(packedLights.bufferBytes);
    } else {
      lightBytes.fill(0);
    }
    const lightView = new DataView(lightBytes.buffer, lightBytes.byteOffset, lightBytes.byteLength);

    const reqShadows = params.shadows === false ? { enabled: false } : params.shadows || {};
    const shadowsEnabled =
      reqShadows.enabled !== undefined
        ? Boolean(reqShadows.enabled)
        : Boolean(this.shadowConfig.enabled);
    const anyShadowLight =
      shadowsEnabled && normalizedLights.some((l) => Boolean(l.castsShadow));
    this._lastShadowLayersRendered = 0;
    this.lastShadowDegradations = [];
    this._lastCullingStats.shadowEvaluated = 0;
    this._lastCullingStats.shadowVisible = 0;
    this._lastCullingStats.shadowCulled = 0;

    if (!anyShadowLight) {
      lightView.setUint32(8, 0, true);
      const activeCnt = Math.min(64, packedLights.activeCount | 0);
      for (let s = 0; s < activeCnt; s += 1) {
        const recOff = 32 + s * 80;
        lightView.setUint32(recOff + 72, 0xffffffff, true);
        const f = lightView.getUint32(recOff + 76, true);
        lightView.setUint32(recOff + 76, (f & ~5) >>> 0, true);
      }
      gl.bindBuffer(gl.UNIFORM_BUFFER, this.lightUbo);
      gl.bufferSubData(gl.UNIFORM_BUFFER, 0, lightBytes);
      gl.bindBufferBase(gl.UNIFORM_BUFFER, LIGHT_UBO_BINDING_POINT, this.lightUbo);
      this._uploadShadowMatrixUbo(shadowMatrices16, layerParams16);
      return {
        ran: false,
        primaryLightViewProj,
        primaryFrustumSize,
        primaryDepthRange,
        cascadeCount: 1,
        cascadeSplits,
      };
    }
    const csmCascades = Math.max(
      2,
      Math.min(
        4,
        (reqShadows.csm?.cascadeCount ??
          reqShadows.cascades ??
          this.shadowConfig.cascades ??
          4) | 0,
      ),
    );
    const requestedMaxLayers = Math.max(
      1,
      Math.min(
        MAX_SHADOW_LAYERS,
        (reqShadows.maxShadowLayers ?? this.shadowConfig.maxShadowLayers ?? MAX_SHADOW_LAYERS) | 0,
      ),
    );
    const requestedShadowRes = Math.max(
      256,
      Math.min(4096, (reqShadows.size ?? this.shadowConfig.size) | 0),
    );
    let requestedLayers = 0;
    for (let i = 0; i < normalizedLights.length; i += 1) {
      const l = normalizedLights[i];
      if (!l.castsShadow) continue;
      const t = String(l.type || "").toLowerCase();
      if (t === "directional") requestedLayers += csmCascades;
      else if (t === "point") requestedLayers += 6;
      else if (t === "spot") requestedLayers += 1;
    }

    // Match planner resolution to the runtime's actual allocation budget (> 4 layers -> <= 1024),
    // and automatically step down (2048 -> 1024 -> 512 -> 256) if SHADOW_MEMORY_EXCEEDS_PROFILE fires.
    const initialPlanRes =
      requestedLayers > 4 ? Math.min(requestedShadowRes, 1024) : requestedShadowRes;
    const candidateResolutions = [initialPlanRes];
    for (const r of [1024, 512, 256]) {
      if (r < candidateResolutions[candidateResolutions.length - 1]) {
        candidateResolutions.push(r);
      }
    }

    let plan = null;
    let plannedRes = initialPlanRes;
    const maxShadowBytesOpt =
      reqShadows.maxShadowBytes !== undefined ? { maxShadowBytes: reqShadows.maxShadowBytes | 0 } : {};
    for (let ri = 0; ri < candidateResolutions.length; ri += 1) {
      const candRes = candidateResolutions[ri];
      const candPlan = planShadowBudget({
        lights: normalizedLights,
        backend: this.backend,
        maxShadowLayers: requestedMaxLayers,
        maxShadowMapResolution: candRes,
        ...maxShadowBytesOpt,
        csm: {
          cascadeCount: csmCascades,
          near,
          far: Math.min(far, reqShadows.maxDistance ?? 60.0),
          lambda: reqShadows.csm?.lambda ?? 0.65,
          mapResolution: candRes,
        },
        camera: { near, far, fovY, aspect },
        activeGeneration: this.generation,
        ownerGeneration: this.generation,
      });
      plan = candPlan;
      plannedRes = candRes;
      const hasMemDegradation =
        candPlan &&
        candPlan.ok &&
        Array.isArray(candPlan.degradations) &&
        candPlan.degradations.some((d) => d && d.reasonCode === "SHADOW_MEMORY_EXCEEDS_PROFILE");
      if (!hasMemDegradation) {
        break;
      }
    }
    if (plan && plan.ok) {
      this.lastShadowPlan = plan;
    }
    this.lastShadowDegradations =
      plan && Array.isArray(plan.degradations) ? plan.degradations.slice() : [];

    const allocs = plan && plan.ok && Array.isArray(plan.liveAllocations) ? plan.liveAllocations : [];
    const usedLayers = Math.min(
      MAX_SHADOW_LAYERS,
      Math.max(1, (plan && plan.ok ? plan.usedLayers : 0) || 1),
    );
    this._initShadowMap(usedLayers, plannedRes);

    // Clear stale shadow flags on all active slots before stamping only live allocations.
    const activeCnt = Math.min(64, packedLights.activeCount | 0);
    for (let s = 0; s < activeCnt; s += 1) {
      const recOff = 32 + s * 80;
      lightView.setUint32(recOff + 72, 0xffffffff, true);
      const f = lightView.getUint32(recOff + 76, true);
      lightView.setUint32(recOff + 76, (f & ~5) >>> 0, true);
    }

    const lightByStableId = new Map();
    for (let i = 0; i < normalizedLights.length; i += 1) {
      lightByStableId.set(normalizedLights[i].stableId, normalizedLights[i]);
    }
    const selectedIds = Array.isArray(packedLights.selectedIds) ? packedLights.selectedIds : [];
    const slotByStableId = new Map();
    for (let s = 0; s < selectedIds.length; s += 1) {
      slotByStableId.set(selectedIds[s], s);
    }

    const invViewProj = mat4Invert(viewProj);
    const renderedLayers = [];

    for (let ai = 0; ai < allocs.length; ai += 1) {
      const alloc = allocs[ai];
      const l = lightByStableId.get(alloc.lightStableId);
      const slot = slotByStableId.get(alloc.lightStableId);
      if (!l || slot === undefined) continue;
      const startLayer = alloc.startLayer | 0;
      const layerCount = Math.max(1, alloc.layerCount | 0);
      if (startLayer < 0 || startLayer + layerCount > this.shadowArrayLayers) continue;

      // Patch canonical 5,152B LightBuffer record light_meta.z (shadow start layer) & light_meta.w (flags)
      const recOff = 32 + slot * 80;
      lightView.setUint32(recOff + 72, startLayer >>> 0, true);
      let flagsU32 = lightView.getUint32(recOff + 76, true) | 1; // bit 0: casts_shadow
      const kind = String(alloc.lightKind || l.type || "").toLowerCase();
      if (kind === "directional") {
        if (layerCount > 1) flagsU32 |= 4; // bit 2: is_csm
        else flagsU32 &= ~4;
      }
      lightView.setUint32(recOff + 76, flagsU32 >>> 0, true);

      if (kind === "directional") {
        const travelDir = normalize3(l.direction || [-0.52, -0.76, -0.39], [-0.52, -0.76, -0.39]);
        const toLightDir = [-travelDir[0], -travelDir[1], -travelDir[2]];
        if (layerCount === 1 || !invViewProj) {
          const fit = this._fitShadowFrustum(
            toLightDir,
            l.shadowTarget || [0, 0.5, 0],
            l.shadowRadius ?? 8.5,
            floorY,
            allCasters,
          );
          shadowMatrices16[startLayer] = fit.lightViewProj;
          layerParams16[startLayer] = [
            this.shadowConfig.bias,
            this.shadowConfig.normalBias,
            this.shadowConfig.lightSize,
            fit.frustumSize,
          ];
          renderedLayers.push({ layer: startLayer, lightViewProj: fit.lightViewProj });
          if (ai === 0) {
            primaryLightViewProj = fit.lightViewProj;
            primaryFrustumSize = fit.frustumSize;
            primaryDepthRange = fit.depthRange;
            primaryCascadeCount = 1;
          }
        } else {
          const planCascades = Array.isArray(plan.cascades) ? plan.cascades : [];
          primaryCascadeCount = Math.min(4, layerCount);
          const maxDist = Math.min(far, reqShadows.maxDistance ?? 60.0);
          for (let c = 0; c < primaryCascadeCount; c += 1) {
            const pc = planCascades[c];
            const cNear = pc ? pc.nearDistance : near + ((maxDist - near) * c) / primaryCascadeCount;
            const cFar = pc ? pc.farDistance : near + ((maxDist - near) * (c + 1)) / primaryCascadeCount;
            cascadeSplits[c] = cFar;
            const nearFrac = Math.max(0.0, Math.min(1.0, (cNear - near) / Math.max(far - near, 0.1)));
            const farFrac = Math.max(nearFrac + 0.005, Math.min(1.0, (cFar - near) / Math.max(far - near, 0.1)));
            const fit =
              c === 0 && allCasters.length > 0 && reqShadows.csmTightFirst !== false
                ? this._fitShadowFrustum(toLightDir, l.shadowTarget || [0, 0.5, 0], l.shadowRadius ?? 8.5, floorY, allCasters)
                : computeCsmCascadeViewProj(invViewProj, toLightDir, nearFrac, farFrac, allCasters, this.shadowArraySize);
            const layer = startLayer + c;
            shadowMatrices16[layer] = fit.lightViewProj;
            layerParams16[layer] = [
              this.shadowConfig.bias * (1.0 + c * 0.45),
              this.shadowConfig.normalBias * (1.0 + c * 0.4),
              this.shadowConfig.lightSize,
              fit.frustumSize,
            ];
            renderedLayers.push({ layer, lightViewProj: fit.lightViewProj });
            if (c === 0 && ai === 0) {
              primaryLightViewProj = fit.lightViewProj;
              primaryFrustumSize = fit.frustumSize;
              primaryDepthRange = fit.depthRange;
            }
          }
        }
      } else if (kind === "spot") {
        const pos = l.position || [0, 4, 0];
        const dir = l.direction || [0, -1, 0];
        const outerCos =
          l.outerConeCos !== undefined
            ? l.outerConeCos
            : l.outerConeAngle !== undefined
              ? Math.cos(l.outerConeAngle)
              : 0.707;
        const fit = computeSpotLightViewProj(pos, dir, outerCos, l.range ?? 20.0);
        shadowMatrices16[startLayer] = fit.lightViewProj;
        layerParams16[startLayer] = [
          this.shadowConfig.bias * 1.25,
          this.shadowConfig.normalBias,
          this.shadowConfig.lightSize,
          fit.frustumSize,
        ];
        renderedLayers.push({ layer: startLayer, lightViewProj: fit.lightViewProj });
      } else if (kind === "point") {
        const pos = l.position || [0, 3, 0];
        const faces = computePointLightFaceViewProjs(pos, l.range ?? 20.0);
        for (let fIdx = 0; fIdx < Math.min(6, layerCount); fIdx += 1) {
          const layer = startLayer + fIdx;
          const fit = faces[fIdx];
          shadowMatrices16[layer] = fit.lightViewProj;
          layerParams16[layer] = [
            this.shadowConfig.bias * 1.5,
            this.shadowConfig.normalBias * 1.2,
            this.shadowConfig.lightSize,
            fit.frustumSize,
          ];
          renderedLayers.push({ layer, lightViewProj: fit.lightViewProj });
        }
      }
    }

    // Update header shadow_layer_count (u32[2] at offset 8) & upload canonical LightBuffer (point 2) + ShadowMatrixUbo (point 3)
    lightView.setUint32(8, renderedLayers.length >>> 0, true);
    gl.bindBuffer(gl.UNIFORM_BUFFER, this.lightUbo);
    gl.bufferSubData(gl.UNIFORM_BUFFER, 0, lightBytes);
    gl.bindBufferBase(gl.UNIFORM_BUFFER, LIGHT_UBO_BINDING_POINT, this.lightUbo);
    this._uploadShadowMatrixUbo(shadowMatrices16, layerParams16);

    if (renderedLayers.length === 0 || allCasters.length === 0) {
      return {
        ran: false,
        primaryLightViewProj,
        primaryFrustumSize,
        primaryDepthRange,
        cascadeCount: primaryCascadeCount,
        cascadeSplits,
      };
    }

    const sSize = this.shadowArraySize;
    gl.bindFramebuffer(gl.FRAMEBUFFER, this.shadowFbo);
    gl.viewport(0, 0, sSize, sSize);
    gl.colorMask(false, false, false, false);
    gl.depthMask(true);
    gl.enable(gl.DEPTH_TEST);
    gl.depthFunc(gl.LESS);
    gl.disable(gl.BLEND);
    gl.enable(gl.POLYGON_OFFSET_FILL);
    gl.polygonOffset(1.4, 2.2);

    for (let li = 0; li < renderedLayers.length; li += 1) {
      const { layer, lightViewProj } = renderedLayers[li];
      gl.framebufferTextureLayer(
        gl.FRAMEBUFFER,
        gl.DEPTH_ATTACHMENT,
        this.shadowArrayTex,
        0,
        layer,
      );
      gl.clearDepth(1.0);
      gl.clear(gl.DEPTH_BUFFER_BIT);

      // Cull casters independently against THIS shadow layer's viewProj frustum!
      const shadowCull = this._cullItemsForView(allCasters, lightViewProj, {
        backend: "webgl2",
        viewType: `shadow_layer_${layer}`,
        shadowCastersOnly: true,
        cull: true,
      });
      this._lastCullingStats.shadowEvaluated += shadowCull.evaluated;
      this._lastCullingStats.shadowVisible += shadowCull.visible.length;
      this._lastCullingStats.shadowCulled += shadowCull.culled;

      if (shadowCull.visible.length > 0) {
        const shadowFrame = {
          viewProj: lightViewProj,
          prevViewProj: lightViewProj,
          camPos: [0, 0, 0],
          viewportW: sSize,
          viewportH: sSize,
          clipPlaneEnabled: false,
        };
        this._uploadFrameUbo(shadowFrame);
        this._drawMoonBitList(shadowCull.visible, 1, shadowFrame, { gtaoActive: false });
      }
    }

    gl.bindVertexArray(null);
    gl.disable(gl.POLYGON_OFFSET_FILL);
    gl.colorMask(true, true, true, true);
    gl.bindFramebuffer(gl.FRAMEBUFFER, null);
    this._lastShadowLayersRendered = renderedLayers.length;

    return {
      ran: true,
      primaryLightViewProj,
      primaryFrustumSize,
      primaryDepthRange,
      cascadeCount: primaryCascadeCount,
      cascadeSplits,
    };
  }

  async _executeWebGpuFrameAsync(params, admitted, packedLights, frameStartMs) {
    const makeNotExec = (code, message, extra = {}) => {
      const refusal = makeTypedRefusal(code, message, {
        backend: this.backend,
        frameRev: this.frameRev,
        generation: this.generation,
        drawCalls: 0,
        drawCount: 0,
        triangles: 0,
        readbackRgba: null,
        readbackSource: "none",
        deviceRetained: this.deviceRetained,
        ...extra,
      });
      this.lastRefusal = refusal;
      return refusal;
    };

    if (!this.webgpuBackend || this.webgpuBackend.disposed || this.webgpuBackend.isLost) {
      return makeNotExec(
        "WEBGPU_NOT_EXECUTABLE",
        "WebGPU backend or GPUDevice is unavailable or lost",
      );
    }

    const cam = params.camera || null;
    const width = Math.max(1, Math.floor(params.width ?? this.drawingBufferWidth));
    const height = Math.max(1, Math.floor(params.height ?? this.drawingBufferHeight));
    let viewProj = params.viewProj || null;
    let camPos = cam?.position || cam?.pos || [0, 0, 4];
    let remapClipZ = false;
    if (!viewProj && (cam || params.viewMatrix || params.projMatrix)) {
      const target = cam?.target || [0, 0, 0];
      const up = cam?.up || [0, 1, 0];
      const fovY = cam?.fovY ?? (42 * Math.PI) / 180;
      const near = cam?.near ?? 0.1;
      const far = cam?.far ?? 120.0;
      const viewMat = cam?.viewMatrix || cam?.view || params.viewMatrix || mat4LookAt(camPos, target, up);
      let projMat = cam?.projMatrix || cam?.proj || params.projMatrix || null;
      if (!projMat) {
        projMat = createProjectionMatrix(
          { type: "perspective", fovY, aspect: width / height, near, far },
          "webgpu",
        );
      } else {
        remapClipZ = cam?.remapClipZ !== undefined ? Boolean(cam.remapClipZ) : true;
      }
      viewProj = mat4Multiply(projMat, viewMat);
    }

    // Build real drawItems from explicit params.drawItems / params.meshes / params.instances.
    // Fall back to all uploaded WebGPU models ONLY when selection is omitted.
    const drawItems = [];
    let totalTriangles = 0;

    const hasExplicitDrawItems = Array.isArray(params.drawItems);
    const hasExplicitSelection =
      Array.isArray(params.meshes) || Array.isArray(params.instances);

    if (hasExplicitDrawItems) {
      for (let i = 0; i < params.drawItems.length; i += 1) {
        drawItems.push(params.drawItems[i]);
      }
      if (drawItems.length === 0) {
        return makeNotExec(
          "WEBGPU_NOT_EXECUTABLE",
          "Explicit empty mesh selection",
        );
      }
    } else {
      let meshEntries;
      if (hasExplicitSelection) {
        if (Array.isArray(params.meshes) && Array.isArray(params.instances)) {
          meshEntries = [...params.meshes, ...params.instances];
        } else if (Array.isArray(params.meshes)) {
          meshEntries = params.meshes;
        } else {
          meshEntries = params.instances;
        }
        if (meshEntries.length === 0) {
          return makeNotExec(
            "WEBGPU_NOT_EXECUTABLE",
            "Explicit empty mesh selection",
          );
        }
      } else {
        meshEntries = Array.from(this.models.keys()).map((name) => ({ model: name }));
      }

      const collected = this._collectDrawItems(meshEntries, viewProj, {
        backend: "webgpu",
        camPos,
        time: params.time ?? 0,
        cull: Boolean(viewProj) && params.cull !== false,
      });
      const allVis = [
        ...collected.opaqueItems,
        ...collected.transmissiveItems,
        ...collected.blendItems,
      ];
      for (let i = 0; i < allVis.length; i += 1) {
        const it = allVis[i];
        const gpuId = it.prim.webgpuMeshId;
        if (!gpuId) continue;
        drawItems.push({
          id: gpuId,
          instanceCount: it.instanceCount || 1,
          modelMatrix: it.worldMat,
          baseColor: it.mat?.baseColorFactor || null,
          metallic: it.mat?.metallicFactor,
          roughness: it.mat?.roughnessFactor,
        });
        totalTriangles += (it.prim.triangleCount || 0) * (it.instanceCount || 1);
      }
    }

    if (drawItems.length === 0) {
      return makeNotExec(
        "WEBGPU_NOT_EXECUTABLE",
        hasExplicitSelection
          ? "Explicit empty mesh selection"
          : "No uploaded WebGPU meshes or drawItems available to execute on GPUDevice",
      );
    }

    const cc = params.clearColor || this.clearColor || [0.006, 0.01, 0.022, 1.0];
    const clearColorObj = Array.isArray(cc)
      ? { r: cc[0] ?? 0, g: cc[1] ?? 0, b: cc[2] ?? 0, a: cc[3] ?? 1 }
      : cc;

    // Copy canonical 5,152B MoonBit light UBO and populate ambient_rgb_exposure header (bytes 16..31)
    // plus distant directional light positions for canonical WGSL lighting evaluation.
    const wgpuLightBytes = new Uint8Array(LIGHT_UBO_BYTE_LENGTH);
    if (packedLights.bufferBytes && packedLights.bufferBytes.byteLength === LIGHT_UBO_BYTE_LENGTH) {
      wgpuLightBytes.set(packedLights.bufferBytes);
    }
    const wgpuLightView = new DataView(wgpuLightBytes.buffer);
    const amb = params.ambientRgb || [0.08, 0.09, 0.12];
    const wgpuExposure = Number.isFinite(params.exposure) ? params.exposure : this.exposure;
    wgpuLightView.setFloat32(16, amb[0] ?? 0.08, true);
    wgpuLightView.setFloat32(20, amb[1] ?? 0.09, true);
    wgpuLightView.setFloat32(24, amb[2] ?? 0.12, true);
    wgpuLightView.setFloat32(28, wgpuExposure > 0 ? wgpuExposure : 1.0, true);
    const wgpuLightCount = Math.min(64, wgpuLightView.getUint32(0, true));
    for (let li = 0; li < wgpuLightCount; li += 1) {
      const recOff = 32 + li * 80;
      const lType = wgpuLightView.getUint32(recOff + 64, true);
      if (lType === 0) {
        const px = wgpuLightView.getFloat32(recOff + 0, true);
        const py = wgpuLightView.getFloat32(recOff + 4, true);
        const pz = wgpuLightView.getFloat32(recOff + 8, true);
        if (Math.hypot(px, py, pz) < 1e-4) {
          const dx = wgpuLightView.getFloat32(recOff + 16, true);
          const dy = wgpuLightView.getFloat32(recOff + 20, true);
          const dz = wgpuLightView.getFloat32(recOff + 24, true);
          const dLen = Math.hypot(dx, dy, dz) || 1.0;
          wgpuLightView.setFloat32(recOff + 0, (-dx / dLen) * 1000.0, true);
          wgpuLightView.setFloat32(recOff + 4, (-dy / dLen) * 1000.0, true);
          wgpuLightView.setFloat32(recOff + 8, (-dz / dLen) * 1000.0, true);
        }
      }
    }

    const gpuRes = await this.webgpuBackend.executeFrame({
      generation: this.generation,
      width,
      height,
      drawItems,
      lightUboBytes: wgpuLightBytes,
      exposure: wgpuExposure,
      camera: cam ? { ...cam, position: camPos, remapClipZ } : null,
      viewProj,
      cameraPosition: camPos,
      clearColor: clearColorObj,
      requireDraw: true,
      shadows: params.shadows,
      postProcess: params.postProcess,
      enableShadowPass: params.enableShadowPass ?? (params.shadows?.enabled !== false),
      enablePostProcess: params.enablePostProcess ?? (params.postProcess?.enabled !== false),
      readbackPass: params.readbackPass || "pbr_3d",
    });

    if (!gpuRes || !gpuRes.ok || !(gpuRes.drawCalls >= 1)) {
      return makeNotExec(
        gpuRes?.code || "WEBGPU_NOT_EXECUTABLE",
        gpuRes?.error || "WebGPU executeFrame did not complete with real GPU draws",
        {
          validationErrors: gpuRes?.validationErrors || [],
          internalErrors: gpuRes?.internalErrors || [],
          shaderDigests: gpuRes?.shaderDigests || {},
        },
      );
    }

    this.drawCallsLastFrame = gpuRes.drawCalls;
    this.triangleCountLastFrame = totalTriangles;
    this._lastWebGpuFrameResult = gpuRes;
    if (gpuRes.shaderDigests && typeof gpuRes.shaderDigests === "object") {
      for (const [k, sha] of Object.entries(gpuRes.shaderDigests)) {
        this.linkedShaderDigests[`webgpu:${k}`] = {
          variantKey: `webgpu:${k}`,
          backend: "webgpu",
          wgslSha256: sha,
          abiDigest: this.abiDigest,
        };
      }
    }

    const elapsed = Math.max(0, nowMs() - frameStartMs);
    this._recordFrameTime(elapsed);
    return {
      ok: true,
      refused: false,
      backend: "webgpu",
      adapterClass: this.adapterClass,
      frameRev: this.frameRev,
      generation: this.generation,
      hostCrossings: this.lastSubmissionCrossings,
      activeLightCount: packedLights.activeCount,
      drawCalls: gpuRes.drawCalls,
      drawCount: gpuRes.drawCount ?? gpuRes.drawCalls,
      triangles: this.triangleCountLastFrame,
      width: gpuRes.width,
      height: gpuRes.height,
      readbackRgba: gpuRes.readbackRgba,
      readbackSource: gpuRes.readbackSource,
      passReadbacks: gpuRes.passReadbacks,
      shaderDigests: gpuRes.shaderDigests,
      deviceRetained: this.deviceRetained,
    };
  }

  async renderFrameAsync(params = {}) {
    return await this.renderFrame(params);
  }

  renderFrame(params = {}) {
    const frameStartMs = nowMs();

    // --- PRE-GPU ATOMIC ENVELOPE + LIGHT ADMISSION (ZERO GPU CALLS ON REFUSAL!) ---
    // S-13: ONLY trust module-private ADMITTED_ENVELOPE_TOKEN symbol (NEVER caller-spoofable `_prevalidatedEnvelope`!)
    const sealedTok = params && params[ADMITTED_ENVELOPE_TOKEN];
    let admitted =
      sealedTok &&
      sealedTok.runtime === this &&
      sealedTok.generation === this.generation &&
      sealedTok.admitted &&
      sealedTok.admitted.ok === true
        ? sealedTok.admitted
        : null;

    if (!admitted) {
      const envInput =
        params.envelope && typeof params.envelope === "object"
          ? {
              ...params.envelope,
              expectedGen:
                params.envelope.expectedGen ??
                params.envelope.generation ??
                params.expectedGen ??
                params.generation ??
                this.generation,
            }
          : {
              abiDigest: params.abiDigest !== undefined ? params.abiDigest : this.abiDigest,
              frameRev: params.frameRev ?? this.frameRev + 1,
              expectedGen: params.expectedGen ?? params.generation ?? this.generation,
              actualGen: params.actualGen,
              arenaBytes: params.arenaBytes ?? LIGHT_UBO_BYTE_LENGTH,
              spans: params.spans ?? [],
              draws: params.draws ?? [],
              frameIndex: params.frameIndex ?? this.frameRev + 1,
            };
      admitted = this._validateEnvelopeAtomic(envInput);
      if (!admitted.ok) {
        return admitted;
      }
    }

    const sealedLights = params && params[PREPACKED_LIGHTS_TOKEN];
    let packedRes =
      sealedTok &&
      sealedTok.runtime === this &&
      sealedTok.generation === this.generation &&
      sealedLights &&
      sealedLights.ok === true
        ? sealedLights
        : null;

    if (!packedRes) {
      let rawLights;
      if (params.lights !== undefined) {
        if (!Array.isArray(params.lights)) {
          const refusal = makeTypedRefusal(
            "INVALID_LIGHT_LIST",
            "params.lights must be an array",
            { generation: this.generation },
          );
          this.lastRefusal = refusal;
          this.lastSubmissionCrossings = 0;
          return refusal;
        }
        rawLights =
          params.lights.length > 0 || params.allowEmptyLights
            ? params.lights
            : this.lights && this.lights.length > 0
              ? this.lights
              : DEFAULT_LIGHTS;
      } else {
        rawLights = this.lights && this.lights.length > 0 ? this.lights : DEFAULT_LIGHTS;
      }
      packedRes = this._packAndValidateLights(rawLights);
      if (!packedRes.ok) {
        this.lastSubmissionCrossings = 0;
        return packedRes;
      }
    }

    const packedLights = packedRes.packed;
    const normalizedLights = packedRes.normalized;
    this.lastPackedLights = packedLights;
    this.frameRev = admitted.sceneRevision ?? this.frameRev + 1;
    this.lastSubmissionCrossings = admitted.hostCrossings ?? 1;

    this.drawCallsLastFrame = 0;
    this.triangleCountLastFrame = 0;
    this._shadowPassRanLastFrame = false;
    this._gtaoRanLastFrame = false;
    this._planarReflRanLastFrame = false;
    this._transmissionRanLastFrame = false;
    this._hazeActiveLastFrame = false;
    this._lastFrameLinkedShaders.clear();

    // Real WebGPU live execution path (S-03 / F-06): NEVER return { ok: true, drawCalls: 0 }!
    if (this.backend === "webgpu") {
      return this._executeWebGpuFrameAsync(params, admitted, packedLights, frameStartMs);
    }

    // Static checkpoint or absent GL context cannot execute interactive GPU draws
    if (this.backend === "static_checkpoint" || !this.gl) {
      const refusal = makeTypedRefusal(
        "WEBGPU_NOT_EXECUTABLE",
        `Backend '${this.backend}' has no live interactive GPU context to execute draws`,
        {
          backend: this.backend,
          frameRev: this.frameRev,
          generation: this.generation,
          hostCrossings: this.lastSubmissionCrossings,
          activeLightCount: packedLights.activeCount,
          drawCalls: 0,
          triangles: 0,
          readbackSource: "none",
          deviceRetained: this.deviceRetained,
          fallbackReason: this.fallbackReason,
        },
      );
      this.lastRefusal = refusal;
      return refusal;
    }

    const gl = this.gl;

    const cam = params.camera || {};
    const camPos = cam.position || cam.pos || [0, 2.4, 6.2];
    const camTarget = cam.target || [0, 0.8, 0];
    const camUp = cam.up || [0, 1, 0];
    const fovY = cam.fovY ?? (42 * Math.PI) / 180;
    const near = cam.near ?? 0.1;
    const far = cam.far ?? 120.0;
    const aspect = this.drawingBufferWidth / Math.max(1, this.drawingBufferHeight);

    const viewMat = cam.viewMatrix || cam.view || params.viewMatrix || mat4LookAt(camPos, camTarget, camUp);
    const projMat = cam.projMatrix || cam.proj || params.projMatrix || mat4Perspective(fovY, aspect, near, far);
    const viewProj = mat4Multiply(projMat, viewMat);

    // Resolve merged post-processing options early so required auxiliary targets (prepass, velocity, objectId, selectiveMask) render!
    const postOpt = params.postFx && typeof params.postFx === "object" ? params.postFx : {};
    const bloomCfg = params.bloom
      ? { ...this.bloomConfig, ...params.bloom }
      : postOpt.bloom
        ? { ...this.bloomConfig, ...postOpt.bloom }
        : this.bloomConfig;
    const selectiveBloom = params.selectiveBloom ?? postOpt.selectiveBloom ?? null;
    const exposure = params.exposure ?? postOpt.exposure ?? this.exposure;
    const tonemap = params.tonemap ?? postOpt.tonemap ?? this.tonemap;
    const vignette = params.vignette ?? postOpt.vignette ?? this.vignette;
    const fxaa = params.fxaa ?? postOpt.fxaa ?? this.fxaa;
    const aaMode = params.aaMode ?? postOpt.aaMode ?? (fxaa === false ? "none" : "fxaa");
    const smaaOpt = params.smaa ?? postOpt.smaa ?? null;
    const traaOpt = params.traa ?? postOpt.traa ?? null;
    const ssrOpt = params.ssr ?? postOpt.ssr ?? null;
    const dofOpt = params.dof ?? postOpt.dof ?? null;
    const outlineOpt = params.outline ?? postOpt.outline ?? null;
    const lut3dOpt = params.lut3d ?? postOpt.lut3d ?? null;
    const cameraCut = Boolean(params.cameraCut ?? postOpt.cameraCut ?? (traaOpt && traaOpt.cameraCut));

    const traaEnabled = aaMode === "traa" || Boolean(traaOpt && traaOpt !== false && traaOpt.enabled !== false);
    const ssrEnabled = Boolean(ssrOpt === true || (ssrOpt && typeof ssrOpt === "object" && ssrOpt.enabled !== false));
    const dofEnabled = Boolean(dofOpt === true || (dofOpt && typeof dofOpt === "object" && dofOpt.enabled !== false));
    const outlineEnabled = Boolean(
      outlineOpt === true || (outlineOpt && typeof outlineOpt === "object" && outlineOpt.enabled !== false),
    );
    const selectiveBloomNeedsMask = Boolean(
      (selectiveBloom === true ||
        (selectiveBloom && typeof selectiveBloom === "object" && selectiveBloom.enabled !== false)) &&
        !(params.selectiveMaskTex || postOpt.selectiveMaskTex || selectiveBloom?.maskTexture || selectiveBloom?.selectiveMaskTex),
    );

    const floorOverride = params.floorConfig !== undefined ? params.floorConfig : params.floor;
    const floorCfg =
      floorOverride === false
        ? { ...this.floorConfig, enabled: false }
        : floorOverride && typeof floorOverride === "object"
          ? { ...this.floorConfig, ...floorOverride }
          : this.floorConfig;
    const floorY = floorCfg.y ?? 0.0;

    const gtaoCfg = params.gtao
      ? { ...this.gtaoConfig, ...params.gtao }
      : this.gtaoConfig;

    const hazeCfg = params.haze
      ? { ...this.hazeConfig, ...params.haze }
      : this.hazeConfig;
    const hazeEnabled = params.haze
      ? params.haze.enabled !== undefined
        ? Boolean(params.haze.enabled)
        : (params.haze.strength ?? this.hazeConfig.strength) > 0.001
      : Boolean(this.hazeConfig.enabled);
    const hazeStrength = hazeEnabled
      ? Math.max(0.0, Math.min(1.0, hazeCfg.strength ?? 0.0))
      : 0.0;
    const hazeColor = resolveColor3(hazeCfg.color, [0.018, 0.032, 0.068]);
    const hazeNear = hazeCfg.near ?? 6.0;
    const hazeFar = hazeCfg.far ?? 26.0;
    const hazeSplitX = hazeCfg.splitX ?? -1.0;
    this._hazeActiveLastFrame = hazeStrength > 0.001;

    // Collect, frustum-cull per camera view, and front-to-back / back-to-front sort all draw items!
    const meshList =
      params.meshes !== undefined
        ? params.meshes
        : params.instances !== undefined
          ? params.instances
          : null;
    const { opaqueItems, transmissiveItems, blendItems, allCasters } = this._collectDrawItems(
      meshList,
      viewProj,
      { backend: "webgl2", camPos, time: params.time ?? 0, cull: params.cull !== false },
    );
    const allVisibleItems = [...opaqueItems, ...transmissiveItems, ...blendItems];

    // 1. Multi-Light Shadow Array Pass (MoonBit planShadowBudget: CSM cascades + Spot + 6-face Point + independent shadow frustum culling)
    const shadowRes = this._renderMultiLightShadowArray(
      normalizedLights,
      packedLights,
      allCasters,
      viewProj,
      near,
      far,
      fovY,
      aspect,
      floorY,
      params,
    );
    this._shadowPassRanLastFrame = shadowRes.ran;
    const lightViewProj = shadowRes.primaryLightViewProj;

    const baseFrameUniforms = {
      viewProj,
      prevViewProj: this._prevViewProj || viewProj,
      camPos,
      exposure,
      viewportW: this.drawingBufferWidth,
      viewportH: this.drawingBufferHeight,
      gtaoEnabled: false,
      hasTransmissionScene: false,
      shadowFrustumSize: shadowRes.primaryFrustumSize,
      shadowDepthRange: shadowRes.primaryDepthRange,
      cascadeCount: shadowRes.cascadeCount,
      cascadeSplits: shadowRes.cascadeSplits,
      clipPlaneY: -1e6,
      clipPlaneEnabled: false,
    };

    // 2. Depth + World-Normal Prepass (MoonBit DepthNormalPrepass) + Horizon-Based GTAO
    const needDepthPrepass =
      gtaoCfg.enabled !== false ||
      ssrEnabled ||
      dofEnabled ||
      traaEnabled ||
      outlineEnabled ||
      this._hazeActiveLastFrame;
    if (needDepthPrepass && (opaqueItems.length > 0 || floorCfg.enabled !== false)) {
      this._gtaoRanLastFrame = this._runPrepassAndGtao(
        viewMat,
        projMat,
        viewProj,
        opaqueItems,
        floorCfg,
        gtaoCfg,
        gtaoCfg.enabled !== false,
        baseFrameUniforms,
      );
      baseFrameUniforms.gtaoEnabled = this._gtaoRanLastFrame;
      if (ssrEnabled) {
        this._runViewNormalConvertPass(viewMat);
      }
    }

    // 2b. Optional Velocity Pass (MoonBit passKind=4) for TRAA
    if (traaEnabled) {
      this._runVelocityPass(viewProj, allVisibleItems, baseFrameUniforms);
    }

    // 2c. Optional Stable Object-ID Pass for Silhouette Outline
    if (outlineEnabled) {
      this._runObjectIdPass(viewProj, allVisibleItems, baseFrameUniforms);
    }

    // 2d. Optional Selective Bloom Emitter Mask Pass
    if (selectiveBloomNeedsMask) {
      this._runSelectiveMaskPass(viewProj, allVisibleItems, baseFrameUniforms);
    }

    // 3. Planar Floor Reflection Pass (half-res mirrored camera + MoonBit passKind=3 + roughness blur)
    const shouldPlanarRefl =
      floorCfg.enabled !== false &&
      floorCfg.planarReflection !== false &&
      (floorCfg.reflectionStrength ?? 0.52) > 0.001 &&
      camPos[1] > floorY + 0.01 &&
      (opaqueItems.length > 0 ||
        transmissiveItems.length > 0 ||
        blendItems.length > 0 ||
        Boolean(params.flows));

    if (shouldPlanarRefl) {
      this._planarReflRanLastFrame = this._runPlanarReflectionPass(
        viewProj,
        camPos,
        floorCfg,
        opaqueItems,
        transmissiveItems,
        blendItems,
        params,
        baseFrameUniforms,
      );
    }

    // 4. Begin 4x MSAA Linear HDR Scene Pass
    this.postfx.beginScene(params.clearColor || this.clearColor);

    // 4a. Background MoonBit v5_parallax layers (premultiplied linear)
    if (params.parallaxBack && params.parallaxBack.draws) {
      this.drawParallaxDraws(
        params.parallaxBack.draws,
        params.parallaxBack.texMap,
        params.parallaxBack.skyTex,
        params.parallaxBack.frameUboData,
      );
    }

    // 4b. Deep Jet-Obsidian Zero-Edge Reflective Studio Floor (samples shadow array + Heitz LTC LUTs)
    if (floorCfg.enabled !== false) {
      const fCol = resolveColor3(floorCfg.color, [0.0015, 0.0025, 0.006]);
      const floorRadius = floorCfg.radius ?? 18.0;
      const floorExtent = Math.max(floorRadius, 18.0) * 2.6;

      gl.useProgram(this.floorProg);
      gl.enable(gl.DEPTH_TEST);
      gl.depthFunc(gl.LEQUAL);
      gl.depthMask(false);
      gl.disable(gl.CULL_FACE);
      gl.enable(gl.BLEND);
      gl.blendFunc(gl.SRC_ALPHA, gl.ONE_MINUS_SRC_ALPHA);

      gl.uniformMatrix4fv(this.floorLoc.viewProj, false, viewProj);
      gl.uniformMatrix4fv(this.floorLoc.lightViewProj, false, lightViewProj);
      gl.uniform1f(this.floorLoc.floorY, floorY);
      gl.uniform1f(this.floorLoc.floorExtent, floorExtent);
      gl.uniform3f(this.floorLoc.cameraPos, camPos[0], camPos[1], camPos[2]);
      gl.uniform2f(this.floorLoc.viewport, this.drawingBufferWidth, this.drawingBufferHeight);
      gl.uniform3f(this.floorLoc.floorColor, fCol[0], fCol[1], fCol[2]);
      gl.uniform1f(this.floorLoc.floorRadius, floorRadius);
      gl.uniform1f(this.floorLoc.floorRoughness, floorCfg.roughness ?? 0.18);
      gl.uniform1f(this.floorLoc.floorSpecular, floorCfg.specular ?? 0.42);
      gl.uniform1f(this.floorLoc.reflectionStrength, floorCfg.reflectionStrength ?? 0.52);
      gl.uniform1f(this.floorLoc.planarEnabled, this._planarReflRanLastFrame ? 1.0 : 0.0);
      gl.uniform1f(this.floorLoc.reticleOpacity, floorCfg.reticleOpacity ?? 0.0);
      gl.uniform1f(this.floorLoc.shadowOpacity, floorCfg.shadowOpacity ?? 0.72);
      gl.uniform1f(this.floorLoc.iblIntensity, this.iblIntensity);
      gl.uniform1f(this.floorLoc.iblMaxMip, this.ibl.maxMipLevel);
      gl.uniform1f(this.floorLoc.gtaoEnabled, this._gtaoRanLastFrame ? 1.0 : 0.0);
      gl.uniform1f(this.floorLoc.shadowsEnabled, this._shadowPassRanLastFrame ? 1.0 : 0.0);
      gl.uniform1f(this.floorLoc.shadowBias, this.shadowConfig.bias);
      gl.uniform1f(this.floorLoc.shadowTexelSize, 1.0 / Math.max(1, this.shadowArraySize || this.shadowConfig.size));
      gl.uniform3f(
        this.floorLoc.shadowPcssParams,
        shadowRes.primaryFrustumSize,
        shadowRes.primaryDepthRange,
        this.shadowConfig.lightSize,
      );
      // Unified post-scene depth-haze pass handles haze over floor + objects uniformly (avoid double-haze!)
      gl.uniform4f(this.floorLoc.hazeParams, 0.0, hazeNear, hazeFar, hazeSplitX);
      gl.uniform3f(this.floorLoc.hazeColor, hazeColor[0], hazeColor[1], hazeColor[2]);

      gl.activeTexture(gl.TEXTURE8);
      gl.bindTexture(gl.TEXTURE_CUBE_MAP, this.ibl.prefilterCubemap);
      gl.uniform1i(this.floorLoc.prefilterMap, 8);
      gl.activeTexture(gl.TEXTURE0 + SHADOW_TEX_UNIT);
      gl.bindTexture(gl.TEXTURE_2D_ARRAY, this.shadowArrayTex);
      gl.uniform1i(this.floorLoc.shadowMap, SHADOW_TEX_UNIT);
      gl.activeTexture(gl.TEXTURE0 + GTAO_TEX_UNIT);
      gl.bindTexture(
        gl.TEXTURE_2D,
        this._gtaoRanLastFrame ? this.gtaoTexA : this.whiteLinearTex,
      );
      gl.uniform1i(this.floorLoc.gtaoTex, GTAO_TEX_UNIT);
      gl.activeTexture(gl.TEXTURE0 + FLOOR_REFLECTION_TEX_UNIT);
      gl.bindTexture(
        gl.TEXTURE_2D,
        this._planarReflRanLastFrame ? this.reflectionTex : this.whiteLinearTex,
      );
      gl.uniform1i(this.floorLoc.reflectionTex, FLOOR_REFLECTION_TEX_UNIT);
      gl.activeTexture(gl.TEXTURE0 + FLOOR_LTC_AMP_TEX_UNIT);
      gl.bindTexture(gl.TEXTURE_2D, (this.ltcLuts && this.ltcLuts.ltcAmpTex) || this.ltcAmpTex);
      gl.uniform1i(this.floorLoc.ltcAmp, FLOOR_LTC_AMP_TEX_UNIT);

      gl.bindVertexArray(this.floorVao);
      gl.drawArrays(gl.TRIANGLES, 0, 6);
      gl.bindVertexArray(null);
      gl.disable(gl.BLEND);
      gl.depthMask(true);
      this.drawCallsLastFrame += 1;
      this.triangleCountLastFrame += 2;
    }

    // Ensure canonical LightBuffer (point 2) & ShadowMatrixUbo (point 3) are bound for MoonBit PBR draws
    gl.bindBufferBase(gl.UNIFORM_BUFFER, LIGHT_UBO_BINDING_POINT, this.lightUbo);
    gl.bindBufferBase(gl.UNIFORM_BUFFER, SHADOW_MATRIX_UBO_BINDING_POINT, this.shadowMatrixUbo);

    // 4c. Opaque & MASK MoonBit PBR Pass
    if (opaqueItems.length > 0) {
      this._uploadFrameUbo(baseFrameUniforms);
      gl.enable(gl.DEPTH_TEST);
      gl.depthFunc(gl.LESS);
      gl.depthMask(true);
      gl.disable(gl.BLEND);
      this._drawMoonBitList(opaqueItems, 0, baseFrameUniforms, {
        gtaoActive: this._gtaoRanLastFrame,
        isTransmissionPass: false,
      });
      gl.bindVertexArray(null);
    }

    // 4d. Screen-Space Transmission Pass (mipped opaque HDR copy + MoonBit transmission/volume shader)
    if (transmissiveItems.length > 0) {
      this.postfx.resolveColorToFramebuffer(
        this.transmissionFbo,
        this.drawingBufferWidth,
        this.drawingBufferHeight,
      );
      gl.bindTexture(gl.TEXTURE_2D, this.transmissionTex);
      gl.generateMipmap(gl.TEXTURE_2D);
      gl.bindTexture(gl.TEXTURE_2D, null);

      gl.bindFramebuffer(gl.FRAMEBUFFER, this.postfx.getActiveSceneFbo());
      gl.viewport(0, 0, this.drawingBufferWidth, this.drawingBufferHeight);

      const transFrameUniforms = {
        ...baseFrameUniforms,
        hasTransmissionScene: true,
      };
      this._uploadFrameUbo(transFrameUniforms);
      gl.enable(gl.DEPTH_TEST);
      gl.depthFunc(gl.LEQUAL);
      gl.depthMask(true);
      gl.disable(gl.BLEND);
      this._drawMoonBitList(transmissiveItems, 0, transFrameUniforms, {
        gtaoActive: false,
        isTransmissionPass: true,
      });
      gl.bindVertexArray(null);
      this._transmissionRanLastFrame = true;
    }

    // 4e. Premultiplied Luminance-Capped 3D Protocol Flow System
    if (params.flows) {
      const flowStats = this.flowSystem.render(
        params.flows,
        viewProj,
        camPos,
        this.drawingBufferHeight,
        params.time ?? 0,
      );
      this.drawCallsLastFrame += flowStats.drawCalls;
      this.triangleCountLastFrame += flowStats.triangles;
    }

    // 4f. Transparent (alphaMode === "BLEND", non-transmissive) MoonBit PBR Pass
    if (blendItems.length > 0) {
      this._uploadFrameUbo(baseFrameUniforms);
      gl.enable(gl.DEPTH_TEST);
      gl.depthFunc(gl.LEQUAL);
      gl.depthMask(false);
      gl.enable(gl.BLEND);
      gl.blendFunc(gl.SRC_ALPHA, gl.ONE_MINUS_SRC_ALPHA);
      this._drawMoonBitList(blendItems, 0, baseFrameUniforms, {
        gtaoActive: this._gtaoRanLastFrame,
        isTransmissionPass: false,
      });
      gl.bindVertexArray(null);
      gl.disable(gl.BLEND);
      gl.depthMask(true);
    }

    // 4g. Unified 3D Atmospheric Depth Haze Pass (preserves pure MoonBit PBR SHA-256 digests!)
    if (this._hazeActiveLastFrame) {
      this._runDepthHazePass(
        viewProj,
        camPos,
        hazeStrength,
        hazeNear,
        hazeFar,
        hazeSplitX,
        hazeColor,
      );
    }

    // 4h. Foreground MoonBit v5_parallax layers
    if (params.parallaxFront && params.parallaxFront.draws) {
      this.drawParallaxDraws(
        params.parallaxFront.draws,
        params.parallaxFront.texMap,
        params.parallaxFront.skyTex,
        params.parallaxFront.frameUboData,
      );
    }

    // 5. Resolve MSAA HDR -> Forward ALL Advanced Post-Processing Options (SSR, TRAA, Bloom/Selective, DOF, Outline, Tonemap, LUT3D, SMAA/FXAA)
    this._lastBloomEnabled = bloomCfg.enabled !== false && (bloomCfg.intensity ?? 0) > 0;
    this._lastTonemap = tonemap;
    this._lastExposure = exposure;
    this._lastFxaa = aaMode === "fxaa";

    const ssrForward = ssrEnabled
      ? {
          enabled: true,
          projInfo: [
            1.0 / Math.max(Math.abs(projMat[0]), 1e-4),
            1.0 / Math.max(Math.abs(projMat[5]), 1e-4),
            near,
            far,
          ],
          fallbackTexture: this._planarReflRanLastFrame ? this.reflectionTex : null,
          ...(typeof ssrOpt === "object" ? ssrOpt : {}),
        }
      : null;

    const dofForward = dofEnabled
      ? {
          enabled: true,
          nearZ: near,
          farZ: far,
          ...(typeof dofOpt === "object" ? dofOpt : {}),
        }
      : null;

    const outlineForward = outlineEnabled
      ? {
          enabled: true,
          ...(typeof outlineOpt === "object" ? outlineOpt : {}),
        }
      : null;

    const traaForward = traaEnabled
      ? {
          enabled: true,
          cameraCut,
          ...(typeof traaOpt === "object" ? traaOpt : {}),
        }
      : null;

    this.postfx.resolveAndPresent({
      bloom: bloomCfg,
      selectiveBloom,
      exposure,
      tonemap,
      vignette,
      fxaa,
      aaMode,
      smaa: smaaOpt,
      traa: traaForward,
      ssr: ssrForward,
      dof: dofForward,
      outline: outlineForward,
      lut3d: lut3dOpt,
      cameraCut,
      depthTex: params.depthTex || postOpt.depthTex || this.prepassDepthTex,
      normalTex:
        params.normalTex ||
        postOpt.normalTex ||
        (ssrEnabled ? this.viewNormalTex : this.prepassNormalTex),
      velocityTex:
        params.velocityTex || postOpt.velocityTex || (traaEnabled ? this.velocityTex : null),
      objectIdTex:
        params.objectIdTex || postOpt.objectIdTex || (outlineEnabled ? this.objectIdTex : null),
      selectiveMaskTex:
        params.selectiveMaskTex ||
        postOpt.selectiveMaskTex ||
        (selectiveBloomNeedsMask ? this.selectiveMaskTex : null),
    });

    // 6. Isolated DebugHelperOverlay Pass (after postfx, depthWrite=false, zero bloom input)
    if (params.helpers?.enabled) {
      this._runHelperOverlayPass(viewProj, params.helpers, allVisibleItems);
    }

    // Record temporal motion history for next frame's Velocity / TRAA pass
    this._prevViewProj = new Float32Array(viewProj);
    const nextPrevModels = new Map();
    const nextPrevSkins = new Map();
    for (let i = 0; i < allVisibleItems.length; i += 1) {
      const it = allVisibleItems[i];
      nextPrevModels.set(it.stableKey, new Float32Array(it.worldMat));
      if (it.skinPaletteF32) {
        nextPrevSkins.set(it.stableKey, new Float32Array(it.skinPaletteF32));
      }
    }
    this._prevModelMatrices = nextPrevModels;
    this._prevSkinPalettes = nextPrevSkins;

    this._drainGlErrors("renderFrame");
    this._recordFrameTime(Math.max(0, nowMs() - frameStartMs));
    return {
      ok: true,
      refused: false,
      backend: this.backend,
      frameRev: this.frameRev,
      generation: this.generation,
      hostCrossings: this.lastSubmissionCrossings,
      activeLightCount: packedLights.activeCount,
      drawCalls: this.drawCallsLastFrame,
      triangles: this.triangleCountLastFrame,
      shadowLayersRendered: this._lastShadowLayersRendered,
      shadowDegradations: this.lastShadowDegradations.slice(),
      cullingStats: { ...this._lastCullingStats },
      linkedShaders: Array.from(this._lastFrameLinkedShaders.values()),
      smaaDraws: this.postfx ? this.postfx.lastSmaaDrawCount || 0 : 0,
      traaDraws: this.postfx ? this.postfx.lastTraaDrawCount || 0 : 0,
      postfxPassDraws: this.postfx ? { ...(this.postfx.lastPassDrawCounts || {}) } : {},
    };
  }

  _recordFrameTime(ms) {
    if (!Number.isFinite(ms)) return;
    this._frameTimesMs.push(ms);
    if (this._frameTimesMs.length > 240) {
      this._frameTimesMs.shift();
    }
  }

  getDiagnostics() {
    const gl = this.gl;
    this._drainGlErrors("diagnostics");
    let renderer = this.adapterInfo?.description || this.backend;
    let vendor = this.adapterInfo?.vendor || "";
    if (gl && !this.isContextLost) {
      try {
        const dbg = gl.getExtension("WEBGL_debug_renderer_info");
        renderer = dbg ? gl.getParameter(dbg.UNMASKED_RENDERER_WEBGL) : gl.getParameter(gl.RENDERER);
        vendor = dbg ? gl.getParameter(dbg.UNMASKED_VENDOR_WEBGL) : gl.getParameter(gl.VENDOR);
      } catch (_) {
        // Keep adapterInfo fallback
      }
    }
    return {
      backend: this.backend,
      adapterClass: this.adapterClass,
      qualifiedHardware: this.qualifiedHardware,
      fallbackReason: this.fallbackReason,
      deviceRetained: this.deviceRetained,
      generation: this.generation,
      frameRev: this.frameRev,
      lastSubmissionCrossings: this.lastSubmissionCrossings,
      abiDigest: this.abiDigest,
      activeLightCount: this.lastPackedLights?.activeCount ?? 0,
      packedLightsByteLength: this.lastPackedLights?.byteLength ?? LIGHT_UBO_BYTE_LENGTH,
      shaderRegistryCount: this.shaderRegistry.size,
      liveGpuObjects: this.getLiveGpuObjectCounts(),
      lastRefusal: this.lastRefusal,
      width: this.width,
      height: this.height,
      cssWidth: this.cssWidth,
      cssHeight: this.cssHeight,
      drawingBufferWidth: this.drawingBufferWidth,
      drawingBufferHeight: this.drawingBufferHeight,
      pixelRatio: this.pixelRatio,
      msaaSamples: this.postfx ? this.postfx.msaaSamples : 0,
      requestedMsaaSamples: this.postfx ? this.postfx.requestedMsaaSamples : this._msaaSamplesRequested,
      fboFormat: this.postfx ? this.postfx.fboFormat : "none",
      iblCubemapSize: this.ibl ? this.ibl.cubemapSize : 0,
      iblMaxMip: this.ibl ? this.ibl.maxMipLevel : 0,
      iblSource: this.ibl ? this.ibl.source || "studio_room" : "none",
      bloomEnabled: this._lastBloomEnabled ?? this.bloomConfig.enabled,
      bloomLevels: this.postfx ? this.postfx.bloomLevels.length : 0,
      fxaaEnabled: this._lastFxaa ?? this.fxaa,
      gtaoEnabled: this._gtaoRanLastFrame,
      planarReflectionActive: this._planarReflRanLastFrame,
      transmissionPassActive: this._transmissionRanLastFrame,
      hazeActive: this._hazeActiveLastFrame,
      shadowMapSize: this.shadowConfig.enabled ? this.shadowConfig.size : 0,
      shadowsEnabled: this.shadowConfig.enabled,
      shadowPassActive: this._shadowPassRanLastFrame,
      shadowLayersRendered: this._lastShadowLayersRendered,
      shadowDegradations: this.lastShadowDegradations.slice(),
      cullingStats: { ...this._lastCullingStats },
      ltcLutSize: this.ltcLutSize,
      linkedShaders: {
        all: { ...this.linkedShaderDigests },
        lastFrame: Array.from(this._lastFrameLinkedShaders.values()),
      },
      pcssEnabled: this.shadowConfig.enabled,
      tonemap: this._lastTonemap ?? this.tonemap,
      exposure: this._lastExposure ?? this.exposure,
      modelCount: this.models.size,
      drawCallsLastFrame: this.drawCallsLastFrame,
      triangleCountLastFrame: this.triangleCountLastFrame,
      renderer,
      vendor,
      glErrors: this.glErrors.slice(),
    };
  }

  dispose() {
    if (this.disposed) {
      return this.getLiveGpuObjectCounts();
    }

    if (this.canvas && typeof this.canvas.removeEventListener === "function") {
      if (this._onWebglContextLost) {
        this.canvas.removeEventListener("webglcontextlost", this._onWebglContextLost, false);
      }
      if (this._onWebglContextRestored) {
        this.canvas.removeEventListener("webglcontextrestored", this._onWebglContextRestored, false);
      }
    }

    if (this.audio && typeof this.audio.dispose === "function") {
      this.audio.dispose();
    }
    if (this.shaderCache && typeof this.shaderCache.clear === "function") {
      this.shaderCache.clear();
    }

    if (this.webgpuBackend) {
      this.webgpuBackend.dispose();
      this.webgpuDevice = null;
      this.deviceRetained = false;
    }

    const gl = this.gl;
    if (gl && !this.isContextLost) {
      for (const model of this.models.values()) {
        if (model && model._ownedVaos) {
          disposeGlbModel(gl, model);
        }
      }
      this.models.clear();
      if (this.ibl && typeof this.ibl.dispose === "function") this.ibl.dispose();
      if (this._sharedBrdfLutTex && this._gpuHandles.textures.has(this._sharedBrdfLutTex)) {
        gl.deleteTexture(this._sharedBrdfLutTex);
      }
      this._sharedBrdfLutTex = null;
      if (this.postfx && typeof this.postfx.dispose === "function") this.postfx.dispose();
      if (this.flowSystem && typeof this.flowSystem.dispose === "function") this.flowSystem.dispose();
      this._freeSizeTargets();

      if (this.whiteSrgbTex) gl.deleteTexture(this.whiteSrgbTex);
      if (this.whiteLinearTex) gl.deleteTexture(this.whiteLinearTex);
      if (this.blackLinearTex) gl.deleteTexture(this.blackLinearTex);
      if (this.flatNormalTex) gl.deleteTexture(this.flatNormalTex);
      if (this._iblIrradianceCubemap) gl.deleteTexture(this._iblIrradianceCubemap);
      if (this.ltcMatTex) gl.deleteTexture(this.ltcMatTex);
      if (this.ltcAmpTex) gl.deleteTexture(this.ltcAmpTex);
      this.ltcLuts = null;
      if (this._identitySkinTex) gl.deleteTexture(this._identitySkinTex);
      if (this._skinPaletteTex) gl.deleteTexture(this._skinPaletteTex);
      if (this._prevSkinPaletteTex) gl.deleteTexture(this._prevSkinPaletteTex);
      if (this._emptyMorphTex) gl.deleteTexture(this._emptyMorphTex);
      if (this.shadowTex) gl.deleteTexture(this.shadowTex);
      if (this.shadowArrayTex && this.shadowArrayTex !== this.shadowTex) {
        gl.deleteTexture(this.shadowArrayTex);
      }
      if (this.shadowFbo) gl.deleteFramebuffer(this.shadowFbo);
      for (const entry of this._moonbitProgramCache.values()) {
        if (entry && entry.program) gl.deleteProgram(entry.program);
      }
      this._moonbitProgramCache.clear();
      for (const inst of this._dynamicInstancedCache.values()) {
        if (inst && inst.vao) gl.deleteVertexArray(inst.vao);
        if (inst && inst.matBuf) gl.deleteBuffer(inst.matBuf);
        if (inst && inst.colBuf) gl.deleteBuffer(inst.colBuf);
      }
      this._dynamicInstancedCache.clear();
      if (this.floorProg) gl.deleteProgram(this.floorProg);
      if (this.prepassFloorProg) gl.deleteProgram(this.prepassFloorProg);
      if (this.gtaoProg) gl.deleteProgram(this.gtaoProg);
      if (this.gtaoBlurProg) gl.deleteProgram(this.gtaoBlurProg);
      if (this.reflBlurProg) gl.deleteProgram(this.reflBlurProg);
      if (this.depthHazeProg) gl.deleteProgram(this.depthHazeProg);
      if (this.viewNormalConvertProg) gl.deleteProgram(this.viewNormalConvertProg);
      if (this.objectIdProg) gl.deleteProgram(this.objectIdProg);
      if (this.selectiveMaskProg) gl.deleteProgram(this.selectiveMaskProg);
      if (this.helperLineProg) gl.deleteProgram(this.helperLineProg);
      if (this.fullscreenVao) gl.deleteVertexArray(this.fullscreenVao);
      if (this.floorVao) gl.deleteVertexArray(this.floorVao);
      if (this.floorVbo) gl.deleteBuffer(this.floorVbo);
      if (this._helperVao) gl.deleteVertexArray(this._helperVao);
      if (this._helperPosVbo) gl.deleteBuffer(this._helperPosVbo);
      if (this._helperColVbo) gl.deleteBuffer(this._helperColVbo);
      if (this.frameUbo) gl.deleteBuffer(this.frameUbo);
      if (this.lightUbo) gl.deleteBuffer(this.lightUbo);
      if (this.shadowMatrixUbo) gl.deleteBuffer(this.shadowMatrixUbo);
      if (this.materialUbo) gl.deleteBuffer(this.materialUbo);
      if (this.uvTableUbo) gl.deleteBuffer(this.uvTableUbo);
      if (this.objectUbo) gl.deleteBuffer(this.objectUbo);
      if (this.parallaxProg) gl.deleteProgram(this.parallaxProg);
      if (this.parallaxVao) gl.deleteVertexArray(this.parallaxVao);
      if (this.parallaxFrameUbo) gl.deleteBuffer(this.parallaxFrameUbo);
      if (this.parallaxLayerUbo) gl.deleteBuffer(this.parallaxLayerUbo);

      for (const prog of this._customPrograms) {
        gl.deleteProgram(prog);
      }
      this._customPrograms.clear();

      // Safety sweep: release any remaining tracked GL handles to guarantee { total: 0 }
      for (const fbo of Array.from(this._gpuHandles.framebuffers)) gl.deleteFramebuffer(fbo);
      for (const rb of Array.from(this._gpuHandles.renderbuffers)) gl.deleteRenderbuffer(rb);
      for (const vao of Array.from(this._gpuHandles.vaos)) gl.deleteVertexArray(vao);
      for (const buf of Array.from(this._gpuHandles.buffers)) gl.deleteBuffer(buf);
      for (const tex of Array.from(this._gpuHandles.textures)) gl.deleteTexture(tex);
      for (const prog of Array.from(this._gpuHandles.programs)) gl.deleteProgram(prog);
      for (const sh of Array.from(this._gpuHandles.shaders)) gl.deleteShader(sh);
    } else {
      this.models.clear();
      this._customPrograms.clear();
      this._moonbitProgramCache.clear();
      this._dynamicInstancedCache.clear();
      for (const set of Object.values(this._gpuHandles)) {
        set.clear();
      }
    }
    this._lastFrameLinkedShaders.clear();
    this._prevViewProj = null;
    this._prevModelMatrices.clear();
    this._prevSkinPalettes.clear();

    this._uninstallGpuObjectTracker();
    this._committedAssets.clear();
    this._materialSlotHooks.clear();
    this.disposed = true;
    this.generation += 1;
    return this.getLiveGpuObjectCounts();
  }
}
