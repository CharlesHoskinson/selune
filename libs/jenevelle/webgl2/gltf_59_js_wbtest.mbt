///|
/// JS/Node whitebox test proving ALL 59/59 real Blender 5.3.0 `.glb` files staged in
/// `games/selunecraft/web/assets/models/` parse cleanly through pure-MoonBit `parse_glb`
/// with exact triangle-count parity (`SWB3-077`).

///|
extern "js" fn js_read_59_models_dir() -> String =
  #| () => {
  #|   try {
  #|     const fs = require("node:fs");
  #|     const path = require("node:path");
  #|     const candidates = [
  #|       path.resolve("..", "..", "games", "selunecraft", "web", "assets", "models"),
  #|       path.resolve("games", "selunecraft", "web", "assets", "models"),
  #|       "/home/charl/code/selune/games/selunecraft/web/assets/models",
  #|     ];
  #|     for (const d of candidates) {
  #|       if (fs.existsSync(path.join(d, "manifest.json"))) return d;
  #|     }
  #|     return "";
  #|   } catch (_) { return ""; }
  #| }

///|
extern "js" fn js_read_text_file(p : String) -> String =
  #| (p) => require("node:fs").readFileSync(p, "utf8")

///|
extern "js" fn js_read_binary_file(p : String) -> Bytes =
  #| (p) => new Uint8Array(require("node:fs").readFileSync(p))

///|
test "SWB3-077 parse all 59 real Blender 5.3.0 GLB files on disk with zero errors and exact triangle parity" {
  let dir = js_read_59_models_dir()
  assert_true(!dir.is_empty())
  let raw_manifest = js_read_text_file("\{dir}/manifest.json")
  let root = @json.parse(raw_manifest) catch {
    _ => abort("manifest.json parse failed")
  }
  let models = match root {
    Object(m) =>
      match m.get("models") {
        Some(Array(arr)) => arr
        _ => abort("manifest missing models array")
      }
    _ => abort("manifest root not object")
  }
  assert_eq(models.length(), 59)
  let mut parsed_count = 0
  let mut total_bytes = 0
  for item in models {
    match item {
      Object(entry) => {
        let file = match entry.get("file") {
          Some(String(s)) => s
          _ => abort("missing file")
        }
        let expected_tris = match entry.get("triangles") {
          Some(Number(n, ..)) => n.to_int()
          _ => abort("missing triangles")
        }
        let expected_size = match entry.get("size_bytes") {
          Some(Number(n, ..)) => n.to_int()
          _ => abort("missing size_bytes")
        }
        let glb_bytes = js_read_binary_file("\{dir}/\{file}")
        assert_eq(glb_bytes.length(), expected_size)
        total_bytes = total_bytes + glb_bytes.length()
        let parsed = match parse_glb(glb_bytes) {
          Ok(a) => a
          Err(_) => abort("parse_glb failed on \{file}")
        }
        assert_eq(parsed.total_triangles, expected_tris)
        assert_true(parsed.meshes.length() >= 1)
        assert_eq(parsed.mesh_prim_ranges.length() > 0, true)
        if file == "CitrineSolarOrb.glb" || file == "BluishWhiteLunarOrb.glb" {
          assert_eq(parsed.nodes.length(), 6)
          let expected_nodes = [
            "orb_core", "face_eye_left", "face_eye_right", "face_smile",
            "aurora_ribbons", "star_crown",
          ]
          for ename in expected_nodes {
            let mut found = false
            for n in parsed.nodes {
              if n.name == ename {
                found = true
              }
            }
            assert_true(found)
          }
        }
        parsed_count = parsed_count + 1
      }
      _ => abort("model entry not object")
    }
  }
  let manifest_total_bytes = match root {
    Object(m) =>
      match m.get("total_bytes") {
        Some(Number(n, ..)) => n.to_int()
        _ => abort("manifest missing total_bytes")
      }
    _ => abort("manifest root not object")
  }
  assert_eq(parsed_count, 59)
  assert_eq(total_bytes, manifest_total_bytes)
  assert_eq(total_bytes, 1657100)
}

