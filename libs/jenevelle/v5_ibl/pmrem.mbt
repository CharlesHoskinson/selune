///|
/// Specular PMREM GGX visible-normal prefilter and mip sequence sampler for
/// Jenevelle v5 (`SWB5-043`, `design.md:102`).
///
/// Uses a deterministic Hammersley/Van der Corput sample sequence with pinned
/// SHA-256 identity, Heitz 2018 GGX visible-normal sampling, Křivánek-Colbert
/// filtered importance sampling over a pre-filtered source mip pyramid, and
/// explicit mip-lookup tracing.

///|
/// Pinned deterministic 2D Hammersley sample sequence for GGX PMREM prefiltering.
#derive(Debug, Eq)
pub(all) struct GgxSampleTable {
  sample_count : Int
  pairs : Array[(Double, Double)]
  sample_table_sha256 : String
}

///|
/// Specular PMREM roughness mip chain baked from a verified cubemap (`SWB5-043`).
#derive(Debug, Eq)
pub(all) struct SpecularPmremMap {
  base_resolution : Int
  mip_count : Int
  roughness_levels : Array[Double]
  mips : Array[CubeMapLevel]
  sample_table_sha256 : String
  sampling_mode : CubeSamplingMode
  pmrem_sha256 : String
}

///|
/// Explicit lookup and mip selection trace emitted on every specular sample (`design.md:102`).
#derive(Debug, Eq)
pub(all) struct PmremSampleTrace {
  roughness : Double
  requested_lod : Double
  mip_low : Int
  mip_high : Int
  mip_blend : Double
  sampling_mode : CubeSamplingMode
  forced_mip_zero : Bool
}

///|
/// Pure integer Van der Corput base-2 radical inverse (`0..1`), identical across
/// `js`, `native`, and `wasm-gc`.
pub fn radical_inverse_base2(n : UInt) -> Double {
  let mut bits = (n << 16) | (n >> 16)
  bits = ((bits & 0x55555555U) << 1) | ((bits & 0xAAAAAAAAU) >> 1)
  bits = ((bits & 0x33333333U) << 2) | ((bits & 0xCCCCCCCCU) >> 2)
  bits = ((bits & 0x0F0F0F0FU) << 4) | ((bits & 0xF0F0F0F0U) >> 4)
  bits = ((bits & 0x00FF00FFU) << 8) | ((bits & 0xFF00FF00U) >> 8)
  bits.to_double() * 2.3283064365386963e-10
}

///|
/// Builds the deterministic pinned `GgxSampleTable` of `sample_count` Hammersley pairs
/// and computes its canonical SHA-256 digest for `EnvironmentGenerationKey`.
pub fn build_ggx_sample_table(
  sample_count : Int,
) -> Result[GgxSampleTable, V5IblError] {
  if sample_count <= 0 || sample_count > 4096 {
    return Err(
      V5IblError::InvalidBudget(
        "GGX sample_count \{sample_count} must be in 1..4096",
      ),
    )
  }
  let pairs : Array[(Double, Double)] = []
  let raw = FixedArray::make(sample_count * 8, b'\x00')
  let inv_n = 1.0 / sample_count.to_double()
  for i = 0; i < sample_count; i = i + 1 {
    let u1 = (i.to_double() + 0.5) * inv_n
    let u2 = radical_inverse_base2(i.reinterpret_as_uint())
    pairs.push((u1, u2))
    let b1 = Float::from_double(u1).reinterpret_as_uint()
    let b2 = Float::from_double(u2).reinterpret_as_uint()
    let off = i * 8
    raw[off] = (b1 & 0xFFU).to_byte()
    raw[off + 1] = ((b1 >> 8) & 0xFFU).to_byte()
    raw[off + 2] = ((b1 >> 16) & 0xFFU).to_byte()
    raw[off + 3] = ((b1 >> 24) & 0xFFU).to_byte()
    raw[off + 4] = (b2 & 0xFFU).to_byte()
    raw[off + 5] = ((b2 >> 8) & 0xFFU).to_byte()
    raw[off + 6] = ((b2 >> 16) & 0xFFU).to_byte()
    raw[off + 7] = ((b2 >> 24) & 0xFFU).to_byte()
  }
  let sample_table_sha256 = compute_sha256_bytes(Bytes::from_array(raw))
  Ok({ sample_count, pairs, sample_table_sha256 })
}

