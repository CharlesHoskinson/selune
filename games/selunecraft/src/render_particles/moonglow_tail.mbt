///|
/// SelûneCraft v3 Twin Moonglow comet tails.
///
/// Each orb (Solar = 0, Lunar = 1) owns `MOONGLOW_TAIL_PLUMES` plume segments chained
/// along its recent flight path and `MOONGLOW_TAIL_SPARKS` detached star sparks.
/// A plume segment is a model one unit long on its local Z axis, centred on its
/// origin, whose +Z end points toward the orb. Every buffer is allocated once in
/// `MoonglowTailPool::new`; `step` and the getters allocate nothing.

///|
pub const MOONGLOW_TAIL_PLUMES : Int = 9

///|
pub const MOONGLOW_TAIL_SPARKS : Int = 17

///|
/// Slots per orb (`9 + 17`).
pub const MOONGLOW_TAIL_PER_ORB : Int = 26

///|
/// Total slots for both orbs (`2 * 26`).
pub const MOONGLOW_TAIL_TOTAL : Int = 52

///|
pub const MOONGLOW_TAIL_KIND_PLUME : Int = 0

///|
pub const MOONGLOW_TAIL_KIND_SPARK : Int = 1

///|
/// A jump longer than this (metres) between two steps clears that orb's tail.
pub const MOONGLOW_TAIL_TELEPORT_M : Double = 16.0

///|
/// Scale of the plume segment nearest the orb and of the last one.
pub const MOONGLOW_TAIL_PLUME_SCALE_HEAD : Double = 0.36

///|
pub const MOONGLOW_TAIL_PLUME_SCALE_TIP : Double = 0.08

///|
/// History samples kept per orb.
const TAIL_HIST : Int = 40

///|
/// A new history sample is taken each time the orb has moved this many metres, so the
/// recorded path is `TAIL_HIST * TAIL_SAMPLE_DIST` = 2.4 m long at any flight speed.
const TAIL_SAMPLE_DIST : Double = 0.06

///|
const TAIL_SPARK_EMIT_DT : Double = 0.12

///|
/// Path distance from the orb centre to the head of the first plume segment.
const TAIL_PLUME_START : Double = 0.10

///|
/// Each segment starts this fraction of the previous segment's length further along.
const TAIL_PLUME_ADVANCE : Double = 0.55

///|
pub struct MoonglowTailPool {
  // Ring-buffer position history, `2 * TAIL_HIST` slots (orb-major).
  hist_x : FixedArray[Double]
  hist_y : FixedArray[Double]
  hist_z : FixedArray[Double]
  hist_head : FixedArray[Int]
  hist_len : FixedArray[Int]
  since_t : FixedArray[Double]
  since_d : FixedArray[Double]
  last_x : FixedArray[Double]
  last_y : FixedArray[Double]
  last_z : FixedArray[Double]
  // Per-segment constants: scale and path distance of the segment centre.
  plume_scale : FixedArray[Double]
  plume_mid : FixedArray[Double]
  // Spark state, `2 * MOONGLOW_TAIL_SPARKS` slots (orb-major).
  sp_x : FixedArray[Double]
  sp_y : FixedArray[Double]
  sp_z : FixedArray[Double]
  sp_vx : FixedArray[Double]
  sp_vy : FixedArray[Double]
  sp_vz : FixedArray[Double]
  sp_age : FixedArray[Double]
  sp_life : FixedArray[Double]
  sp_phase : FixedArray[Double]
  sp_next : FixedArray[Int]
  emit_acc : FixedArray[Double]
  // Three RGB colour stops per orb (`2 * 9` values).
  palette : FixedArray[Double]
  // Scratch: [0..2] result of `sample_path`, [3] walked distance, [4..6] walk cursor.
  tmp : FixedArray[Double]
  // Output slots, `MOONGLOW_TAIL_TOTAL` each.
  out_x : FixedArray[Double]
  out_y : FixedArray[Double]
  out_z : FixedArray[Double]
  out_scale : FixedArray[Double]
  out_yaw : FixedArray[Double]
  out_pitch : FixedArray[Double]
  out_roll : FixedArray[Double]
  out_r : FixedArray[Double]
  out_g : FixedArray[Double]
  out_b : FixedArray[Double]
  out_a : FixedArray[Double]
  out_glow : FixedArray[Double]
  mut rng : Int
  mut inited : Bool
  mut last_t : Double
  mut resets : Int
}

