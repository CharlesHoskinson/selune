///|
/// Authentic Roland JP-8000 7-oscillator Supersaw detune offsets (Adam Szabo, 2010 Table 1).
pub const JP8000_VOICES : Int = 7

///|
/// Evaluates Szabo's 11th-order JP-8000 detune scaling polynomial on `detune in [0.0, 1.0]`.
pub fn jp8000_detune_curve(detune : Double) -> Double {
  let x = clamp_double(detune, 0.0, 1.0)
  if x <= 0.0 {
    return 0.0
  }
  // Horner evaluation of Szabo (2010) p.18 11th-order fit.
  let mut y = 10028.7312891634
  y = y * x - 50818.8652045924
  y = y * x + 111363.4808729368
  y = y * x - 138150.6761080548
  y = y * x + 106649.6679158292
  y = y * x - 53046.9642751875
  y = y * x + 17019.9518580080
  y = y * x - 3425.0836591318
  y = y * x + 404.2703938388
  y = y * x - 24.1878824391
  y = y * x + 0.6717417634
  y = y * x + 0.0030115596
  clamp_double(y, 0.0, 1.0)
}

///|
/// Szabo (2010) p.21 JP-8000 center oscillator linear gain curve on `mix in [0.0, 1.0]`.
pub fn jp8000_center_gain(mix : Double) -> Double {
  let x = clamp_double(mix, 0.0, 1.0)
  clamp_double(-0.55366 * x + 0.99785, 0.0, 1.0)
}

///|
/// Szabo (2010) p.21 JP-8000 side oscillator parabolic gain curve on `mix in [0.0, 1.0]`.
pub fn jp8000_side_gain(mix : Double) -> Double {
  let x = clamp_double(mix, 0.0, 1.0)
  clamp_double(-0.73764 * x * x + 1.2841 * x + 0.044372, 0.0, 1.0)
}

///|
/// Returns the 7 exact JP-8000 frequency ratios `1 + offset[i] * curve(detune)`.
pub fn jp8000_detune_ratios(detune : Double) -> FixedArray[Double] {
  let offsets : FixedArray[Double] = [
    -0.11002313, -0.06288439, -0.01952356, 0.0, 0.01991221, 0.06216538, 0.10745242,
  ]
  let scale = jp8000_detune_curve(detune)
  let ratios = FixedArray::make(JP8000_VOICES, 1.0)
  for i = 0; i < JP8000_VOICES; i = i + 1 {
    ratios[i] = 1.0 + offsets[i] * scale
  }
  ratios
}

///|
/// Authentic Roland JP-8000 7-voice band-limited Supersaw with Szabo asymmetric detune,
/// center/side mix curves, equal-power stereo spread, and fundamental-tracking high-pass filter.
pub struct Supersaw {
  phases : FixedArray[Double]
  offsets : FixedArray[Double]
  pan_l : FixedArray[Double]
  pan_r : FixedArray[Double]
  mut detune : Double
  mut mix : Double
  mut spread : Double
  mut hpf_x1_l : Double
  mut hpf_y1_l : Double
  mut hpf_x1_r : Double
  mut hpf_y1_r : Double
}

///|
pub fn Supersaw::new(
  detune? : Double = 0.5,
  mix? : Double = 0.75,
  spread? : Double = 0.7,
  seed? : UInt = 0x9E3779B9U,
) -> Supersaw {
  let rng = Rng::new(seed)
  let phases = FixedArray::make(JP8000_VOICES, 0.0)
  for i = 0; i < JP8000_VOICES; i = i + 1 {
    phases[i] = rng.unipolar()
  }
  let offsets : FixedArray[Double] = [
    -0.11002313, -0.06288439, -0.01952356, 0.0, 0.01991221, 0.06216538, 0.10745242,
  ]
  let pan_l = FixedArray::make(JP8000_VOICES, 0.7071067811865476)
  let pan_r = FixedArray::make(JP8000_VOICES, 0.7071067811865476)
  let s : Supersaw = {
    phases,
    offsets,
    pan_l,
    pan_r,
    detune: clamp_double(detune, 0.0, 1.0),
    mix: clamp_double(mix, 0.0, 1.0),
    spread: clamp_double(spread, 0.0, 1.0),
    hpf_x1_l: 0.0,
    hpf_y1_l: 0.0,
    hpf_x1_r: 0.0,
    hpf_y1_r: 0.0,
  }
  s.update_pans()
  s
}

