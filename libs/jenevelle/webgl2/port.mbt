///|
/// Pure-MoonBit WebGL2 port trait and target-agnostic runtime controllers
/// (`SWB3-011`..`SWB3-021`, `SWB3-076`).

///|
/// Host-agnostic WebGL2 capability trait implemented by `MockWebGL2` (native/js/wasm-gc)
/// and by the Wave-1b ABI v3 thin adapter.
pub(open) trait WebGL2Port {
  open_context(Self, ContextProfile) -> Result[Int, ContextError]
  context_id(Self) -> Int
  context_generation(Self) -> Int
  is_context_lost(Self) -> Bool
  has_float_color_buffer(Self) -> Bool
  create_buffer(Self) -> Result[GpuHandle, GlError]
  delete_buffer(Self, GpuHandle) -> Result[Unit, GlError]
  create_vao(Self) -> Result[GpuHandle, GlError]
  delete_vao(Self, GpuHandle) -> Result[Unit, GlError]
  create_program(Self, String, String, Array[String]) -> Result[
    GpuHandle,
    GlError,
  ]
  delete_program(Self, GpuHandle) -> Result[Unit, GlError]
  create_texture(Self, Int, Int, Int) -> Result[GpuHandle, GlError]
  delete_texture(Self, GpuHandle) -> Result[Unit, GlError]
  create_renderbuffer(Self, Int, Int, Int) -> Result[GpuHandle, GlError]
  delete_renderbuffer(Self, GpuHandle) -> Result[Unit, GlError]
  create_framebuffer(Self) -> Result[GpuHandle, GlError]
  delete_framebuffer(Self, GpuHandle) -> Result[Unit, GlError]
  get_uniform_location(Self, GpuHandle, String) -> Result[GpuHandle, GlError]
  buffer_data_bytes(Self, GpuHandle, Int, FixedArray[Byte], Int, Int, Int) -> Result[
    Unit,
    GlError,
  ]
  buffer_sub_data_bytes(Self, GpuHandle, Int, Int, FixedArray[Byte], Int, Int) -> Result[
    Unit,
    GlError,
  ]
  bind_packed_terrain_uvec2(Self, GpuHandle, GpuHandle, Int, Int, Int, Bool) -> Result[
    Unit,
    GlError,
  ]
  bind_interleaved_glb_vao(Self, GpuHandle, GpuHandle, GpuHandle, Int) -> Result[
    Unit,
    GlError,
  ]
  upload_rgba8_texture(Self, GpuHandle, Int, Int, FixedArray[Byte], Int, Int) -> Result[
    Unit,
    GlError,
  ]
  draw_arrays_instanced(Self, GpuHandle, GpuHandle, Int, Int, Int, Int) -> Result[
    Unit,
    GlError,
  ]
  draw_elements_instanced(Self, GpuHandle, GpuHandle, Int, Int, Int, Int, Int) -> Result[
    Unit,
    GlError,
  ]
  attach_depth_stencil(Self, GpuHandle, GpuHandle) -> Result[Unit, GlError]
  attach_color_texture(Self, GpuHandle, GpuHandle, Bool) -> Result[
    Unit,
    GlError,
  ]
  check_framebuffer_complete(Self, GpuHandle) -> Result[Unit, GlError]
  blit_depth(Self, GpuHandle, GpuHandle?, Int, Int, Int, Int) -> Result[
    Unit,
    GlError,
  ]
  alloc_stats(Self) -> AllocStats
  reset_frame_stats(Self) -> Unit
}

///|
/// Resolves every declared uniform name on `program` before any draw call (`SWB3-076`).
/// Returns `Err(GlError::UnknownUniform(name))` on the first missing or doubled-prefix uniform.
pub fn[P : WebGL2Port] resolve_declared_uniforms(
  port : P,
  program : GpuHandle,
  names : Array[String],
) -> Result[Map[String, GpuHandle], GlError] {
  let out : Map[String, GpuHandle] = Map([])
  for name in names {
    match port.get_uniform_location(program, name) {
      Ok(loc) => out[name] = loc
      Err(e) => return Err(e)
    }
  }
  Ok(out)
}

