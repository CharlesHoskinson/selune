///|
/// Split-sum GGX BRDF lookup table generator and evaluator for Jenevelle v5
/// (`SWB5-044`, `design.md:102`).
///
/// Axes are explicitly pinned:
///   - U (`x`) = `NdotV` in `(0, 1]`
///   - V (`y`) = `roughness` in `[0, 1]`
/// Stores `(scale, bias)` coefficients in `[0, 1]` as both scene-linear FP32
/// and canonical little-endian `RG16F` half-float upload bytes with SHA-256 pin.

///|
/// Deterministic 2D split-sum BRDF LUT (`(NdotV, roughness) -> (scale, bias)`).
#derive(Debug, Eq)
pub(all) struct BrdfLutTable {
  resolution : Int
  sample_count : Int
  scale_bias_linear : Array[Float]
  half_float_rg : Array[UInt]
  upload_bytes : Bytes
  lut_sha256 : String
}

///|
fn schlick_ggx_g1_ibl(n_dot_x : Double, alpha : Double) -> Double {
  let k = 0.5 * alpha
  n_dot_x / (n_dot_x * (1.0 - k) + k + 1.0e-12)
}

///|
/// Integrates `(scale, bias)` at a single `(ndotv, roughness)` coordinate via
/// deterministic Hammersley GGX importance sampling (`SWB5-044`).
pub fn integrate_brdf_split_sum(
  ndotv : Double,
  roughness : Double,
  sample_count? : Int = 128,
) -> (Double, Double) {
  let nv = clamp_d(ndotv, 0.001, 1.0)
  let r = clamp_d(roughness, 0.001, 1.0)
  let alpha = r * r
  let alpha2 = alpha * alpha
  let vx = (1.0 - nv * nv).sqrt()
  let vz = nv

  let mut acc_scale = 0.0
  let mut acc_bias = 0.0
  let inv_n = 1.0 / sample_count.to_double()

  for i = 0; i < sample_count; i = i + 1 {
    let u1 = (i.to_double() + 0.5) * inv_n
    let u2 = radical_inverse_base2(i.reinterpret_as_uint())
    let phi = 2.0 * @math.PI * u1
    let cos_t_sq = (1.0 - u2) / (1.0 + (alpha2 - 1.0) * u2)
    let cos_t = clamp_d(cos_t_sq, 0.0, 1.0).sqrt()
    let sin_t = (1.0 - cos_t * cos_t).sqrt()
    let hx = @math.cos(phi) * sin_t
    let hz = cos_t

    let v_dot_h = vx * hx + vz * hz
    let lz = 2.0 * v_dot_h * hz - vz
    let n_dot_l = if lz > 0.0 { lz } else { 0.0 }
    if n_dot_l > 0.0 {
      let n_dot_h = if hz > 0.0 { hz } else { 0.0 }
      let v_dot_h_pos = if v_dot_h > 0.0 { v_dot_h } else { 0.0 }
      let g = schlick_ggx_g1_ibl(nv, alpha) * schlick_ggx_g1_ibl(n_dot_l, alpha)
      let g_vis = g * v_dot_h_pos / (n_dot_h * nv + 1.0e-7)
      let one_minus_vh = 1.0 - v_dot_h_pos
      let fc2 = one_minus_vh * one_minus_vh
      let fc = fc2 * fc2 * one_minus_vh
      acc_scale = acc_scale + (1.0 - fc) * g_vis
      acc_bias = acc_bias + fc * g_vis
    }
  }
  (
    clamp_d(acc_scale * inv_n, 0.0, 1.0),
    clamp_d(acc_bias * inv_n, 0.0, 1.0),
  )
}