///|
fn Supersaw::update_pans(self : Supersaw) -> Unit {
  // Pan positions symmetric across [-1, 1] with center voice (index 3) dead center.
  for i = 0; i < JP8000_VOICES; i = i + 1 {
    let pos = (i - 3).to_double() / 3.0 * self.spread
    let angle = (pos + 1.0) * (PI * 0.25)
    self.pan_l[i] = @math.cos(angle)
    self.pan_r[i] = @math.sin(angle)
  }
}

///|
pub fn Supersaw::set_detune(self : Supersaw, detune : Double) -> Unit {
  self.detune = clamp_double(detune, 0.0, 1.0)
}

///|
pub fn Supersaw::set_mix(self : Supersaw, mix : Double) -> Unit {
  self.mix = clamp_double(mix, 0.0, 1.0)
}

///|
pub fn Supersaw::set_spread(self : Supersaw, spread : Double) -> Unit {
  self.spread = clamp_double(spread, 0.0, 1.0)
  self.update_pans()
}

///|
/// Computes stereo pair `(left, right)` using 7 band-limited PolyBLEP4 saws followed
/// by a 1-pole fundamental-tracking high-pass filter cutting sub-fundamental rumble.
pub fn Supersaw::tick_stereo(
  self : Supersaw,
  freq_hz : Double,
  sample_rate : Double,
) -> (Double, Double) {
  if sample_rate <= 0.0 || sample_rate.is_nan() || freq_hz.is_nan() {
    return (0.0, 0.0)
  }
  let base_dt = freq_hz / sample_rate
  let det_scale = jp8000_detune_curve(self.detune)
  let c_gain = jp8000_center_gain(self.mix)
  let s_gain = jp8000_side_gain(self.mix)
  // RMS normalization keeps level consistent across mix sweeps.
  let norm = 1.0 / (c_gain * c_gain + 6.0 * s_gain * s_gain).sqrt()
  let mut sum_l = 0.0
  let mut sum_r = 0.0
  for i = 0; i < JP8000_VOICES; i = i + 1 {
    let ratio = 1.0 + self.offsets[i] * det_scale
    let dt = clamp_double(base_dt * ratio, -MAX_NORM_FREQ, MAX_NORM_FREQ)
    let p = self.phases[i]
    let g = if i == 3 { c_gain } else { s_gain }
    let v = polyblep_saw_sample(p, dt) * g * norm
    self.phases[i] = wrap_phase(p + dt)
    sum_l = sum_l + v * self.pan_l[i]
    sum_r = sum_r + v * self.pan_r[i]
  }
  // Fundamental-tracking 1-pole HPF tuned slightly below f0 (0.85 * f0) to clean
  // sub-fundamental beating/aliasing while preserving full fundamental body.
  let fc = clamp_double(freq_hz.abs() * 0.85, 15.0, sample_rate * 0.4)
  let rc = 1.0 / (TAU * fc)
  let dt_s = 1.0 / sample_rate
  let alpha = rc / (rc + dt_s)
  let y_l = alpha * (self.hpf_y1_l + sum_l - self.hpf_x1_l)
  let y_r = alpha * (self.hpf_y1_r + sum_r - self.hpf_x1_r)
  self.hpf_x1_l = sum_l
  self.hpf_y1_l = y_l
  self.hpf_x1_r = sum_r
  self.hpf_y1_r = y_r
  (y_l, y_r)
}

///|
/// Mono sum of the 7-voice JP-8000 Supersaw.
pub fn Supersaw::tick(
  self : Supersaw,
  freq_hz : Double,
  sample_rate : Double,
) -> Double {
  let (l, r) = self.tick_stereo(freq_hz, sample_rate)
  (l + r) * 0.7071067811865476
}

///|
/// Allocation-free stereo block renderer.
pub fn Supersaw::render_block(
  self : Supersaw,
  freq_hz : Double,
  sample_rate : Double,
  out_l : FixedArray[Double],
  out_r : FixedArray[Double],
  frames : Int,
) -> Unit {
  let max_buf = if out_l.length() < out_r.length() {
    out_l.length()
  } else {
    out_r.length()
  }
  let n = if frames < max_buf { frames } else { max_buf }
  for i = 0; i < n; i = i + 1 {
    let (l, r) = self.tick_stereo(freq_hz, sample_rate)
    out_l[i] = l
    out_r[i] = r
  }
}
