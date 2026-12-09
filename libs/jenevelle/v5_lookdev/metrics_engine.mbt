///|
/// Production radiometric & perceptual lookdev comparator (`SWB5-068`,
/// `SWB5-069`, `SWB5-070`, `SWB5-071`), exact CIE Lab D65 / CIEDE2000,
/// separable local Gaussian SSIM, PSNR, batch profile calibrator, RC4
/// round-trip preservation verifier, and JS ESM bridge entrypoints.

///|
fn clamp_double(x : Double, lo : Double, hi : Double) -> Double {
  if x < lo {
    lo
  } else if x > hi {
    hi
  } else {
    x
  }
}

///|
/// Exact IEC 61966-2-1 sRGB EOTF (display sRGB channel in [0, 1] -> linear).
pub fn srgb_channel_to_linear(c : Double) -> Double {
  let v = clamp_double(c, 0.0, 1.0)
  if v <= 0.04045 {
    v / 12.92
  } else {
    @math.pow((v + 0.055) / 1.055, 2.4)
  }
}

///|
/// Exact IEC 61966-2-1 sRGB OETF (linear channel in [0, 1] -> display sRGB).
pub fn linear_channel_to_srgb(c : Double) -> Double {
  let v = clamp_double(c, 0.0, 1.0)
  if v <= 0.0031308 {
    12.92 * v
  } else {
    1.055 * @math.pow(v, 1.0 / 2.4) - 0.055
  }
}

///|
/// Rec.709 luminance weight projection.
pub fn rec709_luminance(r : Double, g : Double, b : Double) -> Double {
  0.2126 * r + 0.7152 * g + 0.0722 * b
}

///|
fn lab_f(t : Double) -> Double {
  let delta = 6.0 / 29.0
  let threshold = delta * delta * delta
  if t > threshold {
    @math.pow(t, 1.0 / 3.0)
  } else {
    t / (3.0 * delta * delta) + 4.0 / 29.0
  }
}

///|
/// Converts display-encoded sRGB `[0, 1]^3` to CIE L*a*b* under D65 whitepoint
/// `(Xn=0.95047, Yn=1.00000, Zn=1.08883)`.
pub fn srgb_to_d65_lab(
  r : Double,
  g : Double,
  b : Double,
) -> (Double, Double, Double) {
  let rl = srgb_channel_to_linear(r)
  let gl = srgb_channel_to_linear(g)
  let bl = srgb_channel_to_linear(b)
  let x = 0.4124564 * rl + 0.3575761 * gl + 0.1804375 * bl
  let y = 0.2126729 * rl + 0.7151522 * gl + 0.0721750 * bl
  let z = 0.0193339 * rl + 0.1191920 * gl + 0.9503041 * bl
  let fx = lab_f(x / 0.95047)
  let fy = lab_f(y / 1.0)
  let fz = lab_f(z / 1.08883)
  let l_star = 116.0 * fy - 16.0
  let a_star = 500.0 * (fx - fy)
  let b_star = 200.0 * (fy - fz)
  (l_star, a_star, b_star)
}

///|
fn deg_to_rad(deg : Double) -> Double {
  deg * @math.PI / 180.0
}

///|
fn rad_to_deg(rad : Double) -> Double {
  rad * 180.0 / @math.PI
}

///|
/// Exact Sharma-Wu-Dalal (2005) CIEDE2000 perceptual color difference (`kL=kC=kH=1`).
pub fn ciede2000_delta_e(
  lab1 : (Double, Double, Double),
  lab2 : (Double, Double, Double),
) -> Double {
  let (l1, a1, b1) = lab1
  let (l2, a2, b2) = lab2
  let c1 = (a1 * a1 + b1 * b1).sqrt()
  let c2 = (a2 * a2 + b2 * b2).sqrt()
  let c_bar = 0.5 * (c1 + c2)
  let c_bar7 = @math.pow(c_bar, 7.0)
  let p25_7 = 6103515625.0 // 25^7
  let g_factor = 0.5 * (1.0 - (c_bar7 / (c_bar7 + p25_7)).sqrt())
  let a1_p = (1.0 + g_factor) * a1
  let a2_p = (1.0 + g_factor) * a2
  let c1_p = (a1_p * a1_p + b1 * b1).sqrt()
  let c2_p = (a2_p * a2_p + b2 * b2).sqrt()
  let h1_p = if c1_p == 0.0 {
    0.0
  } else {
    let ang = rad_to_deg(@math.atan2(b1, a1_p))
    if ang < 0.0 {
      ang + 360.0
    } else {
      ang
    }
  }
  let h2_p = if c2_p == 0.0 {
    0.0
  } else {
    let ang = rad_to_deg(@math.atan2(b2, a2_p))
    if ang < 0.0 {
      ang + 360.0
    } else {
      ang
    }
  }
  let delta_l_p = l2 - l1
  let delta_c_p = c2_p - c1_p
  let delta_h_p_deg = if c1_p * c2_p == 0.0 {
    0.0
  } else {
    let diff = h2_p - h1_p
    if abs_double(diff) <= 180.0 {
      diff
    } else if diff > 180.0 {
      diff - 360.0
    } else {
      diff + 360.0
    }
  }
  let delta_big_h_p = 2.0 *
    (c1_p * c2_p).sqrt() *
    @math.sin(deg_to_rad(delta_h_p_deg * 0.5))
  let l_bar_p = 0.5 * (l1 + l2)
  let c_bar_p = 0.5 * (c1_p + c2_p)
  let h_bar_p = if c1_p * c2_p == 0.0 {
    h1_p + h2_p
  } else if abs_double(h1_p - h2_p) <= 180.0 {
    0.5 * (h1_p + h2_p)
  } else if h1_p + h2_p < 360.0 {
    0.5 * (h1_p + h2_p + 360.0)
  } else {
    0.5 * (h1_p + h2_p - 360.0)
  }
  let t = 1.0 -
    0.17 * @math.cos(deg_to_rad(h_bar_p - 30.0)) +
    0.24 * @math.cos(deg_to_rad(2.0 * h_bar_p)) +
    0.32 * @math.cos(deg_to_rad(3.0 * h_bar_p + 6.0)) -
    0.20 * @math.cos(deg_to_rad(4.0 * h_bar_p - 63.0))
  let theta_term = (h_bar_p - 275.0) / 25.0
  let delta_theta = 30.0 * @math.exp(-(theta_term * theta_term))
  let c_bar_p7 = @math.pow(c_bar_p, 7.0)
  let r_c = 2.0 * (c_bar_p7 / (c_bar_p7 + p25_7)).sqrt()
  let l50 = l_bar_p - 50.0
  let l50_sq = l50 * l50
  let s_l = 1.0 + 0.015 * l50_sq / (20.0 + l50_sq).sqrt()
  let s_c = 1.0 + 0.045 * c_bar_p
  let s_h = 1.0 + 0.015 * c_bar_p * t
  let r_t = -@math.sin(deg_to_rad(2.0 * delta_theta)) * r_c
  let dl = delta_l_p / s_l
  let dc = delta_c_p / s_c
  let dh = delta_big_h_p / s_h
  let sum = dl * dl + dc * dc + dh * dh + r_t * dc * dh
  if sum <= 0.0 {
    0.0
  } else {
    sum.sqrt()
  }
}

