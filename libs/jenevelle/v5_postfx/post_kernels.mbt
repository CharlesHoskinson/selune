///|
/// Production CPU post-processing kernels for `hoskinson/jenevelle/v5_postfx`:
/// - Two-stage MSAA resolve + transmissive/alpha-blended foreground composite (`SWB5-062`)
/// - Single-sample SSAO replay & indirect-only occlusion (`SWB5-062`, `SWB5-067`)
/// - Scene-linear HDR bloom thresholding, separable H/V blur & mip pyramid (`SWB5-064`)
/// - Exact pinned Three.js (`fd2bd09ef84abb6c80d825066d193812aed1e1e4`) tone mapping
///   operators (`Linear`, `Reinhard`, `Cineon`, `ACESFilmic`, `AgX`, `Neutral`) (`SWB5-065`)
/// - Exactly-once linear -> sRGB output color encoding & unorm8 readback (`SWB5-066`)
/// - Optional SDR FXAA / SMAA post anti-aliasing (`SWB5-067`)
/// - Generation- & graph-gated `PostGraphController::execute_frame` (`SWB5-061`..`067`, `072`).

///|
fn clamp_d(x : Double, lo : Double, hi : Double) -> Double {
  if x < lo {
    lo
  } else if x > hi {
    hi
  } else {
    x
  }
}

///|
fn clamp01(x : Double) -> Double {
  clamp_d(x, 0.0, 1.0)
}

///|
fn max_d(a : Double, b : Double) -> Double {
  if a > b {
    a
  } else {
    b
  }
}

///|
fn min_d(a : Double, b : Double) -> Double {
  if a < b {
    a
  } else {
    b
  }
}

///|
fn smoothstep_d(edge0 : Double, edge1 : Double, x : Double) -> Double {
  if edge1 <= edge0 {
    return if x >= edge1 { 1.0 } else { 0.0 }
  }
  let t = clamp01((x - edge0) / (edge1 - edge0))
  t * t * (3.0 - 2.0 * t)
}

///|
fn mix_d(a : Double, b : Double, t : Double) -> Double {
  a + (b - a) * t
}

///|
fn clamp_idx(i : Int32, limit : Int32) -> Int32 {
  if i < 0 {
    0
  } else if i >= limit {
    limit - 1
  } else {
    i
  }
}

///|
/// Linear Rec.709 / sRGB luminance (`ColorManagement.js:152`).
pub fn linear_rec709_luminance(c : LinearRgba) -> Double {
  0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b
}

///|
/// Pinned Three.js `LinearToSRGB` transfer (`ColorManagement.js:192-196`,
/// `colorspace_pars_fragment.glsl.js:11-13`).
pub fn linear_to_srgb_channel(c : Double) -> Double {
  let v = clamp01(c)
  if v <= 0.0031308 {
    v * 12.92
  } else {
    clamp01(1.055 * @math.pow(v, 0.41666) - 0.055)
  }
}

///|
/// Pinned Three.js `SRGBToLinear` inverse transfer (`ColorManagement.js:186-190`,
/// `colorspace_pars_fragment.glsl.js:7-9`).
pub fn srgb_to_linear_channel(c : Double) -> Double {
  let v = clamp01(c)
  if v <= 0.04045 {
    v * 0.0773993808
  } else {
    @math.pow(v * 0.9478672986 + 0.0521327014, 2.4)
  }
}

///|
/// Quantizes a normalized `[0, 1]` channel to exact `0..255` unorm8.
pub fn quantize_unorm8(c : Double) -> Int32 {
  let scaled = clamp01(c) * 255.0 + 0.5
  let q = scaled.to_int()
  if q < 0 {
    0
  } else if q > 255 {
    255
  } else {
    q
  }
}

///|
/// Pinned Three.js `linearToneMapping` (`ToneMappingFunctions.js:15-19`).
pub fn tonemap_linear(c : LinearRgba, exposure : Double) -> LinearRgba {
  {
    r: clamp01(c.r * exposure),
    g: clamp01(c.g * exposure),
    b: clamp01(c.b * exposure),
    a: c.a,
  }
}

///|
/// Pinned Three.js `reinhardToneMapping` (`ToneMappingFunctions.js:32-38`).
pub fn tonemap_reinhard(c : LinearRgba, exposure : Double) -> LinearRgba {
  let r = max_d(0.0, c.r * exposure)
  let g = max_d(0.0, c.g * exposure)
  let b = max_d(0.0, c.b * exposure)
  {
    r: clamp01(r / (1.0 + r)),
    g: clamp01(g / (1.0 + g)),
    b: clamp01(b / (1.0 + b)),
    a: c.a,
  }
}

///|
/// Pinned Three.js `cineonToneMapping` (`ToneMappingFunctions.js:51-62`).
pub fn tonemap_cineon(c : LinearRgba, exposure : Double) -> LinearRgba {
  let ch = fn(v : Double) -> Double {
    let x = max_d(0.0, v * exposure - 0.004)
    let a = x * (6.2 * x + 0.5)
    let b = x * (6.2 * x + 1.7) + 0.06
    clamp01(@math.pow(max_d(0.0, a / b), 2.2))
  }
  { r: ch(c.r), g: ch(c.g), b: ch(c.b), a: c.a, }
}

///|
fn rrt_and_odt_fit(v : Double) -> Double {
  let a = v * (v + 0.0245786) - 0.000090537
  let b = v * (0.983729 * v + 0.4329510) + 0.238081
  a / b
}

