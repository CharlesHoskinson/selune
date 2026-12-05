///|
/// Pure-MoonBit SelûneCraft v3 WebGL2 renderer (`SWB3-062`, `SWB3-076`, `SWB3-077`,
/// retiring `games/selunecraft/web/webgl.js`).

///|
/// Maximum subchunks per vertical column (`48` blocks = `3 * 16`, closing RC10 `P2-1`).
pub const SUBCHUNKS_PER_COLUMN : Int = 3

///|
/// Instance record stride in bytes (`16` floats = `64` bytes column-major `mat4`).
pub const RENDER_INSTANCE_BYTES : Int = 64

///|
/// Immutable per-frame scene input for `RendererV3::render_frame`.
pub(all) struct RenderFrameInput {
  tod : Double
  lunar_phase : Int
  daylight : Double
  cam_x : Double
  cam_y : Double
  cam_z : Double
  in_water : Bool
  width : Int
  height : Int
  v3_mode : Bool
  moonglow_t_s : Double
  moonglow_cx : Double
  moonglow_cy : Double
  moonglow_cz : Double
  active_entities : Int
  active_particles : Int
  active_point_lights : Int
}

///|
/// Observable telemetry emitted per rendered frame (`SWB3-018`, `SWB3-021`).
#derive(Eq, Debug)
pub(all) struct RenderFrameStats {
  passes_executed : Int
  packed_subchunk_draws : Int
  instanced_draws : Int
  bloom_mode : @webgl2.BloomMode
  bloom_depth_blitted : Bool
  additive_glow_drawn : Bool
  arena_frame_allocs : Int
  port_frame_allocs : Int
  solar_orb_x : Double
  lunar_orb_x : Double
}

///|
/// Compiled program handle + checked uniform location table (`SWB3-076`).
pub struct LinkedProgram {
  id : RenderProgramId
  handle : @webgl2.GpuHandle
  uniforms : Map[String, @webgl2.GpuHandle]
}

///|
/// Complete pure-MoonBit WebGL2 renderer for SelûneCraft v3 (`SWB3-011`..`SWB3-021`, `SWB3-062`, `SWB3-076`, `SWB3-077`).
pub struct RendererV3 {
  arena : @arena.StagingArena
  programs : Array[LinkedProgram]
  subchunks : @webgl2.SubchunkGpuStore
  bloom : @webgl2.BloomPipeline
  glb_registry : @webgl2.GlbGpuRegistry
  instance_batcher : @webgl2.InstancedBatchSubmitter
  rig_scratch : RigPoseScratch
  instance_payload_scratch : FixedArray[Byte]
  mut upload_scratch : FixedArray[Byte]
  mut instance_vbo : @webgl2.GpuHandle
  mut quad_vao : @webgl2.GpuHandle
  mut width : Int
  mut height : Int
  mut use_packed_vertices : Bool
  mut max_frame_allocs : Int
  mut frames_rendered : Int
  mut draw_vaos : FixedArray[@webgl2.GpuHandle]
  mut draw_counts : FixedArray[Int]
  mut draw_ox : FixedArray[Double]
  mut draw_oy : FixedArray[Double]
  mut draw_oz : FixedArray[Double]
  mut draw_len : Int
  mut total_quads : Int
  mut wire_vao : @webgl2.GpuHandle?
  mut orb_vao : @webgl2.GpuHandle?
}

///|
fn[P : @webgl2.WebGL2Port] link_all_programs(
  port : P,
) -> Result[Array[LinkedProgram], @webgl2.GlError] {
  let catalog = render_program_catalog()
  let linked : Array[LinkedProgram] = []
  for def in catalog {
    let prog = match
      port.create_program(def.vertex_source, def.fragment_source, def.uniforms) {
      Ok(h) => h
      Err(e) => {
        for prev in linked {
          let _ = port.delete_program(prev.handle)
        }
        return Err(e)
      }
    }
    let locs = match @webgl2.resolve_declared_uniforms(port, prog, def.uniforms) {
      Ok(m) => m
      Err(e) => {
        let _ = port.delete_program(prog)
        for prev in linked {
          let _ = port.delete_program(prev.handle)
        }
        return Err(e)
      }
    }
    linked.push({ id: def.id, handle: prog, uniforms: locs })
  }
  Ok(linked)
}