///|
extern "js" fn js_install_mock_dom_canvas_for_dispose_test() -> Unit =
  #| () => {
  #|   const listeners = new Map();
  #|   const fakeGl = {
  #|     VERTEX_SHADER: 0x8b31, FRAGMENT_SHADER: 0x8b30, COMPILE_STATUS: 0x8b81, LINK_STATUS: 0x8b82,
  #|     TEXTURE_2D: 0x0de1, RGBA: 0x1908, UNSIGNED_BYTE: 0x1401, HALF_FLOAT: 0x140b,
  #|     ARRAY_BUFFER: 0x8892, ELEMENT_ARRAY_BUFFER: 0x8893,
  #|     isContextLost: () => false,
  #|     getExtension: () => null,
  #|     createShader: () => ({}), shaderSource: () => {}, compileShader: () => {},
  #|     getShaderParameter: () => true, deleteShader: () => {},
  #|     createProgram: () => ({}), attachShader: () => {}, linkProgram: () => {},
  #|     getProgramParameter: () => true, deleteProgram: () => {},
  #|     getUniformLocation: (_p, n) => ({ n }),
  #|     createBuffer: () => ({}), deleteBuffer: () => {},
  #|     createVertexArray: () => ({}), deleteVertexArray: () => {},
  #|     bindBuffer: () => {}, bufferData: () => {},
  #|   };
  #|   const fakeCanvas = {
  #|     getContext: (kind) => kind === "webgl2" ? fakeGl : null,
  #|     addEventListener: (ev, fn) => { listeners.set(ev, fn); },
  #|     removeEventListener: (ev, fn) => { if (listeners.get(ev) === fn) listeners.delete(ev); },
  #|   };
  #|   globalThis.WebGL2RenderingContext = globalThis.WebGL2RenderingContext || function() {};
  #|   globalThis.document = { getElementById: (id) => id === "test-dispose-canvas" ? fakeCanvas : null };
  #| }

///|
extern "js" fn js_cleanup_mock_dom_canvas() -> Unit =
  #| () => { delete globalThis.document; }

///|
test "SWB3-012 repeated mount and dispose_port cycles return all canvas/context/object/uniform/listener registries to zero" {
  js_install_mock_dom_canvas_for_dispose_test()
  for _cycle = 0; _cycle < 3; _cycle = _cycle + 1 {
    let arena = match @arena.StagingArena::init(capacity_bytes=65536) {
      Ok(a) => a
      Err(_) => abort("arena init failed")
    }
    let port = BrowserWebGL2Port::new_headless(arena)
    let ch = port.register_canvas_by_id("test-dispose-canvas")
    assert_true(ch > 0)
    port.bootstrap(1, ch)
    assert_eq(
      WebGL2Port::open_context(port, ContextProfile::selunecraft_v3()),
      Ok(1),
    )
    assert_eq(port.attach_context_listeners(fn() { () }, fn(_) { () }), true)
    let prog = match
      WebGL2Port::create_program(port, "vs", "fs", ["u_viewProj", "u_model"]) {
      Ok(p) => p
      Err(_) => abort("create_program failed")
    }
    let _ = WebGL2Port::get_uniform_location(port, prog, "u_viewProj")
    let _ = WebGL2Port::get_uniform_location(port, prog, "u_model")
    let _ = WebGL2Port::create_buffer(port)
    let _ = WebGL2Port::create_vao(port)
    let before = port.registry_counts()
    assert_eq(before.canvases, 1)
    assert_eq(before.contexts, 1)
    assert_true(before.objects >= 5)
    assert_eq(before.program_uniform_sets, 1)
    assert_eq(before.context_listeners, 1)

    // Delete program -> must clean its child uniforms immediately
    assert_eq(WebGL2Port::delete_program(port, prog), Ok(()))
    assert_eq(port.registry_counts().program_uniform_sets, 0)

    // Dispose port -> must release canvas, context, objects, uniforms, listeners to 0
    port.dispose_port()
    assert_eq(port.registry_counts(), RegistryCounts::zero())
    arena.dispose()
  }
  js_cleanup_mock_dom_canvas()
}

