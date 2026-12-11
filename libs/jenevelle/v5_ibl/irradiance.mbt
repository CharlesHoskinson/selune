///|
/// Diffuse environment irradiance pipeline and verified equirectangular-to-cube
/// projection for Jenevelle v5 (`SWB5-042`).
///
/// Uses canonical right-handed cube face order (`+X, -X, +Y, -Y, +Z, -Z`) and
/// L2 spherical harmonic cosine convolution with shared `1/pi` normalization
/// between prefilter and diffuse BRDF evaluation (`design.md:102, 129-132`).

///|
/// Single mip level of a 6-face right-handed cubemap in canonical face order.
#derive(Debug, Eq)
pub(all) struct CubeMapLevel {
  resolution : Int
  face_order : Array[CubeFace]
  rgba : Array[Float]
  upload : HalfFloatUpload
}

///|
/// Baked diffuse irradiance cubemap + L2 spherical harmonic coefficients (`SWB5-042`).
#derive(Debug, Eq)
pub(all) struct DiffuseIrradianceMap {
  resolution : Int
  face_order : Array[CubeFace]
  pi_normalization_shared : Bool
  sh_l2_coeffs : Array[(Double, Double, Double)]
  cube : CubeMapLevel
  irradiance_sha256 : String
}

///|
fn clamp_d(v : Double, lo : Double, hi : Double) -> Double {
  if v < lo {
    lo
  } else if v > hi {
    hi
  } else {
    v
  }
}

///|
fn normalize_vec3(
  x : Double,
  y : Double,
  z : Double,
) -> (Double, Double, Double) {
  let len = (x * x + y * y + z * z).sqrt()
  if len <= 1.0e-12 || len.is_nan() || len.is_inf() {
    (0.0, 1.0, 0.0)
  } else {
    (x / len, y / len, z / len)
  }
}

///|
/// Maps a world-space unit direction `(dx, dy, dz)` to canonical top-left
/// equirectangular `(u, v)` in `[0, 1]^2` (`+Y -> v=0`, `-Y -> v=1`).
/// When `flip_vertical_mutant` is true, inverts `v -> 1 - v` for the `SWB5-042`
/// reversed-vertical-axis negative control.
pub fn equirect_uv_for_direction(
  dx : Double,
  dy : Double,
  dz : Double,
  flip_vertical_mutant? : Bool = false,
) -> (Double, Double) {
  let (nx, ny, nz) = normalize_vec3(dx, dy, dz)
  let phi = @math.atan2(nz, nx)
  let theta = @math.acos(clamp_d(ny, -1.0, 1.0))
  let mut u = phi / (2.0 * @math.PI) + 0.5
  if u < 0.0 {
    u = u + 1.0
  } else if u >= 1.0 {
    u = u - 1.0
  }
  let raw_v = clamp_d(theta / @math.PI, 0.0, 1.0)
  let v = if flip_vertical_mutant { 1.0 - raw_v } else { raw_v }
  (u, v)
}

