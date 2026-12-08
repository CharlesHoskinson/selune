///|
/// 4x oversampled polyphase FIR True Peak meter and automated Audio QA Gate (`WM-024`).

///|
const POLYPHASE_TAPS : Int32 = 16

///|
const POLYPHASE_CENTER : Int32 = 7

///|
/// Normalized sinc(x) = sin(pi*x)/(pi*x) with sinc(0) = 1.
fn norm_sinc(x : Double) -> Double {
  let ax = x.abs()
  if ax < 1.0e-12 {
    1.0
  } else {
    let px = @math.PI * x
    @math.sin(px) / px
  }
}

///|
/// Builds the 64-tap (4 phases x 16 taps) symmetric Blackman-windowed-sinc polyphase FIR table
/// for ITU-R BS.1770-5 style 4x oversampled inter-sample True Peak interpolation.
/// Phase `p` in `0..4` interpolates at fractional sample offset `p / 4.0`.
fn build_4x_polyphase_table() -> FixedArray[Double] {
  let table = FixedArray::make(4 * POLYPHASE_TAPS, 0.0)
  let radius = (POLYPHASE_TAPS / 2).to_double()
  let span = POLYPHASE_TAPS.to_double()
  let two_pi = 2.0 * @math.PI
  for p = 0; p < 4; p = p + 1 {
    let frac = p.to_double() * 0.25
    let mut sum = 0.0
    for m = 0; m < POLYPHASE_TAPS; m = m + 1 {
      let dist = (m - POLYPHASE_CENTER).to_double() - frac
      let u = (dist + radius) / span
      let w = if u <= 0.0 || u >= 1.0 {
        0.0
      } else {
        0.42 - 0.5 * @math.cos(two_pi * u) + 0.08 * @math.cos(2.0 * two_pi * u)
      }
      let coeff = if p == 0 {
        if m == POLYPHASE_CENTER {
          1.0
        } else {
          0.0
        }
      } else {
        norm_sinc(dist) * w
      }
      table[p * POLYPHASE_TAPS + m] = coeff
      sum = sum + coeff
    }
    if sum.abs() > 1.0e-12 {
      for m = 0; m < POLYPHASE_TAPS; m = m + 1 {
        table[p * POLYPHASE_TAPS + m] = table[p * POLYPHASE_TAPS + m] / sum
      }
    }
  }
  table
}

///|
/// Estimates inter-sample True Peak linear magnitude via 4x oversampled 48-tap polyphase FIR
/// interpolation across finite samples of a mono channel.
pub fn true_peak_4x(samples : FixedArray[Double]) -> Double {
  let n = samples.length()
  if n == 0 {
    return 0.0
  }
  let coeffs = build_4x_polyphase_table()
  let mut peak = 0.0
  for i = 0; i < n; i = i + 1 {
    let x0 = samples[i]
    if !x0.is_nan() && !x0.is_inf() {
      let a0 = x0.abs()
      if a0 > peak {
        peak = a0
      }
    }
    for p = 1; p < 4; p = p + 1 {
      let base = p * POLYPHASE_TAPS
      let mut acc = 0.0
      for m = 0; m < POLYPHASE_TAPS; m = m + 1 {
        let idx = i + m - POLYPHASE_CENTER
        if idx >= 0 && idx < n {
          let s = samples[idx]
          if !s.is_nan() && !s.is_inf() {
            acc = acc + s * coeffs[base + m]
          }
        }
      }
      let mag = acc.abs()
      if mag > peak {
        peak = mag
      }
    }
  }
  peak
}

