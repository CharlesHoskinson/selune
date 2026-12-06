///|
/// Native/wasm headless `BrowserWebGL2Port` adapter (`SWB3-011`..`SWB3-021`, `SWB3-076`).
/// Defaults strictly to headless `NotBootstrapped` mode and exposes a byte-identical
/// public `.mbti` to the `js` and `wasm-gc` adapters.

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
pub fn BrowserWebGL2Port::attach_context_listeners(
  _self : BrowserWebGL2Port,
  _on_lost : () -> Unit,
  _on_restored : (Int) -> Unit,
) -> Bool {
  false
}

///|
pub fn BrowserWebGL2Port::attach_host_bridge(
  _self : BrowserWebGL2Port,
  _bridge : GlHostBridge,
) -> Unit {
  ()
}

///|
pub fn BrowserWebGL2Port::registry_object_count(
  _self : BrowserWebGL2Port,
) -> Int {
  0
}

///|
pub fn BrowserWebGL2Port::registry_counts(
  _self : BrowserWebGL2Port,
) -> RegistryCounts {
  RegistryCounts::zero()
}

///|
fn BrowserWebGL2Port::headless_err(self : BrowserWebGL2Port) -> GlError {
  if self.disposed || self.lost || self.arena.is_disposed() {
    GlError::ContextLost
  } else if !self.bootstrapped {
    GlError::CapabilityDenied("NotBootstrapped")
  } else {
    GlError::CapabilityDenied("headless native target has no WebGL2 host")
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
  Err(self.headless_err())
}

///|
pub impl WebGL2Port for BrowserWebGL2Port with delete_buffer(self, _h) {
  Err(self.headless_err())
}

///|
pub impl WebGL2Port for BrowserWebGL2Port with create_vao(self) {
  Err(self.headless_err())
}

///|
pub impl WebGL2Port for BrowserWebGL2Port with delete_vao(self, _h) {
  Err(self.headless_err())
}

///|
pub impl WebGL2Port for BrowserWebGL2Port with create_program(
  self,
  _vs,
  _fs,
  _uniforms,
) {
  Err(self.headless_err())
}

///|
pub impl WebGL2Port for BrowserWebGL2Port with delete_program(self, _h) {
  Err(self.headless_err())
}

///|
pub impl WebGL2Port for BrowserWebGL2Port with create_texture(
  self,
  _fmt,
  _w,
  _h,
) {
  Err(self.headless_err())
}

///|
pub impl WebGL2Port for BrowserWebGL2Port with delete_texture(self, _h) {
  Err(self.headless_err())
}

///|
pub impl WebGL2Port for BrowserWebGL2Port with create_renderbuffer(
  self,
  _fmt,
  _w,
  _h,
) {
  Err(self.headless_err())
}

///|
pub impl WebGL2Port for BrowserWebGL2Port with delete_renderbuffer(self, _h) {
  Err(self.headless_err())
}

///|
pub impl WebGL2Port for BrowserWebGL2Port with create_framebuffer(self) {
  Err(self.headless_err())
}

///|
pub impl WebGL2Port for BrowserWebGL2Port with delete_framebuffer(self, _h) {
  Err(self.headless_err())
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
  Err(self.headless_err())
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
  match check_byte_range(src.length(), src_off, byte_len, "buffer_data_src") {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  Err(self.headless_err())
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
  match check_byte_range(src.length(), src_off, byte_len, "buffer_sub_src") {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  Err(self.headless_err())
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
  Err(self.headless_err())
}

///|
pub impl WebGL2Port for BrowserWebGL2Port with bind_interleaved_glb_vao(
  self,
  _vao,
  _vbo,
  _ibo,
  stride,
) {
  if stride != GLB_INTERLEAVED_STRIDE {
    return Err(
      GlError::BadPackedLayout("GLB VAO requires interleaved stride=36"),
    )
  }
  Err(self.headless_err())
}

///|
pub impl WebGL2Port for BrowserWebGL2Port with upload_rgba8_texture(
  self,
  _tex,
  w,
  h,
  src,
  src_off,
  byte_len,
) {
  if w <= 0 || h <= 0 || byte_len != w * h * 4 {
    return Err(
      GlError::InvalidArg("RGBA8 texture upload requires byte_len == w*h*4"),
    )
  }
  match check_byte_range(src.length(), src_off, byte_len, "rgba8_tex_src") {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  Err(self.headless_err())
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
  Err(self.headless_err())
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
  Err(self.headless_err())
}

///|
pub impl WebGL2Port for BrowserWebGL2Port with attach_depth_stencil(
  self,
  _fbo,
  _rbo,
) {
  Err(self.headless_err())
}

///|
pub impl WebGL2Port for BrowserWebGL2Port with attach_color_texture(
  self,
  _fbo,
  _tex,
  _float_fmt,
) {
  Err(self.headless_err())
}

///|
pub impl WebGL2Port for BrowserWebGL2Port with check_framebuffer_complete(
  self,
  _fbo,
) {
  Err(self.headless_err())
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
  Err(self.headless_err())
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
pub fn BrowserWebGL2Port::clear_depth(_self : BrowserWebGL2Port) -> Unit {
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

///|
pub fn BrowserWebGL2Port::bind_pos_uv_norm_vao(
  _self : BrowserWebGL2Port,
  _vao : GpuHandle,
  _vbo : GpuHandle,
) -> Bool {
  false
}

///|
pub fn BrowserWebGL2Port::bind_texture_unit(
  _self : BrowserWebGL2Port,
  _unit : Int,
  _tex : GpuHandle,
) -> Unit {
  ()
}

///|
pub fn BrowserWebGL2Port::unbind_texture_unit(
  _self : BrowserWebGL2Port,
  _unit : Int,
) -> Unit {
  ()
}

///|
pub fn BrowserWebGL2Port::has_bound_texture_2d(
  _self : BrowserWebGL2Port,
  _unit : Int,
) -> Bool {
  false
}

///|
pub fn BrowserWebGL2Port::program_has_active_uniform(
  _self : BrowserWebGL2Port,
  _prog : GpuHandle,
  _name : String,
) -> Bool {
  false
}

///|
pub fn BrowserWebGL2Port::uniform_1i(
  _self : BrowserWebGL2Port,
  _loc : GpuHandle,
  _v : Int,
) -> Unit {
  ()
}

///|
pub fn BrowserWebGL2Port::draw_elements_bound(
  _self : BrowserWebGL2Port,
  _vao : GpuHandle,
  _mode : Int,
  _count : Int,
  _idx_type : Int,
  _offset : Int,
) -> Unit {
  ()
}

///|
pub fn BrowserWebGL2Port::set_blend_mode(
  _self : BrowserWebGL2Port,
  _mode : Int,
) -> Unit {
  ()
}

///|
pub fn BrowserWebGL2Port::renderer_info(_self : BrowserWebGL2Port) -> String {
  "headless"
}

///|
pub fn BrowserWebGL2Port::last_gl_error(_self : BrowserWebGL2Port) -> Int {
  0
}