///|
/// Heitz (2018) GGX visible-normal distribution (VNDF) importance sampling in
/// tangent space for view direction `(vx, vy, vz)` (`vz > 0`), roughness `alpha`,
/// and uniform pair `(u1, u2)` in `[0, 1)^2`.
pub fn sample_ggx_vndf(
  vx : Double,
  vy : Double,
  vz : Double,
  alpha : Double,
  u1 : Double,
  u2 : Double,
) -> (Double, Double, Double) {
  let a = if alpha < 1.0e-4 { 1.0e-4 } else { alpha }
  let (vhx, vhy, vhz) = normalize_vec3(a * vx, a * vy, if vz < 1.0e-4 { 1.0e-4 } else { vz })
  let lensq = vhx * vhx + vhy * vhy
  let (t1x, t1y, t1z) = if lensq > 1.0e-14 {
    let inv = 1.0 / lensq.sqrt()
    (-vhy * inv, vhx * inv, 0.0)
  } else {
    (1.0, 0.0, 0.0)
  }
  let t2x = vhy * t1z - vhz * t1y
  let t2y = vhz * t1x - vhx * t1z
  let t2z = vhx * t1y - vhy * t1x

  let r = clamp_d(u1, 0.0, 0.999999).sqrt()
  let phi = 2.0 * @math.PI * u2
  let p1 = r * @math.cos(phi)
  let p2_raw = r * @math.sin(phi)
  let s = 0.5 * (1.0 + vhz)
  let disk_rem = 1.0 - p1 * p1
  let disk_h = if disk_rem > 0.0 { disk_rem.sqrt() } else { 0.0 }
  let p2 = (1.0 - s) * disk_h + s * p2_raw
  let nh_rem = 1.0 - p1 * p1 - p2 * p2
  let nh_z_proj = if nh_rem > 0.0 { nh_rem.sqrt() } else { 0.0 }

  let nhx = p1 * t1x + p2 * t2x + nh_z_proj * vhx
  let nhy = p1 * t1y + p2 * t2y + nh_z_proj * vhy
  let nhz = p1 * t1z + p2 * t2z + nh_z_proj * vhz
  normalize_vec3(a * nhx, a * nhy, if nhz > 0.0 { nhz } else { 0.0 })
}

///|
fn build_tangent_basis(
  nx : Double,
  ny : Double,
  nz : Double,
) -> ((Double, Double, Double), (Double, Double, Double)) {
  let abs_z = if nz < 0.0 { -nz } else { nz }
  let (ux, uy, uz) = if abs_z < 0.999 { (0.0, 0.0, 1.0) } else { (1.0, 0.0, 0.0) }
  let tx = uy * nz - uz * ny
  let ty = uz * nx - ux * nz
  let tz = ux * ny - uy * nx
  let (ntx, nty, ntz) = normalize_vec3(tx, ty, tz)
  let bx = ny * ntz - nz * nty
  let by = nz * ntx - nx * ntz
  let bz = nx * nty - ny * ntx
  ((ntx, nty, ntz), (bx, by, bz))
}

