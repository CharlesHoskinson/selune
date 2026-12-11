///|
/// Wasm-GC target `BrowserWebGL2Port` adapter backed by Jenevelle ABI v3 `StagingArena`
/// and pluggable `GlHostBridge` (`selune_wasm_gc_bridge_v3.mjs`, `SWB3-011`..`SWB3-021`, `SWB3-076`).
/// Defaults strictly to headless `NotBootstrapped` mode until bootstrapped + host-attached,
/// maintaining byte-identical `.mbti` across `native`, `js`, `wasm`, and `wasm-gc`.

///|
pub struct BrowserWebGL2Port {
  priv arena : @arena.StagingArena
  priv mut inst_id : Int
  priv mut canvas_handle : Int
  priv ctx_id : Int
  priv mut ctx_gen : Int
  priv mut gl_handle : Int
  priv mut next_slot_gen : Int
  priv mut bootstrapped : Bool
  priv mut disposed : Bool
  priv mut lost : Bool
  priv mut host_bridge : GlHostBridge?
  priv mut bound_tex0_slot : Int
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
    gl_handle: 0,
    next_slot_gen: 1,
    bootstrapped: false,
    disposed: false,
    lost: false,
    host_bridge: None,
    bound_tex0_slot: 0,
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
pub fn BrowserWebGL2Port::attach_host_bridge(
  self : BrowserWebGL2Port,
  bridge : GlHostBridge,
) -> Unit {
  if !self.disposed {
    self.host_bridge = Some(bridge)
  }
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
  self.gl_handle = 0
  self.host_bridge = None
  self.bound_tex0_slot = 0
}

///|
pub fn BrowserWebGL2Port::on_context_lost(self : BrowserWebGL2Port) -> Unit {
  self.lost = true
  self.bound_tex0_slot = 0
}

///|
pub fn BrowserWebGL2Port::on_context_restored(self : BrowserWebGL2Port) -> Int {
  self.lost = false
  self.bound_tex0_slot = 0
  self.ctx_gen = self.ctx_gen + 1
  self.ctx_gen
}

///|
fn BrowserWebGL2Port::wrap_handle(
  self : BrowserWebGL2Port,
  slot : Int,
  kind : HandleKind,
) -> GpuHandle {
  let sg = self.next_slot_gen
  self.next_slot_gen = sg + 1
  { ctx_id: self.ctx_id, ctx_gen: self.ctx_gen, slot, slot_gen: sg, kind }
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
    Err(_) => return Err(GlError::OutOfBounds("StagingArena slice out of bounds"))
    Ok(_) => ()
  }
  for i = 0; i < byte_len; i = i + 1 {
    match self.arena.write_u8(arena_offset + i, src[src_off + i]) {
      Err(_) => return Err(GlError::OutOfBounds("StagingArena write_u8 failed"))
      Ok(_) => ()
    }
  }
  Ok(self.arena.base_offset() + arena_offset)
}

