///|
pub const BODY_MODE_COUNT : Int = 12

///|
/// Acoustic body resonator presets modeling air cavities, plates, soundboards,
/// and bridge-hill resonances of physical instruments.
#derive(Debug, Eq)
pub(all) enum BodyPreset {
  FeltUprightPiano
  ConcertGrandBoard
  ClassicalGuitar
  CelloBody
  IntimateWoodBox
}

///|
/// Twelve-mode parallel zero-allocation acoustic body resonator with Mutable
/// Instruments Rings-style odd/even stereo radiation split (even modes -> L,
/// odd modes -> R) plus controlled dry/body blend and acoustic cross-bleed.
pub struct AcousticBodyResonator {
  priv sample_rate : Double
  priv mut preset : BodyPreset
  priv mut dry_mix : Double
  priv mut body_mix : Double
  priv mut stereo_bleed : Double
  priv mut thump_gain : Double
  priv dry_lp_coef : Double
  priv mut dry_lp_state : Double
  priv mode_freqs : FixedArray[Double]
  priv mode_qs : FixedArray[Double]
  priv mode_gains : FixedArray[Double]
  priv filters : FixedArray[ZdfSvf]
}

///|
pub fn AcousticBodyResonator::new(
  sample_rate? : Double = 48000.0,
  preset? : BodyPreset = BodyPreset::ClassicalGuitar,
  dry_mix? : Double = 0.34,
  body_mix? : Double = 0.72,
) -> AcousticBodyResonator {
  let sr = sanitize_sample_rate(sample_rate)
  let filters = FixedArray::makei(BODY_MODE_COUNT, _i => ZdfSvf::new())
  let dry_lp_coef = 1.0 - @math.exp(-TAU * 2400.0 / sr)
  let body : AcousticBodyResonator = {
    sample_rate: sr,
    preset,
    dry_mix: clamp_double(dry_mix, 0.0, 1.0),
    body_mix: clamp_double(body_mix, 0.0, 2.0),
    stereo_bleed: 0.18,
    thump_gain: 1.35,
    dry_lp_coef,
    dry_lp_state: 0.0,
    mode_freqs: FixedArray::make(BODY_MODE_COUNT, 200.0),
    mode_qs: FixedArray::make(BODY_MODE_COUNT, 6.0),
    mode_gains: FixedArray::make(BODY_MODE_COUNT, 0.0),
    filters,
  }
  body.load_preset(preset)
  body
}

///|
fn AcousticBodyResonator::apply_table(
  self : AcousticBodyResonator,
  freqs : FixedArray[Double],
  qs : FixedArray[Double],
  gains : FixedArray[Double],
) -> Unit {
  let sr = self.sample_rate
  for i in 0..<BODY_MODE_COUNT {
    let f = clamp_double(freqs[i], 35.0, sr * 0.44)
    let q = clamp_double(qs[i], 1.2, 32.0)
    let g = clamp_double(gains[i], 0.0, 4.0)
    self.mode_freqs[i] = f
    self.mode_qs[i] = q
    self.mode_gains[i] = g
    self.filters[i].set_freq_q(f, q, sr)
  }
}