///|
/// Builds a 2x2 box-filtered source cubemap mip pyramid for filtered importance sampling.
pub fn build_source_cubemap_mip_chain(
  base : CubeMapLevel,
  mip_count : Int,
) -> Result[Array[CubeMapLevel], V5IblError] {
  if mip_count <= 0 {
    return Err(V5IblError::InvalidBudget("mip_count must be positive"))
  }
  let chain : Array[CubeMapLevel] = [base]
  let mut prev = base
  let faces = canonical_cube_face_order()
  let one_f = Float::from_double(1.0)
  for _m = 1; _m < mip_count; _m = _m + 1 {
    let next_res = if prev.resolution > 1 { prev.resolution >> 1 } else { 1 }
    if next_res == prev.resolution {
      chain.push(prev)
      continue
    }
    let src_res = prev.resolution
    let dst_rgba : Array[Float] = Array::make(
      6 * next_res * next_res * 4,
      Float::from_double(0.0),
    )
    for f = 0; f < 6; f = f + 1 {
      let src_face = f * src_res * src_res * 4
      let dst_face = f * next_res * next_res * 4
      for y = 0; y < next_res; y = y + 1 {
        let sy0 = y * 2
        let sy1 = sy0 + 1
        for x = 0; x < next_res; x = x + 1 {
          let sx0 = x * 2
          let sx1 = sx0 + 1
          let i00 = src_face + (sy0 * src_res + sx0) * 4
          let i10 = src_face + (sy0 * src_res + sx1) * 4
          let i01 = src_face + (sy1 * src_res + sx0) * 4
          let i11 = src_face + (sy1 * src_res + sx1) * 4
          let dst = dst_face + (y * next_res + x) * 4
          dst_rgba[dst] = Float::from_double(
            0.25 *
            (prev.rgba[i00].to_double() +
            prev.rgba[i10].to_double() +
            prev.rgba[i01].to_double() +
            prev.rgba[i11].to_double()),
          )
          dst_rgba[dst + 1] = Float::from_double(
            0.25 *
            (prev.rgba[i00 + 1].to_double() +
            prev.rgba[i10 + 1].to_double() +
            prev.rgba[i01 + 1].to_double() +
            prev.rgba[i11 + 1].to_double()),
          )
          dst_rgba[dst + 2] = Float::from_double(
            0.25 *
            (prev.rgba[i00 + 2].to_double() +
            prev.rgba[i10 + 2].to_double() +
            prev.rgba[i01 + 2].to_double() +
            prev.rgba[i11 + 2].to_double()),
          )
          dst_rgba[dst + 3] = one_f
        }
      }
    }
    let upload = match encode_linear_rgba_to_half_float(dst_rgba) {
      Ok(u) => u
      Err(e) => return Err(e)
    }
    let next_level : CubeMapLevel = {
      resolution: next_res,
      face_order: faces,
      rgba: dst_rgba,
      upload,
    }
    chain.push(next_level)
    prev = next_level
  }
  Ok(chain)
}

///|
fn sample_cube_chain_lod(
  chain : Array[CubeMapLevel],
  dx : Double,
  dy : Double,
  dz : Double,
  lod : Double,
) -> (Double, Double, Double) {
  let max_lod = (chain.length() - 1).to_double()
  let clamped = clamp_d(lod, 0.0, max_lod)
  let lo = clamped.floor().to_int()
  let hi = if lo + 1 < chain.length() { lo + 1 } else { lo }
  let frac = clamped - lo.to_double()
  let (r0, g0, b0) = sample_cubemap_level(chain[lo], dx, dy, dz)
  if lo == hi || frac <= 1.0e-6 {
    (r0, g0, b0)
  } else {
    let (r1, g1, b1) = sample_cubemap_level(chain[hi], dx, dy, dz)
    (
      r0 + (r1 - r0) * frac,
      g0 + (g1 - g0) * frac,
      b0 + (b1 - b0) * frac,
    )
  }
}

///|
fn log2_positive(x : Double) -> Double {
  @math.ln(x) / 0.6931471805599453
}

