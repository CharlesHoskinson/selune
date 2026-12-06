///|
/// JS browser target `BrowserWebGL2Port` thin WebIDL host adapter
/// (`SWB3-011`..`SWB3-021`, `SWB3-076`, byte-identical `.mbti` across targets).
/// Defaults cleanly to headless `NotBootstrapped` mode in Node/non-DOM environments.

///|
extern "js" fn js_gl_has_webgl2() -> Bool =
  #| () => typeof WebGL2RenderingContext !== "undefined"

///|
extern "js" fn js_gl_open_context(canvas_handle : Int, stencil : Bool) -> Int =
  #| (ch, stencil) => {
  #|   const reg = globalThis.__jv3_gl || (globalThis.__jv3_gl = { next: 1, ctxs: new Map(), objs: new Map(), canvases: new Map(), ctxObjs: new Map(), progUniforms: new Map(), ctxListeners: new Map() });
  #|   const c = reg.canvases.get(ch);
  #|   if (!c || typeof c.getContext !== "function") return 0;
  #|   const gl = c.getContext("webgl2", { alpha: false, antialias: false, depth: true, stencil: !!stencil, premultipliedAlpha: false, preserveDrawingBuffer: false, powerPreference: "high-performance" });
  #|   if (!gl) return 0;
  #|   const id = reg.next++;
  #|   reg.ctxs.set(id, gl);
  #|   reg.ctxObjs.set(id, new Set());
  #|   return id;
  #| }

///|
extern "js" fn js_gl_attach_context_listeners(
  ch : Int,
  on_lost : () -> Unit,
  on_restored : () -> Unit,
) -> Bool =
  #| (ch, onLost, onRestored) => {
  #|   const reg = globalThis.__jv3_gl;
  #|   const c = reg && reg.canvases.get(ch);
  #|   if (!c || typeof c.addEventListener !== "function") return false;
  #|   if (!reg.ctxListeners) reg.ctxListeners = new Map();
  #|   const prev = reg.ctxListeners.get(ch);
  #|   if (prev) {
  #|     try { c.removeEventListener("webglcontextlost", prev.lost); } catch (_) {}
  #|     try { c.removeEventListener("webglcontextrestored", prev.restored); } catch (_) {}
  #|   }
  #|   const lost = (ev) => { if (ev && typeof ev.preventDefault === "function") ev.preventDefault(); onLost(); };
  #|   const restored = () => { onRestored(); };
  #|   c.addEventListener("webglcontextlost", lost, false);
  #|   c.addEventListener("webglcontextrestored", restored, false);
  #|   reg.ctxListeners.set(ch, { lost, restored });
  #|   return true;
  #| }

///|
extern "js" fn js_gl_detach_context_listeners(ch : Int) -> Unit =
  #| (ch) => {
  #|   const reg = globalThis.__jv3_gl;
  #|   if (!reg || !reg.ctxListeners) return;
  #|   const c = reg.canvases.get(ch);
  #|   const prev = reg.ctxListeners.get(ch);
  #|   if (prev && c && typeof c.removeEventListener === "function") {
  #|     try { c.removeEventListener("webglcontextlost", prev.lost); } catch (_) {}
  #|     try { c.removeEventListener("webglcontextrestored", prev.restored); } catch (_) {}
  #|   }
  #|   reg.ctxListeners.delete(ch);
  #| }

///|
extern "js" fn js_gl_release_canvas(ch : Int) -> Unit =
  #| (ch) => {
  #|   const reg = globalThis.__jv3_gl;
  #|   if (!reg || ch <= 0) return;
  #|   if (reg.canvases) reg.canvases.delete(ch);
  #| }

///|
extern "js" fn js_gl_registry_count_kind(kind : Int) -> Int =
  #| (kind) => {
  #|   const reg = globalThis.__jv3_gl;
  #|   if (!reg) return 0;
  #|   if (kind === 0) return reg.canvases ? reg.canvases.size : 0;
  #|   if (kind === 1) return reg.ctxs ? reg.ctxs.size : 0;
  #|   if (kind === 2) return reg.objs ? reg.objs.size : 0;
  #|   if (kind === 3) return reg.progUniforms ? reg.progUniforms.size : 0;
  #|   if (kind === 4) return reg.ctxListeners ? reg.ctxListeners.size : 0;
  #|   return 0;
  #| }

///|
extern "js" fn js_gl_purge_context_objs(gh : Int, remove_ctx : Bool) -> Unit =
  #| (gh, removeCtx) => {
  #|   const reg = globalThis.__jv3_gl;
  #|   if (!reg || gh <= 0) return;
  #|   const set = reg.ctxObjs && reg.ctxObjs.get(gh);
  #|   if (set) {
  #|     for (const oid of set) {
  #|       reg.objs.delete(oid);
  #|       if (reg.progUniforms) reg.progUniforms.delete(oid);
  #|     }
  #|     set.clear();
  #|   }
  #|   if (removeCtx) {
  #|     if (reg.ctxObjs) reg.ctxObjs.delete(gh);
  #|     reg.ctxs.delete(gh);
  #|   }
  #| }

///|
extern "js" fn js_gl_registry_obj_count(gh : Int) -> Int =
  #| (gh) => {
  #|   const reg = globalThis.__jv3_gl;
  #|   if (!reg || gh <= 0 || !reg.ctxObjs) return 0;
  #|   const set = reg.ctxObjs.get(gh);
  #|   return set ? set.size : 0;
  #| }

///|
extern "js" fn js_gl_is_lost(gh : Int) -> Bool =
  #| (gh) => {
  #|   const reg = globalThis.__jv3_gl;
  #|   const gl = reg && reg.ctxs.get(gh);
  #|   return !gl || (typeof gl.isContextLost === "function" && gl.isContextLost());
  #| }

///|
extern "js" fn js_gl_has_float_rt(gh : Int) -> Bool =
  #| (gh) => {
  #|   const reg = globalThis.__jv3_gl;
  #|   const gl = reg && reg.ctxs.get(gh);
  #|   return !!(gl && gl.getExtension("EXT_color_buffer_float"));
  #| }

