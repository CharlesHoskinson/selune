///|
/// 4-term Blackman-Harris windowed Radix-2 FFT spectral analyzer (`WM-024`).
///
/// Sidelobe suppression: -92 dB (Harris 1978 / CCRMA Spectral Audio Signal Processing),
/// enabling accurate THD, Nyquist aliasing, and spectral centroid measurements.

///|
const BH4_A0 : Double = 0.35875

///|
const BH4_A1 : Double = 0.48829

///|
const BH4_A2 : Double = 0.14128

///|
const BH4_A3 : Double = 0.01168

///|
/// Computes the smallest power of two `>= n` (at least 2).
fn next_power_of_two(n : Int32) -> Int32 {
  let mut p = 2
  while p < n && p < 1073741824 {
    p = p * 2
  }
  p
}

///|
/// Generates a length-`n` 4-term minimum Blackman-Harris analysis window.
pub fn blackman_harris_4term(n : Int32) -> FixedArray[Double] {
  if n <= 0 {
    return FixedArray::make(0, 0.0)
  }
  if n == 1 {
    return FixedArray::make(1, 1.0)
  }
  let win = FixedArray::make(n, 0.0)
  let two_pi = 2.0 * @math.PI
  let denom = n.to_double()
  for i = 0; i < n; i = i + 1 {
    let phase = two_pi * i.to_double() / denom
    win[i] = BH4_A0 -
      BH4_A1 * @math.cos(phase) +
      BH4_A2 * @math.cos(2.0 * phase) -
      BH4_A3 * @math.cos(3.0 * phase)
  }
  win
}

///|
/// In-place iterative Cooley-Tukey Radix-2 FFT over power-of-two buffers `re` and `im`.
pub fn radix2_fft_inplace(
  re : FixedArray[Double],
  im : FixedArray[Double],
) -> Unit {
  let n = re.length()
  if n <= 1 || im.length() != n {
    return
  }
  // Verify power-of-two length before running bit-reversal.
  let mut check = n
  while check > 1 {
    if check % 2 != 0 {
      return
    }
    check = check / 2
  }
  // Bit-reversal permutation.
  let mut j = 0
  for i = 1; i < n; i = i + 1 {
    let mut bit = n / 2
    while j >= bit {
      j = j - bit
      bit = bit / 2
    }
    j = j + bit
    if i < j {
      let tr = re[i]
      re[i] = re[j]
      re[j] = tr
      let ti = im[i]
      im[i] = im[j]
      im[j] = ti
    }
  }
  // Iterative butterfly stages.
  let mut len = 2
  while len <= n {
    let half = len / 2
    let angle = -2.0 * @math.PI / len.to_double()
    let wlen_re = @math.cos(angle)
    let wlen_im = @math.sin(angle)
    let mut i = 0
    while i < n {
      let mut w_re = 1.0
      let mut w_im = 0.0
      for k = 0; k < half; k = k + 1 {
        let u_re = re[i + k]
        let u_im = im[i + k]
        let vr = re[i + k + half]
        let vi = im[i + k + half]
        let v_re = vr * w_re - vi * w_im
        let v_im = vr * w_im + vi * w_re
        re[i + k] = u_re + v_re
        im[i + k] = u_im + v_im
        re[i + k + half] = u_re - v_re
        im[i + k + half] = u_im - v_im
        let next_w_re = w_re * wlen_re - w_im * wlen_im
        let next_w_im = w_re * wlen_im + w_im * wlen_re
        w_re = next_w_re
        w_im = next_w_im
      }
      i = i + len
    }
    len = len * 2
  }
}

///|
/// Computes single-sided coherent-gain-normalized linear magnitudes `amp[0..=fft_size/2]`,
/// the FFT size, and the window Equivalent Noise Bandwidth (`enbw`) using a 4-term
/// Blackman-Harris window with zero-padding to the next power of two.
fn windowed_single_sided_amp(
  samples : FixedArray[Double],
) -> (FixedArray[Double], Int32, Double) {
  let n = samples.length()
  if n == 0 {
    return (FixedArray::make(0, 0.0), 0, 1.0)
  }
  let fft_size = next_power_of_two(n)
  let win = blackman_harris_4term(n)
  let re = FixedArray::make(fft_size, 0.0)
  let im = FixedArray::make(fft_size, 0.0)
  let mut win_sum = 0.0
  let mut win_sq_sum = 0.0
  for i = 0; i < n; i = i + 1 {
    let w = win[i]
    win_sum = win_sum + w
    win_sq_sum = win_sq_sum + w * w
    let x = samples[i]
    re[i] = if x.is_nan() || x.is_inf() { 0.0 } else { x * w }
  }
  radix2_fft_inplace(re, im)
  let half = fft_size / 2
  let amps = FixedArray::make(half + 1, 0.0)
  let norm = if win_sum > 1.0e-12 { win_sum } else { 1.0 }
  for k = 0; k <= half; k = k + 1 {
    let mag = @math.hypot(re[k], im[k])
    let scale = if k == 0 || k == half { 1.0 / norm } else { 2.0 / norm }
    amps[k] = mag * scale
  }
  let enbw = if win_sum > 1.0e-12 {
    fft_size.to_double() * win_sq_sum / (win_sum * win_sum)
  } else {
    1.0
  }
  (amps, fft_size, enbw)
}

