///|
/// Pure-MoonBit WebGL2 shader sources and checked uniform manifests for SelûneCraft v3
/// (`SWB3-062`, `SWB3-076`, retiring `games/selunecraft/web/webgl.js`).
/// Every uniform name is listed verbatim with its `u_` prefix and resolved through
/// `@webgl2.resolve_declared_uniforms`, preventing doubled-prefix `u_u_*` bugs.

///|
/// Program identifier for the 13 SelûneCraft v3 WebGL2 shader programs.
#derive(Eq, Debug)
pub(all) enum RenderProgramId {
  Sky
  ChunkOpaque
  ChunkCutout
  ChunkPackedV3
  Water
  CrackDecal
  GlbInstanced
  AtlasExtra
  Mob
  Item
  Gear
  Particle
  BloomComposite
}

///|
/// Descriptor pairing a shader program's GLSL ES 3.00 sources with its exact declared uniforms.
pub(all) struct RenderProgramDef {
  id : RenderProgramId
  label : String
  vertex_source : String
  fragment_source : String
  uniforms : Array[String]
}

///|
/// V3 packed 8-byte `uvec2` terrain vertex shader (`SC3-B-004`, `SWB3-013`, pixel-art `u_atlas` sampling).
pub fn packed_terrain_v3_vs() -> String {
  let src =
    #|#version 300 es
    #|precision highp float;
    #|layout(location = 0) in uvec2 a_packed;
    #|uniform mat4 u_viewProj;
    #|uniform vec3 u_subchunkOrigin;
    #|flat out uint v_atlasTile;
    #|flat out uint v_blockId;
    #|flat out uint v_nIdx;
    #|out vec3 v_worldPos;
    #|out float v_ao;
    #|out float v_shade;
    #|out float v_bLight;
    #|out float v_sLight;
    #|out float v_emissive;
    #|uint blockToAtlasTile(uint bid, uint nIdx) {
    #|  bool isTop = (nIdx == 2u);
    #|  bool isBot = (nIdx == 3u);
    #|  if (bid == 1u) return isTop ? 0u : (isBot ? 2u : 1u);
    #|  if (bid == 2u) return 2u;
    #|  if (bid == 3u) return 3u;
    #|  if (bid == 4u) return 4u;
    #|  if (bid == 5u) return 5u;
    #|  if (bid == 6u) return (isTop || isBot) ? 7u : 6u;
    #|  if (bid == 7u) return 8u;
    #|  if (bid == 8u) return (isTop || isBot) ? 9u : 14u;
    #|  if (bid == 9u) return 10u;
    #|  if (bid == 10u) return 11u;
    #|  if (bid == 11u) return 12u;
    #|  if (bid == 12u) return 13u;
    #|  if (bid == 13u) return 15u;
    #|  if (bid == 14u) return 16u;
    #|  if (bid == 15u) return 17u;
    #|  if (bid == 16u) return 18u;
    #|  if (bid == 17u) return 19u;
    #|  if (bid == 18u) return isTop ? 20u : (isBot ? 16u : 21u);
    #|  if (bid == 19u) return (isTop || isBot) ? 25u : (nIdx == 4u ? 22u : 24u);
    #|  if (bid == 20u) return (isTop || isBot) ? 28u : (nIdx == 4u ? 26u : 27u);
    #|  if (bid == 21u) return 29u;
    #|  if (bid == 22u) return (isTop || isBot) ? 16u : 31u;
    #|  if (bid == 23u) return 32u;
    #|  if (bid == 24u) return (isTop || isBot) ? 34u : 33u;
    #|  if (bid == 25u) return 35u;
    #|  if (bid == 26u) return (isTop || isBot) ? 36u : 37u;
    #|  if (bid == 27u) return 38u;
    #|  if (bid == 28u) return (isTop || isBot) ? 40u : 39u;
    #|  if (bid == 29u) return 41u;
    #|  if (bid == 30u) return 42u;
    #|  if (bid == 31u) return 43u;
    #|  return 3u;
    #|}
    #|float blockEmissive(uint bid) {
    #|  if (bid == 10u || bid == 11u || bid == 21u) return 1.0;
    #|  if (bid == 29u) return 0.60;
    #|  if (bid == 17u) return 0.35;
    #|  if (bid == 28u) return 0.30;
    #|  if (bid == 30u) return 0.25;
    #|  if (bid == 31u) return 0.20;
    #|  return 0.0;
    #|}
    #|void main() {
    #|  uint w0 = a_packed.x;
    #|  uint w1 = a_packed.y;
    #|  vec3 localPos = vec3(float(w0 & 31u), float((w0 >> 5u) & 31u), float((w0 >> 10u) & 31u));
    #|  uint nIdx = (w0 >> 15u) & 7u;
    #|  uint ao = (w0 >> 18u) & 3u;
    #|  uint bid = w1 & 4095u;
    #|  uint bLight = (w1 >> 12u) & 15u;
    #|  uint sLight = (w1 >> 16u) & 15u;
    #|  v_atlasTile = blockToAtlasTile(bid, nIdx);
    #|  v_blockId = bid;
    #|  v_nIdx = nIdx;
    #|  v_ao = (ao == 0u) ? 0.50 : (ao == 1u) ? 0.70 : (ao == 2u) ? 0.86 : 1.0;
    #|  v_shade = (nIdx == 2u) ? 1.0 : (nIdx == 3u) ? 0.55 : (nIdx <= 1u) ? 0.80 : 0.88;
    #|  v_bLight = float(bLight) / 15.0;
    #|  v_sLight = float(sLight) / 15.0;
    #|  v_emissive = blockEmissive(bid);
    #|  vec3 worldPos = u_subchunkOrigin + localPos;
    #|  v_worldPos = worldPos;
    #|  gl_Position = u_viewProj * vec4(worldPos, 1.0);
    #|}
  src
}