///|
pub fn MoonglowTailPool::new() -> MoonglowTailPool {
  let palette : FixedArray[Double] = FixedArray::make(18, 0.0)
  // Solar: cream-white #FFFCE8 -> warm gold #FFD24C -> amber-honey #E88A1E
  palette[0] = 1.0
  palette[1] = 252.0 / 255.0
  palette[2] = 232.0 / 255.0
  palette[3] = 1.0
  palette[4] = 210.0 / 255.0
  palette[5] = 76.0 / 255.0
  palette[6] = 232.0 / 255.0
  palette[7] = 138.0 / 255.0
  palette[8] = 30.0 / 255.0
  // Lunar: moon-white #F5FBFF -> sky-cyan #8EE0FF -> periwinkle-sapphire #5E8EF5
  palette[9] = 245.0 / 255.0
  palette[10] = 251.0 / 255.0
  palette[11] = 1.0
  palette[12] = 142.0 / 255.0
  palette[13] = 224.0 / 255.0
  palette[14] = 1.0
  palette[15] = 94.0 / 255.0
  palette[16] = 142.0 / 255.0
  palette[17] = 245.0 / 255.0
  let plume_scale : FixedArray[Double] = FixedArray::make(
    MOONGLOW_TAIL_PLUMES,
    0.0,
  )
  let plume_mid : FixedArray[Double] = FixedArray::make(
    MOONGLOW_TAIL_PLUMES,
    0.0,
  )
  let span = (MOONGLOW_TAIL_PLUMES - 1).to_double()
  for j = 0; j < MOONGLOW_TAIL_PLUMES; j = j + 1 {
    let u = j.to_double() / span
    plume_scale[j] = MOONGLOW_TAIL_PLUME_SCALE_HEAD +
      (MOONGLOW_TAIL_PLUME_SCALE_TIP - MOONGLOW_TAIL_PLUME_SCALE_HEAD) * u
    let start = if j == 0 {
      TAIL_PLUME_START
    } else {
      plume_mid[j - 1] -
      0.5 * plume_scale[j - 1] +
      TAIL_PLUME_ADVANCE * plume_scale[j - 1]
    }
    plume_mid[j] = start + 0.5 * plume_scale[j]
  }
  {
    hist_x: FixedArray::make(2 * TAIL_HIST, 0.0),
    hist_y: FixedArray::make(2 * TAIL_HIST, 0.0),
    hist_z: FixedArray::make(2 * TAIL_HIST, 0.0),
    hist_head: FixedArray::make(2, 0),
    hist_len: FixedArray::make(2, 0),
    since_t: FixedArray::make(2, 0.0),
    since_d: FixedArray::make(2, 0.0),
    last_x: FixedArray::make(2, 0.0),
    last_y: FixedArray::make(2, 0.0),
    last_z: FixedArray::make(2, 0.0),
    plume_scale,
    plume_mid,
    sp_x: FixedArray::make(2 * MOONGLOW_TAIL_SPARKS, 0.0),
    sp_y: FixedArray::make(2 * MOONGLOW_TAIL_SPARKS, 0.0),
    sp_z: FixedArray::make(2 * MOONGLOW_TAIL_SPARKS, 0.0),
    sp_vx: FixedArray::make(2 * MOONGLOW_TAIL_SPARKS, 0.0),
    sp_vy: FixedArray::make(2 * MOONGLOW_TAIL_SPARKS, 0.0),
    sp_vz: FixedArray::make(2 * MOONGLOW_TAIL_SPARKS, 0.0),
    sp_age: FixedArray::make(2 * MOONGLOW_TAIL_SPARKS, 0.0),
    sp_life: FixedArray::make(2 * MOONGLOW_TAIL_SPARKS, 0.0),
    sp_phase: FixedArray::make(2 * MOONGLOW_TAIL_SPARKS, 0.0),
    sp_next: FixedArray::make(2, 0),
    emit_acc: FixedArray::make(2, 0.0),
    palette,
    tmp: FixedArray::make(8, 0.0),
    out_x: FixedArray::make(MOONGLOW_TAIL_TOTAL, 0.0),
    out_y: FixedArray::make(MOONGLOW_TAIL_TOTAL, 0.0),
    out_z: FixedArray::make(MOONGLOW_TAIL_TOTAL, 0.0),
    out_scale: FixedArray::make(MOONGLOW_TAIL_TOTAL, 0.0),
    out_yaw: FixedArray::make(MOONGLOW_TAIL_TOTAL, 0.0),
    out_pitch: FixedArray::make(MOONGLOW_TAIL_TOTAL, 0.0),
    out_roll: FixedArray::make(MOONGLOW_TAIL_TOTAL, 0.0),
    out_r: FixedArray::make(MOONGLOW_TAIL_TOTAL, 0.0),
    out_g: FixedArray::make(MOONGLOW_TAIL_TOTAL, 0.0),
    out_b: FixedArray::make(MOONGLOW_TAIL_TOTAL, 0.0),
    out_a: FixedArray::make(MOONGLOW_TAIL_TOTAL, 0.0),
    out_glow: FixedArray::make(MOONGLOW_TAIL_TOTAL, 0.0),
    rng: 0x2545F491,
    inited: false,
    last_t: 0.0,
    resets: 0,
  }
}