///|
/// Prefilters a verified source cubemap into a full GGX specular PMREM roughness
/// mip sequence using the pinned `GgxSampleTable` and filtered importance sampling (`SWB5-043`).
pub fn bake_specular_pmrem(
  source_cube : CubeMapLevel,
  mip_count : Int,
  sample_table : GgxSampleTable,
  sampling_mode? : CubeSamplingMode = HardwareLinearFilter,
) -> Result[SpecularPmremMap, V5IblError] {
  let base_res = source_cube.resolution
  let mut max_possible_mips = 1
  let mut r_tmp = base_res
  while r_tmp > 1 {
    r_tmp = r_tmp >> 1
    max_possible_mips = max_possible_mips + 1
  }
  if mip_count <= 0 || mip_count > max_possible_mips {
    return Err(
      V5IblError::InvalidBudget(
        "specular mip_count \{mip_count} out of valid range 1..\{max_possible_mips}",
      ),
    )
  }
  let source_chain = match
    build_source_cubemap_mip_chain(source_cube, max_possible_mips) {
    Ok(c) => c
    Err(e) => return Err(e)
  }

  let faces = canonical_cube_face_order()
  let roughness_levels : Array[Double] = []
  let mips : Array[CubeMapLevel] = []
  let digest_builder = StringBuilder()
  digest_builder.write_string("v5_ibl_pmrem/1|")
  digest_builder.write_string(sample_table.sample_table_sha256)
  let one_f = Float::from_double(1.0)
  let sa_texel = 4.0 * @math.PI / (6.0 * base_res.to_double() * base_res.to_double())
  let n_samples_d = sample_table.sample_count.to_double()

  for m = 0; m < mip_count; m = m + 1 {
    let roughness = if mip_count == 1 {
      0.0
    } else {
      m.to_double() / (mip_count - 1).to_double()
    }
    roughness_levels.push(roughness)
    let mip_res_raw = base_res >> m
    let mip_res = if mip_res_raw > 0 { mip_res_raw } else { 1 }
    let level : CubeMapLevel = if m == 0 {
      source_cube
    } else {
      let alpha = roughness * roughness
      let alpha2 = alpha * alpha
      let inv_res = 1.0 / mip_res.to_double()
      let rgba : Array[Float] = Array::make(
        6 * mip_res * mip_res * 4,
        Float::from_double(0.0),
      )
      for f = 0; f < 6; f = f + 1 {
        let face = faces[f]
        let face_base = f * mip_res * mip_res * 4
        for y = 0; y < mip_res; y = y + 1 {
          let t = 2.0 * ((y.to_double() + 0.5) * inv_res) - 1.0
          for x = 0; x < mip_res; x = x + 1 {
            let s = 2.0 * ((x.to_double() + 0.5) * inv_res) - 1.0
            let (dx, dy, dz) = face.direction_for_st(s, t)
            let (nx, ny, nz) = normalize_vec3(dx, dy, dz)
            let ((tx, ty, tz), (bx, by, bz)) = build_tangent_basis(nx, ny, nz)
            let mut sum_r = 0.0
            let mut sum_g = 0.0
            let mut sum_b = 0.0
            let mut total_w = 0.0
            for k = 0; k < sample_table.sample_count; k = k + 1 {
              let (u1, u2) = sample_table.pairs[k]
              // Heitz GGX VNDF in tangent space for isotropic V = N = (0, 0, 1)
              let (htx, hty, htz) = sample_ggx_vndf(0.0, 0.0, 1.0, alpha, u1, u2)
              let hx = tx * htx + bx * hty + nx * htz
              let hy = ty * htx + by * hty + ny * htz
              let hz = tz * htx + bz * hty + nz * htz
              let v_dot_h = clamp_d(nx * hx + ny * hy + nz * hz, 0.0, 1.0)
              let lx = 2.0 * v_dot_h * hx - nx
              let ly = 2.0 * v_dot_h * hy - ny
              let lz = 2.0 * v_dot_h * hz - nz
              let n_dot_l = nx * lx + ny * ly + nz * lz
              if n_dot_l > 0.0 {
                // GGX NDF D(h) and filtered importance sampling source mip LOD
                let n_dot_h = clamp_d(htz, 0.0, 1.0)
                let denom_d = n_dot_h * n_dot_h * (alpha2 - 1.0) + 1.0
                let d_ggx = alpha2 / (@math.PI * denom_d * denom_d + 1.0e-12)
                let pdf = d_ggx * n_dot_h / (4.0 * v_dot_h + 1.0e-7) + 1.0e-7
                let sa_sample = 1.0 / (n_samples_d * pdf + 1.0e-9)
                let ratio = sa_sample / sa_texel
                let lod = if ratio > 1.0 { 0.5 * log2_positive(ratio) } else { 0.0 }
                let (sr, sg, sb) = sample_cube_chain_lod(
                  source_chain,
                  lx,
                  ly,
                  lz,
                  lod,
                )
                sum_r = sum_r + sr * n_dot_l
                sum_g = sum_g + sg * n_dot_l
                sum_b = sum_b + sb * n_dot_l
                total_w = total_w + n_dot_l
              }
            }
            let dst = face_base + (y * mip_res + x) * 4
            if total_w > 1.0e-9 {
              rgba[dst] = Float::from_double(sum_r / total_w)
              rgba[dst + 1] = Float::from_double(sum_g / total_w)
              rgba[dst + 2] = Float::from_double(sum_b / total_w)
            }
            rgba[dst + 3] = one_f
          }
        }
      }
      let upload = match encode_linear_rgba_to_half_float(rgba) {
        Ok(u) => u
        Err(e) => return Err(e)
      }
      { resolution: mip_res, face_order: faces, rgba, upload }
    }
    mips.push(level)
    digest_builder.write_string("|m")
    digest_builder.write_string(m.to_string())
    digest_builder.write_string("=")
    digest_builder.write_string(level.upload.upload_sha256)
  }

  let pmrem_sha256 = compute_sha256_utf8(digest_builder.to_string())
  Ok({
    base_resolution: base_res,
    mip_count,
    roughness_levels,
    mips,
    sample_table_sha256: sample_table.sample_table_sha256,
    sampling_mode,
    pmrem_sha256,
  })
}

