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
/// Maximum extra live draw instances (water, cutout, entities, items, gear, held item, cracks, particles).
pub const MAX_LIVE_EXTRAS : Int = 128

///|
pub const EXTRA_KIND_ENTITY : Int = 0

///|
pub const EXTRA_KIND_ITEM : Int = 1

///|
pub const EXTRA_KIND_GEAR : Int = 2

///|
pub const EXTRA_KIND_HELD_ITEM : Int = 3

///|
pub const EXTRA_KIND_CRACK_DECAL : Int = 4

///|
pub const EXTRA_KIND_WATER : Int = 5

///|
pub const EXTRA_KIND_CUTOUT : Int = 6

///|
pub const EXTRA_KIND_PARTICLE : Int = 7

///|
/// Arena byte offset for zero-allocation per-draw `u_model` mat4 (`64` bytes, disjoint from VP [256..320) & invVP [320..384)).
pub const MODEL_MAT4_ARENA_OFF : Int = 384

///|
/// Complete pure-MoonBit WebGL2 renderer for SelûneCraft v3 (`SWB3-011`..`SWB3-021`, `SWB3-062`, `SWB3-076`, `SWB3-077`).
pub struct RendererV3 {
  arena : @arena.StagingArena
  atlas : @atlas_v3.AtlasV3
  programs : Array[LinkedProgram]
  subchunks : @webgl2.SubchunkGpuStore
  bloom : @webgl2.BloomPipeline
  glb_registry : @webgl2.GlbGpuRegistry
  instance_batcher : @webgl2.InstancedBatchSubmitter
  rig_scratch : RigPoseScratch
  instance_payload_scratch : FixedArray[Byte]
  mut upload_scratch : FixedArray[Byte]
  mut atlas_tex : @webgl2.GpuHandle?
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
  mut textured_cube_vao : @webgl2.GpuHandle?
  extra_kind : FixedArray[Int]
  extra_tile : FixedArray[Int]
  extra_x : FixedArray[Double]
  extra_y : FixedArray[Double]
  extra_z : FixedArray[Double]
  extra_scale : FixedArray[Double]
  extra_r : FixedArray[Double]
  extra_g : FixedArray[Double]
  extra_b : FixedArray[Double]
  extra_a : FixedArray[Double]
  mut extra_len : Int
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

fn[P : @webgl2.WebGL2Port] upload_atlas_rgba8(
  port : P,
  atlas : @atlas_v3.AtlasV3,
) -> Result[@webgl2.GpuHandle, @webgl2.GlError] {
  let pixels = atlas.pixels()
  let byte_len = @atlas_v3.ATLAS_BYTE_LEN
  if !@proofs.v3_upload_fits(pixels.length(), 0, byte_len) {
    return Err(
      @webgl2.GlError::OutOfBounds("atlas upload rejected by v3_upload_fits"),
    )
  }
  let tex = match
    port.create_texture(
      @webgl2.GL_RGBA8,
      @atlas_v3.ATLAS_SIZE,
      @atlas_v3.ATLAS_SIZE,
    ) {
    Ok(h) => h
    Err(e) => return Err(e)
  }
  match
    port.upload_rgba8_texture(
      tex,
      @atlas_v3.ATLAS_SIZE,
      @atlas_v3.ATLAS_SIZE,
      pixels,
      0,
      byte_len,
    ) {
    Ok(_) => Ok(tex)
    Err(e) => {
      let _ = port.delete_texture(tex)
      Err(e)
    }
  }
}

///|
/// Initializes `RendererV3`: opens the stencil-enabled WebGL2 context (`SWB3-011`),
/// links and uniform-checks all 12 shader programs (`SWB3-076`), uploads the procedural
/// 256×256 `AtlasV3` RGBA8 texture once at boot, prepares lazy `BloomPipeline` (`SWB3-017`),
/// and pre-allocates fixed-capacity instance & rig scratch buffers (`SWB3-018`).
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
  let atlas = @atlas_v3.AtlasV3::build()
  let atlas_tex = match upload_atlas_rgba8(port, atlas) {
    Ok(t) => Some(t)
    Err(_) => None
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
  // Lazy bloom preparation: allocate FBO/tex/RBO only when bloom pass runs (SWB3-017)
  let bloom = @webgl2.BloomPipeline::new()
  bloom.prepare_lazy(width, height)

  let init_draw_cap = 256
  Ok({
    arena,
    atlas,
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
    atlas_tex,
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
    textured_cube_vao: None,
    extra_kind: FixedArray::make(MAX_LIVE_EXTRAS, 0),
    extra_tile: FixedArray::make(MAX_LIVE_EXTRAS, -1),
    extra_x: FixedArray::make(MAX_LIVE_EXTRAS, 0.0),
    extra_y: FixedArray::make(MAX_LIVE_EXTRAS, 0.0),
    extra_z: FixedArray::make(MAX_LIVE_EXTRAS, 0.0),
    extra_scale: FixedArray::make(MAX_LIVE_EXTRAS, 1.0),
    extra_r: FixedArray::make(MAX_LIVE_EXTRAS, 1.0),
    extra_g: FixedArray::make(MAX_LIVE_EXTRAS, 1.0),
    extra_b: FixedArray::make(MAX_LIVE_EXTRAS, 1.0),
    extra_a: FixedArray::make(MAX_LIVE_EXTRAS, 1.0),
    extra_len: 0,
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
pub fn RendererV3::bloom_is_allocated(self : RendererV3) -> Bool {
  self.bloom.is_allocated()
}

///|
pub fn RendererV3::atlas_uploaded(self : RendererV3) -> Bool {
  self.atlas_tex is Some(_)
}

///|
pub fn RendererV3::atlas_texture(self : RendererV3) -> @webgl2.GpuHandle? {
  self.atlas_tex
}

///|
/// Resets zero-alloc extra-pass submission list for the current frame.
pub fn RendererV3::begin_live_extras(self : RendererV3) -> Unit {
  self.extra_len = 0
}

///|
/// Enqueues an entity, item, dropped gear, held item, crack decal, water quad,
/// cutout foliage, or particle/beacon for zero-allocation rendering in `render_live_v3_scene`.
pub fn RendererV3::push_live_extra(
  self : RendererV3,
  kind : Int,
  x : Double,
  y : Double,
  z : Double,
  scale : Double,
  r : Double,
  g : Double,
  b : Double,
  a : Double,
) -> Bool {
  self.push_live_textured_extra(kind, -1, x, y, z, scale, r, g, b, a)
}

///|
/// Enqueues a textured extra-pass instance referencing `AtlasV3` tile `tile_id` (`0..63`, or `-1` for default).
pub fn RendererV3::push_live_textured_extra(
  self : RendererV3,
  kind : Int,
  tile_id : Int,
  x : Double,
  y : Double,
  z : Double,
  scale : Double,
  r : Double,
  g : Double,
  b : Double,
  a : Double,
) -> Bool {
  if self.extra_len >= MAX_LIVE_EXTRAS {
    return false
  }
  let i = self.extra_len
  self.extra_kind[i] = kind
  self.extra_tile[i] = tile_id
  self.extra_x[i] = x
  self.extra_y[i] = y
  self.extra_z[i] = z
  self.extra_scale[i] = scale
  self.extra_r[i] = r
  self.extra_g[i] = g
  self.extra_b[i] = b
  self.extra_a[i] = a
  self.extra_len = i + 1
  true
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

fn push_pos_uv_norm_vert(
  dst : FixedArray[Byte],
  idx : Ref[Int],
  px : Double,
  py : Double,
  pz : Double,
  u : Double,
  v : Double,
  nx : Double,
  ny : Double,
  nz : Double,
) -> Unit {
  let o = idx.val * 32
  write_f32_le_bytes(dst, o, px)
  write_f32_le_bytes(dst, o + 4, py)
  write_f32_le_bytes(dst, o + 8, pz)
  write_f32_le_bytes(dst, o + 12, u)
  write_f32_le_bytes(dst, o + 16, v)
  write_f32_le_bytes(dst, o + 20, nx)
  write_f32_le_bytes(dst, o + 24, ny)
  write_f32_le_bytes(dst, o + 28, nz)
  idx.val = idx.val + 1
}

///|
/// Writes a non-degenerate column-major 4×4 TRS model matrix (`Ry * Rx * S + T`)
/// directly into `StagingArena` at `byte_off` (`64` bytes, zero heap allocations).
pub fn write_model_mat4_to_arena(
  arena : @arena.StagingArena,
  byte_off : Int,
  tx : Double,
  ty : Double,
  tz : Double,
  rx : Double,
  ry : Double,
  scale : Double,
) -> Unit {
  let cx = @math.cos(rx)
  let sx = @math.sin(rx)
  let cy = @math.cos(ry)
  let sy = @math.sin(ry)
  // R = Ry * Rx
  let m00 = cy * scale
  let m10 = 0.0
  let m20 = -sy * scale
  let m01 = sy * sx * scale
  let m11 = cx * scale
  let m21 = cy * sx * scale
  let m02 = sy * cx * scale
  let m12 = -sx * scale
  let m22 = cy * cx * scale
  let _ = arena.write_f32(byte_off + 0, Float::from_double(m00))
  let _ = arena.write_f32(byte_off + 4, Float::from_double(m10))
  let _ = arena.write_f32(byte_off + 8, Float::from_double(m20))
  let _ = arena.write_f32(byte_off + 12, (0.0 : Float))
  let _ = arena.write_f32(byte_off + 16, Float::from_double(m01))
  let _ = arena.write_f32(byte_off + 20, Float::from_double(m11))
  let _ = arena.write_f32(byte_off + 24, Float::from_double(m21))
  let _ = arena.write_f32(byte_off + 28, (0.0 : Float))
  let _ = arena.write_f32(byte_off + 32, Float::from_double(m02))
  let _ = arena.write_f32(byte_off + 36, Float::from_double(m12))
  let _ = arena.write_f32(byte_off + 40, Float::from_double(m22))
  let _ = arena.write_f32(byte_off + 44, (0.0 : Float))
  let _ = arena.write_f32(byte_off + 48, Float::from_double(tx))
  let _ = arena.write_f32(byte_off + 52, Float::from_double(ty))
  let _ = arena.write_f32(byte_off + 56, Float::from_double(tz))
  let _ = arena.write_f32(byte_off + 60, (1.0 : Float))
}

///|
fn atlas_tile_rect(tile_id : Int) -> (Double, Double, Double, Double) {
  let tid = if tile_id < 0 || tile_id >= @atlas_v3.TOTAL_TILES {
    0
  } else {
    tile_id
  }
  let col = tid % @atlas_v3.TILES_PER_ROW
  let row = tid / @atlas_v3.TILES_PER_ROW
  let inv = 1.0 / @atlas_v3.ATLAS_SIZE.to_double()
  let cell = @atlas_v3.TILE_CELL.to_double()
  let pad = @atlas_v3.TILE_PAD.to_double()
  let span = @atlas_v3.TILE_SIZE.to_double() * inv
  (
    (col.to_double() * cell + pad) * inv,
    (row.to_double() * cell + pad) * inv,
    span,
    span,
  )
}

///|
fn default_tile_for_extra_kind(kind : Int) -> Int {
  if kind == EXTRA_KIND_WATER {
    5
  } else if kind == EXTRA_KIND_CUTOUT {
    7
  } else if kind == EXTRA_KIND_CRACK_DECAL {
    @atlas_v3.TILE_CRACK_BASE + 2
  } else if kind == EXTRA_KIND_ITEM {
    1
  } else if kind == EXTRA_KIND_HELD_ITEM {
    3
  } else if kind == EXTRA_KIND_GEAR {
    10
  } else {
    2
  }
}

///|
/// Allocates static unit-cube wireframe (`24` line verts), orb (`36` tri verts),
/// and textured atlas cube (`36` tri verts with UVs + normals) VAOs, surfacing any error.
pub fn RendererV3::init_live_primitives_checked(
  self : RendererV3,
  port : @webgl2.BrowserWebGL2Port,
) -> Result[Int, @webgl2.GlError] {
  let mut built = 0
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
  let wvao = match @webgl2.WebGL2Port::create_vao(port) {
    Ok(h) => h
    Err(e) => return Err(e)
  }
  let wvbo = match @webgl2.WebGL2Port::create_buffer(port) {
    Ok(h) => h
    Err(e) => {
      let _ = @webgl2.WebGL2Port::delete_vao(port, wvao)
      return Err(e)
    }
  }
  match
    @webgl2.WebGL2Port::buffer_data_bytes(
      port,
      wvbo,
      @webgl2.GL_ARRAY_BUFFER,
      wbuf,
      0,
      24 * 24,
      @webgl2.GL_STATIC_DRAW,
    ) {
    Ok(_) => ()
    Err(e) => {
      let _ = @webgl2.WebGL2Port::delete_vao(port, wvao)
      let _ = @webgl2.WebGL2Port::delete_buffer(port, wvbo)
      return Err(e)
    }
  }
  if port.bind_pos_norm_vao(wvao, wvbo) {
    self.wire_vao = Some(wvao)
    built = built + 1
  }

  // 6 faces x 2 triangles of unit cube [-0.5, 0.5]^3 (36 vertices) for orb fallback & textured extras
  let obuf = FixedArray::make(36 * 24, b'\x00')
  let oi : Ref[Int] = { val: 0 }
  let tbuf = FixedArray::make(36 * 32, b'\x00')
  let ti : Ref[Int] = { val: 0 }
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
    push_pos_uv_norm_vert(tbuf, ti, x0, y0, z0, 0.0, 0.0, nx, ny, nz)
    push_pos_uv_norm_vert(tbuf, ti, x1, y1, z1, 0.0, 1.0, nx, ny, nz)
    push_pos_uv_norm_vert(tbuf, ti, x2, y2, z2, 1.0, 1.0, nx, ny, nz)
    push_pos_uv_norm_vert(tbuf, ti, x0, y0, z0, 0.0, 0.0, nx, ny, nz)
    push_pos_uv_norm_vert(tbuf, ti, x2, y2, z2, 1.0, 1.0, nx, ny, nz)
    push_pos_uv_norm_vert(tbuf, ti, x3, y3, z3, 1.0, 0.0, nx, ny, nz)
  }
  push_quad(-0.5, 0.5, -0.5, -0.5, 0.5, 0.5, 0.5, 0.5, 0.5, 0.5, 0.5, -0.5, 0.0, 1.0, 0.0)
  push_quad(-0.5, -0.5, 0.5, -0.5, -0.5, -0.5, 0.5, -0.5, -0.5, 0.5, -0.5, 0.5, 0.0, -1.0, 0.0)
  push_quad(0.5, -0.5, -0.5, 0.5, 0.5, -0.5, 0.5, 0.5, 0.5, 0.5, -0.5, 0.5, 1.0, 0.0, 0.0)
  push_quad(-0.5, -0.5, 0.5, -0.5, 0.5, 0.5, -0.5, 0.5, -0.5, -0.5, -0.5, -0.5, -1.0, 0.0, 0.0)
  push_quad(-0.5, -0.5, 0.5, 0.5, -0.5, 0.5, 0.5, 0.5, 0.5, -0.5, 0.5, 0.5, 0.0, 0.0, 1.0)
  push_quad(0.5, -0.5, -0.5, -0.5, -0.5, -0.5, -0.5, 0.5, -0.5, 0.5, 0.5, -0.5, 0.0, 0.0, -1.0)

  let ovao = match @webgl2.WebGL2Port::create_vao(port) {
    Ok(h) => h
    Err(e) => return Err(e)
  }
  let ovbo = match @webgl2.WebGL2Port::create_buffer(port) {
    Ok(h) => h
    Err(e) => {
      let _ = @webgl2.WebGL2Port::delete_vao(port, ovao)
      return Err(e)
    }
  }
  match
    @webgl2.WebGL2Port::buffer_data_bytes(
      port,
      ovbo,
      @webgl2.GL_ARRAY_BUFFER,
      obuf,
      0,
      36 * 24,
      @webgl2.GL_STATIC_DRAW,
    ) {
    Ok(_) => ()
    Err(e) => {
      let _ = @webgl2.WebGL2Port::delete_vao(port, ovao)
      let _ = @webgl2.WebGL2Port::delete_buffer(port, ovbo)
      return Err(e)
    }
  }
  if port.bind_pos_norm_vao(ovao, ovbo) {
    self.orb_vao = Some(ovao)
    built = built + 1
  }

  let tvao = match @webgl2.WebGL2Port::create_vao(port) {
    Ok(h) => h
    Err(e) => return Err(e)
  }
  let tvbo = match @webgl2.WebGL2Port::create_buffer(port) {
    Ok(h) => h
    Err(e) => {
      let _ = @webgl2.WebGL2Port::delete_vao(port, tvao)
      return Err(e)
    }
  }
  match
    @webgl2.WebGL2Port::buffer_data_bytes(
      port,
      tvbo,
      @webgl2.GL_ARRAY_BUFFER,
      tbuf,
      0,
      36 * 32,
      @webgl2.GL_STATIC_DRAW,
    ) {
    Ok(_) => ()
    Err(e) => {
      let _ = @webgl2.WebGL2Port::delete_vao(port, tvao)
      let _ = @webgl2.WebGL2Port::delete_buffer(port, tvbo)
      return Err(e)
    }
  }
  if port.bind_pos_uv_norm_vao(tvao, tvbo) {
    self.textured_cube_vao = Some(tvao)
    built = built + 1
  }
  Ok(built)
}

///|
/// Allocates static wireframe, orb, and textured-cube VAOs once at startup.
pub fn RendererV3::init_live_primitives(
  self : RendererV3,
  port : @webgl2.BrowserWebGL2Port,
) -> Unit {
  let _ = self.init_live_primitives_checked(port)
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
  if !@proofs.v3_upload_fits(src.length(), 0, byte_len) {
    return Err(
      @webgl2.GlError::OutOfBounds("subchunk upload rejected by v3_upload_fits"),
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
  // Bind 256×256 procedural AtlasV3 RGBA8 texture on texture unit 0 when uploaded
  match self.atlas_tex {
    Some(atex) => port.bind_texture_unit(0, atex)
    None => ()
  }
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
  let ((sx, sy, sz), (lx, ly, lz)) = @render_particles.moonglow_orbit(time_sec)
  let solar_x = cam_x + sx * 1.4
  let solar_y = cam_y + 0.35 + sy
  let solar_z = cam_z + sz * 1.4
  let lunar_x = cam_x + lx * 1.4
  let lunar_y = cam_y + 0.35 + ly
  let lunar_z = cam_z + lz * 1.4
  let has_solar_glb = self.glb_registry.get("CitrineSolarOrb") is Some(_)
  let has_lunar_glb = self.glb_registry.get("BluishWhiteLunarOrb") is Some(_)

  // 3. Target-block 3D wireframe selection box + fallback orbs/particles (`SC3-D-013`, zero allocations)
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
              // Fallback placeholder orbs only while real Blender GLBs are still loading
              if !has_solar_glb {
                port.uniform_3f(u_off, solar_x, solar_y, solar_z)
                port.uniform_1f(u_scale, 0.22)
                port.uniform_3f(u_rot, time_sec * 0.9, time_sec * 1.3, 0.0)
                port.uniform_4f(u_col, 1.0, 0.85, 0.40, 1.0)
                port.draw_arrays_bound(ovao, @webgl2.GL_TRIANGLES, 0, 36)
                total_draws = total_draws + 1
              }
              if !has_lunar_glb {
                port.uniform_3f(u_off, lunar_x, lunar_y, lunar_z)
                port.uniform_1f(u_scale, 0.22)
                port.uniform_3f(u_rot, -time_sec * 0.8, time_sec * 1.1, 0.0)
                port.uniform_4f(u_col, 0.85, 0.93, 1.0, 1.0)
                port.draw_arrays_bound(ovao, @webgl2.GL_TRIANGLES, 0, 36)
                total_draws = total_draws + 1
              }
              // Additive particles / shrine beacons
              for ei = 0; ei < self.extra_len; ei = ei + 1 {
                if self.extra_kind[ei] == EXTRA_KIND_PARTICLE {
                  port.set_blend_mode(2)
                  port.uniform_3f(u_off, self.extra_x[ei], self.extra_y[ei], self.extra_z[ei])
                  port.uniform_1f(u_scale, self.extra_scale[ei])
                  port.uniform_3f(u_rot, 0.0, time_sec * 1.5, 0.0)
                  port.uniform_4f(u_col, self.extra_r[ei], self.extra_g[ei], self.extra_b[ei], self.extra_a[ei])
                  port.draw_arrays_bound(ovao, @webgl2.GL_TRIANGLES, 0, 36)
                  total_draws = total_draws + 1
                }
              }
              port.set_blend_mode(0)
            }
            None => ()
          }
        }
        _ => ()
      }
    }
    None => ()
  }

