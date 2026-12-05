///|
/// SelûneCraft v3 VFX budgets (`SC3-D-007`), emissive bloom luminance threshold
/// (`SC3-D-008`), and synchronized 9-family pool budget accounting (`SC3-D-014`).

///|
pub const VFX_MOONGLOW_WAKE : Int32 = 0

///|
pub const VFX_SHRINE_BEACON : Int32 = 1

///|
pub const VFX_CRYSTAL_RESONANCE : Int32 = 2

///|
pub const VFX_LUNAR_SPELL : Int32 = 3

///|
pub const VFX_SOLAR_SPELL : Int32 = 4

///|
pub const VFX_AMBIENT_MOTE : Int32 = 5

///|
pub const VFX_WATER_SPLASH : Int32 = 6

///|
pub const VFX_WEATHER : Int32 = 7

///|
pub const VFX_MINING_HIT : Int32 = 8

///|
pub const VFX_FAMILY_COUNT : Int32 = 9

///|
pub const VFX_WEATHER_CAP_NORMAL : Int32 = 120

///|
pub const VFX_WEATHER_CAP_DURING_SPELLS : Int32 = 100

///|
pub const VFX_MAX_EFFECT_OVERDRAW : Int32 = 4

///|
pub const VFX_MAX_COMBINED_OVERDRAW : Int32 = 8

///|
pub const BLOOM_LUMINANCE_THRESHOLD : Double = 0.85

///|
pub const EMISSIVE_TERRAIN : Int32 = 0

///|
pub const EMISSIVE_MOONGLOW_SOLAR : Int32 = 1

///|
pub const EMISSIVE_MOONGLOW_LUNAR : Int32 = 2

///|
pub const EMISSIVE_SHRINE_BEACON : Int32 = 3

///|
pub const EMISSIVE_SHRINE_MOONSTONE : Int32 = 4

///|
pub const EMISSIVE_WATER : Int32 = 5

///|
pub const EMISSIVE_AMBIENT : Int32 = 6

///|
#derive(Eq, Debug)
pub(all) struct EffectStats {
  effect : Int32
  live_count : Int32
  cap : Int32
  peak_overdraw : Int32
}

///|
#derive(Eq, Debug)
pub(all) struct PoolStats {
  demand : Int32
  admitted : Int32
  recycled_live : Int32
  combined_overdraw : Int32
}

///|
/// Perspective camera and viewport specification for screen-space projected
/// blended fragment overdraw measurement (`SC3-D-007`, `SC3-D-014`).
pub(all) struct OverdrawCamera {
  eye_x : Double
  eye_y : Double
  eye_z : Double
  look_x : Double
  look_y : Double
  look_z : Double
  fov_y_rad : Double
  viewport_w : Int32
  viewport_h : Int32
  near : Double
  far : Double
}

///|
pub fn OverdrawCamera::default() -> OverdrawCamera {
  {
    eye_x: 0.0,
    eye_y: 4.0,
    eye_z: -14.0,
    look_x: 0.0,
    look_y: 2.0,
    look_z: 0.0,
    fov_y_rad: 1.0471975511965976, // 60 degrees
    viewport_w: 160,
    viewport_h: 90,
    near: 0.1,
    far: 256.0,
  }
}

///|
/// Card live-particle cap for each of the 9 v3 VFX families (`SC3-D-007`, `SC3-D-014`).
/// Weather is capped at `100` whenever `spells_active` is true (total = 510 <= 512);
/// otherwise `120` (uncapped total = 530).
pub fn vfx_family_cap(effect : Int32, spells_active : Bool) -> Int32 {
  match effect {
    0 => 30 // Moonglow wake (SC3-DA-014)
    1 => 36 // Shrine beacons x3 (SC3-DA-015)
    2 => 24 // Crystal resonance x4 (SC3-DA-016)
    3 => 64 // Lunar spells x2 casts (SC3-DA-017)
    4 => 64 // Solar spells x2 casts (SC3-DA-018)
    5 => 64 // Ambient motes (SC3-DA-019)
    6 => 32 // Water splash (SC3-DA-019)
    7 =>
      if spells_active {
        VFX_WEATHER_CAP_DURING_SPELLS
      } else {
        VFX_WEATHER_CAP_NORMAL
      } // Weather (SC3-DA-019)
    8 => 96 // Mining and hit feedback (SC3-DA-020)
    _ => 0
  }
}