///|
extern "js" fn js_gl_create_obj(gh : Int, kind : Int, fmt : Int, w : Int, h : Int) -> Int =
  #| (gh, kind, fmt, w, h) => {
  #|   const reg = globalThis.__jv3_gl;
  #|   const gl = reg && reg.ctxs.get(gh);
  #|   if (!gl) return 0;
  #|   let obj = null;
  #|   if (kind === 0) obj = gl.createBuffer();
  #|   else if (kind === 1) obj = gl.createVertexArray();
  #|   else if (kind === 2) { obj = gl.createTexture(); if (obj) { gl.bindTexture(gl.TEXTURE_2D, obj); gl.texImage2D(gl.TEXTURE_2D, 0, fmt, w, h, 0, gl.RGBA, fmt === 0x881A ? gl.HALF_FLOAT : gl.UNSIGNED_BYTE, null); } }
  #|   else if (kind === 3) { obj = gl.createRenderbuffer(); if (obj) { gl.bindRenderbuffer(gl.RENDERBUFFER, obj); gl.renderbufferStorage(gl.RENDERBUFFER, fmt, w, h); } }
  #|   else if (kind === 4) obj = gl.createFramebuffer();
  #|   if (!obj) return 0;
  #|   const id = reg.next++;
  #|   reg.objs.set(id, obj);
  #|   let cset = reg.ctxObjs && reg.ctxObjs.get(gh);
  #|   if (!cset && reg.ctxObjs) { cset = new Set(); reg.ctxObjs.set(gh, cset); }
  #|   if (cset) cset.add(id);
  #|   return id;
  #| }

///|
extern "js" fn js_gl_delete_obj(gh : Int, kind : Int, oh : Int) -> Unit =
  #| (gh, kind, oh) => {
  #|   const reg = globalThis.__jv3_gl;
  #|   const gl = reg && reg.ctxs.get(gh);
  #|   const obj = reg && reg.objs.get(oh);
  #|   if (!reg) return;
  #|   reg.objs.delete(oh);
  #|   const cset = reg.ctxObjs && reg.ctxObjs.get(gh);
  #|   if (cset) cset.delete(oh);
  #|   if (kind === 5 && reg.progUniforms) {
  #|     const ulist = reg.progUniforms.get(oh);
  #|     if (ulist) {
  #|       for (const uid of ulist) {
  #|         reg.objs.delete(uid);
  #|         if (cset) cset.delete(uid);
  #|       }
  #|       reg.progUniforms.delete(oh);
  #|     }
  #|   }
  #|   if (!gl || !obj) return;
  #|   if (kind === 0) gl.deleteBuffer(obj);
  #|   else if (kind === 1) gl.deleteVertexArray(obj);
  #|   else if (kind === 2) gl.deleteTexture(obj);
  #|   else if (kind === 3) gl.deleteRenderbuffer(obj);
  #|   else if (kind === 4) gl.deleteFramebuffer(obj);
  #|   else if (kind === 5) gl.deleteProgram(obj);
  #| }

///|
extern "js" fn js_gl_link_program(gh : Int, vs : String, fs : String) -> Int =
  #| (gh, vs, fs) => {
  #|   const reg = globalThis.__jv3_gl;
  #|   const gl = reg && reg.ctxs.get(gh);
  #|   if (!gl) return 0;
  #|   const s0 = gl.createShader(gl.VERTEX_SHADER);
  #|   gl.shaderSource(s0, vs); gl.compileShader(s0);
  #|   if (!gl.getShaderParameter(s0, gl.COMPILE_STATUS)) { gl.deleteShader(s0); return 0; }
  #|   const s1 = gl.createShader(gl.FRAGMENT_SHADER);
  #|   gl.shaderSource(s1, fs); gl.compileShader(s1);
  #|   if (!gl.getShaderParameter(s1, gl.COMPILE_STATUS)) { gl.deleteShader(s0); gl.deleteShader(s1); return 0; }
  #|   const p = gl.createProgram();
  #|   gl.attachShader(p, s0); gl.attachShader(p, s1); gl.linkProgram(p);
  #|   gl.deleteShader(s0); gl.deleteShader(s1);
  #|   if (!gl.getProgramParameter(p, gl.LINK_STATUS)) { gl.deleteProgram(p); return 0; }
  #|   const id = reg.next++;
  #|   reg.objs.set(id, p);
  #|   let cset = reg.ctxObjs && reg.ctxObjs.get(gh);
  #|   if (!cset && reg.ctxObjs) { cset = new Set(); reg.ctxObjs.set(gh, cset); }
  #|   if (cset) cset.add(id);
  #|   if (reg.progUniforms) reg.progUniforms.set(id, new Set());
  #|   return id;
  #| }

///|
extern "js" fn js_gl_get_uniform_loc(gh : Int, ph : Int, name : String) -> Int =
  #| (gh, ph, name) => {
  #|   const reg = globalThis.__jv3_gl;
  #|   const gl = reg && reg.ctxs.get(gh);
  #|   const p = reg && reg.objs.get(ph);
  #|   if (!gl || !p) return 0;
  #|   const loc = gl.getUniformLocation(p, name);
  #|   if (loc === null) return 0;
  #|   const id = reg.next++;
  #|   reg.objs.set(id, loc);
  #|   const cset = reg.ctxObjs && reg.ctxObjs.get(gh);
  #|   if (cset) cset.add(id);
  #|   if (reg.progUniforms) {
  #|     let uset = reg.progUniforms.get(ph);
  #|     if (!uset) { uset = new Set(); reg.progUniforms.set(ph, uset); }
  #|     uset.add(id);
  #|   }
  #|   return id;
  #| }

///|
extern "js" fn js_gl_buffer_data(
  gh : Int,
  bh : Int,
  target : Int,
  src : FixedArray[Byte],
  src_off : Int,
  byte_len : Int,
  usage : Int,
) -> Bool =
  #| (gh, bh, target, src, src_off, byte_len, usage) => {
  #|   const reg = globalThis.__jv3_gl;
  #|   const gl = reg && reg.ctxs.get(gh);
  #|   const buf = reg && reg.objs.get(bh);
  #|   if (!gl || !buf) return false;
  #|   if (target === gl.ELEMENT_ARRAY_BUFFER) gl.bindVertexArray(null);
  #|   gl.bindBuffer(target, buf);
  #|   gl.bufferData(target, src, usage, src_off, byte_len);
  #|   return true;
  #| }

///|
extern "js" fn js_gl_buffer_sub_data(
  gh : Int,
  bh : Int,
  target : Int,
  dst_off : Int,
  src : FixedArray[Byte],
  src_off : Int,
  byte_len : Int,
) -> Bool =
  #| (gh, bh, target, dst_off, src, src_off, byte_len) => {
  #|   const reg = globalThis.__jv3_gl;
  #|   const gl = reg && reg.ctxs.get(gh);
  #|   const buf = reg && reg.objs.get(bh);
  #|   if (!gl || !buf) return false;
  #|   if (target === gl.ELEMENT_ARRAY_BUFFER) gl.bindVertexArray(null);
  #|   gl.bindBuffer(target, buf);
  #|   gl.bufferSubData(target, dst_off, src, src_off, byte_len);
  #|   return true;
  #| }

