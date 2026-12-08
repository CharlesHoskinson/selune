///|
/// Output response mode for the Cytomic/Zavalishin TPT State-Variable Filter.
#derive(Debug, Eq)
pub(all) enum SvfMode {
  Lowpass
  Highpass
  Bandpass
  Notch
  Peak
  Allpass
  Bell
  LowShelf
  HighShelf
  /// Continuous morph: 0.0 = Lowpass, 0.5 = Bandpass, 1.0 = Highpass.
  Morph(pos~ : Double)
}

///|
/// Simultaneous outputs produced in one tick of `ZdfSvf`.
#derive(Debug, Eq)
pub(all) struct SvfFrame {
  low : Double
  band : Double
  high : Double
  notch : Double
  peak : Double
  bell : Double
}

///|
/// Immutable trapezoidal-integrator coefficients for `ZdfSvf`.
#derive(Debug, Eq)
pub(all) struct SvfCoef {
  g : Double
  k : Double
  a1 : Double
  a2 : Double
  a3 : Double
  bell_amp : Double
}

///|
/// Builds trapezoidal SVF coefficients from cutoff frequency, Q, sample rate, and optional bell gain in dB.
pub fn SvfCoef::new(
  hz : Double,
  q : Double,
  sr : Double,
  bell_gain_db? : Double = 0.0,
) -> SvfCoef {
  let g = prewarp(hz, sr)
  let safe_q = sanitize_range(q, 0.05, 50.0, 0.7071067811865476)
  let safe_db = sanitize_range(bell_gain_db, -24.0, 24.0, 0.0)
  let bell_amp = @math.pow(10.0, safe_db / 40.0)
  SvfCoef::from_g(g, safe_q, bell_amp~)
}

///|
/// Builds trapezoidal SVF coefficients directly from prewarped `g`, `q`, and linear amplitude `bell_amp`.
pub fn SvfCoef::from_g(
  g : Double,
  q : Double,
  bell_amp? : Double = 1.0,
) -> SvfCoef {
  let safe_g = sanitize_range(g, 1.0e-6, 100.0, 0.1)
  let safe_q = sanitize_range(q, 0.05, 50.0, 0.7071067811865476)
  let safe_amp = sanitize_range(bell_amp, 0.0625, 16.0, 1.0)
  let k = 1.0 / safe_q
  let a1 = 1.0 / (1.0 + safe_g * (safe_g + k))
  let a2 = safe_g * a1
  let a3 = safe_g * a2
  { g: safe_g, k, a1, a2, a3, bell_amp: safe_amp }
}

///|
/// Zavalishin TPT / Cytomic Zero-Delay Feedback State-Variable Filter.
pub struct ZdfSvf {
  priv mut ic1 : Double
  priv mut ic2 : Double
  priv sr : Double
  priv mut cutoff_hz : Double
  priv mut q : Double
  priv mut bell_gain_db : Double
  priv mut mode : SvfMode
  priv mut ota_drive : Double
  priv mut coef : SvfCoef
}

///|
/// Creates a new `ZdfSvf` initialized to zero integrator state.
pub fn ZdfSvf::new(
  sr? : Double = 48000.0,
  cutoff_hz? : Double = 1000.0,
  q? : Double = 0.7071067811865476,
  mode? : SvfMode = Lowpass,
  bell_gain_db? : Double = 0.0,
  ota_drive? : Double = 0.0,
) -> ZdfSvf {
  let safe_sr = sanitize_sample_rate(sr)
  let safe_hz = sanitize_cutoff(cutoff_hz, safe_sr)
  let safe_q = sanitize_range(q, 0.05, 50.0, 0.7071067811865476)
  let safe_db = sanitize_range(bell_gain_db, -24.0, 24.0, 0.0)
  let safe_drive = sanitize_range(ota_drive, 0.0, 10.0, 0.0)
  let coef = compute_svf_coef(safe_hz, safe_q, safe_sr, mode, safe_db)
  {
    ic1: 0.0,
    ic2: 0.0,
    sr: safe_sr,
    cutoff_hz: safe_hz,
    q: safe_q,
    bell_gain_db: safe_db,
    mode,
    ota_drive: safe_drive,
    coef,
  }
}

///|
fn compute_svf_coef(
  hz : Double,
  q : Double,
  sr : Double,
  mode : SvfMode,
  bell_gain_db : Double,
) -> SvfCoef {
  let base_g = prewarp(hz, sr)
  let bell_amp = @math.pow(10.0, bell_gain_db / 40.0)
  let eff_g = match mode {
    LowShelf => base_g / bell_amp.sqrt()
    HighShelf => base_g * bell_amp.sqrt()
    _ => base_g
  }
  let eff_q = match mode {
    Bell => q * bell_amp
    _ => q
  }
  SvfCoef::from_g(eff_g, eff_q, bell_amp~)
}

///|
/// Clears both trapezoidal integrator states to exact 0.0.
pub fn ZdfSvf::reset(self : ZdfSvf) -> Unit {
  self.ic1 = 0.0
  self.ic2 = 0.0
}

///|
/// Flushes subnormal integrator states (`|s| < 1e-18`) to exact 0.0.
pub fn ZdfSvf::flush(self : ZdfSvf) -> Unit {
  self.ic1 = flush_subnormal(self.ic1)
  self.ic2 = flush_subnormal(self.ic2)
}

