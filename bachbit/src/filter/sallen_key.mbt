///|
/// Filter response mode for the Korg MS-20 / K35 Sallen-Key ZDF filter.
#derive(Debug, Eq)
pub(all) enum SallenKeyMode {
  Lowpass
  Highpass
}

///|
/// Nonlinear 2-pole Korg MS-20 / K35 style Sallen-Key ZDF filter with diode/tanh
/// clipping inside the positive-feedback loop.
pub struct SallenKey {
  priv mut s1 : Double
  priv mut s2 : Double
  priv mut s3 : Double
  priv sr : Double
  priv mut cutoff_hz : Double
  priv mut big_g : Double
  priv mut gp1 : Double
  priv mut k : Double
  priv mut alpha : Double
  priv mut drive : Double
  priv mut mode : SallenKeyMode
}

///|
/// Creates a new `SallenKey` filter with zeroed integrator states.
/// `resonance` is normalized in `[0.0, 1.0]` and mapped internally to K35 feedback `k in [0.01, 2.0]`.
pub fn SallenKey::new(
  sr? : Double = 48000.0,
  cutoff_hz? : Double = 1000.0,
  resonance? : Double = 0.0,
  drive? : Double = 1.0,
  mode? : SallenKeyMode = Lowpass,
) -> SallenKey {
  let safe_sr = sanitize_sample_rate(sr)
  let safe_hz = sanitize_cutoff(cutoff_hz, safe_sr)
  let safe_res = sanitize_range(resonance, 0.0, 1.0, 0.0)
  let safe_drive = sanitize_range(drive, 0.0, 10.0, 1.0)
  let g = prewarp(safe_hz, safe_sr)
  let gp1 = 1.0 + g
  let big_g = g / gp1
  let k = 0.01 + safe_res * 1.99
  let alpha = 1.0 / (1.0 - k * big_g + k * big_g * big_g)
  {
    s1: 0.0,
    s2: 0.0,
    s3: 0.0,
    sr: safe_sr,
    cutoff_hz: safe_hz,
    big_g,
    gp1,
    k,
    alpha,
    drive: safe_drive,
    mode,
  }
}

///|
/// Resets all 3 TPT integrator states to exact 0.0.
pub fn SallenKey::reset(self : SallenKey) -> Unit {
  self.s1 = 0.0
  self.s2 = 0.0
  self.s3 = 0.0
}

///|
/// Flushes subnormal integrator states (`|s| < 1e-18`) to exact 0.0.
pub fn SallenKey::flush(self : SallenKey) -> Unit {
  self.s1 = flush_subnormal(self.s1)
  self.s2 = flush_subnormal(self.s2)
  self.s3 = flush_subnormal(self.s3)
}

///|
/// Returns the `(s1, s2, s3)` integrator states for inspection and verification.
pub fn SallenKey::states(self : SallenKey) -> (Double, Double, Double) {
  (self.s1, self.s2, self.s3)
}

///|
/// Updates cutoff frequency, resonance `[0.0, 1.0]`, saturation drive, or mode.
pub fn SallenKey::set_params(
  self : SallenKey,
  cutoff_hz~ : Double,
  resonance? : Double,
  drive? : Double,
  mode? : SallenKeyMode,
) -> Unit {
  self.cutoff_hz = sanitize_cutoff(cutoff_hz, self.sr)
  match resonance {
    Some(r) => {
      let safe_res = sanitize_range(r, 0.0, 1.0, (self.k - 0.01) / 1.99)
      self.k = 0.01 + safe_res * 1.99
    }
    None => ()
  }
  match drive {
    Some(d) => self.drive = sanitize_range(d, 0.0, 10.0, self.drive)
    None => ()
  }
  match mode {
    Some(m) => self.mode = m
    None => ()
  }
  let g = prewarp(self.cutoff_hz, self.sr)
  self.gp1 = 1.0 + g
  self.big_g = g / self.gp1
  self.alpha = 1.0 / (1.0 - self.k * self.big_g + self.k * self.big_g * self.big_g)
}

