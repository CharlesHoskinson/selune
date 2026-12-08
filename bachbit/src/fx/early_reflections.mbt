///|
/// Acoustic room presets governing tap times, wall absorption, and early-reflection decay.
#derive(Debug, Eq)
pub(all) enum RoomSpacePreset {
  StudioBooth
  LivingRoomWood
  ConcertHall
}

///|
/// 8-tap stereo image-source early-reflection matrix (`4.7..37.5 ms` base ConcertHall span,
/// alternating L/R polarity, HF air damping). All delay lines and tap arrays are preallocated
/// for zero-allocation per-sample `tick()` execution.
pub struct EarlyReflections {
  priv preset : RoomSpacePreset
  priv line_l : DelayLine
  priv line_r : DelayLine
  priv taps_l : FixedArray[Double]
  priv taps_r : FixedArray[Double]
  priv gains_l : FixedArray[Double]
  priv gains_r : FixedArray[Double]
  priv damp_coeff : Double
  priv mut lp_l : Double
  priv mut lp_r : Double
  priv mut mix : Double
}

///|
/// Construct a preallocated 8-tap stereo early-reflection processor.
pub fn EarlyReflections::new(
  sample_rate : Double,
  preset? : RoomSpacePreset = LivingRoomWood,
  mix? : Double = 0.35,
) -> EarlyReflections raise FxError {
  guard sample_rate > 0.0 && sample_rate.is_finite() else {
    raise InvalidSampleRate(sr=sample_rate)
  }
  let (time_scale, decay_base, air_hz) = match preset {
    StudioBooth => (0.45, 0.68, 8800.0)
    LivingRoomWood => (0.72, 0.78, 6600.0)
    ConcertHall => (1.0, 0.85, 5400.0)
  }
  // 8 mutually incommensurate image-source wall taps spanning 4.7..37.5 ms at scale 1.0
  let base_ms : FixedArray[Double] = [
    4.7, 7.9, 11.3, 15.8, 20.9, 25.7, 31.4, 37.5,
  ]
  // Slight stereo wall asymmetry (0.4..1.3 ms) prevents mono comb collapse
  let r_offset_ms : FixedArray[Double] = [
    0.4, -0.5, 0.7, -0.8, 0.9, -1.1, 1.2, -0.6,
  ]
  let max_samples = (42.0 * time_scale * 0.001 * sample_rate).ceil().to_int() + 16
  let line_l = DelayLine::new(if max_samples < 32 { 32 } else { max_samples })
  let line_r = DelayLine::new(if max_samples < 32 { 32 } else { max_samples })
  let taps_l = FixedArray::make(8, 1.0)
  let taps_r = FixedArray::make(8, 1.0)
  let gains_l = FixedArray::make(8, 0.0)
  let gains_r = FixedArray::make(8, 0.0)
  let max_d = (line_l.capacity() - 4).to_double()
  let mut norm_sq = 0.0
  for k in 0..<8 {
    let tl = clamp_double(
      base_ms[k] * time_scale * 0.001 * sample_rate,
      1.0,
      max_d,
    )
    let tr = clamp_double(
      (base_ms[k] + r_offset_ms[k]) * time_scale * 0.001 * sample_rate,
      1.0,
      max_d,
    )
    taps_l[k] = tl
    taps_r[k] = tr
    let amp = @math.pow(decay_base, k.to_double())
    // Alternating polarity per tap + opposite L/R sign on odd taps for stereo spaciousness
    let sign_l = if (k & 1) == 0 { 1.0 } else { -1.0 }
    let sign_r = if (k & 2) == 0 { -1.0 } else { 1.0 }
    gains_l[k] = sign_l * amp
    gains_r[k] = sign_r * amp
    norm_sq = norm_sq + amp * amp
  }
  let inv_norm = if norm_sq > 1.0e-12 { 1.0 / norm_sq.sqrt() } else { 1.0 }
  for k in 0..<8 {
    gains_l[k] = gains_l[k] * inv_norm
    gains_r[k] = gains_r[k] * inv_norm
  }
  let fc = clamp_double(air_hz, 800.0, sample_rate * 0.44)
  let damp_coeff = @math.exp(-TWO_PI * fc / sample_rate)
  {
    preset,
    line_l,
    line_r,
    taps_l,
    taps_r,
    gains_l,
    gains_r,
    damp_coeff,
    lp_l: 0.0,
    lp_r: 0.0,
    mix: clamp_double(mix, 0.0, 1.0),
  }
}

///|
/// Return the active room space preset.
pub fn EarlyReflections::preset(self : EarlyReflections) -> RoomSpacePreset {
  self.preset
}

///|
/// Update wet/dry mix in `[0.0, 1.0]`.
pub fn EarlyReflections::set_mix(self : EarlyReflections, mix : Double) -> Unit {
  self.mix = clamp_double(mix, 0.0, 1.0)
}

///|
/// Process one stereo sample and return ONLY the 100% wet early-reflection stereo pair
/// (zero allocations, ideal for parallel send buses).
pub fn EarlyReflections::tick_wet(
  self : EarlyReflections,
  left : Double,
  right : Double,
) -> (Double, Double) {
  let b = 1.0 - self.damp_coeff
  self.lp_l = flush_denormal(b * left + self.damp_coeff * self.lp_l)
  self.lp_r = flush_denormal(b * right + self.damp_coeff * self.lp_r)
  self.line_l.write(self.lp_l)
  self.line_r.write(self.lp_r)
  let mut sum_l = 0.0
  let mut sum_r = 0.0
  // Even taps stay ipsilateral, odd taps cross-reflect from opposite wall
  for k in 0..<8 {
    let dl = self.line_l.read_hermite(self.taps_l[k])
    let dr = self.line_r.read_hermite(self.taps_r[k])
    if (k & 1) == 0 {
      sum_l = sum_l + dl * self.gains_l[k]
      sum_r = sum_r + dr * self.gains_r[k]
    } else {
      sum_l = sum_l + dr * self.gains_l[k]
      sum_r = sum_r + dl * self.gains_r[k]
    }
  }
  (sum_l, sum_r)
}