///|
/// Generates the deterministic 2D split-sum BRDF LUT (`RG16F`) and pins its
/// canonical SHA-256 digest (`SWB5-044`).
pub fn bake_split_sum_brdf_lut(
  resolution? : Int = 32,
  sample_count? : Int = 128,
) -> Result[BrdfLutTable, V5IblError] {
  if resolution <= 0 ||
    (resolution & (resolution - 1)) != 0 ||
    resolution > 512 {
    return Err(
      V5IblError::InvalidDimensions(
        width=resolution,
        height=resolution,
        reason="BRDF LUT resolution must be a power of two in 1..512",
      ),
    )
  }
  if sample_count <= 0 || sample_count > 2048 {
    return Err(
      V5IblError::InvalidBudget(
        "BRDF LUT sample_count \{sample_count} must be in 1..2048",
      ),
    )
  }
  let texels = resolution * resolution
  let scale_bias_linear : Array[Float] = Array::make(
    texels * 2,
    Float::from_double(0.0),
  )
  let half_float_rg : Array[UInt] = Array::make(texels * 2, 0U)
  let raw_bytes = FixedArray::make(texels * 4, b'\x00')
  let inv_res = 1.0 / resolution.to_double()

  for y = 0; y < resolution; y = y + 1 {
    let roughness = (y.to_double() + 0.5) * inv_res
    for x = 0; x < resolution; x = x + 1 {
      let ndotv = (x.to_double() + 0.5) * inv_res
      let (scale, bias) = integrate_brdf_split_sum(
        ndotv,
        roughness,
        sample_count~,
      )
      let idx = (y * resolution + x) * 2
      let sf = Float::from_double(scale)
      let bf = Float::from_double(bias)
      scale_bias_linear[idx] = sf
      scale_bias_linear[idx + 1] = bf
      let (hs, _) = match to_half_float_checked(sf, component_index=idx) {
        Ok(p) => p
        Err(e) => return Err(e)
      }
      let (hb, _) = match to_half_float_checked(bf, component_index=idx + 1) {
        Ok(p) => p
        Err(e) => return Err(e)
      }
      half_float_rg[idx] = hs
      half_float_rg[idx + 1] = hb
      let b_off = idx * 2
      raw_bytes[b_off] = (hs & 0xFFU).to_byte()
      raw_bytes[b_off + 1] = ((hs >> 8) & 0xFFU).to_byte()
      raw_bytes[b_off + 2] = (hb & 0xFFU).to_byte()
      raw_bytes[b_off + 3] = ((hb >> 8) & 0xFFU).to_byte()
    }
  }
  let upload_bytes = Bytes::from_array(raw_bytes)
  let lut_sha256 = compute_sha256_bytes(upload_bytes)
  Ok({
    resolution,
    sample_count,
    scale_bias_linear,
    half_float_rg,
    upload_bytes,
    lut_sha256,
  })
}

///|
/// Bilinearly samples the 2D split-sum BRDF LUT at `(ndotv, roughness)`.
/// Negative-control knob: `swap_axes_mutant` swaps `(ndotv, roughness)` to
/// `(roughness, ndotv)` (`SWB5-044`).
pub fn sample_brdf_lut(
  lut : BrdfLutTable,
  ndotv : Double,
  roughness : Double,
  swap_axes_mutant? : Bool = false,
) -> (Double, Double) {
  let u = clamp_d(if swap_axes_mutant { roughness } else { ndotv }, 0.0, 1.0)
  let v = clamp_d(if swap_axes_mutant { ndotv } else { roughness }, 0.0, 1.0)
  let res = lut.resolution
  let fx = u * res.to_double() - 0.5
  let fy = v * res.to_double() - 0.5
  let x0_raw = fx.floor().to_int()
  let y0_raw = fy.floor().to_int()
  let tx = clamp_d(fx - x0_raw.to_double(), 0.0, 1.0)
  let ty = clamp_d(fy - y0_raw.to_double(), 0.0, 1.0)
  let x0 = if x0_raw < 0 { 0 } else if x0_raw >= res { res - 1 } else { x0_raw }
  let x1 = if x0 + 1 >= res { res - 1 } else { x0 + 1 }
  let y0 = if y0_raw < 0 { 0 } else if y0_raw >= res { res - 1 } else { y0_raw }
  let y1 = if y0 + 1 >= res { res - 1 } else { y0 + 1 }
  let i00 = (y0 * res + x0) * 2
  let i10 = (y0 * res + x1) * 2
  let i01 = (y1 * res + x0) * 2
  let i11 = (y1 * res + x1) * 2
  let w00 = (1.0 - tx) * (1.0 - ty)
  let w10 = tx * (1.0 - ty)
  let w01 = (1.0 - tx) * ty
  let w11 = tx * ty
  let d = lut.scale_bias_linear
  let scale = d[i00].to_double() * w00 +
    d[i10].to_double() * w10 +
    d[i01].to_double() * w01 +
    d[i11].to_double() * w11
  let bias = d[i00 + 1].to_double() * w00 +
    d[i10 + 1].to_double() * w10 +
    d[i01 + 1].to_double() * w01 +
    d[i11 + 1].to_double() * w11
  (scale, bias)
}