///|
/// Asymmetric MS-20 diode/tanh feedback clipper preserving small-signal unity slope.
fn k35_diode_clip(u : Double, drive : Double) -> Double {
  if drive <= 0.0 {
    // Gentle safety ceiling even at zero explicit drive
    2.5 * @math.tanh(u * 0.4)
  } else {
    let sat = 1.0 + drive
    let asym = u + 0.08 * u * u / (1.0 + u.abs())
    @math.tanh(asym * sat) / @math.tanh(sat)
  }
}

///|
/// Advances one sample through the Korg MS-20 / K35 Sallen-Key ZDF filter.
pub fn SallenKey::tick(self : SallenKey, x : Double) -> Double {
  let x0 = sanitize_sample(x)
  let big_g = self.big_g
  let gp1 = self.gp1
  let k = self.k
  match self.mode {
    Lowpass => {
      // Stage 1: TPT 1-pole LP on input
      let v1 = (x0 - self.s1) * big_g
      let y1 = v1 + self.s1
      self.s1 = y1 + v1

      // ZDF positive feedback solve across LP2 (s2) and HP1 (s3)
      let lb = (k - k * big_g) / gp1
      let hb = -1.0 / gp1
      let s35 = lb * self.s2 + hb * self.s3
      let u_clean = self.alpha * (y1 + s35)
      let u = k35_diode_clip(u_clean, self.drive)

      // Stage 2: TPT 1-pole LP
      let v2 = (u - self.s2) * big_g
      let y2 = v2 + self.s2
      self.s2 = y2 + v2

      // Feedback stage: TPT 1-pole HP fed by k * y2
      let fb_in = k * y2
      let v3 = (fb_in - self.s3) * big_g
      let lp3 = v3 + self.s3
      self.s3 = lp3 + v3
      y2
    }
    Highpass => {
      // Stage 1: TPT 1-pole HP on input
      let v1 = (x0 - self.s1) * big_g
      let lp1 = v1 + self.s1
      self.s1 = lp1 + v1
      let y1 = x0 - lp1

      // ZDF positive feedback solve across HP2 (s2) and LP1 (s3)
      let lb = 1.0 / gp1
      let hb = -big_g / gp1
      let s35 = hb * self.s2 + lb * self.s3
      let u_clean = self.alpha * (y1 + s35)
      let u = k35_diode_clip(u_clean, self.drive)

      // Stage 2: TPT 1-pole HP
      let v2 = (u - self.s2) * big_g
      let lp2 = v2 + self.s2
      self.s2 = lp2 + v2
      let y2 = u - lp2

      // Feedback stage: TPT 1-pole LP fed by k * y2
      let fb_in = k * y2
      let v3 = (fb_in - self.s3) * big_g
      let lp3 = v3 + self.s3
      self.s3 = lp3 + v3
      y2
    }
  }
}

///|
/// Audio-rate cutoff/resonance modulation tick for `SallenKey`.
pub fn SallenKey::tick_fm(
  self : SallenKey,
  x : Double,
  cutoff_hz~ : Double,
  resonance? : Double,
) -> Double {
  self.set_params(cutoff_hz~, resonance?)
  self.tick(x)
}

///|
/// Processes an audio block in place and flushes subnormal integrator states after the block.
pub fn SallenKey::process_block(
  self : SallenKey,
  buf : FixedArray[Double],
) -> Unit {
  let n = buf.length()
  for i in 0..<n {
    buf[i] = self.tick(buf[i])
  }
  self.flush()
}

///|
/// Processes an audio block with audio-rate cutoff modulation and flushes subnormals.
pub fn SallenKey::process_block_fm(
  self : SallenKey,
  buf : FixedArray[Double],
  cutoff_hz : FixedArray[Double],
) -> Unit {
  let n = buf.length()
  let m = cutoff_hz.length()
  for i in 0..<n {
    let hz = if i < m { cutoff_hz[i] } else { self.cutoff_hz }
    buf[i] = self.tick_fm(buf[i], cutoff_hz=hz)
  }
  self.flush()
}