  // 4. Textured AtlasExtra pass sampling u_atlas (water, cutout, dropped items, held item, crack decals, fallback mobs)
  if self.extra_len > 0 {
    match (self.find_program(RenderProgramId::AtlasExtra), self.textured_cube_vao) {
      (Some(ap), Some(tvao)) => {
        port.use_program(ap.handle)
        match ap.uniforms.get("u_viewProj") {
          Some(loc) => port.uniform_mat4_from_arena(loc, vp_arena_off)
          None => ()
        }
        match ap.uniforms.get("u_atlas") {
          Some(loc) => port.uniform_1i(loc, 0)
          None => ()
        }
        match ap.uniforms.get("u_daylight") {
          Some(loc) => port.uniform_1f(loc, daylight)
          None => ()
        }
        match
          (
            ap.uniforms.get("u_model"),
            ap.uniforms.get("u_tileRect"),
            ap.uniforms.get("u_tint"),
            ap.uniforms.get("u_alphaCutout"),
          ) {
          (Some(u_model), Some(u_rect), Some(u_tint), Some(u_cut)) => {
            for ei = 0; ei < self.extra_len; ei = ei + 1 {
              let kind = self.extra_kind[ei]
              if kind == EXTRA_KIND_PARTICLE {
                continue
              }
              if kind == EXTRA_KIND_ENTITY &&
                self.glb_registry.get("MoonSheep") is Some(_) {
                continue
              }
              let tid = if self.extra_tile[ei] >= 0 {
                self.extra_tile[ei]
              } else {
                default_tile_for_extra_kind(kind)
              }
              let (u0, v0, uw, vh) = atlas_tile_rect(tid)
              let rot_y = if kind == EXTRA_KIND_ITEM || kind == EXTRA_KIND_GEAR {
                time_sec * 1.8
              } else {
                0.0
              }
              write_model_mat4_to_arena(
                self.arena,
                MODEL_MAT4_ARENA_OFF,
                self.extra_x[ei],
                self.extra_y[ei],
                self.extra_z[ei],
                0.0,
                rot_y,
                self.extra_scale[ei],
              )
              if kind == EXTRA_KIND_WATER || kind == EXTRA_KIND_CRACK_DECAL {
                port.set_blend_mode(1)
              } else {
                port.set_blend_mode(0)
              }
              port.uniform_mat4_from_arena(u_model, MODEL_MAT4_ARENA_OFF)
              port.uniform_4f(u_rect, u0, v0, uw, vh)
              port.uniform_4f(
                u_tint,
                self.extra_r[ei],
                self.extra_g[ei],
                self.extra_b[ei],
                self.extra_a[ei],
              )
              port.uniform_1f(
                u_cut,
                if kind == EXTRA_KIND_CUTOUT { 1.0 } else { 0.0 },
              )
              port.draw_arrays_bound(tvao, @webgl2.GL_TRIANGLES, 0, 36)
              total_draws = total_draws + 1
            }
            port.set_blend_mode(0)
          }
          _ => ()
        }
      }
      _ => ()
    }
  }