///|
/// Computes scene-linear radiometric ROI metrics (`SWB5-069`):
/// mean/max RMS linear RGB error, ROI linear energy, relative energy delta,
/// HDR peak centroid displacement (px), and highlight FWHM width relative delta.
pub fn compute_roi_linear_metrics(
  ref_rgb : Array[Double],
  cand_rgb : Array[Double],
  mask : Array[Bool],
  width : Int,
  height : Int,
) -> Result[LinearRoiMetrics, LookdevError] {
  if width <= 0 || height <= 0 {
    return Err(InvalidMetricRecord("width and height must be positive"))
  }
  let total_px = width * height
  let expected_len = total_px * 3
  if ref_rgb.length() != expected_len ||
    cand_rgb.length() != expected_len ||
    mask.length() != total_px {
    return Err(
      InvalidMetricRecord(
        "linear RGB and mask buffer lengths do not match width*height",
      ),
    )
  }
  let mut count = 0
  let mut sum_err = 0.0
  let mut max_err = 0.0
  let mut ref_energy = 0.0
  let mut cand_energy = 0.0
  let mut ref_peak = 0.0
  let mut cand_peak = 0.0
  for i = 0; i < total_px; i = i + 1 {
    if !mask[i] {
      continue
    }
    let base = i * 3
    let r0 = ref_rgb[base]
    let g0 = ref_rgb[base + 1]
    let b0 = ref_rgb[base + 2]
    let r1 = cand_rgb[base]
    let g1 = cand_rgb[base + 1]
    let b1 = cand_rgb[base + 2]
    if !is_finite_double(r0) ||
      !is_finite_double(g0) ||
      !is_finite_double(b0) ||
      !is_finite_double(r1) ||
      !is_finite_double(g1) ||
      !is_finite_double(b1) {
      return Err(
        NonFiniteScore("non-finite scene-linear pixel value inside ROI mask"),
      )
    }
    let dr = r1 - r0
    let dg = g1 - g0
    let db = b1 - b0
    let px_err = ((dr * dr + dg * dg + db * db) / 3.0).sqrt()
    sum_err = sum_err + px_err
    if px_err > max_err {
      max_err = px_err
    }
    let lum0 = rec709_luminance(r0, g0, b0)
    let lum1 = rec709_luminance(r1, g1, b1)
    let pos_lum0 = if lum0 > 0.0 { lum0 } else { 0.0 }
    let pos_lum1 = if lum1 > 0.0 { lum1 } else { 0.0 }
    ref_energy = ref_energy + pos_lum0
    cand_energy = cand_energy + pos_lum1
    if pos_lum0 > ref_peak {
      ref_peak = pos_lum0
    }
    if pos_lum1 > cand_peak {
      cand_peak = pos_lum1
    }
    count = count + 1
  }
  if count == 0 {
    return Err(InvalidMetricRecord("ROI mask selected zero pixels"))
  }
  let mean_err = sum_err / count.to_double()
  let denom_energy = if ref_energy > 1.0e-6 { ref_energy } else { 1.0e-6 }
  let roi_energy_rel_err = abs_double(cand_energy - ref_energy) / denom_energy

  // Compute HDR peak centroid (>= 90% peak) and highlight FWHM width (>= 50% peak).
  let ref_peak_thresh = 0.90 * ref_peak
  let cand_peak_thresh = 0.90 * cand_peak
  let ref_fwhm_thresh = 0.50 * ref_peak
  let cand_fwhm_thresh = 0.50 * cand_peak
  let mut ref_wx = 0.0
  let mut ref_wy = 0.0
  let mut ref_w = 0.0
  let mut cand_wx = 0.0
  let mut cand_wy = 0.0
  let mut cand_w = 0.0
  let mut ref_fwhm_area = 0.0
  let mut cand_fwhm_area = 0.0
  for y = 0; y < height; y = y + 1 {
    let row = y * width
    for x = 0; x < width; x = x + 1 {
      let idx = row + x
      if !mask[idx] {
        continue
      }
      let base = idx * 3
      let lum0 = rec709_luminance(
        ref_rgb[base],
        ref_rgb[base + 1],
        ref_rgb[base + 2],
      )
      let lum1 = rec709_luminance(
        cand_rgb[base],
        cand_rgb[base + 1],
        cand_rgb[base + 2],
      )
      if ref_peak > 1.0e-6 {
        if lum0 >= ref_peak_thresh {
          ref_wx = ref_wx + x.to_double() * lum0
          ref_wy = ref_wy + y.to_double() * lum0
          ref_w = ref_w + lum0
        }
        if lum0 >= ref_fwhm_thresh {
          ref_fwhm_area = ref_fwhm_area + 1.0
        }
      }
      if cand_peak > 1.0e-6 {
        if lum1 >= cand_peak_thresh {
          cand_wx = cand_wx + x.to_double() * lum1
          cand_wy = cand_wy + y.to_double() * lum1
          cand_w = cand_w + lum1
        }
        if lum1 >= cand_fwhm_thresh {
          cand_fwhm_area = cand_fwhm_area + 1.0
        }
      }
    }
  }
  let peak_err_px = if ref_w > 0.0 && cand_w > 0.0 {
    let dx = cand_wx / cand_w - ref_wx / ref_w
    let dy = cand_wy / cand_w - ref_wy / ref_w
    (dx * dx + dy * dy).sqrt()
  } else {
    0.0
  }
  let ref_radius = (ref_fwhm_area / @math.PI).sqrt()
  let cand_radius = (cand_fwhm_area / @math.PI).sqrt()
  let denom_radius = if ref_radius > 1.0e-6 { ref_radius } else { 1.0e-6 }
  let highlight_width_rel_err = abs_double(cand_radius - ref_radius) /
    denom_radius
  Ok({
    pixel_count: count,
    mean_linear_rgb_err: mean_err,
    max_linear_rgb_err: max_err,
    ref_roi_energy: ref_energy,
    cand_roi_energy: cand_energy,
    roi_energy_rel_err,
    hdr_peak_location_err_px: peak_err_px,
    highlight_width_rel_err,
  })
}

///|
fn reflect_index(idx : Int, len : Int, mode : SsimBorderMode) -> Int {
  if len <= 1 {
    return 0
  }
  match mode {
    ClampEdge | Valid =>
      if idx < 0 {
        0
      } else if idx >= len {
        len - 1
      } else {
        idx
      }
    Reflect101 => {
      let mut i = idx
      while i < 0 || i >= len {
        if i < 0 {
          i = -i
        }
        if i >= len {
          i = 2 * len - 2 - i
        }
      }
      i
    }
  }
}

///|
fn build_gaussian_kernel_1d(window_size : Int, sigma : Double) -> Array[Double] {
  let half = window_size / 2
  let k : Array[Double] = []
  let mut sum = 0.0
  let denom = 2.0 * sigma * sigma
  for i = -half; i <= half; i = i + 1 {
    let d = i.to_double()
    let w = @math.exp(-(d * d) / denom)
    k.push(w)
    sum = sum + w
  }
  for i = 0; i < k.length(); i = i + 1 {
    k[i] = k[i] / sum
  }
  k
}

///|
fn blur_2d_separable(
  src : Array[Double],
  width : Int,
  height : Int,
  kernel : Array[Double],
  mode : SsimBorderMode,
) -> Array[Double] {
  let total = width * height
  let half = kernel.length() / 2
  let tmp : Array[Double] = Array::make(total, 0.0)
  for y = 0; y < height; y = y + 1 {
    let row = y * width
    for x = 0; x < width; x = x + 1 {
      let mut acc = 0.0
      for ki = 0; ki < kernel.length(); ki = ki + 1 {
        let sx = reflect_index(x + ki - half, width, mode)
        acc = acc + src[row + sx] * kernel[ki]
      }
      tmp[row + x] = acc
    }
  }
  let out : Array[Double] = Array::make(total, 0.0)
  for y = 0; y < height; y = y + 1 {
    let row = y * width
    for x = 0; x < width; x = x + 1 {
      let mut acc = 0.0
      for ki = 0; ki < kernel.length(); ki = ki + 1 {
        let sy = reflect_index(y + ki - half, height, mode)
        acc = acc + tmp[sy * width + x] * kernel[ki]
      }
      out[row + x] = acc
    }
  }
  out
}

