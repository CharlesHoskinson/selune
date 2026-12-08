///|
/// Acoustic Evolution & Dynamic Contrast Analyzer (`BB2-016`):
/// ITU-R BS.1770-5 K-weighted Integrated LUFS & EBU R128 Loudness Range (LRA = P95 - P10),
/// Bar-Level Log-Compressed Spectral Flux & Centroid CoV, Crest Factor, PLR,
/// Negative-Space Silence Ratio (<-30 dBFS, 50 ms windows), and 4-Section RMS Arc.

///|
/// Acoustic dynamic contrast and timbral evolution metrics.
#derive(Debug, Eq)
pub(all) struct AcousticEvoMetrics {
  integrated_lufs : Double
  lra_lu : Double
  mean_spectral_flux : Double
  centroid_bar_cov : Double
  crest_factor_db : Double
  plr_lu : Double
  negative_space_ratio : Double
  intro_rms_dbfs : Double
  build_rms_dbfs : Double
  climax_rms_dbfs : Double
  outro_rms_dbfs : Double
  outro_drop_db : Double
}

///|
/// Applies a Direct-Form-II Transposed biquad filter `(b0, b1, b2, a1, a2)` to `x`.
fn apply_biquad(
  x : FixedArray[Double],
  b0 : Double,
  b1 : Double,
  b2 : Double,
  a1 : Double,
  a2 : Double,
) -> FixedArray[Double] {
  let n = x.length()
  let y = FixedArray::make(n, 0.0)
  let mut z1 = 0.0
  let mut z2 = 0.0
  for i = 0; i < n; i = i + 1 {
    let s = x[i]
    let xi = if s.is_nan() || s.is_inf() { 0.0 } else { s }
    let yi = b0 * xi + z1
    z1 = b1 * xi - a1 * yi + z2
    z2 = b2 * xi - a2 * yi
    y[i] = yi
  }
  y
}

///|
/// Applies ITU-R BS.1770-5 2-stage K-weighting (head-shelf + RLB high-pass) at `sr`.
fn k_weight_channel(samples : FixedArray[Double], sr : Double) -> FixedArray[Double] {
  // Exact ITU-R BS.1770-5 coefficients at 48 kHz; bilinearly adapted for other rates.
  if (sr - 48000.0).abs() < 1.0 {
    let s1 = apply_biquad(
      samples, 1.53512485958697, -2.69169618940638, 1.19839281085285, -1.69065929318241,
      0.73248077421585,
    )
    apply_biquad(
      s1, 1.0, -2.0, 1.0, -1.99004745483398, 0.99007225036621,
    )
  } else {
    // General RBJ high-shelf (+4 dB at 1681.97 Hz, Q=0.7071) + RLB 2nd-order HPF (38.13 Hz, Q=0.5).
    let w1 = 2.0 * @math.PI * 1681.974450955533 / sr
    let cw1 = @math.cos(w1)
    let sw1 = @math.sin(w1)
    let a_lin = 1.2589254117941673 // 10^(4/40)
    let alpha1 = sw1 / (2.0 * 0.7071752369554196)
    let sq_a = a_lin.sqrt()
    let b0 = a_lin * ((a_lin + 1.0) + (a_lin - 1.0) * cw1 + 2.0 * sq_a * alpha1)
    let b1 = -2.0 * a_lin * ((a_lin - 1.0) + (a_lin + 1.0) * cw1)
    let b2 = a_lin * ((a_lin + 1.0) + (a_lin - 1.0) * cw1 - 2.0 * sq_a * alpha1)
    let a0 = (a_lin + 1.0) - (a_lin - 1.0) * cw1 + 2.0 * sq_a * alpha1
    let a1 = 2.0 * ((a_lin - 1.0) - (a_lin + 1.0) * cw1)
    let a2 = (a_lin + 1.0) - (a_lin - 1.0) * cw1 - 2.0 * sq_a * alpha1
    let s1 = apply_biquad(samples, b0 / a0, b1 / a0, b2 / a0, a1 / a0, a2 / a0)
    let w2 = 2.0 * @math.PI * 38.13547087602444 / sr
    let cw2 = @math.cos(w2)
    let sw2 = @math.sin(w2)
    let alpha2 = sw2 / (2.0 * 0.5003270373238773)
    let hb0 = (1.0 + cw2) * 0.5
    let hb1 = -(1.0 + cw2)
    let hb2 = (1.0 + cw2) * 0.5
    let ha0 = 1.0 + alpha2
    let ha1 = -2.0 * cw2
    let ha2 = 1.0 - alpha2
    apply_biquad(s1, hb0 / ha0, hb1 / ha0, hb2 / ha0, ha1 / ha0, ha2 / ha0)
  }
}