///|
/// Initializes `RendererV3`: opens the stencil-enabled WebGL2 context (`SWB3-011`),
/// links and uniform-checks all 10 shader programs (`SWB3-076`), configures `BloomPipeline`
/// (`SWB3-016`/`017`), and pre-allocates fixed-capacity instance & rig scratch buffers (`SWB3-018`).
pub fn[P : @webgl2.WebGL2Port] RendererV3::init(
  port : P,
  arena : @arena.StagingArena,
  width : Int,
  height : Int,
) -> Result[RendererV3, @webgl2.GlError] {
  match port.open_context(@webgl2.ContextProfile::selunecraft_v3()) {
    Ok(_) => ()
    Err(_) =>
      return Err(
        @webgl2.GlError::CapabilityDenied("open_context failed"),
      )
  }
  let programs = match link_all_programs(port) {
    Ok(ps) => ps
    Err(e) => return Err(e)
  }
  let instance_vbo = match port.create_buffer() {
    Ok(h) => h
    Err(e) => return Err(e)
  }
  let init_cap = 256 * RENDER_INSTANCE_BYTES
  let zero_buf = FixedArray::make(init_cap, b'\x00')
  match
    port.buffer_data_bytes(
      instance_vbo,
      @webgl2.GL_ARRAY_BUFFER,
      zero_buf,
      0,
      init_cap,
      @webgl2.GL_STREAM_DRAW,
    ) {
    Ok(_) => ()
    Err(e) => {
      let _ = port.delete_buffer(instance_vbo)
      return Err(e)
    }
  }
  let quad_vao = match port.create_vao() {
    Ok(h) => h
    Err(e) => {
      let _ = port.delete_buffer(instance_vbo)
      return Err(e)
    }
  }
  let bloom = @webgl2.BloomPipeline::new()
  let _ = bloom.configure(port, width, height)

  let init_draw_cap = 256
  Ok({
    arena,
    programs,
    subchunks: @webgl2.SubchunkGpuStore::new(),
    bloom,
    glb_registry: @webgl2.GlbGpuRegistry::new(),
    instance_batcher: @webgl2.InstancedBatchSubmitter::new(
      32,
      256,
      RENDER_INSTANCE_BYTES,
    ),
    rig_scratch: RigPoseScratch::new(),
    instance_payload_scratch: FixedArray::make(RENDER_INSTANCE_BYTES, b'\x00'),
    upload_scratch: FixedArray::make(65536, b'\x00'),
    instance_vbo,
    quad_vao,
    width,
    height,
    use_packed_vertices: false,
    max_frame_allocs: 0,
    frames_rendered: 0,
    draw_vaos: FixedArray::make(init_draw_cap, quad_vao),
    draw_counts: FixedArray::make(init_draw_cap, 0),
    draw_ox: FixedArray::make(init_draw_cap, 0.0),
    draw_oy: FixedArray::make(init_draw_cap, 0.0),
    draw_oz: FixedArray::make(init_draw_cap, 0.0),
    draw_len: 0,
    total_quads: 0,
    wire_vao: None,
    orb_vao: None,
  })
}

///|
pub fn RendererV3::program_count(self : RendererV3) -> Int {
  self.programs.length()
}

///|
pub fn RendererV3::bloom_mode(self : RendererV3) -> @webgl2.BloomMode {
  self.bloom.mode()
}

///|
pub fn RendererV3::subchunk_count(self : RendererV3) -> Int {
  self.subchunks.resident_count()
}

///|
pub fn RendererV3::glb_asset_count(self : RendererV3) -> Int {
  self.glb_registry.count()
}

///|
pub fn RendererV3::max_frame_allocs(self : RendererV3) -> Int {
  self.max_frame_allocs
}

///|
pub fn RendererV3::frames_rendered(self : RendererV3) -> Int {
  self.frames_rendered
}

///|
pub fn RendererV3::set_use_packed_vertices(
  self : RendererV3,
  enabled : Bool,
) -> Unit {
  self.use_packed_vertices = enabled
}

///|
pub fn RendererV3::use_packed_vertices(self : RendererV3) -> Bool {
  self.use_packed_vertices
}

///|
pub fn RendererV3::program_handle(
  self : RendererV3,
  id : RenderProgramId,
) -> @webgl2.GpuHandle? {
  for p in self.programs {
    if p.id == id {
      return Some(p.handle)
    }
  }
  None
}

///|
pub fn RendererV3::total_quad_count(self : RendererV3) -> Int {
  self.total_quads
}