///|
/// Computes perceptual display-encoded ROI metrics (`SWB5-069`):
/// mean CIEDE2000 (D65 Lab), local Gaussian `SSIM` & `1 - SSIM` in normalized
/// Rec.709 display luminance, and PSNR (dB).
pub fn compute_roi_perceptual_metrics(
  ref_srgb : Array[Double],
  cand_srgb : Array[Double],
  mask : Array[Bool],
  width : Int,
  height : Int,
  ssim_profile : SsimKernelProfile,
) -> Result[PerceptualRoiMetrics, LookdevError] {
  match validate_ssim_profile(ssim_profile) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  if width <= 0 || height <= 0 {
    return Err(InvalidMetricRecord("width and height must be positive"))
  }
  let total_px = width * height
  let expected_len = total_px * 3
  if ref_srgb.length() != expected_len ||
    cand_srgb.length() != expected_len ||
    mask.length() != total_px {
    return Err(
      InvalidMetricRecord(
        "display sRGB and mask buffer lengths do not match width*height",
      ),
    )
  }
  let lum0 : Array[Double] = Array::make(total_px, 0.0)
  let lum1 : Array[Double] = Array::make(total_px, 0.0)
  let lum0_sq : Array[Double] = Array::make(total_px, 0.0)
  let lum1_sq : Array[Double] = Array::make(total_px, 0.0)
  let lum01 : Array[Double] = Array::make(total_px, 0.0)
  let mut count = 0
  let mut sum_de2000 = 0.0
  let mut sum_sq_rgb = 0.0
  for i = 0; i < total_px; i = i + 1 {
    let base = i * 3
    let r0 = ref_srgb[base]
    let g0 = ref_srgb[base + 1]
    let b0 = ref_srgb[base + 2]
    let r1 = cand_srgb[base]
    let g1 = cand_srgb[base + 1]
    let b1 = cand_srgb[base + 2]
    if !is_finite_double(r0) ||
      !is_finite_double(g0) ||
      !is_finite_double(b0) ||
      !is_finite_double(r1) ||
      !is_finite_double(g1) ||
      !is_finite_double(b1) {
      return Err(NonFiniteScore("non-finite display sRGB pixel value"))
    }
    let cr0 = clamp_double(r0, 0.0, 1.0)
    let cg0 = clamp_double(g0, 0.0, 1.0)
    let cb0 = clamp_double(b0, 0.0, 1.0)
    let cr1 = clamp_double(r1, 0.0, 1.0)
    let cg1 = clamp_double(g1, 0.0, 1.0)
    let cb1 = clamp_double(b1, 0.0, 1.0)
    let y0 = ssim_profile.luma_r * cr0 +
      ssim_profile.luma_g * cg0 +
      ssim_profile.luma_b * cb0
    let y1 = ssim_profile.luma_r * cr1 +
      ssim_profile.luma_g * cg1 +
      ssim_profile.luma_b * cb1
    lum0[i] = y0
    lum1[i] = y1
    lum0_sq[i] = y0 * y0
    lum1_sq[i] = y1 * y1
    lum01[i] = y0 * y1
    if mask[i] {
      let lab0 = srgb_to_d65_lab(cr0, cg0, cb0)
      let lab1 = srgb_to_d65_lab(cr1, cg1, cb1)
      sum_de2000 = sum_de2000 + ciede2000_delta_e(lab0, lab1)
      let dr = cr1 - cr0
      let dg = cg1 - cg0
      let db = cb1 - cb0
      sum_sq_rgb = sum_sq_rgb + dr * dr + dg * dg + db * db
      count = count + 1
    }
  }
  if count == 0 {
    return Err(InvalidMetricRecord("ROI mask selected zero pixels"))
  }
  let kernel = build_gaussian_kernel_1d(
    ssim_profile.window_size,
    ssim_profile.sigma,
  )
  let mu0 = blur_2d_separable(
    lum0,
    width,
    height,
    kernel,
    ssim_profile.border_mode,
  )
  let mu1 = blur_2d_separable(
    lum1,
    width,
    height,
    kernel,
    ssim_profile.border_mode,
  )
  let mu0_sq_blur = blur_2d_separable(
    lum0_sq,
    width,
    height,
    kernel,
    ssim_profile.border_mode,
  )
  let mu1_sq_blur = blur_2d_separable(
    lum1_sq,
    width,
    height,
    kernel,
    ssim_profile.border_mode,
  )
  let mu01_blur = blur_2d_separable(
    lum01,
    width,
    height,
    kernel,
    ssim_profile.border_mode,
  )
  let c1 = ssim_profile.k1 *
    ssim_profile.dynamic_range_l *
    (ssim_profile.k1 * ssim_profile.dynamic_range_l)
  let c2 = ssim_profile.k2 *
    ssim_profile.dynamic_range_l *
    (ssim_profile.k2 * ssim_profile.dynamic_range_l)
  let mut sum_ssim = 0.0
  let mut ssim_count = 0
  let half = ssim_profile.window_size / 2
  for y = 0; y < height; y = y + 1 {
    if ssim_profile.border_mode == Valid &&
      (y < half || y >= height - half) &&
      height > ssim_profile.window_size {
      continue
    }
    let row = y * width
    for x = 0; x < width; x = x + 1 {
      if ssim_profile.border_mode == Valid &&
        (x < half || x >= width - half) &&
        width > ssim_profile.window_size {
        continue
      }
      let i = row + x
      if !mask[i] {
        continue
      }
      let m0 = mu0[i]
      let m1 = mu1[i]
      let m0_sq = m0 * m0
      let m1_sq = m1 * m1
      let m01 = m0 * m1
      let raw_s0 = mu0_sq_blur[i] - m0_sq
      let raw_s1 = mu1_sq_blur[i] - m1_sq
      let s0_sq = if raw_s0 > 0.0 { raw_s0 } else { 0.0 }
      let s1_sq = if raw_s1 > 0.0 { raw_s1 } else { 0.0 }
      let s01 = mu01_blur[i] - m01
      let num = (2.0 * m01 + c1) * (2.0 * s01 + c2)
      let den = (m0_sq + m1_sq + c1) * (s0_sq + s1_sq + c2)
      let val = if den > 0.0 { clamp_double(num / den, -1.0, 1.0) } else { 1.0 }
      sum_ssim = sum_ssim + val
      ssim_count = ssim_count + 1
    }
  }
  let mean_ssim = if ssim_count > 0 {
    sum_ssim / ssim_count.to_double()
  } else {
    1.0
  }
  let one_minus_ssim = clamp_double(1.0 - mean_ssim, 0.0, 2.0)
  let mse = sum_sq_rgb / (3.0 * count.to_double())
  let psnr_db = if mse <= 1.0e-12 {
    100.0
  } else {
    10.0 * @math.log10(1.0 / mse)
  }
  Ok({
    pixel_count: count,
    ciede2000_d65_lab: sum_de2000 / count.to_double(),
    ssim_luma: mean_ssim,
    one_minus_ssim_luma: one_minus_ssim,
    psnr_db,
  })
}

