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
/// V3 packed 8-byte `uvec2` terrain vertex shader (`SC3-B-004`, `SWB3-013`, `#261` 31-block palette).
pub fn packed_terrain_v3_vs() -> String {
  let src =
    #|#version 300 es
    #|precision highp float;
    #|layout(location = 0) in uvec2 a_packed;
    #|uniform mat4 u_viewProj;
    #|uniform vec3 u_subchunkOrigin;
    #|out vec3 v_color;
    #|out vec3 v_worldPos;
    #|out float v_light;
    #|out float v_emissive;
    #|out float v_isGrassSide;
    #|vec3 blockBaseColor(uint tile, uint nIdx) {
    #|  if (tile == 1u) return (nIdx == 2u) ? vec3(0.32, 0.67, 0.29) : vec3(0.50, 0.36, 0.23);
    #|  if (tile == 2u) return vec3(0.50, 0.35, 0.22);
    #|  if (tile == 3u) return vec3(0.52, 0.54, 0.58);
    #|  if (tile == 4u) return vec3(0.84, 0.78, 0.56);
    #|  if (tile == 5u) return vec3(0.18, 0.50, 0.80);
    #|  if (tile == 6u) return (nIdx == 2u || nIdx == 3u) ? vec3(0.58, 0.44, 0.28) : vec3(0.41, 0.28, 0.16);
    #|  if (tile == 7u) return vec3(0.21, 0.53, 0.23);
    #|  if (tile == 8u) return vec3(0.86, 0.89, 0.94);
    #|  if (tile == 9u) return vec3(0.76, 0.88, 0.94);
    #|  if (tile == 10u) return vec3(0.98, 0.86, 0.48);
    #|  if (tile == 11u) return vec3(0.52, 0.86, 0.98);
    #|  if (tile == 12u) return vec3(0.22, 0.23, 0.26);
    #|  if (tile == 13u) return vec3(0.47, 0.48, 0.51);
    #|  if (tile == 14u) return vec3(0.66, 0.50, 0.31);
    #|  if (tile == 15u) return vec3(0.34, 0.36, 0.39);
    #|  if (tile == 16u) return vec3(0.64, 0.56, 0.49);
    #|  if (tile == 17u) return vec3(0.56, 0.68, 0.82);
    #|  if (tile == 18u) return vec3(0.62, 0.43, 0.26);
    #|  if (tile == 19u) return vec3(0.45, 0.46, 0.50);
    #|  if (tile == 20u) return vec3(0.65, 0.47, 0.24);
    #|  if (tile == 21u) return vec3(1.00, 0.82, 0.36);
    #|  if (tile == 22u) return vec3(0.56, 0.38, 0.21);
    #|  if (tile == 23u) return vec3(0.91, 0.94, 0.97);
    #|  if (tile == 24u) return vec3(0.48, 0.46, 0.49);
    #|  if (tile == 25u) return vec3(0.28, 0.50, 0.44);
    #|  if (tile == 26u) return vec3(0.78, 0.52, 0.36);
    #|  if (tile == 27u) return vec3(0.84, 0.84, 0.76);
    #|  if (tile == 28u) return vec3(0.24, 0.64, 0.38);
    #|  if (tile == 29u) return vec3(0.82, 0.88, 0.98);
    #|  if (tile == 30u) return vec3(0.56, 0.88, 0.72);
    #|  if (tile == 31u) return vec3(0.88, 0.94, 0.98);
    #|  return vec3(0.58, 0.60, 0.64);
    #|}
    #|void main() {
    #|  uint w0 = a_packed.x;
    #|  uint w1 = a_packed.y;
    #|  vec3 localPos = vec3(float(w0 & 31u), float((w0 >> 5u) & 31u), float((w0 >> 10u) & 31u));
    #|  uint nIdx = (w0 >> 15u) & 7u;
    #|  uint ao = (w0 >> 18u) & 3u;
    #|  uint tile = w1 & 4095u;
    #|  uint bLight = (w1 >> 12u) & 15u;
    #|  uint sLight = (w1 >> 16u) & 15u;
    #|  float shade = (nIdx == 2u) ? 1.0 : (nIdx == 3u) ? 0.55 : (nIdx <= 1u) ? 0.82 : 0.74;
    #|  float aoF = 1.0 - float(ao) * 0.16;
    #|  v_light = max(float(bLight), float(sLight)) / 15.0 * shade * aoF;
    #|  v_emissive = (tile == 10u || tile == 11u || tile == 21u || tile == 28u || tile == 31u) ? 1.0 : 0.0;
    #|  v_isGrassSide = (tile == 1u && nIdx != 2u && nIdx != 3u) ? 1.0 : 0.0;
    #|  v_color = blockBaseColor(tile, nIdx);
    #|  vec3 worldPos = u_subchunkOrigin + localPos;
    #|  v_worldPos = worldPos;
    #|  gl_Position = u_viewProj * vec4(worldPos, 1.0);
    #|}
  src
}

