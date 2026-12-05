///|
/// Core types, constants, generation-tagged handles, bounded frame scratch,
/// and typed errors for the pure-MoonBit Jenevelle WebGL2 runtime
/// (`SWB3-011`..`SWB3-021`, `SWB3-076`, `SWB3-077`).

///|
pub const GL_ARRAY_BUFFER : Int = 0x8892

///|
pub const GL_ELEMENT_ARRAY_BUFFER : Int = 0x8893

///|
pub const GL_STATIC_DRAW : Int = 0x88E4

///|
pub const GL_DYNAMIC_DRAW : Int = 0x88E8

///|
pub const GL_STREAM_DRAW : Int = 0x88E0

///|
pub const GL_TRIANGLES : Int = 0x0004

///|
pub const GL_UNSIGNED_SHORT : Int = 0x1403

///|
pub const GL_UNSIGNED_INT : Int = 0x1405

///|
pub const GL_FLOAT : Int = 0x1406

///|
pub const GL_DEPTH24_STENCIL8 : Int = 0x88F0

///|
pub const GL_RGBA8 : Int = 0x8058

///|
pub const GL_RGBA16F : Int = 0x881A

///|
pub const GL_DEPTH_BUFFER_BIT : Int = 0x0100

///|
pub const GL_NEAREST : Int = 0x2600

///|
pub const GL_LINEAR : Int = 0x2601

///|
pub const GL_FRAMEBUFFER_COMPLETE : Int = 0x8CD5

///|
pub const GL_FRAMEBUFFER_INCOMPLETE_ATTACHMENT : Int = 0x8CD6

///|
/// Packed v1 terrain vertex byte stride (`SC3-B-004`, `SWB3-013`): two `u32` words = 8 bytes.
pub const PACKED_VERTEX_STRIDE : Int = 8

///|
/// Packed v1 terrain integer component count (`uvec2` = 2 unsigned 32-bit words).
pub const PACKED_VERTEX_WORDS : Int = 2

///|
/// Maximum active dynamic forward point lights (`SC3-B-007`, `SWB3-021`).
pub const MAX_DYNAMIC_POINT_LIGHTS : Int = 16

///|
/// Maximum live particles in the bounded VFX pool (`SC3-D-007`, `SWB3-020`).
pub const MAX_VFX_PARTICLES : Int = 512

///|
/// Pinned WebGL2 context acquisition profile (`SWB3-011`).
#derive(Eq, Debug)
pub(all) struct ContextProfile {
  alpha : Bool
  antialias : Bool
  depth : Bool
  stencil : Bool
  premultiplied_alpha : Bool
  preserve_drawing_buffer : Bool
  require_webgl2 : Bool
}

///|
/// Canonical SelûneCraft v3 WebGL2 context profile (`stencil = true`, `depth = true`, WebGL2 required).
pub fn ContextProfile::selunecraft_v3() -> ContextProfile {
  {
    alpha: false,
    antialias: false,
    depth: true,
    stencil: true,
    premultiplied_alpha: false,
    preserve_drawing_buffer: false,
    require_webgl2: true,
  }
}

///|
/// Typed errors returned when opening a WebGL2 context (`SWB3-011`).
#derive(Eq, Debug)
pub(all) enum ContextError {
  WebGL2Unavailable
  StencilUnavailable
  DepthUnavailable
  ContextLost
}

///|
/// Discriminator for generation-tagged WebGL2 resource handles (`SWB3-012`).
#derive(Eq, Debug)
pub(all) enum HandleKind {
  Buffer
  Vao
  Shader
  Program
  Texture
  Renderbuffer
  Framebuffer
  UniformLoc
}

///|
/// Generation-tagged WebGL2 resource handle (`SWB3-012`, `SWB3-019`, `SWB3-076`).
/// Carries owning context id, context generation, slot index, and slot generation
/// so recycled slots and post-context-loss handles are refused before reaching GL.
#derive(Eq, Debug)
pub(all) struct GpuHandle {
  ctx_id : Int
  ctx_gen : Int
  slot : Int
  slot_gen : Int
  kind : HandleKind
}

///|
/// Typed WebGL2 port and renderer errors (`SWB3-011`..`SWB3-021`, `SWB3-076`).
#derive(Eq, Debug)
pub(all) enum GlError {
  ContextLost
  StaleHandle(GpuHandle)
  WrongContext(Int, Int)
  WrongHandleKind
  CapabilityDenied(String)
  UnknownUniform(String)
  OutOfBounds(String)
  BadPackedLayout(String)
  IncompleteFramebuffer(Int)
  InvalidBlitSource(String)
  AllocFailed(String)
  ProgramLinkFailed(String)
  InvalidArg(String)
}

///|
/// Signed subchunk coordinate key (`SWB3-014`).
#derive(Eq, Hash, Debug)
pub(all) struct SubchunkKey {
  cx : Int
  sy : Int
  cz : Int
}

///|
/// Active bloom mode (`SWB3-016`, `SWB3-017`).
#derive(Eq, Debug)
pub(all) enum BloomMode {
  FloatRtBloom
  AdditiveFallback
}