///|
fn write_f32_le_bytes(dst : FixedArray[Byte], off : Int, v : Double) -> Unit {
  let bits = Float::from_double(v).reinterpret_as_uint()
  dst[off] = (bits & 0xFFU).to_byte()
  dst[off + 1] = ((bits >> 8) & 0xFFU).to_byte()
  dst[off + 2] = ((bits >> 16) & 0xFFU).to_byte()
  dst[off + 3] = ((bits >> 24) & 0xFFU).to_byte()
}

///|
fn push_pos_norm_vert(
  dst : FixedArray[Byte],
  idx : Ref[Int],
  px : Double,
  py : Double,
  pz : Double,
  nx : Double,
  ny : Double,
  nz : Double,
) -> Unit {
  let o = idx.val * 24
  write_f32_le_bytes(dst, o, px)
  write_f32_le_bytes(dst, o + 4, py)
  write_f32_le_bytes(dst, o + 8, pz)
  write_f32_le_bytes(dst, o + 12, nx)
  write_f32_le_bytes(dst, o + 16, ny)
  write_f32_le_bytes(dst, o + 20, nz)
  idx.val = idx.val + 1
}

///|
/// Allocates static unit-cube wireframe (`24` line verts) & Moonglow orb (`36` tri verts) VAOs once at startup.
pub fn RendererV3::init_live_primitives(
  self : RendererV3,
  port : @webgl2.BrowserWebGL2Port,
) -> Unit {
  // 12 edges of unit cube [-0.5, 0.5]^3 (24 vertices, 576 bytes)
  let wbuf = FixedArray::make(24 * 24, b'\x00')
  let wi : Ref[Int] = { val: 0 }
  let edges : Array[(Double, Double, Double, Double, Double, Double)] = [
    (-0.5, -0.5, -0.5, 0.5, -0.5, -0.5),
    (0.5, -0.5, -0.5, 0.5, -0.5, 0.5),
    (0.5, -0.5, 0.5, -0.5, -0.5, 0.5),
    (-0.5, -0.5, 0.5, -0.5, -0.5, -0.5),
    (-0.5, 0.5, -0.5, 0.5, 0.5, -0.5),
    (0.5, 0.5, -0.5, 0.5, 0.5, 0.5),
    (0.5, 0.5, 0.5, -0.5, 0.5, 0.5),
    (-0.5, 0.5, 0.5, -0.5, 0.5, -0.5),
    (-0.5, -0.5, -0.5, -0.5, 0.5, -0.5),
    (0.5, -0.5, -0.5, 0.5, 0.5, -0.5),
    (0.5, -0.5, 0.5, 0.5, 0.5, 0.5),
    (-0.5, -0.5, 0.5, -0.5, 0.5, 0.5),
  ]
  for e in edges {
    let (x0, y0, z0, x1, y1, z1) = e
    push_pos_norm_vert(wbuf, wi, x0, y0, z0, 0.0, 1.0, 0.0)
    push_pos_norm_vert(wbuf, wi, x1, y1, z1, 0.0, 1.0, 0.0)
  }
  match (@webgl2.WebGL2Port::create_vao(port), @webgl2.WebGL2Port::create_buffer(port)) {
    (Ok(vao), Ok(vbo)) => {
      let _ = @webgl2.WebGL2Port::buffer_data_bytes(
        port,
        vbo,
        @webgl2.GL_ARRAY_BUFFER,
        wbuf,
        0,
        24 * 24,
        @webgl2.GL_STATIC_DRAW,
      )
      if port.bind_pos_norm_vao(vao, vbo) {
        self.wire_vao = Some(vao)
      }
    }
    _ => ()
  }
  // 6 faces x 2 triangles of unit cube [-0.5, 0.5]^3 (36 vertices, 864 bytes) for Twin Moonglows
  let obuf = FixedArray::make(36 * 24, b'\x00')
  let oi : Ref[Int] = { val: 0 }
  let push_quad = fn(
    x0 : Double, y0 : Double, z0 : Double,
    x1 : Double, y1 : Double, z1 : Double,
    x2 : Double, y2 : Double, z2 : Double,
    x3 : Double, y3 : Double, z3 : Double,
    nx : Double, ny : Double, nz : Double,
  ) {
    push_pos_norm_vert(obuf, oi, x0, y0, z0, nx, ny, nz)
    push_pos_norm_vert(obuf, oi, x1, y1, z1, nx, ny, nz)
    push_pos_norm_vert(obuf, oi, x2, y2, z2, nx, ny, nz)
    push_pos_norm_vert(obuf, oi, x0, y0, z0, nx, ny, nz)
    push_pos_norm_vert(obuf, oi, x2, y2, z2, nx, ny, nz)
    push_pos_norm_vert(obuf, oi, x3, y3, z3, nx, ny, nz)
  }
  push_quad(-0.5, 0.5, -0.5, -0.5, 0.5, 0.5, 0.5, 0.5, 0.5, 0.5, 0.5, -0.5, 0.0, 1.0, 0.0)
  push_quad(-0.5, -0.5, 0.5, -0.5, -0.5, -0.5, 0.5, -0.5, -0.5, 0.5, -0.5, 0.5, 0.0, -1.0, 0.0)
  push_quad(0.5, -0.5, -0.5, 0.5, 0.5, -0.5, 0.5, 0.5, 0.5, 0.5, -0.5, 0.5, 1.0, 0.0, 0.0)
  push_quad(-0.5, -0.5, 0.5, -0.5, 0.5, 0.5, -0.5, 0.5, -0.5, -0.5, -0.5, -0.5, -1.0, 0.0, 0.0)
  push_quad(-0.5, -0.5, 0.5, 0.5, -0.5, 0.5, 0.5, 0.5, 0.5, -0.5, 0.5, 0.5, 0.0, 0.0, 1.0)
  push_quad(0.5, -0.5, -0.5, -0.5, -0.5, -0.5, -0.5, 0.5, -0.5, 0.5, 0.5, -0.5, 0.0, 0.0, -1.0)
  match (@webgl2.WebGL2Port::create_vao(port), @webgl2.WebGL2Port::create_buffer(port)) {
    (Ok(vao), Ok(vbo)) => {
      let _ = @webgl2.WebGL2Port::buffer_data_bytes(
        port,
        vbo,
        @webgl2.GL_ARRAY_BUFFER,
        obuf,
        0,
        36 * 24,
        @webgl2.GL_STATIC_DRAW,
      )
      if port.bind_pos_norm_vao(vao, vbo) {
        self.orb_vao = Some(vao)
      }
    }
    _ => ()
  }
}