///|
/// V3 packed terrain fragment shader sampling crisp `GL_NEAREST` pixel-art `u_atlas` tiles
/// with separate opaque (`0`), cutout (`1`), and translucent water/glass (`2`) render passes.
pub fn packed_terrain_v3_fs() -> String {
  let src =
    #|#version 300 es
    #|precision highp float;
    #|flat in uint v_atlasTile;
    #|flat in uint v_blockId;
    #|flat in uint v_nIdx;
    #|in vec3 v_worldPos;
    #|in float v_ao;
    #|in float v_shade;
    #|in float v_bLight;
    #|in float v_sLight;
    #|in float v_emissive;
    #|uniform sampler2D u_atlas;
    #|uniform vec3 u_sunDir;
    #|uniform float u_dayFactor;
    #|uniform float u_daylight;
    #|uniform float u_timeSec;
    #|uniform vec3 u_camPos;
    #|uniform vec3 u_fogColor;
    #|uniform vec2 u_fogRange;
    #|uniform float u_passMode;
    #|out vec4 fragColor;
    #|vec4 sampleAtlasTile(uint tid, vec2 uv) {
    #|  float tx = float(tid & 7u);
    #|  float ty = float(tid >> 3u);
    #|  vec2 cellOrigin = vec2(tx, ty) * 0.125 + vec2(0.03125);
    #|  vec2 atlasUv = cellOrigin + clamp(uv, 0.002, 0.998) * 0.0625;
    #|  return texture(u_atlas, atlasUv);
    #|}
    #|void main() {
    #|  vec3 nrm = (v_nIdx == 0u) ? vec3(1.0, 0.0, 0.0)
    #|    : (v_nIdx == 1u) ? vec3(-1.0, 0.0, 0.0)
    #|    : (v_nIdx == 2u) ? vec3(0.0, 1.0, 0.0)
    #|    : (v_nIdx == 3u) ? vec3(0.0, -1.0, 0.0)
    #|    : (v_nIdx == 4u) ? vec3(0.0, 0.0, 1.0)
    #|    : vec3(0.0, 0.0, -1.0);
    #|  vec2 localUv;
    #|  if (v_nIdx == 2u || v_nIdx == 3u) {
    #|    localUv = vec2(fract(v_worldPos.x), fract(v_worldPos.z));
    #|  } else if (v_nIdx == 0u) {
    #|    localUv = vec2(1.0 - fract(v_worldPos.z), 1.0 - fract(v_worldPos.y));
    #|  } else if (v_nIdx == 1u) {
    #|    localUv = vec2(fract(v_worldPos.z), 1.0 - fract(v_worldPos.y));
    #|  } else if (v_nIdx == 4u) {
    #|    localUv = vec2(fract(v_worldPos.x), 1.0 - fract(v_worldPos.y));
    #|  } else {
    #|    localUv = vec2(1.0 - fract(v_worldPos.x), 1.0 - fract(v_worldPos.y));
    #|  }
    #|  if (v_blockId == 5u) {
    #|    localUv.x = fract(localUv.x + u_timeSec * 0.055 + 0.025 * sin(v_worldPos.z * 1.4 + u_timeSec * 1.8));
    #|    localUv.y = fract(localUv.y + 0.02 * cos(v_worldPos.x * 1.3 + u_timeSec * 1.4));
    #|  }
    #|  vec4 tex = sampleAtlasTile(v_atlasTile, localUv);
    #|  bool qaNoBeacon = (u_passMode >= 8.0);
    #|  float passMode = qaNoBeacon ? (u_passMode - 10.0) : u_passMode;
    #|  if (passMode > 0.5 && passMode < 1.5 && tex.a < 0.45) {
    #|    discard;
    #|  }
    #|  float dayF = clamp(u_dayFactor, 0.0, 1.0);
    #|  float dayL = clamp(u_daylight, 0.0, 1.0);
    #|  float twilight = clamp(1.0 - abs(dayF - 0.5) * 2.2, 0.0, 1.0);
    #|  vec3 sunDirN = normalize(u_sunDir + vec3(0.0, 1e-4, 0.0));
    #|  float sunNdotL = max(dot(nrm, sunDirN), 0.0);
    #|  float moonNdotL = max(dot(nrm, -sunDirN), 0.0);
    #|  float skyTerm = v_sLight * dayL;
    #|  float bLightEff = qaNoBeacon ? 0.0 : v_bLight;
    #|  float flicker = (bLightEff > 0.05) ? (0.97 + 0.03 * sin(u_timeSec * 5.2 + v_worldPos.x * 1.7 + v_worldPos.z * 1.3)) : 1.0;
    #|  float bLightWarm = clamp(pow(max(bLightEff, 0.0), 0.86) * flicker, 0.0, 1.0);
    #|  float lightFloor = max(bLightWarm, skyTerm);
    #|  vec3 dayTint = mix(vec3(0.97, 0.99, 1.0), vec3(1.0, 0.80, 0.72), twilight * 0.52);
    #|  vec3 nightTint = vec3(0.58, 0.74, 0.98);
    #|  vec3 skyColor = mix(nightTint, dayTint, dayF);
    #|  vec3 blockColor = vec3(1.0, 0.84, 0.56);
    #|  float blockShare = bLightWarm / max(0.001, bLightWarm + skyTerm);
    #|  vec3 combinedTint = mix(skyColor, blockColor, blockShare * 0.82);
    #|  vec3 dirBoost = (
    #|    vec3(0.30, 0.28, 0.22) * sunNdotL * dayF +
    #|    vec3(0.13, 0.19, 0.30) * moonNdotL * (1.0 - dayF)
    #|  ) * v_sLight;
    #|  float baseIllum = max(0.20, lightFloor);
    #|  vec3 lit = tex.rgb * min(combinedTint * baseIllum * v_shade * v_ao + dirBoost * mix(0.68, 1.0, v_ao), vec3(1.0));
    #|  float outAlpha = 1.0;
    #|  if (passMode > 1.5) {
    #|    vec3 viewDir = normalize(u_camPos - v_worldPos);
    #|    float fresnel = pow(1.0 - abs(dot(nrm, viewDir)), 2.8);
    #|    if (v_blockId == 5u) {
    #|      vec3 halfV = normalize(sunDirN + viewDir);
    #|      float spec = pow(max(dot(nrm, halfV), 0.0), 36.0) * dayF;
    #|      float wave = 0.5 + 0.5 * sin(v_worldPos.x * 2.1 + v_worldPos.z * 1.7 + u_timeSec * 2.6);
    #|      vec3 skyRefl = mix(vec3(0.18, 0.32, 0.56), vec3(0.58, 0.82, 0.98), dayF);
    #|      lit = mix(lit, skyRefl, fresnel * 0.44) + vec3(0.26, 0.34, 0.42) * wave * 0.14 + vec3(1.0, 0.96, 0.86) * spec * 0.48;
    #|      outAlpha = mix(0.72, 0.90, fresnel);
    #|    } else if (v_blockId == 9u) {
    #|      vec3 glassTint = mix(vec3(0.38, 0.72, 0.96), vec3(0.86, 0.94, 1.0), dayF);
    #|      lit += glassTint * fresnel * 0.32;
    #|      outAlpha = mix(0.42, 0.78, fresnel);
    #|    } else {
    #|      outAlpha = tex.a;
    #|    }
    #|  } else if (v_blockId == 5u) {
    #|    vec3 viewDir = normalize(u_camPos - v_worldPos);
    #|    float fresnel = pow(1.0 - max(dot(nrm, viewDir), 0.0), 3.0);
    #|    vec3 halfV = normalize(sunDirN + viewDir);
    #|    float spec = pow(max(dot(nrm, halfV), 0.0), 36.0) * dayF;
    #|    float wave = 0.5 + 0.5 * sin(v_worldPos.x * 2.1 + v_worldPos.z * 1.7 + u_timeSec * 2.6);
    #|    vec3 skyRefl = mix(vec3(0.18, 0.32, 0.56), vec3(0.58, 0.82, 0.98), dayF);
    #|    lit = mix(lit, skyRefl, fresnel * 0.42) + vec3(0.26, 0.34, 0.42) * wave * 0.14 + vec3(1.0, 0.96, 0.86) * spec * 0.45;
    #|  }
    #|  if (!qaNoBeacon && v_emissive >= 0.20) {
    #|    float pulse = 0.93 + 0.09 * sin(u_timeSec * 2.6 + v_worldPos.x * 0.3 + v_worldPos.z * 0.3);
    #|    vec3 warmGlow = (v_blockId == 10u || v_blockId == 21u) ? vec3(1.18, 1.08, 0.88) : vec3(0.95, 1.18, 1.25);
    #|    vec3 glowBoost = tex.rgb * warmGlow * (1.22 * pulse) * mix(0.88, 1.0, v_ao);
    #|    lit = mix(lit, glowBoost, clamp(v_emissive, 0.0, 0.92));
    #|  }
    #|  float dist = length(v_worldPos - u_camPos);
    #|  float fogF = smoothstep(u_fogRange.x, max(u_fogRange.x + 1.0, u_fogRange.y), dist);
    #|  fragColor = vec4(mix(lit, u_fogColor, fogF), outAlpha);
    #|}
  src
}