///|
/// Samples the prefiltered specular PMREM mip chain at reflection direction
/// `(dx, dy, dz)` and perceptual `roughness` in `[0, 1]`, emitting an explicit
/// `PmremSampleTrace` (`SWB5-043`, `design.md:102`).
///
/// Negative-control knob: `force_mip_zero_mutant` ignores roughness and always
/// reads mip level 0.
pub fn sample_pmrem_specular(
  pmrem : SpecularPmremMap,
  dx : Double,
  dy : Double,
  dz : Double,
  roughness : Double,
  force_mip_zero_mutant? : Bool = false,
  flip_vertical_mutant? : Bool = false,
) -> ((Double, Double, Double), PmremSampleTrace) {
  let eval_dy = if flip_vertical_mutant { -dy } else { dy }
  let clamped_r = clamp_d(roughness, 0.0, 1.0)
  let max_mip = pmrem.mip_count - 1
  let requested_lod = if force_mip_zero_mutant || max_mip <= 0 {
    0.0
  } else {
    clamped_r * max_mip.to_double()
  }
  let mip_low = requested_lod.floor().to_int()
  let mip_blend = requested_lod - mip_low.to_double()
  let mip_high = if mip_blend > 1.0e-6 && mip_low + 1 <= max_mip {
    mip_low + 1
  } else {
    mip_low
  }
  let (r0, g0, b0) = sample_cubemap_level(pmrem.mips[mip_low], dx, eval_dy, dz)
  let rgb = if mip_low == mip_high || mip_blend <= 1.0e-6 {
    (r0, g0, b0)
  } else {
    let (r1, g1, b1) = sample_cubemap_level(pmrem.mips[mip_high], dx, eval_dy, dz)
    (
      r0 + (r1 - r0) * mip_blend,
      g0 + (g1 - g0) * mip_blend,
      b0 + (b1 - b0) * mip_blend,
    )
  }
  let trace : PmremSampleTrace = {
    roughness: clamped_r,
    requested_lod,
    mip_low,
    mip_high,
    mip_blend,
    sampling_mode: pmrem.sampling_mode,
    forced_mip_zero: force_mip_zero_mutant,
  }
  (rgb, trace)
}