///|
extern "js" fn js_install_mock_vao_ebo_canvas() -> Unit =
  #| () => {
  #|   let nextBuf = 1;
  #|   let boundVao = null;
  #|   const vaos = [];
  #|   const state = { invalidDraws: 0, boundVaoAfterDraw: "unset", vao1EboClobbered: false, depthClears: 0, depthMaskTrueBeforeClear: false };
  #|   globalThis.__jv3_test_ebo_state = state;
  #|   let curDepthMask = false;
  #|   const fakeGl = {
  #|     ARRAY_BUFFER: 0x8892, ELEMENT_ARRAY_BUFFER: 0x8893, FLOAT: 0x1406,
  #|     STATIC_DRAW: 0x88e4, TRIANGLES: 0x0004, UNSIGNED_SHORT: 0x1403,
  #|     DEPTH_BUFFER_BIT: 0x0100,
  #|     depthMask: (v) => { curDepthMask = !!v; },
  #|     clear: (mask) => { if (mask === 0x0100) { state.depthClears++; state.depthMaskTrueBeforeClear = curDepthMask; } },
  #|     isContextLost: () => false,
  #|     getExtension: () => null,
  #|     createBuffer: () => ({ id: nextBuf++, byteLen: 0 }),
  #|     deleteBuffer: () => {},
  #|     createVertexArray: () => { const v = { ebo: null }; vaos.push(v); return v; },
  #|     deleteVertexArray: () => {},
  #|     bindVertexArray: (v) => { boundVao = v; },
  #|     bindBuffer: (target, buf) => {
  #|       if (target === 0x8893) {
  #|         if (boundVao !== null) {
  #|           if (boundVao === vaos[0] && boundVao.ebo !== null && boundVao.ebo !== buf) {
  #|             state.vao1EboClobbered = true;
  #|           }
  #|           boundVao.ebo = buf;
  #|         }
  #|         fakeGl._lastEbo = buf;
  #|       }
  #|     },
  #|     bufferData: (target, _src, _usage, _off, byteLen) => {
  #|       if (target === 0x8893 && fakeGl._lastEbo) fakeGl._lastEbo.byteLen = byteLen;
  #|     },
  #|     bufferSubData: () => {},
  #|     enableVertexAttribArray: () => {},
  #|     vertexAttribPointer: () => {},
  #|     drawElements: (_mode, count, _type, _off) => {
  #|       const ebo = boundVao && boundVao.ebo;
  #|       if (!ebo || ebo.byteLen < count * 2) state.invalidDraws++;
  #|     },
  #|     _getBoundVao: () => boundVao,
  #|   };
  #|   const fakeCanvas = { getContext: (k) => k === "webgl2" ? fakeGl : null };
  #|   globalThis.WebGL2RenderingContext = globalThis.WebGL2RenderingContext || function() {};
  #|   globalThis.document = { getElementById: (id) => id === "test-vao-ebo-canvas" ? fakeCanvas : null };
  #|   globalThis.__jv3_test_get_bound_vao_is_null = () => boundVao === null;
  #| }

///|
extern "js" fn js_get_vao_ebo_test_ok() -> Bool =
  #| () => {
  #|   const s = globalThis.__jv3_test_ebo_state;
  #|   const ok = !!(s && s.invalidDraws === 0 && !s.vao1EboClobbered && s.depthClears >= 1 && s.depthMaskTrueBeforeClear && globalThis.__jv3_test_get_bound_vao_is_null());
  #|   delete globalThis.__jv3_test_ebo_state;
  #|   delete globalThis.__jv3_test_get_bound_vao_is_null;
  #|   delete globalThis.document;
  #|   return ok;
  #| }

///|
test "SWB3-016 async GLB IBO upload after draw_elements_bound preserves previously drawn VAO EBO" {
  js_install_mock_vao_ebo_canvas()
  let arena = match @arena.StagingArena::init(capacity_bytes=65536) {
    Ok(a) => a
    Err(_) => abort("arena init failed")
  }
  let port = BrowserWebGL2Port::new_headless(arena)
  let ch = port.register_canvas_by_id("test-vao-ebo-canvas")
  port.bootstrap(1, ch)
  assert_eq(
    WebGL2Port::open_context(port, ContextProfile::selunecraft_v3()),
    Ok(1),
  )
  // Upload GLB 1 with 312 indices (624 bytes) and bind to vao1
  let vbo1 = match WebGL2Port::create_buffer(port) { Ok(h) => h; Err(_) => abort("vbo1") }
  let ibo1 = match WebGL2Port::create_buffer(port) { Ok(h) => h; Err(_) => abort("ibo1") }
  let vao1 = match WebGL2Port::create_vao(port) { Ok(h) => h; Err(_) => abort("vao1") }
  let vbo1_bytes : FixedArray[Byte] = FixedArray::make(108, b'\x00')
  let ibo1_bytes : FixedArray[Byte] = FixedArray::make(624, b'\x00')
  assert_eq(WebGL2Port::buffer_data_bytes(port, vbo1, GL_ARRAY_BUFFER, vbo1_bytes, 0, 108, GL_STATIC_DRAW), Ok(()))
  assert_eq(WebGL2Port::buffer_data_bytes(port, ibo1, GL_ELEMENT_ARRAY_BUFFER, ibo1_bytes, 0, 624, GL_STATIC_DRAW), Ok(()))
  assert_eq(WebGL2Port::bind_interleaved_glb_vao(port, vao1, vbo1, ibo1, 36), Ok(()))

  // Frame 1: draw vao1 with 312 indices
  port.draw_elements_bound(vao1, GL_TRIANGLES, 312, GL_UNSIGNED_SHORT, 0)

  // Async arrival between frames: upload smaller GLB 2 (24 indices = 48 bytes)
  let ibo2 = match WebGL2Port::create_buffer(port) { Ok(h) => h; Err(_) => abort("ibo2") }
  let ibo2_bytes : FixedArray[Byte] = FixedArray::make(48, b'\x00')
  assert_eq(WebGL2Port::buffer_data_bytes(port, ibo2, GL_ELEMENT_ARRAY_BUFFER, ibo2_bytes, 0, 48, GL_STATIC_DRAW), Ok(()))

  // Frame 2: draw vao1 again with 312 indices — must NOT suffer GL_INVALID_OPERATION (1282)
  port.draw_elements_bound(vao1, GL_TRIANGLES, 312, GL_UNSIGNED_SHORT, 0)
  // Verify clear_depth() hits __jv3_gl, enables depthMask(true), and clears DEPTH_BUFFER_BIT
  port.clear_depth()

  assert_eq(js_get_vao_ebo_test_ok(), true)
  port.dispose_port()
  arena.dispose()
}