///|
/// Evaluates a stereo audio buffer against explicit peak, DC, non-finite, and RMS bounds.
pub fn evaluate_stereo_qa_with_rms_bounds(
  left : FixedArray[Double],
  right : FixedArray[Double],
  sr : Double,
  ceiling_dbfs : Double,
  min_rms_dbfs : Double,
  max_rms_dbfs : Double,
) -> AudioQaReport {
  let defects : Array[String] = []
  let n_l = left.length()
  let n_r = right.length()
  if sr <= 0.0 || sr.is_nan() || sr.is_inf() {
    defects.push("invalid_sample_rate")
  }
  if n_l == 0 || n_r == 0 {
    defects.push("empty_audio_buffer")
  }
  if n_l != n_r {
    defects.push("channel_length_mismatch")
  }
  let n = if n_l < n_r { n_l } else { n_r }
  if n == 0 {
    return {
      verdict: "failed",
      non_finite_count: 0,
      sample_peak: 0.0,
      sample_peak_dbfs: FLOOR_DB,
      true_peak: 0.0,
      true_peak_dbtp: FLOOR_DB,
      dc_offset_left: 0.0,
      dc_offset_right: 0.0,
      max_dc_offset: 0.0,
      rms_dbfs: FLOOR_DB,
      spectral_centroid_hz: 0.0,
      defects,
    }
  }
  let mut non_finite = 0
  let mut sample_peak = 0.0
  let mut sum_l = 0.0
  let mut sum_r = 0.0
  let mut finite_l = 0
  let mut finite_r = 0
  let mut energy = 0.0
  let mono = FixedArray::make(n, 0.0)
  for i = 0; i < n; i = i + 1 {
    let l = left[i]
    let r = right[i]
    let l_bad = l.is_nan() || l.is_inf()
    let r_bad = r.is_nan() || r.is_inf()
    if l_bad {
      non_finite = non_finite + 1
    } else {
      finite_l = finite_l + 1
      sum_l = sum_l + l
      energy = energy + l * l
      let al = l.abs()
      if al > sample_peak {
        sample_peak = al
      }
    }
    if r_bad {
      non_finite = non_finite + 1
    } else {
      finite_r = finite_r + 1
      sum_r = sum_r + r
      energy = energy + r * r
      let ar = r.abs()
      if ar > sample_peak {
        sample_peak = ar
      }
    }
    let lf = if l_bad { 0.0 } else { l }
    let rf = if r_bad { 0.0 } else { r }
    mono[i] = 0.5 * (lf + rf)
  }
  let dc_l = if finite_l > 0 { sum_l / finite_l.to_double() } else { 0.0 }
  let dc_r = if finite_r > 0 { sum_r / finite_r.to_double() } else { 0.0 }
  let max_dc = if dc_l.abs() > dc_r.abs() { dc_l.abs() } else { dc_r.abs() }
  let total_finite = finite_l + finite_r
  let rms_lin = if total_finite > 0 {
    (energy / total_finite.to_double()).sqrt()
  } else {
    0.0
  }
  let rms_dbfs = amp_to_dbfs(rms_lin)
  let sample_peak_dbfs = amp_to_dbfs(sample_peak)
  let tp_l = true_peak_4x(left)
  let tp_r = true_peak_4x(right)
  let true_peak = if tp_l > tp_r { tp_l } else { tp_r }
  let true_peak_dbtp = amp_to_dbfs(true_peak)
  let centroid = spectral_centroid_hz(mono, sr)
  if non_finite > 0 {
    defects.push("non_finite_samples")
  }
  if sample_peak_dbfs > ceiling_dbfs {
    defects.push("sample_peak_exceeds_ceiling")
  }
  if true_peak_dbtp > ceiling_dbfs {
    defects.push("true_peak_exceeds_ceiling")
  }
  if max_dc >= DC_OFFSET_LIMIT {
    defects.push("dc_offset_exceeds_limit")
  }
  if rms_dbfs < min_rms_dbfs {
    defects.push("rms_below_musical_floor")
  }
  if rms_dbfs > max_rms_dbfs {
    defects.push("rms_above_loudness_ceiling")
  }
  let verdict = if defects.length() == 0 { "passed" } else { "failed" }
  {
    verdict,
    non_finite_count: non_finite,
    sample_peak,
    sample_peak_dbfs,
    true_peak,
    true_peak_dbtp,
    dc_offset_left: dc_l,
    dc_offset_right: dc_r,
    max_dc_offset: max_dc,
    rms_dbfs,
    spectral_centroid_hz: centroid,
    defects,
  }
}

///|
/// Standard stereo Audio QA Gate (`WM-024`): verifies 0 NaN/Inf samples,
/// sample peak and 4x True Peak `<= ceiling_dbfs`, `|DC| < 0.01`, non-silent RMS (`>= -30 dBFS`),
/// and computes spectral centroid, returning exact verdict `"passed"` or `"failed"`.
pub fn evaluate_stereo_qa(
  left : FixedArray[Double],
  right : FixedArray[Double],
  sr : Double,
  ceiling_dbfs : Double,
) -> AudioQaReport {
  evaluate_stereo_qa_with_rms_bounds(
    left, right, sr, ceiling_dbfs, SHOWCASE_MIN_RMS_DBFS, ceiling_dbfs,
  )
}

///|
/// Showcase Audio QA Gate (`WM-024` acceptance profile): enforces 0 non-finite samples,
/// sample peak and 4x True Peak `<= -0.5 dBFS`, `|DC| < 0.01`, and RMS in `[-30.0, -6.0] dBFS`.
pub fn evaluate_showcase_qa(
  left : FixedArray[Double],
  right : FixedArray[Double],
  sr : Double,
) -> AudioQaReport {
  evaluate_stereo_qa_with_rms_bounds(
    left, right, sr, SHOWCASE_CEILING_DBFS, SHOWCASE_MIN_RMS_DBFS, SHOWCASE_MAX_RMS_DBFS,
  )
}
