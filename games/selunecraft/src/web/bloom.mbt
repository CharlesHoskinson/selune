///|
/// Bloom capability detection, allocation-failure fallback, and additive glow
/// quad preservation (`SC3-B-008`, `SC3-B-012`).

///|
#derive(Eq, Debug)
pub(all) enum BloomMode {
  FullFloatBloom
  NoBloomFallback
}

///|
#derive(Eq, Debug)
pub(all) enum BloomAllocStatus {
  NotAttempted
  Allocated
  Failed
  SkippedUnsupported
}

///|
/// Returns whether hardware float render target bloom is supported.
pub fn bloom_supported(float_rt : Bool) -> Bool {
  float_rt
}

///|
/// Rec.709 relative luminance helper for comparing emissive vs terrain pixels.
pub fn emissive_luminance(r : Double, g : Double, b : Double) -> Double {
  0.2126 * r + 0.7152 * g + 0.0722 * b
}

///|
/// Tracks WebGL2 float render target support, bloom FBO allocation status,
/// fallback mode, and additive glow quad availability for twin companion orbs
/// (Citrine Solar Orb, Bluish-White Lunar Orb) and shrine emissives.
pub struct BloomState {
  float_rt_supported : Bool
  mut alloc_status : BloomAllocStatus
  mut mode : BloomMode
  mut bloom_pass_active : Bool
  mut additive_glow_quads_active : Bool
  mut companion_orb_glow_active : Bool
  mut shrine_emissive_glow_active : Bool
  mut renderer_running : Bool
  mut frames_drawn : Int32
  mut last_terrain_luma : Double
  mut last_emissive_luma : Double
}

///|
pub fn BloomState::new(float_rt : Bool) -> BloomState {
  let supported = bloom_supported(float_rt)
  {
    float_rt_supported: supported,
    alloc_status: if supported { NotAttempted } else { SkippedUnsupported },
    mode: NoBloomFallback,
    bloom_pass_active: false,
    additive_glow_quads_active: true,
    companion_orb_glow_active: true,
    shrine_emissive_glow_active: true,
    renderer_running: true,
    frames_drawn: 0,
    last_terrain_luma: 0.0,
    last_emissive_luma: 0.0,
  }
}

///|
/// Initialize the bloom framebuffer.
/// - When float render targets are unsupported, skips FBO allocation cleanly
///   and stays in `NoBloomFallback` with additive glow quads enabled.
/// - When float render targets are supported and `alloc_ok` is true, enables
///   `FullFloatBloom`.
/// - When `alloc_ok` is false, delegates to `on_alloc_failure()`.
pub fn BloomState::init_framebuffer(self : BloomState, alloc_ok : Bool) -> Bool {
  if !self.float_rt_supported {
    self.alloc_status = SkippedUnsupported
    self.mode = NoBloomFallback
    self.bloom_pass_active = false
    self.additive_glow_quads_active = true
    self.companion_orb_glow_active = true
    self.shrine_emissive_glow_active = true
    self.renderer_running = true
    return false
  }
  if alloc_ok {
    self.alloc_status = Allocated
    self.mode = FullFloatBloom
    self.bloom_pass_active = true
    self.additive_glow_quads_active = true
    self.companion_orb_glow_active = true
    self.shrine_emissive_glow_active = true
    self.renderer_running = true
    true
  } else {
    self.on_alloc_failure()
    false
  }
}

///|
/// Transition cleanly to no-bloom fallback on framebuffer allocation failure
/// while keeping the renderer running and additive glow quads active for twin
/// companion orbs and shrine emissives.
pub fn BloomState::on_alloc_failure(self : BloomState) -> Unit {
  self.alloc_status = Failed
  self.mode = NoBloomFallback
  self.bloom_pass_active = false
  self.additive_glow_quads_active = true
  self.companion_orb_glow_active = true
  self.shrine_emissive_glow_active = true
  self.renderer_running = true
}

///|
pub fn BloomState::float_rt_supported(self : BloomState) -> Bool {
  self.float_rt_supported
}

///|
pub fn BloomState::alloc_status(self : BloomState) -> BloomAllocStatus {
  self.alloc_status
}

///|
pub fn BloomState::mode(self : BloomState) -> BloomMode {
  self.mode
}

///|
pub fn BloomState::is_bloom_pass_active(self : BloomState) -> Bool {
  self.bloom_pass_active
}

///|
pub fn BloomState::is_additive_glow_active(self : BloomState) -> Bool {
  self.additive_glow_quads_active
}

///|
pub fn BloomState::is_companion_orb_glow_active(self : BloomState) -> Bool {
  self.companion_orb_glow_active
}

///|
pub fn BloomState::is_shrine_emissive_glow_active(self : BloomState) -> Bool {
  self.shrine_emissive_glow_active
}

///|
pub fn BloomState::is_running(self : BloomState) -> Bool {
  self.renderer_running
}

///|
pub fn BloomState::frames_drawn(self : BloomState) -> Int32 {
  self.frames_drawn
}

///|
pub fn BloomState::last_terrain_luma(self : BloomState) -> Double {
  self.last_terrain_luma
}

///|
pub fn BloomState::last_emissive_luma(self : BloomState) -> Double {
  self.last_emissive_luma
}

///|
/// Compute final rendered emissive RGB brightness under the active bloom mode.
/// In `NoBloomFallback`, additive glow quads preserve emissive highlight energy
/// above terrain brightness.
pub fn BloomState::resolve_emissive_rgb(
  self : BloomState,
  base_r : Double,
  base_g : Double,
  base_b : Double,
  glow_boost : Double,
) -> (Double, Double, Double) {
  let boost = if self.bloom_pass_active {
    glow_boost * 1.25
  } else if self.additive_glow_quads_active {
    glow_boost
  } else {
    0.0
  }
  (base_r + boost, base_g + boost, base_b + boost)
}

///|
/// Record a rendered frame's terrain vs emissive peak luminance (zero-alloc).
pub fn BloomState::draw_frame(
  self : BloomState,
  terrain_r : Double,
  terrain_g : Double,
  terrain_b : Double,
  emissive_r : Double,
  emissive_g : Double,
  emissive_b : Double,
  glow_boost : Double,
) -> Bool {
  if !self.renderer_running {
    return false
  }
  let t_luma = emissive_luminance(terrain_r, terrain_g, terrain_b)
  let boost = if self.bloom_pass_active {
    glow_boost * 1.25
  } else if self.additive_glow_quads_active {
    glow_boost
  } else {
    0.0
  }
  let e_luma = emissive_luminance(
    emissive_r + boost,
    emissive_g + boost,
    emissive_b + boost,
  )
  self.last_terrain_luma = t_luma
  self.last_emissive_luma = e_luma
  self.frames_drawn = self.frames_drawn + 1
  true
}

///|
pub fn BloomState::emissives_brightest(self : BloomState) -> Bool {
  self.frames_drawn > 0 && self.last_emissive_luma > self.last_terrain_luma
}