///|
/// Pinned Three.js `acesFilmicToneMapping` (`ToneMappingFunctions.js:86-114`,
/// `tonemapping_pars_fragment.glsl.js:46-74`).
pub fn tonemap_aces_filmic(c : LinearRgba, exposure : Double) -> LinearRgba {
  let scale = exposure / 0.6
  let r0 = c.r * scale
  let g0 = c.g * scale
  let b0 = c.b * scale
  // ACESInputMat * color
  let r1 = 0.59719 * r0 + 0.35458 * g0 + 0.04823 * b0
  let g1 = 0.07600 * r0 + 0.90834 * g0 + 0.01566 * b0
  let b1 = 0.02840 * r0 + 0.13383 * g0 + 0.83777 * b0
  // RRTAndODTFit
  let r2 = rrt_and_odt_fit(r1)
  let g2 = rrt_and_odt_fit(g1)
  let b2 = rrt_and_odt_fit(b1)
  // ACESOutputMat * color
  let r3 = 1.60475 * r2 - 0.53108 * g2 - 0.07367 * b2
  let g3 = -0.10208 * r2 + 1.10813 * g2 - 0.00605 * b2
  let b3 = -0.00327 * r2 - 0.07276 * g2 + 1.07602 * b2
  { r: clamp01(r3), g: clamp01(g3), b: clamp01(b3), a: c.a, }
}

///|
fn agx_default_contrast_approx(x : Double) -> Double {
  let x2 = x * x
  let x4 = x2 * x2
  15.5 * (x4 * x2) -
  40.14 * (x4 * x) +
  31.96 * x4 -
  6.868 * (x2 * x) +
  0.4298 * x2 +
  0.1191 * x -
  0.00232
}

///|
/// Pinned Three.js `agxToneMapping` (`ToneMappingFunctions.js:138-160`,
/// `tonemapping_pars_fragment.glsl.js:113-166`).
pub fn tonemap_agx(c : LinearRgba, exposure : Double) -> LinearRgba {
  let r0 = c.r * exposure
  let g0 = c.g * exposure
  let b0 = c.b * exposure
  // LINEAR_SRGB_TO_LINEAR_REC2020 * color
  let r1 = 0.6274 * r0 + 0.3293 * g0 + 0.0433 * b0
  let g1 = 0.0691 * r0 + 0.9195 * g0 + 0.0113 * b0
  let b1 = 0.0164 * r0 + 0.0880 * g0 + 0.8956 * b0
  // AgXInsetMatrix * color
  let r2 = 0.856627153315983 * r1 +
    0.0951212405381588 * g1 +
    0.0482516061458583 * b1
  let g2 = 0.137318972929847 * r1 +
    0.761241990602591 * g1 +
    0.101439036467562 * b1
  let b2 = 0.11189821299995 * r1 +
    0.0767994186031903 * g1 +
    0.811302368396859 * b1
  // Log2 encoding
  let min_ev = -12.47393
  let max_ev = 4.026069
  let ev_span = max_ev - min_ev
  let l_r = clamp01((@math.log2(max_d(r2, 1.0e-10)) - min_ev) / ev_span)
  let l_g = clamp01((@math.log2(max_d(g2, 1.0e-10)) - min_ev) / ev_span)
  let l_b = clamp01((@math.log2(max_d(b2, 1.0e-10)) - min_ev) / ev_span)
  // Sigmoid
  let s_r = agx_default_contrast_approx(l_r)
  let s_g = agx_default_contrast_approx(l_g)
  let s_b = agx_default_contrast_approx(l_b)
  // AgXOutsetMatrix * color
  let o_r = 1.1271005818144368 * s_r -
    0.11060664309660323 * s_g -
    0.016493938717834573 * s_b
  let o_g = -0.1413297634984383 * s_r +
    1.157823702216272 * s_g -
    0.016493938717834257 * s_b
  let o_b = -0.14132976349843826 * s_r -
    0.11060664309660294 * s_g +
    1.2519364065950405 * s_b
  // Linearize (pow 2.2)
  let p_r = @math.pow(max_d(0.0, o_r), 2.2)
  let p_g = @math.pow(max_d(0.0, o_g), 2.2)
  let p_b = @math.pow(max_d(0.0, o_b), 2.2)
  // LINEAR_REC2020_TO_LINEAR_SRGB * color
  let out_r = 1.6605 * p_r - 0.5876 * p_g - 0.0728 * p_b
  let out_g = -0.1246 * p_r + 1.1329 * p_g - 0.0083 * p_b
  let out_b = -0.0182 * p_r - 0.1006 * p_g + 1.1187 * p_b
  { r: clamp01(out_r), g: clamp01(out_g), b: clamp01(out_b), a: c.a, }
}

///|
/// Pinned Three.js `neutralToneMapping` (Khronos PBR Neutral,
/// `ToneMappingFunctions.js:173-200`, `tonemapping_pars_fragment.glsl.js:170-197`).
pub fn tonemap_neutral(c : LinearRgba, exposure : Double) -> LinearRgba {
  let start_compression = 0.8 - 0.04
  let desaturation = 0.15
  let mut r = c.r * exposure
  let mut g = c.g * exposure
  let mut b = c.b * exposure
  let x = min_d(r, min_d(g, b))
  let offset = if x < 0.08 { x - 6.25 * x * x } else { 0.04 }
  r = r - offset
  g = g - offset
  b = b - offset
  let peak = max_d(r, max_d(g, b))
  if peak < start_compression {
    return { r: clamp01(r), g: clamp01(g), b: clamp01(b), a: c.a, }
  }
  let d = 1.0 - start_compression
  let new_peak = 1.0 - d * d / (peak + d - start_compression)
  let ratio = new_peak / peak
  r = r * ratio
  g = g * ratio
  b = b * ratio
  let desat_t = 1.0 - 1.0 / (desaturation * (peak - new_peak) + 1.0)
  {
    r: clamp01(mix_d(r, new_peak, desat_t)),
    g: clamp01(mix_d(g, new_peak, desat_t)),
    b: clamp01(mix_d(b, new_peak, desat_t)),
    a: c.a,
  }
}