///|
/// Deterministic 32-bit LCG returning a value in `[0, 1]` (no allocation).
fn MoonglowTailPool::next_unit(self : MoonglowTailPool) -> Double {
  self.rng = self.rng * 1103515245 + 12345
  ((self.rng >> 8) & 0xFFFF).to_double() / 65535.0
}

///|
/// One colour channel (`chan` 0..2) of orb `orb`'s three-stop gradient at `u` in `[0, 1]`.
fn MoonglowTailPool::palette_chan(
  self : MoonglowTailPool,
  orb : Int,
  chan : Int,
  u : Double,
) -> Double {
  let base = orb * 9 + chan
  let c0 = self.palette[base]
  let c1 = self.palette[base + 3]
  let c2 = self.palette[base + 6]
  let uu = clamp_double(u, 0.0, 1.0)
  if uu < 0.5 {
    c0 + (c1 - c0) * (uu * 2.0)
  } else {
    c1 + (c2 - c1) * ((uu - 0.5) * 2.0)
  }
}

///|
/// Clears orb `orb`'s history, plume and sparks and re-anchors it at `(x, y, z)`.
fn MoonglowTailPool::reset_orb(
  self : MoonglowTailPool,
  orb : Int,
  x : Double,
  y : Double,
  z : Double,
) -> Unit {
  self.hist_head[orb] = 0
  self.hist_len[orb] = 0
  self.since_t[orb] = 0.0
  self.since_d[orb] = 0.0
  self.last_x[orb] = x
  self.last_y[orb] = y
  self.last_z[orb] = z
  self.emit_acc[orb] = 0.0
  let sbase = orb * MOONGLOW_TAIL_SPARKS
  for j = 0; j < MOONGLOW_TAIL_SPARKS; j = j + 1 {
    self.sp_life[sbase + j] = 0.0
    self.sp_age[sbase + j] = 0.0
  }
}

///|
/// Pushes `(x, y, z)` as the newest history sample of orb `orb`.
fn MoonglowTailPool::push_sample(
  self : MoonglowTailPool,
  orb : Int,
  x : Double,
  y : Double,
  z : Double,
) -> Unit {
  let head = (self.hist_head[orb] + TAIL_HIST - 1) % TAIL_HIST
  self.hist_head[orb] = head
  let slot = orb * TAIL_HIST + head
  self.hist_x[slot] = x
  self.hist_y[slot] = y
  self.hist_z[slot] = z
  if self.hist_len[orb] < TAIL_HIST {
    self.hist_len[orb] = self.hist_len[orb] + 1
  }
  self.since_t[orb] = 0.0
  self.since_d[orb] = 0.0
}