///|
/// Enables or disables the weather-during-spells cap (`100` vs `120`).
pub fn ParticlePool::set_weather_spell_cap(
  self : ParticlePool,
  enabled : Bool,
) -> Unit {
  self.weather_spell_cap_enabled = enabled
}

///|
/// Returns true if any Lunar or Solar spell particle is currently live in the pool.
pub fn ParticlePool::has_active_spell(self : ParticlePool) -> Bool {
  for i in 0..<MAX_PARTICLES {
    let p = self.slots[i]
    if p.active && (p.effect_id == VFX_LUNAR_SPELL || p.effect_id == VFX_SOLAR_SPELL) {
      return true
    }
  }
  false
}

///|
/// Resets per-frame demand/admission/recycling counters before emitting a frame's VFX.
pub fn ParticlePool::begin_frame(self : ParticlePool) -> Unit {
  self.frame_demand = 0
  self.frame_admitted = 0
  self.frame_recycled_live = 0
}

///|
fn ParticlePool::live_count_for(self : ParticlePool, effect : Int32) -> Int32 {
  let mut count = 0
  for i in 0..<MAX_PARTICLES {
    let p = self.slots[i]
    if p.active && p.effect_id == effect {
      count = count + 1
    }
  }
  count
}

///|
/// Emits particles for v3 effect family `effect` around `(x, y, z)`.
/// When `enforce_cap` is true, enforces the effect's card cap (and the weather cap
/// of `100` when any spell family is active and `weather_spell_cap_enabled` is true).
/// Records demand AFTER emitter caps and BEFORE pool admission (`SC3-D-014`).
pub fn ParticlePool::emit_effect(
  self : ParticlePool,
  effect : Int32,
  count : Int32,
  x : Double,
  y : Double,
  z : Double,
  life : Double,
  enforce_cap? : Bool = true,
  spread? : Double = 4.0,
) -> Int32 {
  if count <= 0 {
    return 0
  }
  let spells_active = self.weather_spell_cap_enabled && self.has_active_spell()
  let cap = vfx_family_cap(effect, spells_active)
  let already = self.live_count_for(effect)
  let to_emit = if enforce_cap {
    if cap <= already {
      0
    } else {
      let room = cap - already
      if count < room { count } else { room }
    }
  } else {
    count
  }
  if to_emit <= 0 {
    return 0
  }
  // Record demand after emitter caps and before pool admission (SC3-D-014).
  self.frame_demand = self.frame_demand + to_emit
  let cx = sanitize_coord(x)
  let cy = sanitize_coord(y)
  let cz = sanitize_coord(z)
  let safe_life = sanitize_finite(life, 1.0, 0.05, 30.0)
  let safe_spread = sanitize_finite(spread, 4.0, 0.0, 64.0)

  for _i in 0..<to_emit {
    let p = self.alloc_slot()
    let idx = self.emit_seq
    self.emit_seq = self.emit_seq + 1
    // Spread particles cleanly across the effect footprint when safe_spread > 0
    let golden = idx.to_double() * 2.399963229728653
    let radial = if safe_spread > 0.0 {
      ((idx % 32) + 1).to_double() * 0.25 +
        (effect.to_double() + 1.0) * 0.15
    } else {
      0.0
    }
    let clamped_r = if safe_spread > 0.0 {
      let m = radial - @math.floor(radial / safe_spread) * safe_spread
      0.35 + m
    } else {
      0.0
    }
    let row_y = if safe_spread > 0.0 {
      ((idx % 7) - 3).to_double() * 0.35
    } else {
      0.0
    }
    p.kind = AmbientMote
    p.effect_id = effect
    p.x = cx + @math.cos(golden) * clamped_r
    p.y = cy + row_y
    p.z = cz + @math.sin(golden) * clamped_r
    p.vx = 0.0
    p.vy = 0.05
    p.vz = 0.0
    p.rx = 0.0
    p.ry = 0.0
    p.vrx = 0.0
    p.vry = 0.0
    p.size = 0.07
    p.r = 0.85
    p.g = 0.94
    p.b = 0.98
    p.base_alpha = 0.75
    p.age = 0.0
    p.life = safe_life
    p.gravity = 0.0
    p.drag = 0.1
    p.bounce = 0.0
    p.floor_y = cy - 16.0
    p.phase = golden
    self.frame_admitted = self.frame_admitted + 1
  }
  to_emit
}

