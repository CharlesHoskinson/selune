// Turnkey zero-dependency WebGL2 GPU Runtime for Jenevelle v5 (`JenevelleRuntime`).
// Integrates:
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
// - Honest WebGPU hardware vs software classifier (`probeWebGpu`).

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
} from "./math.mjs";
import {
  computeModelWorldMatrices,
  disposeGlbModel,
  parseAndUploadGlb,
} from "./gltf-pbr.mjs";
import { createEquirectIbl, createStudioIbl } from "./ibl-pmrem.mjs";
import { PostFxPipeline } from "./postfx-bloom-agx.mjs";
import { JenevelleFlowSystem } from "./flow-system.mjs";

const MAX_LIGHTS = 4;
const SHADOW_TEX_UNIT = 9;
const GTAO_TEX_UNIT = 10;
const THICKNESS_TEX_UNIT = 11;
const TRANSMISSION_SCENE_TEX_UNIT = 12;
const FLOOR_REFLECTION_TEX_UNIT = 11;
const PARALLAX_FRAME_UBO_POINT = 0;
const PARALLAX_LAYER_UBO_POINT = 4; // Matches v5_shader MATERIAL_UBO_GLSL_BINDING_POINT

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

uniform int u_lightCount;
uniform vec4 u_lightPosDir[4];   // xyz = dir (directional) or pos (point), w = type (0=dir, 1=point)
uniform vec4 u_lightColorInt[4]; // rgb = linear color, w = intensity
uniform vec4 u_lightExtra[4];    // x = range, y = castsShadow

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

  // Direct lighting (NEVER attenuated by screen-space GTAO!)
  vec3 directLight = vec3(0.0);
  for (int i = 0; i < 4; i++) {
    if (i >= u_lightCount) break;
    vec3 lightCol = u_lightColorInt[i].rgb * u_lightColorInt[i].w;
    vec3 L;
    float atten = 1.0;
    if (u_lightPosDir[i].w < 0.5) {
      L = normalize(u_lightPosDir[i].xyz);
    } else {
      vec3 toLight = u_lightPosDir[i].xyz - v_worldPos;
      float dist = length(toLight);
      L = toLight / max(dist, 1e-4);
      float range = max(u_lightExtra[i].x, 0.01);
      float ratio = clamp(dist / range, 0.0, 1.0);
      float win = clamp(1.0 - ratio * ratio * ratio * ratio, 0.0, 1.0);
      atten = (win * win) / (dist * dist + 0.35);
    }

    float NoL = max(dot(N, L), 0.0);
    if (NoL <= 0.0) continue;

    float shadow = 1.0;
    if (u_lightExtra[i].y > 0.5) {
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

  vec3 iblColor = diffIbl + specIbl;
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

const KNOWN_SW_RE = /swiftshader|llvmpipe|lavapipe|softpipe|warp|microsoft basic render|cpu/i;

export async function probeWebGpu() {
  if (typeof navigator === "undefined" || !navigator.gpu) {
    return {
      available: false,
      classification: "unavailable",
      isFallbackAdapter: false,
      reason: "navigator.gpu absent",
      adapterInfo: null,
    };
  }
  try {
    let adapter = await navigator.gpu.requestAdapter({ powerPreference: "high-performance" });
    if (!adapter) {
      adapter = await navigator.gpu.requestAdapter();
    }
    if (!adapter) {
      return {
        available: false,
        classification: "unavailable",
        isFallbackAdapter: false,
        reason: "requestAdapter returned null",
        adapterInfo: null,
      };
    }

    let info = null;
    try {
      if (adapter.info) {
        info = {
          vendor: adapter.info.vendor || "",
          architecture: adapter.info.architecture || "",
          device: adapter.info.device || "",
          description: adapter.info.description || "",
          isFallbackAdapter: Boolean(adapter.info.isFallbackAdapter),
        };
      } else if (typeof adapter.requestAdapterInfo === "function") {
        const raw = await adapter.requestAdapterInfo();
        info = {
          vendor: raw.vendor || "",
          architecture: raw.architecture || "",
          device: raw.device || "",
          description: raw.description || "",
          isFallbackAdapter: Boolean(raw.isFallbackAdapter),
        };
      }
    } catch (_) {
      info = null;
    }

    const fallbackFlag = Boolean(adapter.isFallbackAdapter || (info && info.isFallbackAdapter));
    const descStr = info
      ? `${info.vendor} ${info.architecture} ${info.device} ${info.description}`.trim()
      : "";
    const looksSoftware = fallbackFlag || KNOWN_SW_RE.test(descStr);

    let device = null;
    try {
      device = await adapter.requestDevice();
    } catch (err) {
      return {
        available: false,
        classification: "unavailable",
        isFallbackAdapter: fallbackFlag,
        reason: `requestDevice failed: ${err && err.message ? err.message : String(err)}`,
        adapterInfo: info,
      };
    }
    if (device && typeof device.destroy === "function") {
      device.destroy();
    }

    const classification = looksSoftware ? "software_webgpu" : "hardware_webgpu";
    return {
      available: true,
      classification,
      isFallbackAdapter: looksSoftware,
      reason:
        classification === "hardware_webgpu"
          ? "Hardware WebGPU adapter + device ready"
          : "WebGPU adapter classified as software/fallback",
      adapterInfo: info,
    };
  } catch (err) {
    return {
      available: false,
      classification: "unavailable",
      isFallbackAdapter: false,
      reason: err && err.message ? err.message : String(err),
      adapterInfo: null,
    };
  }
}

export class JenevelleRuntime {
  static create(canvas, options = {}) {
    return new JenevelleRuntime(canvas, options);
  }

  static probeWebGpu() {
    return probeWebGpu();
  }

  constructor(canvas, options = {}) {
    if (!canvas || typeof canvas.getContext !== "function") {
      throw new Error("JenevelleRuntime requires an HTMLCanvasElement or OffscreenCanvas");
    }
    this.canvas = canvas;

    const defaultDpr =
      typeof window !== "undefined" && typeof window.devicePixelRatio === "number"
        ? Math.min(window.devicePixelRatio || 1, 2)
        : 1;
    const pixelRatio =
      typeof options.pixelRatio === "number" && Number.isFinite(options.pixelRatio) && options.pixelRatio > 0
        ? Math.max(0.25, Math.min(4, options.pixelRatio))
        : defaultDpr;

    this.cssWidth = Math.max(1, Math.round(options.width ?? canvas.width ?? 1280));
    this.cssHeight = Math.max(1, Math.round(options.height ?? canvas.height ?? 720));
    this.pixelRatio = pixelRatio;
    this.drawingBufferWidth = Math.max(1, Math.round(this.cssWidth * this.pixelRatio));
    this.drawingBufferHeight = Math.max(1, Math.round(this.cssHeight * this.pixelRatio));
    this.width = this.drawingBufferWidth;
    this.height = this.drawingBufferHeight;
    canvas.width = this.drawingBufferWidth;
    canvas.height = this.drawingBufferHeight;

    const gl = canvas.getContext("webgl2", {
      alpha: false,
      antialias: false, // MSAA happens in our RGBA16F linear HDR renderbuffer.
      depth: false,
      stencil: false,
      powerPreference: "high-performance",
      preserveDrawingBuffer: options.preserveDrawingBuffer ?? true,
    });
    if (!gl) {
      throw new Error("WebGL2 context unavailable");
    }
    this.gl = gl;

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

    // Diagnostics counters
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

    // Core GPU subsystems
    this.postfx = new PostFxPipeline(gl, {
      width: this.drawingBufferWidth,
      height: this.drawingBufferHeight,
      msaaSamples: options.msaaSamples ?? 4,
    });
    this.ibl = createStudioIbl(gl, options.ibl || {});
    this.flowSystem = new JenevelleFlowSystem(gl);

    // Fallback 1x1 textures
    this.whiteSrgbTex = makeSolidTexture(gl, 255, 255, 255, 255, true);
    this.whiteLinearTex = makeSolidTexture(gl, 255, 255, 255, 255, false);
    this.flatNormalTex = makeSolidTexture(gl, 128, 128, 255, 255, false);

    // Compile programs
    this.pbrProg = linkGlProgram(gl, PBR_VS, PBR_FS, "pbr");
    this.shadowProg = linkGlProgram(gl, SHADOW_VS, SHADOW_FS, "shadow");
    this.floorProg = linkGlProgram(gl, FLOOR_VS, FLOOR_FS, "floor");
    this.prepassProg = linkGlProgram(gl, PREPASS_VS, PREPASS_FS, "prepass");
    this.prepassFloorProg = linkGlProgram(gl, PREPASS_FLOOR_VS, PREPASS_FLOOR_FS, "prepass_floor");
    this.gtaoProg = linkGlProgram(gl, FULLSCREEN_VS, GTAO_FS, "gtao");
    this.gtaoBlurProg = linkGlProgram(gl, FULLSCREEN_VS, GTAO_BLUR_FS, "gtao_blur");
    this.reflBlurProg = linkGlProgram(gl, FULLSCREEN_VS, REFL_BLUR_FS, "refl_blur");
    this.fullscreenVao = gl.createVertexArray();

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

  _initUniformLocations() {
    const gl = this.gl;
    const p = this.pbrProg;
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
      lightCount: gl.getUniformLocation(p, "u_lightCount"),
      lightPosDir: gl.getUniformLocation(p, "u_lightPosDir[0]"),
      lightColorInt: gl.getUniformLocation(p, "u_lightColorInt[0]"),
      lightExtra: gl.getUniformLocation(p, "u_lightExtra[0]"),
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
    this.canvas.width = bw;
    this.canvas.height = bh;

    this.postfx.resize(bw, bh);
    this._allocateSizeTargets(bw, bh);
    this._drainGlErrors("resize");
  }

  setEnvironmentEquirect(float32Rgba, width, height, options = {}) {
    const prevIbl = this.ibl;
    const nextIbl = createEquirectIbl(this.gl, float32Rgba, width, height, {
      ...options,
      existingBrdfLut: prevIbl ? prevIbl.brdfLutTexture : null,
    });
    if (prevIbl) {
      this.gl.deleteTexture(prevIbl.prefilterCubemap);
    }
    this.ibl = nextIbl;
    this._drainGlErrors("setEnvironmentEquirect");
    return nextIbl;
  }

  setEnvironmentStudio(options = {}) {
    const prevIbl = this.ibl;
    const nextIbl = createStudioIbl(this.gl, {
      ...options,
      existingBrdfLut: prevIbl ? prevIbl.brdfLutTexture : null,
    });
    if (prevIbl) {
      this.gl.deleteTexture(prevIbl.prefilterCubemap);
    }
    this.ibl = nextIbl;
    this._drainGlErrors("setEnvironmentStudio");
    return nextIbl;
  }

  async uploadGlb(name, uint8Array) {
    const existing = this.models.get(name);
    if (existing) {
      disposeGlbModel(this.gl, existing);
      this.models.delete(name);
    }
    const model = await parseAndUploadGlb(this.gl, uint8Array, name);
    this.models.set(name, model);
    this._drainGlErrors(`uploadGlb:${name}`);
    return model;
  }

  getModel(name) {
    return this.models.get(name) || null;
  }

  removeModel(name) {
    const m = this.models.get(name);
    if (m) {
      disposeGlbModel(this.gl, m);
      this.models.delete(name);
    }
  }

  createLinearTexture(width, height, data, opts = {}) {
    const gl = this.gl;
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

  setParallaxProgram(vertSrc, fragSrc) {
    const gl = this.gl;
    if (this.parallaxProg) {
      gl.deleteProgram(this.parallaxProg);
      this.parallaxProg = null;
    }
    const prog = linkGlProgram(gl, vertSrc, fragSrc, "v5_parallax");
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
    gl.uniform1i(loc.lightCount, frameUniforms.lightCount);
    gl.uniform4fv(loc.lightPosDir, frameUniforms.lightPosDir);
    gl.uniform4fv(loc.lightColorInt, frameUniforms.lightColorInt);
    gl.uniform4fv(loc.lightExtra, frameUniforms.lightExtra);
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
    const gl = this.gl;
    this.drawCallsLastFrame = 0;
    this.triangleCountLastFrame = 0;
    this._shadowPassRanLastFrame = false;
    this._gtaoRanLastFrame = false;
    this._planarReflRanLastFrame = false;
    this._transmissionRanLastFrame = false;
    this._hazeActiveLastFrame = false;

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

    // Prepare up to 4 dynamic lights
    const rawLights =
      Array.isArray(params.lights) && params.lights.length > 0
        ? params.lights
        : DEFAULT_LIGHTS;
    const lightCount = Math.min(MAX_LIGHTS, rawLights.length);
    const lightPosDir = new Float32Array(MAX_LIGHTS * 4);
    const lightColorInt = new Float32Array(MAX_LIGHTS * 4);
    const lightExtra = new Float32Array(MAX_LIGHTS * 4);

    let shadowLightDir = [0.52, 0.76, 0.39];
    let shadowRadius = 8.5;
    let shadowTarget = [0, 0.5, 0];
    let hasShadowLight = false;

    for (let i = 0; i < lightCount; i += 1) {
      const l = rawLights[i];
      const isPoint = l.type === "point";
      const col = resolveColor3(l.color, [1, 1, 1]);
      const intensity = l.intensity ?? 1.0;

      if (isPoint) {
        const pos = l.position || [0, 3, 0];
        lightPosDir[i * 4] = pos[0];
        lightPosDir[i * 4 + 1] = pos[1];
        lightPosDir[i * 4 + 2] = pos[2];
        lightPosDir[i * 4 + 3] = 1.0;
        lightExtra[i * 4] = l.range ?? 14.0;
        lightExtra[i * 4 + 1] = 0.0;
      } else {
        const dir = normalize3(l.direction || l.position || [0.5, 0.8, 0.4]);
        lightPosDir[i * 4] = dir[0];
        lightPosDir[i * 4 + 1] = dir[1];
        lightPosDir[i * 4 + 2] = dir[2];
        lightPosDir[i * 4 + 3] = 0.0;
        const casts = !hasShadowLight && l.castShadow !== false && this.shadowConfig.enabled;
        lightExtra[i * 4] = 0.0;
        lightExtra[i * 4 + 1] = casts ? 1.0 : 0.0;
        if (casts) {
          hasShadowLight = true;
          shadowLightDir = dir;
          shadowRadius = l.shadowRadius ?? 8.5;
          if (l.shadowTarget) shadowTarget = l.shadowTarget;
        }
      }
      lightColorInt[i * 4] = col[0];
      lightColorInt[i * 4 + 1] = col[1];
      lightColorInt[i * 4 + 2] = col[2];
      lightColorInt[i * 4 + 3] = intensity;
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
      lightCount,
      lightPosDir,
      lightColorInt,
      lightExtra,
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
  }

  getDiagnostics() {
    const gl = this.gl;
    this._drainGlErrors("diagnostics");
    const dbg = gl.getExtension("WEBGL_debug_renderer_info");
    return {
      width: this.width,
      height: this.height,
      cssWidth: this.cssWidth,
      cssHeight: this.cssHeight,
      drawingBufferWidth: this.drawingBufferWidth,
      drawingBufferHeight: this.drawingBufferHeight,
      pixelRatio: this.pixelRatio,
      msaaSamples: this.postfx.msaaSamples,
      requestedMsaaSamples: this.postfx.requestedMsaaSamples,
      fboFormat: this.postfx.fboFormat,
      iblCubemapSize: this.ibl.cubemapSize,
      iblMaxMip: this.ibl.maxMipLevel,
      iblSource: this.ibl.source || "studio_room",
      bloomEnabled: this._lastBloomEnabled ?? this.bloomConfig.enabled,
      bloomLevels: this.postfx.bloomLevels.length,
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
      renderer: dbg ? gl.getParameter(dbg.UNMASKED_RENDERER_WEBGL) : gl.getParameter(gl.RENDERER),
      vendor: dbg ? gl.getParameter(dbg.UNMASKED_VENDOR_WEBGL) : gl.getParameter(gl.VENDOR),
      glErrors: this.glErrors.slice(),
    };
  }

  dispose() {
    const gl = this.gl;
    for (const model of this.models.values()) {
      disposeGlbModel(gl, model);
    }
    this.models.clear();
    this.ibl.dispose();
    this.postfx.dispose();
    this.flowSystem.dispose();
    this._freeSizeTargets();
    gl.deleteTexture(this.whiteSrgbTex);
    gl.deleteTexture(this.whiteLinearTex);
    gl.deleteTexture(this.flatNormalTex);
    gl.deleteTexture(this.shadowTex);
    gl.deleteFramebuffer(this.shadowFbo);
    gl.deleteProgram(this.pbrProg);
    gl.deleteProgram(this.shadowProg);
    gl.deleteProgram(this.floorProg);
    gl.deleteProgram(this.prepassProg);
    gl.deleteProgram(this.prepassFloorProg);
    gl.deleteProgram(this.gtaoProg);
    gl.deleteProgram(this.gtaoBlurProg);
    gl.deleteProgram(this.reflBlurProg);
    gl.deleteVertexArray(this.fullscreenVao);
    gl.deleteVertexArray(this.floorVao);
    gl.deleteBuffer(this.floorVbo);
    if (this.parallaxProg) gl.deleteProgram(this.parallaxProg);
    gl.deleteVertexArray(this.parallaxVao);
    gl.deleteBuffer(this.parallaxFrameUbo);
    gl.deleteBuffer(this.parallaxLayerUbo);
  }
}