///|
/// Applies the configured pinned tone mapping profile to one scene-linear pixel,
/// validating single exposure application (`SWB5-065`).
pub fn apply_tone_mapping(
  color : LinearRgba,
  profile : ToneMapProfile,
) -> Result[LinearRgba, PostGraphError] {
  match validate_tonemap_config(profile) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let out = match profile.operator {
    AgX => tonemap_agx(color, profile.exposure)
    ACESFilmic => tonemap_aces_filmic(color, profile.exposure)
    Neutral => tonemap_neutral(color, profile.exposure)
    Reinhard => tonemap_reinhard(color, profile.exposure)
    Cineon => tonemap_cineon(color, profile.exposure)
    Linear => tonemap_linear(color, profile.exposure)
  }
  Ok(out)
}

///|
/// Applies the pinned tone mapping operator to an entire single-sample image,
/// producing `DisplayLinearSrgb` output (`SWB5-065`).
pub fn apply_tone_mapping_image(
  img : HdrImage,
  profile : ToneMapProfile,
) -> Result[HdrImage, PostGraphError] {
  if img.sample_count != 1 {
    return Err(UnresolvedMsaaPostRead(pass_id="tone_mapping", handle_id=-1))
  }
  match validate_tonemap_config(profile) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let out_pixels : Array[LinearRgba] = []
  for px in img.pixels {
    let mapped = match profile.operator {
      AgX => tonemap_agx(px, profile.exposure)
      ACESFilmic => tonemap_aces_filmic(px, profile.exposure)
      Neutral => tonemap_neutral(px, profile.exposure)
      Reinhard => tonemap_reinhard(px, profile.exposure)
      Cineon => tonemap_cineon(px, profile.exposure)
      Linear => tonemap_linear(px, profile.exposure)
    }
    out_pixels.push(mapped)
  }
  Ok({
    width: img.width,
    height: img.height,
    domain: DisplayLinearSrgb,
    sample_count: 1,
    pixels: out_pixels,
  })
}

///|
/// Extracts highlights above `threshold_linear` strictly in scene-linear HDR
/// (`SWB5-064`, matching Three.js `BloomNode.js:12-19`). Rejects non-linear or
/// already tone-mapped buffers.
pub fn bloom_extract_bright_linear(
  img : HdrImage,
  threshold_linear : Double,
  smooth_width~ : Double = 0.01,
) -> Result[HdrImage, PostGraphError] {
  if img.sample_count != 1 {
    return Err(UnresolvedMsaaPostRead(pass_id="bloom_bright", handle_id=-1))
  }
  if img.domain != SceneLinearHdr {
    return Err(
      BloomAfterToneMapHazard(
        pass_id="bloom_bright",
        reason="bloom bright-pass requires SceneLinearHdr input before tone mapping",
      ),
    )
  }
  if !is_finite_double(threshold_linear) || threshold_linear < 0.0 {
    return Err(
      BloomPyramidHazard(
        pass_id="bloom_bright",
        reason="bloom threshold_linear must be finite and >= 0",
      ),
    )
  }
  let out : Array[LinearRgba] = []
  for px in img.pixels {
    let lum = linear_rec709_luminance(px)
    let w = smoothstep_d(threshold_linear, threshold_linear + smooth_width, lum)
    out.push({ r: px.r * w, g: px.g * w, b: px.b * w, a: px.a, })
  }
  Ok({
    width: img.width,
    height: img.height,
    domain: SceneLinearHdr,
    sample_count: 1,
    pixels: out,
  })
}

///|
/// Box-filtered 2x downsample preserving scene-linear HDR energy (`SWB5-064`).
pub fn bloom_downsample_2x(img : HdrImage) -> HdrImage {
  let dw = if img.width / 2 < 1 { 1 } else { img.width / 2 }
  let dh = if img.height / 2 < 1 { 1 } else { img.height / 2 }
  let out : Array[LinearRgba] = []
  for y = 0; y < dh; y = y + 1 {
    let sy0 = clamp_idx(y * 2, img.height)
    let sy1 = clamp_idx(y * 2 + 1, img.height)
    for x = 0; x < dw; x = x + 1 {
      let sx0 = clamp_idx(x * 2, img.width)
      let sx1 = clamp_idx(x * 2 + 1, img.width)
      let p00 = img.pixels[sy0 * img.width + sx0]
      let p10 = img.pixels[sy0 * img.width + sx1]
      let p01 = img.pixels[sy1 * img.width + sx0]
      let p11 = img.pixels[sy1 * img.width + sx1]
      out.push({
        r: 0.25 * (p00.r + p10.r + p01.r + p11.r),
        g: 0.25 * (p00.g + p10.g + p01.g + p11.g),
        b: 0.25 * (p00.b + p10.b + p01.b + p11.b),
        a: 0.25 * (p00.a + p10.a + p01.a + p11.a),
      })
    }
  }
  { width: dw, height: dh, domain: img.domain, sample_count: 1, pixels: out, }
}