///|
/// Full production shaded ROI pair comparator (`SWB5-068` + `SWB5-069`).
/// Enforces `validate_capture_pair_identity` (delegating to proved kernel
/// `v5_proofs::capture_identity_equal`) BEFORE computing any pixel metrics.
pub fn compare_shaded_roi_buffers(
  reference : LookdevCaptureRecord,
  candidate : LookdevCaptureRecord,
  fixture : FixtureKind,
  roi_id : String,
  ref_linear_rgb : Array[Double],
  cand_linear_rgb : Array[Double],
  ref_display_srgb : Array[Double],
  cand_display_srgb : Array[Double],
  mask : Array[Bool],
  width : Int,
  height : Int,
  ssim_profile : SsimKernelProfile,
) -> Result[LookdevMetricRecord, LookdevError] {
  match validate_capture_pair_identity(reference, candidate) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let lin = match
    compute_roi_linear_metrics(
      ref_linear_rgb, cand_linear_rgb, mask, width, height,
    ) {
    Ok(m) => m
    Err(e) => return Err(e)
  }
  let perc = match
    compute_roi_perceptual_metrics(
      ref_display_srgb, cand_display_srgb, mask, width, height, ssim_profile,
    ) {
    Ok(m) => m
    Err(e) => return Err(e)
  }
  let is_chrome_peak = fixture == ChromeSphere &&
    roi_id == "chrome_sphere_reflection_peak"
  let is_chrome_width = fixture == ChromeSphere &&
    roi_id == "chrome_sphere_highlight_width"
  let rec : LookdevMetricRecord = {
    fixture,
    roi_id,
    mask_digest: reference.identity.mask_digest,
    linear_domain: PreTonemapSceneLinearRgb,
    display_domain: PostTonemapDisplaySrgbD65Lab,
    ssim_domain: PostTonemapDisplayLuminance,
    mean_linear_rgb_err: lin.mean_linear_rgb_err,
    max_linear_rgb_err: lin.max_linear_rgb_err,
    ciede2000_d65_lab: perc.ciede2000_d65_lab,
    one_minus_ssim_luma: perc.one_minus_ssim_luma,
    ssim_profile,
    hdr_peak_location_err_px: if is_chrome_peak {
      Some(lin.hdr_peak_location_err_px)
    } else {
      None
    },
    roi_energy_rel_err: if is_chrome_peak {
      Some(lin.roi_energy_rel_err)
    } else {
      None
    },
    highlight_width_rel_err: if is_chrome_width {
      Some(lin.highlight_width_rel_err)
    } else {
      None
    },
  }
  match validate_metric_record(rec) {
    Err(e) => return Err(e)
    Ok(_) => Ok(rec)
  }
}

///|
/// Aggregates a sealed engine/backend calibration profile (`SWB5-070`) and
/// verifies complete `SPEC-R2-M01` coverage of all 36 required `(roi, metric)`
/// targets. Any `Unknown` / non-separating envelope blocks profile qualification.
pub fn summarize_calibrated_profile(
  profile_id : String,
  engine : ReferenceEngine,
  backend : BackendProfileKind,
  envelopes : Array[SealedRoiEnvelope],
  fault_mappings : Array[RoiFaultMappingEntry],
) -> Result[CalibratedProfileSummary, LookdevError] {
  let expected_targets = match
    validate_roi_fault_coverage(canonical_v5_required_rois(), fault_mappings) {
    Ok(n) => n
    Err(e) => return Err(e)
  }
  let mut sep = 0
  let mut unk = 0
  for env in envelopes {
    if env.engine != engine {
      return Err(
        InvalidCaptureRole(
          "envelope engine mismatch inside profile " + profile_id,
        ),
      )
    }
    if env.backend != backend {
      return Err(
        InvalidCaptureRole(
          "envelope backend mismatch inside profile " + profile_id,
        ),
      )
    }
    if env.verdict == Passed && !env.blocks_qualification {
      sep = sep + 1
    } else {
      unk = unk + 1
    }
  }
  let verdict = if envelopes.length() == expected_targets && unk == 0 {
    Passed
  } else {
    Unknown
  }
  Ok({
    profile_id,
    engine,
    backend,
    total_envelopes: envelopes.length(),
    separating_count: sep,
    unknown_count: unk,
    verdict,
  })
}

///|
/// Verifies carried RC4 `SWB4-244` animated asymmetric rig round-trip
/// preservation (`SWB5-071`) with unchanged tolerances and 4 negative controls.
pub fn verify_rc4_round_trip_preservation(
  obs : Rc4RoundTripObservation,
  tol : Rc4RoundTripCarryForward,
) -> Result[Rc4RoundTripPreservationVerdict, LookdevError] {
  if !obs.rational_sample.is_valid() {
    return Err(
      InvalidIdentityField(
        "rational_sample",
        "RC4 round-trip sample clock is invalid",
      ),
    )
  }
  if obs.scene_revision != obs.expected_scene_revision {
    return Err(
      IdentityMismatch(
        "scene_revision",
        obs.expected_scene_revision.to_string(),
        obs.scene_revision.to_string(),
      ),
    )
  }
  if obs.clip_id != obs.expected_clip_id {
    return Err(
      IdentityMismatch("clip_id", obs.expected_clip_id, obs.clip_id),
    )
  }
  if obs.artifact_digest != obs.expected_artifact_digest ||
    obs.artifact_digest != tol.asymmetric_rig_sha256 {
    return Err(
      IdentityMismatch(
        "artifact_digest",
        tol.asymmetric_rig_sha256,
        obs.artifact_digest,
      ),
    )
  }
  let mut sample_pinned = false
  for s in tol.rational_samples {
    if s.equals_canonical(obs.rational_sample) {
      sample_pinned = true
      break
    }
  }
  if !sample_pinned {
    return Err(
      IdentityMismatch(
        "rational_sample",
        "0/24|6/24|12/24|18/24",
        obs.rational_sample.to_wire_string(),
      ),
    )
  }
  if obs.joints.length() == 0 {
    return Err(
      InvalidMetricRecord("RC4 round-trip observation has zero joint samples"),
    )
  }
  if !is_finite_double(obs.silhouette_iou) ||
    !is_finite_double(obs.silhouette_chamfer_px) ||
    !is_finite_double(obs.bbox_delta_px) {
    return Err(NonFiniteScore("RC4 silhouette metrics must be finite"))
  }
  let mut max_pos = 0.0
  let mut max_rot = 0.0
  for j in obs.joints {
    if !is_finite_double(j.pos_err_m) ||
      j.pos_err_m < 0.0 ||
      !is_finite_double(j.rot_err_rad) ||
      j.rot_err_rad < 0.0 {
      return Err(
        NonFiniteScore("joint error must be finite and >= 0 for " + j.name),
      )
    }
    if j.pos_err_m > max_pos {
      max_pos = j.pos_err_m
    }
    if j.rot_err_rad > max_rot {
      max_rot = j.rot_err_rad
    }
  }
  let failures : Array[String] = []
  if !obs.shading_excluded {
    failures.push("silhouette_check_must_exclude_shading")
  }
  if max_pos > tol.max_joint_pos_err_m {
    failures.push(
      "max_joint_pos_err_m=" +
      max_pos.to_string() +
      " > " +
      tol.max_joint_pos_err_m.to_string(),
    )
  }
  if max_rot > tol.max_joint_rot_err_rad {
    failures.push(
      "max_joint_rot_err_rad=" +
      max_rot.to_string() +
      " > " +
      tol.max_joint_rot_err_rad.to_string(),
    )
  }
  if obs.silhouette_iou < tol.min_silhouette_iou {
    failures.push(
      "silhouette_iou=" +
      obs.silhouette_iou.to_string() +
      " < " +
      tol.min_silhouette_iou.to_string(),
    )
  }
  if obs.silhouette_chamfer_px > tol.max_silhouette_chamfer_px {
    failures.push(
      "silhouette_chamfer_px=" +
      obs.silhouette_chamfer_px.to_string() +
      " > " +
      tol.max_silhouette_chamfer_px.to_string(),
    )
  }
  if obs.bbox_delta_px > tol.max_bbox_delta_px {
    failures.push(
      "bbox_delta_px=" +
      obs.bbox_delta_px.to_string() +
      " > " +
      tol.max_bbox_delta_px.to_string(),
    )
  }
  let verdict = if failures.length() == 0 { Passed } else { Failed }
  Ok({
    criteria_version: tol.criteria_version,
    rational_sample: obs.rational_sample,
    max_joint_pos_err_m: max_pos,
    max_joint_rot_err_rad: max_rot,
    silhouette_iou: obs.silhouette_iou,
    silhouette_chamfer_px: obs.silhouette_chamfer_px,
    bbox_delta_px: obs.bbox_delta_px,
    verdict,
    failure_reasons: failures,
  })
}