///|
/// Starts one spark for orb `orb` near `(x, y, z)`, drifting outward and gently upward.
fn MoonglowTailPool::emit_spark(
  self : MoonglowTailPool,
  orb : Int,
  x : Double,
  y : Double,
  z : Double,
) -> Unit {
  let j = self.sp_next[orb]
  self.sp_next[orb] = (j + 1) % MOONGLOW_TAIL_SPARKS
  let s = orb * MOONGLOW_TAIL_SPARKS + j
  let ang = self.next_unit() * TWO_PI
  let lift = self.next_unit() * 2.0 - 1.0
  let ring = (1.0 - lift * lift * 0.75).sqrt()
  let dir_x = @math.cos(ang) * ring
  let dir_y = lift * 0.6
  let dir_z = @math.sin(ang) * ring
  let off = 0.16 + self.next_unit() * 0.10
  let speed = 0.09 + self.next_unit() * 0.13
  self.sp_x[s] = x + dir_x * off
  self.sp_y[s] = y + dir_y * off
  self.sp_z[s] = z + dir_z * off
  self.sp_vx[s] = dir_x * speed
  self.sp_vy[s] = dir_y * speed + 0.07
  self.sp_vz[s] = dir_z * speed
  self.sp_age[s] = 0.0
  self.sp_life[s] = 1.5 + self.next_unit() * 0.7
  self.sp_phase[s] = self.next_unit() * TWO_PI
}

///|
/// Walks orb `orb`'s path (live position, then history newest first) and writes the
/// point `dist` metres along it into `tmp[0..2]`. Returns false when the recorded
/// path is shorter than `dist`; `tmp[3]` then holds the whole path length.
fn MoonglowTailPool::sample_path(
  self : MoonglowTailPool,
  orb : Int,
  dist : Double,
) -> Bool {
  let hbase = orb * TAIL_HIST
  let head = self.hist_head[orb]
  let len = self.hist_len[orb]
  let tmp = self.tmp
  tmp[3] = 0.0
  tmp[4] = self.last_x[orb]
  tmp[5] = self.last_y[orb]
  tmp[6] = self.last_z[orb]
  for k = 0; k < len; k = k + 1 {
    let slot = hbase + (head + k) % TAIL_HIST
    let dx = self.hist_x[slot] - tmp[4]
    let dy = self.hist_y[slot] - tmp[5]
    let dz = self.hist_z[slot] - tmp[6]
    let seg = (dx * dx + dy * dy + dz * dz).sqrt()
    if tmp[3] + seg >= dist && seg > 1.0e-9 {
      let f = (dist - tmp[3]) / seg
      tmp[0] = tmp[4] + dx * f
      tmp[1] = tmp[5] + dy * f
      tmp[2] = tmp[6] + dz * f
      return true
    }
    tmp[3] = tmp[3] + seg
    tmp[4] = self.hist_x[slot]
    tmp[5] = self.hist_y[slot]
    tmp[6] = self.hist_z[slot]
  }
  false
}

///|
/// Advances one orb by `dt` seconds toward `(x, y, z)` and rewrites its output slots.
fn MoonglowTailPool::step_orb(
  self : MoonglowTailPool,
  orb : Int,
  time_sec : Double,
  dt : Double,
  x : Double,
  y : Double,
  z : Double,
) -> Unit {
  let mx = x - self.last_x[orb]
  let my = y - self.last_y[orb]
  let mz = z - self.last_z[orb]
  let moved = (mx * mx + my * my + mz * mz).sqrt()
  if moved > MOONGLOW_TAIL_TELEPORT_M {
    self.reset_orb(orb, x, y, z)
    self.resets = self.resets + 1
  } else if dt > 0.0 {
    self.since_t[orb] = self.since_t[orb] + dt
    self.since_d[orb] = self.since_d[orb] + moved
    if self.since_d[orb] >= TAIL_SAMPLE_DIST {
      self.push_sample(orb, self.last_x[orb], self.last_y[orb], self.last_z[orb])
    }
    self.last_x[orb] = x
    self.last_y[orb] = y
    self.last_z[orb] = z
    // Sparks: age, then emit on a fixed cadence (at most 3 per step).
    let sbase = orb * MOONGLOW_TAIL_SPARKS
    for j = 0; j < MOONGLOW_TAIL_SPARKS; j = j + 1 {
      if self.sp_life[sbase + j] > 0.0 {
        self.sp_age[sbase + j] = self.sp_age[sbase + j] + dt
        if self.sp_age[sbase + j] >= self.sp_life[sbase + j] {
          self.sp_life[sbase + j] = 0.0
        }
      }
    }
    self.emit_acc[orb] = self.emit_acc[orb] + dt
    for burst = 0; burst < 3; burst = burst + 1 {
      if self.emit_acc[orb] >= TAIL_SPARK_EMIT_DT {
        self.emit_acc[orb] = self.emit_acc[orb] - TAIL_SPARK_EMIT_DT
        self.emit_spark(orb, x, y, z)
      }
    }
    if self.emit_acc[orb] > TAIL_SPARK_EMIT_DT {
      self.emit_acc[orb] = TAIL_SPARK_EMIT_DT
    }
  }
  self.write_plumes(orb, time_sec)
  self.write_sparks(orb, time_sec, x, y, z)
}