///|
/// Measures peak luminance and RMS angular spread (radians) of an impulse
/// centered at `impulse_dir` for a given `roughness` (`SWB5-043`).
pub fn measure_pmrem_highlight_width(
  pmrem : SpecularPmremMap,
  impulse_dir : (Double, Double, Double),
  roughness : Double,
  force_mip_zero_mutant? : Bool = false,
) -> (Double, Double) {
  let (nx, ny, nz) = normalize_vec3(impulse_dir.0, impulse_dir.1, impulse_dir.2)
  let ((tx, ty, tz), (bx, by, bz)) = build_tangent_basis(nx, ny, nz)
  let ((pr, pg, pb), _) = sample_pmrem_specular(
    pmrem,
    nx,
    ny,
    nz,
    roughness,
    force_mip_zero_mutant~,
  )
  let peak_lum = 0.2126 * pr + 0.7152 * pg + 0.0722 * pb
  let mut weighted_angle_sq = 0.0
  let mut total_weight = 0.0
  let ring_steps = 12
  let azim_steps = 8
  for r_idx = 0; r_idx <= ring_steps; r_idx = r_idx + 1 {
    let theta = r_idx.to_double() / ring_steps.to_double() * (0.45 * @math.PI)
    let sin_t = @math.sin(theta)
    let cos_t = @math.cos(theta)
    let ring_w = if r_idx == 0 { 0.02 } else { sin_t }
    for a_idx = 0; a_idx < azim_steps; a_idx = a_idx + 1 {
      let phi = 2.0 * @math.PI * a_idx.to_double() / azim_steps.to_double()
      let cphi = @math.cos(phi)
      let sphi = @math.sin(phi)
      let dx = nx * cos_t + (tx * cphi + bx * sphi) * sin_t
      let dy = ny * cos_t + (ty * cphi + by * sphi) * sin_t
      let dz = nz * cos_t + (tz * cphi + bz * sphi) * sin_t
      let ((sr, sg, sb), _) = sample_pmrem_specular(
        pmrem,
        dx,
        dy,
        dz,
        roughness,
        force_mip_zero_mutant~,
      )
      let lum = 0.2126 * sr + 0.7152 * sg + 0.0722 * sb
      let w = lum * ring_w
      weighted_angle_sq = weighted_angle_sq + w * theta * theta
      total_weight = total_weight + w
    }
  }
  let rms_width = if total_weight > 1.0e-12 {
    (weighted_angle_sq / total_weight).sqrt()
  } else {
    0.0
  }
  (peak_lum, rms_width)
}

///|
/// Audits uniform-environment energy conservation across all PMREM mip levels (`SWB5-043`).
pub fn audit_pmrem_uniform_energy(
  pmrem : SpecularPmremMap,
  expected_rgb : (Double, Double, Double),
  tol? : Double = 0.02,
) -> Result[Unit, V5IblError] {
  let dirs : Array[(Double, Double, Double)] = [
    (1.0, 0.0, 0.0),
    (0.0, 1.0, 0.0),
    (0.0, 0.0, 1.0),
    (-0.57735, -0.57735, 0.57735),
  ]
  for m = 0; m < pmrem.mip_count; m = m + 1 {
    let rough = pmrem.roughness_levels[m]
    for d = 0; d < dirs.length(); d = d + 1 {
      let (dx, dy, dz) = dirs[d]
      let ((r, g, b), _) = sample_pmrem_specular(pmrem, dx, dy, dz, rough)
      let dr = if r > expected_rgb.0 { r - expected_rgb.0 } else { expected_rgb.0 - r }
      let dg = if g > expected_rgb.1 { g - expected_rgb.1 } else { expected_rgb.1 - g }
      let db = if b > expected_rgb.2 { b - expected_rgb.2 } else { expected_rgb.2 - b }
      if dr > tol || dg > tol || db > tol {
        return Err(
          V5IblError::InvalidProfile(
            "PMREM uniform energy drift at mip \{m} (rough=\{rough}): got (\{r}, \{g}, \{b})",
          ),
        )
      }
    }
  }
  Ok(())
}