///|
/// Symmetric 9-tap separable Gaussian blur kernel (pinned normalized weights)
/// along horizontal (`horizontal = true`) or vertical (`horizontal = false`) axis.
pub fn bloom_separable_blur(img : HdrImage, horizontal : Bool) -> HdrImage {
  let weights : Array[Double] = [
    0.2270270270, 0.1945945946, 0.1216216216, 0.0540540541, 0.0162162162,
  ]
  let out : Array[LinearRgba] = []
  for y = 0; y < img.height; y = y + 1 {
    for x = 0; x < img.width; x = x + 1 {
      let c = img.pixels[y * img.width + x]
      let mut r = c.r * weights[0]
      let mut g = c.g * weights[0]
      let mut b = c.b * weights[0]
      for k = 1; k < 5; k = k + 1 {
        let wk = weights[k]
        let (x_pos, y_pos, x_neg, y_neg) = if horizontal {
          (clamp_idx(x + k, img.width), y, clamp_idx(x - k, img.width), y)
        } else {
          (x, clamp_idx(y + k, img.height), x, clamp_idx(y - k, img.height))
        }
        let pp = img.pixels[y_pos * img.width + x_pos]
        let pn = img.pixels[y_neg * img.width + x_neg]
        r = r + (pp.r + pn.r) * wk
        g = g + (pp.g + pn.g) * wk
        b = b + (pp.b + pn.b) * wk
      }
      out.push({ r, g, b, a: c.a, })
    }
  }
  {
    width: img.width,
    height: img.height,
    domain: img.domain,
    sample_count: 1,
    pixels: out,
  }
}

///|
/// Bilinear upsample from a coarser bloom mip to `(target_w, target_h)`.
pub fn bloom_upsample_2x(
  coarse : HdrImage,
  target_w : Int32,
  target_h : Int32,
) -> HdrImage {
  let out : Array[LinearRgba] = []
  let tw = max_d(1.0, target_w.to_double())
  let th = max_d(1.0, target_h.to_double())
  let cw = coarse.width.to_double()
  let ch = coarse.height.to_double()
  for y = 0; y < target_h; y = y + 1 {
    let fy = (y.to_double() + 0.5) * ch / th - 0.5
    let y0 = clamp_idx(fy.floor().to_int(), coarse.height)
    let y1 = clamp_idx(y0 + 1, coarse.height)
    let wy = clamp01(fy - y0.to_double())
    for x = 0; x < target_w; x = x + 1 {
      let fx = (x.to_double() + 0.5) * cw / tw - 0.5
      let x0 = clamp_idx(fx.floor().to_int(), coarse.width)
      let x1 = clamp_idx(x0 + 1, coarse.width)
      let wx = clamp01(fx - x0.to_double())
      let p00 = coarse.pixels[y0 * coarse.width + x0]
      let p10 = coarse.pixels[y0 * coarse.width + x1]
      let p01 = coarse.pixels[y1 * coarse.width + x0]
      let p11 = coarse.pixels[y1 * coarse.width + x1]
      let r = mix_d(mix_d(p00.r, p10.r, wx), mix_d(p01.r, p11.r, wx), wy)
      let g = mix_d(mix_d(p00.g, p10.g, wx), mix_d(p01.g, p11.g, wx), wy)
      let b = mix_d(mix_d(p00.b, p10.b, wx), mix_d(p01.b, p11.b, wx), wy)
      let a = mix_d(mix_d(p00.a, p10.a, wx), mix_d(p01.a, p11.a, wx), wy)
      out.push({ r, g, b, a, })
    }
  }
  {
    width: target_w,
    height: target_h,
    domain: coarse.domain,
    sample_count: 1,
    pixels: out,
  }
}

///|
/// Runs the complete scene-linear HDR separable bloom downsample/upsample pyramid
/// and transparent-aware additive composition (`SWB5-064`).
pub fn run_linear_hdr_bloom(
  scene_hdr : HdrImage,
  profile : BloomProfile,
) -> Result[BloomPyramidResult, PostGraphError] {
  match validate_bloom_config(profile) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  if !profile.enabled {
    return Ok({
      bright_pass: scene_hdr,
      downsample_mips: [],
      upsample_mips: [],
      composite_hdr: scene_hdr,
    })
  }
  let bright = match
    bloom_extract_bright_linear(scene_hdr, profile.threshold_linear) {
    Ok(b) => b
    Err(e) => return Err(e)
  }
  let down_mips : Array[HdrImage] = []
  let mut cur = bright
  for _lvl = 0; _lvl < profile.mip_levels; _lvl = _lvl + 1 {
    let ds = bloom_downsample_2x(cur)
    let blur_h = bloom_separable_blur(ds, true)
    let blur_hv = bloom_separable_blur(blur_h, false)
    down_mips.push(blur_hv)
    cur = blur_hv
  }
  let up_mips : Array[HdrImage] = []
  let mut acc = down_mips[profile.mip_levels - 1]
  up_mips.push(acc)
  for step = profile.mip_levels - 2; step >= 0; step = step - 1 {
    let target = down_mips[step]
    let up = bloom_upsample_2x(acc, target.width, target.height)
    let merged : Array[LinearRgba] = []
    for i = 0; i < target.pixels.length(); i = i + 1 {
      let a = target.pixels[i]
      let b = up.pixels[i]
      merged.push({
        r: 0.5 * (a.r + b.r),
        g: 0.5 * (a.g + b.g),
        b: 0.5 * (a.b + b.b),
        a: a.a,
      })
    }
    acc = {
      width: target.width,
      height: target.height,
      domain: SceneLinearHdr,
      sample_count: 1,
      pixels: merged,
    }
    up_mips.push(acc)
  }
  let full_bloom = bloom_upsample_2x(acc, scene_hdr.width, scene_hdr.height)
  let comp : Array[LinearRgba] = []
  for i = 0; i < scene_hdr.pixels.length(); i = i + 1 {
    let s = scene_hdr.pixels[i]
    let b = full_bloom.pixels[i]
    comp.push({
      r: s.r + b.r * profile.intensity,
      g: s.g + b.g * profile.intensity,
      b: s.b + b.b * profile.intensity,
      a: s.a,
    })
  }
  Ok({
    bright_pass: bright,
    downsample_mips: down_mips,
    upsample_mips: up_mips,
    composite_hdr: {
      width: scene_hdr.width,
      height: scene_hdr.height,
      domain: SceneLinearHdr,
      sample_count: 1,
      pixels: comp,
    },
  })
}