///|
/// Places orb `orb`'s plume segments along its path and aims each one at the orb.
fn MoonglowTailPool::write_plumes(
  self : MoonglowTailPool,
  orb : Int,
  time_sec : Double,
) -> Unit {
  let obase = orb * MOONGLOW_TAIL_PER_ORB
  let span = (MOONGLOW_TAIL_PLUMES - 1).to_double()
  let handed = if orb == 0 { 1.0 } else { -1.0 }
  let tmp = self.tmp
  for j = 0; j < MOONGLOW_TAIL_PLUMES; j = j + 1 {
    let o = obase + j
    let scale = self.plume_scale[j]
    let mid = self.plume_mid[j]
    let u = j.to_double() / span
    // The far end must be on the recorded path, or the segment stays hidden.
    let has_far = self.sample_path(orb, mid + 0.5 * scale)
    let far_x = tmp[0]
    let far_y = tmp[1]
    let far_z = tmp[2]
    if !has_far {
      self.out_a[o] = 0.0
      self.out_scale[o] = 0.0
      self.out_glow[o] = 0.0
      self.out_x[o] = self.last_x[orb]
      self.out_y[o] = self.last_y[orb]
      self.out_z[o] = self.last_z[orb]
    } else {
      let _ = self.sample_path(orb, mid - 0.5 * scale)
      let near_x = tmp[0]
      let near_y = tmp[1]
      let near_z = tmp[2]
      let _ = self.sample_path(orb, mid)
      self.out_x[o] = tmp[0]
      self.out_y[o] = tmp[1]
      self.out_z[o] = tmp[2]
      // Forward = from the far end to the near end (toward the orb).
      let fx = near_x - far_x
      let fy = near_y - far_y
      let fz = near_z - far_z
      let flen = (fx * fx + fy * fy + fz * fz).sqrt()
      if flen > 1.0e-5 {
        self.out_yaw[o] = @math.atan2(fx, fz)
        self.out_pitch[o] = -@math.asin(clamp_double(fy / flen, -1.0, 1.0))
      }
      self.out_roll[o] = handed * (time_sec * 0.9 + j.to_double() * 0.7)
      // A curved path is shorter end to end than along the arc: shrink to fit so
      // neighbouring segments keep overlapping instead of poking out of the bend.
      let fit = clamp_double(flen / scale, 0.6, 1.0)
      self.out_scale[o] = scale * fit
      let fade = 1.0 - 0.45 * u
      self.out_a[o] = fade
      // Tint multiplier: half way to the palette's middle stop at the orb, its last
      // stop at the tip.
      let head_r = 1.0 + (self.palette[orb * 9 + 3] - 1.0) * 0.55
      let head_g = 1.0 + (self.palette[orb * 9 + 4] - 1.0) * 0.55
      let head_b = 1.0 + (self.palette[orb * 9 + 5] - 1.0) * 0.55
      self.out_r[o] = head_r + (self.palette[orb * 9 + 6] - head_r) * u
      self.out_g[o] = head_g + (self.palette[orb * 9 + 7] - head_g) * u
      self.out_b[o] = head_b + (self.palette[orb * 9 + 8] - head_b) * u
      self.out_glow[o] = 1.25 + (0.55 - 1.25) * u
      // Fade a segment in while the recorded path is only just long enough for it.
      let grow = clamp_double((path_len_total(self, orb) - (mid + 0.5 * scale)) / 0.12, 0.0, 1.0)
      self.out_a[o] = fade * grow
    }
  }
}