///|
/// Canonical v3 scene pass order (`SWB3-021`).
#derive(Eq, Debug)
pub(all) enum ScenePass {
  Sky
  Opaque
  Glass
  Cutout
  Decals
  Viewmodel
  Moonglows
  ShrineBeacons
  AdditiveGlow
  BloomComposite
}

///|
/// Per-frame allocation and draw-call telemetry (`SWB3-015`, `SWB3-018`).
#derive(Eq, Debug)
pub(all) struct AllocStats {
  mut frame_allocs : Int
  mut arena_copies : Int
  mut subarray_views : Int
  mut draw_calls : Int
  mut instanced_draws : Int
  mut total_instances : Int
}

///|
pub fn AllocStats::new() -> AllocStats {
  {
    frame_allocs: 0,
    arena_copies: 0,
    subarray_views: 0,
    draw_calls: 0,
    instanced_draws: 0,
    total_instances: 0,
  }
}

///|
pub fn AllocStats::reset(self : AllocStats) -> Unit {
  self.frame_allocs = 0
  self.arena_copies = 0
  self.subarray_views = 0
  self.draw_calls = 0
  self.instanced_draws = 0
  self.total_instances = 0
}

///|
/// Pre-allocated bounded staging buffer for zero-allocation uploads (`SWB3-018`, `SWB3-020`).
pub struct FrameScratch {
  bytes : FixedArray[Byte]
  capacity : Int
  mut active_len : Int
}

///|
pub fn FrameScratch::new(capacity : Int) -> FrameScratch {
  let cap = if capacity < 0 { 0 } else { capacity }
  { bytes: FixedArray::make(cap, b'\x00'), capacity: cap, active_len: 0 }
}

///|
pub fn FrameScratch::reset(self : FrameScratch) -> Unit {
  self.active_len = 0
}

///|
pub fn FrameScratch::active_length(self : FrameScratch) -> Int {
  self.active_len
}

///|
pub fn FrameScratch::byte_capacity(self : FrameScratch) -> Int {
  self.capacity
}

///|
/// Validates `[offset, offset + len)` inside `[0, total]` without integer overflow.
pub fn check_byte_range(
  total : Int,
  offset : Int,
  len : Int,
  label : String,
) -> Result[Unit, GlError] {
  if offset < 0 || len < 0 || total < 0 {
    return Err(
      GlError::OutOfBounds("\{label}: negative offset=\{offset} len=\{len}"),
    )
  }
  let off64 = offset.to_int64()
  let len64 = len.to_int64()
  let tot64 = total.to_int64()
  if off64 > tot64 || off64 + len64 > tot64 {
    return Err(
      GlError::OutOfBounds(
        "\{label}: range [\{offset}, \{off64 + len64}) exceeds capacity \{total}",
      ),
    )
  }
  Ok(())
}

///|
/// Copies `len` bytes from `src[src_off .. src_off + len)` into `self` starting
/// at `self.active_len`, rejecting out-of-range writes atomically with zero partial mutation.
pub fn FrameScratch::append_bytes(
  self : FrameScratch,
  src : FixedArray[Byte],
  src_off : Int,
  len : Int,
) -> Result[Int, GlError] {
  match check_byte_range(src.length(), src_off, len, "scratch_src") {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match check_byte_range(self.capacity, self.active_len, len, "scratch_dst") {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let start = self.active_len
  for i = 0; i < len; i = i + 1 {
    self.bytes[start + i] = src[src_off + i]
  }
  self.active_len = start + len
  Ok(start)
}

///|
/// Writes a little-endian 32-bit float into `self` at `dst_off` with strict bounds check.
pub fn FrameScratch::write_f32_le(
  self : FrameScratch,
  dst_off : Int,
  val : Float,
) -> Result[Unit, GlError] {
  match check_byte_range(self.capacity, dst_off, 4, "scratch_f32") {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let bits = val.reinterpret_as_uint()
  self.bytes[dst_off] = (bits & 0xFFU).to_byte()
  self.bytes[dst_off + 1] = ((bits >> 8) & 0xFFU).to_byte()
  self.bytes[dst_off + 2] = ((bits >> 16) & 0xFFU).to_byte()
  self.bytes[dst_off + 3] = ((bits >> 24) & 0xFFU).to_byte()
  let end_off = dst_off + 4
  if end_off > self.active_len {
    self.active_len = end_off
  }
  Ok(())
}

///|
/// Writes a little-endian 32-bit unsigned integer into `self` at `dst_off` with strict bounds check.
pub fn FrameScratch::write_u32_le(
  self : FrameScratch,
  dst_off : Int,
  val : UInt,
) -> Result[Unit, GlError] {
  match check_byte_range(self.capacity, dst_off, 4, "scratch_u32") {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  self.bytes[dst_off] = (val & 0xFFU).to_byte()
  self.bytes[dst_off + 1] = ((val >> 8) & 0xFFU).to_byte()
  self.bytes[dst_off + 2] = ((val >> 16) & 0xFFU).to_byte()
  self.bytes[dst_off + 3] = ((val >> 24) & 0xFFU).to_byte()
  let end_off = dst_off + 4
  if end_off > self.active_len {
    self.active_len = end_off
  }
  Ok(())
}