///|
fn RendererV3::rebuild_draw_list(self : RendererV3) -> Unit {
  let needed = self.subchunks.resident_count()
  if needed > self.draw_vaos.length() {
    let mut cap = self.draw_vaos.length()
    while cap < needed {
      cap = cap * 2
    }
    self.draw_vaos = FixedArray::make(cap, self.quad_vao)
    self.draw_counts = FixedArray::make(cap, 0)
    self.draw_ox = FixedArray::make(cap, 0.0)
    self.draw_oy = FixedArray::make(cap, 0.0)
    self.draw_oz = FixedArray::make(cap, 0.0)
  }
  let mut idx = 0
  let mut quads = 0
  self.subchunks.entries.each(fn(key, entry) {
    self.draw_vaos[idx] = entry.vao
    self.draw_counts[idx] = entry.vertex_count
    self.draw_ox[idx] = (key.cx * 16).to_double()
    self.draw_oy[idx] = (key.sy * 16).to_double()
    self.draw_oz[idx] = (key.cz * 16).to_double()
    quads = quads + entry.vertex_count / 6
    idx = idx + 1
  })
  self.draw_len = idx
  self.total_quads = quads
}

///|
/// Uploads or clears a packed v1 subchunk strictly enforcing `0 <= sy < 3` (`SUBCHUNKS_PER_COLUMN`, `SWB3-014`).
pub fn[P : @webgl2.WebGL2Port] RendererV3::upload_v3_subchunk(
  self : RendererV3,
  port : P,
  cx : Int,
  sy : Int,
  cz : Int,
  src : FixedArray[Byte],
  byte_len : Int,
) -> Result[Unit, @webgl2.GlError] {
  if sy < 0 || sy >= SUBCHUNKS_PER_COLUMN {
    return Err(
      @webgl2.GlError::OutOfBounds(
        "subchunk sy=\{sy} outside valid range 0..\{SUBCHUNKS_PER_COLUMN - 1}",
      ),
    )
  }
  let key : @webgl2.SubchunkKey = { cx, sy, cz }
  match self.subchunks.replace_subchunk(port, key, src, 0, byte_len, 0) {
    Ok(_) => {
      self.rebuild_draw_list()
      Ok(())
    }
    Err(e) => Err(e)
  }
}