  // 5. Real parsed GLB Twin Moonglow & Creature mesh pass with explicit non-degenerate u_model (`SWB3-077`)
  match self.find_program(RenderProgramId::GlbInstanced) {
    Some(glb_p) => {
      let has_sheep_glb = self.glb_registry.get("MoonSheep") is Some(_)
      if has_solar_glb || has_lunar_glb || (has_sheep_glb && self.extra_len > 0) {
        port.use_program(glb_p.handle)
        match glb_p.uniforms.get("u_viewProj") {
          Some(loc) => port.uniform_mat4_from_arena(loc, vp_arena_off)
          None => ()
        }
        match glb_p.uniforms.get("u_daylight") {
          Some(loc) => port.uniform_1f(loc, daylight)
          None => ()
        }
        match glb_p.uniforms.get("u_camPos") {
          Some(loc) => port.uniform_3f(loc, cam_x, cam_y, cam_z)
          None => ()
        }
        match glb_p.uniforms.get("u_fogColor") {
          Some(loc) => port.uniform_3f(loc, fog_r, fog_g, fog_b)
          None => ()
        }
        match glb_p.uniforms.get("u_fogRange") {
          Some(loc) => port.uniform_2f(loc, fog_near, fog_far)
          None => ()
        }
        match (glb_p.uniforms.get("u_model"), glb_p.uniforms.get("u_emissiveBoost")) {
          (Some(u_model), Some(u_emiss)) => {
            match self.glb_registry.get("CitrineSolarOrb") {
              Some(gpu_asset) => {
                port.uniform_1f(u_emiss, 0.95)
                total_draws = total_draws +
                  self.draw_glb_asset_with_nodes(
                    port,
                    u_model,
                    gpu_asset,
                    solar_x,
                    solar_y,
                    solar_z,
                    time_sec * 0.9,
                    time_sec * 1.3,
                    0.65,
                  )
              }
              None => ()
            }
            match self.glb_registry.get("BluishWhiteLunarOrb") {
              Some(gpu_asset) => {
                port.uniform_1f(u_emiss, 0.95)
                total_draws = total_draws +
                  self.draw_glb_asset_with_nodes(
                    port,
                    u_model,
                    gpu_asset,
                    lunar_x,
                    lunar_y,
                    lunar_z,
                    -time_sec * 0.8,
                    time_sec * 1.1,
                    0.65,
                  )
              }
              None => ()
            }
            match self.glb_registry.get("MoonSheep") {
              Some(sheep_gpu) => {
                port.uniform_1f(u_emiss, 0.15)
                for ei = 0; ei < self.extra_len; ei = ei + 1 {
                  if self.extra_kind[ei] == EXTRA_KIND_ENTITY {
                    total_draws = total_draws +
                      self.draw_glb_asset_with_nodes(
                        port,
                        u_model,
                        sheep_gpu,
                        self.extra_x[ei],
                        self.extra_y[ei],
                        self.extra_z[ei],
                        0.0,
                        0.0,
                        self.extra_scale[ei],
                      )
                  }
                }
              }
              None => ()
            }
          }
          _ => ()
        }
      }
    }
    None => ()
  }
  self.frames_rendered = self.frames_rendered + 1
  (total_draws, packed_draws)
}