///|
/// Computes stereo mean-square prefix sum of K-weighted channels for O(1) sliding loudness windows.
fn stereo_k_energy_prefix(
  kl : FixedArray[Double],
  kr : FixedArray[Double],
) -> FixedArray[Double] {
  let n = kl.length()
  let pref = FixedArray::make(n + 1, 0.0)
  for i = 0; i < n; i = i + 1 {
    pref[i + 1] = pref[i] + kl[i] * kl[i] + kr[i] * kr[i]
  }
  pref
}

///|
/// Converts mean stereo K-weighted power `z = z_L + z_R` to LUFS (`-0.691 + 10*log10(z)`).
fn power_to_lufs(z : Double) -> Double {
  if z <= 1.0e-12 {
    FLOOR_DB
  } else {
    -0.691 + 10.0 * @math.log10(z)
  }
}

///|
/// Computes ITU-R BS.1770-5 Integrated LUFS (400 ms blocks, 100 ms hop, -70/-10 gates)
/// and EBU R128 LRA (3.0 s blocks, 100 ms hop, -70/-20 gates, P95 - P10).
fn compute_lufs_and_lra(
  left : FixedArray[Double],
  right : FixedArray[Double],
  sr : Double,
) -> (Double, Double) {
  let n = left.length()
  if n < 64 || sr <= 0.0 {
    return (FLOOR_DB, 0.0)
  }
  let kl = k_weight_channel(left, sr)
  let kr = k_weight_channel(right, sr)
  let pref = stereo_k_energy_prefix(kl, kr)
  let hop = @math.floor(sr * 0.1).to_int()
  let step = if hop < 16 { 16 } else { hop }

  // 1. Integrated LUFS (400 ms blocks).
  let win_i_raw = @math.floor(sr * 0.4).to_int()
  let win_i = if win_i_raw > n { n } else if win_i_raw < 16 { 16 } else { win_i_raw }
  let z_blocks : Array[Double] = []
  let mut pos = 0
  while pos + win_i <= n {
    let z = (pref[pos + win_i] - pref[pos]) / win_i.to_double()
    if power_to_lufs(z) > -70.0 {
      z_blocks.push(z)
    }
    pos = pos + step
  }
  let integrated_lufs = if z_blocks.length() == 0 {
    FLOOR_DB
  } else {
    let mut sum_abs = 0.0
    for i = 0; i < z_blocks.length(); i = i + 1 {
      sum_abs = sum_abs + z_blocks[i]
    }
    let rel_thresh = power_to_lufs(sum_abs / z_blocks.length().to_double()) - 10.0
    let mut sum_rel = 0.0
    let mut cnt_rel = 0
    for i = 0; i < z_blocks.length(); i = i + 1 {
      if power_to_lufs(z_blocks[i]) > rel_thresh {
        sum_rel = sum_rel + z_blocks[i]
        cnt_rel = cnt_rel + 1
      }
    }
    if cnt_rel > 0 {
      power_to_lufs(sum_rel / cnt_rel.to_double())
    } else {
      FLOOR_DB
    }
  }

  // 2. EBU R128 LRA (3.0 s sliding short-term blocks; adapts gracefully if render < 3.0 s).
  let target_3s = @math.floor(sr * 3.0).to_int()
  let win_s = if n >= target_3s + step {
    target_3s
  } else {
    let half_s = @math.floor(sr * 0.5).to_int()
    if n >= half_s + step { half_s } else { n / 2 }
  }
  let s_lufs : Array[Double] = []
  let s_z : Array[Double] = []
  if win_s >= 16 {
    let mut sp = 0
    while sp + win_s <= n {
      let z = (pref[sp + win_s] - pref[sp]) / win_s.to_double()
      let lk = power_to_lufs(z)
      if lk > -70.0 {
        s_lufs.push(lk)
        s_z.push(z)
      }
      sp = sp + step
    }
  }
  let lra_lu = if s_lufs.length() < 2 {
    0.0
  } else {
    let mut sum_sz = 0.0
    for i = 0; i < s_z.length(); i = i + 1 {
      sum_sz = sum_sz + s_z[i]
    }
    let rel_gate = power_to_lufs(sum_sz / s_z.length().to_double()) - 20.0
    let gated : Array[Double] = []
    for i = 0; i < s_lufs.length(); i = i + 1 {
      if s_lufs[i] >= rel_gate {
        gated.push(s_lufs[i])
      }
    }
    if gated.length() < 2 {
      0.0
    } else {
      gated.sort()
      let m = gated.length()
      let idx10 = @math.floor(0.10 * (m - 1).to_double()).to_int()
      let idx95 = @math.floor(0.95 * (m - 1).to_double()).to_int()
      let diff = gated[idx95] - gated[idx10]
      if diff > 0.0 { diff } else { 0.0 }
    }
  }
  (integrated_lufs, lra_lu)
}

