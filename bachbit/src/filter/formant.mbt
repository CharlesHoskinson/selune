///|
/// Cardinal vowel presets for `FormantBank`.
#derive(Debug, Eq)
pub(all) enum VowelPreset {
  A
  E
  I
  O
  U
}

///|
/// Vocal register table selector derived from Csound Appendix D 5-formant measurements.
#derive(Debug, Eq)
pub(all) enum VoiceRegister {
  Bass
  Tenor
  Countertenor
  Alto
  Soprano
}

///|
/// Parameters for one vocal-tract formant resonator.
#derive(Debug, Eq)
pub(all) struct FormantBand {
  freq_hz : Double
  amp_db : Double
  bw_hz : Double
}

///|
/// Returns the 5 formant bands `(F1..F5)` for the requested `VowelPreset` and `VoiceRegister`.
pub fn formant_table(
  vowel : VowelPreset,
  register? : VoiceRegister = Tenor,
) -> FixedArray[FormantBand] {
  match (register, vowel) {
    (Tenor, A) =>
      FixedArray::from_array([
        { freq_hz: 650.0, amp_db: 0.0, bw_hz: 80.0 },
        { freq_hz: 1080.0, amp_db: -6.0, bw_hz: 90.0 },
        { freq_hz: 2650.0, amp_db: -7.0, bw_hz: 120.0 },
        { freq_hz: 2900.0, amp_db: -8.0, bw_hz: 130.0 },
        { freq_hz: 3250.0, amp_db: -22.0, bw_hz: 140.0 },
      ])
    (Tenor, E) =>
      FixedArray::from_array([
        { freq_hz: 400.0, amp_db: 0.0, bw_hz: 70.0 },
        { freq_hz: 1700.0, amp_db: -14.0, bw_hz: 80.0 },
        { freq_hz: 2600.0, amp_db: -12.0, bw_hz: 100.0 },
        { freq_hz: 3200.0, amp_db: -14.0, bw_hz: 120.0 },
        { freq_hz: 3580.0, amp_db: -20.0, bw_hz: 120.0 },
      ])
    (Tenor, I) =>
      FixedArray::from_array([
        { freq_hz: 290.0, amp_db: 0.0, bw_hz: 40.0 },
        { freq_hz: 1870.0, amp_db: -15.0, bw_hz: 90.0 },
        { freq_hz: 2800.0, amp_db: -18.0, bw_hz: 100.0 },
        { freq_hz: 3250.0, amp_db: -20.0, bw_hz: 120.0 },
        { freq_hz: 3540.0, amp_db: -30.0, bw_hz: 120.0 },
      ])
    (Tenor, O) =>
      FixedArray::from_array([
        { freq_hz: 400.0, amp_db: 0.0, bw_hz: 70.0 },
        { freq_hz: 800.0, amp_db: -10.0, bw_hz: 80.0 },
        { freq_hz: 2600.0, amp_db: -12.0, bw_hz: 100.0 },
        { freq_hz: 2800.0, amp_db: -12.0, bw_hz: 130.0 },
        { freq_hz: 3000.0, amp_db: -26.0, bw_hz: 135.0 },
      ])
    (Tenor, U) =>
      FixedArray::from_array([
        { freq_hz: 350.0, amp_db: 0.0, bw_hz: 40.0 },
        { freq_hz: 600.0, amp_db: -20.0, bw_hz: 60.0 },
        { freq_hz: 2700.0, amp_db: -17.0, bw_hz: 100.0 },
        { freq_hz: 2900.0, amp_db: -14.0, bw_hz: 120.0 },
        { freq_hz: 3300.0, amp_db: -26.0, bw_hz: 120.0 },
      ])
    (Bass, A) =>
      FixedArray::from_array([
        { freq_hz: 600.0, amp_db: 0.0, bw_hz: 60.0 },
        { freq_hz: 1040.0, amp_db: -7.0, bw_hz: 70.0 },
        { freq_hz: 2250.0, amp_db: -9.0, bw_hz: 110.0 },
        { freq_hz: 2450.0, amp_db: -9.0, bw_hz: 120.0 },
        { freq_hz: 2750.0, amp_db: -20.0, bw_hz: 130.0 },
      ])
    (Bass, E) =>
      FixedArray::from_array([
        { freq_hz: 400.0, amp_db: 0.0, bw_hz: 40.0 },
        { freq_hz: 1620.0, amp_db: -12.0, bw_hz: 80.0 },
        { freq_hz: 2400.0, amp_db: -9.0, bw_hz: 100.0 },
        { freq_hz: 2800.0, amp_db: -12.0, bw_hz: 120.0 },
        { freq_hz: 3100.0, amp_db: -18.0, bw_hz: 120.0 },
      ])
    (Bass, I) =>
      FixedArray::from_array([
        { freq_hz: 250.0, amp_db: 0.0, bw_hz: 60.0 },
        { freq_hz: 1750.0, amp_db: -30.0, bw_hz: 90.0 },
        { freq_hz: 2600.0, amp_db: -16.0, bw_hz: 100.0 },
        { freq_hz: 3050.0, amp_db: -22.0, bw_hz: 120.0 },
        { freq_hz: 3340.0, amp_db: -28.0, bw_hz: 120.0 },
      ])
    (Bass, O) =>
      FixedArray::from_array([
        { freq_hz: 400.0, amp_db: 0.0, bw_hz: 40.0 },
        { freq_hz: 750.0, amp_db: -11.0, bw_hz: 80.0 },
        { freq_hz: 2400.0, amp_db: -21.0, bw_hz: 100.0 },
        { freq_hz: 2600.0, amp_db: -20.0, bw_hz: 120.0 },
        { freq_hz: 2900.0, amp_db: -40.0, bw_hz: 120.0 },
      ])
    (Bass, U) =>
      FixedArray::from_array([
        { freq_hz: 350.0, amp_db: 0.0, bw_hz: 40.0 },
        { freq_hz: 600.0, amp_db: -20.0, bw_hz: 80.0 },
        { freq_hz: 2400.0, amp_db: -32.0, bw_hz: 100.0 },
        { freq_hz: 2675.0, amp_db: -28.0, bw_hz: 120.0 },
        { freq_hz: 2950.0, amp_db: -36.0, bw_hz: 120.0 },
      ])
    (Countertenor, A) =>
      FixedArray::from_array([
        { freq_hz: 660.0, amp_db: 0.0, bw_hz: 80.0 },
        { freq_hz: 1120.0, amp_db: -6.0, bw_hz: 90.0 },
        { freq_hz: 2750.0, amp_db: -23.0, bw_hz: 120.0 },
        { freq_hz: 3000.0, amp_db: -24.0, bw_hz: 130.0 },
        { freq_hz: 3350.0, amp_db: -38.0, bw_hz: 140.0 },
      ])
    (Countertenor, E) =>
      FixedArray::from_array([
        { freq_hz: 440.0, amp_db: 0.0, bw_hz: 70.0 },
        { freq_hz: 1800.0, amp_db: -14.0, bw_hz: 80.0 },
        { freq_hz: 2700.0, amp_db: -18.0, bw_hz: 100.0 },
        { freq_hz: 3000.0, amp_db: -20.0, bw_hz: 120.0 },
        { freq_hz: 3300.0, amp_db: -20.0, bw_hz: 120.0 },
      ])
    (Countertenor, I) =>
      FixedArray::from_array([
        { freq_hz: 270.0, amp_db: 0.0, bw_hz: 40.0 },
        { freq_hz: 1850.0, amp_db: -24.0, bw_hz: 90.0 },
        { freq_hz: 2900.0, amp_db: -24.0, bw_hz: 100.0 },
        { freq_hz: 3350.0, amp_db: -36.0, bw_hz: 120.0 },
        { freq_hz: 3590.0, amp_db: -36.0, bw_hz: 120.0 },
      ])
    (Countertenor, O) =>
      FixedArray::from_array([
        { freq_hz: 430.0, amp_db: 0.0, bw_hz: 40.0 },
        { freq_hz: 820.0, amp_db: -10.0, bw_hz: 80.0 },
        { freq_hz: 2700.0, amp_db: -26.0, bw_hz: 100.0 },
        { freq_hz: 3000.0, amp_db: -22.0, bw_hz: 120.0 },
        { freq_hz: 3300.0, amp_db: -34.0, bw_hz: 120.0 },
      ])
    (Countertenor, U) =>
      FixedArray::from_array([
        { freq_hz: 370.0, amp_db: 0.0, bw_hz: 40.0 },
        { freq_hz: 630.0, amp_db: -20.0, bw_hz: 60.0 },
        { freq_hz: 2750.0, amp_db: -23.0, bw_hz: 100.0 },
        { freq_hz: 3000.0, amp_db: -30.0, bw_hz: 120.0 },
        { freq_hz: 3400.0, amp_db: -34.0, bw_hz: 120.0 },
      ])
    (Alto, A) =>
      FixedArray::from_array([
        { freq_hz: 800.0, amp_db: 0.0, bw_hz: 80.0 },
        { freq_hz: 1150.0, amp_db: -4.0, bw_hz: 90.0 },
        { freq_hz: 2800.0, amp_db: -20.0, bw_hz: 120.0 },
        { freq_hz: 3500.0, amp_db: -36.0, bw_hz: 130.0 },
        { freq_hz: 4950.0, amp_db: -60.0, bw_hz: 140.0 },
      ])
    (Alto, E) =>
      FixedArray::from_array([
        { freq_hz: 400.0, amp_db: 0.0, bw_hz: 60.0 },
        { freq_hz: 1600.0, amp_db: -24.0, bw_hz: 80.0 },
        { freq_hz: 2700.0, amp_db: -30.0, bw_hz: 120.0 },
        { freq_hz: 3300.0, amp_db: -35.0, bw_hz: 150.0 },
        { freq_hz: 4950.0, amp_db: -60.0, bw_hz: 200.0 },
      ])
    (Alto, I) =>
      FixedArray::from_array([
        { freq_hz: 350.0, amp_db: 0.0, bw_hz: 50.0 },
        { freq_hz: 1700.0, amp_db: -20.0, bw_hz: 100.0 },
        { freq_hz: 2700.0, amp_db: -30.0, bw_hz: 120.0 },
        { freq_hz: 3700.0, amp_db: -36.0, bw_hz: 150.0 },
        { freq_hz: 4950.0, amp_db: -60.0, bw_hz: 200.0 },
      ])
    (Alto, O) =>
      FixedArray::from_array([
        { freq_hz: 450.0, amp_db: 0.0, bw_hz: 70.0 },
        { freq_hz: 800.0, amp_db: -9.0, bw_hz: 80.0 },
        { freq_hz: 2830.0, amp_db: -16.0, bw_hz: 100.0 },
        { freq_hz: 3500.0, amp_db: -28.0, bw_hz: 130.0 },
        { freq_hz: 4950.0, amp_db: -55.0, bw_hz: 135.0 },
      ])
    (Alto, U) =>
      FixedArray::from_array([
        { freq_hz: 325.0, amp_db: 0.0, bw_hz: 50.0 },
        { freq_hz: 700.0, amp_db: -12.0, bw_hz: 60.0 },
        { freq_hz: 2530.0, amp_db: -30.0, bw_hz: 170.0 },
        { freq_hz: 3500.0, amp_db: -40.0, bw_hz: 180.0 },
        { freq_hz: 4950.0, amp_db: -64.0, bw_hz: 200.0 },
      ])
    (Soprano, A) =>
      FixedArray::from_array([
        { freq_hz: 800.0, amp_db: 0.0, bw_hz: 80.0 },
        { freq_hz: 1150.0, amp_db: -6.0, bw_hz: 90.0 },
        { freq_hz: 2900.0, amp_db: -32.0, bw_hz: 120.0 },
        { freq_hz: 3900.0, amp_db: -20.0, bw_hz: 130.0 },
        { freq_hz: 4950.0, amp_db: -50.0, bw_hz: 140.0 },
      ])
    (Soprano, E) =>
      FixedArray::from_array([
        { freq_hz: 350.0, amp_db: 0.0, bw_hz: 60.0 },
        { freq_hz: 2000.0, amp_db: -20.0, bw_hz: 100.0 },
        { freq_hz: 2800.0, amp_db: -15.0, bw_hz: 120.0 },
        { freq_hz: 3600.0, amp_db: -40.0, bw_hz: 150.0 },
        { freq_hz: 4950.0, amp_db: -56.0, bw_hz: 200.0 },
      ])
    (Soprano, I) =>
      FixedArray::from_array([
        { freq_hz: 270.0, amp_db: 0.0, bw_hz: 60.0 },
        { freq_hz: 2140.0, amp_db: -12.0, bw_hz: 90.0 },
        { freq_hz: 2950.0, amp_db: -26.0, bw_hz: 100.0 },
        { freq_hz: 3900.0, amp_db: -26.0, bw_hz: 120.0 },
        { freq_hz: 4950.0, amp_db: -44.0, bw_hz: 120.0 },
      ])
    (Soprano, O) =>
      FixedArray::from_array([
        { freq_hz: 450.0, amp_db: 0.0, bw_hz: 40.0 },
        { freq_hz: 800.0, amp_db: -11.0, bw_hz: 80.0 },
        { freq_hz: 2830.0, amp_db: -22.0, bw_hz: 100.0 },
        { freq_hz: 3800.0, amp_db: -22.0, bw_hz: 120.0 },
        { freq_hz: 4950.0, amp_db: -50.0, bw_hz: 120.0 },
      ])
    (Soprano, U) =>
      FixedArray::from_array([
        { freq_hz: 325.0, amp_db: 0.0, bw_hz: 50.0 },
        { freq_hz: 700.0, amp_db: -16.0, bw_hz: 60.0 },
        { freq_hz: 2700.0, amp_db: -35.0, bw_hz: 170.0 },
        { freq_hz: 3800.0, amp_db: -40.0, bw_hz: 180.0 },
        { freq_hz: 4950.0, amp_db: -60.0, bw_hz: 200.0 },
      ])
  }
}

