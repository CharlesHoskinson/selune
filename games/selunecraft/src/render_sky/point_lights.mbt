///|
/// Early-Z-safe forward dynamic point lights (`SC3-B-007`) and packed 8-byte
/// terrain vertex decoding shader (`SC3-B-004`) for SelûneCraft v3.

///|
pub const MAX_DYNAMIC_POINT_LIGHTS : Int32 = 16

///|
#derive(Eq, Debug)
pub(all) struct DynamicPointLight {
  x : Double
  y : Double
  z : Double
  radius : Double
  r : Double
  g : Double
  b : Double
  intensity : Double
}

///|
fn clamp_point_light_cap(max_lights : Int32) -> Int32 {
  if max_lights < 1 {
    1
  } else if max_lights > MAX_DYNAMIC_POINT_LIGHTS {
    MAX_DYNAMIC_POINT_LIGHTS
  } else {
    max_lights
  }
}

///|
/// Generates a valid WebGL2 `#version 300 es` forward-pass fragment shader that
/// shades up to `max_lights` (clamped to `1..=16`) dynamic point lights with
/// smooth quadratic distance attenuation and ZERO `gl_FragDepth` writes (Early-Z safe).
pub fn point_light_glsl(max_lights : Int32) -> String {
  let n = clamp_point_light_cap(max_lights).to_string()
  let sb = StringBuilder()
  sb.write_string("#version 300 es\n")
  sb.write_string("precision highp float;\n")
  sb.write_string("in vec3 v_worldPos;\n")
  sb.write_string("in vec3 v_worldNormal;\n")
  sb.write_string("in vec2 v_uv;\n")
  sb.write_string("in float v_tile;\n")
  sb.write_string("in float v_shade;\n")
  sb.write_string("in float v_ao;\n")
  sb.write_string("in float v_emissive;\n")
  sb.write_string("in float v_blockLight;\n")
  sb.write_string("in float v_skyLight;\n")
  sb.write_string("in float v_pass;\n")
  sb.write_string("in float v_dist;\n\n")
  sb.write_string("uniform int u_pointLightCount;\n")
  sb.write_string("uniform vec4 u_pointLightPosRadius[")
  sb.write_string(n)
  sb.write_string("];\n")
  sb.write_string("uniform vec4 u_pointLightColorIntensity[")
  sb.write_string(n)
  sb.write_string("];\n")
  sb.write_string("uniform vec3 u_baseAlbedo;\n")
  sb.write_string("uniform float u_daylight;\n\n")
  sb.write_string("out vec4 fragColor;\n\n")
  sb.write_string("vec3 evalPointLights(vec3 worldPos, vec3 worldNormal) {\n")
  sb.write_string("  vec3 nrm = normalize(worldNormal);\n")
  sb.write_string("  vec3 accum = vec3(0.0);\n")
  sb.write_string("  for (int i = 0; i < ")
  sb.write_string(n)
  sb.write_string("; i++) {\n")
  sb.write_string("    if (i >= u_pointLightCount) {\n")
  sb.write_string("      break;\n")
  sb.write_string("    }\n")
  sb.write_string("    vec4 pr = u_pointLightPosRadius[i];\n")
  sb.write_string("    vec4 ci = u_pointLightColorIntensity[i];\n")
  sb.write_string("    vec3 toLight = pr.xyz - worldPos;\n")
  sb.write_string("    float radius = max(pr.w, 0.001);\n")
  sb.write_string("    float dist = length(toLight);\n")
  sb.write_string("    if (dist < radius) {\n")
  sb.write_string("      vec3 ldir = toLight / max(dist, 0.0001);\n")
  sb.write_string("      float ndl = max(dot(nrm, ldir), 0.0);\n")
  sb.write_string("      float falloff = clamp(1.0 - dist / radius, 0.0, 1.0);\n")
  sb.write_string("      float atten = (falloff * falloff) / (1.0 + dist * dist * 0.25);\n")
  sb.write_string("      accum += ci.rgb * (ci.w * atten * (0.25 + 0.75 * ndl));\n")
  sb.write_string("    }\n")
  sb.write_string("  }\n")
  sb.write_string("  return accum;\n")
  sb.write_string("}\n\n")
  sb.write_string("void main() {\n")
  sb.write_string("  float skyTerm = (v_skyLight / 15.0) * max(u_daylight, 0.055);\n")
  sb.write_string("  float blkTerm = v_blockLight / 15.0;\n")
  sb.write_string("  vec3 ambient = vec3(max(skyTerm, blkTerm)) * v_shade * v_ao;\n")
  sb.write_string("  vec3 dynLight = evalPointLights(v_worldPos, v_worldNormal);\n")
  sb.write_string("  vec3 lit = u_baseAlbedo * (ambient + dynLight + vec3(v_emissive * 0.85));\n")
  sb.write_string("  fragColor = vec4(lit, 1.0);\n")
  sb.write_string("}\n")
  sb.to_string()
}