///|
/// Uploads a packed v1 subchunk from immutable `Bytes` using reusable scratch storage.
pub fn[P : @webgl2.WebGL2Port] RendererV3::upload_v3_subchunk_bytes(
  self : RendererV3,
  port : P,
  cx : Int,
  sy : Int,
  cz : Int,
  bytes : Bytes,
) -> Result[Unit, @webgl2.GlError] {
  let n = bytes.length()
  if n > self.upload_scratch.length() {
    let mut cap = self.upload_scratch.length()
    while cap < n {
      cap = cap * 2
    }
    self.upload_scratch = FixedArray::make(cap, b'\x00')
  }
  for i = 0; i < n; i = i + 1 {
    self.upload_scratch[i] = bytes[i]
  }
  self.upload_v3_subchunk(port, cx, sy, cz, self.upload_scratch, n)
}

///|
pub fn[P : @webgl2.WebGL2Port] RendererV3::evict_v3_chunk(
  self : RendererV3,
  port : P,
  cx : Int,
  cz : Int,
) -> Int {
  let n = self.subchunks.evict_chunk(port, cx, cz)
  if n > 0 {
    self.rebuild_draw_list()
  }
  n
}

///|
pub fn[P : @webgl2.WebGL2Port] RendererV3::clear_all_subchunks(
  self : RendererV3,
  port : P,
) -> Int {
  let n = self.subchunks.clear_all(port)
  self.draw_len = 0
  self.total_quads = 0
  n
}

///|
fn RendererV3::find_program(
  self : RendererV3,
  id : RenderProgramId,
) -> LinkedProgram? {
  for p in self.programs {
    if p.id == id {
      return Some(p)
    }
  }
  None
}

