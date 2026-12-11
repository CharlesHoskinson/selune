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
/// Arena byte offset for zero-allocation first-person viewmodel perspective mat4 (`64` bytes, `[448..512)`).
pub const VIEWMODEL_PROJ_ARENA_OFF : Int = 448

///|
/// Maximum articulated creatures rendered per frame (`0` per-frame allocations).
pub const MAX_LIVE_MOBS : Int = 32

///|
/// Horizontal scale factor applied to `@render_particles.moonglow_orbit` (`0.72 * 2.65 = 1.91m` mid-field companion orbit).
pub const MOONGLOW_SCENIC_ORBIT_SCALE : Double = 2.65

///|
/// Vertical anchor offset relative to camera eye height (`+0.14m`, centered cleanly in `[240, 420]px` at 720p — `0` overlap on `#hud-left`, `#hud-right`, `#journey`, and `#hotbar` across 360°).
pub const MOONGLOW_SCENIC_Y_OFFSET : Double = 0.14

///|
/// Helical bob amplitude multiplier on `@render_particles.moonglow_orbit`'s `sy` (`±0.045m` gentle breathing bob).
pub const MOONGLOW_SCENIC_Y_BOB_SCALE : Double = 0.25

///|
/// Visible companion render scale applied to `CitrineSolarOrb` and `BluishWhiteLunarOrb` GLB meshes (~37–77px radius at 720p).
pub const MOONGLOW_SCENIC_MESH_SCALE : Double = 0.36

///|
/// Brightness of one additive Moonglow plume segment (up to three overlap at any point).
pub const MOONGLOW_TAIL_PLUME_GAIN : Double = 0.25

///|
/// Brightness of one additive Moonglow star spark.
pub const MOONGLOW_TAIL_SPARK_GAIN : Double = 0.75

///|
/// QA-only live mutant fault-injection bitmask bits (default `0`: zero impact on normal gameplay).
pub const QA_FAULT_UNBIND_PACKED_ATLAS : Int = 1

///|
pub const QA_FAULT_DISABLE_SHRINE_BEACON : Int = 2

///|
pub const QA_FAULT_CLAMP_HORIZON_VOID : Int = 4

///|
pub const QA_FAULT_SOLID_CUBE_FLORA : Int = 8

///|
/// Projected screen-space bounding box of a rendered companion orb (`SC3-VIS-005`).
#derive(Eq, Debug)
pub(all) struct ProjectedOrbBounds {
  visible : Bool
  min_x : Double
  min_y : Double
  max_x : Double
  max_y : Double
  radius_px : Double
}

///|
priv struct FloraGpuEntry {
  mut vao : @webgl2.GpuHandle
  mut vbo : @webgl2.GpuHandle
  vertex_count : Int
  retained_bytes : Bytes
}

///|
/// Complete pure-MoonBit WebGL2 renderer for SelûneCraft v3 (`SWB3-011`..`SWB3-021`, `SWB3-062`, `SWB3-076`, `SWB3-077`).
pub struct RendererV3 {
  arena : @arena.StagingArena
  atlas : @atlas_v3.AtlasV3
  programs : Array[LinkedProgram]
  subchunks : @webgl2.SubchunkGpuStore
  cutout_packed_subchunks : @webgl2.SubchunkGpuStore
  translucent_subchunks : @webgl2.SubchunkGpuStore
  priv flora_entries : Map[@webgl2.SubchunkKey, FloraGpuEntry]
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
  mut cutout_draw_vaos : FixedArray[@webgl2.GpuHandle]
  mut cutout_draw_counts : FixedArray[Int]
  mut cutout_draw_ox : FixedArray[Double]
  mut cutout_draw_oy : FixedArray[Double]
  mut cutout_draw_oz : FixedArray[Double]
  mut cutout_draw_len : Int
  mut translucent_draw_vaos : FixedArray[@webgl2.GpuHandle]
  mut translucent_draw_counts : FixedArray[Int]
  mut translucent_draw_ox : FixedArray[Double]
  mut translucent_draw_oy : FixedArray[Double]
  mut translucent_draw_oz : FixedArray[Double]
  mut translucent_draw_len : Int
  mut flora_draw_vaos : FixedArray[@webgl2.GpuHandle]
  mut flora_draw_counts : FixedArray[Int]
  mut flora_draw_len : Int
  mut total_quads : Int
  mut wire_vao : @webgl2.GpuHandle?
  mut orb_vao : @webgl2.GpuHandle?
  mut textured_cube_vao : @webgl2.GpuHandle?
  extra_kind : FixedArray[Int]
  extra_tile : FixedArray[Int]
  extra_top_tile : FixedArray[Int]
  extra_bottom_tile : FixedArray[Int]
  extra_x : FixedArray[Double]
  extra_y : FixedArray[Double]
  extra_z : FixedArray[Double]
  extra_scale : FixedArray[Double]
  extra_r : FixedArray[Double]
  extra_g : FixedArray[Double]
  extra_b : FixedArray[Double]
  extra_a : FixedArray[Double]
  mut extra_len : Int
  mob_kind : FixedArray[Int]
  mob_x : FixedArray[Double]
  mob_y : FixedArray[Double]
  mob_z : FixedArray[Double]
  mob_yaw : FixedArray[Double]
  mob_speed : FixedArray[Double]
  mob_hurt : FixedArray[Double]
  mob_phase : FixedArray[Double]
  mut mob_len : Int
  mut last_packed_atlas_bound : Bool
  mut last_packed_atlas_checked : Bool
  mut qa_fault_mask : Int
  mut moonglow_follow_init : Bool
  mut moonglow_follow_x : Double
  mut moonglow_follow_y : Double
  mut moonglow_follow_z : Double
  mut moonglow_last_time_sec : Double
  moonglow_tail : @render_particles.MoonglowTailPool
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
    cutout_packed_subchunks: @webgl2.SubchunkGpuStore::new(),
    translucent_subchunks: @webgl2.SubchunkGpuStore::new(),
    flora_entries: Map([]),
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
    cutout_draw_vaos: FixedArray::make(init_draw_cap, quad_vao),
    cutout_draw_counts: FixedArray::make(init_draw_cap, 0),
    cutout_draw_ox: FixedArray::make(init_draw_cap, 0.0),
    cutout_draw_oy: FixedArray::make(init_draw_cap, 0.0),
    cutout_draw_oz: FixedArray::make(init_draw_cap, 0.0),
    cutout_draw_len: 0,
    translucent_draw_vaos: FixedArray::make(init_draw_cap, quad_vao),
    translucent_draw_counts: FixedArray::make(init_draw_cap, 0),
    translucent_draw_ox: FixedArray::make(init_draw_cap, 0.0),
    translucent_draw_oy: FixedArray::make(init_draw_cap, 0.0),
    translucent_draw_oz: FixedArray::make(init_draw_cap, 0.0),
    translucent_draw_len: 0,
    flora_draw_vaos: FixedArray::make(init_draw_cap, quad_vao),
    flora_draw_counts: FixedArray::make(init_draw_cap, 0),
    flora_draw_len: 0,
    total_quads: 0,
    wire_vao: None,
    orb_vao: None,
    textured_cube_vao: None,
    extra_kind: FixedArray::make(MAX_LIVE_EXTRAS, 0),
    extra_tile: FixedArray::make(MAX_LIVE_EXTRAS, -1),
    extra_top_tile: FixedArray::make(MAX_LIVE_EXTRAS, -1),
    extra_bottom_tile: FixedArray::make(MAX_LIVE_EXTRAS, -1),
    extra_x: FixedArray::make(MAX_LIVE_EXTRAS, 0.0),
    extra_y: FixedArray::make(MAX_LIVE_EXTRAS, 0.0),
    extra_z: FixedArray::make(MAX_LIVE_EXTRAS, 0.0),
    extra_scale: FixedArray::make(MAX_LIVE_EXTRAS, 1.0),
    extra_r: FixedArray::make(MAX_LIVE_EXTRAS, 1.0),
    extra_g: FixedArray::make(MAX_LIVE_EXTRAS, 1.0),
    extra_b: FixedArray::make(MAX_LIVE_EXTRAS, 1.0),
    extra_a: FixedArray::make(MAX_LIVE_EXTRAS, 1.0),
    extra_len: 0,
    mob_kind: FixedArray::make(MAX_LIVE_MOBS, 1),
    mob_x: FixedArray::make(MAX_LIVE_MOBS, 0.0),
    mob_y: FixedArray::make(MAX_LIVE_MOBS, 0.0),
    mob_z: FixedArray::make(MAX_LIVE_MOBS, 0.0),
    mob_yaw: FixedArray::make(MAX_LIVE_MOBS, 0.0),
    mob_speed: FixedArray::make(MAX_LIVE_MOBS, 0.0),
    mob_hurt: FixedArray::make(MAX_LIVE_MOBS, 0.0),
    mob_phase: FixedArray::make(MAX_LIVE_MOBS, 0.0),
    mob_len: 0,
    last_packed_atlas_bound: false,
    last_packed_atlas_checked: false,
    qa_fault_mask: 0,
    moonglow_follow_init: false,
    moonglow_follow_x: 0.0,
    moonglow_follow_y: 0.0,
    moonglow_follow_z: 0.0,
    moonglow_last_time_sec: 0.0,
    moonglow_tail: @render_particles.MoonglowTailPool::new(),
  })
}

///|
/// Advances the zero-allocation smooth Moonglow companion follow anchor toward `(cam_x, cam_y, cam_z)`
/// at a serene glide speed (`rate = 0.95/s`, max step `<= 1.35 * dt`), snapping only on first frame
/// or after a teleport exceeding `16m`.
pub fn RendererV3::step_moonglow_follow(
  self : RendererV3,
  time_sec : Double,
  cam_x : Double,
  cam_y : Double,
  cam_z : Double,
) -> (Double, Double, Double) {
  let dt = if !self.moonglow_follow_init {
    0.0
  } else {
    let raw = time_sec - self.moonglow_last_time_sec
    if raw < 0.0 {
      0.0
    } else if raw > 0.25 {
      0.25
    } else {
      raw
    }
  }
  self.moonglow_last_time_sec = time_sec
  let dx = cam_x - self.moonglow_follow_x
  let dy = cam_y - self.moonglow_follow_y
  let dz = cam_z - self.moonglow_follow_z
  let d2 = dx * dx + dy * dy + dz * dz
  if !self.moonglow_follow_init || d2 > 256.0 {
    self.moonglow_follow_x = cam_x
    self.moonglow_follow_y = cam_y
    self.moonglow_follow_z = cam_z
    self.moonglow_follow_init = true
  } else if dt > 0.0 && d2 > 1.0e-8 {
    let dist = d2.sqrt()
    let desired = dist * (1.0 - @math.exp(-0.95 * dt))
    let max_step = 1.35 * dt
    let step = if desired > max_step { max_step } else { desired }
    let frac = if dist > 1.0e-6 { step / dist } else { 0.0 }
    self.moonglow_follow_x = self.moonglow_follow_x + dx * frac
    self.moonglow_follow_y = self.moonglow_follow_y + dy * frac
    self.moonglow_follow_z = self.moonglow_follow_z + dz * frac
  }
  (self.moonglow_follow_x, self.moonglow_follow_y, self.moonglow_follow_z)
}