///|
/// Validates and binds packed v1 terrain `uvec2` integer attributes (`SWB3-013`).
/// Rejects normalized float bindings or strides != 8 bytes before reaching GL.
pub fn[P : WebGL2Port] bind_packed_v1_terrain(
  port : P,
  vao : GpuHandle,
  vbo : GpuHandle,
  location : Int,
) -> Result[Unit, GlError] {
  port.bind_packed_terrain_uvec2(
    vao,
    vbo,
    location,
    PACKED_VERTEX_STRIDE,
    0,
    true,
  )
}

///|
/// Live GPU resources + retained immutable source bytes for one packed subchunk (`SWB3-014`, `SWB3-019`).
pub(all) struct SubchunkGpuEntry {
  vao : GpuHandle
  vbo : GpuHandle
  vertex_count : Int
  byte_len : Int
  payload : FixedArray[Byte]
}

///|
/// Manages signed-coordinate packed subchunk GPU meshes with atomic replacement,
/// empty-payload cleanup (`SWB3-014`), and context-loss reconstruction (`SWB3-019`).
pub struct SubchunkGpuStore {
  entries : Map[SubchunkKey, SubchunkGpuEntry]
  mut active_ctx_gen : Int
}

///|
pub fn SubchunkGpuStore::new() -> SubchunkGpuStore {
  { entries: Map([]), active_ctx_gen: 0 }
}

///|
pub fn SubchunkGpuStore::resident_count(self : SubchunkGpuStore) -> Int {
  self.entries.length()
}

///|
pub fn SubchunkGpuStore::get(
  self : SubchunkGpuStore,
  key : SubchunkKey,
) -> SubchunkGpuEntry? {
  self.entries.get(key)
}