///|
/// Returns the current `(ic1, ic2)` integrator state pair for diagnostics and verification.
pub fn ZdfSvf::states(self : ZdfSvf) -> (Double, Double) {
  (self.ic1, self.ic2)
}

///|
/// Returns the active coefficient bundle.
pub fn ZdfSvf::coef(self : ZdfSvf) -> SvfCoef {
  self.coef
}

///|
/// Updates cutoff, Q, mode, bell gain, or OTA drive cleanly without resetting state.
pub fn ZdfSvf::set_params(
  self : ZdfSvf,
  cutoff_hz~ : Double,
  q? : Double,
  mode? : SvfMode,
  bell_gain_db? : Double,
  ota_drive? : Double,
) -> Unit {
  self.cutoff_hz = sanitize_cutoff(cutoff_hz, self.sr)
  match q {
    Some(v) => self.q = sanitize_range(v, 0.05, 50.0, self.q)
    None => ()
  }
  match mode {
    Some(m) => self.mode = m
    None => ()
  }
  match bell_gain_db {
    Some(db) => self.bell_gain_db = sanitize_range(db, -24.0, 24.0, self.bell_gain_db)
    None => ()
  }
  match ota_drive {
    Some(d) => self.ota_drive = sanitize_range(d, 0.0, 10.0, self.ota_drive)
    None => ()
  }
  self.coef = compute_svf_coef(
    self.cutoff_hz,
    self.q,
    self.sr,
    self.mode,
    self.bell_gain_db,
  )
}

///|
/// Advances one sample and returns simultaneous `(low, band, high, notch, peak, bell)` outputs.
pub fn ZdfSvf::tick_all(self : ZdfSvf, x : Double) -> SvfFrame {
  let c = self.coef
  let raw_x = sanitize_sample(x)
  let x0 = if self.ota_drive > 0.0 {
    let d = 1.0 + self.ota_drive
    @math.tanh(raw_x * d) / @math.tanh(d)
  } else {
    raw_x
  }
  let v3 = x0 - self.ic2
  let v1 = c.a1 * self.ic1 + c.a2 * v3
  let v2 = self.ic2 + c.a2 * self.ic1 + c.a3 * v3
  let next_ic1 = 2.0 * v1 - self.ic1
  let next_ic2 = 2.0 * v2 - self.ic2
  if self.ota_drive > 0.0 {
    self.ic1 = 4.0 * @math.tanh(next_ic1 * 0.25)
    self.ic2 = 4.0 * @math.tanh(next_ic2 * 0.25)
  } else {
    self.ic1 = next_ic1
    self.ic2 = next_ic2
  }
  let low = v2
  let band_raw = v1
  let band = c.k * v1
  let high = x0 - band - v2
  let notch = x0 - band
  let peak = x0 - band - 2.0 * v2
  let a2_gain = c.bell_amp * c.bell_amp
  let bell = x0 + c.k * (a2_gain - 1.0) * band_raw
  { low, band, high, notch, peak, bell }
}

///|
/// Advances one sample and returns the output selected by `self.mode`.
pub fn ZdfSvf::tick(self : ZdfSvf, x : Double) -> Double {
  let c = self.coef
  let frame = self.tick_all(x)
  match self.mode {
    Lowpass => frame.low
    Highpass => frame.high
    Bandpass => frame.band
    Notch => frame.notch
    Peak => frame.peak
    Allpass => frame.notch - frame.band
    Bell => frame.bell
    LowShelf => {
      let a = c.bell_amp
      let x0 = frame.high + frame.band + frame.low
      let v1 = frame.band / c.k
      x0 + c.k * (a - 1.0) * v1 + (a * a - 1.0) * frame.low
    }
    HighShelf => {
      let a = c.bell_amp
      let a2 = a * a
      let x0 = frame.high + frame.band + frame.low
      let v1 = frame.band / c.k
      a2 * x0 + c.k * (1.0 - a) * a * v1 + (1.0 - a2) * frame.low
    }
    Morph(pos~) => {
      let p = sanitize_range(pos, 0.0, 1.0, 0.0)
      if p <= 0.5 {
        let t = p * 2.0
        frame.low * (1.0 - t) + frame.band * t
      } else {
        let t = (p - 0.5) * 2.0
        frame.band * (1.0 - t) + frame.high * t
      }
    }
  }
}

///|
/// Audio-rate per-sample cutoff/Q modulation tick using exact trapezoidal coefficient update.
pub fn ZdfSvf::tick_fm(
  self : ZdfSvf,
  x : Double,
  cutoff_hz~ : Double,
  q? : Double,
) -> Double {
  let next_q = match q {
    Some(v) => sanitize_range(v, 0.05, 50.0, self.q)
    None => self.q
  }
  self.q = next_q
  self.cutoff_hz = sanitize_cutoff(cutoff_hz, self.sr)
  self.coef = compute_svf_coef(
    self.cutoff_hz,
    self.q,
    self.sr,
    self.mode,
    self.bell_gain_db,
  )
  self.tick(x)
}

///|
/// Processes an audio block in place and flushes subnormal integrator states after the block.
pub fn ZdfSvf::process_block(self : ZdfSvf, buf : FixedArray[Double]) -> Unit {
  let n = buf.length()
  for i in 0..<n {
    buf[i] = self.tick(buf[i])
  }
  self.flush()
}

///|
/// Processes an audio block with per-sample audio-rate cutoff modulation and flushes subnormals.
pub fn ZdfSvf::process_block_fm(
  self : ZdfSvf,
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