///|
/// Rewrites orb `orb`'s spark slots from the spark state.
fn MoonglowTailPool::write_sparks(
  self : MoonglowTailPool,
  orb : Int,
  time_sec : Double,
  x : Double,
  y : Double,
  z : Double,
) -> Unit {
  let obase = orb * MOONGLOW_TAIL_PER_ORB + MOONGLOW_TAIL_PLUMES
  let sbase = orb * MOONGLOW_TAIL_SPARKS
  for j = 0; j < MOONGLOW_TAIL_SPARKS; j = j + 1 {
    let o = obase + j
    let s = sbase + j
    let life = self.sp_life[s]
    if life <= 0.0 {
      self.out_x[o] = x
      self.out_y[o] = y
      self.out_z[o] = z
      self.out_scale[o] = 0.0
      self.out_a[o] = 0.0
      self.out_glow[o] = 0.0
    } else {
      let age = self.sp_age[s]
      let q = clamp_double(age / life, 0.0, 1.0)
      // Drag eases the outward drift; buoyancy lifts the spark as it ages.
      let travel = age * (1.0 - 0.3 * q)
      self.out_x[o] = self.sp_x[s] + self.sp_vx[s] * travel
      self.out_y[o] = self.sp_y[s] + self.sp_vy[s] * travel + 0.05 * age * age
      self.out_z[o] = self.sp_z[s] + self.sp_vz[s] * travel
      let twinkle = 0.55 +
        0.45 * @math.sin(self.sp_phase[s] + time_sec * 7.0 + j.to_double())
      self.out_scale[o] = (0.115 + (0.035 - 0.115) * q) * (0.75 + 0.25 * twinkle)
      let fade_in = clamp_double(q * 8.0, 0.0, 1.0)
      self.out_a[o] = fade_in * (1.0 - q) * twinkle
      self.out_r[o] = self.palette_chan(orb, 0, q)
      self.out_g[o] = self.palette_chan(orb, 1, q)
      self.out_b[o] = self.palette_chan(orb, 2, q)
      self.out_glow[o] = 1.1
      self.out_yaw[o] = 0.0
      self.out_pitch[o] = 0.25 * @math.sin(self.sp_phase[s] + time_sec * 1.3)
      self.out_roll[o] = self.sp_phase[s] + time_sec * 1.1
    }
  }
}

///|
/// Advances both tails to `time_sec` with the orbs at the given world positions.
/// Non-finite input is ignored (the previous frame stays valid). Time going
/// backwards, a pause longer than one second, or a jump longer than
/// `MOONGLOW_TAIL_TELEPORT_M` clears the tail instead of drawing a streak.
/// Allocates nothing.
pub fn MoonglowTailPool::step(
  self : MoonglowTailPool,
  time_sec : Double,
  solar_x : Double,
  solar_y : Double,
  solar_z : Double,
  lunar_x : Double,
  lunar_y : Double,
  lunar_z : Double,
) -> Unit {
  if !(is_finite(time_sec) &&
    is_finite(solar_x) &&
    is_finite(solar_y) &&
    is_finite(solar_z) &&
    is_finite(lunar_x) &&
    is_finite(lunar_y) &&
    is_finite(lunar_z)) {
    return
  }
  let raw = if self.inited { time_sec - self.last_t } else { 0.0 }
  let jumped = self.inited && (raw < 0.0 || raw > 1.0)
  if !self.inited || jumped {
    self.reset_orb(0, solar_x, solar_y, solar_z)
    self.reset_orb(1, lunar_x, lunar_y, lunar_z)
  }
  if jumped {
    self.resets = self.resets + 2
  }
  let dt = if jumped { 0.0 } else { raw }
  self.inited = true
  self.last_t = time_sec
  self.step_orb(0, time_sec, dt, solar_x, solar_y, solar_z)
  self.step_orb(1, time_sec, dt, lunar_x, lunar_y, lunar_z)
}

///|
/// Fixed slot count (`MOONGLOW_TAIL_TOTAL`). Slots with `a(i) == 0` are idle.
pub fn MoonglowTailPool::count(_self : MoonglowTailPool) -> Int {
  MOONGLOW_TAIL_TOTAL
}

///|
/// `MOONGLOW_TAIL_KIND_PLUME` or `MOONGLOW_TAIL_KIND_SPARK` for slot `i`.
pub fn MoonglowTailPool::kind(_self : MoonglowTailPool, i : Int) -> Int {
  if tail_slot_ok(i) && i % MOONGLOW_TAIL_PER_ORB >= MOONGLOW_TAIL_PLUMES {
    MOONGLOW_TAIL_KIND_SPARK
  } else {
    MOONGLOW_TAIL_KIND_PLUME
  }
}

///|
/// Owning orb of slot `i`: 0 = Solar, 1 = Lunar.
pub fn MoonglowTailPool::orb(_self : MoonglowTailPool, i : Int) -> Int {
  if tail_slot_ok(i) && i >= MOONGLOW_TAIL_PER_ORB { 1 } else { 0 }
}