///|
fn parse_engine_wire(s : String) -> ReferenceEngine? {
  match s {
    "cycles" => Some(Cycles)
    "eevee" => Some(Eevee)
    _ => None
  }
}

///|
fn parse_backend_wire(s : String) -> BackendProfileKind? {
  match s {
    "webgpu" => Some(WebGpu)
    "webgl2" => Some(WebGl2)
    _ => None
  }
}

///|
fn parse_fixture_wire(s : String) -> FixtureKind? {
  match s {
    "macbeth_chart" => Some(MacbethChart)
    "grayball" => Some(Grayball)
    "chrome_sphere" => Some(ChromeSphere)
    "material_ball" => Some(MaterialBall)
    "animated_asymmetric_rig" => Some(AnimatedAsymmetricRig)
    _ => None
  }
}

///|
fn parse_metric_wire(s : String) -> MetricKind? {
  match s {
    "mean_linear_rgb_err" => Some(MeanLinearRgbErr)
    "max_linear_rgb_err" => Some(MaxLinearRgbErr)
    "ciede2000_d65_lab" => Some(Ciede2000D65Lab)
    "one_minus_ssim_luma" => Some(OneMinusSsimLuma)
    "hdr_peak_location_err_px" => Some(HdrPeakLocationErrPx)
    "roi_energy_rel_err" => Some(RoiEnergyRelErr)
    "highlight_width_rel_err" => Some(HighlightWidthRelErr)
    _ => None
  }
}

///|
fn parse_primaries_wire(s : String) -> ColorPrimaries? {
  match s {
    "srgb_rec709" => Some(SrgbRec709)
    "display_p3" => Some(DisplayP3)
    "rec2020" => Some(Rec2020)
    _ => None
  }
}

///|
fn parse_transfer_wire(s : String) -> TransferFunction? {
  match s {
    "linear" => Some(Linear)
    "srgb_oetf" => Some(SrgbOetf)
    "pq_st2084" => Some(PqSt2084)
    _ => None
  }
}

///|
fn parse_tonemapper_wire(s : String) -> TonemapperKind? {
  match s {
    "AgX" => Some(AgX)
    "ACESFilmic" => Some(AcesFilmic)
    "Neutral" => Some(Neutral)
    "Reinhard" => Some(Reinhard)
    "None" => Some(NoneLinear)
    _ => None
  }
}

///|
fn error_to_json_str(err : LookdevError) -> String {
  let obj : Map[String, Json] = Map([])
  obj["ok"] = Json::boolean(false)
  match err {
    InvalidIdentityField(field, msg) => {
      obj["error_kind"] = Json::string("InvalidIdentityField")
      obj["field"] = Json::string(field)
      obj["message"] = Json::string(msg)
    }
    IdentityMismatch(field, exp, act) => {
      obj["error_kind"] = Json::string("IdentityMismatch")
      obj["field"] = Json::string(field)
      obj["expected"] = Json::string(exp)
      obj["actual"] = Json::string(act)
    }
    InvalidCaptureRole(msg) => {
      obj["error_kind"] = Json::string("InvalidCaptureRole")
      obj["message"] = Json::string(msg)
    }
    CandidateContamination(msg) => {
      obj["error_kind"] = Json::string("CandidateContamination")
      obj["message"] = Json::string(msg)
    }
    MissingReferencePin(msg) => {
      obj["error_kind"] = Json::string("MissingReferencePin")
      obj["message"] = Json::string(msg)
    }
    MissingPositivePair(msg) => {
      obj["error_kind"] = Json::string("MissingPositivePair")
      obj["message"] = Json::string(msg)
    }
    DuplicatePositivePair(msg) => {
      obj["error_kind"] = Json::string("DuplicatePositivePair")
      obj["message"] = Json::string(msg)
    }
    MissingFaultControl(msg) => {
      obj["error_kind"] = Json::string("MissingFaultControl")
      obj["message"] = Json::string(msg)
    }
    InvalidFaultControl(msg) => {
      obj["error_kind"] = Json::string("InvalidFaultControl")
      obj["message"] = Json::string(msg)
    }
    UnmappedRoiFault(msg) => {
      obj["error_kind"] = Json::string("UnmappedRoiFault")
      obj["message"] = Json::string(msg)
    }
    DomainMismatch(msg) => {
      obj["error_kind"] = Json::string("DomainMismatch")
      obj["message"] = Json::string(msg)
    }
    MetricMismatch(msg) => {
      obj["error_kind"] = Json::string("MetricMismatch")
      obj["message"] = Json::string(msg)
    }
    InvalidSsimProfile(msg) => {
      obj["error_kind"] = Json::string("InvalidSsimProfile")
      obj["message"] = Json::string(msg)
    }
    NonFiniteScore(msg) => {
      obj["error_kind"] = Json::string("NonFiniteScore")
      obj["message"] = Json::string(msg)
    }
    InvalidMetricRecord(msg) => {
      obj["error_kind"] = Json::string("InvalidMetricRecord")
      obj["message"] = Json::string(msg)
    }
  }
  Json::object(obj).stringify()
}

///|
/// Bridge entrypoint for JS ESM consumers: computes real radiometric &
/// perceptual metrics on an ROI crop in compiled MoonBit and returns JSON.
pub fn bridge_compute_roi_metrics_json(
  fixture_wire : String,
  roi_id : String,
  mask_digest : String,
  width : Int,
  height : Int,
  ref_linear_rgb : Array[Double],
  cand_linear_rgb : Array[Double],
  ref_display_srgb : Array[Double],
  cand_display_srgb : Array[Double],
  mask_flags : Array[Int],
) -> String {
  let fixture = match parse_fixture_wire(fixture_wire) {
    Some(f) => f
    None =>
      return error_to_json_str(
        InvalidIdentityField("fixture", "unknown fixture: " + fixture_wire),
      )
  }
  let mask : Array[Bool] = []
  for v in mask_flags {
    mask.push(v != 0)
  }
  let lin = match
    compute_roi_linear_metrics(
      ref_linear_rgb, cand_linear_rgb, mask, width, height,
    ) {
    Ok(m) => m
    Err(e) => return error_to_json_str(e)
  }
  let ssim_profile = SsimKernelProfile::canonical_default()
  let perc = match
    compute_roi_perceptual_metrics(
      ref_display_srgb, cand_display_srgb, mask, width, height, ssim_profile,
    ) {
    Ok(m) => m
    Err(e) => return error_to_json_str(e)
  }
  let is_chrome_peak = fixture == ChromeSphere &&
    roi_id == "chrome_sphere_reflection_peak"
  let is_chrome_width = fixture == ChromeSphere &&
    roi_id == "chrome_sphere_highlight_width"
  let rec : LookdevMetricRecord = {
    fixture,
    roi_id,
    mask_digest,
    linear_domain: PreTonemapSceneLinearRgb,
    display_domain: PostTonemapDisplaySrgbD65Lab,
    ssim_domain: PostTonemapDisplayLuminance,
    mean_linear_rgb_err: lin.mean_linear_rgb_err,
    max_linear_rgb_err: lin.max_linear_rgb_err,
    ciede2000_d65_lab: perc.ciede2000_d65_lab,
    one_minus_ssim_luma: perc.one_minus_ssim_luma,
    ssim_profile,
    hdr_peak_location_err_px: if is_chrome_peak {
      Some(lin.hdr_peak_location_err_px)
    } else {
      None
    },
    roi_energy_rel_err: if is_chrome_peak {
      Some(lin.roi_energy_rel_err)
    } else {
      None
    },
    highlight_width_rel_err: if is_chrome_width {
      Some(lin.highlight_width_rel_err)
    } else {
      None
    },
  }
  match validate_metric_record(rec) {
    Err(e) => return error_to_json_str(e)
    Ok(_) => ()
  }
  let obj : Map[String, Json] = Map([])
  obj["ok"] = Json::boolean(true)
  obj["pixel_count"] = Json::number(lin.pixel_count.to_double())
  obj["ref_roi_energy"] = Json::number(lin.ref_roi_energy)
  obj["cand_roi_energy"] = Json::number(lin.cand_roi_energy)
  obj["ssim_luma"] = Json::number(perc.ssim_luma)
  obj["psnr_db"] = Json::number(perc.psnr_db)
  obj["metric_record"] = metric_record_to_json(rec)
  Json::object(obj).stringify()
}