///|
/// Draws a parsed `GlbGpuAsset` applying each glTF node's hierarchical translation (`Audit P1-4`, `P3-18`),
/// with zero per-frame allocations.
fn RendererV3::draw_glb_asset_with_nodes(
  self : RendererV3,
  port : @webgl2.BrowserWebGL2Port,
  u_model : @webgl2.GpuHandle,
  gpu_asset : @webgl2.GlbGpuAsset,
  base_x : Double,
  base_y : Double,
  base_z : Double,
  rx : Double,
  ry : Double,
  scale : Double,
) -> Int {
  let nodes = gpu_asset.asset.nodes
  let ranges = gpu_asset.asset.mesh_prim_ranges
  let prims = gpu_asset.primitives
  let mut draws = 0
  if nodes.length() > 0 && ranges.length() > 0 {
    let cy = @math.cos(ry)
    let sy = @math.sin(ry)
    for ni = 0; ni < nodes.length(); ni = ni + 1 {
      let node = nodes[ni]
      if node.mesh >= 0 && node.mesh < ranges.length() {
        let mut lx = 0.0
        let mut ly = 0.0
        let mut lz = 0.0
        let mut cur = ni
        let mut depth = 0
        while cur >= 0 && cur < nodes.length() && depth < 16 {
          let (tx, ty, tz) = nodes[cur].translation
          lx = lx + tx.to_double()
          ly = ly + ty.to_double()
          lz = lz + tz.to_double()
          cur = nodes[cur].parent
          depth = depth + 1
        }
        let wx = base_x + (lx * cy + lz * sy) * scale
        let wy = base_y + ly * scale
        let wz = base_z + (-lx * sy + lz * cy) * scale
        write_model_mat4_to_arena(
          self.arena,
          MODEL_MAT4_ARENA_OFF,
          wx,
          wy,
          wz,
          rx,
          ry,
          scale,
        )
        port.uniform_mat4_from_arena(u_model, MODEL_MAT4_ARENA_OFF)
        let (start_idx, prim_cnt) = ranges[node.mesh]
        for pi = 0; pi < prim_cnt; pi = pi + 1 {
          let idx = start_idx + pi
          if idx >= 0 && idx < prims.length() {
            let prim = prims[idx]
            port.draw_elements_bound(
              prim.vao,
              @webgl2.GL_TRIANGLES,
              prim.index_count,
              @webgl2.GL_UNSIGNED_SHORT,
              0,
            )
            draws = draws + 1
          }
        }
      }
    }
  }
  if draws == 0 {
    write_model_mat4_to_arena(
      self.arena,
      MODEL_MAT4_ARENA_OFF,
      base_x,
      base_y,
      base_z,
      rx,
      ry,
      scale,
    )
    port.uniform_mat4_from_arena(u_model, MODEL_MAT4_ARENA_OFF)
    for prim in prims {
      port.draw_elements_bound(
        prim.vao,
        @webgl2.GL_TRIANGLES,
        prim.index_count,
        @webgl2.GL_UNSIGNED_SHORT,
        0,
      )
      draws = draws + 1
    }
  }
  draws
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
  if self.bloom.is_allocated() {
    self.bloom.configure(port, width, height)
  } else {
    self.bloom.prepare_lazy(width, height)
    self.bloom.mode()
  }
}