///|
/// Bilinearly samples a decoded scene-linear equirectangular RGBE image along
/// world direction `(dx, dy, dz)` (horizontal wrap, vertical clamp).
pub fn sample_equirect_linear(
  decoded : DecodedRgbeImage,
  dx : Double,
  dy : Double,
  dz : Double,
  flip_vertical_mutant? : Bool = false,
) -> (Double, Double, Double) {
  let w = decoded.source.width
  let h = decoded.source.height
  let (u, v) = equirect_uv_for_direction(dx, dy, dz, flip_vertical_mutant~)
  let fx = u * w.to_double() - 0.5
  let fy = v * h.to_double() - 0.5
  let x0_raw = fx.floor().to_int()
  let y0_raw = fy.floor().to_int()
  let tx = fx - x0_raw.to_double()
  let ty = fy - y0_raw.to_double()
  let x0 = (x0_raw % w + w) % w
  let x1 = (x0 + 1) % w
  let y0 = if y0_raw < 0 { 0 } else if y0_raw >= h { h - 1 } else { y0_raw }
  let y1 = if y0 + 1 >= h { h - 1 } else { y0 + 1 }

  let i00 = (y0 * w + x0) * 4
  let i10 = (y0 * w + x1) * 4
  let i01 = (y1 * w + x0) * 4
  let i11 = (y1 * w + x1) * 4
  let w00 = (1.0 - tx) * (1.0 - ty)
  let w10 = tx * (1.0 - ty)
  let w01 = (1.0 - tx) * ty
  let w11 = tx * ty
  let data = decoded.linear_rgba
  let r = data[i00].to_double() * w00 +
    data[i10].to_double() * w10 +
    data[i01].to_double() * w01 +
    data[i11].to_double() * w11
  let g = data[i00 + 1].to_double() * w00 +
    data[i10 + 1].to_double() * w10 +
    data[i01 + 1].to_double() * w01 +
    data[i11 + 1].to_double() * w11
  let b = data[i00 + 2].to_double() * w00 +
    data[i10 + 2].to_double() * w10 +
    data[i01 + 2].to_double() * w01 +
    data[i11 + 2].to_double() * w11
  (r, g, b)
}

///|
/// Maps a world direction `(dx, dy, dz)` to `(face_index 0..5, s, t)` in `[-1, 1]^2`
/// consistent with `CubeFace::direction_for_st` (`design.md:132`).
pub fn direction_to_cube_face_st(
  dx : Double,
  dy : Double,
  dz : Double,
) -> (Int, Double, Double) {
  let ax = if dx < 0.0 { -dx } else { dx }
  let ay = if dy < 0.0 { -dy } else { dy }
  let az = if dz < 0.0 { -dz } else { dz }
  if ax >= ay && ax >= az {
    let inv = if ax > 1.0e-12 { 1.0 / ax } else { 1.0 }
    if dx >= 0.0 {
      // PosX: (1, -t, -s) => s = -dz/ax, t = -dy/ax
      (0, clamp_d(-dz * inv, -1.0, 1.0), clamp_d(-dy * inv, -1.0, 1.0))
    } else {
      // NegX: (-1, -t, s) => s = dz/ax, t = -dy/ax
      (1, clamp_d(dz * inv, -1.0, 1.0), clamp_d(-dy * inv, -1.0, 1.0))
    }
  } else if ay >= ax && ay >= az {
    let inv = if ay > 1.0e-12 { 1.0 / ay } else { 1.0 }
    if dy >= 0.0 {
      // PosY: (s, 1, t) => s = dx/ay, t = dz/ay
      (2, clamp_d(dx * inv, -1.0, 1.0), clamp_d(dz * inv, -1.0, 1.0))
    } else {
      // NegY: (s, -1, -t) => s = dx/ay, t = -dz/ay
      (3, clamp_d(dx * inv, -1.0, 1.0), clamp_d(-dz * inv, -1.0, 1.0))
    }
  } else {
    let inv = if az > 1.0e-12 { 1.0 / az } else { 1.0 }
    if dz >= 0.0 {
      // PosZ: (s, -t, 1) => s = dx/az, t = -dy/az
      (4, clamp_d(dx * inv, -1.0, 1.0), clamp_d(-dy * inv, -1.0, 1.0))
    } else {
      // NegZ: (-s, -t, -1) => s = -dx/az, t = -dy/az
      (5, clamp_d(-dx * inv, -1.0, 1.0), clamp_d(-dy * inv, -1.0, 1.0))
    }
  }
}