///|
/// Negative-control mutant (`SWB5-064`): runs horizontal blur twice instead of
/// horizontal-then-vertical so an isolated highlight breaks axial symmetry.
pub fn bloom_swapped_separable_mutant(
  scene_hdr : HdrImage,
  profile : BloomProfile,
) -> Result[BloomPyramidResult, PostGraphError] {
  let bright = match
    bloom_extract_bright_linear(scene_hdr, profile.threshold_linear) {
    Ok(b) => b
    Err(e) => return Err(e)
  }
  let down_mips : Array[HdrImage] = []
  let mut cur = bright
  for _lvl = 0; _lvl < profile.mip_levels; _lvl = _lvl + 1 {
    let ds = bloom_downsample_2x(cur)
    // Fault: two horizontal passes, zero vertical blur!
    let blur_h1 = bloom_separable_blur(ds, true)
    let blur_h2 = bloom_separable_blur(blur_h1, true)
    down_mips.push(blur_h2)
    cur = blur_h2
  }
  let full_bloom = bloom_upsample_2x(
    down_mips[0],
    scene_hdr.width,
    scene_hdr.height,
  )
  let comp : Array[LinearRgba] = []
  for i = 0; i < scene_hdr.pixels.length(); i = i + 1 {
    let s = scene_hdr.pixels[i]
    let b = full_bloom.pixels[i]
    comp.push({
      r: s.r + b.r * profile.intensity,
      g: s.g + b.g * profile.intensity,
      b: s.b + b.b * profile.intensity,
      a: s.a,
    })
  }
  Ok({
    bright_pass: bright,
    downsample_mips: down_mips,
    upsample_mips: [down_mips[0]],
    composite_hdr: {
      width: scene_hdr.width,
      height: scene_hdr.height,
      domain: SceneLinearHdr,
      sample_count: 1,
      pixels: comp,
    },
  })
}

///|
/// Negative-control mutant (`SWB5-064`): evaluates bloom threshold AFTER tone
/// mapping and sRGB encoding instead of in scene-linear HDR.
pub fn bloom_post_tonemap_srgb_mutant(
  scene_hdr : HdrImage,
  tm : ToneMapProfile,
  profile : BloomProfile,
) -> Result[HdrImage, PostGraphError] {
  let mapped = match apply_tone_mapping_image(scene_hdr, tm) {
    Ok(m) => m
    Err(e) => return Err(e)
  }
  // Convert to non-linear sRGB before extracting threshold (faulty domain).
  let srgb_pixels : Array[LinearRgba] = []
  for px in mapped.pixels {
    srgb_pixels.push({
      r: linear_to_srgb_channel(px.r),
      g: linear_to_srgb_channel(px.g),
      b: linear_to_srgb_channel(px.b),
      a: px.a,
    })
  }
  let fake_hdr : HdrImage = {
    width: mapped.width,
    height: mapped.height,
    domain: SceneLinearHdr,
    sample_count: 1,
    pixels: srgb_pixels,
  }
  let res = match run_linear_hdr_bloom(fake_hdr, profile) {
    Ok(r) => r
    Err(e) => return Err(e)
  }
  Ok(res.composite_hdr)
}

///|
/// Resolves an array of `N` MSAA color sample images into a distinct single-sample
/// image (`SWB5-062`). At `N == 1`, copies into a distinct single-sample buffer.
pub fn resolve_msaa_color_samples(
  samples : Array[HdrImage],
) -> Result[HdrImage, PostGraphError] {
  if samples.length() == 0 {
    return Err(
      EarlyResolveHazard(
        pass_id="msaa_resolve",
        reason="cannot resolve empty sample array",
      ),
    )
  }
  let w = samples[0].width
  let h = samples[0].height
  let domain = samples[0].domain
  let n_px = w * h
  let inv_n = 1.0 / samples.length().to_double()
  let out : Array[LinearRgba] = []
  for i = 0; i < n_px; i = i + 1 {
    let mut r = 0.0
    let mut g = 0.0
    let mut b = 0.0
    let mut a = 0.0
    for s in samples {
      let px = s.pixels[i]
      r = r + px.r
      g = g + px.g
      b = b + px.b
      a = a + px.a
    }
    out.push({ r: r * inv_n, g: g * inv_n, b: b * inv_n, a: a * inv_n, })
  }
  Ok({ width: w, height: h, domain, sample_count: 1, pixels: out, })
}