///|
/// V3 packed terrain fragment shader with micro-grain, grass top-lip, directional/AO/moonlight, and fog (`#261`).
pub fn packed_terrain_v3_fs() -> String {
  let src =
    #|#version 300 es
    #|precision highp float;
    #|in vec3 v_color;
    #|in vec3 v_worldPos;
    #|in float v_light;
    #|in float v_emissive;
    #|in float v_isGrassSide;
    #|uniform float u_daylight;
    #|uniform vec3 u_camPos;
    #|uniform vec3 u_fogColor;
    #|uniform vec2 u_fogRange;
    #|out vec4 fragColor;
    #|void main() {
    #|  vec3 cell = fract(v_worldPos + 1e-4);
    #|  vec3 px = floor(cell * 8.0);
    #|  float grain = fract(sin(dot(px + floor(v_worldPos), vec3(12.9898, 78.233, 37.719))) * 43758.5453);
    #|  vec3 baseCol = v_color;
    #|  if (v_isGrassSide > 0.5 && cell.y > 0.78) {
    #|    baseCol = vec3(0.32, 0.67, 0.29);
    #|  }
    #|  float bevel = (min(min(cell.x, 1.0 - cell.x), min(cell.z, 1.0 - cell.z)) < 0.035 || min(cell.y, 1.0 - cell.y) < 0.035) ? 0.92 : 1.0;
    #|  baseCol *= (0.91 + 0.16 * grain) * bevel;
    #|  float ambient = mix(0.24, 0.34, clamp(u_daylight, 0.0, 1.0));
    #|  float direct = v_light * mix(0.32, 1.0, clamp(u_daylight, 0.0, 1.0));
    #|  vec3 nightTint = mix(vec3(0.76, 0.84, 1.0), vec3(1.0), clamp(u_daylight, 0.0, 1.0));
    #|  vec3 lit = baseCol * max(ambient, direct) * nightTint;
    #|  if (v_emissive > 0.5) {
    #|    lit = max(lit, baseCol * 0.95);
    #|  }
    #|  float dist = length(v_worldPos - u_camPos);
    #|  float fogF = clamp((dist - u_fogRange.x) / max(1.0, u_fogRange.y - u_fogRange.x), 0.0, 1.0);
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
    #|void main() {
    #|  v_uv = a_uv;
    #|  v_norm = normalize(mat3(u_model) * a_norm);
    #|  gl_Position = u_viewProj * (u_model * vec4(a_pos, 1.0));
    #|}
  src
}

///|
/// Textured atlas extra-pass fragment shader sampling `u_atlas` with tile rect, tint, daylight, and alpha cutout.
pub fn atlas_extra_fs() -> String {
  let src =
    #|#version 300 es
    #|precision highp float;
    #|in vec2 v_uv;
    #|in vec3 v_norm;
    #|uniform sampler2D u_atlas;
    #|uniform vec4 u_tileRect;
    #|uniform vec4 u_tint;
    #|uniform float u_daylight;
    #|uniform float u_alphaCutout;
    #|out vec4 fragColor;
    #|void main() {
    #|  vec2 uv = u_tileRect.xy + v_uv * u_tileRect.zw;
    #|  vec4 tex = texture(u_atlas, uv);
    #|  if (u_alphaCutout > 0.5 && tex.a < 0.5) discard;
    #|  float ndotl = max(dot(normalize(v_norm), normalize(vec3(0.42, 0.84, 0.34))), 0.0);
    #|  float lit = mix(0.32, 0.45, clamp(u_daylight, 0.0, 1.0)) + ndotl * 0.55 * mix(0.4, 1.0, clamp(u_daylight, 0.0, 1.0));
    #|  fragColor = vec4(tex.rgb * u_tint.rgb * lit, tex.a * u_tint.a);
    #|}
  src
}

///|
/// Instanced pure-MoonBit glTF 2.0 fragment shader with directional lighting, emissive boost, and fog.
pub fn glb_instanced_fs() -> String {
  let src =
    #|#version 300 es
    #|precision highp float;
    #|in vec3 v_norm;
    #|in vec3 v_col;
    #|in vec3 v_worldPos;
    #|uniform float u_daylight;
    #|uniform float u_emissiveBoost;
    #|uniform vec3 u_camPos;
    #|uniform vec3 u_fogColor;
    #|uniform vec2 u_fogRange;
    #|out vec4 fragColor;
    #|void main() {
    #|  vec3 lightDir = normalize(vec3(0.42, 0.84, 0.34));
    #|  float ndotl = max(dot(normalize(v_norm), lightDir), 0.0);
    #|  float amb = mix(0.28, 0.42, clamp(u_daylight, 0.0, 1.0));
    #|  vec3 lit = v_col * max(amb + ndotl * 0.65 * mix(0.38, 1.0, clamp(u_daylight, 0.0, 1.0)), u_emissiveBoost);
    #|  float dist = length(v_worldPos - u_camPos);
    #|  float fogF = clamp((dist - u_fogRange.x) / max(1.0, u_fogRange.y - u_fogRange.x), 0.0, 1.0);
    #|  fragColor = vec4(mix(lit, u_fogColor, fogF), 1.0);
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
      vertex_source: @render_sky.cutout_vertex_shader(),
      fragment_source: @render_sky.cutout_fragment_shader(),
      uniforms: [
        "u_viewProj", "u_camPos", "u_atlas", "u_dayFactor", "u_daylight",
        "u_sunDir", "u_fogColor", "u_fogRange", "u_inWater", "u_timeSec",
        "u_passMode", "u_atlasParams",
      ],
    },
    {
      id: RenderProgramId::ChunkPackedV3,
      label: "chunk_packed_v3",
      vertex_source: packed_terrain_v3_vs(),
      fragment_source: packed_terrain_v3_fs(),
      uniforms: [
        "u_viewProj", "u_subchunkOrigin", "u_daylight", "u_camPos",
        "u_fogColor", "u_fogRange",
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
        "u_viewProj", "u_model", "u_daylight", "u_emissiveBoost", "u_camPos",
        "u_fogColor", "u_fogRange",
      ],
    },
    {
      id: RenderProgramId::AtlasExtra,
      label: "atlas_extra",
      vertex_source: atlas_extra_vs(),
      fragment_source: atlas_extra_fs(),
      uniforms: [
        "u_viewProj", "u_model", "u_atlas", "u_tileRect", "u_tint",
        "u_daylight", "u_alphaCutout",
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