///|
/// Five-band parallel TPT bandpass formant filter bank with alternating polarity (`(-1)^i`),
/// smooth per-sample parameter interpolation, continuous vowel morphing, and vocal-tract shift.
pub struct FormantBank {
  priv bands : FixedArray[ZdfSvf]
  priv cur_freq : FixedArray[Double]
  priv cur_bw : FixedArray[Double]
  priv cur_gain : FixedArray[Double]
  priv tgt_freq : FixedArray[Double]
  priv tgt_bw : FixedArray[Double]
  priv tgt_gain : FixedArray[Double]
  priv sr : Double
  priv smooth_alpha : Double
  priv mut register : VoiceRegister
}

///|
/// Creates a new `FormantBank` initialized to `vowel` and `register` with zeroed states.
pub fn FormantBank::new(
  sr? : Double = 48000.0,
  vowel? : VowelPreset = A,
  register? : VoiceRegister = Tenor,
  shift? : Double = 1.0,
  smooth_ms? : Double = 8.0,
) -> FormantBank {
  let safe_sr = sanitize_sample_rate(sr)
  let safe_shift = sanitize_range(shift, 0.25, 4.0, 1.0)
  let safe_ms = sanitize_range(smooth_ms, 0.5, 200.0, 8.0)
  let tau_samples = safe_ms * 0.001 * safe_sr
  let smooth_alpha = 1.0 - @math.exp(-1.0 / tau_samples)
  let spec = formant_table(vowel, register~)
  let cur_freq = FixedArray::make(5, 500.0)
  let cur_bw = FixedArray::make(5, 80.0)
  let cur_gain = FixedArray::make(5, 0.0)
  let tgt_freq = FixedArray::make(5, 500.0)
  let tgt_bw = FixedArray::make(5, 80.0)
  let tgt_gain = FixedArray::make(5, 0.0)
  let bands : FixedArray[ZdfSvf] = FixedArray::makei(5, fn(i) {
    let f = sanitize_cutoff(spec[i].freq_hz * safe_shift, safe_sr)
    let bw = sanitize_range(spec[i].bw_hz * safe_shift, 20.0, 2000.0, 80.0)
    let q = sanitize_range(f / bw, 0.5, 40.0, 5.0)
    let g = @math.pow(10.0, spec[i].amp_db / 20.0)
    cur_freq[i] = f
    cur_bw[i] = bw
    cur_gain[i] = g
    tgt_freq[i] = f
    tgt_bw[i] = bw
    tgt_gain[i] = g
    ZdfSvf::new(sr=safe_sr, cutoff_hz=f, q~, mode=Bandpass)
  })
  {
    bands,
    cur_freq,
    cur_bw,
    cur_gain,
    tgt_freq,
    tgt_bw,
    tgt_gain,
    sr: safe_sr,
    smooth_alpha,
    register,
  }
}