///|
/// Computes single-sample SSAO occlusion from replayed single-sample depth and
/// view-normal buffers (`SWB5-062`, `SWB5-067`). Refuses multisampled inputs!
pub fn compute_ssao_single_sample(
  replay : SsaoReplayBuffer,
  radius~ : Double = 0.5,
  bias~ : Double = 0.02,
) -> Result[HdrImage, PostGraphError] {
  if replay.sample_count != 1 {
    return Err(
      MsaaDepthBlitRefused(
        pass_id="ssao_occlusion",
        handle_id=-1,
        reason="SSAO kernel requires single-sample replayed depth+normal (sample_count == 1)",
      ),
    )
  }
  let n_px = replay.width * replay.height
  if replay.depth.length() != n_px ||
    replay.normal_x.length() != n_px ||
    replay.normal_y.length() != n_px ||
    replay.normal_z.length() != n_px {
    return Err(
      InvalidSsaoSource(
        pass_id="ssao_occlusion",
        handle_id=-1,
        reason="SSAO replay depth/normal buffers do not match width*height",
      ),
    )
  }
  let offsets : Array[(Int32, Int32)] = [
    (-1, 0),
    (1, 0),
    (0, -1),
    (0, 1),
    (-1, -1),
    (1, -1),
    (-1, 1),
    (1, 1),
  ]
  let out : Array[LinearRgba] = []
  for y = 0; y < replay.height; y = y + 1 {
    for x = 0; x < replay.width; x = x + 1 {
      let idx = y * replay.width + x
      let d0 = replay.depth[idx]
      let mut occ = 0.0
      for pair in offsets {
        let (dx, dy) = pair
        let nx = clamp_idx(x + dx, replay.width)
        let ny = clamp_idx(y + dy, replay.height)
        let dn = replay.depth[ny * replay.width + nx]
        let diff = d0 - dn
        if diff > bias && diff < radius {
          let range_check = smoothstep_d(0.0, 1.0, radius / max_d(diff, 1.0e-5))
          occ = occ + range_check
        }
      }
      let ao = clamp01(1.0 - occ / offsets.length().to_double())
      out.push({ r: ao, g: ao, b: ao, a: 1.0, })
    }
  }
  Ok({
    width: replay.width,
    height: replay.height,
    domain: ScalarOcclusion,
    sample_count: 1,
    pixels: out,
  })
}

///|
/// Applies SSAO occlusion strictly to the opaque indirect lighting term while
/// leaving direct lighting unaffected (`design.md:112`).
pub fn apply_ssao_indirect_only(
  direct : HdrImage,
  indirect : HdrImage,
  ssao_occ : HdrImage?,
) -> HdrImage {
  let out : Array[LinearRgba] = []
  for i = 0; i < direct.pixels.length(); i = i + 1 {
    let d = direct.pixels[i]
    let ind = indirect.pixels[i]
    let ao = match ssao_occ {
      Some(occ_img) => clamp01(occ_img.pixels[i].r)
      None => 1.0
    }
    out.push({
      r: d.r + ind.r * ao,
      g: d.g + ind.g * ao,
      b: d.b + ind.b * ao,
      a: d.a,
    })
  }
  {
    width: direct.width,
    height: direct.height,
    domain: direct.domain,
    sample_count: direct.sample_count,
    pixels: out,
  }
}

///|
/// Composites transmissive (sampling resolved `opaque_snapshot`) and
/// alpha-blended foreground layers into the original MSAA sample buffers before
/// the final resolve (`SWB5-062`).
pub fn composite_foreground_over_msaa(
  opaque_msaa_samples : Array[HdrImage],
  opaque_snapshot : HdrImage,
  transmissive_mask : Array[Double],
  transmissive_ior_tint : LinearRgba,
  blend_overlay_msaa : Array[HdrImage],
) -> Result[Array[HdrImage], PostGraphError] {
  if opaque_snapshot.sample_count != 1 {
    return Err(
      EarlyResolveHazard(
        pass_id="foreground_transmissive_transparent",
        reason="transmissive foreground pass requires single-sample resolved opaque_snapshot",
      ),
    )
  }
  let out_samples : Array[HdrImage] = []
  for s_idx = 0; s_idx < opaque_msaa_samples.length(); s_idx = s_idx + 1 {
    let base = opaque_msaa_samples[s_idx]
    let overlay = if s_idx < blend_overlay_msaa.length() {
      Some(blend_overlay_msaa[s_idx])
    } else if blend_overlay_msaa.length() > 0 {
      Some(blend_overlay_msaa[0])
    } else {
      None
    }
    let pixels : Array[LinearRgba] = []
    for i = 0; i < base.pixels.length(); i = i + 1 {
      let mut cur = base.pixels[i]
      let t_mask = if i < transmissive_mask.length() {
        clamp01(transmissive_mask[i])
      } else {
        0.0
      }
      if t_mask > 0.0 {
        let snap = opaque_snapshot.pixels[i]
        let refr_r = snap.r * transmissive_ior_tint.r
        let refr_g = snap.g * transmissive_ior_tint.g
        let refr_b = snap.b * transmissive_ior_tint.b
        cur = {
          r: mix_d(cur.r, refr_r, t_mask),
          g: mix_d(cur.g, refr_g, t_mask),
          b: mix_d(cur.b, refr_b, t_mask),
          a: cur.a,
        }
      }
      match overlay {
        Some(ov_img) => {
          let ov = ov_img.pixels[i]
          let alpha = clamp01(ov.a)
          cur = {
            r: ov.r * alpha + cur.r * (1.0 - alpha),
            g: ov.g * alpha + cur.g * (1.0 - alpha),
            b: ov.b * alpha + cur.b * (1.0 - alpha),
            a: clamp01(alpha + cur.a * (1.0 - alpha)),
          }
        }
        None => ()
      }
      pixels.push(cur)
    }
    out_samples.push({
      width: base.width,
      height: base.height,
      domain: base.domain,
      sample_count: base.sample_count,
      pixels,
    })
  }
  Ok(out_samples)
}