///|
extern "js" fn js_gl_bind_packed_uvec2(
  gh : Int,
  vh : Int,
  bh : Int,
  loc : Int,
  stride : Int,
  offset : Int,
) -> Bool =
  #| (gh, vh, bh, loc, stride, offset) => {
  #|   const reg = globalThis.__jv3_gl;
  #|   const gl = reg && reg.ctxs.get(gh);
  #|   const vao = reg && reg.objs.get(vh);
  #|   const buf = reg && reg.objs.get(bh);
  #|   if (!gl || !vao || !buf) return false;
  #|   gl.bindVertexArray(vao);
  #|   gl.bindBuffer(gl.ARRAY_BUFFER, buf);
  #|   gl.enableVertexAttribArray(loc);
  #|   gl.vertexAttribIPointer(loc, 2, gl.UNSIGNED_INT, stride, offset);
  #|   gl.bindVertexArray(null);
  #|   return true;
  #| }

///|
extern "js" fn js_gl_draw_arrays_instanced(
  gh : Int,
  vh : Int,
  ph : Int,
  mode : Int,
  first : Int,
  count : Int,
  ic : Int,
) -> Bool =
  #| (gh, vh, ph, mode, first, count, ic) => {
  #|   const reg = globalThis.__jv3_gl;
  #|   const gl = reg && reg.ctxs.get(gh);
  #|   const vao = reg && reg.objs.get(vh);
  #|   const prog = reg && reg.objs.get(ph);
  #|   if (!gl || !vao || !prog) return false;
  #|   gl.useProgram(prog);
  #|   gl.bindVertexArray(vao);
  #|   gl.drawArraysInstanced(mode, first, count, ic);
  #|   gl.bindVertexArray(null);
  #|   return true;
  #| }

///|
extern "js" fn js_gl_draw_elements_instanced(
  gh : Int,
  vh : Int,
  ph : Int,
  mode : Int,
  count : Int,
  idx_type : Int,
  offset : Int,
  ic : Int,
) -> Bool =
  #| (gh, vh, ph, mode, count, idx_type, offset, ic) => {
  #|   const reg = globalThis.__jv3_gl;
  #|   const gl = reg && reg.ctxs.get(gh);
  #|   const vao = reg && reg.objs.get(vh);
  #|   const prog = reg && reg.objs.get(ph);
  #|   if (!gl || !vao || !prog) return false;
  #|   gl.useProgram(prog);
  #|   gl.bindVertexArray(vao);
  #|   gl.drawElementsInstanced(mode, count, idx_type, offset, ic);
  #|   gl.bindVertexArray(null);
  #|   return true;
  #| }

///|
extern "js" fn js_gl_attach_and_check(
  gh : Int,
  fh : Int,
  oh : Int,
  op : Int,
) -> Int =
  #| (gh, fh, oh, op) => {
  #|   const reg = globalThis.__jv3_gl;
  #|   const gl = reg && reg.ctxs.get(gh);
  #|   const fbo = reg && reg.objs.get(fh);
  #|   if (!gl || !fbo) return 0;
  #|   gl.bindFramebuffer(gl.FRAMEBUFFER, fbo);
  #|   if (op === 0) { const tex = reg.objs.get(oh); if (!tex) return 0; gl.framebufferTexture2D(gl.FRAMEBUFFER, gl.COLOR_ATTACHMENT0, gl.TEXTURE_2D, tex, 0); return 1; }
  #|   if (op === 1) { const rbo = reg.objs.get(oh); if (!rbo) return 0; gl.framebufferRenderbuffer(gl.FRAMEBUFFER, gl.DEPTH_STENCIL_ATTACHMENT, gl.RENDERBUFFER, rbo); return 1; }
  #|   return gl.checkFramebufferStatus(gl.FRAMEBUFFER);
  #| }

///|
extern "js" fn js_gl_blit_depth(
  gh : Int,
  src_fh : Int,
  dst_fh : Int,
  w : Int,
  h : Int,
  mask : Int,
  filter : Int,
) -> Bool =
  #| (gh, src_fh, dst_fh, w, h, mask, filter) => {
  #|   const reg = globalThis.__jv3_gl;
  #|   const gl = reg && reg.ctxs.get(gh);
  #|   const src = reg && reg.objs.get(src_fh);
  #|   if (!gl || !src) return false;
  #|   const dst = dst_fh > 0 ? reg.objs.get(dst_fh) : null;
  #|   gl.bindFramebuffer(gl.READ_FRAMEBUFFER, src);
  #|   gl.bindFramebuffer(gl.DRAW_FRAMEBUFFER, dst || null);
  #|   gl.blitFramebuffer(0, 0, w, h, 0, 0, w, h, mask, filter);
  #|   return gl.getError() === gl.NO_ERROR;
  #| }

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
  if self.canvas_handle > 0 {
    js_gl_detach_context_listeners(self.canvas_handle)
    js_gl_release_canvas(self.canvas_handle)
  }
  if self.gl_handle > 0 {
    js_gl_purge_context_objs(self.gl_handle, true)
  }
  self.disposed = true
  self.bootstrapped = false
  self.lost = true
  self.canvas_handle = 0
  self.gl_handle = 0
}

///|
pub fn BrowserWebGL2Port::on_context_lost(self : BrowserWebGL2Port) -> Unit {
  self.lost = true
  if self.gl_handle > 0 {
    js_gl_purge_context_objs(self.gl_handle, false)
  }
}

///|
pub fn BrowserWebGL2Port::on_context_restored(self : BrowserWebGL2Port) -> Int {
  if self.gl_handle > 0 {
    js_gl_purge_context_objs(self.gl_handle, false)
  }
  self.lost = false
  self.ctx_gen = self.ctx_gen + 1
  self.ctx_gen
}

///|
pub fn BrowserWebGL2Port::attach_context_listeners(
  self : BrowserWebGL2Port,
  on_lost : () -> Unit,
  on_restored : (Int) -> Unit,
) -> Bool {
  if self.disposed || self.canvas_handle <= 0 {
    return false
  }
  js_gl_attach_context_listeners(
    self.canvas_handle,
    fn() {
      self.on_context_lost()
      on_lost()
    },
    fn() {
      let gen = self.on_context_restored()
      on_restored(gen)
    },
  )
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
  self : BrowserWebGL2Port,
) -> Int {
  if self.gl_handle > 0 {
    js_gl_registry_obj_count(self.gl_handle)
  } else {
    0
  }
}