///|
fn BrowserWebGL2Port::stage_string(
  self : BrowserWebGL2Port,
  arena_offset : Int,
  s : String,
) -> Result[(Int, Int), GlError] {
  let encoded = @utf8.encode(s)
  match self.arena.write_bytes(arena_offset, encoded) {
    Ok(n) => Ok((self.arena.base_offset() + arena_offset, n))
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
fn BrowserWebGL2Port::live_bridge(
  self : BrowserWebGL2Port,
) -> Result[GlHostBridge, GlError] {
  if self.disposed || self.lost || self.arena.is_disposed() {
    return Err(GlError::ContextLost)
  }
  if !self.bootstrapped {
    return Err(GlError::CapabilityDenied("NotBootstrapped"))
  }
  match self.host_bridge {
    Some(b) =>
      if self.gl_handle > 0 && !(b.is_lost)(self.inst_id, self.gl_handle) {
        Ok(b)
      } else {
        Err(GlError::ContextLost)
      }
    None => Err(self.bridge_err())
  }
}

///|
fn BrowserWebGL2Port::check_handle(
  self : BrowserWebGL2Port,
  h : GpuHandle,
  kind : HandleKind,
) -> Result[GlHostBridge, GlError] {
  let b = match self.live_bridge() {
    Ok(br) => br
    Err(e) => return Err(e)
  }
  if h.ctx_id != self.ctx_id {
    return Err(GlError::WrongContext(h.ctx_id, self.ctx_id))
  }
  if h.ctx_gen != self.ctx_gen || h.slot <= 0 {
    return Err(GlError::StaleHandle(h))
  }
  if h.kind != kind {
    return Err(GlError::WrongHandleKind)
  }
  Ok(b)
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
  if !self.bootstrapped {
    return Err(ContextError::WebGL2Unavailable)
  }
  match self.host_bridge {
    Some(b) => {
      let gh = (b.open_webgl2)(self.inst_id, self.canvas_handle, profile.stencil)
      if gh <= 0 {
        Err(ContextError::WebGL2Unavailable)
      } else {
        self.gl_handle = gh
        Ok(self.ctx_id)
      }
    }
    None => Err(ContextError::WebGL2Unavailable)
  }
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
  if self.lost || self.disposed {
    return true
  }
  match self.host_bridge {
    Some(b) => self.gl_handle > 0 && (b.is_lost)(self.inst_id, self.gl_handle)
    None => false
  }
}

///|
pub impl WebGL2Port for BrowserWebGL2Port with has_float_color_buffer(self) {
  match self.live_bridge() {
    Ok(b) =>
      match
        self.stage_string(@arena.ARENA_UNIFORM_OFFSET, "EXT_color_buffer_float") {
        Ok((abs_off, len)) =>
          (b.has_extension_arena)(self.inst_id, self.gl_handle, abs_off, len)
        Err(_) => false
      }
    Err(_) => false
  }
}

///|
pub impl WebGL2Port for BrowserWebGL2Port with create_buffer(self) {
  let b = match self.live_bridge() {
    Ok(br) => br
    Err(e) => return Err(e)
  }
  let id = (b.create_buffer)(self.inst_id, self.gl_handle)
  if id <= 0 {
    Err(GlError::AllocFailed("gl_create_buffer failed"))
  } else {
    Ok(self.wrap_handle(id, HandleKind::Buffer))
  }
}

///|
pub impl WebGL2Port for BrowserWebGL2Port with delete_buffer(self, h) {
  let b = match self.check_handle(h, HandleKind::Buffer) {
    Ok(br) => br
    Err(e) => return Err(e)
  }
  (b.delete_buffer)(self.inst_id, self.gl_handle, h.slot)
  Ok(())
}

///|
pub impl WebGL2Port for BrowserWebGL2Port with create_vao(self) {
  let b = match self.live_bridge() {
    Ok(br) => br
    Err(e) => return Err(e)
  }
  let id = (b.create_vao)(self.inst_id, self.gl_handle)
  if id <= 0 {
    Err(GlError::AllocFailed("gl_create_vertex_array failed"))
  } else {
    Ok(self.wrap_handle(id, HandleKind::Vao))
  }
}

///|
pub impl WebGL2Port for BrowserWebGL2Port with delete_vao(self, h) {
  let b = match self.check_handle(h, HandleKind::Vao) {
    Ok(br) => br
    Err(e) => return Err(e)
  }
  (b.delete_vao)(self.inst_id, self.gl_handle, h.slot)
  Ok(())
}

///|
pub impl WebGL2Port for BrowserWebGL2Port with create_program(
  self,
  vs,
  fs,
  _uniforms,
) {
  let b = match self.live_bridge() {
    Ok(br) => br
    Err(e) => return Err(e)
  }
  let s0 = (b.create_shader)(self.inst_id, self.gl_handle, 0x8B31)
  if s0 <= 0 {
    return Err(GlError::ProgramLinkFailed("create vertex shader failed"))
  }
  match self.stage_string(@arena.ARENA_BULK_OFFSET, vs) {
    Ok((off, len)) => {
      if (b.shader_source_arena)(self.inst_id, self.gl_handle, s0, off, len) != 0 ||
        (b.compile_shader)(self.inst_id, self.gl_handle, s0) == 0 {
        return Err(GlError::ProgramLinkFailed("vertex shader compile failed"))
      }
    }
    Err(e) => return Err(e)
  }
  let s1 = (b.create_shader)(self.inst_id, self.gl_handle, 0x8B30)
  if s1 <= 0 {
    return Err(GlError::ProgramLinkFailed("create fragment shader failed"))
  }
  match self.stage_string(@arena.ARENA_BULK_OFFSET, fs) {
    Ok((off, len)) => {
      if (b.shader_source_arena)(self.inst_id, self.gl_handle, s1, off, len) != 0 ||
        (b.compile_shader)(self.inst_id, self.gl_handle, s1) == 0 {
        return Err(GlError::ProgramLinkFailed("fragment shader compile failed"))
      }
    }
    Err(e) => return Err(e)
  }
  let p = (b.create_program)(self.inst_id, self.gl_handle)
  if p <= 0 {
    return Err(GlError::ProgramLinkFailed("createProgram failed"))
  }
  (b.attach_shader)(self.inst_id, self.gl_handle, p, s0)
  (b.attach_shader)(self.inst_id, self.gl_handle, p, s1)
  if (b.link_program)(self.inst_id, self.gl_handle, p) == 0 {
    return Err(GlError::ProgramLinkFailed("linkProgram failed"))
  }
  Ok(self.wrap_handle(p, HandleKind::Program))
}

///|
pub impl WebGL2Port for BrowserWebGL2Port with delete_program(self, h) {
  let _ = match self.check_handle(h, HandleKind::Program) {
    Ok(br) => br
    Err(e) => return Err(e)
  }
  Ok(())
}

///|
pub impl WebGL2Port for BrowserWebGL2Port with create_texture(self, fmt, w, h) {
  let b = match self.live_bridge() {
    Ok(br) => br
    Err(e) => return Err(e)
  }
  let id = (b.create_texture)(self.inst_id, self.gl_handle)
  if id <= 0 {
    return Err(GlError::AllocFailed("createTexture failed"))
  }
  (b.bind_texture)(self.inst_id, self.gl_handle, 0x0DE1, id)
  let typ = if fmt == GL_RGBA16F { 0x140B } else { 0x1401 }
  let _ = (b.tex_image_2d_arena)(
    self.inst_id,
    self.gl_handle,
    0x0DE1,
    0,
    fmt,
    w,
    h,
    0x1908,
    typ,
    0,
    0,
  )
  Ok(self.wrap_handle(id, HandleKind::Texture))
}

///|
pub impl WebGL2Port for BrowserWebGL2Port with delete_texture(self, h) {
  let b = match self.check_handle(h, HandleKind::Texture) {
    Ok(br) => br
    Err(e) => return Err(e)
  }
  (b.delete_texture)(self.inst_id, self.gl_handle, h.slot)
  Ok(())
}

///|
pub impl WebGL2Port for BrowserWebGL2Port with create_renderbuffer(
  self,
  fmt,
  w,
  h,
) {
  // On ABI v3 Wasm-GC, depth-stencil attachments are backed by DEPTH24_STENCIL8 textures
  let b = match self.live_bridge() {
    Ok(br) => br
    Err(e) => return Err(e)
  }
  let id = (b.create_texture)(self.inst_id, self.gl_handle)
  if id <= 0 {
    return Err(GlError::AllocFailed("create depth-stencil attachment failed"))
  }
  (b.bind_texture)(self.inst_id, self.gl_handle, 0x0DE1, id)
  let _ = (b.tex_image_2d_arena)(
    self.inst_id,
    self.gl_handle,
    0x0DE1,
    0,
    fmt,
    w,
    h,
    0x84F9,
    0x84FA,
    0,
    0,
  )
  Ok(self.wrap_handle(id, HandleKind::Renderbuffer))
}

///|
pub impl WebGL2Port for BrowserWebGL2Port with delete_renderbuffer(self, h) {
  let b = match self.check_handle(h, HandleKind::Renderbuffer) {
    Ok(br) => br
    Err(e) => return Err(e)
  }
  (b.delete_texture)(self.inst_id, self.gl_handle, h.slot)
  Ok(())
}

///|
pub impl WebGL2Port for BrowserWebGL2Port with create_framebuffer(self) {
  let b = match self.live_bridge() {
    Ok(br) => br
    Err(e) => return Err(e)
  }
  let id = (b.create_framebuffer)(self.inst_id, self.gl_handle)
  if id <= 0 {
    Err(GlError::AllocFailed("createFramebuffer failed"))
  } else {
    Ok(self.wrap_handle(id, HandleKind::Framebuffer))
  }
}

///|
pub impl WebGL2Port for BrowserWebGL2Port with delete_framebuffer(self, h) {
  let b = match self.check_handle(h, HandleKind::Framebuffer) {
    Ok(br) => br
    Err(e) => return Err(e)
  }
  (b.delete_framebuffer)(self.inst_id, self.gl_handle, h.slot)
  Ok(())
}

///|
pub impl WebGL2Port for BrowserWebGL2Port with get_uniform_location(
  self,
  prog,
  name,
) {
  if name.has_prefix("u_u_") {
    return Err(GlError::UnknownUniform(name))
  }
  let b = match self.check_handle(prog, HandleKind::Program) {
    Ok(br) => br
    Err(e) => return Err(e)
  }
  let (abs_off, len) = match
    self.stage_string(@arena.ARENA_UNIFORM_OFFSET, name) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let id = (b.get_uniform_location_arena)(
    self.inst_id,
    self.gl_handle,
    prog.slot,
    abs_off,
    len,
  )
  if id <= 0 {
    Err(GlError::UnknownUniform(name))
  } else {
    Ok(self.wrap_handle(id, HandleKind::UniformLoc))
  }
}

///|
pub impl WebGL2Port for BrowserWebGL2Port with buffer_data_bytes(
  self,
  buf,
  target,
  src,
  src_off,
  byte_len,
  usage,
) {
  let abs_off = match
    self.stage_fixed_bytes(@arena.ARENA_BULK_OFFSET, src, src_off, byte_len) {
    Ok(o) => o
    Err(e) => return Err(e)
  }
  let b = match self.check_handle(buf, HandleKind::Buffer) {
    Ok(br) => br
    Err(e) => return Err(e)
  }
  (b.bind_buffer)(self.inst_id, self.gl_handle, target, buf.slot)
  if (b.buffer_data_arena)(
      self.inst_id,
      self.gl_handle,
      target,
      abs_off,
      byte_len,
      usage,
    ) ==
    0 {
    Ok(())
  } else {
    Err(GlError::OutOfBounds("gl_buffer_data_arena failed"))
  }
}

///|
pub impl WebGL2Port for BrowserWebGL2Port with buffer_sub_data_bytes(
  self,
  buf,
  target,
  dst_off,
  src,
  src_off,
  byte_len,
) {
  let abs_off = match
    self.stage_fixed_bytes(@arena.ARENA_INSTANCE_OFFSET, src, src_off, byte_len) {
    Ok(o) => o
    Err(e) => return Err(e)
  }
  let b = match self.check_handle(buf, HandleKind::Buffer) {
    Ok(br) => br
    Err(e) => return Err(e)
  }
  (b.bind_buffer)(self.inst_id, self.gl_handle, target, buf.slot)
  if (b.buffer_sub_data_arena)(
      self.inst_id,
      self.gl_handle,
      target,
      dst_off,
      abs_off,
      byte_len,
    ) ==
    0 {
    Ok(())
  } else {
    Err(GlError::OutOfBounds("gl_buffer_sub_data_arena failed"))
  }
}

///|
pub impl WebGL2Port for BrowserWebGL2Port with bind_packed_terrain_uvec2(
  self,
  vao,
  vbo,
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
  let b = match self.check_handle(vao, HandleKind::Vao) {
    Ok(br) => br
    Err(e) => return Err(e)
  }
  match self.check_handle(vbo, HandleKind::Buffer) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  (b.bind_vao)(self.inst_id, self.gl_handle, vao.slot)
  (b.bind_buffer)(self.inst_id, self.gl_handle, GL_ARRAY_BUFFER, vbo.slot)
  (b.enable_attrib)(self.inst_id, self.gl_handle, location)
  (b.attrib_i_pointer)(
    self.inst_id,
    self.gl_handle,
    location,
    2,
    GL_UNSIGNED_INT,
    stride,
    offset,
  )
  (b.bind_vao)(self.inst_id, self.gl_handle, 0)
  Ok(())
}

///|
pub impl WebGL2Port for BrowserWebGL2Port with bind_interleaved_glb_vao(
  self,
  vao,
  vbo,
  ibo,
  stride,
) {
  if stride != GLB_INTERLEAVED_STRIDE {
    return Err(
      GlError::BadPackedLayout("GLB VAO requires interleaved stride=36"),
    )
  }
  let b = match self.check_handle(vao, HandleKind::Vao) {
    Ok(br) => br
    Err(e) => return Err(e)
  }
  match self.check_handle(vbo, HandleKind::Buffer) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match self.check_handle(ibo, HandleKind::Buffer) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  (b.bind_vao)(self.inst_id, self.gl_handle, vao.slot)
  (b.bind_buffer)(self.inst_id, self.gl_handle, GL_ARRAY_BUFFER, vbo.slot)
  (b.enable_attrib)(self.inst_id, self.gl_handle, 0)
  (b.attrib_pointer)(self.inst_id, self.gl_handle, 0, 3, GL_FLOAT, false, stride, 0)
  (b.enable_attrib)(self.inst_id, self.gl_handle, 1)
  (b.attrib_pointer)(self.inst_id, self.gl_handle, 1, 3, GL_FLOAT, false, stride, 12)
  (b.enable_attrib)(self.inst_id, self.gl_handle, 2)
  (b.attrib_pointer)(self.inst_id, self.gl_handle, 2, 3, GL_FLOAT, false, stride, 24)
  (b.bind_buffer)(self.inst_id, self.gl_handle, GL_ELEMENT_ARRAY_BUFFER, ibo.slot)
  (b.bind_vao)(self.inst_id, self.gl_handle, 0)
  Ok(())
}

///|
pub impl WebGL2Port for BrowserWebGL2Port with upload_rgba8_texture(
  self,
  tex,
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
  let abs_off = match
    self.stage_fixed_bytes(@arena.ARENA_BULK_OFFSET, src, src_off, byte_len) {
    Ok(o) => o
    Err(e) => return Err(e)
  }
  let b = match self.check_handle(tex, HandleKind::Texture) {
    Ok(br) => br
    Err(e) => return Err(e)
  }
  (b.bind_texture)(self.inst_id, self.gl_handle, 0x0DE1, tex.slot)
  (b.tex_parameter_i)(self.inst_id, self.gl_handle, 0x0DE1, 0x2801, GL_NEAREST)
  (b.tex_parameter_i)(self.inst_id, self.gl_handle, 0x0DE1, 0x2800, GL_NEAREST)
  (b.tex_parameter_i)(self.inst_id, self.gl_handle, 0x0DE1, 0x2802, 0x812F)
  (b.tex_parameter_i)(self.inst_id, self.gl_handle, 0x0DE1, 0x2803, 0x812F)
  if (b.tex_image_2d_arena)(
      self.inst_id,
      self.gl_handle,
      0x0DE1,
      0,
      GL_RGBA8,
      w,
      h,
      0x1908,
      0x1401,
      abs_off,
      byte_len,
    ) ==
    0 {
    Ok(())
  } else {
    Err(GlError::OutOfBounds("gl_tex_image_2d_arena failed"))
  }
}

///|
pub impl WebGL2Port for BrowserWebGL2Port with draw_arrays_instanced(
  self,
  vao,
  prog,
  mode,
  first,
  count,
  ic,
) {
  let b = match self.check_handle(vao, HandleKind::Vao) {
    Ok(br) => br
    Err(e) => return Err(e)
  }
  match self.check_handle(prog, HandleKind::Program) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  (b.use_program)(self.inst_id, self.gl_handle, prog.slot)
  (b.bind_vao)(self.inst_id, self.gl_handle, vao.slot)
  (b.draw_arrays_instanced)(self.inst_id, self.gl_handle, mode, first, count, ic)
  self.stats.draw_calls = self.stats.draw_calls + 1
  self.stats.instanced_draws = self.stats.instanced_draws + 1
  self.stats.total_instances = self.stats.total_instances + ic
  Ok(())
}

///|
pub impl WebGL2Port for BrowserWebGL2Port with draw_elements_instanced(
  self,
  vao,
  prog,
  mode,
  count,
  idx_type,
  offset,
  ic,
) {
  let b = match self.check_handle(vao, HandleKind::Vao) {
    Ok(br) => br
    Err(e) => return Err(e)
  }
  match self.check_handle(prog, HandleKind::Program) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  (b.use_program)(self.inst_id, self.gl_handle, prog.slot)
  (b.bind_vao)(self.inst_id, self.gl_handle, vao.slot)
  (b.draw_elements)(self.inst_id, self.gl_handle, mode, count, idx_type, offset)
  self.stats.draw_calls = self.stats.draw_calls + 1
  self.stats.instanced_draws = self.stats.instanced_draws + 1
  self.stats.total_instances = self.stats.total_instances + ic
  Ok(())
}

///|
pub impl WebGL2Port for BrowserWebGL2Port with attach_depth_stencil(
  self,
  fbo,
  rbo,
) {
  let b = match self.check_handle(fbo, HandleKind::Framebuffer) {
    Ok(br) => br
    Err(e) => return Err(e)
  }
  match self.check_handle(rbo, HandleKind::Renderbuffer) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  (b.bind_framebuffer)(self.inst_id, self.gl_handle, 0x8D40, fbo.slot)
  (b.framebuffer_texture_2d)(
    self.inst_id,
    self.gl_handle,
    0x8D40,
    0x821A,
    0x0DE1,
    rbo.slot,
    0,
  )
  Ok(())
}

///|
pub impl WebGL2Port for BrowserWebGL2Port with attach_color_texture(
  self,
  fbo,
  tex,
  _float_fmt,
) {
  let b = match self.check_handle(fbo, HandleKind::Framebuffer) {
    Ok(br) => br
    Err(e) => return Err(e)
  }
  match self.check_handle(tex, HandleKind::Texture) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  (b.bind_framebuffer)(self.inst_id, self.gl_handle, 0x8D40, fbo.slot)
  (b.framebuffer_texture_2d)(
    self.inst_id,
    self.gl_handle,
    0x8D40,
    0x8CE0,
    0x0DE1,
    tex.slot,
    0,
  )
  Ok(())
}

///|
pub impl WebGL2Port for BrowserWebGL2Port with check_framebuffer_complete(
  self,
  fbo,
) {
  let b = match self.check_handle(fbo, HandleKind::Framebuffer) {
    Ok(br) => br
    Err(e) => return Err(e)
  }
  (b.bind_framebuffer)(self.inst_id, self.gl_handle, 0x8D40, fbo.slot)
  let st = (b.check_framebuffer_status)(self.inst_id, self.gl_handle, 0x8D40)
  if st == GL_FRAMEBUFFER_COMPLETE {
    Ok(())
  } else {
    Err(GlError::IncompleteFramebuffer(st))
  }
}

///|
pub impl WebGL2Port for BrowserWebGL2Port with blit_depth(
  self,
  src,
  dst,
  w,
  h,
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
  let b = match self.check_handle(src, HandleKind::Framebuffer) {
    Ok(br) => br
    Err(e) => return Err(e)
  }
  let dst_slot = match dst {
    Some(dh) =>
      match self.check_handle(dh, HandleKind::Framebuffer) {
        Err(e) => return Err(e)
        Ok(_) => dh.slot
      }
    None => 0
  }
  (b.bind_framebuffer)(self.inst_id, self.gl_handle, 0x8CA8, src.slot)
  (b.bind_framebuffer)(self.inst_id, self.gl_handle, 0x8CA9, dst_slot)
  (b.blit_framebuffer)(
    self.inst_id,
    self.gl_handle,
    0,
    0,
    w,
    h,
    0,
    0,
    w,
    h,
    mask,
    filter,
  )
  Ok(())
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
  self : BrowserWebGL2Port,
  x : Int,
  y : Int,
  w : Int,
  h : Int,
) -> Unit {
  match self.live_bridge() {
    Ok(b) => (b.viewport)(self.inst_id, self.gl_handle, x, y, w, h)
    Err(_) => ()
  }
}

///|
pub fn BrowserWebGL2Port::begin_scene_pass(
  self : BrowserWebGL2Port,
  r : Double,
  g : Double,
  b_col : Double,
) -> Unit {
  match self.live_bridge() {
    Ok(b) => {
      (b.bind_framebuffer)(self.inst_id, self.gl_handle, 0x8D40, 0)
      (b.enable)(self.inst_id, self.gl_handle, 0x0B71)
      (b.enable)(self.inst_id, self.gl_handle, 0x0B44)
      (b.clear_color)(self.inst_id, self.gl_handle, r, g, b_col, 1.0)
      (b.clear)(self.inst_id, self.gl_handle, 0x4100)
    }
    Err(_) => ()
  }
}

///|
pub fn BrowserWebGL2Port::clear_depth(self : BrowserWebGL2Port) -> Unit {
  match self.live_bridge() {
    Ok(b) => (b.clear)(self.inst_id, self.gl_handle, 0x0100)
    Err(_) => ()
  }
}

///|
pub fn BrowserWebGL2Port::set_depth_cull(
  self : BrowserWebGL2Port,
  depth_write : Bool,
  cull_face : Bool,
) -> Unit {
  match self.live_bridge() {
    Ok(b) => {
      (b.depth_mask)(self.inst_id, self.gl_handle, depth_write)
      if cull_face {
        (b.enable)(self.inst_id, self.gl_handle, 0x0B44)
      } else {
        (b.disable)(self.inst_id, self.gl_handle, 0x0B44)
      }
    }
    Err(_) => ()
  }
}

///|
pub fn BrowserWebGL2Port::use_program(
  self : BrowserWebGL2Port,
  prog : GpuHandle,
) -> Unit {
  match self.live_bridge() {
    Ok(b) =>
      if prog.ctx_gen == self.ctx_gen {
        (b.use_program)(self.inst_id, self.gl_handle, prog.slot)
      }
    Err(_) => ()
  }
}

///|
pub fn BrowserWebGL2Port::uniform_1f(
  self : BrowserWebGL2Port,
  loc : GpuHandle,
  x : Double,
) -> Unit {
  match self.live_bridge() {
    Ok(b) =>
      if loc.ctx_gen == self.ctx_gen {
        (b.uniform_1f)(self.inst_id, self.gl_handle, loc.slot, x)
      }
    Err(_) => ()
  }
}

///|
pub fn BrowserWebGL2Port::uniform_2f(
  self : BrowserWebGL2Port,
  loc : GpuHandle,
  x : Double,
  y : Double,
) -> Unit {
  match self.live_bridge() {
    Ok(b) =>
      if loc.ctx_gen == self.ctx_gen {
        let off = @arena.ARENA_UNIFORM_OFFSET + 256
        let _ = self.arena.write_f32(off, Float::from_double(x))
        let _ = self.arena.write_f32(off + 4, Float::from_double(y))
        let _ = (b.uniform_f32v_arena)(
          self.inst_id,
          self.gl_handle,
          loc.slot,
          2,
          self.arena.base_offset() + off,
          1,
        )
      }
    Err(_) => ()
  }
}

///|
pub fn BrowserWebGL2Port::uniform_3f(
  self : BrowserWebGL2Port,
  loc : GpuHandle,
  x : Double,
  y : Double,
  z : Double,
) -> Unit {
  match self.live_bridge() {
    Ok(b) =>
      if loc.ctx_gen == self.ctx_gen {
        let off = @arena.ARENA_UNIFORM_OFFSET + 256
        let _ = self.arena.write_f32(off, Float::from_double(x))
        let _ = self.arena.write_f32(off + 4, Float::from_double(y))
        let _ = self.arena.write_f32(off + 8, Float::from_double(z))
        let _ = (b.uniform_f32v_arena)(
          self.inst_id,
          self.gl_handle,
          loc.slot,
          3,
          self.arena.base_offset() + off,
          1,
        )
      }
    Err(_) => ()
  }
}

///|
pub fn BrowserWebGL2Port::uniform_4f(
  self : BrowserWebGL2Port,
  loc : GpuHandle,
  x : Double,
  y : Double,
  z : Double,
  w : Double,
) -> Unit {
  match self.live_bridge() {
    Ok(b) =>
      if loc.ctx_gen == self.ctx_gen {
        let off = @arena.ARENA_UNIFORM_OFFSET + 256
        let _ = self.arena.write_f32(off, Float::from_double(x))
        let _ = self.arena.write_f32(off + 4, Float::from_double(y))
        let _ = self.arena.write_f32(off + 8, Float::from_double(z))
        let _ = self.arena.write_f32(off + 12, Float::from_double(w))
        let _ = (b.uniform_f32v_arena)(
          self.inst_id,
          self.gl_handle,
          loc.slot,
          4,
          self.arena.base_offset() + off,
          1,
        )
      }
    Err(_) => ()
  }
}

///|
pub fn BrowserWebGL2Port::uniform_mat4_from_arena(
  self : BrowserWebGL2Port,
  loc : GpuHandle,
  byte_offset : Int,
) -> Unit {
  match self.live_bridge() {
    Ok(b) =>
      if loc.ctx_gen == self.ctx_gen {
        let _ = (b.uniform_mat4_arena)(
          self.inst_id,
          self.gl_handle,
          loc.slot,
          self.arena.base_offset() + byte_offset,
          1,
        )
      }
    Err(_) => ()
  }
}

///|
pub fn BrowserWebGL2Port::draw_arrays_bound(
  self : BrowserWebGL2Port,
  vao : GpuHandle,
  mode : Int,
  first : Int,
  count : Int,
) -> Unit {
  match self.live_bridge() {
    Ok(b) =>
      if vao.ctx_gen == self.ctx_gen {
        (b.bind_vao)(self.inst_id, self.gl_handle, vao.slot)
        (b.draw_arrays)(self.inst_id, self.gl_handle, mode, first, count)
      }
    Err(_) => ()
  }
}

///|
pub fn BrowserWebGL2Port::bind_pos_norm_vao(
  self : BrowserWebGL2Port,
  vao : GpuHandle,
  vbo : GpuHandle,
) -> Bool {
  match self.live_bridge() {
    Ok(b) =>
      if vao.ctx_gen == self.ctx_gen && vbo.ctx_gen == self.ctx_gen {
        (b.bind_vao)(self.inst_id, self.gl_handle, vao.slot)
        (b.bind_buffer)(self.inst_id, self.gl_handle, GL_ARRAY_BUFFER, vbo.slot)
        (b.enable_attrib)(self.inst_id, self.gl_handle, 0)
        (b.attrib_pointer)(self.inst_id, self.gl_handle, 0, 3, GL_FLOAT, false, 24, 0)
        (b.enable_attrib)(self.inst_id, self.gl_handle, 1)
        (b.attrib_pointer)(self.inst_id, self.gl_handle, 1, 3, GL_FLOAT, false, 24, 12)
        (b.bind_vao)(self.inst_id, self.gl_handle, 0)
        true
      } else {
        false
      }
    Err(_) => false
  }
}

///|
pub fn BrowserWebGL2Port::bind_pos_uv_norm_vao(
  self : BrowserWebGL2Port,
  vao : GpuHandle,
  vbo : GpuHandle,
) -> Bool {
  match self.live_bridge() {
    Ok(b) =>
      if vao.ctx_gen == self.ctx_gen && vbo.ctx_gen == self.ctx_gen {
        (b.bind_vao)(self.inst_id, self.gl_handle, vao.slot)
        (b.bind_buffer)(self.inst_id, self.gl_handle, GL_ARRAY_BUFFER, vbo.slot)
        (b.enable_attrib)(self.inst_id, self.gl_handle, 0)
        (b.attrib_pointer)(self.inst_id, self.gl_handle, 0, 3, GL_FLOAT, false, 32, 0)
        (b.enable_attrib)(self.inst_id, self.gl_handle, 1)
        (b.attrib_pointer)(self.inst_id, self.gl_handle, 1, 2, GL_FLOAT, false, 32, 12)
        (b.enable_attrib)(self.inst_id, self.gl_handle, 2)
        (b.attrib_pointer)(self.inst_id, self.gl_handle, 2, 3, GL_FLOAT, false, 32, 20)
        (b.bind_vao)(self.inst_id, self.gl_handle, 0)
        true
      } else {
        false
      }
    Err(_) => false
  }
}

///|
pub fn BrowserWebGL2Port::bind_texture_unit(
  self : BrowserWebGL2Port,
  unit : Int,
  tex : GpuHandle,
) -> Unit {
  match self.live_bridge() {
    Ok(b) =>
      if tex.ctx_gen == self.ctx_gen {
        (b.active_texture)(self.inst_id, self.gl_handle, 0x84C0 + unit)
        (b.bind_texture)(self.inst_id, self.gl_handle, 0x0DE1, tex.slot)
        if unit == 0 {
          self.bound_tex0_slot = tex.slot
        }
      }
    Err(_) => ()
  }
}

///|
pub fn BrowserWebGL2Port::unbind_texture_unit(
  self : BrowserWebGL2Port,
  unit : Int,
) -> Unit {
  match self.live_bridge() {
    Ok(b) => {
      (b.active_texture)(self.inst_id, self.gl_handle, 0x84C0 + unit)
      (b.bind_texture)(self.inst_id, self.gl_handle, 0x0DE1, 0)
      if unit == 0 {
        self.bound_tex0_slot = 0
      }
    }
    Err(_) =>
      if unit == 0 {
        self.bound_tex0_slot = 0
      }
  }
}

///|
pub fn BrowserWebGL2Port::has_bound_texture_2d(
  self : BrowserWebGL2Port,
  unit : Int,
) -> Bool {
  self.is_live() && unit == 0 && self.bound_tex0_slot > 0
}

///|
pub fn BrowserWebGL2Port::program_has_active_uniform(
  self : BrowserWebGL2Port,
  prog : GpuHandle,
  name : String,
) -> Bool {
  WebGL2Port::get_uniform_location(self, prog, name) is Ok(_)
}

///|
pub fn BrowserWebGL2Port::uniform_1i(
  self : BrowserWebGL2Port,
  loc : GpuHandle,
  v : Int,
) -> Unit {
  match self.live_bridge() {
    Ok(b) =>
      if loc.ctx_gen == self.ctx_gen {
        (b.uniform_1i)(self.inst_id, self.gl_handle, loc.slot, v)
      }
    Err(_) => ()
  }
}

///|
pub fn BrowserWebGL2Port::draw_elements_bound(
  self : BrowserWebGL2Port,
  vao : GpuHandle,
  mode : Int,
  count : Int,
  idx_type : Int,
  offset : Int,
) -> Unit {
  match self.live_bridge() {
    Ok(b) =>
      if vao.ctx_gen == self.ctx_gen {
        (b.bind_vao)(self.inst_id, self.gl_handle, vao.slot)
        (b.draw_elements)(self.inst_id, self.gl_handle, mode, count, idx_type, offset)
      }
    Err(_) => ()
  }
}

///|
pub fn BrowserWebGL2Port::set_blend_mode(
  self : BrowserWebGL2Port,
  mode : Int,
) -> Unit {
  match self.live_bridge() {
    Ok(b) =>
      if mode == 0 {
        (b.disable)(self.inst_id, self.gl_handle, 0x0BE2)
      } else if mode == 1 {
        (b.enable)(self.inst_id, self.gl_handle, 0x0BE2)
        (b.blend_func)(self.inst_id, self.gl_handle, 0x0302, 0x0303)
      } else {
        (b.enable)(self.inst_id, self.gl_handle, 0x0BE2)
        (b.blend_func)(self.inst_id, self.gl_handle, 0x0302, 1)
      }
    Err(_) => ()
  }
}

///|
pub fn BrowserWebGL2Port::renderer_info(_self : BrowserWebGL2Port) -> String {
  "headless"
}

///|
pub fn BrowserWebGL2Port::last_gl_error(_self : BrowserWebGL2Port) -> Int {
  0
}