///|
/// Live reflection check verifying the linked `ChunkPackedV3` WebGL2 program has an active `u_atlas` uniform
/// and its fragment source samples `texture(u_atlas, ...)` (`SC3-VIS-001`, zero hardcoded constants).
pub fn RendererV3::packed_shader_uses_atlas(
  self : RendererV3,
  port : @webgl2.BrowserWebGL2Port,
) -> Bool {
  match self.find_program(RenderProgramId::ChunkPackedV3) {
    Some(p) =>
      p.uniforms.get("u_atlas") is Some(_) &&
      port.program_has_active_uniform(p.handle, "u_atlas") &&
      packed_terrain_v3_fs().contains("texture(u_atlas,")
    None => false
  }
}

///|
/// Live driver-verified texture binding state for `ChunkPackedV3` unit 0 (`SC3-VIS-001`).
pub fn RendererV3::packed_shader_atlas_bound(self : RendererV3) -> Bool {
  self.atlas_tex is Some(_) &&
  self.last_packed_atlas_checked &&
  self.last_packed_atlas_bound &&
  (self.qa_fault_mask & QA_FAULT_UNBIND_PACKED_ATLAS) == 0
}

///|
/// Whether Shrine beacon & emissive illumination is active (false when `QA_FAULT_DISABLE_SHRINE_BEACON` is set).
pub fn RendererV3::shrine_beacon_enabled(self : RendererV3) -> Bool {
  (self.qa_fault_mask & QA_FAULT_DISABLE_SHRINE_BEACON) == 0
}

///|
/// Returns the active QA fault-injection bitmask (`0` in normal gameplay).
pub fn RendererV3::qa_fault_mask(self : RendererV3) -> Int {
  self.qa_fault_mask
}

///|
/// Sets the QA-only live mutant fault-injection bitmask (`0..15`), forcing a fresh atlas binding probe next frame.
pub fn RendererV3::set_qa_fault_mask(self : RendererV3, mask : Int) -> Int {
  self.qa_fault_mask = mask & 15
  self.last_packed_atlas_checked = false
  self.qa_fault_mask
}

