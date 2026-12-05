///|
/// Wasm-GC target `BrowserWebGL2Port` adapter backed by Jenevelle ABI v3 `StagingArena`
/// (`SWB3-011`..`SWB3-021`, `SWB3-076`, byte-identical `.mbti` across targets).
/// Defaults strictly to headless `NotBootstrapped` mode until explicitly bootstrapped
/// with an ABI v3 bridge instance and canvas handle.

///|
pub struct BrowserWebGL2Port {
  priv arena : @arena.StagingArena
  priv mut inst_id : Int
  priv mut canvas_handle : Int
  priv ctx_id : Int
  priv mut ctx_gen : Int
  priv mut bootstrapped : Bool
  priv mut disposed : Bool
  priv mut lost : Bool
  priv stats : AllocStats
}

///|
pub fn BrowserWebGL2Port::new_headless(
  arena : @arena.StagingArena,
) -> BrowserWebGL2Port {
  {
    arena,
    inst_id: 0,
    canvas_handle: 0,
    ctx_id: 1,
    ctx_gen: 1,
    bootstrapped: false,
    disposed: false,
    lost: false,
    stats: AllocStats::new(),
  }
}

///|
pub fn BrowserWebGL2Port::bootstrap(
  self : BrowserWebGL2Port,
  inst_id : Int,
  canvas_handle : Int,
) -> Unit {
  if !self.disposed && inst_id > 0 && canvas_handle > 0 {
    self.inst_id = inst_id
    self.canvas_handle = canvas_handle
    self.bootstrapped = true
  }
}

///|
pub fn BrowserWebGL2Port::is_live(self : BrowserWebGL2Port) -> Bool {
  self.bootstrapped &&
  self.inst_id > 0 &&
  self.canvas_handle > 0 &&
  !self.disposed &&
  !self.lost &&
  !self.arena.is_disposed()
}

///|
pub fn BrowserWebGL2Port::dispose_port(self : BrowserWebGL2Port) -> Unit {
  self.disposed = true
  self.bootstrapped = false
  self.lost = true
}

///|
pub fn BrowserWebGL2Port::on_context_lost(self : BrowserWebGL2Port) -> Unit {
  self.lost = true
}

///|
pub fn BrowserWebGL2Port::on_context_restored(self : BrowserWebGL2Port) -> Int {
  self.lost = false
  self.ctx_gen = self.ctx_gen + 1
  self.ctx_gen
}