///|
/// Computes peak blended fragment overdraw by measuring maximum simultaneous
/// overlapping particle footprints among active particles (optionally filtered to `effect_filter >= 0`).
fn ParticlePool::measure_peak_overdraw(
  self : ParticlePool,
  effect_filter : Int32,
) -> Int32 {
  let indices : Array[Int32] = []
  for i in 0..<MAX_PARTICLES {
    let p = self.slots[i]
    if p.active && (effect_filter < 0 || p.effect_id == effect_filter) {
      indices.push(i)
    }
  }
  let n = indices.length()
  let mut peak = 0
  for a in 0..<n {
    let pa = self.slots[indices[a]]
    let mut overlap = 0
    for b in 0..<n {
      let pb = self.slots[indices[b]]
      let r = pa.size + pb.size
      let dx = pa.x - pb.x
      let dy = pa.y - pb.y
      let dz = pa.z - pb.z
      if dx * dx + dy * dy + dz * dz <= r * r {
        overlap = overlap + 1
      }
    }
    if overlap > peak {
      peak = overlap
    }
  }
  peak
}

///|
/// Measures peak blended fragment writes per pixel by projecting every active
/// particle billboard into screen space through `cam` (`SC3-D-007`, `SC3-D-014`).
/// Pass `effect_filter >= 0` to restrict to one VFX family, or `-1` for all.
pub fn ParticlePool::measure_screen_overdraw(
  self : ParticlePool,
  cam : OverdrawCamera,
  effect_filter? : Int32 = -1,
) -> Int32 {
  let w = if cam.viewport_w < 1 {
    1
  } else if cam.viewport_w > 640 {
    640
  } else {
    cam.viewport_w
  }
  let h = if cam.viewport_h < 1 {
    1
  } else if cam.viewport_h > 360 {
    360
  } else {
    cam.viewport_h
  }
  let near = if is_finite(cam.near) && cam.near > 0.001 { cam.near } else { 0.1 }
  let far = if is_finite(cam.far) && cam.far > near { cam.far } else { 256.0 }
  let fov = if is_finite(cam.fov_y_rad) &&
    cam.fov_y_rad > 0.05 &&
    cam.fov_y_rad < 3.0 {
    cam.fov_y_rad
  } else {
    1.0471975511965976
  }

  let mut fx = cam.look_x - cam.eye_x
  let mut fy = cam.look_y - cam.eye_y
  let mut fz = cam.look_z - cam.eye_z
  let flen = (fx * fx + fy * fy + fz * fz).sqrt()
  if !is_finite(flen) || flen < 1.0e-9 {
    fx = 0.0
    fy = 0.0
    fz = 1.0
  } else {
    fx = fx / flen
    fy = fy / flen
    fz = fz / flen
  }

  // Right = normalize(cross(forward, world_up))
  let mut up_ref_x = 0.0
  let mut up_ref_y = 1.0
  let mut up_ref_z = 0.0
  if fy.abs() > 0.99 {
    up_ref_x = 0.0
    up_ref_y = 0.0
    up_ref_z = 1.0
  }
  let mut rx = fy * up_ref_z - fz * up_ref_y
  let mut ry = fz * up_ref_x - fx * up_ref_z
  let mut rz = fx * up_ref_y - fy * up_ref_x
  let rlen = (rx * rx + ry * ry + rz * rz).sqrt()
  if !is_finite(rlen) || rlen < 1.0e-9 {
    rx = 1.0
    ry = 0.0
    rz = 0.0
  } else {
    rx = rx / rlen
    ry = ry / rlen
    rz = rz / rlen
  }

  // True camera up = cross(right, forward)
  let ux = ry * fz - rz * fy
  let uy = rz * fx - rx * fz
  let uz = rx * fy - ry * fx

  let focal = 1.0 / @math.tan(fov * 0.5)
  let aspect = w.to_double() / h.to_double()
  let counts = FixedArray::make(w * h, 0)
  let mut peak = 0

  for i in 0..<MAX_PARTICLES {
    let p = self.slots[i]
    if !p.active || (effect_filter >= 0 && p.effect_id != effect_filter) {
      continue
    }
    let dx = p.x - cam.eye_x
    let dy = p.y - cam.eye_y
    let dz = p.z - cam.eye_z
    let vz = dx * fx + dy * fy + dz * fz
    if !is_finite(vz) || vz <= near || vz >= far {
      continue
    }
    let vx = dx * rx + dy * ry + dz * rz
    let vy = dx * ux + dy * uy + dz * uz
    let ndc_x = vx * focal / (aspect * vz)
    let ndc_y = vy * focal / vz
    let rad_y = p.size * focal / vz
    let rad_x = rad_y / aspect
    let min_x = ndc_x - rad_x
    let max_x = ndc_x + rad_x
    let min_y = ndc_y - rad_y
    let max_y = ndc_y + rad_y
    if max_x < -1.0 || min_x > 1.0 || max_y < -1.0 || min_y > 1.0 {
      continue
    }
    let mut px0 = @math.floor((min_x * 0.5 + 0.5) * w.to_double()).to_int()
    let mut px1 = @math.floor((max_x * 0.5 + 0.5) * w.to_double()).to_int()
    let mut py0 = @math.floor((min_y * 0.5 + 0.5) * h.to_double()).to_int()
    let mut py1 = @math.floor((max_y * 0.5 + 0.5) * h.to_double()).to_int()
    if px0 < 0 {
      px0 = 0
    }
    if py0 < 0 {
      py0 = 0
    }
    if px1 >= w {
      px1 = w - 1
    }
    if py1 >= h {
      py1 = h - 1
    }
    for py = py0; py <= py1; py = py + 1 {
      let row = py * w
      for px = px0; px <= px1; px = px + 1 {
        let next = counts[row + px] + 1
        counts[row + px] = next
        if next > peak {
          peak = next
        }
      }
    }
  }
  peak
}