///|
/// Number of slots that are currently visible (`a(i) > 0`).
pub fn MoonglowTailPool::active_count(self : MoonglowTailPool) -> Int {
  let mut n = 0
  for i = 0; i < MOONGLOW_TAIL_TOTAL; i = i + 1 {
    if self.out_a[i] > 0.0 {
      n = n + 1
    }
  }
  n
}

///|
/// Number of tail clears caused by teleports, pauses or time reversal.
pub fn MoonglowTailPool::reset_count(self : MoonglowTailPool) -> Int {
  self.resets
}

///|
/// Recorded path length in metres behind orb `orb` (0 = Solar, 1 = Lunar).
pub fn MoonglowTailPool::wake_length(self : MoonglowTailPool, orb : Int) -> Double {
  if orb < 0 || orb > 1 {
    return 0.0
  }
  let _ = self.sample_path(orb, 1.0e9)
  self.tmp[3]
}

///|
/// Whole recorded path length of orb `orb` (leaves `tmp[0..2]` untouched on return false).
fn path_len_total(pool : MoonglowTailPool, orb : Int) -> Double {
  let _ = pool.sample_path(orb, 1.0e9)
  pool.tmp[3]
}

///|
fn tail_slot_ok(i : Int) -> Bool {
  i >= 0 && i < MOONGLOW_TAIL_TOTAL
}

///|
pub fn MoonglowTailPool::x(self : MoonglowTailPool, i : Int) -> Double {
  if tail_slot_ok(i) { self.out_x[i] } else { 0.0 }
}

///|
pub fn MoonglowTailPool::y(self : MoonglowTailPool, i : Int) -> Double {
  if tail_slot_ok(i) { self.out_y[i] } else { 0.0 }
}

///|
pub fn MoonglowTailPool::z(self : MoonglowTailPool, i : Int) -> Double {
  if tail_slot_ok(i) { self.out_z[i] } else { 0.0 }
}

///|
pub fn MoonglowTailPool::scale(self : MoonglowTailPool, i : Int) -> Double {
  if tail_slot_ok(i) { self.out_scale[i] } else { 0.0 }
}

///|
/// Rotation about the world Y axis that turns the model's +Z toward the flight direction.
pub fn MoonglowTailPool::yaw(self : MoonglowTailPool, i : Int) -> Double {
  if tail_slot_ok(i) { self.out_yaw[i] } else { 0.0 }
}

///|
/// Rotation about the model's X axis (applied after yaw).
pub fn MoonglowTailPool::pitch(self : MoonglowTailPool, i : Int) -> Double {
  if tail_slot_ok(i) { self.out_pitch[i] } else { 0.0 }
}

///|
/// Twist about the model's own Z axis (applied last).
pub fn MoonglowTailPool::roll(self : MoonglowTailPool, i : Int) -> Double {
  if tail_slot_ok(i) { self.out_roll[i] } else { 0.0 }
}

///|
pub fn MoonglowTailPool::r(self : MoonglowTailPool, i : Int) -> Double {
  if tail_slot_ok(i) { self.out_r[i] } else { 0.0 }
}

///|
pub fn MoonglowTailPool::g(self : MoonglowTailPool, i : Int) -> Double {
  if tail_slot_ok(i) { self.out_g[i] } else { 0.0 }
}

///|
pub fn MoonglowTailPool::b(self : MoonglowTailPool, i : Int) -> Double {
  if tail_slot_ok(i) { self.out_b[i] } else { 0.0 }
}

///|
/// Brightness in `[0, 1]`; 0 means the slot is idle.
pub fn MoonglowTailPool::a(self : MoonglowTailPool, i : Int) -> Double {
  if tail_slot_ok(i) { self.out_a[i] } else { 0.0 }
}

///|
/// Emissive boost for the GLB shader (1.25 at the orb down to 0.55 at the tip).
pub fn MoonglowTailPool::glow(self : MoonglowTailPool, i : Int) -> Double {
  if tail_slot_ok(i) { self.out_glow[i] } else { 0.0 }
}

///|
/// Kept for callers of the first tail version: same value as `roll(i)`.
pub fn MoonglowTailPool::spin(self : MoonglowTailPool, i : Int) -> Double {
  self.roll(i)
}