///|
/// Samples a `CubeMapLevel` along world direction `(dx, dy, dz)` using exact
/// bilinear interpolation within the resolved face.
pub fn sample_cubemap_level(
  level : CubeMapLevel,
  dx : Double,
  dy : Double,
  dz : Double,
) -> (Double, Double, Double) {
  let res = level.resolution
  let (face_idx, s, t) = direction_to_cube_face_st(dx, dy, dz)
  let u = 0.5 * (s + 1.0)
  let v = 0.5 * (t + 1.0)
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
  let face_stride = res * res * 4
  let base = face_idx * face_stride
  let i00 = base + (y0 * res + x0) * 4
  let i10 = base + (y0 * res + x1) * 4
  let i01 = base + (y1 * res + x0) * 4
  let i11 = base + (y1 * res + x1) * 4
  let w00 = (1.0 - tx) * (1.0 - ty)
  let w10 = tx * (1.0 - ty)
  let w01 = (1.0 - tx) * ty
  let w11 = tx * ty
  let data = level.rgba
  let r = data[i00].to_double() * w00 +
    data[i10].to_double() * w10 +
    data[i01].to_double() * w01 +
    data[i11].to_double() * w11
  let g = data[i00 + 1].to_double() * w00 +
    data[i10 + 1].to_double() * w10 +
    data[i01 + 1].to_double() * w01 +
    data[i11 + 1].to_double() * w11
  let b = data[i00 + 2].to_double() * w00 +
    data[i10 + 2].to_double() * w10 +
    data[i01 + 2].to_double() * w01 +
    data[i11 + 2].to_double() * w11
  (r, g, b)
}

