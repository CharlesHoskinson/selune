///|
/// Deterministic, fault-injectable `MockWebGL2` implementing `WebGL2Port` across
/// `native`, `js`, and `wasm-gc` (`SWB3-011`..`SWB3-021`, `SWB3-076`).

///|
/// Recorded low-level GL effect for acceptance and negative-control assertions.
#derive(Eq, Debug)
pub(all) enum MockOp {
  OpenContext(ContextProfile)
  Create(GpuHandle)
  Delete(GpuHandle)
  BufferData(GpuHandle, Int, Int)
  BufferSubData(GpuHandle, Int, Int, Int)
  BindPackedUvec2(GpuHandle, GpuHandle, Int, Int, Int, Bool)
  BindGlbVao(GpuHandle, GpuHandle, GpuHandle, Int)
  UploadRgba8Texture(GpuHandle, Int, Int, Int)
  DrawArraysInstanced(GpuHandle, GpuHandle, Int, Int, Int, Int)
  DrawElementsInstanced(GpuHandle, GpuHandle, Int, Int, Int, Int, Int)
  BlitDepth(GpuHandle, GpuHandle?, Int, Int, Int, Int)
  ContextLost(Int)
  ContextRestored(Int)
}

///|
priv struct HandleSlot {
  mut alive : Bool
  mut slot_gen : Int
  mut ctx_gen : Int
  mut kind : HandleKind
  mut byte_cap : Int
  mut format : Int
  mut has_color : Bool
  mut has_depth_stencil : Bool
  mut depth_format : Int
  mut uniforms : Array[String]
}

///|
/// Deterministic host mock with slot recycling, generation checks, uniform verification,
/// framebuffer completeness checks, and context-loss/restore simulation.
pub struct MockWebGL2 {
  ctx_id : Int
  mut ctx_gen : Int
  mut opened : Bool
  mut lost : Bool
  mut deny_webgl2 : Bool
  mut deny_stencil : Bool
  mut deny_depth : Bool
  mut float_color_buffer : Bool
  mut fail_next_alloc : Bool
  mut force_incomplete_fbo : Bool
  mut opened_profile : ContextProfile?
  priv slots : Array[HandleSlot]
  free_slots : Array[Int]
  ops : Array[MockOp]
  stats : AllocStats
}

///|
pub fn MockWebGL2::new(ctx_id? : Int = 1) -> MockWebGL2 {
  {
    ctx_id,
    ctx_gen: 1,
    opened: false,
    lost: false,
    deny_webgl2: false,
    deny_stencil: false,
    deny_depth: false,
    float_color_buffer: true,
    fail_next_alloc: false,
    force_incomplete_fbo: false,
    opened_profile: None,
    slots: [],
    free_slots: [],
    ops: [],
    stats: AllocStats::new(),
  }
}

///|
pub fn MockWebGL2::set_deny_webgl2(self : MockWebGL2, v : Bool) -> Unit {
  self.deny_webgl2 = v
}

///|
pub fn MockWebGL2::set_deny_stencil(self : MockWebGL2, v : Bool) -> Unit {
  self.deny_stencil = v
}

///|
pub fn MockWebGL2::set_deny_depth(self : MockWebGL2, v : Bool) -> Unit {
  self.deny_depth = v
}

///|
pub fn MockWebGL2::set_float_color_buffer(self : MockWebGL2, v : Bool) -> Unit {
  self.float_color_buffer = v
}

///|
pub fn MockWebGL2::set_fail_next_alloc(self : MockWebGL2, v : Bool) -> Unit {
  self.fail_next_alloc = v
}

///|
pub fn MockWebGL2::set_force_incomplete_fbo(
  self : MockWebGL2,
  v : Bool,
) -> Unit {
  self.force_incomplete_fbo = v
}

///|
pub fn MockWebGL2::opened_profile(self : MockWebGL2) -> ContextProfile? {
  self.opened_profile
}

///|
pub fn MockWebGL2::recorded_ops(self : MockWebGL2) -> Array[MockOp] {
  self.ops
}

///|
pub fn MockWebGL2::clear_ops(self : MockWebGL2) -> Unit {
  self.ops.clear()
}