///|
/// Generates the WebGL2 `#version 300 es` terrain vertex shader decoding
/// `in uvec2 a_packed;` using the exact `SC3-B-004` 8-byte bit layout.
pub fn packed_terrain_vertex_glsl() -> String {
  let src =
    #|#version 300 es
    #|precision highp float;
    #|precision highp int;
    #|layout(location = 0) in uvec2 a_packed;
    #|
    #|uniform mat4 u_viewProj;
    #|uniform vec3 u_subchunkOrigin;
    #|uniform vec3 u_camPos;
    #|
    #|out vec3 v_worldPos;
    #|out vec3 v_worldNormal;
    #|out vec2 v_uv;
    #|out float v_tile;
    #|out float v_shade;
    #|out float v_ao;
    #|out float v_emissive;
    #|out float v_blockLight;
    #|out float v_skyLight;
    #|out float v_pass;
    #|out float v_dist;
    #|
    #|const vec3 FACE_NORMALS[6] = vec3[6](
    #|  vec3( 1.0,  0.0,  0.0),
    #|  vec3(-1.0,  0.0,  0.0),
    #|  vec3( 0.0,  1.0,  0.0),
    #|  vec3( 0.0, -1.0,  0.0),
    #|  vec3( 0.0,  0.0,  1.0),
    #|  vec3( 0.0,  0.0, -1.0)
    #|);
    #|const float FACE_SHADES[6] = float[6](0.80, 0.80, 1.00, 0.55, 0.88, 0.88);
    #|const float AO_CURVE[4] = float[4](0.45, 0.65, 0.82, 1.00);
    #|
    #|void main() {
    #|  uint w0 = a_packed.x;
    #|  uint w1 = a_packed.y;
    #|  float lx = float(w0 & 31u);
    #|  float ly = float((w0 >> 5u) & 31u);
    #|  float lz = float((w0 >> 10u) & 31u);
    #|  uint normalIdx = min((w0 >> 15u) & 7u, 5u);
    #|  uint aoIdx = (w0 >> 18u) & 3u;
    #|  float u = float((w0 >> 20u) & 31u);
    #|  float v = float((w0 >> 25u) & 31u);
    #|  float emissive = float((w0 >> 30u) & 1u);
    #|
    #|  float tile = float(w1 & 4095u);
    #|  float blockLight = float((w1 >> 12u) & 15u);
    #|  float skyLight = float((w1 >> 16u) & 15u);
    #|  float passId = float((w1 >> 20u) & 3u);
    #|
    #|  vec3 worldPos = u_subchunkOrigin + vec3(lx, ly, lz);
    #|  v_worldPos = worldPos;
    #|  v_worldNormal = FACE_NORMALS[normalIdx];
    #|  v_uv = vec2(u, v);
    #|  v_tile = tile;
    #|  v_shade = FACE_SHADES[normalIdx];
    #|  v_ao = AO_CURVE[aoIdx];
    #|  v_emissive = emissive;
    #|  v_blockLight = blockLight;
    #|  v_skyLight = skyLight;
    #|  v_pass = passId;
    #|  v_dist = length(worldPos - u_camPos);
    #|  gl_Position = u_viewProj * vec4(worldPos, 1.0);
    #|}
    #|
  src
}

///|
/// Static Early-Z safety validator (`SC3-B-007`): validates GLSL ES 3.00 fragment
/// syntax and rejects any active (non-comment) write or reference to `gl_FragDepth`.
pub fn check_early_z_safe(fragment_source : String) -> ShaderCheckResult {
  let base = validate_shader_source(fragment_source, Fragment)
  let errors : Array[String] = []
  for e in base.errors {
    errors.push(e)
  }
  let (stripped, _) = strip_glsl_comments(fragment_source)
  if stripped.contains("gl_FragDepth") {
    errors.push("Early-Z violation: fragment shader writes 'gl_FragDepth'")
  }
  { ok: errors.length() == 0, errors }
}

///|
/// Pure-MoonBit reference evaluator matching `evalPointLights` in `point_light_glsl`
/// for up to `MAX_DYNAMIC_POINT_LIGHTS` (16) dynamic point lights.
pub fn evaluate_point_lights(
  lights : Array[DynamicPointLight],
  px : Double,
  py : Double,
  pz : Double,
  nx : Double,
  ny : Double,
  nz : Double,
) -> (Double, Double, Double) {
  let nlen = (nx * nx + ny * ny + nz * nz).sqrt()
  let (nnx, nny, nnz) = if nlen > 1.0e-9 {
    (nx / nlen, ny / nlen, nz / nlen)
  } else {
    (0.0, 1.0, 0.0)
  }
  let mut ar = 0.0
  let mut ag = 0.0
  let mut ab = 0.0
  let count = if lights.length() > MAX_DYNAMIC_POINT_LIGHTS {
    MAX_DYNAMIC_POINT_LIGHTS
  } else {
    lights.length()
  }
  for i = 0; i < count; i = i + 1 {
    let l = lights[i]
    let radius = if l.radius > 0.001 { l.radius } else { 0.001 }
    let dx = l.x - px
    let dy = l.y - py
    let dz = l.z - pz
    let dist = (dx * dx + dy * dy + dz * dz).sqrt()
    if dist < radius {
      let inv_d = 1.0 / (if dist > 0.0001 { dist } else { 0.0001 })
      let dot_v = nnx * (dx * inv_d) + nny * (dy * inv_d) + nnz * (dz * inv_d)
      let ndl = if dot_v > 0.0 { dot_v } else { 0.0 }
      let raw_t = 1.0 - dist / radius
      let falloff = if raw_t < 0.0 {
        0.0
      } else if raw_t > 1.0 {
        1.0
      } else {
        raw_t
      }
      let atten = falloff * falloff / (1.0 + dist * dist * 0.25)
      let scale = l.intensity * atten * (0.25 + 0.75 * ndl)
      ar = ar + l.r * scale
      ag = ag + l.g * scale
      ab = ab + l.b * scale
    }
  }
  (ar, ag, ab)
}
