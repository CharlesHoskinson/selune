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
  computeModelWorldMatrices,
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
  validateAndLowerNodeIR,
} from "./moonbit-bridge.mjs";
import {
  JenevelleScene,
  JenevelleRaycaster,
  DynamicBVH,
  PointerEventDispatcher,
  RationalClock,
  WebGLStateCache,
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
  AnimationMixer,
  SkinningRig,
  MorphTargetSet,
  PoseCoherenceState,
  JenevelleAudioManager,
  SpatialAudioEmitter,
  JenevelleAudioAnalyser,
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

const LIGHT_ABI_CONSTANTS = Object.freeze(getLightAbiConstants());
const MAX_LIGHTS = LIGHT_ABI_CONSTANTS.maxLights || 64;
const LIGHT_UBO_BYTE_LENGTH = LIGHT_ABI_CONSTANTS.totalBytes || 5152;
const LIGHT_UBO_BINDING_POINT = 1;
const SHADOW_TEX_UNIT = 9;
const GTAO_TEX_UNIT = 10;
const THICKNESS_TEX_UNIT = 11;
const TRANSMISSION_SCENE_TEX_UNIT = 12;
const FLOOR_REFLECTION_TEX_UNIT = 11;
const PARALLAX_FRAME_UBO_POINT = 0;
const PARALLAX_LAYER_UBO_POINT = 4; // Matches v5_shader MATERIAL_UBO_GLSL_BINDING_POINT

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
    direction: [0.52, 0.76, 0.39],
    color: [1.0, 0.94, 0.85],
    intensity: 2.8,
    castShadow: true,
    shadowRadius: 8.5,
  },
  {
    type: "directional",
    direction: [-0.75, 0.38, -0.54],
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

const SHADOW_VS = `#version 300 es
precision highp float;
layout(location = 0) in vec3 a_pos;
layout(location = 3) in vec2 a_uv;

uniform mat4 u_lightViewProj;
uniform mat4 u_model;
out vec2 v_uv;

void main() {
  v_uv = a_uv;
  gl_Position = u_lightViewProj * u_model * vec4(a_pos, 1.0);
}
`;

const SHADOW_FS = `#version 300 es
precision highp float;
uniform sampler2D u_baseColorTex;
uniform float u_alphaCutoff;
uniform int u_alphaMode;
in vec2 v_uv;

void main() {
  if (u_alphaMode == 1) {
    float a = texture(u_baseColorTex, v_uv).a;
    if (a < u_alphaCutoff) discard;
  }
}
`;

// Depth + View-Space Normal Prepass for opaque meshes
const PREPASS_VS = `#version 300 es
precision highp float;
layout(location = 0) in vec3 a_pos;
layout(location = 1) in vec3 a_normal;
layout(location = 3) in vec2 a_uv;

uniform mat4 u_viewProj;
uniform mat4 u_view;
uniform mat4 u_model;
uniform mat3 u_normalMat;

out vec3 v_viewNormal;
out vec2 v_uv;

void main() {
  vec4 wp = u_model * vec4(a_pos, 1.0);
  vec3 wn = u_normalMat * a_normal;
  wn = dot(wn, wn) > 1e-10 ? normalize(wn) : vec3(0.0, 1.0, 0.0);
  v_viewNormal = mat3(u_view) * wn;
  v_uv = a_uv;
  gl_Position = u_viewProj * wp;
}
`;

const PREPASS_FS = `#version 300 es
precision highp float;
uniform sampler2D u_baseColorTex;
uniform float u_alphaCutoff;
uniform int u_alphaMode;

in vec3 v_viewNormal;
in vec2 v_uv;
out vec4 fragColor;

void main() {
  if (u_alphaMode == 1) {
    float a = texture(u_baseColorTex, v_uv).a;
    if (a < u_alphaCutoff) discard;
  }
  vec3 n = dot(v_viewNormal, v_viewNormal) > 1e-10 ? normalize(v_viewNormal) : vec3(0.0, 0.0, 1.0);
  if (!gl_FrontFacing) n = -n;
  fragColor = vec4(n * 0.5 + 0.5, 1.0);
}
`;

const PREPASS_FLOOR_VS = `#version 300 es
precision highp float;
layout(location = 0) in vec2 a_xz;

uniform mat4 u_viewProj;
uniform mat4 u_view;
uniform float u_floorY;
uniform float u_floorExtent;

out vec3 v_viewNormal;

void main() {
  vec2 xz = a_xz * u_floorExtent;
  vec4 wp = vec4(xz.x, u_floorY, xz.y, 1.0);
  v_viewNormal = mat3(u_view) * vec3(0.0, 1.0, 0.0);
  gl_Position = u_viewProj * wp;
}
`;

const PREPASS_FLOOR_FS = `#version 300 es
precision highp float;
in vec3 v_viewNormal;
out vec4 fragColor;

void main() {
  vec3 n = dot(v_viewNormal, v_viewNormal) > 1e-10 ? normalize(v_viewNormal) : vec3(0.0, 1.0, 0.0);
  fragColor = vec4(n * 0.5 + 0.5, 1.0);
}
`;

// Real Horizon-Based GTAO (6 opposing directions = 3 slices x 2 sides, 4 steps each)
// Normalized per-slice against unoccluded hemisphere area so flat open planes remain ~1.0 (< 2% delta).
const GTAO_FS = `#version 300 es
precision highp float;
uniform sampler2D u_depthTex;
uniform sampler2D u_normalTex;
uniform mat4 u_invProj;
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
  vec4 nData = texture(u_normalTex, v_uv);
  if (nData.a < 0.5) {
    fragColor = vec4(1.0, 1.0, 1.0, 1.0);
    return;
  }

  float centerDepth = texture(u_depthTex, v_uv).r;
  if (centerDepth >= 0.99999) {
    fragColor = vec4(1.0, 1.0, 1.0, 1.0);
    return;
  }

  vec3 P = viewPosFromDepth(v_uv, centerDepth);
  vec3 N = normalize(nData.xyz * 2.0 - 1.0);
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

const PBR_VS = `#version 300 es
precision highp float;
layout(location = 0) in vec3 a_pos;
layout(location = 1) in vec3 a_normal;
layout(location = 2) in vec4 a_tangent;
layout(location = 3) in vec2 a_uv;
layout(location = 4) in vec4 a_color;

uniform mat4 u_viewProj;
uniform mat4 u_model;
uniform mat3 u_normalMat;
uniform mat4 u_lightViewProj;
uniform float u_shadowNormalBias;

out vec3 v_worldPos;
out vec3 v_normal;
out vec4 v_tangent;
out vec2 v_uv;
out vec4 v_color;
out vec4 v_shadowCoord;

void main() {
  vec4 wp = u_model * vec4(a_pos, 1.0);
  v_worldPos = wp.xyz;
  vec3 wn = u_normalMat * a_normal;
  v_normal = dot(wn, wn) > 1e-10 ? normalize(wn) : vec3(0.0, 1.0, 0.0);
  vec3 tw = mat3(u_model) * a_tangent.xyz;
  tw = dot(tw, tw) > 1e-10 ? normalize(tw) : vec3(1.0, 0.0, 0.0);
  v_tangent = vec4(tw, a_tangent.w);
  v_uv = a_uv;
  v_color = a_color;
  vec4 shadowWp = vec4(wp.xyz + v_normal * u_shadowNormalBias, 1.0);
  v_shadowCoord = u_lightViewProj * shadowWp;
  gl_Position = u_viewProj * wp;
}
`;

const PBR_FS = `#version 300 es
precision highp float;

const float PI = 3.14159265359;

uniform mat4 u_viewProj;
uniform vec3 u_cameraPos;
uniform vec2 u_viewport;
uniform vec4 u_baseColorFactor;
uniform float u_metallicFactor;
uniform float u_roughnessFactor;
uniform float u_normalScale;
uniform float u_occlusionStrength;
uniform vec3 u_emissiveFactor;
uniform float u_emissiveStrength;
uniform float u_clearcoatFactor;
uniform float u_clearcoatRoughness;
uniform float u_transmissionFactor;
uniform float u_thicknessFactor;
uniform vec3 u_attenuationColor;
uniform float u_attenuationDistance;
uniform float u_ior;
uniform float u_alphaCutoff;
uniform int u_alphaMode; // 0=OPAQUE, 1=MASK, 2=BLEND
uniform float u_hasTangent;
uniform float u_hasNormalTex;
uniform float u_hasOcclusionTex;
uniform float u_hasTransmissionScene;
uniform float u_transmissionMaxMip;

uniform sampler2D u_baseColorTex;
uniform sampler2D u_mrTex;
uniform sampler2D u_normalTex;
uniform sampler2D u_occlusionTex;
uniform sampler2D u_emissiveTex;
uniform sampler2D u_clearcoatTex;
uniform sampler2D u_transmissionTex;
uniform sampler2D u_brdfLut;
uniform samplerCube u_prefilterMap;
uniform sampler2D u_shadowMap;
uniform sampler2D u_gtaoTex;
uniform sampler2D u_thicknessTex;
uniform sampler2D u_transmissionSceneTex;

uniform vec3 u_irradianceSH[9];
uniform float u_iblIntensity;
uniform float u_iblMaxMip;
uniform float u_gtaoEnabled;

// Canonical MoonBit 64-light 5,152-byte std140 UBO (32B header + 64 * 80B records)
struct JenevelleLightRecord {
  vec4 posRange;
  vec4 colorIntensity;
  vec4 dirParam;
  vec4 extra;
  uvec4 meta;
};
layout(std140) uniform JenevelleLightBlock {
  uvec4 u_lightHeader;
  vec4 u_lightAmbient;
  JenevelleLightRecord u_lights[64];
};
uniform int u_shadowLightIndex;

uniform float u_shadowsEnabled;
uniform float u_shadowBias;
uniform float u_shadowTexelSize;
uniform vec3 u_shadowPcssParams; // (frustumSize, depthRange, lightSize)

uniform float u_clipPlaneY;
uniform float u_clipPlaneEnabled;

uniform vec4 u_hazeParams; // (effectiveStrength, near, far, splitX)
uniform vec3 u_hazeColor;

in vec3 v_worldPos;
in vec3 v_normal;
in vec4 v_tangent;
in vec2 v_uv;
in vec4 v_color;
in vec4 v_shadowCoord;

out vec4 fragColor;

float D_GGX(float NoH, float a) {
  float a2 = a * a;
  float d = (NoH * a2 - NoH) * NoH + 1.0;
  return a2 / max(PI * d * d, 1e-6);
}

float V_SmithGGXCorrelated(float NoV, float NoL, float a) {
  float a2 = a * a;
  float ggxV = NoL * sqrt(NoV * NoV * (1.0 - a2) + a2);
  float ggxL = NoV * sqrt(NoL * NoL * (1.0 - a2) + a2);
  return 0.5 / max(ggxV + ggxL, 1e-5);
}

vec3 F_Schlick(vec3 f0, float VoH) {
  float f = pow(1.0 - clamp(VoH, 0.0, 1.0), 5.0);
  return f0 + (vec3(1.0) - f0) * f;
}

vec3 evalIrradianceSH(vec3 n) {
  vec3 c = u_irradianceSH[0];
  c += u_irradianceSH[1] * n.y;
  c += u_irradianceSH[2] * n.z;
  c += u_irradianceSH[3] * n.x;
  c += u_irradianceSH[4] * (n.x * n.y);
  c += u_irradianceSH[5] * (n.y * n.z);
  c += u_irradianceSH[6] * (3.0 * n.z * n.z - 1.0);
  c += u_irradianceSH[7] * (n.x * n.z);
  c += u_irradianceSH[8] * (n.x * n.x - n.y * n.y);
  return max(c, vec3(0.0));
}

mat3 cotangentFrame(vec3 N, vec3 p, vec2 uv) {
  vec3 dp1 = dFdx(p);
  vec3 dp2 = dFdy(p);
  vec2 duv1 = dFdx(uv);
  vec2 duv2 = dFdy(uv);
  vec3 dp2perp = cross(dp2, N);
  vec3 dp1perp = cross(N, dp1);
  vec3 T = dp2perp * duv1.x + dp1perp * duv2.x;
  vec3 B = dp2perp * duv1.y + dp1perp * duv2.y;
  float maxLen = max(dot(T, T), dot(B, B));
  if (maxLen < 1e-10) {
    vec3 up = abs(N.y) < 0.99 ? vec3(0.0, 1.0, 0.0) : vec3(1.0, 0.0, 0.0);
    vec3 tFallback = normalize(cross(up, N));
    return mat3(tFallback, cross(N, tFallback), N);
  }
  float invmax = inversesqrt(maxLen);
  return mat3(T * invmax, B * invmax, N);
}

float ignHash(vec2 p) {
  return fract(52.9829189 * fract(dot(p, vec2(0.06711056, 0.00583715))));
}

float computeSpecularOcclusion(float NoV, float ao, float roughness) {
  return clamp(pow(NoV + ao, exp2(-16.0 * roughness - 1.0)) - 1.0 + ao, 0.0, 1.0);
}

// Real PCSS: 8-tap rotated Vogel blocker search -> penumbra estimate -> 16-tap rotated Vogel PCF.
float sampleShadowPcss(vec4 shadowCoord, vec3 N, vec3 L) {
  if (u_shadowsEnabled < 0.5) return 1.0;
  vec3 proj = shadowCoord.xyz / max(shadowCoord.w, 1e-6);
  proj = proj * 0.5 + 0.5;
  if (proj.z > 1.0 || proj.z < 0.0 || proj.x < 0.0 || proj.x > 1.0 || proj.y < 0.0 || proj.y > 1.0) {
    return 1.0;
  }

  float ndotl = max(dot(N, L), 0.0);
  float bias = max(u_shadowBias * (1.0 - ndotl) * 2.2, u_shadowBias * 0.45);
  float rot = ignHash(gl_FragCoord.xy) * 6.2831853;
  float cr = cos(rot);
  float sr = sin(rot);
  mat2 rotM = mat2(cr, sr, -sr, cr);

  // 8-tap Vogel disk blocker search
  const vec2 blockerVogel[8] = vec2[8](
    vec2( 0.250,  0.000),
    vec2(-0.319,  0.292),
    vec2( 0.049, -0.557),
    vec2( 0.440,  0.494),
    vec2(-0.742, -0.109),
    vec2( 0.651, -0.513),
    vec2(-0.200,  0.878),
    vec2(-0.483, -0.839)
  );
  float searchRadius = clamp(
    u_shadowPcssParams.z / max(u_shadowPcssParams.x, 0.5),
    u_shadowTexelSize * 3.0,
    u_shadowTexelSize * 18.0
  );

  float blockerSum = 0.0;
  float blockerCount = 0.0;
  for (int i = 0; i < 8; i++) {
    vec2 off = (rotM * blockerVogel[i]) * searchRadius;
    float d = texture(u_shadowMap, clamp(proj.xy + off, vec2(0.0005), vec2(0.9995))).r;
    if (d < proj.z - bias) {
      blockerSum += d;
      blockerCount += 1.0;
    }
  }
  if (blockerCount < 0.5) return 1.0;

  float avgBlockerZ = blockerSum / blockerCount;
  float blockerDistWorld = max(proj.z - avgBlockerZ, 0.0) * u_shadowPcssParams.y;
  float penumbraUv = clamp(
    (blockerDistWorld * u_shadowPcssParams.z) / max(u_shadowPcssParams.x, 0.5),
    u_shadowTexelSize * 0.65,
    u_shadowTexelSize * 16.0
  );

  // 16-tap rotated Vogel disk PCF filter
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

  float lit = 0.0;
  for (int i = 0; i < 16; i++) {
    vec2 off = (rotM * pcfVogel[i]) * penumbraUv;
    float d = texture(u_shadowMap, clamp(proj.xy + off, vec2(0.0005), vec2(0.9995))).r;
    lit += (proj.z - bias <= d) ? 1.0 : 0.0;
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
  if (u_clipPlaneEnabled > 0.5 && v_worldPos.y < u_clipPlaneY) {
    discard;
  }

  vec4 baseSample = texture(u_baseColorTex, v_uv);
  vec4 baseColor = u_baseColorFactor * baseSample * v_color;

  if (u_alphaMode == 1 && baseColor.a < u_alphaCutoff) {
    discard;
  }

  vec4 mrSample = texture(u_mrTex, v_uv);
  float metallic = clamp(u_metallicFactor * mrSample.b, 0.0, 1.0);
  float perceptualRoughness = clamp(u_roughnessFactor * mrSample.g, 0.045, 1.0);
  float alphaRoughness = perceptualRoughness * perceptualRoughness;

  vec3 geomN = normalize(v_normal);
  if (!gl_FrontFacing) geomN = -geomN;

  vec3 N = geomN;
  if (u_hasNormalTex > 0.5) {
    vec3 mapN = texture(u_normalTex, v_uv).xyz * 2.0 - 1.0;
    mapN.xy *= u_normalScale;
    if (u_hasTangent > 0.5) {
      vec3 T = normalize(v_tangent.xyz - geomN * dot(geomN, v_tangent.xyz));
      float signW = (v_tangent.w < 0.0 ? -1.0 : 1.0) * (gl_FrontFacing ? 1.0 : -1.0);
      vec3 B = cross(geomN, T) * signW;
      N = normalize(mat3(T, B, geomN) * mapN);
    } else {
      N = normalize(cotangentFrame(geomN, v_worldPos, v_uv) * mapN);
    }
  }

  vec3 V = normalize(u_cameraPos - v_worldPos);
  float NoV = clamp(dot(N, V), 1e-4, 1.0);
  vec3 R = reflect(-V, N);

  float dielectricF0 = pow((u_ior - 1.0) / (u_ior + 1.0), 2.0);
  vec3 f0 = mix(vec3(dielectricF0), baseColor.rgb, metallic);
  vec3 diffuseAlbedo = baseColor.rgb * (1.0 - metallic);

  float texAo = 1.0;
  if (u_hasOcclusionTex > 0.5) {
    texAo = mix(1.0, texture(u_occlusionTex, v_uv).r, u_occlusionStrength);
  }
  vec2 screenUv = gl_FragCoord.xy / max(u_viewport, vec2(1.0));
  float screenAo = u_gtaoEnabled > 0.5 ? texture(u_gtaoTex, screenUv).r : 1.0;
  float ao = texAo * screenAo;

  float clearcoat = clamp(u_clearcoatFactor * texture(u_clearcoatTex, v_uv).r, 0.0, 1.0);
  float ccRoughness = clamp(u_clearcoatRoughness, 0.045, 1.0);
  float ccAlpha = ccRoughness * ccRoughness;
  float transmission = clamp(u_transmissionFactor * texture(u_transmissionTex, v_uv).r, 0.0, 1.0);

  // Direct lighting via canonical 64-light 5,152-byte ABI (NEVER attenuated by screen-space GTAO!)
  uint lightCount = min(u_lightHeader.x, 64u);
  vec3 directLight = vec3(0.0);
  vec3 extraIndirectLight = vec3(0.0);
  for (uint i = 0u; i < 64u; i++) {
    if (i >= lightCount) break;
    JenevelleLightRecord rec = u_lights[i];
    uint lightType = rec.meta.x;
    vec3 lightCol = rec.colorIntensity.rgb * rec.colorIntensity.w;

    if (lightType == 3u) {
      // Ambient light (indirect, attenuated by AO)
      extraIndirectLight += lightCol * diffuseAlbedo * ao / PI;
      continue;
    }

    if (lightType == 4u) {
      // Hemisphere sky/ground irradiance (indirect, attenuated by AO)
      vec3 upDir = normalize(rec.dirParam.xyz);
      float hemiFactor = clamp(dot(N, upDir) * 0.5 + 0.5, 0.0, 1.0);
      vec3 hemiCol = mix(rec.posRange.rgb, rec.colorIntensity.rgb, hemiFactor) * rec.colorIntensity.w;
      extraIndirectLight += hemiCol * diffuseAlbedo * ao / PI;
      continue;
    }

    if (lightType == 5u) {
      // Analytic LTC-style rectangular area light (clipped polygon diffuse + representative-point specular)
      vec3 rectCenter = rec.posRange.xyz;
      float halfW = max(rec.posRange.w * 0.5, 0.01);
      float halfH = max(rec.dirParam.w * 0.5, 0.01);
      vec3 rectForward = normalize(rec.dirParam.xyz);
      vec3 rectRight = normalize(rec.extra.xyz);
      vec3 rectUp = normalize(cross(rectForward, rectRight));
      vec3 toCenter = rectCenter - v_worldPos;

      vec3 p0 = rectCenter - rectRight * halfW - rectUp * halfH - v_worldPos;
      vec3 p1 = rectCenter + rectRight * halfW - rectUp * halfH - v_worldPos;
      vec3 p2 = rectCenter + rectRight * halfW + rectUp * halfH - v_worldPos;
      vec3 p3 = rectCenter - rectRight * halfW + rectUp * halfH - v_worldPos;
      vec3 v0 = normalize(p0);
      vec3 v1 = normalize(p1);
      vec3 v2 = normalize(p2);
      vec3 v3 = normalize(p3);
      vec3 edgeSum = vec3(0.0);
      vec3 c01 = cross(v0, v1); float l01 = length(c01); if (l01 > 1e-5) edgeSum += (c01 / l01) * acos(clamp(dot(v0, v1), -1.0, 1.0));
      vec3 c12 = cross(v1, v2); float l12 = length(c12); if (l12 > 1e-5) edgeSum += (c12 / l12) * acos(clamp(dot(v1, v2), -1.0, 1.0));
      vec3 c23 = cross(v2, v3); float l23 = length(c23); if (l23 > 1e-5) edgeSum += (c23 / l23) * acos(clamp(dot(v2, v3), -1.0, 1.0));
      vec3 c30 = cross(v3, v0); float l30 = length(c30); if (l30 > 1e-5) edgeSum += (c30 / l30) * acos(clamp(dot(v3, v0), -1.0, 1.0));
      float formFactor = max(abs(dot(N, edgeSum)) / (2.0 * PI), 0.0);
      vec3 diffArea = diffuseAlbedo * (1.0 - transmission) * formFactor / PI;

      float denomR = dot(R, rectForward);
      float tPlane = abs(denomR) > 1e-4 ? dot(toCenter, rectForward) / denomR : length(toCenter);
      vec3 hitRel = (tPlane > 0.0 ? R * tPlane : toCenter) - toCenter;
      float uCoord = clamp(dot(hitRel, rectRight), -halfW, halfW);
      float vCoord = clamp(dot(hitRel, rectUp), -halfH, halfH);
      vec3 closestPt = rectCenter + rectRight * uCoord + rectUp * vCoord;
      vec3 toRep = closestPt - v_worldPos;
      float repDist = max(length(toRep), 0.05);
      vec3 Lrep = toRep / repDist;
      float NoLrep = max(dot(N, Lrep), 0.0);
      vec3 specArea = vec3(0.0);
      if (NoLrep > 0.0) {
        vec3 Hrep = normalize(V + Lrep);
        float NoHrep = max(dot(N, Hrep), 0.0);
        float VoHrep = max(dot(V, Hrep), 0.0);
        float areaRadius = sqrt(halfW * halfH);
        float alphaPrime = clamp(alphaRoughness + areaRadius / (2.0 * repDist), 0.01, 1.0);
        float normFactor = alphaRoughness / alphaPrime;
        normFactor *= normFactor;
        vec3 Frep = F_Schlick(f0, VoHrep);
        float Drep = D_GGX(NoHrep, alphaPrime) * normFactor;
        float VisRep = V_SmithGGXCorrelated(NoV, NoLrep, alphaRoughness);
        specArea = Frep * (Drep * VisRep) * NoLrep * (halfW * halfH * 4.0) / max(repDist * repDist, 0.1);
      }
      directLight += (diffArea + specArea) * lightCol;
      continue;
    }

    vec3 L;
    float atten = 1.0;
    if (lightType == 0u) {
      // Directional light
      L = normalize(rec.dirParam.xyz);
    } else if (lightType == 1u) {
      // Point light using canonical MoonBit inverse-square windowed falloff
      vec3 toLight = rec.posRange.xyz - v_worldPos;
      float dist = length(toLight);
      L = toLight / max(dist, 1e-4);
      float range = max(rec.posRange.w, 0.01);
      float ratio = clamp(dist / range, 0.0, 1.0);
      float r2 = ratio * ratio;
      float win = clamp(1.0 - r2 * r2, 0.0, 1.0);
      atten = (win * win) / max(dist * dist, 0.01);
    } else if (lightType == 2u) {
      // Spot light using canonical inverse-square falloff + inner/outer cone attenuation
      vec3 toLight = rec.posRange.xyz - v_worldPos;
      float dist = length(toLight);
      L = toLight / max(dist, 1e-4);
      float range = max(rec.posRange.w, 0.01);
      float ratio = clamp(dist / range, 0.0, 1.0);
      float r2 = ratio * ratio;
      float win = clamp(1.0 - r2 * r2, 0.0, 1.0);
      float distAtten = (win * win) / max(dist * dist, 0.01);
      vec3 spotAxis = normalize(rec.dirParam.xyz);
      float cosTheta = dot(-L, spotAxis);
      float outerCos = rec.dirParam.w;
      float innerCos = max(rec.extra.x, outerCos + 1e-4);
      atten = distAtten * smoothstep(outerCos, innerCos, cosTheta);
    } else {
      continue;
    }

    float NoL = max(dot(N, L), 0.0);
    if (NoL <= 0.0 || atten <= 0.0) continue;

    float shadow = 1.0;
    if (int(i) == u_shadowLightIndex) {
      shadow = sampleShadowPcss(v_shadowCoord, geomN, L);
    }

    vec3 H = normalize(V + L);
    float NoH = max(dot(N, H), 0.0);
    float VoH = max(dot(V, H), 0.0);

    vec3 F = F_Schlick(f0, VoH);
    float D = D_GGX(NoH, alphaRoughness);
    float Vis = V_SmithGGXCorrelated(NoV, NoL, alphaRoughness);
    vec3 spec = F * (D * Vis);
    vec3 diff = (vec3(1.0) - F) * diffuseAlbedo * (1.0 - transmission) / PI;

    vec3 contrib = (diff + spec) * NoL;

    if (clearcoat > 0.001) {
      float ccNoV = clamp(dot(geomN, V), 1e-4, 1.0);
      float ccNoL = max(dot(geomN, L), 0.0);
      float ccNoH = max(dot(geomN, H), 0.0);
      vec3 ccF = F_Schlick(vec3(0.04), VoH) * clearcoat;
      float ccD = D_GGX(ccNoH, ccAlpha);
      float ccVis = V_SmithGGXCorrelated(ccNoV, ccNoL, ccAlpha);
      contrib = contrib * (vec3(1.0) - ccF) + ccF * (ccD * ccVis * ccNoL);
    }

    directLight += contrib * lightCol * atten * shadow;
  }

  // PMREM Split-Sum IBL + multi-scattering energy conservation (GTAO applied to indirect light ONLY)
  vec2 brdf = texture(u_brdfLut, vec2(NoV, perceptualRoughness)).rg;
  vec3 prefiltered = textureLod(u_prefilterMap, R, perceptualRoughness * u_iblMaxMip).rgb * u_iblIntensity;
  vec3 irradiance = evalIrradianceSH(N) * u_iblIntensity;

  vec3 FssEss = f0 * brdf.x + brdf.y;
  float Ess = clamp(brdf.x + brdf.y, 0.0, 1.0);
  float Ems = 1.0 - Ess;
  vec3 Favg = f0 + (vec3(1.0) - f0) / 21.0;
  vec3 Fms = FssEss * Favg / max(vec3(1.0) - Ems * Favg, vec3(1e-4));

  float specAo = computeSpecularOcclusion(NoV, ao, alphaRoughness);
  vec3 specIbl = prefiltered * (FssEss + Fms * Ems) * specAo;
  vec3 diffIbl = irradiance * diffuseAlbedo * (vec3(1.0) - FssEss - Fms * Ems) * ao;

  // Physical Screen-Space Transmission + KHR_materials_volume Beer-Lambert Attenuation
  if (transmission > 0.001) {
    float thickness = max(u_thicknessFactor * texture(u_thicknessTex, v_uv).g, 0.0);
    // Blend geometric normal with subtle micro-normal for smooth continuous refraction without faceted tearing.
    vec3 refrN = normalize(mix(geomN, N, 0.25));
    vec3 refrDir = refract(-V, refrN, 1.0 / max(u_ior, 1.01));
    if (dot(refrDir, refrDir) < 1e-4) refrDir = -V;

    vec3 transmitted;
    if (u_hasTransmissionScene > 0.5) {
      float rayThick = clamp(max(thickness, 0.12), 0.12, 0.45);
      vec3 exitWorldPos = v_worldPos + refrDir * rayThick;
      vec4 exitClip = u_viewProj * vec4(exitWorldPos, 1.0);
      vec2 rawRefrUv = (exitClip.xy / max(exitClip.w, 1e-5)) * 0.5 + 0.5;
      // Smoothly bound screen-space refraction offset so small glass prisms never pull disjoint background patches.
      vec2 deltaUv = rawRefrUv - screenUv;
      float deltaLen = length(deltaUv);
      if (deltaLen > 0.036) {
        deltaUv *= 0.036 / deltaLen;
      }
      vec2 refrUv = clamp(screenUv + deltaUv, vec2(0.003), vec2(0.997));
      float lod = clamp(max(perceptualRoughness, 0.08) * u_transmissionMaxMip * 1.15, 0.65, u_transmissionMaxMip);
      // 5-tap smooth micro-tent filter prevents single-texel stair-steps across bright inner cores.
      vec2 invRes = 1.0 / max(u_viewport, vec2(1.0));
      vec2 tap = invRes * (1.0 + lod * 0.85);
      vec3 t0 = textureLod(u_transmissionSceneTex, refrUv, lod).rgb;
      vec3 t1 = textureLod(u_transmissionSceneTex, clamp(refrUv + vec2( tap.x,  tap.y), vec2(0.003), vec2(0.997)), lod).rgb;
      vec3 t2 = textureLod(u_transmissionSceneTex, clamp(refrUv + vec2(-tap.x,  tap.y), vec2(0.003), vec2(0.997)), lod).rgb;
      vec3 t3 = textureLod(u_transmissionSceneTex, clamp(refrUv + vec2( tap.x, -tap.y), vec2(0.003), vec2(0.997)), lod).rgb;
      vec3 t4 = textureLod(u_transmissionSceneTex, clamp(refrUv + vec2(-tap.x, -tap.y), vec2(0.003), vec2(0.997)), lod).rgb;
      transmitted = t0 * 0.40 + (t1 + t2 + t3 + t4) * 0.15;
    } else {
      transmitted = textureLod(u_prefilterMap, refrDir, perceptualRoughness * u_iblMaxMip * 0.65).rgb * u_iblIntensity;
    }

    // KHR_materials_volume Beer-Lambert absorption
    if (thickness > 1e-4 && u_attenuationDistance < 1e5) {
      vec3 attenCoeff = -log(max(u_attenuationColor, vec3(0.001))) / max(u_attenuationDistance, 0.01);
      transmitted *= exp(-attenCoeff * thickness);
    }

    vec3 transCol = transmitted * baseColor.rgb * (vec3(1.0) - FssEss);
    diffIbl = mix(diffIbl, transCol, transmission * (1.0 - metallic));
  }

  vec3 iblColor = diffIbl + specIbl + extraIndirectLight;
  if (clearcoat > 0.001) {
    float ccNoV = clamp(dot(geomN, V), 1e-4, 1.0);
    vec3 ccR = reflect(-V, geomN);
    vec2 ccBrdf = texture(u_brdfLut, vec2(ccNoV, ccRoughness)).rg;
    vec3 ccPref = textureLod(u_prefilterMap, ccR, ccRoughness * u_iblMaxMip).rgb * u_iblIntensity;
    vec3 ccF = F_Schlick(vec3(0.04), ccNoV) * clearcoat;
    iblColor = iblColor * (vec3(1.0) - ccF) + ccPref * (0.04 * ccBrdf.x + ccBrdf.y) * clearcoat * specAo;
  }

  vec3 emissive = u_emissiveFactor * u_emissiveStrength * texture(u_emissiveTex, v_uv).rgb;
  vec3 color = directLight + iblColor + emissive;
  color = applyDepthHaze(color, v_worldPos);

  float outAlpha = u_alphaMode == 2 ? baseColor.a : 1.0;
  if (u_hasTransmissionScene > 0.5 && transmission > 0.001) {
    // Screen-space transmission already composites the refracted scene directly.
    outAlpha = 1.0;
  } else if (transmission > 0.001 && u_alphaMode != 0) {
    float fView = dielectricF0 + (1.0 - dielectricF0) * pow(1.0 - NoV, 5.0);
    outAlpha = clamp(mix(outAlpha, max(fView, 0.24), transmission * (1.0 - metallic)), 0.08, 1.0);
  }
  fragColor = vec4(max(color, vec3(0.0)), outAlpha);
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
uniform sampler2D u_shadowMap;
uniform sampler2D u_gtaoTex;
uniform sampler2D u_reflectionTex;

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

  const vec2 blockerVogel[8] = vec2[8](
    vec2( 0.250,  0.000),
    vec2(-0.319,  0.292),
    vec2( 0.049, -0.557),
    vec2( 0.440,  0.494),
    vec2(-0.742, -0.109),
    vec2( 0.651, -0.513),
    vec2(-0.200,  0.878),
    vec2(-0.483, -0.839)
  );
  float searchRadius = clamp(
    u_shadowPcssParams.z / max(u_shadowPcssParams.x, 0.5),
    u_shadowTexelSize * 3.0,
    u_shadowTexelSize * 18.0
  );

  float blockerSum = 0.0;
  float blockerCount = 0.0;
  for (int i = 0; i < 8; i++) {
    vec2 off = (rotM * blockerVogel[i]) * searchRadius;
    float d = texture(u_shadowMap, clamp(proj.xy + off, vec2(0.0005), vec2(0.9995))).r;
    if (d < proj.z - u_shadowBias) {
      blockerSum += d;
      blockerCount += 1.0;
    }
  }
  if (blockerCount < 0.5) return 1.0;

  float avgBlockerZ = blockerSum / blockerCount;
  float blockerDistWorld = max(proj.z - avgBlockerZ, 0.0) * u_shadowPcssParams.y;
  float penumbraUv = clamp(
    (blockerDistWorld * u_shadowPcssParams.z) / max(u_shadowPcssParams.x, 0.5),
    u_shadowTexelSize * 0.65,
    u_shadowTexelSize * 16.0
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

  float lit = 0.0;
  for (int i = 0; i < 16; i++) {
    vec2 off = (rotM * pcfVogel[i]) * penumbraUv;
    float d = texture(u_shadowMap, clamp(proj.xy + off, vec2(0.0005), vec2(0.9995))).r;
    lit += (proj.z - u_shadowBias <= d) ? 1.0 : 0.0;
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

  float fresnel = 0.04 + 0.96 * pow(1.0 - NoV, 5.0);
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

const BUILTIN_PIPELINE_SHADERS = Object.freeze({
  pbr: Object.freeze({ vs: PBR_VS, fs: PBR_FS, role: "pbr" }),
  shadow: Object.freeze({ vs: SHADOW_VS, fs: SHADOW_FS, role: "depth" }),
  floor: Object.freeze({ vs: FLOOR_VS, fs: FLOOR_FS, role: "floor" }),
  prepass: Object.freeze({ vs: PREPASS_VS, fs: PREPASS_FS, role: "prepass" }),
  prepass_floor: Object.freeze({ vs: PREPASS_FLOOR_VS, fs: PREPASS_FLOOR_FS, role: "prepass" }),
  gtao: Object.freeze({ vs: FULLSCREEN_VS, fs: GTAO_FS, role: "gtao" }),
  gtao_blur: Object.freeze({ vs: FULLSCREEN_VS, fs: GTAO_BLUR_FS, role: "utility" }),
  refl_blur: Object.freeze({ vs: FULLSCREEN_VS, fs: REFL_BLUR_FS, role: "utility" }),
});

const BUILTIN_PIPELINE_DIGESTS = Object.freeze(
  Object.fromEntries(
    Object.entries(BUILTIN_PIPELINE_SHADERS).map(([name, spec]) => [
      name,
      Object.freeze({
        vsSha256: sha256HexSync(spec.vs),
        fsSha256: sha256HexSync(spec.fs),
        role: spec.role,
      }),
    ]),
  ),
);

const MOONBIT_PRODUCTION_VARIANTS = Object.freeze([
  { id: "moonbit:pbr_unlit", variantId: 0, passKind: 0, role: "unlit" },
  { id: "moonbit:pbr_core", variantId: 1, passKind: 0, role: "pbr" },
  { id: "moonbit:pbr_ssao", variantId: 2, passKind: 0, role: "pbr" },
  { id: "moonbit:pbr_clearcoat", variantId: 3, passKind: 0, role: "pbr" },
  { id: "moonbit:pbr_clearcoat_ssao", variantId: 4, passKind: 0, role: "pbr" },
  { id: "moonbit:pbr_transmission", variantId: 5, passKind: 0, role: "pbr" },
  { id: "moonbit:pbr_extended_transmission", variantId: 6, passKind: 0, role: "pbr" },
  { id: "moonbit:pbr_extended_ssao", variantId: 7, passKind: 0, role: "pbr" },
  { id: "moonbit:shadow_depth", variantId: 1, passKind: 1, role: "depth" },
  { id: "moonbit:depth_normal_prepass", variantId: 1, passKind: 2, role: "prepass" },
  { id: "moonbit:planar_reflection", variantId: 1, passKind: 3, role: "pbr" },
  { id: "moonbit:velocity", variantId: 1, passKind: 4, role: "utility" },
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

    // Authoritative MoonBit Shader Source-Digest Gate + Registry (SWB6-037)
    this.shaderGate = new ShaderSourceGate({ strictStubCheck: true });
    this.shaderRegistry = new Map();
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
    this.pbrLightBlockIndex = -1;
    this._sharedBrdfLutTex = null;

    // Size-dependent offscreen render targets
    this.prepassFbo = null;
    this.prepassDepthTex = null;
    this.prepassNormalTex = null;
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
    // 1. Populate authoritative MoonBit-emitted production shader variants + pinned SHA-256 digests
    for (let i = 0; i < MOONBIT_PRODUCTION_VARIANTS.length; i += 1) {
      const spec = MOONBIT_PRODUCTION_VARIANTS[i];
      const emitted = emitProductionShader({
        variantId: spec.variantId,
        passKind: spec.passKind,
      });
      if (emitted && emitted.ok) {
        const record = {
          id: spec.id,
          source: "moonbit",
          role: spec.role,
          variantId: spec.variantId,
          passKind: spec.passKind,
          variantKey: emitted.variantKey,
          glslVertex: emitted.glslVertex,
          glslFragment: emitted.glslFragment,
          wgsl: emitted.wgsl,
          glslVertexSha256: emitted.glslVertexSha256,
          glslFragmentSha256: emitted.glslFragmentSha256,
          wgslSha256: emitted.wgslSha256,
          abiDigest: emitted.abiDigest,
        };
        this.shaderRegistry.set(spec.id, record);
        if (emitted.variantKey) {
          this.shaderRegistry.set(emitted.variantKey, record);
        }
        if (emitted.glslVertexSha256) {
          this.shaderGate.register(`${spec.id}:vs`, {
            sha256: emitted.glslVertexSha256,
            role: "vertex",
            stage: "vertex",
          });
        }
        if (emitted.glslFragmentSha256) {
          this.shaderGate.register(`${spec.id}:fs`, {
            sha256: emitted.glslFragmentSha256,
            role: spec.role,
            stage: "fragment",
          });
        }
        if (emitted.wgslSha256) {
          this.shaderGate.register(`${spec.id}:wgsl`, {
            sha256: emitted.wgslSha256,
            role: spec.role,
            stage: "fragment",
          });
        }
      }
    }

    // 2. Register pinned SHA-256 digests for all built-in WebGL2 rendering pipeline shaders
    for (const [name, spec] of Object.entries(BUILTIN_PIPELINE_SHADERS)) {
      const digests = BUILTIN_PIPELINE_DIGESTS[name];
      this.shaderGate.register(`${name}:vs`, {
        sha256: digests.vsSha256,
        role: "vertex",
        stage: "vertex",
      });
      this.shaderGate.register(`${name}:fs`, {
        sha256: digests.fsSha256,
        role: spec.role,
        stage: "fragment",
      });
      this.shaderRegistry.set(name, {
        id: name,
        source: "builtin_verified",
        role: spec.role,
        glslVertex: spec.vs,
        glslFragment: spec.fs,
        glslVertexSha256: digests.vsSha256,
        glslFragmentSha256: digests.fsSha256,
        abiDigest: this.abiDigest,
      });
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

  _initWebGl2Resources(gl) {
    this.gl = gl;
    this._installGpuObjectTracker(gl);

    // Core GPU subsystems
    this.postfx = new PostFxPipeline(gl, {
      width: this.drawingBufferWidth,
      height: this.drawingBufferHeight,
      msaaSamples: this._msaaSamplesRequested,
    });
    this.ibl = createStudioIbl(gl, this._iblOptions);
    this._sharedBrdfLutTex = this.ibl ? this.ibl.brdfLutTexture : null;
    this.flowSystem = new JenevelleFlowSystem(gl);

    // Fallback 1x1 textures
    this.whiteSrgbTex = makeSolidTexture(gl, 255, 255, 255, 255, true);
    this.whiteLinearTex = makeSolidTexture(gl, 255, 255, 255, 255, false);
    this.flatNormalTex = makeSolidTexture(gl, 128, 128, 255, 255, false);

    // Compile all 3D pipeline programs strictly through the SHA-256 ShaderSourceGate + MoonBit digest gate!
    this.pbrProg = this._compileBuiltinProgram("pbr");
    this.shadowProg = this._compileBuiltinProgram("shadow");
    this.floorProg = this._compileBuiltinProgram("floor");
    this.prepassProg = this._compileBuiltinProgram("prepass");
    this.prepassFloorProg = this._compileBuiltinProgram("prepass_floor");
    this.gtaoProg = this._compileBuiltinProgram("gtao");
    this.gtaoBlurProg = this._compileBuiltinProgram("gtao_blur");
    this.reflBlurProg = this._compileBuiltinProgram("refl_blur");
    this.fullscreenVao = gl.createVertexArray();

    // Canonical 64-light 5,152-byte UBO (SWB6-034, SWB6-046..053)
    this.lightUbo = gl.createBuffer();
    gl.bindBuffer(gl.UNIFORM_BUFFER, this.lightUbo);
    const initialLightBytes =
      this.lastPackedLights && this.lastPackedLights.ok && this.lastPackedLights.bufferBytes
        ? this.lastPackedLights.bufferBytes
        : new Uint8Array(LIGHT_UBO_BYTE_LENGTH);
    gl.bufferData(gl.UNIFORM_BUFFER, initialLightBytes, gl.DYNAMIC_DRAW);
    gl.bindBuffer(gl.UNIFORM_BUFFER, null);

    this._initUniformLocations();
    this._initShadowMap();
    this._initFloorGeometry();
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

  _compileBuiltinProgram(name) {
    const spec = BUILTIN_PIPELINE_SHADERS[name];
    const digests = BUILTIN_PIPELINE_DIGESTS[name];
    return linkVerifiedGlProgram(this.gl, this.shaderGate, name, spec.vs, spec.fs, {
      expectedVsSha256: digests.vsSha256,
      expectedFsSha256: digests.fsSha256,
      role: spec.role,
    });
  }

  _initUniformLocations() {
    const gl = this.gl;
    const p = this.pbrProg;
    this.pbrLightBlockIndex =
      typeof gl.getUniformBlockIndex === "function"
        ? gl.getUniformBlockIndex(p, "JenevelleLightBlock")
        : -1;
    if (
      this.pbrLightBlockIndex !== gl.INVALID_INDEX &&
      this.pbrLightBlockIndex !== -1 &&
      this.pbrLightBlockIndex !== undefined &&
      typeof gl.uniformBlockBinding === "function"
    ) {
      gl.uniformBlockBinding(p, this.pbrLightBlockIndex, LIGHT_UBO_BINDING_POINT);
    }
    this.pbrLoc = {
      viewProj: gl.getUniformLocation(p, "u_viewProj"),
      model: gl.getUniformLocation(p, "u_model"),
      normalMat: gl.getUniformLocation(p, "u_normalMat"),
      lightViewProj: gl.getUniformLocation(p, "u_lightViewProj"),
      cameraPos: gl.getUniformLocation(p, "u_cameraPos"),
      viewport: gl.getUniformLocation(p, "u_viewport"),
      baseColorFactor: gl.getUniformLocation(p, "u_baseColorFactor"),
      metallicFactor: gl.getUniformLocation(p, "u_metallicFactor"),
      roughnessFactor: gl.getUniformLocation(p, "u_roughnessFactor"),
      normalScale: gl.getUniformLocation(p, "u_normalScale"),
      occlusionStrength: gl.getUniformLocation(p, "u_occlusionStrength"),
      emissiveFactor: gl.getUniformLocation(p, "u_emissiveFactor"),
      emissiveStrength: gl.getUniformLocation(p, "u_emissiveStrength"),
      clearcoatFactor: gl.getUniformLocation(p, "u_clearcoatFactor"),
      clearcoatRoughness: gl.getUniformLocation(p, "u_clearcoatRoughness"),
      transmissionFactor: gl.getUniformLocation(p, "u_transmissionFactor"),
      thicknessFactor: gl.getUniformLocation(p, "u_thicknessFactor"),
      attenuationColor: gl.getUniformLocation(p, "u_attenuationColor"),
      attenuationDistance: gl.getUniformLocation(p, "u_attenuationDistance"),
      ior: gl.getUniformLocation(p, "u_ior"),
      alphaCutoff: gl.getUniformLocation(p, "u_alphaCutoff"),
      alphaMode: gl.getUniformLocation(p, "u_alphaMode"),
      hasTangent: gl.getUniformLocation(p, "u_hasTangent"),
      hasNormalTex: gl.getUniformLocation(p, "u_hasNormalTex"),
      hasOcclusionTex: gl.getUniformLocation(p, "u_hasOcclusionTex"),
      hasTransmissionScene: gl.getUniformLocation(p, "u_hasTransmissionScene"),
      transmissionMaxMip: gl.getUniformLocation(p, "u_transmissionMaxMip"),
      baseColorTex: gl.getUniformLocation(p, "u_baseColorTex"),
      mrTex: gl.getUniformLocation(p, "u_mrTex"),
      normalTex: gl.getUniformLocation(p, "u_normalTex"),
      occlusionTex: gl.getUniformLocation(p, "u_occlusionTex"),
      emissiveTex: gl.getUniformLocation(p, "u_emissiveTex"),
      clearcoatTex: gl.getUniformLocation(p, "u_clearcoatTex"),
      transmissionTex: gl.getUniformLocation(p, "u_transmissionTex"),
      brdfLut: gl.getUniformLocation(p, "u_brdfLut"),
      prefilterMap: gl.getUniformLocation(p, "u_prefilterMap"),
      shadowMap: gl.getUniformLocation(p, "u_shadowMap"),
      gtaoTex: gl.getUniformLocation(p, "u_gtaoTex"),
      thicknessTex: gl.getUniformLocation(p, "u_thicknessTex"),
      transmissionSceneTex: gl.getUniformLocation(p, "u_transmissionSceneTex"),
      irradianceSH: gl.getUniformLocation(p, "u_irradianceSH[0]"),
      iblIntensity: gl.getUniformLocation(p, "u_iblIntensity"),
      iblMaxMip: gl.getUniformLocation(p, "u_iblMaxMip"),
      gtaoEnabled: gl.getUniformLocation(p, "u_gtaoEnabled"),
      shadowLightIndex: gl.getUniformLocation(p, "u_shadowLightIndex"),
      shadowsEnabled: gl.getUniformLocation(p, "u_shadowsEnabled"),
      shadowBias: gl.getUniformLocation(p, "u_shadowBias"),
      shadowNormalBias: gl.getUniformLocation(p, "u_shadowNormalBias"),
      shadowTexelSize: gl.getUniformLocation(p, "u_shadowTexelSize"),
      shadowPcssParams: gl.getUniformLocation(p, "u_shadowPcssParams"),
      clipPlaneY: gl.getUniformLocation(p, "u_clipPlaneY"),
      clipPlaneEnabled: gl.getUniformLocation(p, "u_clipPlaneEnabled"),
      hazeParams: gl.getUniformLocation(p, "u_hazeParams"),
      hazeColor: gl.getUniformLocation(p, "u_hazeColor"),
    };

    const sp = this.shadowProg;
    this.shadowLoc = {
      lightViewProj: gl.getUniformLocation(sp, "u_lightViewProj"),
      model: gl.getUniformLocation(sp, "u_model"),
      baseColorTex: gl.getUniformLocation(sp, "u_baseColorTex"),
      alphaCutoff: gl.getUniformLocation(sp, "u_alphaCutoff"),
      alphaMode: gl.getUniformLocation(sp, "u_alphaMode"),
    };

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
    };

    const pp = this.prepassProg;
    this.prepassLoc = {
      viewProj: gl.getUniformLocation(pp, "u_viewProj"),
      view: gl.getUniformLocation(pp, "u_view"),
      model: gl.getUniformLocation(pp, "u_model"),
      normalMat: gl.getUniformLocation(pp, "u_normalMat"),
      baseColorTex: gl.getUniformLocation(pp, "u_baseColorTex"),
      alphaCutoff: gl.getUniformLocation(pp, "u_alphaCutoff"),
      alphaMode: gl.getUniformLocation(pp, "u_alphaMode"),
    };

    const pfp = this.prepassFloorProg;
    this.prepassFloorLoc = {
      viewProj: gl.getUniformLocation(pfp, "u_viewProj"),
      view: gl.getUniformLocation(pfp, "u_view"),
      floorY: gl.getUniformLocation(pfp, "u_floorY"),
      floorExtent: gl.getUniformLocation(pfp, "u_floorExtent"),
    };

    const gp = this.gtaoProg;
    this.gtaoLoc = {
      depthTex: gl.getUniformLocation(gp, "u_depthTex"),
      normalTex: gl.getUniformLocation(gp, "u_normalTex"),
      invProj: gl.getUniformLocation(gp, "u_invProj"),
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
  }

  _initShadowMap() {
    const gl = this.gl;
    const size = this.shadowConfig.size;
    this.shadowTex = gl.createTexture();
    gl.bindTexture(gl.TEXTURE_2D, this.shadowTex);
    gl.texImage2D(
      gl.TEXTURE_2D,
      0,
      gl.DEPTH_COMPONENT24,
      size,
      size,
      0,
      gl.DEPTH_COMPONENT,
      gl.UNSIGNED_INT,
      null,
    );
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, gl.NEAREST);
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MAG_FILTER, gl.NEAREST);
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE);
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE);
    gl.bindTexture(gl.TEXTURE_2D, null);

    this.shadowFbo = gl.createFramebuffer();
    gl.bindFramebuffer(gl.FRAMEBUFFER, this.shadowFbo);
    gl.framebufferTexture2D(
      gl.FRAMEBUFFER,
      gl.DEPTH_ATTACHMENT,
      gl.TEXTURE_2D,
      this.shadowTex,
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
      const admitted = admitGlbAsset({ glbBytes: bytesCopy });
      if (!admitted || !admitted.ok) {
        const refusal = makeTypedRefusal(
          admitted?.code || "GLB_ADMISSION_REFUSED",
          admitted?.error || `MoonBit GLB admission refused '${name}'`,
          { generation: this.generation },
        );
        this.lastRefusal = refusal;
        return refusal;
      }
      const model = {
        ok: true,
        name,
        backend: this.backend,
        generation: this.generation,
        canonicalDigest: admitted.canonicalDigest || sha256HexSync(bytesCopy),
        admitted,
        nodes: [],
        meshes: [],
        textureCount: 0,
      };
      this.models.set(name, model);
      this._committedAssets.set(`glb:${name}`, {
        kind: "glb",
        name,
        bytes: bytesCopy,
        generation: this.generation,
      });
      if (this.webgpuBackend && typeof this.webgpuBackend.commitAsset === "function") {
        this.webgpuBackend.commitAsset(`glb:${name}`, { name, bytes: bytesCopy, admitted });
      }
      return model;
    }

    const existing = this.models.get(name);
    if (existing) {
      disposeGlbModel(this.gl, existing);
      this.models.delete(name);
    }
    const uploadGen = this.generation;
    const model = await parseAndUploadGlb(this.gl, bytesCopy, name);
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
    model.generation = this.generation;
    this.models.set(name, model);
    this._committedAssets.set(`glb:${name}`, {
      kind: "glb",
      name,
      bytes: bytesCopy,
      generation: this.generation,
    });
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
      this.models.delete(name);
    }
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

    const expectedGen = envelope.expectedGen ?? envelope.generation ?? this.generation;
    const actualGen = envelope.actualGen ?? this.generation;
    const frameRev = envelope.frameRev ?? this.frameRev + 1;
    const arenaBytes = envelope.arenaBytes ?? LIGHT_UBO_BYTE_LENGTH;
    const rawSpans = envelope.spans !== undefined ? envelope.spans : [];
    const spans = Array.isArray(rawSpans) ? normalizeEnvelopeSpans(rawSpans, actualGen) : rawSpans;

    const admitted = admitFrameEnvelope({
      abiDigest: envelope.abiDigest !== undefined ? envelope.abiDigest : this.abiDigest,
      frameRev,
      expectedGen,
      actualGen,
      arenaBytes,
      spans,
      draws: Array.isArray(envelope.draws) ? envelope.draws : [],
      frameIndex: envelope.frameIndex ?? frameRev,
      deviceLive: envelope.deviceLive !== undefined ? envelope.deviceLive : !this.isContextLost && !this.disposed,
    });

    if (!admitted || !admitted.ok) {
      const isStaleGen =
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
        _prevalidatedEnvelope: admitted,
        _prepackedLights: prepackedLights,
      });
      if (renderRes && renderRes.ok === false) {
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
    if (this.scene && this.scene.nodes instanceof Map) {
      for (const node of this.scene.nodes.values()) {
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
      liveGpuObjects: this.getLiveGpuObjectCounts(),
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

  _collectDrawItems(meshes) {
    const opaqueItems = [];
    const transmissiveItems = [];
    const blendItems = [];
    if (!Array.isArray(meshes)) return { opaqueItems, transmissiveItems, blendItems };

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

      const { worldMatrices, visibility } = computeModelWorldMatrices(
        model,
        rootMat,
        inst.nodeOverrides || null,
      );
      const castShadow = inst.castShadow !== false;

      for (let ni = 0; ni < model.nodes.length; ni += 1) {
        if (!visibility[ni]) continue;
        const node = model.nodes[ni];
        if (node.meshIndex < 0) continue;
        const mesh = model.meshes[node.meshIndex];
        if (!mesh) continue;
        const worldMat = worldMatrices[ni];
        const normalMat = normalMat3FromMat4(worldMat);

        for (let pi = 0; pi < mesh.primitives.length; pi += 1) {
          const prim = mesh.primitives[pi];
          const mat = prim.material;
          const item = {
            prim,
            mat,
            worldMat,
            normalMat,
            castShadow,
            centerWorld: [worldMat[12], worldMat[13], worldMat[14]],
          };
          if (mat.transmissionFactor > 0.01) {
            transmissiveItems.push(item);
          } else if (mat.alphaMode === "BLEND") {
            blendItems.push(item);
          } else {
            opaqueItems.push(item);
          }
        }
      }
    }
    return { opaqueItems, transmissiveItems, blendItems };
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
      if (!item.castShadow || !item.prim.aabb) continue;
      const mn = item.prim.aabb.min;
      const mx = item.prim.aabb.max;
      if (!Number.isFinite(mn[0])) continue;
      casterCount += 1;
      for (let c = 0; c < 8; c += 1) {
        const lx = c & 1 ? mx[0] : mn[0];
        const ly = c & 2 ? mx[1] : mn[1];
        const lz = c & 4 ? mx[2] : mn[2];
        transformPoint3(item.worldMat, lx, ly, lz, pt);
        if (pt[0] < wMinX) wMinX = pt[0];
        if (pt[1] < wMinY) wMinY = pt[1];
        if (pt[2] < wMinZ) wMinZ = pt[2];
        if (pt[0] > wMaxX) wMaxX = pt[0];
        if (pt[1] > wMaxY) wMaxY = pt[1];
        if (pt[2] > wMaxZ) wMaxZ = pt[2];
      }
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
      if (!item.castShadow || !item.prim.aabb) continue;
      const mn = item.prim.aabb.min;
      const mx = item.prim.aabb.max;
      if (!Number.isFinite(mn[0])) continue;
      for (let c = 0; c < 8; c += 1) {
        const lx = c & 1 ? mx[0] : mn[0];
        const ly = c & 2 ? mx[1] : mn[1];
        const lz = c & 4 ? mx[2] : mn[2];
        transformPoint3(item.worldMat, lx, ly, lz, pt);
        transformPoint3(lightView, pt[0], pt[1], pt[2], lp3);
        if (lp3[0] < lMinX) lMinX = lp3[0];
        if (lp3[1] < lMinY) lMinY = lp3[1];
        if (lp3[2] < lMinZ) lMinZ = lp3[2];
        if (lp3[0] > lMaxX) lMaxX = lp3[0];
        if (lp3[1] > lMaxY) lMaxY = lp3[1];
        if (lp3[2] > lMaxZ) lMaxZ = lp3[2];

        // Project shadow ray onto floor plane so orthographic depth range covers cast floor shadows.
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

  _bindPbrMaterial(mat, hasTangent) {
    const gl = this.gl;
    const loc = this.pbrLoc;

    gl.uniform4f(
      loc.baseColorFactor,
      mat.baseColorFactor[0],
      mat.baseColorFactor[1],
      mat.baseColorFactor[2],
      mat.baseColorFactor[3],
    );
    gl.uniform1f(loc.metallicFactor, mat.metallicFactor);
    gl.uniform1f(loc.roughnessFactor, mat.roughnessFactor);
    gl.uniform1f(loc.normalScale, mat.normalScale);
    gl.uniform1f(loc.occlusionStrength, mat.occlusionStrength);
    gl.uniform3f(
      loc.emissiveFactor,
      mat.emissiveFactor[0],
      mat.emissiveFactor[1],
      mat.emissiveFactor[2],
    );
    gl.uniform1f(loc.emissiveStrength, mat.emissiveStrength);
    gl.uniform1f(loc.clearcoatFactor, mat.clearcoatFactor);
    gl.uniform1f(loc.clearcoatRoughness, mat.clearcoatRoughnessFactor);
    gl.uniform1f(loc.transmissionFactor, mat.transmissionFactor);
    gl.uniform1f(loc.thicknessFactor, mat.thicknessFactor ?? 0.0);
    const attenCol = mat.attenuationColor || [1, 1, 1];
    gl.uniform3f(loc.attenuationColor, attenCol[0], attenCol[1], attenCol[2]);
    gl.uniform1f(loc.attenuationDistance, mat.attenuationDistance ?? 1e6);
    gl.uniform1f(loc.ior, mat.ior);
    gl.uniform1f(loc.alphaCutoff, mat.alphaCutoff);
    const alphaId = mat.alphaMode === "MASK" ? 1 : mat.alphaMode === "BLEND" ? 2 : 0;
    gl.uniform1i(loc.alphaMode, alphaId);
    gl.uniform1f(loc.hasTangent, hasTangent ? 1.0 : 0.0);
    gl.uniform1f(loc.hasNormalTex, mat.normalTexture ? 1.0 : 0.0);
    gl.uniform1f(loc.hasOcclusionTex, mat.occlusionTexture ? 1.0 : 0.0);

    gl.activeTexture(gl.TEXTURE0);
    gl.bindTexture(
      gl.TEXTURE_2D,
      mat.baseColorTexture ? mat.baseColorTexture.texture : this.whiteSrgbTex,
    );
    gl.activeTexture(gl.TEXTURE1);
    gl.bindTexture(
      gl.TEXTURE_2D,
      mat.metallicRoughnessTexture ? mat.metallicRoughnessTexture.texture : this.whiteLinearTex,
    );
    gl.activeTexture(gl.TEXTURE2);
    gl.bindTexture(
      gl.TEXTURE_2D,
      mat.normalTexture ? mat.normalTexture.texture : this.flatNormalTex,
    );
    gl.activeTexture(gl.TEXTURE3);
    gl.bindTexture(
      gl.TEXTURE_2D,
      mat.occlusionTexture ? mat.occlusionTexture.texture : this.whiteLinearTex,
    );
    gl.activeTexture(gl.TEXTURE4);
    gl.bindTexture(
      gl.TEXTURE_2D,
      mat.emissiveTexture ? mat.emissiveTexture.texture : this.whiteSrgbTex,
    );
    gl.activeTexture(gl.TEXTURE5);
    gl.bindTexture(
      gl.TEXTURE_2D,
      mat.clearcoatTexture ? mat.clearcoatTexture.texture : this.whiteLinearTex,
    );
    gl.activeTexture(gl.TEXTURE6);
    gl.bindTexture(
      gl.TEXTURE_2D,
      mat.transmissionTexture ? mat.transmissionTexture.texture : this.whiteLinearTex,
    );
    gl.activeTexture(gl.TEXTURE0 + THICKNESS_TEX_UNIT);
    gl.bindTexture(
      gl.TEXTURE_2D,
      mat.thicknessTexture ? mat.thicknessTexture.texture : this.whiteLinearTex,
    );

    if (mat.doubleSided) {
      gl.disable(gl.CULL_FACE);
    } else {
      gl.enable(gl.CULL_FACE);
      gl.cullFace(gl.BACK);
    }
  }

  _bindSharedPbrFrameUniforms(frameUniforms) {
    const gl = this.gl;
    const loc = this.pbrLoc;
    gl.useProgram(this.pbrProg);
    gl.uniformMatrix4fv(loc.viewProj, false, frameUniforms.viewProj);
    gl.uniformMatrix4fv(loc.lightViewProj, false, frameUniforms.lightViewProj);
    gl.uniform3f(
      loc.cameraPos,
      frameUniforms.camPos[0],
      frameUniforms.camPos[1],
      frameUniforms.camPos[2],
    );
    gl.uniform2f(loc.viewport, frameUniforms.viewportW, frameUniforms.viewportH);
    gl.uniform3fv(loc.irradianceSH, this.ibl.irradianceSH);
    gl.uniform1f(loc.iblIntensity, this.iblIntensity);
    gl.uniform1f(loc.iblMaxMip, this.ibl.maxMipLevel);
    gl.uniform1f(loc.gtaoEnabled, frameUniforms.gtaoEnabled ? 1.0 : 0.0);
    gl.uniform1f(loc.hasTransmissionScene, frameUniforms.hasTransmissionScene ? 1.0 : 0.0);
    gl.uniform1f(loc.transmissionMaxMip, this.transmissionMaxMip);
    if (this.lightUbo && typeof gl.bindBufferBase === "function") {
      gl.bindBufferBase(gl.UNIFORM_BUFFER, LIGHT_UBO_BINDING_POINT, this.lightUbo);
    }
    gl.uniform1i(loc.shadowLightIndex, frameUniforms.shadowLightIndex ?? -1);
    gl.uniform1f(loc.shadowsEnabled, this._shadowPassRanLastFrame ? 1.0 : 0.0);
    gl.uniform1f(loc.shadowBias, this.shadowConfig.bias);
    gl.uniform1f(loc.shadowNormalBias, this.shadowConfig.normalBias);
    gl.uniform1f(loc.shadowTexelSize, 1.0 / this.shadowConfig.size);
    gl.uniform3f(
      loc.shadowPcssParams,
      frameUniforms.shadowFrustumSize,
      frameUniforms.shadowDepthRange,
      this.shadowConfig.lightSize,
    );
    gl.uniform1f(loc.clipPlaneY, frameUniforms.clipPlaneY);
    gl.uniform1f(loc.clipPlaneEnabled, frameUniforms.clipPlaneEnabled ? 1.0 : 0.0);
    gl.uniform4f(
      loc.hazeParams,
      frameUniforms.hazeStrength,
      frameUniforms.hazeNear,
      frameUniforms.hazeFar,
      frameUniforms.hazeSplitX,
    );
    gl.uniform3f(
      loc.hazeColor,
      frameUniforms.hazeColor[0],
      frameUniforms.hazeColor[1],
      frameUniforms.hazeColor[2],
    );

    gl.uniform1i(loc.baseColorTex, 0);
    gl.uniform1i(loc.mrTex, 1);
    gl.uniform1i(loc.normalTex, 2);
    gl.uniform1i(loc.occlusionTex, 3);
    gl.uniform1i(loc.emissiveTex, 4);
    gl.uniform1i(loc.clearcoatTex, 5);
    gl.uniform1i(loc.transmissionTex, 6);
    gl.uniform1i(loc.brdfLut, 7);
    gl.uniform1i(loc.prefilterMap, 8);
    gl.uniform1i(loc.shadowMap, SHADOW_TEX_UNIT);
    gl.uniform1i(loc.gtaoTex, GTAO_TEX_UNIT);
    gl.uniform1i(loc.thicknessTex, THICKNESS_TEX_UNIT);
    gl.uniform1i(loc.transmissionSceneTex, TRANSMISSION_SCENE_TEX_UNIT);

    gl.activeTexture(gl.TEXTURE7);
    gl.bindTexture(gl.TEXTURE_2D, this.ibl.brdfLutTexture);
    gl.activeTexture(gl.TEXTURE8);
    gl.bindTexture(gl.TEXTURE_CUBE_MAP, this.ibl.prefilterCubemap);
    gl.activeTexture(gl.TEXTURE0 + SHADOW_TEX_UNIT);
    gl.bindTexture(gl.TEXTURE_2D, this.shadowTex);
    gl.activeTexture(gl.TEXTURE0 + GTAO_TEX_UNIT);
    gl.bindTexture(
      gl.TEXTURE_2D,
      frameUniforms.gtaoEnabled ? this.gtaoTexA : this.whiteLinearTex,
    );
    gl.activeTexture(gl.TEXTURE0 + TRANSMISSION_SCENE_TEX_UNIT);
    gl.bindTexture(
      gl.TEXTURE_2D,
      frameUniforms.hasTransmissionScene ? this.transmissionTex : this.whiteLinearTex,
    );
  }

  _drawPrimitive(prim) {
    const gl = this.gl;
    gl.bindVertexArray(prim.vao);
    if (prim.indexed) {
      gl.drawElements(prim.mode, prim.count, prim.indexType, 0);
    } else {
      gl.drawArrays(prim.mode, 0, prim.count);
    }
    this.drawCallsLastFrame += 1;
    this.triangleCountLastFrame += prim.triangleCount;
  }

  _runPrepassAndGtao(viewMat, projMat, viewProj, opaqueItems, floorCfg, gtaoCfg) {
    const gl = this.gl;
    const invProj = mat4Invert(projMat);
    if (!invProj) return false;

    // 1. Depth + View-Space Normal Prepass (full drawing buffer resolution)
    gl.bindFramebuffer(gl.FRAMEBUFFER, this.prepassFbo);
    gl.viewport(0, 0, this.drawingBufferWidth, this.drawingBufferHeight);
    gl.colorMask(true, true, true, true);
    gl.depthMask(true);
    gl.enable(gl.DEPTH_TEST);
    gl.depthFunc(gl.LESS);
    gl.disable(gl.BLEND);
    gl.disable(gl.SCISSOR_TEST);
    gl.clearColor(0.5, 0.5, 1.0, 0.0); // alpha = 0 marks sky background
    gl.clearDepth(1.0);
    gl.clear(gl.COLOR_BUFFER_BIT | gl.DEPTH_BUFFER_BIT);

    if (floorCfg.enabled !== false) {
      const floorExtent = Math.max(floorCfg.radius ?? 18.0, 18.0) * 2.6;
      gl.useProgram(this.prepassFloorProg);
      gl.disable(gl.CULL_FACE);
      gl.uniformMatrix4fv(this.prepassFloorLoc.viewProj, false, viewProj);
      gl.uniformMatrix4fv(this.prepassFloorLoc.view, false, viewMat);
      gl.uniform1f(this.prepassFloorLoc.floorY, floorCfg.y ?? 0.0);
      gl.uniform1f(this.prepassFloorLoc.floorExtent, floorExtent);
      gl.bindVertexArray(this.floorVao);
      gl.drawArrays(gl.TRIANGLES, 0, 6);
      gl.bindVertexArray(null);
    }

    if (opaqueItems.length > 0) {
      gl.useProgram(this.prepassProg);
      gl.uniformMatrix4fv(this.prepassLoc.viewProj, false, viewProj);
      gl.uniformMatrix4fv(this.prepassLoc.view, false, viewMat);
      gl.uniform1i(this.prepassLoc.baseColorTex, 0);
      for (let i = 0; i < opaqueItems.length; i += 1) {
        const item = opaqueItems[i];
        gl.uniformMatrix4fv(this.prepassLoc.model, false, item.worldMat);
        gl.uniformMatrix3fv(this.prepassLoc.normalMat, false, item.normalMat);
        const alphaId = item.mat.alphaMode === "MASK" ? 1 : 0;
        gl.uniform1i(this.prepassLoc.alphaMode, alphaId);
        gl.uniform1f(this.prepassLoc.alphaCutoff, item.mat.alphaCutoff);
        if (alphaId === 1) {
          gl.activeTexture(gl.TEXTURE0);
          gl.bindTexture(
            gl.TEXTURE_2D,
            item.mat.baseColorTexture ? item.mat.baseColorTexture.texture : this.whiteSrgbTex,
          );
        }
        if (item.mat.doubleSided) {
          gl.disable(gl.CULL_FACE);
        } else {
          gl.enable(gl.CULL_FACE);
          gl.cullFace(gl.BACK);
        }
        gl.bindVertexArray(item.prim.vao);
        if (item.prim.indexed) {
          gl.drawElements(item.prim.mode, item.prim.count, item.prim.indexType, 0);
        } else {
          gl.drawArrays(item.prim.mode, 0, item.prim.count);
        }
      }
      gl.bindVertexArray(null);
    }

    // 2. Horizon-Based GTAO Pass (half-res -> gtaoFboA)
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

    // Horizontal: gtaoTexA -> gtaoFboB
    gl.bindFramebuffer(gl.FRAMEBUFFER, this.gtaoFboB);
    gl.activeTexture(gl.TEXTURE0);
    gl.bindTexture(gl.TEXTURE_2D, this.gtaoTexA);
    gl.uniform2f(this.gtaoBlurLoc.texelStep, 1.0 / this.aoWidth, 0.0);
    gl.drawArrays(gl.TRIANGLES, 0, 6);

    // Vertical: gtaoTexB -> gtaoFboA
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
      camPos: reflCamPos,
      viewportW: this.reflWidth,
      viewportH: this.reflHeight,
      gtaoEnabled: false,
      hasTransmissionScene: false,
      clipPlaneEnabled: true,
      clipPlaneY: floorY - 0.003,
      hazeStrength: 0.0,
    };

    const drawOpaqueList = (list) => {
      for (let i = 0; i < list.length; i += 1) {
        const item = list[i];
        gl.uniformMatrix4fv(this.pbrLoc.model, false, item.worldMat);
        gl.uniformMatrix3fv(this.pbrLoc.normalMat, false, item.normalMat);
        this._bindPbrMaterial(item.mat, item.prim.hasTangent);
        this._drawPrimitive(item.prim);
      }
    };

    if (opaqueItems.length > 0 || transmissiveItems.length > 0) {
      this._bindSharedPbrFrameUniforms(reflUniforms);
      gl.enable(gl.DEPTH_TEST);
      gl.depthFunc(gl.LESS);
      gl.depthMask(true);
      gl.disable(gl.BLEND);
      drawOpaqueList(opaqueItems);
      drawOpaqueList(transmissiveItems);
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
      this._bindSharedPbrFrameUniforms(reflUniforms);
      gl.enable(gl.DEPTH_TEST);
      gl.depthFunc(gl.LEQUAL);
      gl.depthMask(false);
      gl.enable(gl.BLEND);
      gl.blendFunc(gl.SRC_ALPHA, gl.ONE_MINUS_SRC_ALPHA);
      drawOpaqueList(blendItems);
      gl.bindVertexArray(null);
      gl.disable(gl.BLEND);
      gl.depthMask(true);
    }

    gl.frontFace(gl.CCW);

    // Dense Multi-Pass Separable Gaussian Roughness Blur (H -> blurFbo, V -> reflectionFbo).
    // Keeps every pass stride <= 1.25 texels (within bilinear coverage) to eliminate plaid crosshatch ringing.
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

  renderFrame(params = {}) {
    const frameStartMs = nowMs();

    // --- PRE-GPU ATOMIC ENVELOPE + LIGHT ADMISSION (ZERO GPU CALLS ON REFUSAL!) ---
    let admitted = params._prevalidatedEnvelope || null;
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
              actualGen: params.envelope.actualGen ?? this.generation,
            }
          : {
              abiDigest: params.abiDigest !== undefined ? params.abiDigest : this.abiDigest,
              frameRev: params.frameRev ?? this.frameRev + 1,
              expectedGen: params.expectedGen ?? params.generation ?? this.generation,
              actualGen: this.generation,
              arenaBytes: params.arenaBytes ?? LIGHT_UBO_BYTE_LENGTH,
              spans: params.spans ?? [],
              draws: params.draws ?? [],
              frameIndex: params.frameIndex ?? this.frameRev + 1,
              deviceLive: !this.isContextLost && !this.disposed,
            };
      admitted = this._validateEnvelopeAtomic(envInput);
      if (!admitted.ok) {
        return admitted;
      }
    }

    let packedRes = params._prepackedLights || null;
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

    // Non-WebGL2 backends (static_checkpoint or retained WebGPU)
    if (this.backend === "static_checkpoint" || !this.gl) {
      const elapsed = Math.max(0, nowMs() - frameStartMs);
      this._recordFrameTime(elapsed);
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
        deviceRetained: this.deviceRetained,
      };
    }

    const gl = this.gl;

    // Upload the exact 5,152-byte canonical MoonBit light UBO
    if (this.lightUbo && packedLights.bufferBytes) {
      gl.bindBuffer(gl.UNIFORM_BUFFER, this.lightUbo);
      gl.bufferSubData(gl.UNIFORM_BUFFER, 0, packedLights.bufferBytes);
      gl.bindBuffer(gl.UNIFORM_BUFFER, null);
    }

    const cam = params.camera || {};
    const camPos = cam.position || [0, 2.4, 6.2];
    const camTarget = cam.target || [0, 0.8, 0];
    const camUp = cam.up || [0, 1, 0];
    const fovY = cam.fovY ?? (42 * Math.PI) / 180;
    const near = cam.near ?? 0.1;
    const far = cam.far ?? 120.0;

    const viewMat = cam.viewMatrix || mat4LookAt(camPos, camTarget, camUp);
    const projMat =
      cam.projMatrix ||
      mat4Perspective(fovY, this.drawingBufferWidth / this.drawingBufferHeight, near, far);
    const viewProj = mat4Multiply(projMat, viewMat);

    const floorCfg = params.floorConfig
      ? { ...this.floorConfig, ...params.floorConfig }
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

    // Resolve primary shadow-casting directional light matching packed UBO slot index
    const lightByStableId = new Map();
    for (let i = 0; i < normalizedLights.length; i += 1) {
      lightByStableId.set(normalizedLights[i].stableId, normalizedLights[i]);
    }
    const selectedIds = Array.isArray(packedLights.selectedIds) ? packedLights.selectedIds : [];
    let shadowLightDir = [0.52, 0.76, 0.39];
    let shadowRadius = 8.5;
    let shadowTarget = [0, 0.5, 0];
    let hasShadowLight = false;
    let shadowLightIndex = -1;

    for (let slot = 0; slot < selectedIds.length; slot += 1) {
      const l = lightByStableId.get(selectedIds[slot]);
      if (!l) continue;
      if (l.type.toLowerCase() === "directional" && l.castsShadow && this.shadowConfig.enabled) {
        hasShadowLight = true;
        shadowLightIndex = slot;
        shadowLightDir = normalize3(l.direction || [0.5, 0.8, 0.4]);
        shadowRadius = l.shadowRadius ?? 8.5;
        if (l.shadowTarget) shadowTarget = l.shadowTarget;
        break;
      }
    }

    const { opaqueItems, transmissiveItems, blendItems } = this._collectDrawItems(params.meshes);

    // 1. Tight Auto-Fitted Shadow Frustum + Directional Shadow Map Pass (2048x2048 DEPTH_COMPONENT24)
    const fittedShadow = this._fitShadowFrustum(
      shadowLightDir,
      shadowTarget,
      shadowRadius,
      floorY,
      opaqueItems,
    );
    const lightViewProj = fittedShadow.lightViewProj;

    if (this.shadowConfig.enabled && hasShadowLight && opaqueItems.length > 0) {
      const sSize = this.shadowConfig.size;
      gl.bindFramebuffer(gl.FRAMEBUFFER, this.shadowFbo);
      gl.viewport(0, 0, sSize, sSize);
      gl.colorMask(false, false, false, false);
      gl.depthMask(true);
      gl.enable(gl.DEPTH_TEST);
      gl.depthFunc(gl.LESS);
      gl.disable(gl.BLEND);
      gl.enable(gl.POLYGON_OFFSET_FILL);
      gl.polygonOffset(1.4, 2.2);
      gl.clearDepth(1.0);
      gl.clear(gl.DEPTH_BUFFER_BIT);

      gl.useProgram(this.shadowProg);
      gl.uniformMatrix4fv(this.shadowLoc.lightViewProj, false, lightViewProj);
      gl.uniform1i(this.shadowLoc.baseColorTex, 0);

      for (let i = 0; i < opaqueItems.length; i += 1) {
        const item = opaqueItems[i];
        if (!item.castShadow) continue;
        gl.uniformMatrix4fv(this.shadowLoc.model, false, item.worldMat);
        const alphaId = item.mat.alphaMode === "MASK" ? 1 : 0;
        gl.uniform1i(this.shadowLoc.alphaMode, alphaId);
        gl.uniform1f(this.shadowLoc.alphaCutoff, item.mat.alphaCutoff);
        if (alphaId === 1) {
          gl.activeTexture(gl.TEXTURE0);
          gl.bindTexture(
            gl.TEXTURE_2D,
            item.mat.baseColorTexture ? item.mat.baseColorTexture.texture : this.whiteSrgbTex,
          );
        }
        if (item.mat.doubleSided) {
          gl.disable(gl.CULL_FACE);
        } else {
          gl.enable(gl.CULL_FACE);
          gl.cullFace(gl.BACK);
        }
        this._drawPrimitive(item.prim);
      }

      gl.bindVertexArray(null);
      gl.disable(gl.POLYGON_OFFSET_FILL);
      gl.colorMask(true, true, true, true);
      gl.bindFramebuffer(gl.FRAMEBUFFER, null);
      this._shadowPassRanLastFrame = true;
    }

    // 2. Depth + View-Space Normal Prepass + Horizon-Based GTAO
    if (gtaoCfg.enabled !== false && (opaqueItems.length > 0 || floorCfg.enabled !== false)) {
      this._gtaoRanLastFrame = this._runPrepassAndGtao(
        viewMat,
        projMat,
        viewProj,
        opaqueItems,
        floorCfg,
        gtaoCfg,
      );
    }

    const baseFrameUniforms = {
      viewProj,
      lightViewProj,
      camPos,
      viewportW: this.drawingBufferWidth,
      viewportH: this.drawingBufferHeight,
      gtaoEnabled: this._gtaoRanLastFrame,
      hasTransmissionScene: false,
      shadowLightIndex,
      shadowFrustumSize: fittedShadow.frustumSize,
      shadowDepthRange: fittedShadow.depthRange,
      clipPlaneY: -1e6,
      clipPlaneEnabled: false,
      hazeStrength,
      hazeNear,
      hazeFar,
      hazeSplitX,
      hazeColor,
    };

    // 3. Planar Floor Reflection Pass (half-res mirrored camera + roughness blur)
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

    // 4b. Deep Jet-Obsidian Zero-Edge Reflective Studio Floor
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
      gl.uniform1f(this.floorLoc.shadowTexelSize, 1.0 / this.shadowConfig.size);
      gl.uniform3f(
        this.floorLoc.shadowPcssParams,
        fittedShadow.frustumSize,
        fittedShadow.depthRange,
        this.shadowConfig.lightSize,
      );
      gl.uniform4f(this.floorLoc.hazeParams, hazeStrength, hazeNear, hazeFar, hazeSplitX);
      gl.uniform3f(this.floorLoc.hazeColor, hazeColor[0], hazeColor[1], hazeColor[2]);

      gl.activeTexture(gl.TEXTURE8);
      gl.bindTexture(gl.TEXTURE_CUBE_MAP, this.ibl.prefilterCubemap);
      gl.uniform1i(this.floorLoc.prefilterMap, 8);
      gl.activeTexture(gl.TEXTURE0 + SHADOW_TEX_UNIT);
      gl.bindTexture(gl.TEXTURE_2D, this.shadowTex);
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

      gl.bindVertexArray(this.floorVao);
      gl.drawArrays(gl.TRIANGLES, 0, 6);
      gl.bindVertexArray(null);
      gl.disable(gl.BLEND);
      gl.depthMask(true);
      this.drawCallsLastFrame += 1;
      this.triangleCountLastFrame += 2;
    }

    // 4c. Opaque & MASK PBR Pass
    if (opaqueItems.length > 0) {
      this._bindSharedPbrFrameUniforms(baseFrameUniforms);
      gl.enable(gl.DEPTH_TEST);
      gl.depthFunc(gl.LESS);
      gl.depthMask(true);
      gl.disable(gl.BLEND);
      for (let i = 0; i < opaqueItems.length; i += 1) {
        const item = opaqueItems[i];
        gl.uniformMatrix4fv(this.pbrLoc.model, false, item.worldMat);
        gl.uniformMatrix3fv(this.pbrLoc.normalMat, false, item.normalMat);
        this._bindPbrMaterial(item.mat, item.prim.hasTangent);
        this._drawPrimitive(item.prim);
      }
      gl.bindVertexArray(null);
    }

    // 4d. Screen-Space Transmission Pass (mipped opaque HDR copy + KHR_materials_volume)
    if (transmissiveItems.length > 0) {
      // Resolve MSAA opaque scene -> transmissionTex and generate roughness mip chain.
      this.postfx.resolveColorToFramebuffer(
        this.transmissionFbo,
        this.drawingBufferWidth,
        this.drawingBufferHeight,
      );
      gl.bindTexture(gl.TEXTURE_2D, this.transmissionTex);
      gl.generateMipmap(gl.TEXTURE_2D);
      gl.bindTexture(gl.TEXTURE_2D, null);

      // Re-bind active MSAA HDR scene FBO and render transmissive meshes back-to-front.
      gl.bindFramebuffer(gl.FRAMEBUFFER, this.postfx.getActiveSceneFbo());
      gl.viewport(0, 0, this.drawingBufferWidth, this.drawingBufferHeight);

      transmissiveItems.sort((a, b) => {
        const da =
          (a.centerWorld[0] - camPos[0]) ** 2 +
          (a.centerWorld[1] - camPos[1]) ** 2 +
          (a.centerWorld[2] - camPos[2]) ** 2;
        const db =
          (b.centerWorld[0] - camPos[0]) ** 2 +
          (b.centerWorld[1] - camPos[1]) ** 2 +
          (b.centerWorld[2] - camPos[2]) ** 2;
        return db - da;
      });

      this._bindSharedPbrFrameUniforms({
        ...baseFrameUniforms,
        hasTransmissionScene: true,
      });
      gl.enable(gl.DEPTH_TEST);
      gl.depthFunc(gl.LEQUAL);
      gl.depthMask(true);
      gl.disable(gl.BLEND);
      for (let i = 0; i < transmissiveItems.length; i += 1) {
        const item = transmissiveItems[i];
        gl.uniformMatrix4fv(this.pbrLoc.model, false, item.worldMat);
        gl.uniformMatrix3fv(this.pbrLoc.normalMat, false, item.normalMat);
        this._bindPbrMaterial(item.mat, item.prim.hasTangent);
        this._drawPrimitive(item.prim);
      }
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

    // 4f. Transparent (alphaMode === "BLEND", non-transmissive) glTF Pass
    if (blendItems.length > 0) {
      blendItems.sort((a, b) => {
        const da =
          (a.centerWorld[0] - camPos[0]) ** 2 +
          (a.centerWorld[1] - camPos[1]) ** 2 +
          (a.centerWorld[2] - camPos[2]) ** 2;
        const db =
          (b.centerWorld[0] - camPos[0]) ** 2 +
          (b.centerWorld[1] - camPos[1]) ** 2 +
          (b.centerWorld[2] - camPos[2]) ** 2;
        return db - da;
      });
      this._bindSharedPbrFrameUniforms(baseFrameUniforms);
      gl.enable(gl.DEPTH_TEST);
      gl.depthFunc(gl.LEQUAL);
      gl.depthMask(false);
      gl.enable(gl.BLEND);
      gl.blendFunc(gl.SRC_ALPHA, gl.ONE_MINUS_SRC_ALPHA);
      for (let i = 0; i < blendItems.length; i += 1) {
        const item = blendItems[i];
        gl.uniformMatrix4fv(this.pbrLoc.model, false, item.worldMat);
        gl.uniformMatrix3fv(this.pbrLoc.normalMat, false, item.normalMat);
        this._bindPbrMaterial(item.mat, item.prim.hasTangent);
        this._drawPrimitive(item.prim);
      }
      gl.bindVertexArray(null);
      gl.disable(gl.BLEND);
      gl.depthMask(true);
    }

    // 4g. Foreground MoonBit v5_parallax layers
    if (params.parallaxFront && params.parallaxFront.draws) {
      this.drawParallaxDraws(
        params.parallaxFront.draws,
        params.parallaxFront.texMap,
        params.parallaxFront.skyTex,
        params.parallaxFront.frameUboData,
      );
    }

    // 5. Resolve MSAA HDR -> 4-Mip Restrained Bloom -> Exact Tonemap -> Single sRGB -> Post-Tonemap FXAA 3.11
    const bloomCfg = params.bloom
      ? { ...this.bloomConfig, ...params.bloom }
      : this.bloomConfig;
    const exposure = params.exposure ?? this.exposure;
    const tonemap = params.tonemap ?? this.tonemap;
    const vignette = params.vignette ?? this.vignette;
    const fxaa = params.fxaa ?? this.fxaa;

    this._lastBloomEnabled = bloomCfg.enabled !== false && (bloomCfg.intensity ?? 0) > 0;
    this._lastTonemap = tonemap;
    this._lastExposure = exposure;
    this._lastFxaa = fxaa;

    this.postfx.resolveAndPresent({
      bloom: bloomCfg,
      exposure,
      tonemap,
      vignette,
      fxaa,
    });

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
      if (this.flatNormalTex) gl.deleteTexture(this.flatNormalTex);
      if (this.shadowTex) gl.deleteTexture(this.shadowTex);
      if (this.shadowFbo) gl.deleteFramebuffer(this.shadowFbo);
      if (this.pbrProg) gl.deleteProgram(this.pbrProg);
      if (this.shadowProg) gl.deleteProgram(this.shadowProg);
      if (this.floorProg) gl.deleteProgram(this.floorProg);
      if (this.prepassProg) gl.deleteProgram(this.prepassProg);
      if (this.prepassFloorProg) gl.deleteProgram(this.prepassFloorProg);
      if (this.gtaoProg) gl.deleteProgram(this.gtaoProg);
      if (this.gtaoBlurProg) gl.deleteProgram(this.gtaoBlurProg);
      if (this.reflBlurProg) gl.deleteProgram(this.reflBlurProg);
      if (this.fullscreenVao) gl.deleteVertexArray(this.fullscreenVao);
      if (this.floorVao) gl.deleteVertexArray(this.floorVao);
      if (this.floorVbo) gl.deleteBuffer(this.floorVbo);
      if (this.lightUbo) gl.deleteBuffer(this.lightUbo);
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
      for (const set of Object.values(this._gpuHandles)) {
        set.clear();
      }
    }

    this._uninstallGpuObjectTracker();
    this._committedAssets.clear();
    this._materialSlotHooks.clear();
    this.disposed = true;
    this.generation += 1;
    return this.getLiveGpuObjectCounts();
  }
}