///|
/// Counts currently alive handles for the active context generation (leak check).
pub fn MockWebGL2::live_resource_count(self : MockWebGL2) -> Int {
  let mut n = 0
  for s in self.slots {
    if s.alive && s.ctx_gen == self.ctx_gen {
      n = n + 1
    }
  }
  n
}

///|
/// Simulates a browser `webglcontextlost` event (`SWB3-019`).
pub fn MockWebGL2::simulate_context_loss(self : MockWebGL2) -> Unit {
  self.lost = true
  self.ops.push(MockOp::ContextLost(self.ctx_gen))
}

///|
/// Simulates a browser `webglcontextrestored` event under a strictly incremented generation (`SWB3-019`).
/// All prior-generation handles are invalidated and cannot be used on the new generation.
pub fn MockWebGL2::simulate_context_restore(self : MockWebGL2) -> Int {
  self.lost = false
  self.ctx_gen = self.ctx_gen + 1
  for i = 0; i < self.slots.length(); i = i + 1 {
    if self.slots[i].alive {
      self.slots[i].alive = false
      self.slots[i].slot_gen = self.slots[i].slot_gen + 1
      self.free_slots.push(i)
    }
  }
  self.ops.push(MockOp::ContextRestored(self.ctx_gen))
  self.ctx_gen
}

///|
fn MockWebGL2::alloc_handle(
  self : MockWebGL2,
  kind : HandleKind,
  format? : Int = 0,
  uniforms? : Array[String] = [],
) -> Result[GpuHandle, GlError] {
  if self.lost {
    return Err(GlError::ContextLost)
  }
  if self.fail_next_alloc {
    self.fail_next_alloc = false
    return Err(GlError::AllocFailed("injected allocation refusal"))
  }
  let slot_idx = match self.free_slots.pop() {
    Some(idx) => {
      let s = self.slots[idx]
      s.alive = true
      s.slot_gen = s.slot_gen + 1
      s.ctx_gen = self.ctx_gen
      s.kind = kind
      s.byte_cap = 0
      s.format = format
      s.has_color = false
      s.has_depth_stencil = false
      s.depth_format = 0
      s.uniforms = uniforms
      idx
    }
    None => {
      let idx = self.slots.length()
      self.slots.push({
        alive: true,
        slot_gen: 1,
        ctx_gen: self.ctx_gen,
        kind,
        byte_cap: 0,
        format,
        has_color: false,
        has_depth_stencil: false,
        depth_format: 0,
        uniforms,
      })
      idx
    }
  }
  let h : GpuHandle = {
    ctx_id: self.ctx_id,
    ctx_gen: self.ctx_gen,
    slot: slot_idx,
    slot_gen: self.slots[slot_idx].slot_gen,
    kind,
  }
  self.ops.push(MockOp::Create(h))
  Ok(h)
}

///|
fn MockWebGL2::validate_handle(
  self : MockWebGL2,
  h : GpuHandle,
  expected_kind : HandleKind,
) -> Result[HandleSlot, GlError] {
  if self.lost {
    return Err(GlError::ContextLost)
  }
  if h.ctx_id != self.ctx_id {
    return Err(GlError::WrongContext(h.ctx_id, self.ctx_id))
  }
  if h.ctx_gen != self.ctx_gen {
    return Err(GlError::StaleHandle(h))
  }
  if h.slot < 0 || h.slot >= self.slots.length() {
    return Err(GlError::StaleHandle(h))
  }
  let s = self.slots[h.slot]
  if !s.alive || s.slot_gen != h.slot_gen || s.ctx_gen != self.ctx_gen {
    return Err(GlError::StaleHandle(h))
  }
  if s.kind != expected_kind || h.kind != expected_kind {
    return Err(GlError::WrongHandleKind)
  }
  Ok(s)
}

///|
fn MockWebGL2::delete_handle(
  self : MockWebGL2,
  h : GpuHandle,
  expected_kind : HandleKind,
) -> Result[Unit, GlError] {
  let s = match self.validate_handle(h, expected_kind) {
    Ok(slot) => slot
    Err(e) => return Err(e)
  }
  s.alive = false
  self.free_slots.push(h.slot)
  self.ops.push(MockOp::Delete(h))
  Ok(())
}