///|
/// V3 crossed-quad alpha-cutout flora vertex shader (`32 B/vert`: `pos(3), uv(2), meta(tile, light, emissive)`).
/// Renders Moonflowers, Starroot, and Torches as true crossed billboards over intact solid terrain.
pub fn chunk_cutout_flora_v3_vs() -> String {
  let src =
    #|#version 300 es
    #|precision highp float;
    #|layout(location = 0) in vec3 a_pos;
    #|layout(location = 1) in vec2 a_uv;
    #|layout(location = 2) in vec3 a_meta;
    #|uniform mat4 u_viewProj;
    #|uniform float u_timeSec;
    #|out vec2 v_uv;
    #|out vec3 v_worldPos;
    #|out float v_tile;
    #|out float v_light;
    #|out float v_emissive;
    #|void main() {
    #|  vec3 wp = a_pos;
    #|  if (a_uv.y < 0.5 && a_meta.x > 39.5) {
    #|    float sway = sin(u_timeSec * 2.1 + a_pos.x * 1.3 + a_pos.z * 0.9) * 0.035;
    #|    wp.x += sway;
    #|    wp.z += sway * 0.6;
    #|  }
    #|  v_uv = a_uv;
    #|  v_worldPos = wp;
    #|  v_tile = a_meta.x;
    #|  v_light = a_meta.y;
    #|  v_emissive = a_meta.z;
    #|  gl_Position = u_viewProj * vec4(wp, 1.0);
    #|}
  src
}