///|
/// Applies optional SDR post anti-aliasing (`Fxaa` or `Smaa`) on a display-linear
/// SDR image (`SWB5-067`).
pub fn apply_sdr_aa(img : HdrImage, aa_method : SdrAaMethod) -> HdrImage {
  if aa_method == None {
    return img
  }
  let blend_cap = match aa_method {
    Fxaa => 0.75
    Smaa => 0.50
    None => 0.0
  }
  let out : Array[LinearRgba] = []
  for y = 0; y < img.height; y = y + 1 {
    for x = 0; x < img.width; x = x + 1 {
      let c = img.pixels[y * img.width + x]
      let n = img.pixels[clamp_idx(y - 1, img.height) * img.width + x]
      let s = img.pixels[clamp_idx(y + 1, img.height) * img.width + x]
      let w = img.pixels[y * img.width + clamp_idx(x - 1, img.width)]
      let e = img.pixels[y * img.width + clamp_idx(x + 1, img.width)]
      let lc = linear_rec709_luminance(c)
      let ln = linear_rec709_luminance(n)
      let ls = linear_rec709_luminance(s)
      let lw = linear_rec709_luminance(w)
      let le = linear_rec709_luminance(e)
      let l_min = min_d(lc, min_d(min_d(ln, ls), min_d(lw, le)))
      let l_max = max_d(lc, max_d(max_d(ln, ls), max_d(lw, le)))
      let contrast = l_max - l_min
      if contrast < 0.0312 {
        out.push(c)
      } else {
        let avg_r = 0.25 * (n.r + s.r + w.r + e.r)
        let avg_g = 0.25 * (n.g + s.g + w.g + e.g)
        let avg_b = 0.25 * (n.b + s.b + w.b + e.b)
        let f = clamp01(contrast * blend_cap)
        out.push({
          r: mix_d(c.r, avg_r, f),
          g: mix_d(c.g, avg_g, f),
          b: mix_d(c.b, avg_b, f),
          a: c.a,
        })
      }
    }
  }
  {
    width: img.width,
    height: img.height,
    domain: img.domain,
    sample_count: 1,
    pixels: out,
  }
}

///|
/// Encodes a `DisplayLinearSrgb` image into final presentation output with sRGB
/// applied EXACTLY ONCE (`SWB5-066`), distinguishing pre-encoding linear values,
/// shader-written values, and presented unorm8 canvas readback.
pub fn encode_output_srgb_image(
  img : HdrImage,
  encoding : OutputEncodingProfile,
) -> Result[PresentedFrame, PostGraphError] {
  if img.sample_count != 1 {
    return Err(
      UnresolvedMsaaPostRead(pass_id="srgb_presentation", handle_id=-1),
    )
  }
  let hw_srgb = if encoding.target_format.is_srgb_encoded() { 1 } else { 0 }
  let sw_srgb = if encoding.shader_encodes_srgb { 1 } else { 0 }
  let total_encodes = hw_srgb + sw_srgb
  if total_encodes > 1 || encoding.srgb_encode_count > 1 {
    return Err(DoubleSrgbEncodingHazard(target_format=encoding.target_format))
  }
  if total_encodes == 0 || encoding.srgb_encode_count == 0 {
    return Err(MissingSrgbEncodingHazard(target_format=encoding.target_format))
  }
  let shader_pixels : Array[LinearRgba] = []
  let presented_u8 : Array[Int32] = []
  for px in img.pixels {
    let enc_r = linear_to_srgb_channel(px.r)
    let enc_g = linear_to_srgb_channel(px.g)
    let enc_b = linear_to_srgb_channel(px.b)
    if encoding.shader_encodes_srgb {
      shader_pixels.push({ r: enc_r, g: enc_g, b: enc_b, a: clamp01(px.a), })
    } else {
      // Hardware sRGB target receives display-linear values; swapchain applies sRGB once.
      shader_pixels.push({
        r: clamp01(px.r),
        g: clamp01(px.g),
        b: clamp01(px.b),
        a: clamp01(px.a),
      })
    }
    presented_u8.push(quantize_unorm8(enc_r))
    presented_u8.push(quantize_unorm8(enc_g))
    presented_u8.push(quantize_unorm8(enc_b))
    presented_u8.push(quantize_unorm8(px.a))
  }
  Ok({
    width: img.width,
    height: img.height,
    encoding,
    pre_encoding_linear: img,
    shader_written_rgb: {
      width: img.width,
      height: img.height,
      domain: if encoding.shader_encodes_srgb {
        DisplayEncodedSrgb
      } else {
        DisplayLinearSrgb
      },
      sample_count: 1,
      pixels: shader_pixels,
    },
    presented_srgb_u8: presented_u8,
  })
}

///|
/// Negative-control mutant (`SWB5-066`): applies forward sRGB transfer twice.
pub fn double_srgb_mutant_u8(img : HdrImage) -> Array[Int32] {
  let out : Array[Int32] = []
  for px in img.pixels {
    out.push(
      quantize_unorm8(linear_to_srgb_channel(linear_to_srgb_channel(px.r))),
    )
    out.push(
      quantize_unorm8(linear_to_srgb_channel(linear_to_srgb_channel(px.g))),
    )
    out.push(
      quantize_unorm8(linear_to_srgb_channel(linear_to_srgb_channel(px.b))),
    )
    out.push(quantize_unorm8(px.a))
  }
  out
}

///|
/// Negative-control mutant (`SWB5-066`): omits sRGB transfer (quantizes linear).
pub fn missing_srgb_mutant_u8(img : HdrImage) -> Array[Int32] {
  let out : Array[Int32] = []
  for px in img.pixels {
    out.push(quantize_unorm8(px.r))
    out.push(quantize_unorm8(px.g))
    out.push(quantize_unorm8(px.b))
    out.push(quantize_unorm8(px.a))
  }
  out
}