///|
pub impl WebGL2Port for MockWebGL2 with open_context(self, profile) {
  if self.lost {
    return Err(ContextError::ContextLost)
  }
  if self.deny_webgl2 || !profile.require_webgl2 {
    return Err(ContextError::WebGL2Unavailable)
  }
  if !profile.stencil || self.deny_stencil {
    return Err(ContextError::StencilUnavailable)
  }
  if !profile.depth || self.deny_depth {
    return Err(ContextError::DepthUnavailable)
  }
  self.opened = true
  self.opened_profile = Some(profile)
  self.ops.push(MockOp::OpenContext(profile))
  Ok(self.ctx_id)
}

///|
pub impl WebGL2Port for MockWebGL2 with context_id(self) {
  self.ctx_id
}

///|
pub impl WebGL2Port for MockWebGL2 with context_generation(self) {
  self.ctx_gen
}

///|
pub impl WebGL2Port for MockWebGL2 with is_context_lost(self) {
  self.lost
}

///|
pub impl WebGL2Port for MockWebGL2 with has_float_color_buffer(self) {
  self.float_color_buffer
}

///|
pub impl WebGL2Port for MockWebGL2 with create_buffer(self) {
  self.alloc_handle(HandleKind::Buffer)
}

///|
pub impl WebGL2Port for MockWebGL2 with delete_buffer(self, h) {
  self.delete_handle(h, HandleKind::Buffer)
}

///|
pub impl WebGL2Port for MockWebGL2 with create_vao(self) {
  self.alloc_handle(HandleKind::Vao)
}

///|
pub impl WebGL2Port for MockWebGL2 with delete_vao(self, h) {
  self.delete_handle(h, HandleKind::Vao)
}

///|
pub impl WebGL2Port for MockWebGL2 with create_program(
  self,
  vs,
  fs,
  declared_uniforms,
) {
  if vs.is_empty() || fs.is_empty() {
    return Err(GlError::ProgramLinkFailed("empty shader source"))
  }
  self.alloc_handle(HandleKind::Program, uniforms=declared_uniforms)
}

///|
pub impl WebGL2Port for MockWebGL2 with delete_program(self, h) {
  self.delete_handle(h, HandleKind::Program)
}

///|
pub impl WebGL2Port for MockWebGL2 with create_texture(self, fmt, w, h) {
  if w <= 0 || h <= 0 {
    return Err(GlError::InvalidArg("texture dimensions must be > 0"))
  }
  if fmt == GL_RGBA16F && !self.float_color_buffer {
    return Err(GlError::CapabilityDenied("EXT_color_buffer_float unavailable"))
  }
  self.alloc_handle(HandleKind::Texture, format=fmt)
}

///|
pub impl WebGL2Port for MockWebGL2 with delete_texture(self, h) {
  self.delete_handle(h, HandleKind::Texture)
}

///|
pub impl WebGL2Port for MockWebGL2 with create_renderbuffer(self, fmt, w, h) {
  if w <= 0 || h <= 0 {
    return Err(GlError::InvalidArg("renderbuffer dimensions must be > 0"))
  }
  self.alloc_handle(HandleKind::Renderbuffer, format=fmt)
}

///|
pub impl WebGL2Port for MockWebGL2 with delete_renderbuffer(self, h) {
  self.delete_handle(h, HandleKind::Renderbuffer)
}

///|
pub impl WebGL2Port for MockWebGL2 with create_framebuffer(self) {
  self.alloc_handle(HandleKind::Framebuffer)
}

///|
pub impl WebGL2Port for MockWebGL2 with delete_framebuffer(self, h) {
  self.delete_handle(h, HandleKind::Framebuffer)
}

///|
pub impl WebGL2Port for MockWebGL2 with get_uniform_location(self, prog, name) {
  let s = match self.validate_handle(prog, HandleKind::Program) {
    Ok(slot) => slot
    Err(e) => return Err(e)
  }
  if name.has_prefix("u_u_") {
    return Err(GlError::UnknownUniform(name))
  }
  let mut idx = -1
  for i = 0; i < s.uniforms.length(); i = i + 1 {
    if s.uniforms[i] == name {
      idx = i
      break
    }
  }
  if idx < 0 {
    return Err(GlError::UnknownUniform(name))
  }
  Ok({
    ctx_id: self.ctx_id,
    ctx_gen: self.ctx_gen,
    slot: prog.slot * 1024 + idx,
    slot_gen: prog.slot_gen,
    kind: HandleKind::UniformLoc,
  })
}