///|
/// Replaces or removes a packed subchunk for signed `key` (`SWB3-014`).
/// - Empty payload (`byte_len == 0`) deletes any prior VAO+VBO and removes `key`.
/// - Non-empty payload must be a multiple of `PACKED_VERTEX_STRIDE` (8 bytes);
///   uploads new VBO+VAO before deleting the superseded handles so failures never leak partial state.
pub fn[P : WebGL2Port] SubchunkGpuStore::replace_subchunk(
  self : SubchunkGpuStore,
  port : P,
  key : SubchunkKey,
  src : FixedArray[Byte],
  src_off : Int,
  byte_len : Int,
  attrib_loc : Int,
) -> Result[Unit, GlError] {
  match check_byte_range(src.length(), src_off, byte_len, "subchunk_src") {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  if byte_len == 0 {
    match self.entries.get(key) {
      Some(old) => {
        self.entries.remove(key)
        if !port.is_context_lost() && old.vao.ctx_gen == port.context_generation() {
          let _ = port.delete_vao(old.vao)
          let _ = port.delete_buffer(old.vbo)
        }
      }
      None => ()
    }
    return Ok(())
  }
  if byte_len % PACKED_VERTEX_STRIDE != 0 {
    return Err(
      GlError::BadPackedLayout(
        "packed subchunk byte_len \{byte_len} not multiple of 8",
      ),
    )
  }
  let vbo = match port.create_buffer() {
    Ok(h) => h
    Err(e) => return Err(e)
  }
  match
    port.buffer_data_bytes(
      vbo,
      GL_ARRAY_BUFFER,
      src,
      src_off,
      byte_len,
      GL_STATIC_DRAW,
    ) {
    Err(e) => {
      let _ = port.delete_buffer(vbo)
      return Err(e)
    }
    Ok(_) => ()
  }
  let vao = match port.create_vao() {
    Ok(h) => h
    Err(e) => {
      let _ = port.delete_buffer(vbo)
      return Err(e)
    }
  }
  match bind_packed_v1_terrain(port, vao, vbo, attrib_loc) {
    Err(e) => {
      let _ = port.delete_vao(vao)
      let _ = port.delete_buffer(vbo)
      return Err(e)
    }
    Ok(_) => ()
  }
  // Retain immutable copy for SWB3-019 context-loss reconstruction
  let retained = FixedArray::make(byte_len, b'\x00')
  for i = 0; i < byte_len; i = i + 1 {
    retained[i] = src[src_off + i]
  }
  let prior = self.entries.get(key)
  self.entries[key] = {
    vao,
    vbo,
    vertex_count: byte_len / PACKED_VERTEX_STRIDE,
    byte_len,
    payload: retained,
  }
  self.active_ctx_gen = port.context_generation()
  match prior {
    Some(old) =>
      if !port.is_context_lost() && old.vao.ctx_gen == port.context_generation() {
        let _ = port.delete_vao(old.vao)
        let _ = port.delete_buffer(old.vbo)
      }
    None => ()
  }
  Ok(())
}

///|
/// Evicts all subchunks belonging to chunk `(cx, cz)` (`sy` in `0..2`), releasing their GPU handles.
pub fn[P : WebGL2Port] SubchunkGpuStore::evict_chunk(
  self : SubchunkGpuStore,
  port : P,
  cx : Int,
  cz : Int,
) -> Int {
  let mut evicted = 0
  for sy = 0; sy < 3; sy = sy + 1 {
    let key : SubchunkKey = { cx, sy, cz }
    match self.entries.get(key) {
      Some(old) => {
        self.entries.remove(key)
        if !port.is_context_lost() && old.vao.ctx_gen == port.context_generation() {
          let _ = port.delete_vao(old.vao)
          let _ = port.delete_buffer(old.vbo)
        }
        evicted = evicted + 1
      }
      None => ()
    }
  }
  evicted
}

///|
/// Evicts all resident subchunks, releasing their GPU handles.
pub fn[P : WebGL2Port] SubchunkGpuStore::clear_all(
  self : SubchunkGpuStore,
  port : P,
) -> Int {
  let mut evicted = 0
  if !port.is_context_lost() {
    let gen = port.context_generation()
    self.entries.each(fn(_k, old) {
      if old.vao.ctx_gen == gen {
        let _ = port.delete_vao(old.vao)
        let _ = port.delete_buffer(old.vbo)
      }
      evicted = evicted + 1
    })
  } else {
    evicted = self.entries.length()
  }
  self.entries.clear()
  evicted
}

///|
/// Rebuilds all currently retained subchunk meshes under a restored context generation (`SWB3-019`).
/// Old handles are discarded without touching the new generation; returns rebuilt count.
pub fn[P : WebGL2Port] SubchunkGpuStore::restore_all(
  self : SubchunkGpuStore,
  port : P,
  attrib_loc : Int,
) -> Result[Int, GlError] {
  let keys : Array[SubchunkKey] = []
  for k, _ in self.entries {
    keys.push(k)
  }
  let mut rebuilt = 0
  for key in keys {
    match self.entries.get(key) {
      Some(entry) => {
        let vbo = match port.create_buffer() {
          Ok(h) => h
          Err(e) => return Err(e)
        }
        match
          port.buffer_data_bytes(
            vbo,
            GL_ARRAY_BUFFER,
            entry.payload,
            0,
            entry.byte_len,
            GL_STATIC_DRAW,
          ) {
          Err(e) => {
            let _ = port.delete_buffer(vbo)
            return Err(e)
          }
          Ok(_) => ()
        }
        let vao = match port.create_vao() {
          Ok(h) => h
          Err(e) => {
            let _ = port.delete_buffer(vbo)
            return Err(e)
          }
        }
        match bind_packed_v1_terrain(port, vao, vbo, attrib_loc) {
          Err(e) => {
            let _ = port.delete_vao(vao)
            let _ = port.delete_buffer(vbo)
            return Err(e)
          }
          Ok(_) => ()
        }
        self.entries[key] = {
          vao,
          vbo,
          vertex_count: entry.vertex_count,
          byte_len: entry.byte_len,
          payload: entry.payload,
        }
        rebuilt = rebuilt + 1
      }
      None => ()
    }
  }
  self.active_ctx_gen = port.context_generation()
  Ok(rebuilt)
}

///|
/// Manages the DEPTH24_STENCIL8 + float RT bloom pipeline and clean additive fallback (`SWB3-016`, `SWB3-017`).
pub struct BloomPipeline {
  mut mode : BloomMode
  mut scene_fbo : GpuHandle?
  mut color_tex : GpuHandle?
  mut depth_rbo : GpuHandle?
  mut width : Int
  mut height : Int
  mut additive_glow_enabled : Bool
  mut lazy_pending : Bool
}

///|
pub fn BloomPipeline::new() -> BloomPipeline {
  {
    mode: BloomMode::AdditiveFallback,
    scene_fbo: None,
    color_tex: None,
    depth_rbo: None,
    width: 0,
    height: 0,
    additive_glow_enabled: true,
    lazy_pending: false,
  }
}

///|
/// Records viewport dimensions for lazy allocation without allocating GPU FBO/tex/RBO yet (`SWB3-017`).
pub fn BloomPipeline::prepare_lazy(
  self : BloomPipeline,
  width : Int,
  height : Int,
) -> Unit {
  self.width = width
  self.height = height
  self.lazy_pending = true
}

///|
pub fn BloomPipeline::is_allocated(self : BloomPipeline) -> Bool {
  self.scene_fbo is Some(_)
}

///|
/// Lazily allocates bloom GPU targets only when bloom actually runs; returns active `BloomMode`.
pub fn[P : WebGL2Port] BloomPipeline::ensure_allocated(
  self : BloomPipeline,
  port : P,
) -> BloomMode {
  if self.scene_fbo is Some(_) && !self.lazy_pending {
    return self.mode
  }
  self.lazy_pending = false
  self.configure(port, self.width, self.height)
}

///|
pub fn BloomPipeline::mode(self : BloomPipeline) -> BloomMode {
  self.mode
}

///|
pub fn BloomPipeline::is_additive_glow_enabled(self : BloomPipeline) -> Bool {
  self.additive_glow_enabled
}

///|
pub fn BloomPipeline::scene_fbo(self : BloomPipeline) -> GpuHandle? {
  self.scene_fbo
}

///|
pub fn[P : WebGL2Port] BloomPipeline::release(
  self : BloomPipeline,
  port : P,
) -> Unit {
  if !port.is_context_lost() {
    match self.scene_fbo {
      Some(h) =>
        if h.ctx_gen == port.context_generation() {
          let _ = port.delete_framebuffer(h)
        }
      None => ()
    }
    match self.color_tex {
      Some(h) =>
        if h.ctx_gen == port.context_generation() {
          let _ = port.delete_texture(h)
        }
      None => ()
    }
    match self.depth_rbo {
      Some(h) =>
        if h.ctx_gen == port.context_generation() {
          let _ = port.delete_renderbuffer(h)
        }
      None => ()
    }
  }
  self.scene_fbo = None
  self.color_tex = None
  self.depth_rbo = None
  self.mode = BloomMode::AdditiveFallback
  self.additive_glow_enabled = true
}

///|
/// Configures bloom for `(width, height)`. On float-target denial, allocation failure,
/// or incomplete framebuffer, releases all partial resources and enters `AdditiveFallback`
/// with `additive_glow_enabled = true` (`SWB3-017`).
pub fn[P : WebGL2Port] BloomPipeline::configure(
  self : BloomPipeline,
  port : P,
  width : Int,
  height : Int,
) -> BloomMode {
  self.release(port)
  self.width = width
  self.height = height
  if width <= 0 || height <= 0 || !port.has_float_color_buffer() {
    self.mode = BloomMode::AdditiveFallback
    self.additive_glow_enabled = true
    return self.mode
  }
  let fbo = match port.create_framebuffer() {
    Ok(h) => h
    Err(_) => return self.mode
  }
  let tex = match port.create_texture(GL_RGBA16F, width, height) {
    Ok(h) => h
    Err(_) => {
      let _ = port.delete_framebuffer(fbo)
      return self.mode
    }
  }
  let rbo = match port.create_renderbuffer(GL_DEPTH24_STENCIL8, width, height) {
    Ok(h) => h
    Err(_) => {
      let _ = port.delete_texture(tex)
      let _ = port.delete_framebuffer(fbo)
      return self.mode
    }
  }
  let attach_ok = match port.attach_color_texture(fbo, tex, true) {
    Err(_) => false
    Ok(_) =>
      match port.attach_depth_stencil(fbo, rbo) {
        Err(_) => false
        Ok(_) =>
          match port.check_framebuffer_complete(fbo) {
            Ok(_) => true
            Err(_) => false
          }
      }
  }
  if !attach_ok {
    let _ = port.delete_renderbuffer(rbo)
    let _ = port.delete_texture(tex)
    let _ = port.delete_framebuffer(fbo)
    self.mode = BloomMode::AdditiveFallback
    self.additive_glow_enabled = true
    return self.mode
  }
  self.scene_fbo = Some(fbo)
  self.color_tex = Some(tex)
  self.depth_rbo = Some(rbo)
  self.mode = BloomMode::FloatRtBloom
  self.additive_glow_enabled = true
  self.mode
}

///|
/// Transfers depth from the bloom scene FBO to `dst_fbo` using `GL_DEPTH_BUFFER_BIT`
/// and `GL_NEAREST` (`SWB3-016`).
pub fn[P : WebGL2Port] BloomPipeline::transfer_depth(
  self : BloomPipeline,
  port : P,
  dst_fbo : GpuHandle?,
) -> Result[Unit, GlError] {
  match self.scene_fbo {
    Some(src) =>
      port.blit_depth(
        src,
        dst_fbo,
        self.width,
        self.height,
        GL_DEPTH_BUFFER_BIT,
        GL_NEAREST,
      )
    None =>
      Err(
        GlError::InvalidBlitSource(
          "bloom scene FBO absent (additive fallback active)",
        ),
      )
  }
}

///|
/// Fixed-capacity zero-allocation instanced batch submitter (`SWB3-015`, `SWB3-018`, `SWB3-020`).
/// Stores up to `max_batches` batches and `max_instances` total instances in pre-allocated arrays.
pub struct InstancedBatchSubmitter {
  max_batches : Int
  max_instances : Int
  bytes_per_instance : Int
  batch_keys : FixedArray[Int]
  batch_counts : FixedArray[Int]
  batch_starts : FixedArray[Int]
  instance_ids : FixedArray[Int]
  instance_batches : FixedArray[Int]
  scratch : FrameScratch
  mut batch_count : Int
  mut instance_count : Int
}

///|
pub fn InstancedBatchSubmitter::new(
  max_batches : Int,
  max_instances : Int,
  bytes_per_instance : Int,
) -> InstancedBatchSubmitter {
  let mb = if max_batches < 1 { 1 } else { max_batches }
  let mi = if max_instances < 1 { 1 } else { max_instances }
  let bpi = if bytes_per_instance < 4 { 4 } else { bytes_per_instance }
  {
    max_batches: mb,
    max_instances: mi,
    bytes_per_instance: bpi,
    batch_keys: FixedArray::make(mb, 0),
    batch_counts: FixedArray::make(mb, 0),
    batch_starts: FixedArray::make(mb, 0),
    instance_ids: FixedArray::make(mi, 0),
    instance_batches: FixedArray::make(mi, 0),
    scratch: FrameScratch::new(mi * bpi),
    batch_count: 0,
    instance_count: 0,
  }
}

///|
/// Resets active counts for a new frame with zero heap allocations.
pub fn InstancedBatchSubmitter::begin_frame(
  self : InstancedBatchSubmitter,
) -> Unit {
  self.batch_count = 0
  self.instance_count = 0
  self.scratch.reset()
}

///|
pub fn InstancedBatchSubmitter::active_batch_count(
  self : InstancedBatchSubmitter,
) -> Int {
  self.batch_count
}

///|
pub fn InstancedBatchSubmitter::active_instance_count(
  self : InstancedBatchSubmitter,
) -> Int {
  self.instance_count
}

///|
pub fn InstancedBatchSubmitter::batch_instance_count(
  self : InstancedBatchSubmitter,
  batch_idx : Int,
) -> Int {
  if batch_idx < 0 || batch_idx >= self.batch_count {
    return 0
  }
  self.batch_counts[batch_idx]
}

///|
/// Appends one instance to the batch identified by `key` with zero heap allocation.
pub fn InstancedBatchSubmitter::submit(
  self : InstancedBatchSubmitter,
  key : Int,
  instance_id : Int,
  payload : FixedArray[Byte],
  payload_off : Int,
) -> Result[Unit, GlError] {
  if self.instance_count >= self.max_instances {
    return Err(
      GlError::OutOfBounds(
        "instance capacity \{self.max_instances} exhausted",
      ),
    )
  }
  match
    check_byte_range(
      payload.length(),
      payload_off,
      self.bytes_per_instance,
      "instance_payload",
    ) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let mut found = -1
  for i = 0; i < self.batch_count; i = i + 1 {
    if self.batch_keys[i] == key {
      found = i
      break
    }
  }
  if found < 0 {
    if self.batch_count >= self.max_batches {
      return Err(
        GlError::OutOfBounds("batch capacity \{self.max_batches} exhausted"),
      )
    }
    found = self.batch_count
    self.batch_keys[found] = key
    self.batch_counts[found] = 0
    self.batch_count = self.batch_count + 1
  }
  match
    self.scratch.append_bytes(payload, payload_off, self.bytes_per_instance) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let idx = self.instance_count
  self.instance_ids[idx] = instance_id
  self.instance_batches[idx] = found
  self.batch_counts[found] = self.batch_counts[found] + 1
  self.instance_count = idx + 1
  Ok(())
}

///|
/// Uploads only active bytes (never trailing capacity) and issues exactly one
/// `draw_arrays_instanced` per populated batch (`SWB3-015`, `SWB3-018`).
pub fn[P : WebGL2Port] InstancedBatchSubmitter::flush(
  self : InstancedBatchSubmitter,
  port : P,
  instance_vbo : GpuHandle,
  vao : GpuHandle,
  program : GpuHandle,
  vertex_count : Int,
) -> Result[Int, GlError] {
  if self.instance_count == 0 {
    return Ok(0)
  }
  let active_bytes = self.instance_count * self.bytes_per_instance
  match
    port.buffer_sub_data_bytes(
      instance_vbo,
      GL_ARRAY_BUFFER,
      0,
      self.scratch.bytes,
      0,
      active_bytes,
    ) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let mut draws = 0
  for b = 0; b < self.batch_count; b = b + 1 {
    let count = self.batch_counts[b]
    if count > 0 {
      match
        port.draw_arrays_instanced(
          vao,
          program,
          GL_TRIANGLES,
          0,
          vertex_count,
          count,
        ) {
        Err(e) => return Err(e)
        Ok(_) => draws = draws + 1
      }
    }
  }
  Ok(draws)
}