///|
/// V3 crossed-quad alpha-cutout flora fragment shader (`tex.a < 0.45 => discard`, emissive glow, fog).
pub fn chunk_cutout_flora_v3_fs() -> String {
  let src =
    #|#version 300 es
    #|precision highp float;
    #|in vec2 v_uv;
    #|in vec3 v_worldPos;
    #|in float v_tile;
    #|in float v_light;
    #|in float v_emissive;
    #|uniform sampler2D u_atlas;
    #|uniform float u_dayFactor;
    #|uniform float u_daylight;
    #|uniform float u_timeSec;
    #|uniform vec3 u_camPos;
    #|uniform vec3 u_fogColor;
    #|uniform vec2 u_fogRange;
    #|out vec4 fragColor;
    #|void main() {
    #|  uint tid = uint(clamp(floor(v_tile + 0.5), 0.0, 63.0));
    #|  float tx = float(tid & 7u);
    #|  float ty = float(tid >> 3u);
    #|  vec2 cellOrigin = vec2(tx, ty) * 0.125 + vec2(0.03125);
    #|  vec2 atlasUv = cellOrigin + clamp(v_uv, 0.004, 0.996) * 0.0625;
    #|  vec4 tex = texture(u_atlas, atlasUv);
    #|  bool qaSolidFlora = (u_dayFactor >= 8.0);
    #|  if (!qaSolidFlora) {
    #|    if (tex.a < 0.45) discard;
    #|  }
    #|  float dayF = clamp(qaSolidFlora ? (u_dayFactor - 10.0) : u_dayFactor, 0.0, 1.0);
    #|  float dayL = clamp(u_daylight, 0.0, 1.0);
    #|  vec3 skyTint = mix(vec3(0.62, 0.78, 1.0), vec3(0.98, 0.99, 1.0), dayF);
    #|  float illum = max(0.28, clamp(v_light, 0.0, 1.0) * max(0.35, dayL));
    #|  vec3 baseRgb = qaSolidFlora ? mix(vec3(0.32, 0.44, 0.58), tex.rgb, tex.a) : tex.rgb;
    #|  vec3 lit = baseRgb * skyTint * illum;
    #|  if (v_emissive > 0.15) {
    #|    float pulse = 0.92 + 0.10 * sin(u_timeSec * 2.8 + v_worldPos.x * 0.7 + v_worldPos.z * 0.7);
    #|    lit = mix(lit, baseRgb * (1.24 * pulse), clamp(v_emissive, 0.0, 0.95));
    #|  }
    #|  float dist = length(v_worldPos - u_camPos);
    #|  float fogF = smoothstep(u_fogRange.x, max(u_fogRange.x + 1.0, u_fogRange.y), dist);
    #|  fragColor = vec4(mix(lit, u_fogColor, fogF), 1.0);
    #|}
  src
}