///|
/// Resets all 5 resonator states to exact 0.0.
pub fn FormantBank::reset(self : FormantBank) -> Unit {
  for i in 0..<5 {
    self.bands[i].reset()
  }
}

///|
/// Flushes subnormal states (`|s| < 1e-18`) across all 5 TPT bandpass resonators to exact 0.0.
pub fn FormantBank::flush(self : FormantBank) -> Unit {
  for i in 0..<5 {
    self.bands[i].flush()
  }
}

///|
/// Returns the `(ic1, ic2)` state pairs for all 5 formant resonators.
pub fn FormantBank::states(self : FormantBank) -> FixedArray[(Double, Double)] {
  FixedArray::makei(5, fn(i) { self.bands[i].states() })
}

///|
/// Retargets the formant bank to a single `VowelPreset` with smooth interpolation.
pub fn FormantBank::set_vowel(
  self : FormantBank,
  vowel : VowelPreset,
  shift? : Double = 1.0,
  register? : VoiceRegister,
) -> Unit {
  self.set_morph(a=vowel, b=vowel, mix=0.0, shift~, register?)
}

///|
/// Smoothly retargets the formant bank to a continuous morph between `a` and `b` (`mix in [0.0, 1.0]`)
/// scaled by vocal-tract `shift` (`[0.25, 4.0]`).
pub fn FormantBank::set_morph(
  self : FormantBank,
  a~ : VowelPreset,
  b~ : VowelPreset,
  mix~ : Double,
  shift? : Double = 1.0,
  register? : VoiceRegister,
) -> Unit {
  match register {
    Some(r) => self.register = r
    None => ()
  }
  let m = sanitize_range(mix, 0.0, 1.0, 0.0)
  let safe_shift = sanitize_range(shift, 0.25, 4.0, 1.0)
  let ta = formant_table(a, register=self.register)
  let tb = formant_table(b, register=self.register)
  for i in 0..<5 {
    // Log-frequency interpolation preserves perceptual pitch spacing during vowel morphs
    let fa = ta[i].freq_hz
    let fb = tb[i].freq_hz
    let f_interp = fa * @math.pow(fb / fa, m) * safe_shift
    let bw_interp = (ta[i].bw_hz * (1.0 - m) + tb[i].bw_hz * m) * safe_shift
    let db_interp = ta[i].amp_db * (1.0 - m) + tb[i].amp_db * m
    self.tgt_freq[i] = sanitize_cutoff(f_interp, self.sr)
    self.tgt_bw[i] = sanitize_range(bw_interp, 20.0, 2000.0, 80.0)
    self.tgt_gain[i] = @math.pow(10.0, db_interp / 20.0)
  }
}