///|
/// Process one stereo sample returning the dry/wet blended `(left, right)` tuple.
pub fn EarlyReflections::tick(
  self : EarlyReflections,
  left : Double,
  right : Double,
) -> (Double, Double) {
  let (wet_l, wet_r) = self.tick_wet(left, right)
  let dry_g = 1.0 - self.mix
  (left * dry_g + wet_l * self.mix, right * dry_g + wet_r * self.mix)
}

///|
/// Process one `StereoFrame` through the early-reflection matrix.
pub fn EarlyReflections::process_frame(
  self : EarlyReflections,
  input : StereoFrame,
) -> StereoFrame {
  let (l, r) = self.tick(input.left, input.right)
  { left: l, right: r }
}

///|
/// Reset internal reflection delay buffers and air-damping states.
pub fn EarlyReflections::reset(self : EarlyReflections) -> Unit {
  self.line_l.clear()
  self.line_r.clear()
  self.lp_l = 0.0
  self.lp_r = 0.0
}

///|
pub impl StereoFx for EarlyReflections with fn process_frame(self, input) {
  EarlyReflections::process_frame(self, input)
}

///|
pub impl StereoFx for EarlyReflections with fn reset(self) {
  EarlyReflections::reset(self)
}

///|
pub impl StereoFx for EarlyReflections with fn latency_samples(_self) {
  0
}

///|
/// Combined constant-power level + fractional-sample Interaural Time Difference (`0.0..0.45 ms`)
/// stereo mic panner with gentle far-ear head-shadow air damping, eliminating flat mono `(x, x)` voices.
pub struct ItdMicPanner {
  priv sample_rate : Double
  priv max_itd_samples : Double
  priv line : DelayLine
  priv mut shadow_lp : Double
}

///|
/// Construct a fractional-sample ITD stereo mic panner (`max_itd_ms` clamped to `0.0..0.65 ms`,
/// default `0.45 ms`).
pub fn ItdMicPanner::new(
  sample_rate : Double,
  max_itd_ms? : Double = 0.45,
) -> ItdMicPanner raise FxError {
  guard sample_rate > 0.0 && sample_rate.is_finite() else {
    raise InvalidSampleRate(sr=sample_rate)
  }
  let itd_ms = clamp_double(max_itd_ms, 0.0, 0.65)
  let max_itd_samples = itd_ms * 0.001 * sample_rate
  let needed = max_itd_samples.ceil().to_int() + 12
  let line = DelayLine::new(if needed < 16 { 16 } else { needed })
  { sample_rate, max_itd_samples, line, shadow_lp: 0.0 }
}

///|
/// Return maximum ITD excursion in samples.
pub fn ItdMicPanner::max_itd_samples(self : ItdMicPanner) -> Double {
  self.max_itd_samples
}

///|
/// Pan a mono sample to stereo `(left, right)` using `pan` in `[0.0, 1.0]` (`0.5` = center).
/// Applies constant-power ILD plus `0.0..max_itd_ms` fractional Hermite ITD and subtle
/// far-ear head-shadow low-pass damping with zero heap allocations.
pub fn ItdMicPanner::tick(
  self : ItdMicPanner,
  mono : Double,
  pan : Double,
) -> (Double, Double) {
  let p = clamp_double(pan, 0.0, 1.0)
  let angle = p * 0.5 * @math.PI
  let gl = @math.cos(angle)
  let gr = @math.sin(angle)
  // Write mono sample first so read_hermite(1.0) reads the current sample with 0 delay
  self.line.write(mono)
  let offset = (p - 0.5) * 2.0 // -1.0 (left) .. +1.0 (right)
  let abs_off = offset.abs()
  let itd = abs_off * self.max_itd_samples
  // Subtle head-shadow lowpass on the far ear (16 kHz at center down to 6.5 kHz at hard pan)
  let shadow_hz = 16000.0 - 9500.0 * abs_off
  let shadow_a = @math.exp(-TWO_PI * clamp_double(shadow_hz, 2000.0, self.sample_rate * 0.44) / self.sample_rate)
  let far_delayed = self.line.read_hermite(1.0 + itd)
  self.shadow_lp = flush_denormal((1.0 - shadow_a) * far_delayed + shadow_a * self.shadow_lp)
  let far_sig = far_delayed * (1.0 - 0.35 * abs_off) + self.shadow_lp * (0.35 * abs_off)
  if offset < 0.0 {
    // Source to left: left ear receives direct wavefront, right ear receives ITD-delayed + shadowed wave
    (mono * gl, far_sig * gr)
  } else if offset > 0.0 {
    // Source to right: right ear receives direct wavefront, left ear receives ITD-delayed + shadowed wave
    (far_sig * gl, mono * gr)
  } else {
    (mono * gl, mono * gr)
  }
}

///|
/// Pan a mono sample into a `StereoFrame`.
pub fn ItdMicPanner::process_frame(
  self : ItdMicPanner,
  mono : Double,
  pan : Double,
) -> StereoFrame {
  let (l, r) = self.tick(mono, pan)
  { left: l, right: r }
}

///|
/// Clear internal ITD delay buffer and head-shadow filter.
pub fn ItdMicPanner::reset(self : ItdMicPanner) -> Unit {
  self.line.clear()
  self.shadow_lp = 0.0
}