///|
/// Pure-MoonBit glTF 2.0 vertex shader (`36 B/vert` interleaved `pos/norm/col` + checked `u_model` `mat4` uniform).
pub fn glb_instanced_vs() -> String {
  let src =
    #|#version 300 es
    #|precision highp float;
    #|layout(location = 0) in vec3 a_pos;
    #|layout(location = 1) in vec3 a_norm;
    #|layout(location = 2) in vec3 a_col;
    #|uniform mat4 u_viewProj;
    #|uniform mat4 u_model;
    #|out vec3 v_norm;
    #|out vec3 v_col;
    #|out vec3 v_worldPos;
    #|void main() {
    #|  vec4 wp = u_model * vec4(a_pos, 1.0);
    #|  v_worldPos = wp.xyz;
    #|  v_norm = normalize(mat3(u_model) * a_norm);
    #|  v_col = a_col;
    #|  gl_Position = u_viewProj * wp;
    #|}
  src
}

///|
/// Textured atlas extra-pass vertex shader for water, cutout foliage, dropped items, held items, and crack decals.
pub fn atlas_extra_vs() -> String {
  let src =
    #|#version 300 es
    #|precision highp float;
    #|layout(location = 0) in vec3 a_pos;
    #|layout(location = 1) in vec2 a_uv;
    #|layout(location = 2) in vec3 a_norm;
    #|uniform mat4 u_viewProj;
    #|uniform mat4 u_model;
    #|out vec2 v_uv;
    #|out vec3 v_norm;
    #|out vec3 v_localNorm;
    #|void main() {
    #|  v_uv = a_uv;
    #|  v_localNorm = a_norm;
    #|  v_norm = normalize(mat3(u_model) * a_norm);
    #|  gl_Position = u_viewProj * (u_model * vec4(a_pos, 1.0));
    #|}
  src
}