///|
/// Toggles a named QA-only live mutant fault (`unbind_packed_atlas`, `disable_shrine_beacon`,
/// `clamp_horizon_void`, `solid_cube_flora`, or `reset`), returning the updated bitmask.
pub fn RendererV3::set_qa_fault(
  self : RendererV3,
  name : String,
  enabled : Bool,
) -> Int {
  if name == "reset" {
    return self.set_qa_fault_mask(0)
  }
  let bit = if name == "unbind_packed_atlas" {
    QA_FAULT_UNBIND_PACKED_ATLAS
  } else if name == "disable_shrine_beacon" {
    QA_FAULT_DISABLE_SHRINE_BEACON
  } else if name == "clamp_horizon_void" {
    QA_FAULT_CLAMP_HORIZON_VOID
  } else if name == "solid_cube_flora" {
    QA_FAULT_SOLID_CUBE_FLORA
  } else {
    0
  }
  if bit == 0 {
    return self.qa_fault_mask
  }
  let next = if enabled {
    self.qa_fault_mask | bit
  } else {
    self.qa_fault_mask & (15 ^ bit)
  }
  self.set_qa_fault_mask(next)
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
/// Resets zero-alloc articulated creature submission pool for the current frame.
pub fn RendererV3::begin_live_mobs(self : RendererV3) -> Unit {
  self.mob_len = 0
}

///|
/// Enqueues an articulated live creature (`kind_id`: `0=moonwisp`, `1=MoonSheep`, `2=UmbraSlime`, `3=StarStalker`)
/// with real facing `yaw`, movement `speed`, `hurt` flash (`0..1`), and `anim_phase` (zero allocations).
pub fn RendererV3::push_live_mob(
  self : RendererV3,
  kind_id : Int,
  x : Double,
  y : Double,
  z : Double,
  yaw : Double,
  speed : Double,
  hurt : Double,
  anim_phase : Double,
) -> Bool {
  if self.mob_len >= MAX_LIVE_MOBS {
    return false
  }
  let i = self.mob_len
  self.mob_kind[i] = kind_id
  self.mob_x[i] = x
  self.mob_y[i] = y
  self.mob_z[i] = z
  self.mob_yaw[i] = yaw
  self.mob_speed[i] = speed
  self.mob_hurt[i] = hurt
  self.mob_phase[i] = anim_phase
  self.mob_len = i + 1
  true
}

///|
pub fn RendererV3::live_mob_count(self : RendererV3) -> Int {
  self.mob_len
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
/// Maps a canonical side/icon tile ID to `(top_tile, side_tile, bottom_tile)` so multi-face
/// blocks (Grass, Moonwood Log, Moon Marble, Crafting Table, Furnace, Chest, Silverpine Log,
/// Canyon Sandstone, Glow Cactus) display upright sides with authentic top and bottom faces.
pub fn resolve_block_face_tiles(side_tile : Int) -> (Int, Int, Int) {
  match side_tile {
    0 | 1 => (0, 1, 2) // Grass: green top, upright grass-side, dirt bottom
    6 | 7 => (7, 6, 7) // Moonwood Log: rings ±Y, bark sides
    9 | 14 => (9, 14, 9) // Moon Marble: marble ±Y, rune sides
    20 | 21 => (20, 21, 16) // Crafting Table: grid top, tools side, planks bottom
    22 | 25 => (25, 22, 25) // Silverfire Furnace
    26 | 28 => (28, 26, 28) // Moonstone Chest
    33 | 34 => (34, 33, 34) // Silverpine Log
    36 | 37 => (36, 37, 36) // Canyon Sandstone
    39 | 40 => (40, 39, 40) // Glow Cactus
    _ => (side_tile, side_tile, side_tile)
  }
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
  let (top_t, side_t, bot_t) = if kind == EXTRA_KIND_HELD_ITEM ||
    kind == EXTRA_KIND_ITEM {
    if tile_id >= 0 {
      resolve_block_face_tiles(tile_id)
    } else {
      (-1, -1, -1)
    }
  } else {
    (tile_id, tile_id, tile_id)
  }
  self.push_live_block_extra(
    kind, top_t, side_t, bot_t, x, y, z, scale, r, g, b, a,
  )
}

///|
/// Enqueues a multi-face textured block extra-pass instance with explicit `(top_tile, side_tile, bottom_tile)`.
pub fn RendererV3::push_live_block_extra(
  self : RendererV3,
  kind : Int,
  top_tile : Int,
  side_tile : Int,
  bottom_tile : Int,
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
  self.extra_tile[i] = side_tile
  self.extra_top_tile[i] = top_tile
  self.extra_bottom_tile[i] = bottom_tile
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
/// Writes a full column-major 4×4 TRS matrix (`T * Ry(ry) * Rx(rx) * Rz(rz) * diag(scx, scy, scz)`)
/// directly into `StagingArena` at `byte_off` (`64` bytes, zero heap allocations).
pub fn write_trs_mat4_to_arena(
  arena : @arena.StagingArena,
  byte_off : Int,
  tx : Double,
  ty : Double,
  tz : Double,
  rx : Double,
  ry : Double,
  rz : Double,
  scx : Double,
  scy : Double,
  scz : Double,
) -> Unit {
  let cx = @math.cos(rx)
  let sx = @math.sin(rx)
  let cy = @math.cos(ry)
  let sy = @math.sin(ry)
  let cz = @math.cos(rz)
  let sz = @math.sin(rz)
  // R = Ry * Rx * Rz
  let m00 = (cy * cz + sy * sx * sz) * scx
  let m10 = cx * sz * scx
  let m20 = (-sy * cz + cy * sx * sz) * scx
  let m01 = (-cy * sz + sy * sx * cz) * scy
  let m11 = cx * cz * scy
  let m21 = (sy * sz + cy * sx * cz) * scy
  let m02 = sy * cx * scz
  let m12 = -sx * scz
  let m22 = cy * cx * scz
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
  write_trs_mat4_to_arena(
    arena, byte_off, tx, ty, tz, rx, ry, 0.0, scale, scale, scale,
  )
}

///|
/// Computes articulated per-node joint pose `(off_x, off_y, off_z, j_rx, j_ry, j_rz, sc_x, sc_y, sc_z)`
/// for SelûneCraft v3 creature GLBs (`0=moonwisp`, `1=MoonSheep`, `2=UmbraSlime`, `3=StarStalker`).
pub fn compute_creature_node_pose(
  kind_id : Int,
  node_name : String,
  node_idx : Int,
  phase : Double,
  speed : Double,
) -> (Double, Double, Double, Double, Double, Double, Double, Double, Double) {
  let raw_amp = speed * 0.9 + 0.25
  let amp = if raw_amp < 0.25 {
    0.25
  } else if raw_amp > 1.0 {
    1.0
  } else {
    raw_amp
  }
  let s = @math.sin(phase)
  if kind_id == 1 {
    // MoonSheep: diagonal 4-leg stride + body gait bob/roll + grazing head nod & sway
    let bob = s.abs() * 0.05 * amp
    if node_name == "MoonSheep_leg_fl" ||
      node_name == "MoonSheep_leg_br" ||
      (node_name.is_empty() && (node_idx == 4 || node_idx == 3)) {
      (0.0, 0.0, 0.0, s * 0.65 * amp, 0.0, 0.0, 1.0, 1.0, 1.0)
    } else if node_name == "MoonSheep_leg_fr" ||
      node_name == "MoonSheep_leg_bl" ||
      (node_name.is_empty() && (node_idx == 5 || node_idx == 2)) {
      (0.0, 0.0, 0.0, -s * 0.65 * amp, 0.0, 0.0, 1.0, 1.0, 1.0)
    } else if node_name == "MoonSheep_body" ||
      (node_name.is_empty() && node_idx == 1) {
      (0.0, bob, 0.0, 0.0, 0.0, s * 0.045 * amp, 1.0, 1.0, 1.0)
    } else if node_name == "MoonSheep_head" ||
      (node_name.is_empty() && node_idx == 0) {
      let nod = 0.08 + @math.sin(phase * 0.5) * 0.14 * amp
      let sway = @math.cos(phase * 0.45) * 0.18 * amp
      (0.0, bob, 0.0, nod, sway, 0.0, 1.0, 1.0, 1.0)
    } else {
      (0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 1.0, 1.0, 1.0)
    }
  } else if kind_id == 3 {
    // StarStalker: bipedal leg stride + counter-swinging arms + prowling torso lean + eerie head tilt
    let bob = s.abs() * 0.04 * amp
    if node_name == "StarStalker_leg_l" ||
      (node_name.is_empty() && node_idx == 0) {
      (0.0, 0.0, 0.0, s * 0.72 * amp, 0.0, 0.0, 1.0, 1.0, 1.0)
    } else if node_name == "StarStalker_leg_r" ||
      (node_name.is_empty() && node_idx == 1) {
      (0.0, 0.0, 0.0, -s * 0.72 * amp, 0.0, 0.0, 1.0, 1.0, 1.0)
    } else if node_name == "StarStalker_arm_l" ||
      (node_name.is_empty() && node_idx == 2) {
      (0.0, bob, 0.0, -s * 0.62 * amp, 0.0, -0.08, 1.0, 1.0, 1.0)
    } else if node_name == "StarStalker_arm_r" ||
      (node_name.is_empty() && node_idx == 3) {
      (0.0, bob, 0.0, s * 0.62 * amp, 0.0, 0.08, 1.0, 1.0, 1.0)
    } else if node_name == "StarStalker_torso" ||
      (node_name.is_empty() && node_idx == 5) {
      (0.0, bob, 0.0, 0.10 * amp, 0.0, s * 0.04 * amp, 1.0, 1.0, 1.0)
    } else if node_name == "StarStalker_head" ||
      (node_name.is_empty() && node_idx == 4) {
      let tilt = @math.cos(phase * 0.5) * 0.16
      let nod = 0.05 + @math.sin(phase * 0.6) * 0.10
      (0.0, bob, 0.0, nod, 0.0, tilt, 1.0, 1.0, 1.0)
    } else {
      (0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 1.0, 1.0, 1.0)
    }
  } else if kind_id == 0 {
    // moonwisp: vertical helical hover bob + continuously spinning/tilting orbital ring around core
    let hover = s * 0.18
    if node_name == "moonwisp_ring" || (node_name.is_empty() && node_idx == 1) {
      let rx = 0.45 + @math.sin(phase * 0.7) * 0.35
      let ry = phase * 1.85
      let rz = @math.cos(phase * 0.6) * 0.25
      (0.0, hover, 0.0, rx, ry, rz, 1.0, 1.0, 1.0)
    } else {
      (0.0, hover, 0.0, 0.0, phase * 0.45, 0.0, 1.0, 1.0, 1.0)
    }
  } else {
    // UmbraSlime (kind == 2): elastic hop arc + volume-preserving squash-and-stretch
    let hop = if s > 0.0 { s * 0.38 * amp } else { 0.0 }
    let raw_sy = 1.0 + 0.26 * @math.cos(phase * 2.0) * amp
    let sy = if raw_sy < 0.65 { 0.65 } else { raw_sy }
    let sxz = 1.0 / sy.sqrt()
    (0.0, hop, 0.0, 0.0, 0.0, 0.0, sxz, sy, sxz)
  }
}

///|
/// Writes a column-major perspective projection matrix into `StagingArena` at `byte_off` (zero allocations).
fn write_perspective_mat4_to_arena(
  arena : @arena.StagingArena,
  byte_off : Int,
  fovy_deg : Double,
  aspect : Double,
  near : Double,
  far : Double,
) -> Unit {
  let safe_aspect = if aspect >= 0.2 && aspect <= 8.0 { aspect } else { 1.7777 }
  let fovy = fovy_deg * (@math.PI / 180.0)
  let f = 1.0 / @math.tan(fovy * 0.5)
  let nf = 1.0 / (near - far)
  let _ = arena.write_f32(byte_off + 0, Float::from_double(f / safe_aspect))
  let _ = arena.write_f32(byte_off + 4, (0.0 : Float))
  let _ = arena.write_f32(byte_off + 8, (0.0 : Float))
  let _ = arena.write_f32(byte_off + 12, (0.0 : Float))
  let _ = arena.write_f32(byte_off + 16, (0.0 : Float))
  let _ = arena.write_f32(byte_off + 20, Float::from_double(f))
  let _ = arena.write_f32(byte_off + 24, (0.0 : Float))
  let _ = arena.write_f32(byte_off + 28, (0.0 : Float))
  let _ = arena.write_f32(byte_off + 32, (0.0 : Float))
  let _ = arena.write_f32(byte_off + 36, (0.0 : Float))
  let _ = arena.write_f32(byte_off + 40, Float::from_double((far + near) * nf))
  let _ = arena.write_f32(byte_off + 44, (-1.0 : Float))
  let _ = arena.write_f32(byte_off + 48, (0.0 : Float))
  let _ = arena.write_f32(byte_off + 52, (0.0 : Float))
  let _ = arena.write_f32(
    byte_off + 56,
    Float::from_double(2.0 * far * near * nf),
  )
  let _ = arena.write_f32(byte_off + 60, (0.0 : Float))
}

///|
/// Writes a column-major 4×4 TRS matrix (`Ry * Rx * Rz * S + T`, matching v2 `mat4_write_trs`)
/// directly into `StagingArena` at `byte_off` with zero heap allocations.
fn write_trs_yxz_mat4_to_arena(
  arena : @arena.StagingArena,
  byte_off : Int,
  tx : Double,
  ty : Double,
  tz : Double,
  rx : Double,
  ry : Double,
  rz : Double,
  scale : Double,
) -> Unit {
  let cx = @math.cos(rx)
  let sx = @math.sin(rx)
  let cy = @math.cos(ry)
  let sy = @math.sin(ry)
  let cz = @math.cos(rz)
  let sz = @math.sin(rz)
  let r00 = cy * cz + sy * sx * sz
  let r01 = cz * sy * sx - cy * sz
  let r02 = cx * sy
  let r10 = cx * sz
  let r11 = cx * cz
  let r12 = -sx
  let r20 = cy * sx * sz - cz * sy
  let r21 = sy * sz + cy * cz * sx
  let r22 = cy * cx
  let _ = arena.write_f32(byte_off + 0, Float::from_double(r00 * scale))
  let _ = arena.write_f32(byte_off + 4, Float::from_double(r10 * scale))
  let _ = arena.write_f32(byte_off + 8, Float::from_double(r20 * scale))
  let _ = arena.write_f32(byte_off + 12, (0.0 : Float))
  let _ = arena.write_f32(byte_off + 16, Float::from_double(r01 * scale))
  let _ = arena.write_f32(byte_off + 20, Float::from_double(r11 * scale))
  let _ = arena.write_f32(byte_off + 24, Float::from_double(r21 * scale))
  let _ = arena.write_f32(byte_off + 28, (0.0 : Float))
  let _ = arena.write_f32(byte_off + 32, Float::from_double(r02 * scale))
  let _ = arena.write_f32(byte_off + 36, Float::from_double(r12 * scale))
  let _ = arena.write_f32(byte_off + 40, Float::from_double(r22 * scale))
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
    8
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

  // 6 faces x 2 outward CCW triangles of unit cube [-0.5, 0.5]^3 (36 vertices).
  // Vertex order per face is (top-left, bottom-left, bottom-right, top-right) with upright UVs
  // (`v=0` at top `+Y`, `v=1` at bottom `-Y`) so held Grass and other blocks are never upside-down or sideways.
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
  // +Y (top)
  push_quad(-0.5, 0.5, -0.5, -0.5, 0.5, 0.5, 0.5, 0.5, 0.5, 0.5, 0.5, -0.5, 0.0, 1.0, 0.0)
  // -Y (bottom)
  push_quad(-0.5, -0.5, 0.5, -0.5, -0.5, -0.5, 0.5, -0.5, -0.5, 0.5, -0.5, 0.5, 0.0, -1.0, 0.0)
  // +X (right, upright: y=+0.5 -> v=0, y=-0.5 -> v=1)
  push_quad(0.5, 0.5, 0.5, 0.5, -0.5, 0.5, 0.5, -0.5, -0.5, 0.5, 0.5, -0.5, 1.0, 0.0, 0.0)
  // -X (left, upright: y=+0.5 -> v=0, y=-0.5 -> v=1)
  push_quad(-0.5, 0.5, -0.5, -0.5, -0.5, -0.5, -0.5, -0.5, 0.5, -0.5, 0.5, 0.5, -1.0, 0.0, 0.0)
  // +Z (front, upright: y=+0.5 -> v=0, y=-0.5 -> v=1)
  push_quad(-0.5, 0.5, 0.5, -0.5, -0.5, 0.5, 0.5, -0.5, 0.5, 0.5, 0.5, 0.5, 0.0, 0.0, 1.0)
  // -Z (back, upright: y=+0.5 -> v=0, y=-0.5 -> v=1)
  push_quad(0.5, 0.5, -0.5, 0.5, -0.5, -0.5, -0.5, -0.5, -0.5, -0.5, 0.5, -0.5, 0.0, 0.0, -1.0)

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

  let cut_needed = self.cutout_packed_subchunks.resident_count()
  if cut_needed > self.cutout_draw_vaos.length() {
    let mut cap = self.cutout_draw_vaos.length()
    while cap < cut_needed {
      cap = cap * 2
    }
    self.cutout_draw_vaos = FixedArray::make(cap, self.quad_vao)
    self.cutout_draw_counts = FixedArray::make(cap, 0)
    self.cutout_draw_ox = FixedArray::make(cap, 0.0)
    self.cutout_draw_oy = FixedArray::make(cap, 0.0)
    self.cutout_draw_oz = FixedArray::make(cap, 0.0)
  }
  let mut cidx = 0
  self.cutout_packed_subchunks.entries.each(fn(key, entry) {
    self.cutout_draw_vaos[cidx] = entry.vao
    self.cutout_draw_counts[cidx] = entry.vertex_count
    self.cutout_draw_ox[cidx] = (key.cx * 16).to_double()
    self.cutout_draw_oy[cidx] = (key.sy * 16).to_double()
    self.cutout_draw_oz[cidx] = (key.cz * 16).to_double()
    quads = quads + entry.vertex_count / 6
    cidx = cidx + 1
  })
  self.cutout_draw_len = cidx

  let tr_needed = self.translucent_subchunks.resident_count()
  if tr_needed > self.translucent_draw_vaos.length() {
    let mut cap = self.translucent_draw_vaos.length()
    while cap < tr_needed {
      cap = cap * 2
    }
    self.translucent_draw_vaos = FixedArray::make(cap, self.quad_vao)
    self.translucent_draw_counts = FixedArray::make(cap, 0)
    self.translucent_draw_ox = FixedArray::make(cap, 0.0)
    self.translucent_draw_oy = FixedArray::make(cap, 0.0)
    self.translucent_draw_oz = FixedArray::make(cap, 0.0)
  }
  let mut tidx = 0
  self.translucent_subchunks.entries.each(fn(key, entry) {
    self.translucent_draw_vaos[tidx] = entry.vao
    self.translucent_draw_counts[tidx] = entry.vertex_count
    self.translucent_draw_ox[tidx] = (key.cx * 16).to_double()
    self.translucent_draw_oy[tidx] = (key.sy * 16).to_double()
    self.translucent_draw_oz[tidx] = (key.cz * 16).to_double()
    quads = quads + entry.vertex_count / 6
    tidx = tidx + 1
  })
  self.translucent_draw_len = tidx

  let fl_needed = self.flora_entries.length()
  if fl_needed > self.flora_draw_vaos.length() {
    let mut cap = self.flora_draw_vaos.length()
    while cap < fl_needed {
      cap = cap * 2
    }
    self.flora_draw_vaos = FixedArray::make(cap, self.quad_vao)
    self.flora_draw_counts = FixedArray::make(cap, 0)
  }
  let mut fidx = 0
  self.flora_entries.each(fn(_key, entry) {
    self.flora_draw_vaos[fidx] = entry.vao
    self.flora_draw_counts[fidx] = entry.vertex_count
    quads = quads + entry.vertex_count / 6
    fidx = fidx + 1
  })
  self.flora_draw_len = fidx
  self.total_quads = quads
}

///|
fn RendererV3::copy_bytes_to_upload_scratch(
  self : RendererV3,
  bytes : Bytes,
) -> Int {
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
  n
}

///|
pub fn RendererV3::cutout_subchunk_count(self : RendererV3) -> Int {
  self.cutout_packed_subchunks.resident_count()
}

///|
pub fn RendererV3::translucent_subchunk_count(self : RendererV3) -> Int {
  self.translucent_subchunks.resident_count()
}

///|
pub fn RendererV3::flora_subchunk_count(self : RendererV3) -> Int {
  self.flora_entries.length()
}

///|
/// Uploads or clears a packed v1 opaque subchunk strictly enforcing `0 <= sy < 3` (`SUBCHUNKS_PER_COLUMN`, `SWB3-014`).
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
/// Uploads a packed v1 opaque subchunk from immutable `Bytes` using reusable scratch storage.
pub fn[P : @webgl2.WebGL2Port] RendererV3::upload_v3_subchunk_bytes(
  self : RendererV3,
  port : P,
  cx : Int,
  sy : Int,
  cz : Int,
  bytes : Bytes,
) -> Result[Unit, @webgl2.GlError] {
  let n = self.copy_bytes_to_upload_scratch(bytes)
  self.upload_v3_subchunk(port, cx, sy, cz, self.upload_scratch, n)
}

///|
/// Uploads or clears a packed v1 cutout subchunk (`PASS_CUTOUT`: Leaves, SilverpineLeaves, Door).
pub fn[P : @webgl2.WebGL2Port] RendererV3::upload_v3_cutout_packed_bytes(
  self : RendererV3,
  port : P,
  cx : Int,
  sy : Int,
  cz : Int,
  bytes : Bytes,
) -> Result[Unit, @webgl2.GlError] {
  if sy < 0 || sy >= SUBCHUNKS_PER_COLUMN {
    return Err(
      @webgl2.GlError::OutOfBounds(
        "cutout subchunk sy=\{sy} outside valid range 0..\{SUBCHUNKS_PER_COLUMN - 1}",
      ),
    )
  }
  let n = self.copy_bytes_to_upload_scratch(bytes)
  if !@proofs.v3_upload_fits(self.upload_scratch.length(), 0, n) {
    return Err(
      @webgl2.GlError::OutOfBounds("cutout subchunk upload rejected by v3_upload_fits"),
    )
  }
  let key : @webgl2.SubchunkKey = { cx, sy, cz }
  match
    self.cutout_packed_subchunks.replace_subchunk(
      port,
      key,
      self.upload_scratch,
      0,
      n,
      0,
    ) {
    Ok(_) => {
      self.rebuild_draw_list()
      Ok(())
    }
    Err(e) => Err(e)
  }
}

///|
/// Uploads or clears a packed v1 translucent subchunk (`PASS_WATER`: Water, Starlight Glass).
pub fn[P : @webgl2.WebGL2Port] RendererV3::upload_v3_translucent_bytes(
  self : RendererV3,
  port : P,
  cx : Int,
  sy : Int,
  cz : Int,
  bytes : Bytes,
) -> Result[Unit, @webgl2.GlError] {
  if sy < 0 || sy >= SUBCHUNKS_PER_COLUMN {
    return Err(
      @webgl2.GlError::OutOfBounds(
        "translucent subchunk sy=\{sy} outside valid range 0..\{SUBCHUNKS_PER_COLUMN - 1}",
      ),
    )
  }
  let n = self.copy_bytes_to_upload_scratch(bytes)
  if !@proofs.v3_upload_fits(self.upload_scratch.length(), 0, n) {
    return Err(
      @webgl2.GlError::OutOfBounds("translucent subchunk upload rejected by v3_upload_fits"),
    )
  }
  let key : @webgl2.SubchunkKey = { cx, sy, cz }
  match
    self.translucent_subchunks.replace_subchunk(
      port,
      key,
      self.upload_scratch,
      0,
      n,
      0,
    ) {
    Ok(_) => {
      self.rebuild_draw_list()
      Ok(())
    }
    Err(e) => Err(e)
  }
}

///|
/// Uploads or clears crossed-quad flora geometry (`32 B/vert`: `[wx, wy, wz, u, v, tile, light, emissive]`)
/// for Moonflowers (`29`), Starroot (`30`), and Torches (`21`) using `bind_pos_uv_norm_vao`.
pub fn RendererV3::upload_v3_flora_bytes(
  self : RendererV3,
  port : @webgl2.BrowserWebGL2Port,
  cx : Int,
  sy : Int,
  cz : Int,
  bytes : Bytes,
) -> Result[Unit, @webgl2.GlError] {
  if sy < 0 || sy >= SUBCHUNKS_PER_COLUMN {
    return Err(
      @webgl2.GlError::OutOfBounds(
        "flora subchunk sy=\{sy} outside valid range 0..\{SUBCHUNKS_PER_COLUMN - 1}",
      ),
    )
  }
  let n = bytes.length()
  if n % 32 != 0 {
    return Err(
      @webgl2.GlError::BadPackedLayout(
        "flora vertex payload length \{n} is not a multiple of 32 bytes",
      ),
    )
  }
  let key : @webgl2.SubchunkKey = { cx, sy, cz }
  match self.flora_entries.get(key) {
    Some(prev) => {
      let _ = @webgl2.WebGL2Port::delete_vao(port, prev.vao)
      let _ = @webgl2.WebGL2Port::delete_buffer(port, prev.vbo)
      self.flora_entries.remove(key)
    }
    None => ()
  }
  if n == 0 {
    self.rebuild_draw_list()
    return Ok(())
  }
  let _ = self.copy_bytes_to_upload_scratch(bytes)
  if !@proofs.v3_upload_fits(self.upload_scratch.length(), 0, n) {
    return Err(
      @webgl2.GlError::OutOfBounds("flora upload rejected by v3_upload_fits"),
    )
  }
  let vao = match @webgl2.WebGL2Port::create_vao(port) {
    Ok(h) => h
    Err(e) => return Err(e)
  }
  let vbo = match @webgl2.WebGL2Port::create_buffer(port) {
    Ok(h) => h
    Err(e) => {
      let _ = @webgl2.WebGL2Port::delete_vao(port, vao)
      return Err(e)
    }
  }
  match
    @webgl2.WebGL2Port::buffer_data_bytes(
      port,
      vbo,
      @webgl2.GL_ARRAY_BUFFER,
      self.upload_scratch,
      0,
      n,
      @webgl2.GL_STATIC_DRAW,
    ) {
    Ok(_) => ()
    Err(e) => {
      let _ = @webgl2.WebGL2Port::delete_vao(port, vao)
      let _ = @webgl2.WebGL2Port::delete_buffer(port, vbo)
      return Err(e)
    }
  }
  let _ = port.bind_pos_uv_norm_vao(vao, vbo)
  self.flora_entries.set(key, {
    vao,
    vbo,
    vertex_count: n / 32,
    retained_bytes: bytes,
  })
  self.rebuild_draw_list()
  Ok(())
}

///|
/// Convenience 4-pass subchunk uploader (`opaque`, `cutout_packed`, `flora`, `translucent`).
pub fn RendererV3::upload_v3_subchunk_passes(
  self : RendererV3,
  port : @webgl2.BrowserWebGL2Port,
  cx : Int,
  sy : Int,
  cz : Int,
  opaque_bytes : Bytes,
  cutout_packed_bytes : Bytes,
  flora_bytes : Bytes,
  translucent_bytes : Bytes,
) -> Result[Unit, @webgl2.GlError] {
  match self.upload_v3_subchunk_bytes(port, cx, sy, cz, opaque_bytes) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  match
    self.upload_v3_cutout_packed_bytes(port, cx, sy, cz, cutout_packed_bytes) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  match self.upload_v3_flora_bytes(port, cx, sy, cz, flora_bytes) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  self.upload_v3_translucent_bytes(port, cx, sy, cz, translucent_bytes)
}

///|
pub fn[P : @webgl2.WebGL2Port] RendererV3::evict_v3_chunk(
  self : RendererV3,
  port : P,
  cx : Int,
  cz : Int,
) -> Int {
  let n0 = self.subchunks.evict_chunk(port, cx, cz)
  let n1 = self.cutout_packed_subchunks.evict_chunk(port, cx, cz)
  let n2 = self.translucent_subchunks.evict_chunk(port, cx, cz)
  let mut n3 = 0
  for sy = 0; sy < SUBCHUNKS_PER_COLUMN; sy = sy + 1 {
    let key : @webgl2.SubchunkKey = { cx, sy, cz }
    match self.flora_entries.get(key) {
      Some(entry) => {
        let _ = port.delete_vao(entry.vao)
        let _ = port.delete_buffer(entry.vbo)
        self.flora_entries.remove(key)
        n3 = n3 + 1
      }
      None => ()
    }
  }
  if n0 + n1 + n2 + n3 > 0 {
    self.rebuild_draw_list()
  }
  n0 + n1 + n2 + n3
}

///|
pub fn[P : @webgl2.WebGL2Port] RendererV3::clear_all_subchunks(
  self : RendererV3,
  port : P,
) -> Int {
  let n0 = self.subchunks.clear_all(port)
  let n1 = self.cutout_packed_subchunks.clear_all(port)
  let n2 = self.translucent_subchunks.clear_all(port)
  let mut n3 = 0
  self.flora_entries.each(fn(_k, entry) {
    let _ = port.delete_vao(entry.vao)
    let _ = port.delete_buffer(entry.vbo)
    n3 = n3 + 1
  })
  self.flora_entries.clear()
  self.draw_len = 0
  self.cutout_draw_len = 0
  self.translucent_draw_len = 0
  self.flora_draw_len = 0
  self.total_quads = 0
  n0 + n1 + n2 + n3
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
  let qa_unbind_atlas = (self.qa_fault_mask & QA_FAULT_UNBIND_PACKED_ATLAS) != 0
  let qa_no_beacon = (self.qa_fault_mask & QA_FAULT_DISABLE_SHRINE_BEACON) != 0
  let qa_clamp_void = (self.qa_fault_mask & QA_FAULT_CLAMP_HORIZON_VOID) != 0
  let qa_solid_flora = (self.qa_fault_mask & QA_FAULT_SOLID_CUBE_FLORA) != 0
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
  // QA-only live mutant (bit 2): flat purple lower-hemisphere void below horizon while keeping upper sky & residency intact
  if qa_clamp_void {
    match (self.find_program(RenderProgramId::Particle), self.orb_vao) {
      (Some(part_p), Some(ovao)) => {
        port.set_blend_mode(0)
        port.set_depth_cull(false, false)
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
            port.uniform_3f(u_off, cam_x, cam_y - 120.0, cam_z)
            port.uniform_1f(u_scale, 240.0)
            port.uniform_3f(u_rot, 0.0, 0.0, 0.0)
            port.uniform_4f(u_col, 0.48, 0.22, 0.58, 1.0)
            port.draw_arrays_bound(ovao, @webgl2.GL_TRIANGLES, 0, 36)
            total_draws = total_draws + 1
          }
          _ => ()
        }
        port.set_depth_cull(true, true)
      }
      _ => ()
    }
  }
  // 2a/2b. Packed v3 terrain pass: opaque (pass 0, Early-Z) + cutout cubes (pass 1, leaves/doors)
  let mut packed_draws = 0
  if self.draw_len > 0 || self.cutout_draw_len > 0 {
    match self.find_program(RenderProgramId::ChunkPackedV3) {
      Some(v3_p) => {
        if qa_unbind_atlas {
          port.unbind_texture_unit(0)
        }
        if qa_unbind_atlas || !self.last_packed_atlas_checked {
          self.last_packed_atlas_bound = port.has_bound_texture_2d(0)
          self.last_packed_atlas_checked = true
        }
        port.set_blend_mode(0)
        port.set_depth_cull(true, true)
        port.use_program(v3_p.handle)
        match v3_p.uniforms.get("u_viewProj") {
          Some(loc) => port.uniform_mat4_from_arena(loc, vp_arena_off)
          None => ()
        }
        match v3_p.uniforms.get("u_atlas") {
          Some(loc) => port.uniform_1i(loc, 0)
          None => ()
        }
        match v3_p.uniforms.get("u_sunDir") {
          Some(loc) => port.uniform_3f(loc, sun_x, sun_y, sun_z)
          None => ()
        }
        match v3_p.uniforms.get("u_dayFactor") {
          Some(loc) => port.uniform_1f(loc, day_factor)
          None => ()
        }
        match v3_p.uniforms.get("u_daylight") {
          Some(loc) => port.uniform_1f(loc, daylight)
          None => ()
        }
        match v3_p.uniforms.get("u_timeSec") {
          Some(loc) => port.uniform_1f(loc, time_sec)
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
          Some(u_origin) => {
            if self.draw_len > 0 {
              match v3_p.uniforms.get("u_passMode") {
                Some(loc) =>
                  port.uniform_1f(loc, if qa_no_beacon { 10.0 } else { 0.0 })
                None => ()
              }
              for i = 0; i < self.draw_len; i = i + 1 {
                if qa_clamp_void {
                  let dx = self.draw_ox[i] + 8.0 - cam_x
                  let dz = self.draw_oz[i] + 8.0 - cam_z
                  if dx * dx + dz * dz > 324.0 {
                    continue
                  }
                }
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
            }
            if self.cutout_draw_len > 0 {
              port.set_depth_cull(true, false)
              match v3_p.uniforms.get("u_passMode") {
                Some(loc) =>
                  port.uniform_1f(loc, if qa_no_beacon { 11.0 } else { 1.0 })
                None => ()
              }
              for i = 0; i < self.cutout_draw_len; i = i + 1 {
                if qa_clamp_void {
                  let dx = self.cutout_draw_ox[i] + 8.0 - cam_x
                  let dz = self.cutout_draw_oz[i] + 8.0 - cam_z
                  if dx * dx + dz * dz > 324.0 {
                    continue
                  }
                }
                port.uniform_3f(
                  u_origin,
                  self.cutout_draw_ox[i],
                  self.cutout_draw_oy[i],
                  self.cutout_draw_oz[i],
                )
                port.draw_arrays_bound(
                  self.cutout_draw_vaos[i],
                  @webgl2.GL_TRIANGLES,
                  0,
                  self.cutout_draw_counts[i],
                )
                packed_draws = packed_draws + 1
              }
              port.set_depth_cull(true, true)
            }
          }
          None => ()
        }
        if qa_unbind_atlas {
          match self.atlas_tex {
            Some(atex) => port.bind_texture_unit(0, atex)
            None => ()
          }
        }
        total_draws = total_draws + packed_draws
      }
      None => ()
    }
  }

  // 2c. Crossed-quad alpha-cutout flora pass (Moonflower, Starroot, Torch — GL_CULL_FACE off, tex.a < 0.45 discard)
  if self.flora_draw_len > 0 && !qa_clamp_void {
    match self.find_program(RenderProgramId::ChunkCutout) {
      Some(fl_p) => {
        port.set_blend_mode(0)
        port.set_depth_cull(true, false)
        port.use_program(fl_p.handle)
        match fl_p.uniforms.get("u_viewProj") {
          Some(loc) => port.uniform_mat4_from_arena(loc, vp_arena_off)
          None => ()
        }
        match fl_p.uniforms.get("u_atlas") {
          Some(loc) => port.uniform_1i(loc, 0)
          None => ()
        }
        match fl_p.uniforms.get("u_dayFactor") {
          Some(loc) =>
            port.uniform_1f(
              loc,
              if qa_solid_flora { day_factor + 10.0 } else { day_factor },
            )
          None => ()
        }
        match fl_p.uniforms.get("u_daylight") {
          Some(loc) => port.uniform_1f(loc, daylight)
          None => ()
        }
        match fl_p.uniforms.get("u_timeSec") {
          Some(loc) => port.uniform_1f(loc, time_sec)
          None => ()
        }
        match fl_p.uniforms.get("u_camPos") {
          Some(loc) => port.uniform_3f(loc, cam_x, cam_y, cam_z)
          None => ()
        }
        match fl_p.uniforms.get("u_fogColor") {
          Some(loc) => port.uniform_3f(loc, fog_r, fog_g, fog_b)
          None => ()
        }
        match fl_p.uniforms.get("u_fogRange") {
          Some(loc) => port.uniform_2f(loc, fog_near, fog_far)
          None => ()
        }
        for i = 0; i < self.flora_draw_len; i = i + 1 {
          port.draw_arrays_bound(
            self.flora_draw_vaos[i],
            @webgl2.GL_TRIANGLES,
            0,
            self.flora_draw_counts[i],
          )
          total_draws = total_draws + 1
        }
        port.set_depth_cull(true, true)
      }
      None => ()
    }
  }
  // Companion mid-field Twin Moonglow smooth slow follow & dreamy orbit (`SC3-D-013`, `#512`)
  let (follow_x, follow_y, follow_z) = self.step_moonglow_follow(
    time_sec, cam_x, cam_y, cam_z,
  )
  let ((sx, sy, sz), (lx, ly, lz)) = @render_particles.moonglow_orbit(time_sec)
  let orbit_scale = MOONGLOW_SCENIC_ORBIT_SCALE
  let solar_x = follow_x + sx * orbit_scale
  let solar_y = follow_y + MOONGLOW_SCENIC_Y_OFFSET + sy * MOONGLOW_SCENIC_Y_BOB_SCALE
  let solar_z = follow_z + sz * orbit_scale
  let lunar_x = follow_x + lx * orbit_scale
  let lunar_y = follow_y + MOONGLOW_SCENIC_Y_OFFSET + ly * MOONGLOW_SCENIC_Y_BOB_SCALE
  let lunar_z = follow_z + lz * orbit_scale
  self.moonglow_tail.step(
    time_sec, solar_x, solar_y, solar_z, lunar_x, lunar_y, lunar_z,
  )
  let has_solar_glb = self.glb_registry.get("CitrineSolarOrb") is Some(_)
  let has_lunar_glb = self.glb_registry.get("BluishWhiteLunarOrb") is Some(_)
  let has_any_creature_glb = self.glb_registry.get("MoonSheep") is Some(_) ||
    self.glb_registry.get("UmbraSlime") is Some(_) ||
    self.glb_registry.get("StarStalker") is Some(_) ||
    self.glb_registry.get("moonwisp") is Some(_)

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
                port.uniform_1f(u_scale, 0.26)
                port.uniform_3f(u_rot, time_sec * 0.9, time_sec * 1.3, 0.0)
                port.uniform_4f(u_col, 1.0, 0.85, 0.40, 1.0)
                port.draw_arrays_bound(ovao, @webgl2.GL_TRIANGLES, 0, 36)
                total_draws = total_draws + 1
              }
              if !has_lunar_glb {
                port.uniform_3f(u_off, lunar_x, lunar_y, lunar_z)
                port.uniform_1f(u_scale, 0.26)
                port.uniform_3f(u_rot, -time_sec * 0.8, time_sec * 1.1, 0.0)
                port.uniform_4f(u_col, 0.85, 0.93, 1.0, 1.0)
                port.draw_arrays_bound(ovao, @webgl2.GL_TRIANGLES, 0, 36)
                total_draws = total_draws + 1
              }
              // Additive particles / shrine beacons
              for ei = 0; ei < self.extra_len; ei = ei + 1 {
                if !qa_no_beacon && self.extra_kind[ei] == EXTRA_KIND_PARTICLE {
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

  // 4. Textured AtlasExtra pass sampling u_atlas with per-face (top, side, bottom) rects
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
            ap.uniforms.get("u_topTileRect"),
            ap.uniforms.get("u_bottomTileRect"),
            ap.uniforms.get("u_tint"),
            ap.uniforms.get("u_alphaCutout"),
          ) {
          (
            Some(u_model),
            Some(u_rect),
            Some(u_top_rect),
            Some(u_bot_rect),
            Some(u_tint),
            Some(u_cut),
          ) => {
            for ei = 0; ei < self.extra_len; ei = ei + 1 {
              let kind = self.extra_kind[ei]
              if kind == EXTRA_KIND_PARTICLE || kind == EXTRA_KIND_HELD_ITEM {
                continue
              }
              if kind == EXTRA_KIND_ENTITY &&
                (self.mob_len > 0 || has_any_creature_glb) {
                continue
              }
              let side_tid = if self.extra_tile[ei] >= 0 {
                self.extra_tile[ei]
              } else {
                default_tile_for_extra_kind(kind)
              }
              let top_tid = if self.extra_top_tile[ei] >= 0 {
                self.extra_top_tile[ei]
              } else {
                side_tid
              }
              let bot_tid = if self.extra_bottom_tile[ei] >= 0 {
                self.extra_bottom_tile[ei]
              } else {
                side_tid
              }
              let (u0, v0, uw, vh) = atlas_tile_rect(side_tid)
              let (tu0, tv0, tuw, tvh) = atlas_tile_rect(top_tid)
              let (bu0, bv0, buw, bvh) = atlas_tile_rect(bot_tid)
              let rot_x = if kind == EXTRA_KIND_HELD_ITEM { 0.14 } else { 0.0 }
              let rot_y = if kind == EXTRA_KIND_ITEM || kind == EXTRA_KIND_GEAR {
                time_sec * 1.8
              } else if kind == EXTRA_KIND_HELD_ITEM {
                0.55
              } else {
                0.0
              }
              write_model_mat4_to_arena(
                self.arena,
                MODEL_MAT4_ARENA_OFF,
                self.extra_x[ei],
                self.extra_y[ei],
                self.extra_z[ei],
                rot_x,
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
              port.uniform_4f(u_top_rect, tu0, tv0, tuw, tvh)
              port.uniform_4f(u_bot_rect, bu0, bv0, buw, bvh)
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

  // 5. Real parsed GLB Twin Moonglow & Articulated Creature mesh pass (`SWB3-077`)
  match self.find_program(RenderProgramId::GlbInstanced) {
    Some(glb_p) => {
      if has_solar_glb ||
        has_lunar_glb ||
        (has_any_creature_glb && (self.mob_len > 0 || self.extra_len > 0)) {
        port.use_program(glb_p.handle)
        match glb_p.uniforms.get("u_viewProj") {
          Some(loc) => port.uniform_mat4_from_arena(loc, vp_arena_off)
          None => ()
        }
        match glb_p.uniforms.get("u_sunDir") {
          Some(loc) => port.uniform_3f(loc, sun_x, sun_y, sun_z)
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
                let solar_pitch = @math.sin(time_sec * 0.45) * 0.05
                let solar_yaw = @math.atan2(cam_x - solar_x, cam_z - solar_z) +
                  @math.sin(time_sec * 0.35) * 0.16
                total_draws = total_draws +
                  self.draw_glb_moonglow_animated(
                    port,
                    u_model,
                    gpu_asset,
                    solar_x,
                    solar_y,
                    solar_z,
                    solar_pitch,
                    solar_yaw,
                    MOONGLOW_SCENIC_MESH_SCALE,
                    false,
                    time_sec,
                  )
              }
              None => ()
            }
            match self.glb_registry.get("BluishWhiteLunarOrb") {
              Some(gpu_asset) => {
                port.uniform_1f(u_emiss, 0.95)
                let lunar_pitch = @math.sin(time_sec * 0.45 + 1.57) * 0.05
                let lunar_yaw = @math.atan2(cam_x - lunar_x, cam_z - lunar_z) +
                  @math.sin(time_sec * 0.35 + 3.14159265) * 0.16
                total_draws = total_draws +
                  self.draw_glb_moonglow_animated(
                    port,
                    u_model,
                    gpu_asset,
                    lunar_x,
                    lunar_y,
                    lunar_z,
                    lunar_pitch,
                    lunar_yaw,
                    MOONGLOW_SCENIC_MESH_SCALE,
                    true,
                    time_sec,
                  )
              }
              None => ()
            }
            if has_any_creature_glb {
              let sheep_glb = self.glb_registry.get("MoonSheep")
              let wisp_glb = self.glb_registry.get("moonwisp")
              let slime_glb = self.glb_registry.get("UmbraSlime")
              let stalker_glb = self.glb_registry.get("StarStalker")
              if self.mob_len > 0 {
                for mi = 0; mi < self.mob_len; mi = mi + 1 {
                  let sp = self.mob_kind[mi]
                  let is_wisp = sp == 0 && wisp_glb is Some(_)
                  let target_glb = if sp == 0 {
                    match wisp_glb {
                      Some(g) => Some(g)
                      None => sheep_glb
                    }
                  } else if sp == 2 {
                    match slime_glb {
                      Some(g) => Some(g)
                      None => sheep_glb
                    }
                  } else if sp == 3 {
                    match stalker_glb {
                      Some(g) => Some(g)
                      None => sheep_glb
                    }
                  } else {
                    match sheep_glb {
                      Some(g) => Some(g)
                      None => slime_glb
                    }
                  }
                  match target_glb {
                    Some(gpu_asset) => {
                      let sc = if sp == 0 {
                        0.62
                      } else if sp == 1 {
                        0.78
                      } else if sp == 2 {
                        0.68
                      } else {
                        0.88
                      }
                      let y_lift = if is_wisp { 0.35 * sc } else { 0.0 }
                      let base_em = if is_wisp { 0.85 } else { 0.08 }
                      let hurt = self.mob_hurt[mi]
                      let em = if hurt > 0.05 { base_em + hurt * 0.95 } else { base_em }
                      port.uniform_1f(u_emiss, em)
                      total_draws = total_draws +
                        self.draw_glb_creature_animated(
                          port,
                          u_model,
                          gpu_asset,
                          sp,
                          self.mob_x[mi],
                          self.mob_y[mi] + y_lift,
                          self.mob_z[mi],
                          self.mob_yaw[mi],
                          self.mob_speed[mi],
                          self.mob_phase[mi],
                          sc,
                        )
                    }
                    None => ()
                  }
                }
              } else {
                for ei = 0; ei < self.extra_len; ei = ei + 1 {
                  if self.extra_kind[ei] == EXTRA_KIND_ENTITY {
                    let sp = self.extra_tile[ei]
                    let is_wisp = sp == 0 && wisp_glb is Some(_)
                    let target_glb = if sp == 0 {
                      match wisp_glb {
                        Some(g) => Some(g)
                        None => sheep_glb
                      }
                    } else if sp == 2 {
                      match slime_glb {
                        Some(g) => Some(g)
                        None => sheep_glb
                      }
                    } else if sp == 3 {
                      match stalker_glb {
                        Some(g) => Some(g)
                        None => sheep_glb
                      }
                    } else {
                      match sheep_glb {
                        Some(g) => Some(g)
                        None => slime_glb
                      }
                    }
                    match target_glb {
                      Some(gpu_asset) => {
                        let sc = self.extra_scale[ei]
                        let y_lift = if is_wisp { 0.35 * sc } else { 0.0 }
                        let yaw = if is_wisp { time_sec * 1.2 } else { 0.0 }
                        port.uniform_1f(u_emiss, if is_wisp { 0.85 } else { 0.08 })
                        total_draws = total_draws +
                          self.draw_glb_creature_animated(
                            port,
                            u_model,
                            gpu_asset,
                            sp,
                            self.extra_x[ei],
                            self.extra_y[ei] + y_lift,
                            self.extra_z[ei],
                            yaw,
                            0.55,
                            time_sec * 3.2 + ei.to_double() * 1.7,
                            sc,
                          )
                      }
                      None => ()
                    }
                  }
                }
              }
            }
          }
          _ => ()
        }
      }
    }
    None => ()
  }

  // 5b. Twin Moonglow comet tails: tangent-aligned GLB plume segments and star sparks.
  // Additive, depth-tested but not depth-written, drawn after the GLB orbs so the spheres
  // stay crisp. The GLB program's uniforms set in pass 5 are still current (zero allocations).
  match self.find_program(RenderProgramId::GlbInstanced) {
    Some(tail_p) =>
      match
        (
          tail_p.uniforms.get("u_model"),
          tail_p.uniforms.get("u_emissiveBoost"),
          tail_p.uniforms.get("u_glowCut"),
        ) {
        (Some(u_model), Some(u_emiss), Some(u_cut)) => {
          let tail = self.moonglow_tail
          let solar_plume = self.glb_registry.get("solar_spell_vfx")
          let lunar_plume = self.glb_registry.get("lunar_spell_vfx")
          let star_spark = self.glb_registry.get("moonglow_vfx")
          port.use_program(tail_p.handle)
          port.set_blend_mode(2)
          port.set_depth_cull(false, false)
          let tail_n = tail.count()
          for ti = 0; ti < tail_n; ti = ti + 1 {
            let ta = tail.a(ti)
            if ta > 0.004 {
              let is_spark = tail.kind(ti) ==
                @render_particles.MOONGLOW_TAIL_KIND_SPARK
              let asset = if is_spark {
                star_spark
              } else if tail.orb(ti) == 0 {
                solar_plume
              } else {
                lunar_plume
              }
              match asset {
                Some(gpu_asset) => {
                  let gain = ta *
                    (if is_spark {
                      MOONGLOW_TAIL_SPARK_GAIN
                    } else {
                      MOONGLOW_TAIL_PLUME_GAIN
                    })
                  port.uniform_1f(u_emiss, tail.glow(ti))
                  port.uniform_3f(
                    u_cut,
                    1.0 - tail.r(ti) * gain,
                    1.0 - tail.g(ti) * gain,
                    1.0 - tail.b(ti) * gain,
                  )
                  let tx = tail.x(ti)
                  let ty = tail.y(ti)
                  let tz = tail.z(ti)
                  // A spark is a flat star: turn its face to the camera.
                  let yaw = if is_spark {
                    @math.atan2(cam_x - tx, cam_z - tz)
                  } else {
                    tail.yaw(ti)
                  }
                  total_draws = total_draws +
                    self.draw_glb_asset_with_nodes_yxz(
                      port,
                      u_model,
                      gpu_asset,
                      tx,
                      ty,
                      tz,
                      tail.pitch(ti),
                      yaw,
                      tail.roll(ti),
                      tail.scale(ti),
                    )
                }
                None => ()
              }
            }
          }
          port.uniform_3f(u_cut, 0.0, 0.0, 0.0)
          port.set_blend_mode(0)
          port.set_depth_cull(true, true)
        }
        _ => ()
      }
    None => ()
  }

  // 6. Translucent water & Starlight Glass pass (drawn last with GL_BLEND + depthMask(false), then restored)
  if self.translucent_draw_len > 0 {
    match self.find_program(RenderProgramId::ChunkPackedV3) {
      Some(v3_p) => {
        if qa_unbind_atlas {
          port.unbind_texture_unit(0)
        }
        port.set_blend_mode(1)
        port.set_depth_cull(false, false)
        port.use_program(v3_p.handle)
        match v3_p.uniforms.get("u_viewProj") {
          Some(loc) => port.uniform_mat4_from_arena(loc, vp_arena_off)
          None => ()
        }
        match v3_p.uniforms.get("u_atlas") {
          Some(loc) => port.uniform_1i(loc, 0)
          None => ()
        }
        match v3_p.uniforms.get("u_sunDir") {
          Some(loc) => port.uniform_3f(loc, sun_x, sun_y, sun_z)
          None => ()
        }
        match v3_p.uniforms.get("u_dayFactor") {
          Some(loc) => port.uniform_1f(loc, day_factor)
          None => ()
        }
        match v3_p.uniforms.get("u_daylight") {
          Some(loc) => port.uniform_1f(loc, daylight)
          None => ()
        }
        match v3_p.uniforms.get("u_timeSec") {
          Some(loc) => port.uniform_1f(loc, time_sec)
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
        match v3_p.uniforms.get("u_passMode") {
          Some(loc) =>
            port.uniform_1f(loc, if qa_no_beacon { 12.0 } else { 2.0 })
          None => ()
        }
        match v3_p.uniforms.get("u_subchunkOrigin") {
          Some(u_origin) =>
            for i = 0; i < self.translucent_draw_len; i = i + 1 {
              if qa_clamp_void {
                let dx = self.translucent_draw_ox[i] + 8.0 - cam_x
                let dz = self.translucent_draw_oz[i] + 8.0 - cam_z
                if dx * dx + dz * dz > 324.0 {
                  continue
                }
              }
              port.uniform_3f(
                u_origin,
                self.translucent_draw_ox[i],
                self.translucent_draw_oy[i],
                self.translucent_draw_oz[i],
              )
              port.draw_arrays_bound(
                self.translucent_draw_vaos[i],
                @webgl2.GL_TRIANGLES,
                0,
                self.translucent_draw_counts[i],
              )
              packed_draws = packed_draws + 1
              total_draws = total_draws + 1
            }
          None => ()
        }
        if qa_unbind_atlas {
          match self.atlas_tex {
            Some(atex) => port.bind_texture_unit(0, atex)
            None => ()
          }
        }
        port.set_blend_mode(0)
        port.set_depth_cull(true, true)
      }
      None => ()
    }
  }

  // 7. First-person held block overlay pass (AFTER world + water, with depth clear so held blocks never clip into terrain)
  if self.extra_len > 0 {
    let mut has_held_block = false
    for ei = 0; ei < self.extra_len; ei = ei + 1 {
      if self.extra_kind[ei] == EXTRA_KIND_HELD_ITEM {
        has_held_block = true
        break
      }
    }
    if has_held_block {
      match (self.find_program(RenderProgramId::AtlasExtra), self.textured_cube_vao) {
        (Some(ap), Some(tvao)) => {
          port.clear_depth()
          port.set_blend_mode(0)
          port.set_depth_cull(true, true)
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
              ap.uniforms.get("u_topTileRect"),
              ap.uniforms.get("u_bottomTileRect"),
              ap.uniforms.get("u_tint"),
              ap.uniforms.get("u_alphaCutout"),
            ) {
            (
              Some(u_model),
              Some(u_rect),
              Some(u_top_rect),
              Some(u_bot_rect),
              Some(u_tint),
              Some(u_cut),
            ) =>
              for ei = 0; ei < self.extra_len; ei = ei + 1 {
                if self.extra_kind[ei] != EXTRA_KIND_HELD_ITEM {
                  continue
                }
                let side_tid = if self.extra_tile[ei] >= 0 {
                  self.extra_tile[ei]
                } else {
                  default_tile_for_extra_kind(EXTRA_KIND_HELD_ITEM)
                }
                let top_tid = if self.extra_top_tile[ei] >= 0 {
                  self.extra_top_tile[ei]
                } else {
                  side_tid
                }
                let bot_tid = if self.extra_bottom_tile[ei] >= 0 {
                  self.extra_bottom_tile[ei]
                } else {
                  side_tid
                }
                let (u0, v0, uw, vh) = atlas_tile_rect(side_tid)
                let (tu0, tv0, tuw, tvh) = atlas_tile_rect(top_tid)
                let (bu0, bv0, buw, bvh) = atlas_tile_rect(bot_tid)
                write_model_mat4_to_arena(
                  self.arena,
                  MODEL_MAT4_ARENA_OFF,
                  self.extra_x[ei],
                  self.extra_y[ei],
                  self.extra_z[ei],
                  0.14,
                  0.55,
                  self.extra_scale[ei],
                )
                port.uniform_mat4_from_arena(u_model, MODEL_MAT4_ARENA_OFF)
                port.uniform_4f(u_rect, u0, v0, uw, vh)
                port.uniform_4f(u_top_rect, tu0, tv0, tuw, tvh)
                port.uniform_4f(u_bot_rect, bu0, bv0, buw, bvh)
                port.uniform_4f(
                  u_tint,
                  self.extra_r[ei],
                  self.extra_g[ei],
                  self.extra_b[ei],
                  self.extra_a[ei],
                )
                port.uniform_1f(u_cut, 0.0)
                port.draw_arrays_bound(tvao, @webgl2.GL_TRIANGLES, 0, 36)
                total_draws = total_draws + 1
              }
            _ => ()
          }
        }
        _ => ()
      }
    }
  }
  self.frames_rendered = self.frames_rendered + 1
  (total_draws, packed_draws)
}

///|
fn project_aabb_to_screen(
  arena : @arena.StagingArena,
  vp_off : Int,
  cx : Double,
  cy : Double,
  cz : Double,
  half_ext : Double,
  width : Int,
  height : Int,
) -> ProjectedOrbBounds {
  let empty : ProjectedOrbBounds = {
    visible: false,
    min_x: 0.0,
    min_y: 0.0,
    max_x: 0.0,
    max_y: 0.0,
    radius_px: 0.0,
  }
  if width <= 0 || height <= 0 {
    return empty
  }
  let read_m = fn(idx : Int) -> Double {
    match arena.read_f32(vp_off + idx * 4) {
      Ok(v) => v.to_double()
      Err(_) => 0.0
    }
  }
  let m00 = read_m(0)
  let m10 = read_m(1)
  let m20 = read_m(2)
  let m30 = read_m(3)
  let m01 = read_m(4)
  let m11 = read_m(5)
  let m21 = read_m(6)
  let m31 = read_m(7)
  let m02 = read_m(8)
  let m12 = read_m(9)
  let m22 = read_m(10)
  let m32 = read_m(11)
  let m03 = read_m(12)
  let m13 = read_m(13)
  let m23 = read_m(14)
  let m33 = read_m(15)
  let w_f = width.to_double()
  let h_f = height.to_double()
  let mut any_front = false
  let mut min_x = 1.0e9
  let mut min_y = 1.0e9
  let mut max_x = -1.0e9
  let mut max_y = -1.0e9
  for corner = 0; corner < 8; corner = corner + 1 {
    let px = cx + (if (corner & 1) == 0 { -half_ext } else { half_ext })
    let py = cy + (if (corner & 2) == 0 { -half_ext } else { half_ext })
    let pz = cz + (if (corner & 4) == 0 { -half_ext } else { half_ext })
    let clip_x = m00 * px + m01 * py + m02 * pz + m03
    let clip_y = m10 * px + m11 * py + m12 * pz + m13
    let clip_z = m20 * px + m21 * py + m22 * pz + m23
    let clip_w = m30 * px + m31 * py + m32 * pz + m33
    if clip_w > 0.01 && clip_z >= -clip_w && clip_z <= clip_w {
      any_front = true
      let ndc_x = clip_x / clip_w
      let ndc_y = clip_y / clip_w
      let sx = (ndc_x * 0.5 + 0.5) * w_f
      let sy = (0.5 - ndc_y * 0.5) * h_f
      if sx < min_x {
        min_x = sx
      }
      if sy < min_y {
        min_y = sy
      }
      if sx > max_x {
        max_x = sx
      }
      if sy > max_y {
        max_y = sy
      }
    }
  }
  if !any_front || max_x < 0.0 || max_y < 0.0 || min_x > w_f || min_y > h_f {
    return empty
  }
  let cmin_x = if min_x < 0.0 { 0.0 } else { min_x }
  let cmin_y = if min_y < 0.0 { 0.0 } else { min_y }
  let cmax_x = if max_x > w_f { w_f } else { max_x }
  let cmax_y = if max_y > h_f { h_f } else { max_y }
  let dx = cmax_x - cmin_x
  let dy = cmax_y - cmin_y
  let radius_px = 0.5 * (if dx > dy { dx } else { dy })
  { visible: true, min_x: cmin_x, min_y: cmin_y, max_x: cmax_x, max_y: cmax_y, radius_px }
}

///|
/// Read-only geometric screen-space bounding boxes `(solar_orb, lunar_orb)` projected through
/// the exact `viewProj` matrix staged at `vp_arena_off` (`SC3-VIS-005` color-agnostic HUD overlap check).
pub fn RendererV3::project_moonglow_screen_bounds(
  self : RendererV3,
  vp_arena_off : Int,
  time_sec : Double,
  cam_x : Double,
  cam_y : Double,
  cam_z : Double,
  width : Int,
  height : Int,
) -> (ProjectedOrbBounds, ProjectedOrbBounds) {
  let fx = if self.moonglow_follow_init { self.moonglow_follow_x } else { cam_x }
  let fy = if self.moonglow_follow_init { self.moonglow_follow_y } else { cam_y }
  let fz = if self.moonglow_follow_init { self.moonglow_follow_z } else { cam_z }
  let ((sx, sy, sz), (lx, ly, lz)) = @render_particles.moonglow_orbit(time_sec)
  let orbit_scale = MOONGLOW_SCENIC_ORBIT_SCALE
  let half_ext = 0.35 * MOONGLOW_SCENIC_MESH_SCALE
  let solar = project_aabb_to_screen(
    self.arena,
    vp_arena_off,
    fx + sx * orbit_scale,
    fy + MOONGLOW_SCENIC_Y_OFFSET + sy * MOONGLOW_SCENIC_Y_BOB_SCALE,
    fz + sz * orbit_scale,
    half_ext,
    width,
    height,
  )
  let lunar = project_aabb_to_screen(
    self.arena,
    vp_arena_off,
    fx + lx * orbit_scale,
    fy + MOONGLOW_SCENIC_Y_OFFSET + ly * MOONGLOW_SCENIC_Y_BOB_SCALE,
    fz + lz * orbit_scale,
    half_ext,
    width,
    height,
  )
  (solar, lunar)
}

///|
/// Draws an articulated creature `GlbGpuAsset` applying facing `yaw`, per-node joint
/// rotations, gait bob, orbital ring spin, and squash-and-stretch with zero per-frame allocations.
fn RendererV3::draw_glb_creature_animated(
  self : RendererV3,
  port : @webgl2.BrowserWebGL2Port,
  u_model : @webgl2.GpuHandle,
  gpu_asset : @webgl2.GlbGpuAsset,
  kind_id : Int,
  base_x : Double,
  base_y : Double,
  base_z : Double,
  yaw : Double,
  speed : Double,
  anim_phase : Double,
  scale : Double,
) -> Int {
  let nodes = gpu_asset.asset.nodes
  let ranges = gpu_asset.asset.mesh_prim_ranges
  let prims = gpu_asset.primitives
  let mut draws = 0
  if nodes.length() > 0 && ranges.length() > 0 {
    let cy_root = @math.cos(yaw)
    let sy_root = @math.sin(yaw)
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
        let (ox, oy, oz, j_rx, j_ry, j_rz, sc_x, sc_y, sc_z) = compute_creature_node_pose(
          kind_id,
          node.name,
          ni,
          anim_phase,
          speed,
        )
        let px = lx + ox
        let py = ly + oy
        let pz = lz + oz
        let wx = base_x + (cy_root * px + sy_root * pz) * scale
        let wy = base_y + py * scale
        let wz = base_z + (-sy_root * px + cy_root * pz) * scale
        write_trs_mat4_to_arena(
          self.arena,
          MODEL_MAT4_ARENA_OFF,
          wx,
          wy,
          wz,
          j_rx,
          yaw + j_ry,
          j_rz,
          scale * sc_x,
          scale * sc_y,
          scale * sc_z,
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
    let (_, oy, _, j_rx, j_ry, j_rz, sc_x, sc_y, sc_z) = compute_creature_node_pose(
      kind_id, "", 0, anim_phase, speed,
    )
    write_trs_mat4_to_arena(
      self.arena,
      MODEL_MAT4_ARENA_OFF,
      base_x,
      base_y + oy * scale,
      base_z,
      j_rx,
      yaw + j_ry,
      j_rz,
      scale * sc_x,
      scale * sc_y,
      scale * sc_z,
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
/// Draws a 6-node articulated Moonglow companion (`orb_core`, `face_eye_left`,
/// `face_eye_right`, `face_smile`, `aurora_ribbons`, `star_crown`) with ethereal
/// living face motion (staggered blinking, breathing smile, floating drift,
/// counter-swirling braided silk ribbons, and levitating star crown; `#570`,
/// strictly zero per-frame heap allocations).
fn RendererV3::draw_glb_moonglow_animated(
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
  is_lunar : Bool,
  time_sec : Double,
) -> Int {
  let nodes = gpu_asset.asset.nodes
  let ranges = gpu_asset.asset.mesh_prim_ranges
  let prims = gpu_asset.primitives
  let mut draws = 0
  if nodes.length() > 0 && ranges.length() > 0 {
    let cx = @math.cos(rx)
    let sx = @math.sin(rx)
    let cy = @math.cos(ry)
    let sy = @math.sin(ry)
    let phase = if is_lunar { 2.15 } else { 0.0 }
    let dir = if is_lunar { -1.0 } else { 1.0 }
    let blink_period = if is_lunar { 5.7 } else { 4.8 }
    let blink_dur = 0.36
    let t_pos = if time_sec >= 0.0 { time_sec } else { 0.0 }
    let cycle_pos = t_pos + (if is_lunar { 2.4 } else { 0.7 })
    let rem = cycle_pos - @math.floor(cycle_pos / blink_period) * blink_period
    let blink_sy = if rem < blink_dur {
      let w = 0.5 * (1.0 - @math.cos(2.0 * @math.PI * rem / blink_dur))
      1.0 - 0.84 * w
    } else {
      1.0
    }
    let eye_float_y = 0.008 * @math.sin(t_pos * 1.25 + phase)
    let eye_glance_x = 0.006 * @math.sin(t_pos * 0.58 + phase)
    let smile_wave = @math.sin(t_pos * 0.85 + phase)
    let smile_wave_y = @math.sin(t_pos * 0.85 + phase + 0.5)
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
        let mut ox = 0.0
        let mut oy = 0.0
        let mut oz = 0.0
        let mut n_rx = 0.0
        let mut n_ry = 0.0
        let mut n_rz = 0.0
        let mut sc_x = 1.0
        let mut sc_y = 1.0
        let mut sc_z = 1.0
        let nm = node.name
        if nm == "face_eye_left" || nm == "face_eye_right" {
          ox = eye_glance_x
          oy = eye_float_y
          oz = 0.003 * @math.sin(t_pos * 1.1 + phase)
          let side = if nm == "face_eye_left" { 1.0 } else { -1.0 }
          n_rz = side * 0.03 * @math.sin(t_pos * 0.9 + phase)
          sc_x = 1.0 + 0.04 * (1.0 - blink_sy)
          sc_y = blink_sy
        } else if nm == "face_smile" {
          ox = eye_glance_x * 0.55
          oy = 0.006 * @math.sin(t_pos * 1.25 + phase - 0.35)
          oz = 0.003 * @math.sin(t_pos * 1.1 + phase + 0.3)
          n_rz = 0.025 * @math.sin(t_pos * 0.65 + phase)
          sc_x = 1.0 + 0.09 * smile_wave
          sc_y = 1.0 + 0.15 * smile_wave_y
        } else if nm == "aurora_ribbons" {
          oy = 0.008 * @math.sin(t_pos * 1.15 + phase)
          n_rx = 0.08 * @math.cos(t_pos * 0.72 + phase)
          n_ry = dir * 0.14 * @math.sin(t_pos * 0.62 + phase)
          n_rz = dir * 0.12 * @math.sin(t_pos * 0.85 + phase)
          let rib_pulse = 1.0 + 0.03 * @math.sin(t_pos * 1.1 + phase)
          sc_x = rib_pulse
          sc_y = rib_pulse
        } else if nm == "star_crown" {
          oy = 0.014 * @math.sin(t_pos * 1.45 + phase)
          n_ry = dir * t_pos * 0.45
          n_rz = 0.05 * @math.sin(t_pos * 0.8 + phase)
        } else if nm == "orb_core" {
          let core_pulse = 1.0 + 0.018 * @math.sin(t_pos * 1.15 + phase)
          sc_x = core_pulse
          sc_y = core_pulse
          sc_z = core_pulse
        }
        let px = lx + ox
        let py = ly + oy
        let pz = lz + oz
        let wx = base_x + (cy * px + sy * sx * py + sy * cx * pz) * scale
        let wy = base_y + (cx * py - sx * pz) * scale
        let wz = base_z + (-sy * px + cy * sx * py + cy * cx * pz) * scale
        write_trs_mat4_to_arena(
          self.arena,
          MODEL_MAT4_ARENA_OFF,
          wx,
          wy,
          wz,
          rx + n_rx,
          ry + n_ry,
          n_rz,
          scale * sc_x,
          scale * sc_y,
          scale * sc_z,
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
/// Draws a parsed `GlbGpuAsset` with full `Ry * Rx * Rz` orientation and node hierarchy (`#442`, zero allocations).
fn RendererV3::draw_glb_asset_with_nodes_yxz(
  self : RendererV3,
  port : @webgl2.BrowserWebGL2Port,
  u_model : @webgl2.GpuHandle,
  gpu_asset : @webgl2.GlbGpuAsset,
  base_x : Double,
  base_y : Double,
  base_z : Double,
  rx : Double,
  ry : Double,
  rz : Double,
  scale : Double,
) -> Int {
  let nodes = gpu_asset.asset.nodes
  let ranges = gpu_asset.asset.mesh_prim_ranges
  let prims = gpu_asset.primitives
  let mut draws = 0
  if nodes.length() > 0 && ranges.length() > 0 {
    let cx = @math.cos(rx)
    let sx = @math.sin(rx)
    let cy = @math.cos(ry)
    let sy = @math.sin(ry)
    let cz = @math.cos(rz)
    let sz = @math.sin(rz)
    let r00 = cy * cz + sy * sx * sz
    let r01 = cz * sy * sx - cy * sz
    let r02 = cx * sy
    let r10 = cx * sz
    let r11 = cx * cz
    let r12 = -sx
    let r20 = cy * sx * sz - cz * sy
    let r21 = sy * sz + cy * cz * sx
    let r22 = cy * cx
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
        let wx = base_x + (r00 * lx + r01 * ly + r02 * lz) * scale
        let wy = base_y + (r10 * lx + r11 * ly + r12 * lz) * scale
        let wz = base_z + (r20 * lx + r21 * ly + r22 * lz) * scale
        write_trs_yxz_mat4_to_arena(
          self.arena,
          MODEL_MAT4_ARENA_OFF,
          wx,
          wy,
          wz,
          rx,
          ry,
          rz,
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
    write_trs_yxz_mat4_to_arena(
      self.arena,
      MODEL_MAT4_ARENA_OFF,
      base_x,
      base_y,
      base_z,
      rx,
      ry,
      rz,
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
/// Renders the first-person held 3D gear/tool/hand GLB in camera space with depth clear
/// (1:1 framing parity with v2 `mc_gear_mvp_mat4`, zero per-frame allocations, `#442`).
pub fn RendererV3::render_held_glb_viewmodel(
  self : RendererV3,
  port : @webgl2.BrowserWebGL2Port,
  asset_key : String,
  draw_hand_under : Bool,
  aspect : Double,
  daylight : Double,
  time_sec : Double,
  swing_progress : Double,
  bob_x : Double,
  bob_y : Double,
  is_sword : Bool,
  is_moonberry : Bool,
  emissive_boost : Double,
) -> Int {
  let primary = self.glb_registry.get(asset_key)
  let hand_opt = if draw_hand_under {
    self.glb_registry.get("viewmodel_hand")
  } else {
    None
  }
  if primary is None && hand_opt is None {
    return 0
  }
  match self.find_program(RenderProgramId::GlbInstanced) {
    Some(glb_p) => {
      let safe_aspect = if aspect >= 0.2 && aspect <= 8.0 { aspect } else { 1.7777 }
      let view_width = if safe_aspect / 1.4 > 1.0 {
        1.0
      } else if safe_aspect / 1.4 < 0.0 {
        0.0
      } else {
        safe_aspect / 1.4
      }
      let p = if swing_progress < 0.0 {
        0.0
      } else if swing_progress > 1.0 {
        1.0
      } else {
        swing_progress
      }
      let swing_t = if p <= 0.0 {
        0.0
      } else if p < 0.34 {
        p / 0.34
      } else {
        let rec = (p - 0.34) / 0.66
        if rec >= 1.0 { 0.0 } else { 1.0 - rec }
      }
      let arc = @math.sin(swing_t * @math.PI * 0.5)
      let idle = @math.sin(time_sec * 1.9)
      let dx = if is_sword { -0.58 * arc } else { -0.18 * arc }
      let dy = if is_sword {
        0.08 * arc - 0.22 * arc * arc
      } else {
        -0.18 * arc
      }
      let dz = if is_sword { -0.24 * arc } else { -0.26 * arc }
      let drx = if is_sword { arc * 0.84 } else { arc * 1.12 }
      let dry = if is_sword { arc * 0.98 } else { -0.16 * arc }
      let drz = if is_sword { arc * 1.56 } else { 0.24 * arc }
      let base_size = if is_moonberry { 0.47 } else { 0.55 }
      let size = base_size * (0.68 + 0.32 * view_width)
      let roll = if is_sword { 0.27 } else { 0.34 }
      let bx = if bob_x < -0.15 { -0.15 } else if bob_x > 0.15 { 0.15 } else { bob_x }
      let by = if bob_y < -0.15 { -0.15 } else if bob_y > 0.15 { 0.15 } else { bob_y }
      let tx = safe_aspect * 0.27 + bx * 1.32 + dx * view_width
      let ty = -0.378 + by * 1.24 + idle * 0.008 + dy
      let tz = -1.39 + dz
      let rx = 0.15 + drx
      let ry = -0.32 + dry
      let rz = roll + idle * 0.025 + drz
      let lit_day = if daylight < 0.38 { 0.38 } else { daylight }
      write_perspective_mat4_to_arena(
        self.arena,
        VIEWMODEL_PROJ_ARENA_OFF,
        48.0,
        safe_aspect,
        0.05,
        10.0,
      )
      port.clear_depth()
      port.set_blend_mode(0)
      port.set_depth_cull(true, false)
      port.use_program(glb_p.handle)
      match glb_p.uniforms.get("u_viewProj") {
        Some(loc) => port.uniform_mat4_from_arena(loc, VIEWMODEL_PROJ_ARENA_OFF)
        None => ()
      }
      match glb_p.uniforms.get("u_sunDir") {
        Some(loc) => port.uniform_3f(loc, 0.35, 0.85, 0.45)
        None => ()
      }
      match glb_p.uniforms.get("u_daylight") {
        Some(loc) => port.uniform_1f(loc, lit_day)
        None => ()
      }
      match glb_p.uniforms.get("u_camPos") {
        Some(loc) => port.uniform_3f(loc, 0.0, 0.0, 0.0)
        None => ()
      }
      match glb_p.uniforms.get("u_fogColor") {
        Some(loc) => port.uniform_3f(loc, 0.0, 0.0, 0.0)
        None => ()
      }
      match glb_p.uniforms.get("u_fogRange") {
        Some(loc) => port.uniform_2f(loc, 50.0, 100.0)
        None => ()
      }
      let mut draws = 0
      match (glb_p.uniforms.get("u_model"), glb_p.uniforms.get("u_emissiveBoost")) {
        (Some(u_model), Some(u_emiss)) => {
          match primary {
            Some(gpu_asset) => {
              port.uniform_1f(u_emiss, emissive_boost)
              draws = draws +
                self.draw_glb_asset_with_nodes_yxz(
                  port, u_model, gpu_asset, tx, ty, tz, rx, ry, rz, size,
                )
            }
            None => ()
          }
          match hand_opt {
            Some(hand_asset) => {
              port.uniform_1f(u_emiss, 0.06)
              draws = draws +
                self.draw_glb_asset_with_nodes_yxz(
                  port,
                  u_model,
                  hand_asset,
                  tx + 0.02,
                  ty - 0.14 * size,
                  tz + 0.04,
                  rx,
                  ry,
                  rz,
                  size * 0.95,
                )
            }
            None => ()
          }
        }
        _ => ()
      }
      port.set_depth_cull(true, true)
      draws
    }
    None => 0
  }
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
  self.last_packed_atlas_bound = false
  self.last_packed_atlas_checked = false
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
  let cut_rebuilt = match self.cutout_packed_subchunks.restore_all(port, 0) {
    Ok(n) => n
    Err(e) => return Err(e)
  }
  let tr_rebuilt = match self.translucent_subchunks.restore_all(port, 0) {
    Ok(n) => n
    Err(e) => return Err(e)
  }
  self.rebuild_draw_list()
  let glb_rebuilt = match self.glb_registry.restore_all(port) {
    Ok(n) => n
    Err(e) => return Err(e)
  }
  Ok(sc_rebuilt + cut_rebuilt + tr_rebuilt + glb_rebuilt)
}

///|
/// Full browser context-restored handler: rebuilds programs, atlas texture, bloom,
/// multi-pass subchunks, cross-quad flora VAOs, GLB assets, AND static live primitives (`SWB3-019`).
pub fn RendererV3::on_context_restored_live(
  self : RendererV3,
  port : @webgl2.BrowserWebGL2Port,
) -> Result[Int, @webgl2.GlError] {
  self.wire_vao = None
  self.orb_vao = None
  self.textured_cube_vao = None
  let restore_res = self.on_context_restored(port)
  let mut flora_rebuilt = 0
  let mut flora_err : @webgl2.GlError? = None
  self.flora_entries.each(fn(_key, entry) {
    if flora_err is None {
      let n = self.copy_bytes_to_upload_scratch(entry.retained_bytes)
      match (@webgl2.WebGL2Port::create_vao(port), @webgl2.WebGL2Port::create_buffer(port)) {
        (Ok(vao), Ok(vbo)) =>
          match
            @webgl2.WebGL2Port::buffer_data_bytes(
              port,
              vbo,
              @webgl2.GL_ARRAY_BUFFER,
              self.upload_scratch,
              0,
              n,
              @webgl2.GL_STATIC_DRAW,
            ) {
            Ok(_) => {
              let _ = port.bind_pos_uv_norm_vao(vao, vbo)
              entry.vao = vao
              entry.vbo = vbo
              flora_rebuilt = flora_rebuilt + 1
            }
            Err(e) => flora_err = Some(e)
          }
        (Err(e), _) => flora_err = Some(e)
        (_, Err(e)) => flora_err = Some(e)
      }
    }
  })
  self.rebuild_draw_list()
  let prim_res = self.init_live_primitives_checked(port)
  match (restore_res, flora_err, prim_res) {
    (Ok(n), None, Ok(_)) => Ok(n + flora_rebuilt)
    (Err(e), _, _) => Err(e)
    (_, Some(e), _) => Err(e)
    (Ok(_), None, Err(e)) => Err(e)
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