///|
/// Per-effect live count, effective cap, and peak blended fragment overdraw (`SC3-D-007`).
pub fn ParticlePool::effect_stats(
  self : ParticlePool,
  effect : Int32,
) -> EffectStats {
  let spells_active = self.weather_spell_cap_enabled && self.has_active_spell()
  let cap = vfx_family_cap(effect, spells_active)
  let live_count = self.live_count_for(effect)
  let peak_overdraw = self.measure_peak_overdraw(effect)
  { effect, live_count, cap, peak_overdraw }
}

///|
/// Per-frame pool demand, admissions, recycled live slot count, and combined
/// overdraw (`SC3-D-007`, `SC3-D-014`).
pub fn ParticlePool::frame_stats(self : ParticlePool) -> PoolStats {
  {
    demand: self.frame_demand,
    admitted: self.frame_admitted,
    recycled_live: self.frame_recycled_live,
    combined_overdraw: self.measure_peak_overdraw(-1),
  }
}

///|
/// Rec.709 linear RGB luminance (`SC3-D-008`).
pub fn linear_luminance(r : Double, g : Double, b : Double) -> Double {
  let sr = if is_finite(r) && r > 0.0 { r } else { 0.0 }
  let sg = if is_finite(g) && g > 0.0 { g } else { 0.0 }
  let sb = if is_finite(b) && b > 0.0 { b } else { 0.0 }
  0.2126 * sr + 0.7152 * sg + 0.0722 * sb
}

///|
/// Canonical linear luminance for each render emissive class (`SC3-D-008`).
/// Only Moonglow orbs (`1`, `2`) and shrine emissives (`3`, `4`) exceed `0.85`.
pub fn emissive_luminance(kind : Int32) -> Double {
  match kind {
    1 => 1.20 // Moonglow Citrine Solar Orb
    2 => 1.15 // Moonglow Bluish-White Lunar Orb
    3 => 1.05 // Shrine Beacon
    4 => 0.95 // Shrine Moonstone
    0 => 0.55 // Lit terrain (strictly below 0.85)
    5 => 0.40 // Water surface
    6 => 0.60 // Ambient dust/motes
    _ => 0.0
  }
}

///|
/// True iff `kind` exceeds `BLOOM_LUMINANCE_THRESHOLD` (`0.85`) (`SC3-D-008`).
/// Strictly true ONLY for Moonglow and shrine emissives; false for all terrain.
pub fn emissive_bloom_mask(kind : Int32) -> Bool {
  emissive_luminance(kind) > BLOOM_LUMINANCE_THRESHOLD
}

///|
/// Evaluates whether a material with linear RGB `(r, g, b)` and `emissive_strength`
/// exceeds `BLOOM_LUMINANCE_THRESHOLD` (`SC3-D-008`).
pub fn material_exceeds_bloom(
  r : Double,
  g : Double,
  b : Double,
  emissive_strength : Double,
) -> Bool {
  let es = if is_finite(emissive_strength) && emissive_strength > 0.0 {
    emissive_strength
  } else {
    0.0
  }
  linear_luminance(r, g, b) * es > BLOOM_LUMINANCE_THRESHOLD
}