///|
/// Textured atlas extra-pass fragment shader sampling `u_atlas` with per-face `(top, side, bottom)` tile rects.
pub fn atlas_extra_fs() -> String {
  let src =
    #|#version 300 es
    #|precision highp float;
    #|in vec2 v_uv;
    #|in vec3 v_norm;
    #|in vec3 v_localNorm;
    #|uniform sampler2D u_atlas;
    #|uniform vec4 u_tileRect;
    #|uniform vec4 u_topTileRect;
    #|uniform vec4 u_bottomTileRect;
    #|uniform vec4 u_tint;
    #|uniform float u_daylight;
    #|uniform float u_alphaCutout;
    #|out vec4 fragColor;
    #|void main() {
    #|  vec4 rect = (v_localNorm.y > 0.5) ? u_topTileRect : (v_localNorm.y < -0.5) ? u_bottomTileRect : u_tileRect;
    #|  vec2 uv = rect.xy + clamp(v_uv, 0.002, 0.998) * rect.zw;
    #|  vec4 tex = texture(u_atlas, uv);
    #|  if (u_alphaCutout > 0.5 && tex.a < 0.5) discard;
    #|  vec3 n = normalize(v_norm);
    #|  float ndotl = max(dot(n, normalize(vec3(0.42, 0.84, 0.34))), 0.0);
    #|  float hemi = mix(0.84, 1.06, n.y * 0.5 + 0.5);
    #|  float dayL = clamp(u_daylight, 0.0, 1.0);
    #|  float lit = (mix(0.34, 0.48, dayL) * hemi) + ndotl * 0.56 * mix(0.42, 1.0, dayL);
    #|  fragColor = vec4(tex.rgb * u_tint.rgb * lit, tex.a * u_tint.a);
    #|}
  src
}

///|
/// Instanced pure-MoonBit glTF 2.0 fragment shader with hemisphere + directional + Fresnel rim lighting and fog.
pub fn glb_instanced_fs() -> String {
  let src =
    #|#version 300 es
    #|precision highp float;
    #|in vec3 v_norm;
    #|in vec3 v_col;
    #|in vec3 v_worldPos;
    #|uniform vec3 u_sunDir;
    #|uniform float u_daylight;
    #|uniform float u_emissiveBoost;
    #|uniform vec3 u_camPos;
    #|uniform vec3 u_fogColor;
    #|uniform vec2 u_fogRange;
    #|uniform vec3 u_glowCut;
    #|out vec4 fragColor;
    #|void main() {
    #|  vec3 n = normalize(v_norm + vec3(0.0, 1e-4, 0.0));
    #|  vec3 sunDirN = normalize(u_sunDir + vec3(0.0, 1e-4, 0.0));
    #|  vec3 viewDir = normalize(u_camPos - v_worldPos);
    #|  float dayL = clamp(u_daylight, 0.0, 1.0);
    #|  float ndotl = max(dot(n, sunDirN), 0.0);
    #|  float fill = max(dot(n, normalize(vec3(-0.45, 0.35, -0.60))), 0.0);
    #|  float rim = pow(1.0 - max(dot(n, viewDir), 0.0), 2.4);
    #|  vec3 hemiAmb = mix(vec3(0.24, 0.28, 0.36), vec3(0.46, 0.52, 0.62), n.y * 0.5 + 0.5) * mix(0.55, 1.0, dayL);
    #|  vec3 direct = (vec3(0.98, 0.95, 0.88) * ndotl * 0.72 + vec3(0.55, 0.68, 0.90) * fill * 0.24) * mix(0.40, 1.0, dayL);
    #|  vec3 lit = v_col * (hemiAmb + direct) + v_col * rim * 0.14;
    #|  if (u_emissiveBoost > 0.20) {
    #|    float facet = 0.58 + 0.42 * ndotl + 0.16 * fill;
    #|    vec3 core = v_col * facet * (0.95 + 0.35 * u_emissiveBoost);
    #|    vec3 halo = mix(v_col, vec3(1.0, 0.98, 0.92), 0.45) * rim * 0.68 * u_emissiveBoost;
    #|    lit = mix(lit, core + halo, clamp(u_emissiveBoost, 0.0, 0.92));
    #|  }
    #|  float dist = length(v_worldPos - u_camPos);
    #|  float fogF = smoothstep(u_fogRange.x, max(u_fogRange.x + 1.0, u_fogRange.y), dist);
    #|  // u_glowCut is the share of each channel removed; the default 0 changes nothing.
    #|  // The additive Moonglow tail pass uses it to tint and fade a segment.
    #|  fragColor = vec4(mix(lit, u_fogColor, fogF) * (vec3(1.0) - clamp(u_glowCut, 0.0, 1.0)), 1.0);
    #|}
  src
}