///|
/// Applies the split-sum specular IBL formula: `prefiltered * (f0 * scale + bias)` (`SWB5-044`).
pub fn evaluate_ibl_specular_split_sum(
  prefiltered_rgb : (Double, Double, Double),
  f0_rgb : (Double, Double, Double),
  lut_scale : Double,
  lut_bias : Double,
) -> (Double, Double, Double) {
  (
    prefiltered_rgb.0 * (f0_rgb.0 * lut_scale + lut_bias),
    prefiltered_rgb.1 * (f0_rgb.1 * lut_scale + lut_bias),
    prefiltered_rgb.2 * (f0_rgb.2 * lut_scale + lut_bias),
  )
}

///|
/// Audits `(NdotV, roughness)` axis orientation, `[0, 1]` bounds, analytical
/// boundary values, and asymmetric sweep behavior against direct integration.
/// Detects swapped `(NdotV, roughness)` coordinates (`SWB5-044`).
pub fn audit_brdf_lut_sweep(
  lut : BrdfLutTable,
  swap_axes_mutant? : Bool = false,
  tol? : Double = 0.04,
) -> Result[Unit, V5IblError] {
  // 1. All stored linear values must be finite, within [0, 1], and satisfy
  //    white-furnace single-scattering energy conservation (`scale + bias <= 1.01`).
  let texels = lut.scale_bias_linear.length() / 2
  for t = 0; t < texels; t = t + 1 {
    let s = lut.scale_bias_linear[t * 2].to_double()
    let b = lut.scale_bias_linear[t * 2 + 1].to_double()
    if s.is_nan() ||
      s.is_inf() ||
      b.is_nan() ||
      b.is_inf() ||
      s < 0.0 ||
      s > 1.0 ||
      b < 0.0 ||
      b > 1.0 {
      return Err(
        V5IblError::InvalidProfile(
          "BRDF LUT texel \{t} out of [0, 1]: (\{s}, \{b})",
        ),
      )
    }
    if s + b > 1.01 {
      return Err(
        V5IblError::InvalidProfile(
          "BRDF LUT texel \{t} violates white-furnace energy conservation: scale+bias=\{s + b} > 1.01",
        ),
      )
    }
  }
  // 2. Asymmetric (NdotV, roughness) sweep compared against direct analytical integration
  let probes : Array[(Double, Double)] = [
    (0.95, 0.05), // head-on smooth mirror: high scale (~0.99), near-zero bias
    (0.08, 0.05), // grazing smooth mirror: high Fresnel bias, lower scale
    (0.95, 0.92), // head-on rough: moderate scale, low bias
    (0.10, 0.92), // grazing rough: low scale and moderate bias
    (0.50, 0.50), // midpoint
  ]
  for i = 0; i < probes.length(); i = i + 1 {
    let (ndotv, rough) = probes[i]
    let (ref_s, ref_b) = integrate_brdf_split_sum(
      ndotv,
      rough,
      sample_count=lut.sample_count,
    )
    let (got_s, got_b) = sample_brdf_lut(lut, ndotv, rough, swap_axes_mutant~)
    let ds = if got_s > ref_s { got_s - ref_s } else { ref_s - got_s }
    let db = if got_b > ref_b { got_b - ref_b } else { ref_b - got_b }
    if ds > tol || db > tol {
      return Err(
        V5IblError::InvalidProfile(
          "BRDF LUT sweep mismatch at (ndotv=\{ndotv}, rough=\{rough}): got=(\{got_s}, \{got_b}) expected=(\{ref_s}, \{ref_b})",
        ),
      )
    }
  }
  // 3. Explicit endpoint physical assertions
  let (mirror_s, mirror_b) = sample_brdf_lut(lut, 0.98, 0.04, swap_axes_mutant~)
  if mirror_s < 0.92 || mirror_b > 0.05 {
    return Err(
      V5IblError::InvalidProfile(
        "BRDF LUT smooth head-on endpoint invalid: scale=\{mirror_s}, bias=\{mirror_b}",
      ),
    )
  }
  let (grazing_s, grazing_b) = sample_brdf_lut(lut, 0.05, 0.04, swap_axes_mutant~)
  if grazing_b < 0.45 || grazing_s >= mirror_s {
    return Err(
      V5IblError::InvalidProfile(
        "BRDF LUT grazing smooth Fresnel endpoint invalid: scale=\{grazing_s}, bias=\{grazing_b}",
      ),
    )
  }
  Ok(())
}