///|
/// Projects a verified decoded equirectangular HDR source into a 6-face
/// canonical right-handed cubemap (`+X, -X, +Y, -Y, +Z, -Z`).
pub fn bake_source_cubemap_from_equirect(
  decoded : DecodedRgbeImage,
  resolution : Int,
  flip_vertical_mutant? : Bool = false,
) -> Result[CubeMapLevel, V5IblError] {
  match decoded.source.validate() {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  if resolution <= 0 ||
    (resolution & (resolution - 1)) != 0 ||
    resolution > V5_IBL_DEFAULT_MAX_DIMENSION {
    return Err(
      V5IblError::InvalidDimensions(
        width=resolution,
        height=resolution,
        reason="cubemap resolution must be a positive power of two",
      ),
    )
  }
  let faces = canonical_cube_face_order()
  let total_floats = 6 * resolution * resolution * 4
  let rgba : Array[Float] = Array::make(total_floats, Float::from_double(0.0))
  let one_f = Float::from_double(1.0)
  let inv_res = 1.0 / resolution.to_double()
  let exposure_scale = decoded.source.exposure
  for f = 0; f < 6; f = f + 1 {
    let face = faces[f]
    let face_base = f * resolution * resolution * 4
    for y = 0; y < resolution; y = y + 1 {
      let t = 2.0 * ((y.to_double() + 0.5) * inv_res) - 1.0
      for x = 0; x < resolution; x = x + 1 {
        let s = 2.0 * ((x.to_double() + 0.5) * inv_res) - 1.0
        let (dx, dy, dz) = face.direction_for_st(s, t)
        let (r, g, b) = sample_equirect_linear(
          decoded,
          dx,
          dy,
          dz,
          flip_vertical_mutant~,
        )
        let dst = face_base + (y * resolution + x) * 4
        rgba[dst] = Float::from_double(r * exposure_scale)
        rgba[dst + 1] = Float::from_double(g * exposure_scale)
        rgba[dst + 2] = Float::from_double(b * exposure_scale)
        rgba[dst + 3] = one_f
      }
    }
  }
  let upload = match encode_linear_rgba_to_half_float(rgba) {
    Ok(u) => u
    Err(e) => return Err(e)
  }
  Ok({ resolution, face_order: faces, rgba, upload })
}

///|
/// Constructs a synthetic constant-radiance cubemap for analytic verification (`SWB5-042`, `SWB5-043`).
pub fn build_constant_cubemap(
  resolution : Int,
  color_rgb : (Double, Double, Double),
) -> Result[CubeMapLevel, V5IblError] {
  if resolution <= 0 || (resolution & (resolution - 1)) != 0 {
    return Err(
      V5IblError::InvalidDimensions(
        width=resolution,
        height=resolution,
        reason="cubemap resolution must be a positive power of two",
      ),
    )
  }
  let (cr, cg, cb) = color_rgb
  if cr.is_nan() ||
    cr.is_inf() ||
    cg.is_nan() ||
    cg.is_inf() ||
    cb.is_nan() ||
    cb.is_inf() ||
    cr < 0.0 ||
    cg < 0.0 ||
    cb < 0.0 {
    return Err(
      V5IblError::InvalidProfile("constant cubemap color must be finite and >= 0"),
    )
  }
  let faces = canonical_cube_face_order()
  let total_pixels = 6 * resolution * resolution
  let rgba : Array[Float] = Array::make(
    total_pixels * 4,
    Float::from_double(0.0),
  )
  let rf = Float::from_double(cr)
  let gf = Float::from_double(cg)
  let bf = Float::from_double(cb)
  let one_f = Float::from_double(1.0)
  for p = 0; p < total_pixels; p = p + 1 {
    let dst = p * 4
    rgba[dst] = rf
    rgba[dst + 1] = gf
    rgba[dst + 2] = bf
    rgba[dst + 3] = one_f
  }
  let upload = match encode_linear_rgba_to_half_float(rgba) {
    Ok(u) => u
    Err(e) => return Err(e)
  }
  Ok({ resolution, face_order: faces, rgba, upload })
}

///|
/// Constructs a synthetic directional impulse cubemap concentrated around
/// `impulse_dir` (normalized) with angular cone cosine `min_cos` (`SWB5-042`, `SWB5-043`).
pub fn build_directional_impulse_cubemap(
  resolution : Int,
  impulse_dir : (Double, Double, Double),
  impulse_rgb : (Double, Double, Double),
  min_cos? : Double = 0.985,
) -> Result[CubeMapLevel, V5IblError] {
  if resolution <= 0 || (resolution & (resolution - 1)) != 0 {
    return Err(
      V5IblError::InvalidDimensions(
        width=resolution,
        height=resolution,
        reason="cubemap resolution must be a positive power of two",
      ),
    )
  }
  let (ix, iy, iz) = normalize_vec3(impulse_dir.0, impulse_dir.1, impulse_dir.2)
  let (ir, ig, ib) = impulse_rgb
  let faces = canonical_cube_face_order()
  let total_floats = 6 * resolution * resolution * 4
  let rgba : Array[Float] = Array::make(total_floats, Float::from_double(0.0))
  let one_f = Float::from_double(1.0)
  let inv_res = 1.0 / resolution.to_double()
  let mut best_dst = 0
  let mut best_dot = -2.0
  let mut hit_any = false
  for f = 0; f < 6; f = f + 1 {
    let face = faces[f]
    let face_base = f * resolution * resolution * 4
    for y = 0; y < resolution; y = y + 1 {
      let t = 2.0 * ((y.to_double() + 0.5) * inv_res) - 1.0
      for x = 0; x < resolution; x = x + 1 {
        let s = 2.0 * ((x.to_double() + 0.5) * inv_res) - 1.0
        let (dx, dy, dz) = face.direction_for_st(s, t)
        let (nx, ny, nz) = normalize_vec3(dx, dy, dz)
        let dot = nx * ix + ny * iy + nz * iz
        let dst = face_base + (y * resolution + x) * 4
        if dot > best_dot {
          best_dot = dot
          best_dst = dst
        }
        if dot >= min_cos {
          rgba[dst] = Float::from_double(ir)
          rgba[dst + 1] = Float::from_double(ig)
          rgba[dst + 2] = Float::from_double(ib)
          hit_any = true
        }
        rgba[dst + 3] = one_f
      }
    }
  }
  if !hit_any {
    rgba[best_dst] = Float::from_double(ir)
    rgba[best_dst + 1] = Float::from_double(ig)
    rgba[best_dst + 2] = Float::from_double(ib)
  }
  let upload = match encode_linear_rgba_to_half_float(rgba) {
    Ok(u) => u
    Err(e) => return Err(e)
  }
  Ok({ resolution, face_order: faces, rgba, upload })
}

///|
/// Evaluates the 9 orthonormal real L2 spherical harmonic basis functions on unit `(x, y, z)`.
fn eval_sh_l2_basis(x : Double, y : Double, z : Double) -> Array[Double] {
  [
    0.28209479177387814, // Y_0,0 = 1 / (2*sqrt(pi))
    0.4886025119029199 * y, // Y_1,-1
    0.4886025119029199 * z, // Y_1,0
    0.4886025119029199 * x, // Y_1,1
    1.0925484305920792 * x * y, // Y_2,-2
    1.0925484305920792 * y * z, // Y_2,-1
    0.31539156525252005 * (3.0 * z * z - 1.0), // Y_2,0
    1.0925484305920792 * x * z, // Y_2,1
    0.5462742152960396 * (x * x - y * y), // Y_2,2
  ]
}

///|
/// Cosine-lobe convolution weights divided by `pi` (`A_l / pi`: `1, 2/3, 1/4`),
/// sharing the `1/pi` normalization between irradiance prefilter and Lambertian BRDF.
fn sh_l2_irradiance_band_weight(k : Int) -> Double {
  if k == 0 {
    1.0
  } else if k <= 3 {
    2.0 / 3.0
  } else {
    0.25
  }
}

///|
/// Convolves a verified source cubemap into a cosine-weighted diffuse irradiance
/// cubemap via exact solid-angle-weighted L2 spherical harmonics (`SWB5-042`).
///
/// Negative-control knobs:
/// - `extra_pi_mutant`: multiplies output radiance by an extraneous `pi`
/// - `flip_vertical_mutant`: inverts vertical Y axis during irradiance synthesis
pub fn bake_diffuse_irradiance(
  source_cube : CubeMapLevel,
  irradiance_resolution : Int,
  extra_pi_mutant? : Bool = false,
  flip_vertical_mutant? : Bool = false,
) -> Result[DiffuseIrradianceMap, V5IblError] {
  if irradiance_resolution <= 0 ||
    (irradiance_resolution & (irradiance_resolution - 1)) != 0 ||
    irradiance_resolution > V5_IBL_DEFAULT_MAX_DIMENSION {
    return Err(
      V5IblError::InvalidDimensions(
        width=irradiance_resolution,
        height=irradiance_resolution,
        reason="irradiance_resolution must be a positive power of two",
      ),
    )
  }
  let src_res = source_cube.resolution
  let inv_src = 1.0 / src_res.to_double()
  let faces = canonical_cube_face_order()

  let acc_r : Array[Double] = Array::make(9, 0.0)
  let acc_g : Array[Double] = Array::make(9, 0.0)
  let acc_b : Array[Double] = Array::make(9, 0.0)
  let mut total_solid_angle = 0.0

  for f = 0; f < 6; f = f + 1 {
    let face = faces[f]
    let face_base = f * src_res * src_res * 4
    for y = 0; y < src_res; y = y + 1 {
      let t = 2.0 * ((y.to_double() + 0.5) * inv_src) - 1.0
      for x = 0; x < src_res; x = x + 1 {
        let s = 2.0 * ((x.to_double() + 0.5) * inv_src) - 1.0
        let (dx, dy, dz) = face.direction_for_st(s, t)
        let r2 = 1.0 + s * s + t * t
        let d_omega = 4.0 * inv_src * inv_src / (r2 * r2.sqrt())
        total_solid_angle = total_solid_angle + d_omega
        let (nx, ny, nz) = normalize_vec3(dx, dy, dz)
        let basis = eval_sh_l2_basis(nx, ny, nz)
        let src_off = face_base + (y * src_res + x) * 4
        let lr = source_cube.rgba[src_off].to_double()
        let lg = source_cube.rgba[src_off + 1].to_double()
        let lb = source_cube.rgba[src_off + 2].to_double()
        for k = 0; k < 9; k = k + 1 {
          let w = basis[k] * d_omega
          acc_r[k] = acc_r[k] + lr * w
          acc_g[k] = acc_g[k] + lg * w
          acc_b[k] = acc_b[k] + lb * w
        }
      }
    }
  }

  // Normalize discrete cubemap solid-angle sum to exact 4*pi so constant HDR maps to exact C.
  let norm_scale = 4.0 * @math.PI / total_solid_angle
  let pi_factor = if extra_pi_mutant { @math.PI } else { 1.0 }
  let sh_l2_coeffs : Array[(Double, Double, Double)] = []
  for k = 0; k < 9; k = k + 1 {
    let conv = sh_l2_irradiance_band_weight(k) * norm_scale * pi_factor
    sh_l2_coeffs.push((acc_r[k] * conv, acc_g[k] * conv, acc_b[k] * conv))
  }

  // Synthesize canonical 6-face irradiance cubemap.
  let total_floats = 6 * irradiance_resolution * irradiance_resolution * 4
  let irr_rgba : Array[Float] = Array::make(
    total_floats,
    Float::from_double(0.0),
  )
  let one_f = Float::from_double(1.0)
  let inv_irr = 1.0 / irradiance_resolution.to_double()
  for f = 0; f < 6; f = f + 1 {
    let face = faces[f]
    let face_base = f * irradiance_resolution * irradiance_resolution * 4
    for y = 0; y < irradiance_resolution; y = y + 1 {
      let t = 2.0 * ((y.to_double() + 0.5) * inv_irr) - 1.0
      for x = 0; x < irradiance_resolution; x = x + 1 {
        let s = 2.0 * ((x.to_double() + 0.5) * inv_irr) - 1.0
        let (dx, dy, dz) = face.direction_for_st(s, t)
        let eval_dy = if flip_vertical_mutant { -dy } else { dy }
        let (nx, ny, nz) = normalize_vec3(dx, eval_dy, dz)
        let basis = eval_sh_l2_basis(nx, ny, nz)
        let mut r = 0.0
        let mut g = 0.0
        let mut b = 0.0
        for k = 0; k < 9; k = k + 1 {
          let (cr, cg, cb) = sh_l2_coeffs[k]
          let bk = basis[k]
          r = r + cr * bk
          g = g + cg * bk
          b = b + cb * bk
        }
        let dst = face_base + (y * irradiance_resolution + x) * 4
        irr_rgba[dst] = Float::from_double(if r < 0.0 { 0.0 } else { r })
        irr_rgba[dst + 1] = Float::from_double(if g < 0.0 { 0.0 } else { g })
        irr_rgba[dst + 2] = Float::from_double(if b < 0.0 { 0.0 } else { b })
        irr_rgba[dst + 3] = one_f
      }
    }
  }
  let upload = match encode_linear_rgba_to_half_float(irr_rgba) {
    Ok(u) => u
    Err(e) => return Err(e)
  }
  let cube : CubeMapLevel = {
    resolution: irradiance_resolution,
    face_order: faces,
    rgba: irr_rgba,
    upload,
  }
  Ok({
    resolution: irradiance_resolution,
    face_order: faces,
    pi_normalization_shared: !extra_pi_mutant,
    sh_l2_coeffs,
    cube,
    irradiance_sha256: upload.upload_sha256,
  })
}

///|
/// Samples a baked `DiffuseIrradianceMap` along world normal `(nx, ny, nz)`.
pub fn sample_diffuse_irradiance(
  map : DiffuseIrradianceMap,
  nx : Double,
  ny : Double,
  nz : Double,
) -> (Double, Double, Double) {
  sample_cubemap_level(map.cube, nx, ny, nz)
}

///|
/// Evaluates Lambertian diffuse IBL contribution sharing the `1/pi` normalization
/// already folded into `DiffuseIrradianceMap` (`design.md:102`).
pub fn evaluate_diffuse_ibl_brdf(
  albedo_rgb : (Double, Double, Double),
  irradiance_rgb : (Double, Double, Double),
) -> (Double, Double, Double) {
  (
    albedo_rgb.0 * irradiance_rgb.0,
    albedo_rgb.1 * irradiance_rgb.1,
    albedo_rgb.2 * irradiance_rgb.2,
  )
}

///|
/// Audits all 6 cardinal axes of a constant-environment irradiance map against
/// expected scene-linear color `expected_rgb` within relative/absolute `tol`.
/// Detects extra-pi normalization errors (`SWB5-042`).
pub fn audit_diffuse_irradiance_constant(
  map : DiffuseIrradianceMap,
  expected_rgb : (Double, Double, Double),
  tol? : Double = 0.02,
) -> Result[Unit, V5IblError] {
  let axes : Array[(Double, Double, Double)] = [
    (1.0, 0.0, 0.0),
    (-1.0, 0.0, 0.0),
    (0.0, 1.0, 0.0),
    (0.0, -1.0, 0.0),
    (0.0, 0.0, 1.0),
    (0.0, 0.0, -1.0),
  ]
  for i = 0; i < axes.length(); i = i + 1 {
    let (ax, ay, az) = axes[i]
    let (r, g, b) = sample_diffuse_irradiance(map, ax, ay, az)
    let dr = if r > expected_rgb.0 { r - expected_rgb.0 } else { expected_rgb.0 - r }
    let dg = if g > expected_rgb.1 { g - expected_rgb.1 } else { expected_rgb.1 - g }
    let db = if b > expected_rgb.2 { b - expected_rgb.2 } else { expected_rgb.2 - b }
    if dr > tol || dg > tol || db > tol {
      return Err(
        V5IblError::InvalidProfile(
          "constant irradiance axis \{i} normalization mismatch: got (\{r}, \{g}, \{b}) vs expected (\{expected_rgb.0}, \{expected_rgb.1}, \{expected_rgb.2})",
        ),
      )
    }
  }
  Ok(())
}

///|
/// Audits that a directional impulse irradiance map peaks strictly along
/// `expected_axis` and exceeds the opposite axis by at least `min_ratio`.
/// Detects vertical-axis inversion and face orientation swaps (`SWB5-042`).
pub fn audit_diffuse_irradiance_impulse(
  map : DiffuseIrradianceMap,
  expected_axis : CubeFace,
  min_ratio? : Double = 4.0,
) -> Result[Unit, V5IblError] {
  let dirs : Array[(CubeFace, (Double, Double, Double))] = [
    (PosX, (1.0, 0.0, 0.0)),
    (NegX, (-1.0, 0.0, 0.0)),
    (PosY, (0.0, 1.0, 0.0)),
    (NegY, (0.0, -1.0, 0.0)),
    (PosZ, (0.0, 0.0, 1.0)),
    (NegZ, (0.0, 0.0, -1.0)),
  ]
  let mut expected_lum = -1.0
  let mut opposite_lum = -1.0
  let mut max_lum = -1.0
  let mut max_face = PosX
  let opposite_face = match expected_axis {
    PosX => NegX
    NegX => PosX
    PosY => NegY
    NegY => PosY
    PosZ => NegZ
    NegZ => PosZ
  }
  for i = 0; i < dirs.length(); i = i + 1 {
    let (face, (dx, dy, dz)) = dirs[i]
    let (r, g, b) = sample_diffuse_irradiance(map, dx, dy, dz)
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
        "directional impulse irradiance peaked on \{max_face.as_str()} instead of expected \{expected_axis.as_str()}",
      ),
    )
  }
  if expected_lum <= 0.0 || expected_lum < opposite_lum * min_ratio {
    return Err(
      V5IblError::InvalidProfile(
        "directional impulse irradiance contrast too weak (expected=\{expected_lum}, opposite=\{opposite_lum})",
      ),
    )
  }
  Ok(())
}