///|
/// Fullscreen triangle bloom composite vertex shader (`SWB3-016`, `SWB3-017`).
pub fn bloom_composite_vs() -> String {
  let src =
    #|#version 300 es
    #|precision highp float;
    #|out vec2 v_uv;
    #|void main() {
    #|  vec2 pos = vec2((gl_VertexID == 1) ? 3.0 : -1.0, (gl_VertexID == 2) ? 3.0 : -1.0);
    #|  v_uv = pos * 0.5 + 0.5;
    #|  gl_Position = vec4(pos, 0.0, 1.0);
    #|}
  src
}

///|
/// Fullscreen 5-tap bloom composite fragment shader (`0.85` luminance threshold, `SC3-D-008`, `SWB3-076`).
pub fn bloom_composite_fs() -> String {
  let src =
    #|#version 300 es
    #|precision highp float;
    #|in vec2 v_uv;
    #|uniform sampler2D u_bloomTex;
    #|uniform vec2 u_texelSize;
    #|uniform float u_intensity;
    #|out vec4 fragColor;
    #|vec3 extractBright(vec2 uv) {
    #|  vec3 s = texture(u_bloomTex, uv).rgb;
    #|  float luma = dot(s, vec3(0.2126, 0.7152, 0.0722));
    #|  float knee = smoothstep(0.80, 0.90, luma) * step(0.85, luma);
    #|  return s * knee;
    #|}
    #|void main() {
    #|  vec3 c = extractBright(v_uv) * 0.36;
    #|  c += extractBright(v_uv + vec2(u_texelSize.x, 0.0)) * 0.16;
    #|  c += extractBright(v_uv - vec2(u_texelSize.x, 0.0)) * 0.16;
    #|  c += extractBright(v_uv + vec2(0.0, u_texelSize.y)) * 0.16;
    #|  c += extractBright(v_uv - vec2(0.0, u_texelSize.y)) * 0.16;
    #|  fragColor = vec4(c * u_intensity, 1.0);
    #|}
  src
}