///|
/// Executes one full production HDR post-processing frame through the active
/// `PostGraphController`, enforcing `@v5_proofs.generation_equal` and
/// `@v5_proofs.graph_admissible` before any pass executes (`WD-SF-008`).
pub fn PostGraphController::execute_frame(
  self : PostGraphController,
  plan : PostPlan,
  probe : BackendCapabilityProbe,
  inputs : PostFrameInputs,
) -> Result[PostFrameOutput, PostGraphError] {
  // 1. Proved graph admission gate (`@v5_proofs.graph_admissible` + `@v5_proofs.generation_equal`).
  match validate_post_plan(plan, probe) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  // 2. Proved target pool generation gate (`@v5_proofs.generation_equal`).
  match self.active_pool {
    Some(pool) =>
      match pool.validate_plan_handles(plan) {
        Err(e) => return Err(e)
        Ok(_) => ()
      }
    None =>
      return Err(
        IncompleteTargetSetRefused(
          reason="controller has no active target pool initialized for frame execution",
        ),
      )
  }
  let (unit15_opaque_role, unit15_foreground_role) = match
    resolve_unit15_roles(plan) {
    Ok(roles) => roles
    Err(e) => return Err(e)
  }

  // 3. Optional single-sample SSAO replay & occlusion (unit 15 in opaque pass only).
  let ssao_enabled = match
    find_optional_decision(plan.optional_decisions, Ssao) {
    Some(d) => d.state == Enabled
    None => false
  }
  let ssao_occlusion : HdrImage? = if ssao_enabled {
    match inputs.ssao_replay {
      Some(replay) =>
        match compute_ssao_single_sample(replay) {
          Ok(occ) => Some(occ)
          Err(e) => return Err(e)
        }
      None =>
        return Err(
          InvalidSsaoSource(
            pass_id="ssao_occlusion",
            handle_id=-1,
            reason="SSAO enabled in plan but single-sample SsaoReplayBuffer missing",
          ),
        )
    }
  } else {
    None
  }

  // 4. Opaque/masked MSAA pass (applies SSAO exclusively to indirect term).
  let opaque_msaa : Array[HdrImage] = []
  for s_idx = 0; s_idx < inputs.opaque_direct_msaa.length(); s_idx = s_idx + 1 {
    let direct = inputs.opaque_direct_msaa[s_idx]
    let indirect = inputs.opaque_indirect_msaa[s_idx]
    opaque_msaa.push(apply_ssao_indirect_only(direct, indirect, ssao_occlusion))
  }

  // 5. Stage-1 MSAA resolve: opaque color -> distinct single-sample opaque_snapshot.
  let opaque_snapshot = match resolve_msaa_color_samples(opaque_msaa) {
    Ok(snap) => snap
    Err(e) => return Err(e)
  }

  // 6. Foreground transmissive/blended pass in original MSAA samples (sampling opaque_snapshot).
  let foreground_msaa = match
    composite_foreground_over_msaa(
      opaque_msaa,
      opaque_snapshot,
      inputs.transmissive_mask,
      inputs.transmissive_ior_tint,
      inputs.blend_overlay_msaa,
    ) {
    Ok(fg) => fg
    Err(e) => return Err(e)
  }

  // 7. Stage-2 MSAA resolve: final color resolve strictly AFTER foreground.
  let final_resolved_hdr = match resolve_msaa_color_samples(foreground_msaa) {
    Ok(res) => res
    Err(e) => return Err(e)
  }

  // 8. Optional scene-linear HDR bloom strictly BEFORE tone mapping.
  let bloom_enabled = match
    find_optional_decision(plan.optional_decisions, LinearBloom) {
    Some(d) => d.state == Enabled
    None => false
  }
  let (bloom_result, post_hdr_input) : (BloomPyramidResult?, HdrImage) = if bloom_enabled {
    match run_linear_hdr_bloom(final_resolved_hdr, plan.bloom_profile) {
      Ok(br) => (Some(br), br.composite_hdr)
      Err(e) => return Err(e)
    }
  } else {
    (None, final_resolved_hdr)
  }

  // 9. Pinned tone mapping operator -> DisplayLinearSrgb.
  let tonemapped_sdr = match
    apply_tone_mapping_image(post_hdr_input, plan.tone_map_profile) {
    Ok(tm) => tm
    Err(e) => return Err(e)
  }

  // 10. Optional SDR anti-aliasing (FXAA / SMAA).
  let aa_method = match
    find_optional_decision(plan.optional_decisions, SdrAntiAliasing) {
    Some(d) =>
      if d.state == Enabled {
        if d.reason_code == "admitted_sdr_smaa" {
          Smaa
        } else {
          Fxaa
        }
      } else {
        None
      }
    None => None
  }
  let (sdr_aa_output, pre_present) : (HdrImage?, HdrImage) = if aa_method !=
    None {
    let aa_img = apply_sdr_aa(tonemapped_sdr, aa_method)
    (Some(aa_img), aa_img)
  } else {
    (None, tonemapped_sdr)
  }

  // 11. Single sRGB output presentation encoding.
  let presented = match
    encode_output_srgb_image(pre_present, plan.output_encoding) {
    Ok(pf) => pf
    Err(e) => return Err(e)
  }

  Ok({
    device_generation: plan.device_generation,
    target_generation: plan.target_generation,
    opaque_snapshot,
    ssao_occlusion,
    final_resolved_hdr,
    bloom_result,
    tonemapped_sdr,
    sdr_aa_output,
    presented,
    unit15_opaque_role,
    unit15_foreground_role,
  })
}