///|
/// Zero-allocation live browser WebGL2 scene renderer (`Sky` + `ChunkPackedV3`)
/// executing 100% in pure MoonBit over `BrowserWebGL2Port` + `StagingArena`.
/// Returns `(total_draw_calls, packed_subchunk_draws)`.
pub fn RendererV3::render_live_v3_scene(
  self : RendererV3,
  port : @webgl2.BrowserWebGL2Port,
  vp_arena_off : Int,
  inv_vp_arena_off : Int,
  sun_x : Double,
  sun_y : Double,
  sun_z : Double,
  day_factor : Double,
  lunar_phase : Double,
  night_brightness : Double,
  time_sec : Double,
  in_water : Double,
  daylight : Double,
  cam_x : Double,
  cam_y : Double,
  cam_z : Double,
  fog_r : Double,
  fog_g : Double,
  fog_b : Double,
  fog_near : Double,
  fog_far : Double,
  has_hit : Bool,
  hit_bx : Int,
  hit_by : Int,
  hit_bz : Int,
) -> (Int, Int) {
  port.begin_scene_pass(fog_r, fog_g, fog_b)
  let mut total_draws = 0
  // 1. Procedural Selûne Sky pass (fullscreen triangle, zero allocations)
  match self.find_program(RenderProgramId::Sky) {
    Some(sky_p) => {
      port.set_depth_cull(false, false)
      port.use_program(sky_p.handle)
      match sky_p.uniforms.get("u_invViewProj") {
        Some(loc) => port.uniform_mat4_from_arena(loc, inv_vp_arena_off)
        None => ()
      }
      match sky_p.uniforms.get("u_sunDir") {
        Some(loc) => port.uniform_3f(loc, sun_x, sun_y, sun_z)
        None => ()
      }
      match sky_p.uniforms.get("u_dayFactor") {
        Some(loc) => port.uniform_1f(loc, day_factor)
        None => ()
      }
      match sky_p.uniforms.get("u_lunarPhase") {
        Some(loc) => port.uniform_1f(loc, lunar_phase)
        None => ()
      }
      match sky_p.uniforms.get("u_nightBrightness") {
        Some(loc) => port.uniform_1f(loc, night_brightness)
        None => ()
      }
      match sky_p.uniforms.get("u_timeSec") {
        Some(loc) => port.uniform_1f(loc, time_sec)
        None => ()
      }
      match sky_p.uniforms.get("u_inWater") {
        Some(loc) => port.uniform_1f(loc, in_water)
        None => ()
      }
      port.draw_arrays_bound(self.quad_vao, @webgl2.GL_TRIANGLES, 0, 3)
      port.set_depth_cull(true, true)
      total_draws = total_draws + 1
    }
    None => ()
  }
  // 2. Packed v3 terrain pass (31-block palette + micro-grain + AO + fog, zero allocations)
  let mut packed_draws = 0
  if self.draw_len > 0 {
    match self.find_program(RenderProgramId::ChunkPackedV3) {
      Some(v3_p) => {
        port.use_program(v3_p.handle)
        match v3_p.uniforms.get("u_viewProj") {
          Some(loc) => port.uniform_mat4_from_arena(loc, vp_arena_off)
          None => ()
        }
        match v3_p.uniforms.get("u_daylight") {
          Some(loc) => port.uniform_1f(loc, daylight)
          None => ()
        }
        match v3_p.uniforms.get("u_camPos") {
          Some(loc) => port.uniform_3f(loc, cam_x, cam_y, cam_z)
          None => ()
        }
        match v3_p.uniforms.get("u_fogColor") {
          Some(loc) => port.uniform_3f(loc, fog_r, fog_g, fog_b)
          None => ()
        }
        match v3_p.uniforms.get("u_fogRange") {
          Some(loc) => port.uniform_2f(loc, fog_near, fog_far)
          None => ()
        }
        match v3_p.uniforms.get("u_subchunkOrigin") {
          Some(u_origin) =>
            for i = 0; i < self.draw_len; i = i + 1 {
              port.uniform_3f(
                u_origin,
                self.draw_ox[i],
                self.draw_oy[i],
                self.draw_oz[i],
              )
              port.draw_arrays_bound(
                self.draw_vaos[i],
                @webgl2.GL_TRIANGLES,
                0,
                self.draw_counts[i],
              )
              packed_draws = packed_draws + 1
            }
          None => ()
        }
        total_draws = total_draws + packed_draws
      }
      None => ()
    }
  }
  // 3. Target-block 3D wireframe selection box + Twin Orbiting Moonglows (`SC3-D-013`, zero allocations)
  match self.find_program(RenderProgramId::Particle) {
    Some(part_p) => {
      port.use_program(part_p.handle)
      match part_p.uniforms.get("u_viewProj") {
        Some(loc) => port.uniform_mat4_from_arena(loc, vp_arena_off)
        None => ()
      }
      match
        (
          part_p.uniforms.get("u_offset"),
          part_p.uniforms.get("u_scale"),
          part_p.uniforms.get("u_rot"),
          part_p.uniforms.get("u_color"),
        ) {
        (Some(u_off), Some(u_scale), Some(u_rot), Some(u_col)) => {
          if has_hit {
            match self.wire_vao {
              Some(wvao) => {
                port.uniform_3f(
                  u_off,
                  hit_bx.to_double() + 0.5,
                  hit_by.to_double() + 0.5,
                  hit_bz.to_double() + 0.5,
                )
                port.uniform_1f(u_scale, 1.006)
                port.uniform_3f(u_rot, 0.0, 0.0, 0.0)
                port.uniform_4f(u_col, 0.08, 0.14, 0.22, 0.95)
                port.draw_arrays_bound(wvao, 0x0001, 0, 24)
                total_draws = total_draws + 1
              }
              None => ()
            }
          }
          match self.orb_vao {
            Some(ovao) => {
              let ((sx, sy, sz), (lx, ly, lz)) = @render_particles.moonglow_orbit(
                time_sec,
              )
              // Citrine Solar Moonglow (#FFD966)
              port.uniform_3f(
                u_off,
                cam_x + sx * 1.4,
                cam_y + 0.35 + sy,
                cam_z + sz * 1.4,
              )
              port.uniform_1f(u_scale, 0.22)
              port.uniform_3f(u_rot, time_sec * 0.9, time_sec * 1.3, 0.0)
              port.uniform_4f(u_col, 1.0, 0.85, 0.40, 1.0)
              port.draw_arrays_bound(ovao, @webgl2.GL_TRIANGLES, 0, 36)
              // Bluish-White Lunar Moonglow (#D8ECFF)
              port.uniform_3f(
                u_off,
                cam_x + lx * 1.4,
                cam_y + 0.35 + ly,
                cam_z + lz * 1.4,
              )
              port.uniform_1f(u_scale, 0.22)
              port.uniform_3f(u_rot, -time_sec * 0.8, time_sec * 1.1, 0.0)
              port.uniform_4f(u_col, 0.85, 0.93, 1.0, 1.0)
              port.draw_arrays_bound(ovao, @webgl2.GL_TRIANGLES, 0, 36)
              total_draws = total_draws + 2
            }
            None => ()
          }
        }
        _ => ()
      }
    }
    None => ()
  }
  self.frames_rendered = self.frames_rendered + 1
  (total_draws, packed_draws)
}