///|
/// Audits that a bright impulse broadens strictly across increasing roughness
/// levels. Fails on a mutant roughness sampler pinned to mip 0 (`SWB5-043`).
pub fn audit_pmrem_roughness_ramp(
  pmrem : SpecularPmremMap,
  impulse_dir : (Double, Double, Double),
  force_mip_zero_mutant? : Bool = false,
) -> Result[Array[(Double, Double, Double)], V5IblError] {
  let ramp : Array[Double] = [0.0, 0.25, 0.5, 0.75, 1.0]
  let measurements : Array[(Double, Double, Double)] = []
  let mut prev_width = -1.0
  let mut first_peak = 0.0
  let mut last_peak = 0.0
  let mut first_width = 0.0
  let mut last_width = 0.0
  for i = 0; i < ramp.length(); i = i + 1 {
    let rough = ramp[i]
    let (peak, width) = measure_pmrem_highlight_width(
      pmrem,
      impulse_dir,
      rough,
      force_mip_zero_mutant~,
    )
    measurements.push((rough, peak, width))
    if i == 0 {
      first_peak = peak
      first_width = width
    } else {
      if width <= prev_width + 0.005 {
        return Err(
          V5IblError::InvalidProfile(
            "PMREM highlight failed to broaden at roughness \{rough}: prev_width=\{prev_width}, width=\{width}",
          ),
        )
      }
    }
    prev_width = width
    last_peak = peak
    last_width = width
  }
  if !(last_width > first_width * 1.4 && last_peak < first_peak * 0.75) {
    return Err(
      V5IblError::InvalidProfile(
        "PMREM roughness ramp broadening/attenuation insufficient (width \{first_width}->\{last_width}, peak \{first_peak}->\{last_peak})",
      ),
    )
  }
  Ok(measurements)
}

///|
/// Audits that a prefiltered PMREM directional impulse preserves world-axis
/// orientation across mip levels and peaks strictly on `expected_axis`.
/// Detects flipped-vertical-axis orientation faults (`SWB5-043`).
pub fn audit_pmrem_impulse_orientation(
  pmrem : SpecularPmremMap,
  expected_axis : CubeFace,
  roughness? : Double = 0.25,
  flip_vertical_mutant? : Bool = false,
  min_ratio? : Double = 3.0,
) -> Result[Unit, V5IblError] {
  let dirs : Array[(CubeFace, (Double, Double, Double))] = [
    (PosX, (1.0, 0.0, 0.0)),
    (NegX, (-1.0, 0.0, 0.0)),
    (PosY, (0.0, 1.0, 0.0)),
    (NegY, (0.0, -1.0, 0.0)),
    (PosZ, (0.0, 0.0, 1.0)),
    (NegZ, (0.0, 0.0, -1.0)),
  ]
  let opposite_face = match expected_axis {
    PosX => NegX
    NegX => PosX
    PosY => NegY
    NegY => PosY
    PosZ => NegZ
    NegZ => PosZ
  }
  let mut expected_lum = -1.0
  let mut opposite_lum = -1.0
  let mut max_lum = -1.0
  let mut max_face = PosX
  for i = 0; i < dirs.length(); i = i + 1 {
    let (face, (dx, dy, dz)) = dirs[i]
    let ((r, g, b), _) = sample_pmrem_specular(
      pmrem,
      dx,
      dy,
      dz,
      roughness,
      flip_vertical_mutant~,
    )
    let lum = 0.2126 * r + 0.7152 * g + 0.0722 * b
    if face == expected_axis {
      expected_lum = lum
    }
    if face == opposite_face {
      opposite_lum = lum
    }
    if lum > max_lum {
      max_lum = lum
      max_face = face
    }
  }
  if max_face != expected_axis {
    return Err(
      V5IblError::InvalidProfile(
        "PMREM directional impulse peaked on \{max_face.as_str()} instead of expected \{expected_axis.as_str()}",
      ),
    )
  }
  if expected_lum <= 0.0 || expected_lum < opposite_lum * min_ratio {
    return Err(
      V5IblError::InvalidProfile(
        "PMREM directional impulse axis contrast too weak (expected=\{expected_lum}, opposite=\{opposite_lum})",
      ),
    )
  }
  Ok(())
}