///|
/// Computes stereo RMS in dBFS over a sample slice `[lo, hi)`.
fn slice_rms_dbfs(
  left : FixedArray[Double],
  right : FixedArray[Double],
  lo : Int32,
  hi : Int32,
) -> Double {
  if hi <= lo {
    return FLOOR_DB
  }
  let mut e = 0.0
  let mut cnt = 0
  for i = lo; i < hi; i = i + 1 {
    let l = left[i]
    let r = right[i]
    if !l.is_nan() && !l.is_inf() {
      e = e + l * l
      cnt = cnt + 1
    }
    if !r.is_nan() && !r.is_inf() {
      e = e + r * r
      cnt = cnt + 1
    }
  }
  if cnt == 0 {
    FLOOR_DB
  } else {
    amp_to_dbfs((e / cnt.to_double()).sqrt())
  }
}

///|
/// Evaluates EBU R128 LRA, integrated LUFS, bar-level log-compressed spectral flux,
/// bar spectral centroid CoV, crest factor, PLR, negative-space silence ratio, and section RMS arc.
pub fn evaluate_acoustic_evolution(
  left : FixedArray[Double],
  right : FixedArray[Double],
  sr : Double,
  bar_count : Int32,
  sample_peak : Double,
  rms_dbfs : Double,
  true_peak_dbtp : Double,
) -> AcousticEvoMetrics {
  let n = if left.length() < right.length() { left.length() } else { right.length() }
  if n < 64 || sr <= 0.0 || sr.is_nan() || sr.is_inf() {
    return {
      integrated_lufs: FLOOR_DB,
      lra_lu: 0.0,
      mean_spectral_flux: 0.0,
      centroid_bar_cov: 0.0,
      crest_factor_db: 0.0,
      plr_lu: 0.0,
      negative_space_ratio: 0.0,
      intro_rms_dbfs: FLOOR_DB,
      build_rms_dbfs: FLOOR_DB,
      climax_rms_dbfs: FLOOR_DB,
      outro_rms_dbfs: FLOOR_DB,
      outro_drop_db: 0.0,
    }
  }
  let (integrated_lufs, lra_lu) = compute_lufs_and_lra(left, right, sr)
  let sample_peak_dbfs = amp_to_dbfs(sample_peak)
  let crest_factor_db = if rms_dbfs > FLOOR_DB + 1.0 && sample_peak_dbfs > FLOOR_DB + 1.0 {
    sample_peak_dbfs - rms_dbfs
  } else {
    0.0
  }
  let plr_lu = if integrated_lufs > FLOOR_DB + 1.0 && true_peak_dbtp > FLOOR_DB + 1.0 {
    true_peak_dbtp - integrated_lufs
  } else {
    0.0
  }
  // Negative-space silence ratio: fraction of 50 ms windows with RMS < -30 dBFS.
  let win50_raw = @math.floor(sr * 0.05).to_int()
  let win50 = if win50_raw < 16 { 16 } else { win50_raw }
  let mut silent_wins = 0
  let mut total_wins = 0
  let mut p50 = 0
  while p50 + win50 <= n {
    let w_rms = slice_rms_dbfs(left, right, p50, p50 + win50)
    if w_rms < -30.0 {
      silent_wins = silent_wins + 1
    }
    total_wins = total_wins + 1
    p50 = p50 + win50
  }
  let neg_space = if total_wins > 0 {
    silent_wins.to_double() / total_wins.to_double()
  } else {
    0.0
  }
  // 4-section RMS arc: intro (0..25%), build (25..50%), climax (50..85%), outro (85..100%).
  let i1 = n / 4
  let i2 = n / 2
  let i3 = n * 85 / 100
  let intro_rms = slice_rms_dbfs(left, right, 0, i1)
  let build_rms = slice_rms_dbfs(left, right, i1, i2)
  let climax_rms = slice_rms_dbfs(left, right, i2, i3)
  let outro_rms = slice_rms_dbfs(left, right, i3, n)
  let outro_drop = climax_rms - outro_rms

  // Bar-level log-compressed spectral flux (gamma=100, Müller FMP C6S1) & spectral centroid CoV.
  let bars = if bar_count < 2 { 2 } else if bar_count > 128 { 128 } else { bar_count }
  let bar_len = n / bars
  let fft_n = if bar_len >= 1024 { 1024 } else if bar_len >= 512 { 512 } else { 256 }
  let centroids : Array[Double] = []
  let mut prev_log_spec : FixedArray[Double]? = None
  let mut flux_sum = 0.0
  let mut flux_cnt = 0
  for b = 0; b < bars; b = b + 1 {
    let start = b * bar_len
    if start + fft_n <= n {
      let mono = FixedArray::make(fft_n, 0.0)
      for j = 0; j < fft_n; j = j + 1 {
        let l = left[start + j]
        let r = right[start + j]
        let lf = if l.is_nan() || l.is_inf() { 0.0 } else { l }
        let rf = if r.is_nan() || r.is_inf() { 0.0 } else { r }
        mono[j] = 0.5 * (lf + rf)
      }
      let (amps, fft_size, _) = windowed_single_sided_amp(mono)
      let bin_hz = sr / fft_size.to_double()
      let mut w_sum = 0.0
      let mut a_sum = 0.0
      let log_spec = FixedArray::make(amps.length(), 0.0)
      for k = 1; k < amps.length(); k = k + 1 {
        let a = amps[k]
        w_sum = w_sum + k.to_double() * bin_hz * a
        a_sum = a_sum + a
        log_spec[k] = @math.ln(1.0 + 100.0 * a)
      }
      if a_sum > 1.0e-6 {
        centroids.push(w_sum / a_sum)
      }
      match prev_log_spec {
        None => ()
        Some(prev) => {
          let mut fl = 0.0
          for k = 1; k < log_spec.length(); k = k + 1 {
            let d = log_spec[k] - prev[k]
            if d > 0.0 {
              fl = fl + d
            }
          }
          flux_sum = flux_sum + fl
          flux_cnt = flux_cnt + 1
        }
      }
      prev_log_spec = Some(log_spec)
    }
  }
  let mean_flux = if flux_cnt > 0 { flux_sum / flux_cnt.to_double() } else { 0.0 }
  let centroid_cov = if centroids.length() < 2 {
    0.0
  } else {
    let mut c_sum = 0.0
    for i = 0; i < centroids.length(); i = i + 1 {
      c_sum = c_sum + centroids[i]
    }
    let c_mean = c_sum / centroids.length().to_double()
    if c_mean <= 1.0 {
      0.0
    } else {
      let mut c_var = 0.0
      for i = 0; i < centroids.length(); i = i + 1 {
        let d = centroids[i] - c_mean
        c_var = c_var + d * d
      }
      (c_var / centroids.length().to_double()).sqrt() / c_mean
    }
  }
  {
    integrated_lufs,
    lra_lu,
    mean_spectral_flux: mean_flux,
    centroid_bar_cov: centroid_cov,
    crest_factor_db,
    plr_lu,
    negative_space_ratio: neg_space,
    intro_rms_dbfs: intro_rms,
    build_rms_dbfs: build_rms,
    climax_rms_dbfs: climax_rms,
    outro_rms_dbfs: outro_rms,
    outro_drop_db: outro_drop,
  }
}