///|
/// Rebuilds all shader programs, checked uniforms, 256×256 AtlasV3 RGBA8 texture,
/// bloom graph (if previously active), retained subchunks, and retained GLB meshes
/// under a newly restored WebGL2 context generation (`SWB3-019`).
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
  let new_atlas = match upload_atlas_rgba8(port, self.atlas) {
    Ok(t) => t
    Err(e) => {
      self.atlas_tex = None
      return Err(e)
    }
  }
  self.atlas_tex = Some(new_atlas)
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
  let bloom_was_allocated = self.bloom.is_allocated()
  self.bloom.release(port)
  self.bloom.prepare_lazy(self.width, self.height)
  if bloom_was_allocated {
    let _ = self.bloom.ensure_allocated(port)
  }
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
/// Full browser context-restored handler: rebuilds programs, atlas texture, bloom,
/// subchunks, GLB assets, AND always re-initializes static live primitives (`wire_vao`/`orb_vao`/`textured_cube_vao`)
/// even on partial restore, surfacing any error cleanly (`SWB3-019`).
pub fn RendererV3::on_context_restored_live(
  self : RendererV3,
  port : @webgl2.BrowserWebGL2Port,
) -> Result[Int, @webgl2.GlError] {
  self.wire_vao = None
  self.orb_vao = None
  self.textured_cube_vao = None
  let restore_res = self.on_context_restored(port)
  let prim_res = self.init_live_primitives_checked(port)
  match (restore_res, prim_res) {
    (Ok(n), Ok(_)) => Ok(n)
    (Err(e), _) => Err(e)
    (Ok(_), Err(e)) => Err(e)
  }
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

  // Bloom pass: lazily allocate FBOs only when bloom runs (`SWB3-017`),
  // transfer depth via DEPTH24_STENCIL8 + NEAREST when FloatRtBloom active (`SWB3-016`),
  // or keep additive glow enabled in AdditiveFallback (`SWB3-017`).
  let _ = self.bloom.ensure_allocated(port)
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