///|
extern "js" fn js_install_mock_atlas_reflection_canvas() -> Unit =
  #| () => {
  #|   const boundByUnit = new Map();
  #|   let activeUnit = 0;
  #|   const fakeGl = {
  #|     TEXTURE0: 0x84c0, TEXTURE_2D: 0x0de1, TEXTURE_BINDING_2D: 0x8069,
  #|     VERTEX_SHADER: 0x8b31, FRAGMENT_SHADER: 0x8b30,
  #|     COMPILE_STATUS: 0x8b81, LINK_STATUS: 0x8b82,
  #|     isContextLost: () => false,
  #|     getExtension: () => null,
  #|     createShader: () => ({}), shaderSource: () => {}, compileShader: () => {},
  #|     getShaderParameter: () => true, deleteShader: () => {},
  #|     createProgram: () => ({ uniforms: new Set(["u_atlas", "u_viewProj"]) }),
  #|     attachShader: () => {}, linkProgram: () => {},
  #|     getProgramParameter: () => true, deleteProgram: () => {},
  #|     getUniformLocation: (p, n) => (p && p.uniforms && p.uniforms.has(n)) ? { name: n } : null,
  #|     createTexture: () => ({ id: "atlas" }), deleteTexture: () => {},
  #|     texImage2D: () => {}, texParameteri: () => {},
  #|     activeTexture: (u) => { activeUnit = u - 0x84c0; },
  #|     bindTexture: (_t, tex) => { boundByUnit.set(activeUnit, tex); },
  #|     getParameter: (pname) => pname === 0x8069 ? (boundByUnit.get(activeUnit) ?? null) : null,
  #|   };
  #|   const fakeCanvas = { getContext: (k) => k === "webgl2" ? fakeGl : null };
  #|   globalThis.WebGL2RenderingContext = globalThis.WebGL2RenderingContext || function() {};
  #|   globalThis.document = { getElementById: (id) => id === "test-atlas-refl-canvas" ? fakeCanvas : null };
  #| }

///|
test "SC3-VIS-001 live WebGL2 texture binding and active uniform reflection" {
  js_install_mock_atlas_reflection_canvas()
  let arena = match @arena.StagingArena::init(capacity_bytes=65536) {
    Ok(a) => a
    Err(_) => abort("arena init failed")
  }
  let port = BrowserWebGL2Port::new_headless(arena)
  let ch = port.register_canvas_by_id("test-atlas-refl-canvas")
  port.bootstrap(1, ch)
  assert_eq(
    WebGL2Port::open_context(port, ContextProfile::selunecraft_v3()),
    Ok(1),
  )
  let prog = match
    WebGL2Port::create_program(port, "vs", "fs", ["u_atlas", "u_viewProj"]) {
    Ok(p) => p
    Err(_) => abort("create_program")
  }
  let tex = match WebGL2Port::create_texture(port, 16, 16, GL_RGBA8) {
    Ok(t) => t
    Err(_) => abort("create_texture")
  }
  assert_eq(port.program_has_active_uniform(prog, "u_atlas"), true)
  assert_eq(port.program_has_active_uniform(prog, "u_missing"), false)
  // create_texture binds the newly allocated texture to unit 0; verify unbind/rebind round-trip
  assert_eq(port.has_bound_texture_2d(0), true)
  port.unbind_texture_unit(0)
  assert_eq(port.has_bound_texture_2d(0), false)
  port.bind_texture_unit(0, tex)
  assert_eq(port.has_bound_texture_2d(0), true)
  port.unbind_texture_unit(0)
  assert_eq(port.has_bound_texture_2d(0), false)
  port.dispose_port()
  arena.dispose()
  js_cleanup_mock_dom_canvas()
}