///|
/// Bridge entrypoint for JS ESM consumers: seals one 6-pair reference envelope
/// in compiled MoonBit (`SWB5-070`) and returns canonical JSON.
pub fn bridge_seal_envelope_json(
  profile_id : String,
  engine_wire : String,
  backend_wire : String,
  fixture_wire : String,
  roi_id : String,
  mask_digest : String,
  sample_num : Int,
  sample_den : Int,
  metric_wire : String,
  t0_lin : String,
  t0_disp : String,
  t1_lin : String,
  t1_disp : String,
  b0_lin : String,
  b0_disp : String,
  b1_lin : String,
  b1_disp : String,
  six_pair_scores : Array[Double],
  fault_ids : Array[String],
  fault_mags : Array[String],
  fault_digests : Array[String],
  fault_scores_b0 : Array[Double],
  fault_scores_b1 : Array[Double],
) -> String {
  let engine = match parse_engine_wire(engine_wire) {
    Some(e) => e
    None =>
      return error_to_json_str(
        InvalidIdentityField("engine", "unknown engine: " + engine_wire),
      )
  }
  let backend = match parse_backend_wire(backend_wire) {
    Some(b) => b
    None =>
      return error_to_json_str(
        InvalidIdentityField("backend", "unknown backend: " + backend_wire),
      )
  }
  let fixture = match parse_fixture_wire(fixture_wire) {
    Some(f) => f
    None =>
      return error_to_json_str(
        InvalidIdentityField("fixture", "unknown fixture: " + fixture_wire),
      )
  }
  let metric = match parse_metric_wire(metric_wire) {
    Some(m) => m
    None =>
      return error_to_json_str(
        InvalidIdentityField("metric", "unknown metric: " + metric_wire),
      )
  }
  let domain = metric.expected_domain()
  let pins : ReferenceQuadPins = {
    engine,
    backend,
    fixture,
    rational_sample: { num: sample_num.to_int64(), den: sample_den.to_int64() },
    seed: 101,
    blender_version: PINNED_BLENDER_VERSION,
    blender_build_hash: PINNED_BLENDER_BUILD_HASH,
    blender_binary_sha256: PINNED_BLENDER_BINARY_SHA256,
    threejs_commit: PINNED_THREEJS_COMMIT,
    t0_linear_sha256: t0_lin,
    t0_display_sha256: t0_disp,
    t1_linear_sha256: t1_lin,
    t1_display_sha256: t1_disp,
    b0_linear_sha256: b0_lin,
    b0_display_sha256: b0_disp,
    b1_linear_sha256: b1_lin,
    b1_display_sha256: b1_disp,
  }
  let kinds = all_six_positive_pairs()
  let pos_obs : Array[PositivePairObservation] = []
  let pair_count = if six_pair_scores.length() < 6 {
    six_pair_scores.length()
  } else {
    6
  }
  for i = 0; i < pair_count; i = i + 1 {
    let (lr, rr) = kinds[i].expected_roles()
    pos_obs.push({
      pair_kind: kinds[i],
      left_role: lr,
      right_role: rr,
      domain,
      metric,
      score: six_pair_scores[i],
    })
  }
  let orig_t0 = match domain {
    PreTonemapSceneLinearRgb => t0_lin
    PostTonemapDisplaySrgbD65Lab | PostTonemapDisplayLuminance => t0_disp
  }
  let fault_obs : Array[FaultControlObservation] = []
  let fc_len = fault_ids.length()
  if fault_mags.length() != fc_len ||
    fault_digests.length() != fc_len ||
    fault_scores_b0.length() != fc_len ||
    fault_scores_b1.length() != fc_len {
    return error_to_json_str(
      InvalidFaultControl("mismatched fault array lengths"),
    )
  }
  for i = 0; i < fc_len; i = i + 1 {
    fault_obs.push({
      fault_id: fault_ids[i],
      fault_magnitude_spec: fault_mags[i],
      source_role: ThreeJsFault(fault_ids[i]),
      original_t0_digest: orig_t0,
      fault_image_digest: fault_digests[i],
      fixture,
      roi_id,
      domain,
      metric,
      score_vs_b0: fault_scores_b0[i],
      score_vs_b1: fault_scores_b1[i],
    })
  }
  match
    seal_roi_metric_envelope(
      profile_id, roi_id, mask_digest, domain, metric, pins, pos_obs, fault_obs,
    ) {
    Ok(env) => {
      let obj : Map[String, Json] = Map([])
      obj["ok"] = Json::boolean(true)
      obj["envelope"] = sealed_envelope_to_json(env)
      Json::object(obj).stringify()
    }
    Err(e) => error_to_json_str(e)
  }
}

///|
/// Bridge entrypoint for JS ESM consumers: runs `validate_capture_pair_identity`
/// (backed directly by `v5_proofs::capture_identity_equal`) on two capture specs.
pub fn bridge_validate_identity_pair_json(
  ref_engine_wire : String,
  ref_asset : String,
  ref_profile : String,
  ref_fixture : String,
  ref_mask : String,
  ref_clip : String,
  ref_snum : Int,
  ref_sden : Int,
  ref_cam_digest : String,
  ref_w : Int,
  ref_h : Int,
  ref_hdr : String,
  ref_lights : String,
  ref_ev : Double,
  ref_primaries : String,
  ref_transfer : String,
  ref_tonemap : String,
  cand_asset : String,
  cand_profile : String,
  cand_fixture : String,
  cand_mask : String,
  cand_clip : String,
  cand_snum : Int,
  cand_sden : Int,
  cand_cam_digest : String,
  cand_w : Int,
  cand_h : Int,
  cand_hdr : String,
  cand_lights : String,
  cand_ev : Double,
  cand_primaries : String,
  cand_transfer : String,
  cand_tonemap : String,
) -> String {
  let eng = match parse_engine_wire(ref_engine_wire) {
    Some(e) => e
    None =>
      return error_to_json_str(
        InvalidIdentityField("engine", "unknown engine: " + ref_engine_wire),
      )
  }
  let rp = match parse_primaries_wire(ref_primaries) {
    Some(p) => p
    None =>
      return error_to_json_str(
        InvalidIdentityField("output_primaries", ref_primaries),
      )
  }
  let rt = match parse_transfer_wire(ref_transfer) {
    Some(t) => t
    None =>
      return error_to_json_str(
        InvalidIdentityField("transfer_function", ref_transfer),
      )
  }
  let rtm = match parse_tonemapper_wire(ref_tonemap) {
    Some(m) => m
    None =>
      return error_to_json_str(InvalidIdentityField("tonemapper", ref_tonemap))
  }
  let cp = match parse_primaries_wire(cand_primaries) {
    Some(p) => p
    None =>
      return error_to_json_str(
        InvalidIdentityField("output_primaries", cand_primaries),
      )
  }
  let ct = match parse_transfer_wire(cand_transfer) {
    Some(t) => t
    None =>
      return error_to_json_str(
        InvalidIdentityField("transfer_function", cand_transfer),
      )
  }
  let ctm = match parse_tonemapper_wire(cand_tonemap) {
    Some(m) => m
    None =>
      return error_to_json_str(
        InvalidIdentityField("tonemapper", cand_tonemap),
      )
  }
  let ident_mat : Array[Double] = [
    1.0, 0.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 0.0,
    1.0,
  ]
  let ref_rec : LookdevCaptureRecord = {
    capture_id: "bridge-ref-b0",
    role: BlenderClean0,
    engine: Some(eng),
    backend: None,
    renderer_version: PINNED_BLENDER_VERSION,
    renderer_build_hash: PINNED_BLENDER_BUILD_HASH,
    identity: {
      scene_asset_digest: ref_asset,
      renderer_profile_digest: ref_profile,
      fixture_digest: ref_fixture,
      mask_digest: ref_mask,
      clip_id: ref_clip,
      rational_sample: { num: ref_snum.to_int64(), den: ref_sden.to_int64() },
      camera_transform: {
        matrix_col_major: ident_mat,
        yfov_deg: 38.0,
        near_m: 0.1,
        far_m: 50.0,
        projection_kind: "perspective",
        transform_digest: ref_cam_digest,
      },
      resolution: { width: ref_w, height: ref_h },
      hdr_env_digest: ref_hdr,
      lighting_setup_digest: ref_lights,
      exposure_ev: ref_ev,
      output_primaries: rp,
      transfer_function: rt,
      tonemapper: rtm,
    },
    scene_linear_output_sha256: "sha256:bridge-ref-linear",
    display_encoded_output_sha256: "sha256:bridge-ref-display",
  }
  let cand_rec : LookdevCaptureRecord = {
    capture_id: "bridge-cand",
    role: Candidate,
    engine: None,
    backend: Some(WebGl2),
    renderer_version: "jenevelle-v5.0.0",
    renderer_build_hash: "c6aaaa1dcedb2206585b2d3c4ecc7154a5383fb1",
    identity: {
      scene_asset_digest: cand_asset,
      renderer_profile_digest: cand_profile,
      fixture_digest: cand_fixture,
      mask_digest: cand_mask,
      clip_id: cand_clip,
      rational_sample: {
        num: cand_snum.to_int64(),
        den: cand_sden.to_int64(),
      },
      camera_transform: {
        matrix_col_major: ident_mat,
        yfov_deg: 38.0,
        near_m: 0.1,
        far_m: 50.0,
        projection_kind: "perspective",
        transform_digest: cand_cam_digest,
      },
      resolution: { width: cand_w, height: cand_h },
      hdr_env_digest: cand_hdr,
      lighting_setup_digest: cand_lights,
      exposure_ev: cand_ev,
      output_primaries: cp,
      transfer_function: ct,
      tonemapper: ctm,
    },
    scene_linear_output_sha256: "sha256:bridge-cand-linear",
    display_encoded_output_sha256: "sha256:bridge-cand-display",
  }
  match validate_capture_pair_identity(ref_rec, cand_rec) {
    Ok(_) => {
      let obj : Map[String, Json] = Map([])
      obj["ok"] = Json::boolean(true)
      obj["verdict"] = Json::string("passed")
      Json::object(obj).stringify()
    }
    Err(e) => error_to_json_str(e)
  }
}

