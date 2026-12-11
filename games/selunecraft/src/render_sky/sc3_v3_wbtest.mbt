///|
test "SC3-B-007 point_light_glsl generates valid WebGL2 Early-Z-safe forward shader up to 16 lights" {
  assert_eq(MAX_DYNAMIC_POINT_LIGHTS, 16)
  let fs = point_light_glsl(MAX_DYNAMIC_POINT_LIGHTS)
  assert_true(fs.has_prefix("#version 300 es\n"))
  assert_true(fs.contains("u_pointLightPosRadius[16]"))
  assert_true(fs.contains("u_pointLightColorIntensity[16]"))
  assert_true(fs.contains("u_pointLightCount"))
  assert_false(fs.contains("gl_FragDepth"))

  let syntax = validate_shader_source(fs, Fragment)
  assert_true(syntax.ok)
  assert_eq(syntax.errors.length(), 0)

  let ez = check_early_z_safe(fs)
  assert_true(ez.ok)
  assert_eq(ez.errors.length(), 0)

  // Clamping boundaries: 0 clamps to 1, >16 clamps to 16
  let fs_min = point_light_glsl(0)
  assert_true(fs_min.contains("u_pointLightPosRadius[1]"))
  assert_true(check_early_z_safe(fs_min).ok)

  let fs_max = point_light_glsl(64)
  assert_true(fs_max.contains("u_pointLightPosRadius[16]"))
  assert_true(check_early_z_safe(fs_max).ok)
}

///|
test "SC3-B-007 packed_terrain_vertex_glsl decodes uvec2 a_packed and links with point_light_glsl" {
  let vs = packed_terrain_vertex_glsl()
  assert_true(vs.has_prefix("#version 300 es\n"))
  assert_true(vs.contains("in uvec2 a_packed;"))
  assert_true(vs.contains("(w0 & 31u)"))
  assert_true(vs.contains("(w0 >> 5u) & 31u"))
  assert_true(vs.contains("(w0 >> 10u) & 31u"))
  assert_true(vs.contains("(w0 >> 15u) & 7u"))
  assert_true(vs.contains("(w0 >> 18u) & 3u"))
  assert_true(vs.contains("(w0 >> 20u) & 31u"))
  assert_true(vs.contains("(w0 >> 25u) & 31u"))
  assert_true(vs.contains("(w0 >> 30u) & 1u"))
  assert_true(vs.contains("(w1 & 4095u)"))
  assert_true(vs.contains("(w1 >> 12u) & 15u"))
  assert_true(vs.contains("(w1 >> 16u) & 15u"))
  assert_true(vs.contains("(w1 >> 20u) & 3u"))

  let vs_res = validate_shader_source(vs, Vertex)
  assert_true(vs_res.ok)

  let fs = point_light_glsl(MAX_DYNAMIC_POINT_LIGHTS)
  let prog : ShaderProgramSpec = {
    id: Terrain,
    name: "packed_terrain_point_lights",
    pass_index: 1,
    pass_mode: PASS_MODE_SOLID,
    vertex_source: vs,
    fragment_source: fs,
    required_uniforms: [
      "u_viewProj", "u_subchunkOrigin", "u_pointLightCount", "u_baseAlbedo",
    ],
  }
  let prog_res = validate_shader_program(prog)
  assert_true(prog_res.ok)
  assert_eq(prog_res.errors.length(), 0)
}

///|
test "SC3-B-007 16 dynamic point lights change shaded sample when one light is removed" {
  let lights16 : Array[DynamicPointLight] = []
  for i = 0; i < 16; i = i + 1 {
    lights16.push({
      x: i.to_double() * 0.5,
      y: 2.0,
      z: 0.0,
      radius: 12.0,
      r: 1.0,
      g: 0.85,
      b: 0.55,
      intensity: 1.0,
    })
  }
  let lights15 : Array[DynamicPointLight] = []
  for i = 0; i < 15; i = i + 1 {
    lights15.push(lights16[i])
  }
  let (r16, g16, b16) = evaluate_point_lights(
    lights16, 7.5, 0.0, 0.0, 0.0, 1.0, 0.0,
  )
  let (r15, g15, b15) = evaluate_point_lights(
    lights15, 7.5, 0.0, 0.0, 0.0, 1.0, 0.0,
  )
  assert_true(r16 > r15)
  assert_true(g16 > g15)
  assert_true(b16 > b15)

  // Beyond radius produces zero contribution
  let (rz, gz, bz) = evaluate_point_lights(
    lights16, 100.0, 0.0, 0.0, 0.0, 1.0, 0.0,
  )
  assert_eq(rz, 0.0)
  assert_eq(gz, 0.0)
  assert_eq(bz, 0.0)
}

///|
test "SC3-B-007 negative control rejects fragment shader variant writing gl_FragDepth" {
  let bad_fs =
    #|#version 300 es
    #|precision highp float;
    #|out vec4 fragColor;
    #|void main() {
    #|  gl_FragDepth = 0.5;
    #|  fragColor = vec4(1.0);
    #|}
    #|
  let res = check_early_z_safe(bad_fs)
  assert_false(res.ok)
  assert_true(res.errors.length() > 0)
}