///|
/// Configure all 12 modal body resonances for the selected acoustic instrument.
pub fn AcousticBodyResonator::load_preset(
  self : AcousticBodyResonator,
  preset : BodyPreset,
) -> Unit {
  self.preset = preset
  match preset {
    BodyPreset::ClassicalGuitar => {
      // Helmholtz A0 (~98 Hz), main top plate T1 (~210 Hz), back/bout modes,
      // and acoustic bridge hill (~2.3-2.6 kHz).
      let freqs : FixedArray[Double] = [
        98.0, 210.0, 345.0, 430.0, 560.0, 725.0,
        960.0, 1290.0, 1740.0, 2320.0, 2640.0, 3680.0,
      ]
      let qs : FixedArray[Double] = [
        7.5, 9.0, 7.0, 8.0, 6.5, 6.0,
        5.5, 5.0, 4.8, 4.5, 4.2, 3.8,
      ]
      let gains : FixedArray[Double] = [
        1.45, 1.65, 1.15, 1.10, 0.95, 0.88,
        0.82, 0.78, 0.85, 1.35, 1.18, 0.72,
      ]
      self.apply_table(freqs, qs, gains)
    }
    BodyPreset::FeltUprightPiano => {
      // Warm upright spruce soundboard ribs + felt cabinet air modes.
      let freqs : FixedArray[Double] = [
        82.0, 142.0, 224.0, 336.0, 482.0, 675.0,
        940.0, 1320.0, 1780.0, 2340.0, 3050.0, 4120.0,
      ]
      let qs : FixedArray[Double] = [
        6.5, 7.5, 8.0, 7.0, 6.5, 6.0,
        5.2, 4.8, 4.2, 3.8, 3.4, 3.0,
      ]
      let gains : FixedArray[Double] = [
        1.55, 1.50, 1.40, 1.25, 1.10, 0.95,
        0.85, 0.76, 0.68, 0.58, 0.48, 0.36,
      ]
      self.apply_table(freqs, qs, gains)
    }
    BodyPreset::ConcertGrandBoard => {
      // Wide concert grand spruce soundboard + duplex brilliance region.
      let freqs : FixedArray[Double] = [
        70.0, 126.0, 196.0, 292.0, 425.0, 615.0,
        890.0, 1280.0, 1840.0, 2560.0, 3580.0, 4950.0,
      ]
      let qs : FixedArray[Double] = [
        7.0, 8.5, 8.5, 7.5, 7.0, 6.2,
        5.8, 5.4, 5.0, 4.6, 4.0, 3.6,
      ]
      let gains : FixedArray[Double] = [
        1.45, 1.55, 1.45, 1.30, 1.15, 1.05,
        0.96, 0.92, 0.98, 1.12, 0.90, 0.72,
      ]
      self.apply_table(freqs, qs, gains)
    }
    BodyPreset::CelloBody => {
      // Cello Helmholtz A0 (~65 Hz), main wood B1- (~122 Hz), B1+ (~172 Hz),
      // singing cello formant (~1.1-1.6 kHz), and bridge hill (~2.2 kHz).
      let freqs : FixedArray[Double] = [
        65.0, 122.0, 172.0, 238.0, 342.0, 478.0,
        650.0, 895.0, 1185.0, 1590.0, 2180.0, 3150.0,
      ]
      let qs : FixedArray[Double] = [
        8.5, 9.5, 9.0, 7.5, 6.8, 6.2,
        5.8, 5.5, 5.2, 4.8, 4.4, 3.8,
      ]
      let gains : FixedArray[Double] = [
        1.55, 1.70, 1.60, 1.25, 1.12, 1.00,
        0.94, 0.96, 1.22, 1.16, 1.08, 0.68,
      ]
      self.apply_table(freqs, qs, gains)
    }
    BodyPreset::IntimateWoodBox => {
      // Compact wood chamber (lute/kalimba/cajon) with woody mid peaks.
      let freqs : FixedArray[Double] = [
        118.0, 245.0, 392.0, 545.0, 765.0, 1055.0,
        1420.0, 1890.0, 2460.0, 3180.0, 4050.0, 5200.0,
      ]
      let qs : FixedArray[Double] = [
        7.0, 8.0, 7.2, 6.5, 6.0, 5.4,
        5.0, 4.5, 4.0, 3.6, 3.2, 2.8,
      ]
      let gains : FixedArray[Double] = [
        1.40, 1.55, 1.30, 1.15, 1.00, 0.90,
        0.82, 0.78, 0.72, 0.62, 0.50, 0.38,
      ]
      self.apply_table(freqs, qs, gains)
    }
  }
}

///|
pub fn AcousticBodyResonator::set_blend(
  self : AcousticBodyResonator,
  dry_mix : Double,
  body_mix : Double,
) -> Unit {
  self.dry_mix = clamp_double(dry_mix, 0.0, 1.0)
  self.body_mix = clamp_double(body_mix, 0.0, 2.0)
}

///|
pub fn AcousticBodyResonator::set_stereo_bleed(
  self : AcousticBodyResonator,
  bleed : Double,
) -> Unit {
  self.stereo_bleed = clamp_double(bleed, 0.0, 0.45)
}