///|
/// Bridge entrypoint for JS ESM consumers: verifies carried RC4 `SWB4-244`
/// round-trip preservation (`SWB5-071`) in compiled MoonBit.
pub fn bridge_verify_rc4_round_trip_json(
  scene_revision : Int,
  expected_scene_revision : Int,
  clip_id : String,
  expected_clip_id : String,
  artifact_digest : String,
  expected_artifact_digest : String,
  sample_num : Int,
  sample_den : Int,
  max_joint_pos_err_m : Double,
  max_joint_rot_err_rad : Double,
  silhouette_iou : Double,
  silhouette_chamfer_px : Double,
  bbox_delta_px : Double,
  shading_excluded : Bool,
) -> String {
  let obs : Rc4RoundTripObservation = {
    scene_revision,
    expected_scene_revision,
    clip_id,
    expected_clip_id,
    artifact_digest,
    expected_artifact_digest,
    rational_sample: { num: sample_num.to_int64(), den: sample_den.to_int64() },
    joints: [
      {
        name: "worst_joint",
        pos_err_m: max_joint_pos_err_m,
        rot_err_rad: max_joint_rot_err_rad,
      },
    ],
    silhouette_iou,
    silhouette_chamfer_px,
    bbox_delta_px,
    shading_excluded,
  }
  match
    verify_rc4_round_trip_preservation(
      obs,
      canonical_rc4_round_trip_carry_forward(),
    ) {
    Ok(res) => {
      let reasons : Array[Json] = []
      for r in res.failure_reasons {
        reasons.push(Json::string(r))
      }
      let obj : Map[String, Json] = Map([])
      obj["ok"] = Json::boolean(true)
      obj["criteria_version"] = Json::string(res.criteria_version)
      obj["rational_sample"] = Json::string(
        res.rational_sample.to_wire_string(),
      )
      obj["max_joint_pos_err_m"] = Json::number(res.max_joint_pos_err_m)
      obj["max_joint_rot_err_rad"] = Json::number(res.max_joint_rot_err_rad)
      obj["silhouette_iou"] = Json::number(res.silhouette_iou)
      obj["silhouette_chamfer_px"] = Json::number(res.silhouette_chamfer_px)
      obj["bbox_delta_px"] = Json::number(res.bbox_delta_px)
      obj["verdict"] = Json::string(res.verdict.to_wire_string())
      obj["failure_reasons"] = Json::array(reasons)
      Json::object(obj).stringify()
    }
    Err(e) => error_to_json_str(e)
  }
}

///|
/// Bridge entrypoint for JS ESM consumers: exercises candidate-contamination
/// refusal inside `seal_roi_metric_envelope` (`SWB5-070` negative control).
/// `inject_in_positive = true` injects `Candidate` into pair `T0/B0`;
/// `inject_in_positive = false` injects `Candidate` into the fault control.
pub fn bridge_replay_candidate_contamination_json(
  engine_wire : String,
  fixture_wire : String,
  roi_id : String,
  mask_digest : String,
  metric_wire : String,
  inject_in_positive : Bool,
) -> String {
  let engine = match parse_engine_wire(engine_wire) {
    Some(e) => e
    None =>
      return error_to_json_str(
        InvalidIdentityField("engine", "unknown engine: " + engine_wire),
      )
  }
  let fixture = match parse_fixture_wire(fixture_wire) {
    Some(f) => f
    None =>
      return error_to_json_str(
        InvalidIdentityField("fixture", "unknown fixture: " + fixture_wire),
      )
  }
  let metric = match parse_metric_wire(metric_wire) {
    Some(m) => m
    None =>
      return error_to_json_str(
        InvalidIdentityField("metric", "unknown metric: " + metric_wire),
      )
  }
  let domain = metric.expected_domain()
  let pins : ReferenceQuadPins = {
    engine,
    backend: WebGl2,
    fixture,
    rational_sample: { num: 0L, den: 1L },
    seed: 101,
    blender_version: PINNED_BLENDER_VERSION,
    blender_build_hash: PINNED_BLENDER_BUILD_HASH,
    blender_binary_sha256: PINNED_BLENDER_BINARY_SHA256,
    threejs_commit: PINNED_THREEJS_COMMIT,
    t0_linear_sha256: "sha256:t0-lin-replay",
    t0_display_sha256: "sha256:t0-disp-replay",
    t1_linear_sha256: "sha256:t1-lin-replay",
    t1_display_sha256: "sha256:t1-disp-replay",
    b0_linear_sha256: "sha256:b0-lin-replay",
    b0_display_sha256: "sha256:b0-disp-replay",
    b1_linear_sha256: "sha256:b1-lin-replay",
    b1_display_sha256: "sha256:b1-disp-replay",
  }
  let kinds = all_six_positive_pairs()
  let pos_obs : Array[PositivePairObservation] = []
  for i = 0; i < 6; i = i + 1 {
    let (lr, rr) = kinds[i].expected_roles()
    let left_role = if inject_in_positive && i == 2 { Candidate } else { lr }
    pos_obs.push({
      pair_kind: kinds[i],
      left_role,
      right_role: rr,
      domain,
      metric,
      score: 0.01,
    })
  }
  let orig_t0 = match domain {
    PreTonemapSceneLinearRgb => pins.t0_linear_sha256
    PostTonemapDisplaySrgbD65Lab | PostTonemapDisplayLuminance =>
      pins.t0_display_sha256
  }
  let fault_role = if inject_in_positive {
    ThreeJsFault("exposure_plus_third_stop")
  } else {
    Candidate
  }
  let faults : Array[FaultControlObservation] = [
    {
      fault_id: "exposure_plus_third_stop",
      fault_magnitude_spec: "+1/3 stop linear multiply",
      source_role: fault_role,
      original_t0_digest: orig_t0,
      fault_image_digest: "sha256:fault-mutated-replay",
      fixture,
      roi_id,
      domain,
      metric,
      score_vs_b0: 0.12,
      score_vs_b1: 0.12,
    },
  ]
  match
    seal_roi_metric_envelope(
      "replay-contamination-check", roi_id, mask_digest, domain, metric, pins, pos_obs,
      faults,
    ) {
    Ok(env) => {
      let obj : Map[String, Json] = Map([])
      obj["ok"] = Json::boolean(true)
      obj["envelope"] = sealed_envelope_to_json(env)
      Json::object(obj).stringify()
    }
    Err(e) => error_to_json_str(e)
  }
}