///|
/// Canonical catalog of all 10 WebGL2 shader programs and their exact checked uniform lists (`SWB3-076`).
pub fn render_program_catalog() -> Array[RenderProgramDef] {
  [
    {
      id: RenderProgramId::Sky,
      label: "sky",
      vertex_source: @render_sky.sky_vertex_shader(),
      fragment_source: @render_sky.sky_fragment_shader(),
      uniforms: [
        "u_invViewProj", "u_sunDir", "u_dayFactor", "u_lunarPhase",
        "u_nightBrightness", "u_timeSec", "u_inWater",
      ],
    },
    {
      id: RenderProgramId::ChunkOpaque,
      label: "chunk_opaque",
      vertex_source: @render_sky.terrain_vertex_shader(),
      fragment_source: @render_sky.terrain_fragment_shader(),
      uniforms: [
        "u_viewProj", "u_camPos", "u_atlas", "u_dayFactor", "u_daylight",
        "u_sunDir", "u_fogColor", "u_fogRange", "u_inWater", "u_timeSec",
        "u_atlasParams",
      ],
    },
    {
      id: RenderProgramId::ChunkCutout,
      label: "chunk_cutout",
      vertex_source: chunk_cutout_flora_v3_vs(),
      fragment_source: chunk_cutout_flora_v3_fs(),
      uniforms: [
        "u_viewProj", "u_atlas", "u_dayFactor", "u_daylight", "u_timeSec",
        "u_camPos", "u_fogColor", "u_fogRange",
      ],
    },
    {
      id: RenderProgramId::ChunkPackedV3,
      label: "chunk_packed_v3",
      vertex_source: packed_terrain_v3_vs(),
      fragment_source: packed_terrain_v3_fs(),
      uniforms: [
        "u_viewProj", "u_subchunkOrigin", "u_atlas", "u_sunDir", "u_dayFactor",
        "u_daylight", "u_timeSec", "u_camPos", "u_fogColor", "u_fogRange",
        "u_passMode",
      ],
    },
    {
      id: RenderProgramId::Water,
      label: "water_glass",
      vertex_source: @render_sky.glass_vertex_shader(),
      fragment_source: @render_sky.glass_fragment_shader(),
      uniforms: [
        "u_viewProj", "u_camPos", "u_atlas", "u_dayFactor", "u_daylight",
        "u_sunDir", "u_fogColor", "u_fogRange", "u_inWater", "u_timeSec",
        "u_passMode", "u_atlasParams",
      ],
    },
    {
      id: RenderProgramId::CrackDecal,
      label: "crack_decal",
      vertex_source: @render_sky.crack_overlay_vertex_shader(),
      fragment_source: @render_sky.crack_overlay_fragment_shader(),
      uniforms: [
        "u_viewProj", "u_camPos", "u_atlas", "u_dayFactor", "u_daylight",
        "u_sunDir", "u_fogColor", "u_fogRange", "u_inWater", "u_timeSec",
        "u_passMode", "u_atlasParams",
      ],
    },
    {
      id: RenderProgramId::GlbInstanced,
      label: "glb_instanced",
      vertex_source: glb_instanced_vs(),
      fragment_source: glb_instanced_fs(),
      uniforms: [
        "u_viewProj", "u_model", "u_sunDir", "u_daylight", "u_emissiveBoost",
        "u_camPos", "u_fogColor", "u_fogRange", "u_glowCut",
      ],
    },
    {
      id: RenderProgramId::AtlasExtra,
      label: "atlas_extra",
      vertex_source: atlas_extra_vs(),
      fragment_source: atlas_extra_fs(),
      uniforms: [
        "u_viewProj", "u_model", "u_atlas", "u_tileRect", "u_topTileRect",
        "u_bottomTileRect", "u_tint", "u_daylight", "u_alphaCutout",
      ],
    },
    {
      id: RenderProgramId::Mob,
      label: "mob",
      vertex_source: @render_sky.entities_mob_vertex_shader(),
      fragment_source: @render_sky.entities_mob_fragment_shader(),
      uniforms: [
        "u_viewProj", "u_camPos", "u_daylight", "u_fogColor", "u_fogRange",
        "u_inWater",
      ],
    },
    {
      id: RenderProgramId::Item,
      label: "item",
      vertex_source: @render_sky.entities_item_vertex_shader(),
      fragment_source: @render_sky.entities_item_fragment_shader(),
      uniforms: [
        "u_viewProj", "u_camPos", "u_atlas", "u_atlasParams", "u_daylight",
        "u_fogColor", "u_fogRange", "u_inWater",
      ],
    },
    {
      id: RenderProgramId::Gear,
      label: "gear",
      vertex_source: @render_sky.viewmodel_vertex_shader(),
      fragment_source: @render_sky.viewmodel_fragment_shader(),
      uniforms: [
        "u_viewProj", "u_camPos", "u_atlas", "u_dayFactor", "u_daylight",
        "u_sunDir", "u_fogColor", "u_fogRange", "u_inWater", "u_timeSec",
        "u_passMode", "u_atlasParams",
      ],
    },
    {
      id: RenderProgramId::Particle,
      label: "particle",
      vertex_source: @render_sky.particle_vertex_shader(),
      fragment_source: @render_sky.particle_fragment_shader(),
      uniforms: ["u_viewProj", "u_offset", "u_scale", "u_rot", "u_color"],
    },
    {
      id: RenderProgramId::BloomComposite,
      label: "bloom_composite",
      vertex_source: bloom_composite_vs(),
      fragment_source: bloom_composite_fs(),
      uniforms: ["u_bloomTex", "u_texelSize", "u_intensity"],
    },
  ]
}