///|
pub fn AcousticBodyResonator::set_thump_gain(
  self : AcousticBodyResonator,
  gain : Double,
) -> Unit {
  self.thump_gain = clamp_double(gain, 0.0, 4.0)
}

///|
pub fn AcousticBodyResonator::reset(self : AcousticBodyResonator) -> Unit {
  self.dry_lp_state = 0.0
  for i in 0..<BODY_MODE_COUNT {
    self.filters[i].reset()
  }
}

///|
/// Process one mono string sample plus an optional mechanical body-thump feed
/// (e.g. FeltHammer 70-180 Hz keybed knock) into stereo `(L, R)`.
/// Strictly zero heap allocations.
pub fn AcousticBodyResonator::tick_with_thump(
  self : AcousticBodyResonator,
  in_mono : Double,
  body_thump : Double,
) -> (Double, Double) {
  let dry = sanitize_finite(in_mono)
  let thump = sanitize_finite(body_thump) * self.thump_gain
  let drive = dry + thump

  let mut sum_even = 0.0
  let mut sum_odd = 0.0
  for i in 0..<BODY_MODE_COUNT {
    // Normalize ZdfSvf bandpass peak (which scales as Q) by 1/Q so mode_gains[i]
    // directly sets the modal formant peak amplitude without Q-dependent blowup.
    // Alternating dipole sign on higher plate modes models physical Chladni radiation
    // across nodal lines and prevents overlapping bandpass skirts from collapsing to mono.
    let bp = self.filters[i].tick_bp(drive) / self.mode_qs[i]
    let dipole = if i % 4 >= 2 { -1.0 } else { 1.0 }
    let weighted = bp * self.mode_gains[i] * dipole
    if i % 2 == 0 {
      sum_even = sum_even + weighted
    } else {
      sum_odd = sum_odd + weighted
    }
  }

  let scale = self.body_mix
  let bleed = self.stereo_bleed
  let body_l = (sum_even + bleed * sum_odd) * scale
  let body_r = (sum_odd + bleed * sum_even) * scale
  // Wood-bridge lowpass on direct dry path prevents unrealistic ultrasonic fizz
  self.dry_lp_state = sanitize_finite(
    self.dry_lp_state + self.dry_lp_coef * (dry - self.dry_lp_state),
  )
  let dry_out = self.dry_lp_state * self.dry_mix
  // Pass low-frequency mechanical thump directly into stereo floor as well
  let thump_direct = thump * 0.25
  (
    sanitize_finite(dry_out + body_l + thump_direct),
    sanitize_finite(dry_out + body_r + thump_direct),
  )
}

///|
/// Process one mono sample through the 12-mode odd/even stereo body resonator.
pub fn AcousticBodyResonator::tick(
  self : AcousticBodyResonator,
  in_mono : Double,
) -> (Double, Double) {
  self.tick_with_thump(in_mono, 0.0)
}

///|
/// Zero-allocation stereo block processing.
pub fn AcousticBodyResonator::render_block(
  self : AcousticBodyResonator,
  in_mono : FixedArray[Double],
  out_l : FixedArray[Double],
  out_r : FixedArray[Double],
  frames : Int,
) -> Unit {
  let mut n = frames
  if in_mono.length() < n {
    n = in_mono.length()
  }
  if out_l.length() < n {
    n = out_l.length()
  }
  if out_r.length() < n {
    n = out_r.length()
  }
  if n <= 0 {
    return
  }
  for i in 0..<n {
    let (l, r) = self.tick(in_mono[i])
    out_l[i] = l
    out_r[i] = r
  }
}

///|
pub fn AcousticBodyResonator::preset(self : AcousticBodyResonator) -> BodyPreset {
  self.preset
}

///|
pub fn AcousticBodyResonator::mode_freq(
  self : AcousticBodyResonator,
  idx : Int,
) -> Double {
  if idx < 0 || idx >= BODY_MODE_COUNT {
    0.0
  } else {
    self.mode_freqs[idx]
  }
}

///|
pub fn AcousticBodyResonator::mode_count(self : AcousticBodyResonator) -> Int {
  self.filters.length()
}