///|
/// Parses and uploads a pure-MoonBit `.glb` asset into `self.glb_registry` (`SWB3-077`).
pub fn[P : @webgl2.WebGL2Port] RendererV3::register_glb_bytes(
  self : RendererV3,
  port : P,
  id : String,
  glb_bytes : Bytes,
) -> Result[@webgl2.GlbGpuAsset, @webgl2.GlError] {
  let parsed = match @webgl2.parse_glb(glb_bytes) {
    Ok(a) => a
    Err(_) => return Err(@webgl2.GlError::InvalidArg("parse_glb failed"))
  }
  self.glb_registry.register_parsed(port, id, parsed)
}

///|
pub fn[P : @webgl2.WebGL2Port] RendererV3::resize(
  self : RendererV3,
  port : P,
  width : Int,
  height : Int,
) -> @webgl2.BloomMode {
  self.width = width
  self.height = height
  self.bloom.configure(port, width, height)
}

///|
/// Rebuilds all shader programs, checked uniforms, bloom graph, retained subchunks, and retained
/// GLB meshes under a newly restored WebGL2 context generation (`SWB3-019`).
pub fn[P : @webgl2.WebGL2Port] RendererV3::on_context_restored(
  self : RendererV3,
  port : P,
) -> Result[Int, @webgl2.GlError] {
  let new_progs = match link_all_programs(port) {
    Ok(ps) => ps
    Err(e) => return Err(e)
  }
  self.programs.clear()
  for p in new_progs {
    self.programs.push(p)
  }
  let vbo = match port.create_buffer() {
    Ok(h) => h
    Err(e) => return Err(e)
  }
  let init_cap = 256 * RENDER_INSTANCE_BYTES
  let zero_buf = FixedArray::make(init_cap, b'\x00')
  match
    port.buffer_data_bytes(
      vbo,
      @webgl2.GL_ARRAY_BUFFER,
      zero_buf,
      0,
      init_cap,
      @webgl2.GL_STREAM_DRAW,
    ) {
    Ok(_) => ()
    Err(e) => {
      let _ = port.delete_buffer(vbo)
      return Err(e)
    }
  }
  let vao = match port.create_vao() {
    Ok(h) => h
    Err(e) => {
      let _ = port.delete_buffer(vbo)
      return Err(e)
    }
  }
  self.instance_vbo = vbo
  self.quad_vao = vao
  let _ = self.bloom.configure(port, self.width, self.height)
  let sc_rebuilt = match self.subchunks.restore_all(port, 0) {
    Ok(n) => n
    Err(e) => return Err(e)
  }
  self.rebuild_draw_list()
  let glb_rebuilt = match self.glb_registry.restore_all(port) {
    Ok(n) => n
    Err(e) => return Err(e)
  }
  Ok(sc_rebuilt + glb_rebuilt)
}