///|
fn BrowserWebGL2Port::stage_fixed_bytes(
  self : BrowserWebGL2Port,
  arena_offset : Int,
  src : FixedArray[Byte],
  src_off : Int,
  byte_len : Int,
) -> Result[Int, GlError] {
  match check_byte_range(src.length(), src_off, byte_len, "wasm_gc_stage_src") {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match self.arena.validate_slice(arena_offset, byte_len) {
    Err(_) =>
      return Err(
        GlError::OutOfBounds("StagingArena slice out of bounds"),
      )
    Ok(_) => ()
  }
  for i = 0; i < byte_len; i = i + 1 {
    match self.arena.write_u8(arena_offset + i, src[src_off + i]) {
      Err(_) => return Err(GlError::OutOfBounds("StagingArena write_u8 failed"))
      Ok(_) => ()
    }
  }
  Ok(arena_offset)
}

///|
fn BrowserWebGL2Port::stage_string(
  self : BrowserWebGL2Port,
  arena_offset : Int,
  s : String,
) -> Result[Int, GlError] {
  let encoded = @utf8.encode(s)
  match self.arena.write_bytes(arena_offset, encoded) {
    Ok(n) => Ok(n)
    Err(_) => Err(GlError::OutOfBounds("StagingArena write_bytes failed"))
  }
}

///|
fn BrowserWebGL2Port::bridge_err(self : BrowserWebGL2Port) -> GlError {
  if self.disposed || self.lost || self.arena.is_disposed() {
    GlError::ContextLost
  } else if !self.bootstrapped {
    GlError::CapabilityDenied("NotBootstrapped")
  } else {
    GlError::CapabilityDenied("wasm-gc ABI v3 WebGL2 host bridge not attached")
  }
}

///|
pub impl WebGL2Port for BrowserWebGL2Port with open_context(self, profile) {
  if self.disposed || self.lost || self.arena.is_disposed() {
    return Err(ContextError::ContextLost)
  }
  if !profile.require_webgl2 {
    return Err(ContextError::WebGL2Unavailable)
  }
  if !profile.stencil {
    return Err(ContextError::StencilUnavailable)
  }
  if !profile.depth {
    return Err(ContextError::DepthUnavailable)
  }
  Err(ContextError::WebGL2Unavailable)
}

///|
pub impl WebGL2Port for BrowserWebGL2Port with context_id(self) {
  self.ctx_id
}

///|
pub impl WebGL2Port for BrowserWebGL2Port with context_generation(self) {
  self.ctx_gen
}

///|
pub impl WebGL2Port for BrowserWebGL2Port with is_context_lost(self) {
  self.lost || self.disposed
}

///|
pub impl WebGL2Port for BrowserWebGL2Port with has_float_color_buffer(_self) {
  false
}

///|
pub impl WebGL2Port for BrowserWebGL2Port with create_buffer(self) {
  Err(self.bridge_err())
}

///|
pub impl WebGL2Port for BrowserWebGL2Port with delete_buffer(self, _h) {
  Err(self.bridge_err())
}

///|
pub impl WebGL2Port for BrowserWebGL2Port with create_vao(self) {
  Err(self.bridge_err())
}

///|
pub impl WebGL2Port for BrowserWebGL2Port with delete_vao(self, _h) {
  Err(self.bridge_err())
}

///|
pub impl WebGL2Port for BrowserWebGL2Port with create_program(
  self,
  vs,
  fs,
  _uniforms,
) {
  if self.is_live() {
    let _ = self.stage_string(@arena.ARENA_BULK_OFFSET, vs)
    let _ = self.stage_string(@arena.ARENA_BULK_OFFSET, fs)
  }
  Err(self.bridge_err())
}

///|
pub impl WebGL2Port for BrowserWebGL2Port with delete_program(self, _h) {
  Err(self.bridge_err())
}

///|
pub impl WebGL2Port for BrowserWebGL2Port with create_texture(
  self,
  _fmt,
  _w,
  _h,
) {
  Err(self.bridge_err())
}

///|
pub impl WebGL2Port for BrowserWebGL2Port with delete_texture(self, _h) {
  Err(self.bridge_err())
}

///|
pub impl WebGL2Port for BrowserWebGL2Port with create_renderbuffer(
  self,
  _fmt,
  _w,
  _h,
) {
  Err(self.bridge_err())
}

///|
pub impl WebGL2Port for BrowserWebGL2Port with delete_renderbuffer(self, _h) {
  Err(self.bridge_err())
}

///|
pub impl WebGL2Port for BrowserWebGL2Port with create_framebuffer(self) {
  Err(self.bridge_err())
}

///|
pub impl WebGL2Port for BrowserWebGL2Port with delete_framebuffer(self, _h) {
  Err(self.bridge_err())
}

///|
pub impl WebGL2Port for BrowserWebGL2Port with get_uniform_location(
  self,
  _prog,
  name,
) {
  if name.has_prefix("u_u_") {
    return Err(GlError::UnknownUniform(name))
  }
  if self.is_live() {
    let _ = self.stage_string(@arena.ARENA_UNIFORM_OFFSET, name)
  }
  Err(self.bridge_err())
}

///|
pub impl WebGL2Port for BrowserWebGL2Port with buffer_data_bytes(
  self,
  _buf,
  _target,
  src,
  src_off,
  byte_len,
  _usage,
) {
  match
    self.stage_fixed_bytes(@arena.ARENA_BULK_OFFSET, src, src_off, byte_len) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  Err(self.bridge_err())
}

///|
pub impl WebGL2Port for BrowserWebGL2Port with buffer_sub_data_bytes(
  self,
  _buf,
  _target,
  _dst_off,
  src,
  src_off,
  byte_len,
) {
  match
    self.stage_fixed_bytes(@arena.ARENA_INSTANCE_OFFSET, src, src_off, byte_len) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  Err(self.bridge_err())
}

///|
pub impl WebGL2Port for BrowserWebGL2Port with bind_packed_terrain_uvec2(
  self,
  _vao,
  _vbo,
  location,
  stride,
  offset,
  integer_attrib,
) {
  if !integer_attrib || stride != PACKED_VERTEX_STRIDE || offset != 0 || location < 0 {
    return Err(
      GlError::BadPackedLayout("packed v1 terrain requires integer uvec2 stride=8"),
    )
  }
  Err(self.bridge_err())
}

///|
pub impl WebGL2Port for BrowserWebGL2Port with draw_arrays_instanced(
  self,
  _vao,
  _prog,
  _mode,
  _first,
  _count,
  _ic,
) {
  Err(self.bridge_err())
}

///|
pub impl WebGL2Port for BrowserWebGL2Port with draw_elements_instanced(
  self,
  _vao,
  _prog,
  _mode,
  _count,
  _idx_type,
  _offset,
  _ic,
) {
  Err(self.bridge_err())
}

///|
pub impl WebGL2Port for BrowserWebGL2Port with attach_depth_stencil(
  self,
  _fbo,
  _rbo,
) {
  Err(self.bridge_err())
}

///|
pub impl WebGL2Port for BrowserWebGL2Port with attach_color_texture(
  self,
  _fbo,
  _tex,
  _float_fmt,
) {
  Err(self.bridge_err())
}

///|
pub impl WebGL2Port for BrowserWebGL2Port with check_framebuffer_complete(
  self,
  _fbo,
) {
  Err(self.bridge_err())
}

///|
pub impl WebGL2Port for BrowserWebGL2Port with blit_depth(
  self,
  _src,
  _dst,
  _w,
  _h,
  mask,
  filter,
) {
  if mask != GL_DEPTH_BUFFER_BIT || filter != GL_NEAREST {
    return Err(
      GlError::InvalidBlitSource(
        "depth blit requires GL_DEPTH_BUFFER_BIT and GL_NEAREST",
      ),
    )
  }
  Err(self.bridge_err())
}

///|
pub impl WebGL2Port for BrowserWebGL2Port with alloc_stats(self) {
  self.stats
}

///|
pub impl WebGL2Port for BrowserWebGL2Port with reset_frame_stats(self) {
  self.stats.reset()
}

///|
pub fn BrowserWebGL2Port::register_canvas_by_id(
  _self : BrowserWebGL2Port,
  _element_id : String,
) -> Int {
  0
}

///|
pub fn BrowserWebGL2Port::set_viewport(
  _self : BrowserWebGL2Port,
  _x : Int,
  _y : Int,
  _w : Int,
  _h : Int,
) -> Unit {
  ()
}

///|
pub fn BrowserWebGL2Port::begin_scene_pass(
  _self : BrowserWebGL2Port,
  _r : Double,
  _g : Double,
  _b : Double,
) -> Unit {
  ()
}

///|
pub fn BrowserWebGL2Port::set_depth_cull(
  _self : BrowserWebGL2Port,
  _depth_write : Bool,
  _cull_face : Bool,
) -> Unit {
  ()
}

///|
pub fn BrowserWebGL2Port::use_program(
  _self : BrowserWebGL2Port,
  _prog : GpuHandle,
) -> Unit {
  ()
}

///|
pub fn BrowserWebGL2Port::uniform_1f(
  _self : BrowserWebGL2Port,
  _loc : GpuHandle,
  _x : Double,
) -> Unit {
  ()
}

///|
pub fn BrowserWebGL2Port::uniform_2f(
  _self : BrowserWebGL2Port,
  _loc : GpuHandle,
  _x : Double,
  _y : Double,
) -> Unit {
  ()
}

///|
pub fn BrowserWebGL2Port::uniform_3f(
  _self : BrowserWebGL2Port,
  _loc : GpuHandle,
  _x : Double,
  _y : Double,
  _z : Double,
) -> Unit {
  ()
}

///|
pub fn BrowserWebGL2Port::uniform_mat4_from_arena(
  _self : BrowserWebGL2Port,
  _loc : GpuHandle,
  _byte_offset : Int,
) -> Unit {
  ()
}

///|
pub fn BrowserWebGL2Port::draw_arrays_bound(
  _self : BrowserWebGL2Port,
  _vao : GpuHandle,
  _mode : Int,
  _first : Int,
  _count : Int,
) -> Unit {
  ()
}

///|
pub fn BrowserWebGL2Port::uniform_4f(
  _self : BrowserWebGL2Port,
  _loc : GpuHandle,
  _x : Double,
  _y : Double,
  _z : Double,
  _w : Double,
) -> Unit {
  ()
}

///|
pub fn BrowserWebGL2Port::bind_pos_norm_vao(
  _self : BrowserWebGL2Port,
  _vao : GpuHandle,
  _vbo : GpuHandle,
) -> Bool {
  false
}