///|
/// Computes the single-sided 4-term Blackman-Harris windowed FFT magnitude spectrum in dBFS
/// (`fft_size / 2 + 1` bins, where a full-scale coherent sine peaks at `0.0 dBFS`).
pub fn fft_magnitude_db(samples : FixedArray[Double]) -> Array[Double] {
  let (amps, _, _) = windowed_single_sided_amp(samples)
  let out : Array[Double] = []
  for k = 0; k < amps.length(); k = k + 1 {
    out.push(amp_to_dbfs(amps[k]))
  }
  out
}

///|
/// Computes the linear-magnitude-weighted spectral centroid in Hz (excluding DC bin 0).
pub fn spectral_centroid_hz(
  samples : FixedArray[Double],
  sr : Double,
) -> Double {
  if samples.length() < 2 || sr <= 0.0 || sr.is_nan() || sr.is_inf() {
    return 0.0
  }
  let (amps, fft_size, _) = windowed_single_sided_amp(samples)
  let bin_hz = sr / fft_size.to_double()
  let mut weighted = 0.0
  let mut total = 0.0
  for k = 1; k < amps.length(); k = k + 1 {
    let a = amps[k]
    weighted = weighted + k.to_double() * bin_hz * a
    total = total + a
  }
  if total <= 1.0e-12 {
    0.0
  } else {
    weighted / total
  }
}

///|
/// Measures fundamental level (dBFS), harmonic distortion (`thd_db`, dBc),
/// non-harmonic aliasing + noise floor (`aliasing_db`, dBc), and `thd_plus_noise_db`
/// using a 4-term Blackman-Harris windowed Radix-2 FFT.
pub fn measure_thd_and_aliasing_db(
  samples : FixedArray[Double],
  sr : Double,
  fundamental_hz : Double,
) -> ThdAliasingReport {
  if samples.length() < 8 ||
    sr <= 0.0 ||
    sr.is_nan() ||
    sr.is_inf() ||
    fundamental_hz <= 0.0 ||
    fundamental_hz >= sr * 0.5 {
    return {
      fundamental_hz,
      fundamental_db: FLOOR_DB,
      thd_db: FLOOR_DB,
      aliasing_db: FLOOR_DB,
      thd_plus_noise_db: FLOOR_DB,
    }
  }
  let (amps, fft_size, enbw) = windowed_single_sided_amp(samples)
  let half = fft_size / 2
  let classified = FixedArray::make(half + 1, false)
  classified[0] = true // Exclude DC bin from distortion/aliasing metrics.
  let lobe_half_width = 3
  let f0_bin = @math.floor(
    fundamental_hz * fft_size.to_double() / sr + 0.5,
  ).to_int()
  // 1. Fundamental lobe power.
  let mut p_fund = 0.0
  let lo0 = if f0_bin - lobe_half_width < 1 {
    1
  } else {
    f0_bin - lobe_half_width
  }
  let hi0 = if f0_bin + lobe_half_width > half {
    half
  } else {
    f0_bin + lobe_half_width
  }
  for k = lo0; k <= hi0; k = k + 1 {
    classified[k] = true
    p_fund = p_fund + amps[k] * amps[k]
  }
  // 2. Integer harmonic lobes strictly below Nyquist.
  let mut p_harm = 0.0
  let mut h = 2
  while h.to_double() * fundamental_hz < sr * 0.5 {
    let h_bin = @math.floor(
      h.to_double() * fundamental_hz * fft_size.to_double() / sr + 0.5,
    ).to_int()
    let lo = if h_bin - lobe_half_width < 1 {
      1
    } else {
      h_bin - lobe_half_width
    }
    let hi = if h_bin + lobe_half_width > half {
      half
    } else {
      h_bin + lobe_half_width
    }
    for k = lo; k <= hi; k = k + 1 {
      if !classified[k] {
        classified[k] = true
        p_harm = p_harm + amps[k] * amps[k]
      }
    }
    h = h + 1
  }
  // 3. Remaining non-DC, non-harmonic bins measure aliasing foldover + noise floor.
  let mut p_alias = 0.0
  for k = 1; k <= half; k = k + 1 {
    if !classified[k] {
      p_alias = p_alias + amps[k] * amps[k]
    }
  }
  let fund_amp = (p_fund / enbw).sqrt()
  {
    fundamental_hz,
    fundamental_db: amp_to_dbfs(fund_amp),
    thd_db: power_ratio_to_db(p_harm, p_fund),
    aliasing_db: power_ratio_to_db(p_alias, p_fund),
    thd_plus_noise_db: power_ratio_to_db(p_harm + p_alias, p_fund),
  }
}