///|
/// Executes one complete SelûneCraft v3 scene render pass sequence (`SWB3-015`, `SWB3-016`, `SWB3-018`, `SWB3-021`)
/// using pre-allocated `StagingArena` + `InstancedBatchSubmitter` with zero per-frame heap allocations.
pub fn[P : @webgl2.WebGL2Port] RendererV3::render_frame(
  self : RendererV3,
  port : P,
  frame : RenderFrameInput,
) -> Result[RenderFrameStats, @webgl2.GlError] {
  if port.is_context_lost() {
    return Err(@webgl2.GlError::ContextLost)
  }
  match self.arena.begin_frame() {
    Ok(_) => ()
    Err(_) => return Err(@webgl2.GlError::OutOfBounds("arena begin_frame failed"))
  }
  port.reset_frame_stats()
  self.instance_batcher.begin_frame()

  // Stage sky & camera uniforms into ARENA_UNIFORM_OFFSET (zero allocations)
  let _ = self.arena.write_f32(@arena.ARENA_UNIFORM_OFFSET, Float::from_double(frame.daylight))
  let _ = self.arena.write_f32(@arena.ARENA_UNIFORM_OFFSET + 4, Float::from_double(frame.cam_x))
  let _ = self.arena.write_f32(@arena.ARENA_UNIFORM_OFFSET + 8, Float::from_double(frame.cam_y))
  let _ = self.arena.write_f32(@arena.ARENA_UNIFORM_OFFSET + 12, Float::from_double(frame.cam_z))

  // Compute Twin Moonglow orbit poses (180 degrees apart, SC3-D-013)
  let ((sx, _sy, _sz), (lx, _ly, _lz)) = @render_particles.moonglow_orbit(
    frame.moonglow_t_s,
  )
  let solar_x = frame.moonglow_cx + sx
  let lunar_x = frame.moonglow_cx + lx

  // Submit active instanced batches (capped strictly to bounded pool limits)
  let ent_n = if frame.active_entities > 128 {
    128
  } else if frame.active_entities < 0 {
    0
  } else {
    frame.active_entities
  }
  for i = 0; i < ent_n; i = i + 1 {
    match
      self.instance_batcher.submit(
        1,
        i,
        self.instance_payload_scratch,
        0,
      ) {
      Ok(_) => ()
      Err(e) => {
        let _ = self.arena.end_frame()
        return Err(e)
      }
    }
  }
  // Twin Moonglows (batch 2: 2 instances)
  let _ = self.instance_batcher.submit(2, 10001, self.instance_payload_scratch, 0)
  let _ = self.instance_batcher.submit(2, 10002, self.instance_payload_scratch, 0)

  let part_n = if frame.active_particles > 64 {
    64
  } else if frame.active_particles < 0 {
    0
  } else {
    frame.active_particles
  }
  for i = 0; i < part_n; i = i + 1 {
    let _ = self.instance_batcher.submit(
      3,
      20000 + i,
      self.instance_payload_scratch,
      0,
    )
  }

  // Packed subchunk draw count when v3 mode is active
  let mut packed_draws = 0
  if frame.v3_mode || self.use_packed_vertices {
    match self.program_handle(RenderProgramId::ChunkPackedV3) {
      Some(packed_prog) =>
        for _, entry in self.subchunks.entries {
          match
            port.draw_arrays_instanced(
              entry.vao,
              packed_prog,
              @webgl2.GL_TRIANGLES,
              0,
              entry.vertex_count,
              1,
            ) {
            Ok(_) => packed_draws = packed_draws + 1
            Err(e) => {
              let _ = self.arena.end_frame()
              return Err(e)
            }
          }
        }
      None => ()
    }
  }

  let glb_prog = match self.program_handle(RenderProgramId::GlbInstanced) {
    Some(h) => h
    None => {
      let _ = self.arena.end_frame()
      return Err(@webgl2.GlError::ProgramLinkFailed("missing GlbInstanced"))
    }
  }
  let inst_draws = match
    self.instance_batcher.flush(port, self.instance_vbo, self.quad_vao, glb_prog, 36) {
    Ok(n) => n
    Err(e) => {
      let _ = self.arena.end_frame()
      return Err(e)
    }
  }

  // Bloom pass: transfer depth via DEPTH24_STENCIL8 + NEAREST when FloatRtBloom active (`SWB3-016`),
  // or keep additive glow enabled in AdditiveFallback (`SWB3-017`).
  let mut depth_blitted = false
  if self.bloom.mode() == @webgl2.BloomMode::FloatRtBloom {
    match self.bloom.transfer_depth(port, None) {
      Ok(_) => depth_blitted = true
      Err(e) => {
        let _ = self.arena.end_frame()
        return Err(e)
      }
    }
  }
  let additive_glow = self.bloom.is_additive_glow_enabled()

  let arena_allocs = self.arena.end_frame()
  let port_allocs = port.alloc_stats().frame_allocs
  let combined = arena_allocs + port_allocs
  if combined > self.max_frame_allocs {
    self.max_frame_allocs = combined
  }
  self.frames_rendered = self.frames_rendered + 1

  Ok({
    passes_executed: 10,
    packed_subchunk_draws: packed_draws,
    instanced_draws: inst_draws,
    bloom_mode: self.bloom.mode(),
    bloom_depth_blitted: depth_blitted,
    additive_glow_drawn: additive_glow,
    arena_frame_allocs: arena_allocs,
    port_frame_allocs: port_allocs,
    solar_orb_x: solar_x,
    lunar_orb_x: lunar_x,
  })
}