///|
/// Bridge entrypoint for JS ESM consumers: seals an envelope from frozen 6-pair
/// and fault scores, then runs production `evaluate_candidate_against_envelope`
/// (invoking `validate_capture_pair_identity` -> `v5_proofs::capture_identity_equal`)
/// against `observed_score`.
pub fn bridge_evaluate_envelope_score_json(
  profile_id : String,
  engine_wire : String,
  backend_wire : String,
  fixture_wire : String,
  roi_id : String,
  mask_digest : String,
  sample_num : Int,
  sample_den : Int,
  metric_wire : String,
  t0_lin : String,
  t0_disp : String,
  t1_lin : String,
  t1_disp : String,
  b0_lin : String,
  b0_disp : String,
  b1_lin : String,
  b1_disp : String,
  six_pair_scores : Array[Double],
  fault_id : String,
  fault_mag : String,
  fault_digest : String,
  fault_score_b0 : Double,
  fault_score_b1 : Double,
  observed_score : Double,
) -> String {
  let engine = match parse_engine_wire(engine_wire) {
    Some(e) => e
    None =>
      return error_to_json_str(
        InvalidIdentityField("engine", "unknown engine: " + engine_wire),
      )
  }
  let backend = match parse_backend_wire(backend_wire) {
    Some(b) => b
    None =>
      return error_to_json_str(
        InvalidIdentityField("backend", "unknown backend: " + backend_wire),
      )
  }
  let fixture = match parse_fixture_wire(fixture_wire) {
    Some(f) => f
    None =>
      return error_to_json_str(
        InvalidIdentityField("fixture", "unknown fixture: " + fixture_wire),
      )
  }
  let metric = match parse_metric_wire(metric_wire) {
    Some(m) => m
    None =>
      return error_to_json_str(
        InvalidIdentityField("metric", "unknown metric: " + metric_wire),
      )
  }
  let domain = metric.expected_domain()
  let sample : RationalSample = {
    num: sample_num.to_int64(),
    den: sample_den.to_int64(),
  }
  let pins : ReferenceQuadPins = {
    engine,
    backend,
    fixture,
    rational_sample: sample,
    seed: 101,
    blender_version: PINNED_BLENDER_VERSION,
    blender_build_hash: PINNED_BLENDER_BUILD_HASH,
    blender_binary_sha256: PINNED_BLENDER_BINARY_SHA256,
    threejs_commit: PINNED_THREEJS_COMMIT,
    t0_linear_sha256: t0_lin,
    t0_display_sha256: t0_disp,
    t1_linear_sha256: t1_lin,
    t1_display_sha256: t1_disp,
    b0_linear_sha256: b0_lin,
    b0_display_sha256: b0_disp,
    b1_linear_sha256: b1_lin,
    b1_display_sha256: b1_disp,
  }
  let kinds = all_six_positive_pairs()
  let pos_obs : Array[PositivePairObservation] = []
  let pair_count = if six_pair_scores.length() < 6 {
    six_pair_scores.length()
  } else {
    6
  }
  for i = 0; i < pair_count; i = i + 1 {
    let (lr, rr) = kinds[i].expected_roles()
    pos_obs.push({
      pair_kind: kinds[i],
      left_role: lr,
      right_role: rr,
      domain,
      metric,
      score: six_pair_scores[i],
    })
  }
  let orig_t0 = match domain {
    PreTonemapSceneLinearRgb => t0_lin
    PostTonemapDisplaySrgbD65Lab | PostTonemapDisplayLuminance => t0_disp
  }
  let faults : Array[FaultControlObservation] = [
    {
      fault_id,
      fault_magnitude_spec: fault_mag,
      source_role: ThreeJsFault(fault_id),
      original_t0_digest: orig_t0,
      fault_image_digest: fault_digest,
      fixture,
      roi_id,
      domain,
      metric,
      score_vs_b0: fault_score_b0,
      score_vs_b1: fault_score_b1,
    },
  ]
  let env = match
    seal_roi_metric_envelope(
      profile_id, roi_id, mask_digest, domain, metric, pins, pos_obs, faults,
    ) {
    Ok(e) => e
    Err(e) => return error_to_json_str(e)
  }
  let ident_mat : Array[Double] = [
    1.0, 0.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 0.0,
    1.0,
  ]
  let shared_id : LookdevCaptureIdentity = {
    scene_asset_digest: PINNED_RC4_RIG_SHA256,
    renderer_profile_digest: profile_id,
    fixture_digest: fixture_wire,
    mask_digest,
    clip_id: if fixture == AnimatedAsymmetricRig {
      "walk_cycle_01"
    } else {
      "static"
    },
    rational_sample: sample,
    camera_transform: {
      matrix_col_major: ident_mat,
      yfov_deg: 38.0,
      near_m: 0.1,
      far_m: 50.0,
      projection_kind: "perspective",
      transform_digest: "sha256:cam-" + fixture_wire,
    },
    resolution: { width: 960, height: 540 },
    hdr_env_digest: "sha256:hdr-env-v5",
    lighting_setup_digest: "sha256:lights-" + fixture_wire,
    exposure_ev: 0.0,
    output_primaries: SrgbRec709,
    transfer_function: SrgbOetf,
    tonemapper: Neutral,
  }
  let ref_b0 : LookdevCaptureRecord = {
    capture_id: "replay-b0-" + fixture_wire,
    role: BlenderClean0,
    engine: Some(engine),
    backend: None,
    renderer_version: PINNED_BLENDER_VERSION,
    renderer_build_hash: PINNED_BLENDER_BUILD_HASH,
    identity: shared_id,
    scene_linear_output_sha256: b0_lin,
    display_encoded_output_sha256: b0_disp,
  }
  let cand_rec : LookdevCaptureRecord = {
    capture_id: "replay-eval-" + fixture_wire,
    role: Candidate,
    engine: None,
    backend: Some(backend),
    renderer_version: "replay-eval-v5",
    renderer_build_hash: "c6aaaa1dcedb2206585b2d3c4ecc7154a5383fb1",
    identity: shared_id,
    scene_linear_output_sha256: "sha256:eval-lin-" + fault_id,
    display_encoded_output_sha256: "sha256:eval-disp-" + fault_id,
  }
  match
    evaluate_candidate_against_envelope(ref_b0, cand_rec, env, observed_score) {
    Ok(ev) => {
      let obj : Map[String, Json] = Map([])
      obj["ok"] = Json::boolean(true)
      obj["envelope"] = sealed_envelope_to_json(env)
      obj["evaluation"] = candidate_evaluation_to_json(ev)
      Json::object(obj).stringify()
    }
    Err(e) => error_to_json_str(e)
  }
}