///|
pub fn BrowserWebGL2Port::registry_counts(
  _self : BrowserWebGL2Port,
) -> RegistryCounts {
  {
    canvases: js_gl_registry_count_kind(0),
    contexts: js_gl_registry_count_kind(1),
    objects: js_gl_registry_count_kind(2),
    program_uniform_sets: js_gl_registry_count_kind(3),
    context_listeners: js_gl_registry_count_kind(4),
  }
}

///|
fn BrowserWebGL2Port::check_live(self : BrowserWebGL2Port) -> Result[Unit, GlError] {
  if self.disposed || self.lost || self.arena.is_disposed() {
    return Err(GlError::ContextLost)
  }
  if !self.bootstrapped {
    return Err(GlError::CapabilityDenied("NotBootstrapped"))
  }
  if self.gl_handle <= 0 || js_gl_is_lost(self.gl_handle) {
    return Err(GlError::ContextLost)
  }
  Ok(())
}

///|
fn BrowserWebGL2Port::check_handle(
  self : BrowserWebGL2Port,
  h : GpuHandle,
  kind : HandleKind,
) -> Result[Unit, GlError] {
  match self.check_live() {
    Err(e) => return Err(e)
    Ok(_) => ()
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
  Ok(())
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
pub impl WebGL2Port for BrowserWebGL2Port with open_context(self, profile) {
  if self.disposed || self.lost || self.arena.is_disposed() {
    return Err(ContextError::ContextLost)
  }
  if !profile.require_webgl2 || !js_gl_has_webgl2() {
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
  let gh = js_gl_open_context(self.canvas_handle, profile.stencil)
  if gh <= 0 {
    return Err(ContextError::WebGL2Unavailable)
  }
  self.gl_handle = gh
  Ok(self.ctx_id)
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
  self.lost || self.disposed || (self.gl_handle > 0 && js_gl_is_lost(self.gl_handle))
}

///|
pub impl WebGL2Port for BrowserWebGL2Port with has_float_color_buffer(self) {
  self.gl_handle > 0 && js_gl_has_float_rt(self.gl_handle)
}

///|
pub impl WebGL2Port for BrowserWebGL2Port with create_buffer(self) {
  match self.check_live() {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let id = js_gl_create_obj(self.gl_handle, 0, 0, 0, 0)
  if id <= 0 {
    Err(GlError::AllocFailed("createBuffer failed"))
  } else {
    Ok(self.wrap_handle(id, HandleKind::Buffer))
  }
}

///|
pub impl WebGL2Port for BrowserWebGL2Port with delete_buffer(self, h) {
  match self.check_handle(h, HandleKind::Buffer) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  js_gl_delete_obj(self.gl_handle, 0, h.slot)
  Ok(())
}

///|
pub impl WebGL2Port for BrowserWebGL2Port with create_vao(self) {
  match self.check_live() {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let id = js_gl_create_obj(self.gl_handle, 1, 0, 0, 0)
  if id <= 0 {
    Err(GlError::AllocFailed("createVertexArray failed"))
  } else {
    Ok(self.wrap_handle(id, HandleKind::Vao))
  }
}

///|
pub impl WebGL2Port for BrowserWebGL2Port with delete_vao(self, h) {
  match self.check_handle(h, HandleKind::Vao) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  js_gl_delete_obj(self.gl_handle, 1, h.slot)
  Ok(())
}

///|
pub impl WebGL2Port for BrowserWebGL2Port with create_program(
  self,
  vs,
  fs,
  _uniforms,
) {
  match self.check_live() {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let id = js_gl_link_program(self.gl_handle, vs, fs)
  if id <= 0 {
    Err(GlError::ProgramLinkFailed("WebGL2 shader compile/link failed"))
  } else {
    Ok(self.wrap_handle(id, HandleKind::Program))
  }
}

///|
pub impl WebGL2Port for BrowserWebGL2Port with delete_program(self, h) {
  match self.check_handle(h, HandleKind::Program) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  js_gl_delete_obj(self.gl_handle, 5, h.slot)
  Ok(())
}

///|
pub impl WebGL2Port for BrowserWebGL2Port with create_texture(self, fmt, w, h) {
  match self.check_live() {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let id = js_gl_create_obj(self.gl_handle, 2, fmt, w, h)
  if id <= 0 {
    Err(GlError::AllocFailed("createTexture failed"))
  } else {
    Ok(self.wrap_handle(id, HandleKind::Texture))
  }
}

///|
pub impl WebGL2Port for BrowserWebGL2Port with delete_texture(self, h) {
  match self.check_handle(h, HandleKind::Texture) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  js_gl_delete_obj(self.gl_handle, 2, h.slot)
  Ok(())
}

///|
pub impl WebGL2Port for BrowserWebGL2Port with create_renderbuffer(
  self,
  fmt,
  w,
  h,
) {
  match self.check_live() {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let id = js_gl_create_obj(self.gl_handle, 3, fmt, w, h)
  if id <= 0 {
    Err(GlError::AllocFailed("createRenderbuffer failed"))
  } else {
    Ok(self.wrap_handle(id, HandleKind::Renderbuffer))
  }
}

///|
pub impl WebGL2Port for BrowserWebGL2Port with delete_renderbuffer(self, h) {
  match self.check_handle(h, HandleKind::Renderbuffer) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  js_gl_delete_obj(self.gl_handle, 3, h.slot)
  Ok(())
}

///|
pub impl WebGL2Port for BrowserWebGL2Port with create_framebuffer(self) {
  match self.check_live() {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let id = js_gl_create_obj(self.gl_handle, 4, 0, 0, 0)
  if id <= 0 {
    Err(GlError::AllocFailed("createFramebuffer failed"))
  } else {
    Ok(self.wrap_handle(id, HandleKind::Framebuffer))
  }
}

///|
pub impl WebGL2Port for BrowserWebGL2Port with delete_framebuffer(self, h) {
  match self.check_handle(h, HandleKind::Framebuffer) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  js_gl_delete_obj(self.gl_handle, 4, h.slot)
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
  match self.check_handle(prog, HandleKind::Program) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let id = js_gl_get_uniform_loc(self.gl_handle, prog.slot, name)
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
  match check_byte_range(src.length(), src_off, byte_len, "buffer_data_src") {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match self.check_handle(buf, HandleKind::Buffer) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  if js_gl_buffer_data(
      self.gl_handle,
      buf.slot,
      target,
      src,
      src_off,
      byte_len,
      usage,
    ) {
    Ok(())
  } else {
    Err(GlError::ContextLost)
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
  match check_byte_range(src.length(), src_off, byte_len, "buffer_sub_src") {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match self.check_handle(buf, HandleKind::Buffer) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  if js_gl_buffer_sub_data(
      self.gl_handle,
      buf.slot,
      target,
      dst_off,
      src,
      src_off,
      byte_len,
    ) {
    Ok(())
  } else {
    Err(GlError::ContextLost)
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
  match self.check_handle(vao, HandleKind::Vao) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match self.check_handle(vbo, HandleKind::Buffer) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  if js_gl_bind_packed_uvec2(
      self.gl_handle,
      vao.slot,
      vbo.slot,
      location,
      stride,
      offset,
    ) {
    Ok(())
  } else {
    Err(GlError::ContextLost)
  }
}

///|
extern "js" fn js_gl_bind_glb_vao(
  gh : Int,
  vh : Int,
  vbo_h : Int,
  ibo_h : Int,
  stride : Int,
) -> Bool =
  #| (gh, vh, vboH, iboH, stride) => {
  #|   const reg = globalThis.__jv3_gl;
  #|   const gl = reg && reg.ctxs.get(gh);
  #|   const vao = reg && reg.objs.get(vh);
  #|   const vbo = reg && reg.objs.get(vboH);
  #|   const ibo = reg && reg.objs.get(iboH);
  #|   if (!gl || !vao || !vbo || !ibo) return false;
  #|   gl.bindVertexArray(vao);
  #|   gl.bindBuffer(gl.ARRAY_BUFFER, vbo);
  #|   gl.enableVertexAttribArray(0);
  #|   gl.vertexAttribPointer(0, 3, gl.FLOAT, false, stride, 0);
  #|   gl.enableVertexAttribArray(1);
  #|   gl.vertexAttribPointer(1, 3, gl.FLOAT, false, stride, 12);
  #|   gl.enableVertexAttribArray(2);
  #|   gl.vertexAttribPointer(2, 3, gl.FLOAT, false, stride, 24);
  #|   gl.bindBuffer(gl.ELEMENT_ARRAY_BUFFER, ibo);
  #|   gl.bindVertexArray(null);
  #|   return true;
  #| }

///|
extern "js" fn js_gl_upload_rgba8_tex(
  gh : Int,
  th : Int,
  w : Int,
  h : Int,
  src : FixedArray[Byte],
  src_off : Int,
) -> Bool =
  #| (gh, th, w, h, src, srcOff) => {
  #|   const reg = globalThis.__jv3_gl;
  #|   const gl = reg && reg.ctxs.get(gh);
  #|   const tex = reg && reg.objs.get(th);
  #|   if (!gl || !tex) return false;
  #|   gl.bindTexture(gl.TEXTURE_2D, tex);
  #|   gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, gl.NEAREST);
  #|   gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MAG_FILTER, gl.NEAREST);
  #|   gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE);
  #|   gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE);
  #|   gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA8, w, h, 0, gl.RGBA, gl.UNSIGNED_BYTE, src, srcOff);
  #|   return true;
  #| }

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
  match self.check_handle(vao, HandleKind::Vao) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match self.check_handle(vbo, HandleKind::Buffer) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match self.check_handle(ibo, HandleKind::Buffer) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  if js_gl_bind_glb_vao(self.gl_handle, vao.slot, vbo.slot, ibo.slot, stride) {
    Ok(())
  } else {
    Err(GlError::ContextLost)
  }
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
  match check_byte_range(src.length(), src_off, byte_len, "rgba8_tex_src") {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match self.check_handle(tex, HandleKind::Texture) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  if js_gl_upload_rgba8_tex(self.gl_handle, tex.slot, w, h, src, src_off) {
    Ok(())
  } else {
    Err(GlError::ContextLost)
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
  match self.check_handle(vao, HandleKind::Vao) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match self.check_handle(prog, HandleKind::Program) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  if js_gl_draw_arrays_instanced(
      self.gl_handle,
      vao.slot,
      prog.slot,
      mode,
      first,
      count,
      ic,
    ) {
    self.stats.draw_calls = self.stats.draw_calls + 1
    self.stats.instanced_draws = self.stats.instanced_draws + 1
    self.stats.total_instances = self.stats.total_instances + ic
    Ok(())
  } else {
    Err(GlError::ContextLost)
  }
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
  match self.check_handle(vao, HandleKind::Vao) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match self.check_handle(prog, HandleKind::Program) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  if js_gl_draw_elements_instanced(
      self.gl_handle,
      vao.slot,
      prog.slot,
      mode,
      count,
      idx_type,
      offset,
      ic,
    ) {
    self.stats.draw_calls = self.stats.draw_calls + 1
    self.stats.instanced_draws = self.stats.instanced_draws + 1
    self.stats.total_instances = self.stats.total_instances + ic
    Ok(())
  } else {
    Err(GlError::ContextLost)
  }
}

///|
pub impl WebGL2Port for BrowserWebGL2Port with attach_depth_stencil(
  self,
  fbo,
  rbo,
) {
  match self.check_handle(fbo, HandleKind::Framebuffer) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match self.check_handle(rbo, HandleKind::Renderbuffer) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  if js_gl_attach_and_check(self.gl_handle, fbo.slot, rbo.slot, 1) > 0 {
    Ok(())
  } else {
    Err(GlError::ContextLost)
  }
}

///|
pub impl WebGL2Port for BrowserWebGL2Port with attach_color_texture(
  self,
  fbo,
  tex,
  _float_fmt,
) {
  match self.check_handle(fbo, HandleKind::Framebuffer) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match self.check_handle(tex, HandleKind::Texture) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  if js_gl_attach_and_check(self.gl_handle, fbo.slot, tex.slot, 0) > 0 {
    Ok(())
  } else {
    Err(GlError::ContextLost)
  }
}

///|
pub impl WebGL2Port for BrowserWebGL2Port with check_framebuffer_complete(
  self,
  fbo,
) {
  match self.check_handle(fbo, HandleKind::Framebuffer) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let st = js_gl_attach_and_check(self.gl_handle, fbo.slot, 0, 2)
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
  match self.check_handle(src, HandleKind::Framebuffer) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let dst_slot = match dst {
    Some(dh) =>
      match self.check_handle(dh, HandleKind::Framebuffer) {
        Err(e) => return Err(e)
        Ok(_) => dh.slot
      }
    None => 0
  }
  if js_gl_blit_depth(self.gl_handle, src.slot, dst_slot, w, h, mask, filter) {
    Ok(())
  } else {
    Err(GlError::InvalidBlitSource("gl.blitFramebuffer reported GL error"))
  }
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
extern "js" fn js_gl_register_canvas_by_id(id : String) -> Int =
  #| (id) => {
  #|   if (typeof document === "undefined") return 0;
  #|   const c = document.getElementById(id);
  #|   if (!c) return 0;
  #|   const reg = globalThis.__jv3_gl || (globalThis.__jv3_gl = { next: 1, ctxs: new Map(), objs: new Map(), canvases: new Map(), ctxObjs: new Map(), progUniforms: new Map(), ctxListeners: new Map() });
  #|   const ch = reg.next++;
  #|   reg.canvases.set(ch, c);
  #|   return ch;
  #| }

///|
extern "js" fn js_gl_viewport(gh : Int, x : Int, y : Int, w : Int, h : Int) -> Unit =
  #| (gh, x, y, w, h) => {
  #|   const reg = globalThis.__jv3_gl;
  #|   const gl = reg && reg.ctxs.get(gh);
  #|   if (gl) gl.viewport(x, y, w, h);
  #| }

///|
extern "js" fn js_gl_begin_scene(gh : Int, r : Double, g : Double, b : Double) -> Unit =
  #| (gh, r, g, b) => {
  #|   const reg = globalThis.__jv3_gl;
  #|   const gl = reg && reg.ctxs.get(gh);
  #|   if (!gl) return;
  #|   gl.bindFramebuffer(gl.FRAMEBUFFER, null);
  #|   gl.enable(gl.DEPTH_TEST);
  #|   gl.depthFunc(gl.LEQUAL);
  #|   gl.enable(gl.CULL_FACE);
  #|   gl.cullFace(gl.BACK);
  #|   gl.clearColor(r, g, b, 1.0);
  #|   gl.clear(gl.COLOR_BUFFER_BIT | gl.DEPTH_BUFFER_BIT);
  #| }

///|
extern "js" fn js_gl_depth_cull(gh : Int, depth_write : Bool, cull_face : Bool) -> Unit =
  #| (gh, dw, cf) => {
  #|   const reg = globalThis.__jv3_gl;
  #|   const gl = reg && reg.ctxs.get(gh);
  #|   if (!gl) return;
  #|   gl.depthMask(!!dw);
  #|   if (cf) gl.enable(gl.CULL_FACE); else gl.disable(gl.CULL_FACE);
  #| }

///|
extern "js" fn js_gl_use_prog(gh : Int, ph : Int) -> Unit =
  #| (gh, ph) => {
  #|   const reg = globalThis.__jv3_gl;
  #|   const gl = reg && reg.ctxs.get(gh);
  #|   const p = reg && reg.objs.get(ph);
  #|   if (gl && p) gl.useProgram(p);
  #| }

///|
extern "js" fn js_gl_u1f(gh : Int, lh : Int, x : Double) -> Unit =
  #| (gh, lh, x) => {
  #|   const reg = globalThis.__jv3_gl;
  #|   const gl = reg && reg.ctxs.get(gh);
  #|   const loc = reg && reg.objs.get(lh);
  #|   if (gl && loc) gl.uniform1f(loc, x);
  #| }

///|
extern "js" fn js_gl_u2f(gh : Int, lh : Int, x : Double, y : Double) -> Unit =
  #| (gh, lh, x, y) => {
  #|   const reg = globalThis.__jv3_gl;
  #|   const gl = reg && reg.ctxs.get(gh);
  #|   const loc = reg && reg.objs.get(lh);
  #|   if (gl && loc) gl.uniform2f(loc, x, y);
  #| }

///|
extern "js" fn js_gl_u3f(gh : Int, lh : Int, x : Double, y : Double, z : Double) -> Unit =
  #| (gh, lh, x, y, z) => {
  #|   const reg = globalThis.__jv3_gl;
  #|   const gl = reg && reg.ctxs.get(gh);
  #|   const loc = reg && reg.objs.get(lh);
  #|   if (gl && loc) gl.uniform3f(loc, x, y, z);
  #| }

///|
extern "js" fn js_gl_umat4_arena(gh : Int, lh : Int, byte_off : Int) -> Unit =
  #| (gh, lh, off) => {
  #|   const reg = globalThis.__jv3_gl;
  #|   const gl = reg && reg.ctxs.get(gh);
  #|   const loc = reg && reg.objs.get(lh);
  #|   const slab = globalThis.__selune_v3_js_arena;
  #|   if (gl && loc && slab) gl.uniformMatrix4fv(loc, false, slab.f32, off >>> 2, 16);
  #| }

///|
extern "js" fn js_gl_draw_arrays_bound(gh : Int, vh : Int, mode : Int, first : Int, count : Int) -> Unit =
  #| (gh, vh, mode, first, count) => {
  #|   const reg = globalThis.__jv3_gl;
  #|   const gl = reg && reg.ctxs.get(gh);
  #|   const vao = reg && reg.objs.get(vh);
  #|   if (!gl || !vao) return;
  #|   gl.bindVertexArray(vao);
  #|   gl.drawArrays(mode, first, count);
  #|   gl.bindVertexArray(null);
  #| }

///|
pub fn BrowserWebGL2Port::register_canvas_by_id(
  _self : BrowserWebGL2Port,
  element_id : String,
) -> Int {
  js_gl_register_canvas_by_id(element_id)
}

///|
pub fn BrowserWebGL2Port::set_viewport(
  self : BrowserWebGL2Port,
  x : Int,
  y : Int,
  w : Int,
  h : Int,
) -> Unit {
  if self.gl_handle > 0 {
    js_gl_viewport(self.gl_handle, x, y, w, h)
  }
}

///|
pub fn BrowserWebGL2Port::begin_scene_pass(
  self : BrowserWebGL2Port,
  r : Double,
  g : Double,
  b : Double,
) -> Unit {
  if self.gl_handle > 0 {
    js_gl_begin_scene(self.gl_handle, r, g, b)
  }
}

///|
extern "js" fn js_gl_clear_depth(gh : Int) -> Unit =
  #| (gh) => {
  #|   const reg = globalThis.__jv3_gl;
  #|   const gl = reg && reg.ctxs.get(gh);
  #|   if (!gl) return;
  #|   gl.depthMask(true);
  #|   gl.clear(gl.DEPTH_BUFFER_BIT);
  #| }

///|
pub fn BrowserWebGL2Port::clear_depth(self : BrowserWebGL2Port) -> Unit {
  if self.gl_handle > 0 {
    js_gl_clear_depth(self.gl_handle)
  }
}

///|
pub fn BrowserWebGL2Port::set_depth_cull(
  self : BrowserWebGL2Port,
  depth_write : Bool,
  cull_face : Bool,
) -> Unit {
  if self.gl_handle > 0 {
    js_gl_depth_cull(self.gl_handle, depth_write, cull_face)
  }
}

///|
pub fn BrowserWebGL2Port::use_program(
  self : BrowserWebGL2Port,
  prog : GpuHandle,
) -> Unit {
  if self.gl_handle > 0 {
    js_gl_use_prog(self.gl_handle, prog.slot)
  }
}

///|
pub fn BrowserWebGL2Port::uniform_1f(
  self : BrowserWebGL2Port,
  loc : GpuHandle,
  x : Double,
) -> Unit {
  if self.gl_handle > 0 {
    js_gl_u1f(self.gl_handle, loc.slot, x)
  }
}

///|
pub fn BrowserWebGL2Port::uniform_2f(
  self : BrowserWebGL2Port,
  loc : GpuHandle,
  x : Double,
  y : Double,
) -> Unit {
  if self.gl_handle > 0 {
    js_gl_u2f(self.gl_handle, loc.slot, x, y)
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
  if self.gl_handle > 0 {
    js_gl_u3f(self.gl_handle, loc.slot, x, y, z)
  }
}

///|
pub fn BrowserWebGL2Port::uniform_mat4_from_arena(
  self : BrowserWebGL2Port,
  loc : GpuHandle,
  byte_offset : Int,
) -> Unit {
  if self.gl_handle > 0 {
    js_gl_umat4_arena(self.gl_handle, loc.slot, byte_offset)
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
  if self.gl_handle > 0 {
    js_gl_draw_arrays_bound(self.gl_handle, vao.slot, mode, first, count)
  }
}

///|
extern "js" fn js_gl_u4f(gh : Int, lh : Int, x : Double, y : Double, z : Double, w : Double) -> Unit =
  #| (gh, lh, x, y, z, w) => {
  #|   const reg = globalThis.__jv3_gl;
  #|   const gl = reg && reg.ctxs.get(gh);
  #|   const loc = reg && reg.objs.get(lh);
  #|   if (gl && loc) gl.uniform4f(loc, x, y, z, w);
  #| }

///|
extern "js" fn js_gl_bind_pos_norm_vao(gh : Int, vh : Int, bh : Int) -> Bool =
  #| (gh, vh, bh) => {
  #|   const reg = globalThis.__jv3_gl;
  #|   const gl = reg && reg.ctxs.get(gh);
  #|   const vao = reg && reg.objs.get(vh);
  #|   const buf = reg && reg.objs.get(bh);
  #|   if (!gl || !vao || !buf) return false;
  #|   gl.bindVertexArray(vao);
  #|   gl.bindBuffer(gl.ARRAY_BUFFER, buf);
  #|   gl.enableVertexAttribArray(0);
  #|   gl.vertexAttribPointer(0, 3, gl.FLOAT, false, 24, 0);
  #|   gl.enableVertexAttribArray(1);
  #|   gl.vertexAttribPointer(1, 3, gl.FLOAT, false, 24, 12);
  #|   gl.bindVertexArray(null);
  #|   return true;
  #| }

///|
pub fn BrowserWebGL2Port::uniform_4f(
  self : BrowserWebGL2Port,
  loc : GpuHandle,
  x : Double,
  y : Double,
  z : Double,
  w : Double,
) -> Unit {
  if self.gl_handle > 0 {
    js_gl_u4f(self.gl_handle, loc.slot, x, y, z, w)
  }
}

///|
pub fn BrowserWebGL2Port::bind_pos_norm_vao(
  self : BrowserWebGL2Port,
  vao : GpuHandle,
  vbo : GpuHandle,
) -> Bool {
  if self.gl_handle > 0 {
    js_gl_bind_pos_norm_vao(self.gl_handle, vao.slot, vbo.slot)
  } else {
    false
  }
}

///|
extern "js" fn js_gl_bind_pos_uv_norm_vao(
  gh : Int,
  vh : Int,
  bh : Int,
) -> Bool =
  #| (gh, vh, bh) => {
  #|   const reg = globalThis.__jv3_gl;
  #|   const gl = reg && reg.ctxs.get(gh);
  #|   const vao = reg && reg.objs.get(vh);
  #|   const buf = reg && reg.objs.get(bh);
  #|   if (!gl || !vao || !buf) return false;
  #|   gl.bindVertexArray(vao);
  #|   gl.bindBuffer(gl.ARRAY_BUFFER, buf);
  #|   gl.enableVertexAttribArray(0);
  #|   gl.vertexAttribPointer(0, 3, gl.FLOAT, false, 32, 0);
  #|   gl.enableVertexAttribArray(1);
  #|   gl.vertexAttribPointer(1, 2, gl.FLOAT, false, 32, 12);
  #|   gl.enableVertexAttribArray(2);
  #|   gl.vertexAttribPointer(2, 3, gl.FLOAT, false, 32, 20);
  #|   gl.bindVertexArray(null);
  #|   return true;
  #| }

///|
pub fn BrowserWebGL2Port::bind_pos_uv_norm_vao(
  self : BrowserWebGL2Port,
  vao : GpuHandle,
  vbo : GpuHandle,
) -> Bool {
  if self.gl_handle > 0 {
    js_gl_bind_pos_uv_norm_vao(self.gl_handle, vao.slot, vbo.slot)
  } else {
    false
  }
}

///|
extern "js" fn js_gl_bind_tex_unit(gh : Int, unit : Int, th : Int) -> Unit =
  #| (gh, unit, th) => {
  #|   const reg = globalThis.__jv3_gl;
  #|   const gl = reg && reg.ctxs.get(gh);
  #|   const tex = reg && reg.objs.get(th);
  #|   if (!gl || !tex) return;
  #|   gl.activeTexture(gl.TEXTURE0 + unit);
  #|   gl.bindTexture(gl.TEXTURE_2D, tex);
  #| }

///|
extern "js" fn js_gl_unbind_tex_unit(gh : Int, unit : Int) -> Unit =
  #| (gh, unit) => {
  #|   const reg = globalThis.__jv3_gl;
  #|   const gl = reg && reg.ctxs.get(gh);
  #|   if (!gl) return;
  #|   gl.activeTexture(gl.TEXTURE0 + unit);
  #|   gl.bindTexture(gl.TEXTURE_2D, null);
  #| }

///|
extern "js" fn js_gl_has_bound_tex_2d(gh : Int, unit : Int) -> Bool =
  #| (gh, unit) => {
  #|   const reg = globalThis.__jv3_gl;
  #|   const gl = reg && reg.ctxs.get(gh);
  #|   if (!gl) return false;
  #|   gl.activeTexture(gl.TEXTURE0 + unit);
  #|   return gl.getParameter(gl.TEXTURE_BINDING_2D) !== null;
  #| }

///|
extern "js" fn js_gl_prog_has_active_uniform(
  gh : Int,
  ph : Int,
  name : String,
) -> Bool =
  #| (gh, ph, name) => {
  #|   const reg = globalThis.__jv3_gl;
  #|   const gl = reg && reg.ctxs.get(gh);
  #|   const p = reg && reg.objs.get(ph);
  #|   if (!gl || !p) return false;
  #|   return gl.getUniformLocation(p, name) !== null;
  #| }

///|
extern "js" fn js_gl_u1i(gh : Int, lh : Int, v : Int) -> Unit =
  #| (gh, lh, v) => {
  #|   const reg = globalThis.__jv3_gl;
  #|   const gl = reg && reg.ctxs.get(gh);
  #|   const loc = reg && reg.objs.get(lh);
  #|   if (gl && loc) gl.uniform1i(loc, v);
  #| }

///|
extern "js" fn js_gl_draw_elements_bound(
  gh : Int,
  vh : Int,
  mode : Int,
  count : Int,
  idx_type : Int,
  offset : Int,
) -> Unit =
  #| (gh, vh, mode, count, idxType, off) => {
  #|   const reg = globalThis.__jv3_gl;
  #|   const gl = reg && reg.ctxs.get(gh);
  #|   const vao = reg && reg.objs.get(vh);
  #|   if (!gl || !vao) return;
  #|   gl.bindVertexArray(vao);
  #|   gl.drawElements(mode, count, idxType, off);
  #|   gl.bindVertexArray(null);
  #| }

///|
extern "js" fn js_gl_set_blend(gh : Int, mode : Int) -> Unit =
  #| (gh, mode) => {
  #|   const reg = globalThis.__jv3_gl;
  #|   const gl = reg && reg.ctxs.get(gh);
  #|   if (!gl) return;
  #|   if (mode === 0) { gl.disable(gl.BLEND); }
  #|   else if (mode === 1) { gl.enable(gl.BLEND); gl.blendFunc(gl.SRC_ALPHA, gl.ONE_MINUS_SRC_ALPHA); }
  #|   else { gl.enable(gl.BLEND); gl.blendFunc(gl.SRC_ALPHA, gl.ONE); }
  #| }

///|
pub fn BrowserWebGL2Port::bind_texture_unit(
  self : BrowserWebGL2Port,
  unit : Int,
  tex : GpuHandle,
) -> Unit {
  if self.gl_handle > 0 && tex.ctx_gen == self.ctx_gen {
    js_gl_bind_tex_unit(self.gl_handle, unit, tex.slot)
  }
}

///|
pub fn BrowserWebGL2Port::unbind_texture_unit(
  self : BrowserWebGL2Port,
  unit : Int,
) -> Unit {
  if self.gl_handle > 0 {
    js_gl_unbind_tex_unit(self.gl_handle, unit)
  }
}

///|
pub fn BrowserWebGL2Port::has_bound_texture_2d(
  self : BrowserWebGL2Port,
  unit : Int,
) -> Bool {
  if self.gl_handle > 0 {
    js_gl_has_bound_tex_2d(self.gl_handle, unit)
  } else {
    false
  }
}

///|
pub fn BrowserWebGL2Port::program_has_active_uniform(
  self : BrowserWebGL2Port,
  prog : GpuHandle,
  name : String,
) -> Bool {
  if self.gl_handle > 0 && prog.ctx_gen == self.ctx_gen {
    js_gl_prog_has_active_uniform(self.gl_handle, prog.slot, name)
  } else {
    false
  }
}

///|
pub fn BrowserWebGL2Port::uniform_1i(
  self : BrowserWebGL2Port,
  loc : GpuHandle,
  v : Int,
) -> Unit {
  if self.gl_handle > 0 && loc.ctx_gen == self.ctx_gen {
    js_gl_u1i(self.gl_handle, loc.slot, v)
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
  if self.gl_handle > 0 && vao.ctx_gen == self.ctx_gen {
    js_gl_draw_elements_bound(
      self.gl_handle,
      vao.slot,
      mode,
      count,
      idx_type,
      offset,
    )
  }
}

///|
pub fn BrowserWebGL2Port::set_blend_mode(
  self : BrowserWebGL2Port,
  mode : Int,
) -> Unit {
  if self.gl_handle > 0 {
    js_gl_set_blend(self.gl_handle, mode)
  }
}

///|
extern "js" fn js_gl_renderer_info(gh : Int) -> String =
  #| (gh) => {
  #|   const reg = globalThis.__jv3_gl;
  #|   const gl = reg && reg.ctxs.get(gh);
  #|   if (!gl) return "unavailable";
  #|   try {
  #|     const ext = gl.getExtension("WEBGL_debug_renderer_info");
  #|     const r = ext ? gl.getParameter(ext.UNMASKED_RENDERER_WEBGL) : gl.getParameter(gl.RENDERER);
  #|     const v = ext ? gl.getParameter(ext.UNMASKED_VENDOR_WEBGL) : gl.getParameter(gl.VENDOR);
  #|     return `${r || "WebGL2"} (${v || "unknown"})`;
  #|   } catch (_) {
  #|     return "WebGL2";
  #|   }
  #| }

///|
extern "js" fn js_gl_last_error(gh : Int) -> Int =
  #| (gh) => {
  #|   const reg = globalThis.__jv3_gl;
  #|   const gl = reg && reg.ctxs.get(gh);
  #|   return gl ? (gl.getError() | 0) : 0;
  #| }

///|
pub fn BrowserWebGL2Port::renderer_info(self : BrowserWebGL2Port) -> String {
  if self.gl_handle > 0 {
    js_gl_renderer_info(self.gl_handle)
  } else {
    "headless"
  }
}

///|
pub fn BrowserWebGL2Port::last_gl_error(self : BrowserWebGL2Port) -> Int {
  if self.gl_handle > 0 {
    js_gl_last_error(self.gl_handle)
  } else {
    0
  }
}