///|
/// Advances one sample through the 5 parallel alternating-polarity TPT formant resonators.
pub fn FormantBank::tick(self : FormantBank, x : Double) -> Double {
  let x0 = sanitize_sample(x)
  let alpha = self.smooth_alpha
  let mut sum = 0.0
  for i in 0..<5 {
    let df = self.tgt_freq[i] - self.cur_freq[i]
    let dbw = self.tgt_bw[i] - self.cur_bw[i]
    let dg = self.tgt_gain[i] - self.cur_gain[i]
    if df.abs() > 1.0e-6 || dbw.abs() > 1.0e-6 {
      self.cur_freq[i] = self.cur_freq[i] + alpha * df
      self.cur_bw[i] = self.cur_bw[i] + alpha * dbw
      let q = sanitize_range(
        self.cur_freq[i] / self.cur_bw[i],
        0.5,
        40.0,
        5.0,
      )
      self.bands[i].set_params(cutoff_hz=self.cur_freq[i], q~)
    }
    if dg.abs() > 1.0e-9 {
      self.cur_gain[i] = self.cur_gain[i] + alpha * dg
    }
    let sign = if i % 2 == 0 { 1.0 } else { -1.0 }
    sum = sum + sign * self.cur_gain[i] * self.bands[i].tick(x0)
  }
  sum
}

///|
/// Processes an audio block in place and flushes subnormal resonator states after the block.
pub fn FormantBank::process_block(
  self : FormantBank,
  buf : FixedArray[Double],
) -> Unit {
  let n = buf.length()
  for i in 0..<n {
    buf[i] = self.tick(buf[i])
  }
  self.flush()
}