///|
pub impl WebGL2Port for MockWebGL2 with buffer_data_bytes(
  self,
  buf,
  target,
  src,
  src_off,
  byte_len,
  _usage,
) {
  let s = match self.validate_handle(buf, HandleKind::Buffer) {
    Ok(slot) => slot
    Err(e) => return Err(e)
  }
  match check_byte_range(src.length(), src_off, byte_len, "buffer_data_src") {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  s.byte_cap = byte_len
  self.ops.push(MockOp::BufferData(buf, target, byte_len))
  Ok(())
}

///|
pub impl WebGL2Port for MockWebGL2 with buffer_sub_data_bytes(
  self,
  buf,
  target,
  dst_off,
  src,
  src_off,
  byte_len,
) {
  let s = match self.validate_handle(buf, HandleKind::Buffer) {
    Ok(slot) => slot
    Err(e) => return Err(e)
  }
  match check_byte_range(src.length(), src_off, byte_len, "buffer_sub_src") {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match check_byte_range(s.byte_cap, dst_off, byte_len, "buffer_sub_dst") {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  self.ops.push(MockOp::BufferSubData(buf, target, dst_off, byte_len))
  Ok(())
}

///|
pub impl WebGL2Port for MockWebGL2 with bind_packed_terrain_uvec2(
  self,
  vao,
  vbo,
  location,
  stride,
  offset,
  integer_attrib,
) {
  match self.validate_handle(vao, HandleKind::Vao) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match self.validate_handle(vbo, HandleKind::Buffer) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  if !integer_attrib {
    return Err(
      GlError::BadPackedLayout(
        "packed v1 terrain requires integer attribute (vertexAttribIPointer), not normalized float",
      ),
    )
  }
  if stride != PACKED_VERTEX_STRIDE || offset != 0 || location < 0 {
    return Err(
      GlError::BadPackedLayout(
        "packed v1 terrain requires stride=8, offset=0, location>=0",
      ),
    )
  }
  self.ops.push(
    MockOp::BindPackedUvec2(vao, vbo, location, stride, offset, integer_attrib),
  )
  Ok(())
}

///|
pub impl WebGL2Port for MockWebGL2 with bind_interleaved_glb_vao(
  self,
  vao,
  vbo,
  ibo,
  stride,
) {
  match self.validate_handle(vao, HandleKind::Vao) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match self.validate_handle(vbo, HandleKind::Buffer) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match self.validate_handle(ibo, HandleKind::Buffer) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  if stride != GLB_INTERLEAVED_STRIDE {
    return Err(
      GlError::BadPackedLayout("GLB VAO requires interleaved stride=36"),
    )
  }
  self.ops.push(MockOp::BindGlbVao(vao, vbo, ibo, stride))
  Ok(())
}

///|
pub impl WebGL2Port for MockWebGL2 with upload_rgba8_texture(
  self,
  tex,
  w,
  h,
  src,
  src_off,
  byte_len,
) {
  match self.validate_handle(tex, HandleKind::Texture) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  if w <= 0 || h <= 0 || byte_len != w * h * 4 {
    return Err(
      GlError::InvalidArg("RGBA8 texture upload requires byte_len == w*h*4"),
    )
  }
  match check_byte_range(src.length(), src_off, byte_len, "rgba8_tex_src") {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  self.ops.push(MockOp::UploadRgba8Texture(tex, w, h, byte_len))
  Ok(())
}

///|
pub impl WebGL2Port for MockWebGL2 with draw_arrays_instanced(
  self,
  vao,
  prog,
  mode,
  first,
  count,
  instance_count,
) {
  match self.validate_handle(vao, HandleKind::Vao) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match self.validate_handle(prog, HandleKind::Program) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  if first < 0 || count < 0 || instance_count < 0 {
    return Err(GlError::InvalidArg("negative draw count"))
  }
  self.stats.draw_calls = self.stats.draw_calls + 1
  self.stats.instanced_draws = self.stats.instanced_draws + 1
  self.stats.total_instances = self.stats.total_instances + instance_count
  self.ops.push(
    MockOp::DrawArraysInstanced(vao, prog, mode, first, count, instance_count),
  )
  Ok(())
}

///|
pub impl WebGL2Port for MockWebGL2 with draw_elements_instanced(
  self,
  vao,
  prog,
  mode,
  count,
  idx_type,
  offset,
  instance_count,
) {
  match self.validate_handle(vao, HandleKind::Vao) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match self.validate_handle(prog, HandleKind::Program) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  if count < 0 || offset < 0 || instance_count < 0 {
    return Err(GlError::InvalidArg("negative draw_elements count"))
  }
  self.stats.draw_calls = self.stats.draw_calls + 1
  self.stats.instanced_draws = self.stats.instanced_draws + 1
  self.stats.total_instances = self.stats.total_instances + instance_count
  self.ops.push(
    MockOp::DrawElementsInstanced(
      vao,
      prog,
      mode,
      count,
      idx_type,
      offset,
      instance_count,
    ),
  )
  Ok(())
}

///|
pub impl WebGL2Port for MockWebGL2 with attach_depth_stencil(self, fbo, rbo) {
  let fs = match self.validate_handle(fbo, HandleKind::Framebuffer) {
    Ok(slot) => slot
    Err(e) => return Err(e)
  }
  let rs = match self.validate_handle(rbo, HandleKind::Renderbuffer) {
    Ok(slot) => slot
    Err(e) => return Err(e)
  }
  fs.has_depth_stencil = true
  fs.depth_format = rs.format
  Ok(())
}

///|
pub impl WebGL2Port for MockWebGL2 with attach_color_texture(
  self,
  fbo,
  tex,
  float_format,
) {
  let fs = match self.validate_handle(fbo, HandleKind::Framebuffer) {
    Ok(slot) => slot
    Err(e) => return Err(e)
  }
  let ts = match self.validate_handle(tex, HandleKind::Texture) {
    Ok(slot) => slot
    Err(e) => return Err(e)
  }
  if float_format && ts.format != GL_RGBA16F {
    return Err(GlError::InvalidArg("expected GL_RGBA16F color attachment"))
  }
  fs.has_color = true
  Ok(())
}

///|
pub impl WebGL2Port for MockWebGL2 with check_framebuffer_complete(self, fbo) {
  let fs = match self.validate_handle(fbo, HandleKind::Framebuffer) {
    Ok(slot) => slot
    Err(e) => return Err(e)
  }
  if self.force_incomplete_fbo || !fs.has_color {
    return Err(
      GlError::IncompleteFramebuffer(GL_FRAMEBUFFER_INCOMPLETE_ATTACHMENT),
    )
  }
  Ok(())
}

///|
pub impl WebGL2Port for MockWebGL2 with blit_depth(
  self,
  src_fbo,
  dst_fbo,
  width,
  height,
  mask,
  filter,
) {
  let src_slot = match self.validate_handle(src_fbo, HandleKind::Framebuffer) {
    Ok(slot) => slot
    Err(e) => return Err(e)
  }
  match dst_fbo {
    Some(dh) =>
      match self.validate_handle(dh, HandleKind::Framebuffer) {
        Err(e) => return Err(e)
        Ok(_) => ()
      }
    None => ()
  }
  if !src_slot.has_depth_stencil {
    return Err(
      GlError::InvalidBlitSource(
        "color-only source FBO lacks DEPTH24_STENCIL8 attachment",
      ),
    )
  }
  if src_slot.depth_format != GL_DEPTH24_STENCIL8 {
    return Err(
      GlError::InvalidBlitSource(
        "mismatched depth attachment format (expected GL_DEPTH24_STENCIL8)",
      ),
    )
  }
  if mask != GL_DEPTH_BUFFER_BIT || filter != GL_NEAREST {
    return Err(
      GlError::InvalidBlitSource(
        "depth blit requires GL_DEPTH_BUFFER_BIT and GL_NEAREST",
      ),
    )
  }
  if width <= 0 || height <= 0 {
    return Err(GlError::InvalidArg("blit dimensions must be > 0"))
  }
  self.ops.push(MockOp::BlitDepth(src_fbo, dst_fbo, width, height, mask, filter))
  Ok(())
}

///|
pub impl WebGL2Port for MockWebGL2 with alloc_stats(self) {
  self.stats
}

///|
pub impl WebGL2Port for MockWebGL2 with reset_frame_stats(self) {
  self.stats.reset()
}
