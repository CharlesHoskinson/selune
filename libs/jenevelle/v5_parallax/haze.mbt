///|
/// Linear atmospheric perspective haze LUT builder, half-open vertical alpha
/// bounds detector, aligned/screen-row haze shader oracle, linear premultiplied
/// source-over compositor, and single sRGB display encoder (`SWBP-008`,
/// `SWBP-027`–`SWBP-037`).

///|
fn clamp01(x : Double) -> Double {
  if x <= 0.0 {
    0.0
  } else if x >= 1.0 {
    1.0
  } else {
    x
  }
}

///|
fn compute_sky_lut_digest(
  asset_id : String,
  rows : Array[@v5_postfx.LinearRgba],
) -> String {
  let buf = StringBuilder()
  buf.write_string("sky_lut/1|")
  buf.write_string(asset_id)
  buf.write_string("|")
  buf.write_string(rows.length().to_string())
  for row in rows {
    let rq = @v5_postfx.quantize_unorm8(clamp01(row.r))
    let gq = @v5_postfx.quantize_unorm8(clamp01(row.g))
    let bq = @v5_postfx.quantize_unorm8(clamp01(row.b))
    buf.write_string("|")
    buf.write_string(rq.to_string())
    buf.write_string(",")
    buf.write_string(gq.to_string())
    buf.write_string(",")
    buf.write_string(bq.to_string())
  }
  @v5_shader.sha256_string_hex(buf.to_string())
}

///|
/// `SWBP-027`: Builds an immutable 1px-wide linear RGB sky row-average lookup
/// texture from linear RGBA sky pixels.
pub fn build_sky_row_lut_linear(
  asset_id : String,
  width : Int,
  height : Int,
  pixels : Array[@v5_postfx.LinearRgba],
) -> Result[SkyRowLut, ParallaxError] {
  if width <= 0 || height <= 0 {
    return Err(
      EmptySkyImage(reason="sky width and height must be strictly positive"),
    )
  }
  if pixels.length() != width * height {
    return Err(
      EmptySkyImage(reason="sky pixel buffer length does not match width*height"),
    )
  }
  let rows : Array[@v5_postfx.LinearRgba] = []
  let inv_w = 1.0 / width.to_double()
  let mut y = 0
  while y < height {
    let mut sr = 0.0
    let mut sg = 0.0
    let mut sb = 0.0
    let mut x = 0
    while x < width {
      let px = pixels[y * width + x]
      if !is_finite_double(px.r) ||
        !is_finite_double(px.g) ||
        !is_finite_double(px.b) {
        return Err(NonFiniteInput(field="sky_pixel_rgb"))
      }
      sr += px.r
      sg += px.g
      sb += px.b
      x += 1
    }
    rows.push(@v5_postfx.LinearRgba::new(sr * inv_w, sg * inv_w, sb * inv_w, 1.0))
    y += 1
  }
  let lut_sha256 = compute_sky_lut_digest(asset_id, rows)
  Ok({ asset_id, height, rows, lut_sha256 })
}

///|
/// `SWBP-027`: Decodes sRGB u8 RGBA sky pixels via `@v5_postfx.srgb_to_linear_channel`
/// and averages each row in linear RGB into a 1px-wide immutable LUT.
pub fn build_sky_row_lut_from_srgb_u8(
  asset_id : String,
  width : Int,
  height : Int,
  rgba_u8 : Array[Int],
) -> Result[SkyRowLut, ParallaxError] {
  if width <= 0 || height <= 0 {
    return Err(
      EmptySkyImage(reason="sky width and height must be strictly positive"),
    )
  }
  if rgba_u8.length() != width * height * 4 {
    return Err(
      EmptySkyImage(reason="sky sRGB u8 buffer length must equal width*height*4"),
    )
  }
  let linear_pixels : Array[@v5_postfx.LinearRgba] = []
  let mut i = 0
  while i < rgba_u8.length() {
    let r = @v5_postfx.srgb_to_linear_channel(
      clamp01(rgba_u8[i].to_double() / 255.0),
    )
    let g = @v5_postfx.srgb_to_linear_channel(
      clamp01(rgba_u8[i + 1].to_double() / 255.0),
    )
    let b = @v5_postfx.srgb_to_linear_channel(
      clamp01(rgba_u8[i + 2].to_double() / 255.0),
    )
    let a = clamp01(rgba_u8[i + 3].to_double() / 255.0)
    linear_pixels.push(@v5_postfx.LinearRgba::new(r, g, b, a))
    i += 4
  }
  build_sky_row_lut_linear(asset_id, width, height, linear_pixels)
}

///|
/// `SWBP-027`: Nearest-filtered row-center lookup into the immutable sky LUT.
pub fn sample_sky_row_nearest(
  lut : SkyRowLut,
  sky_row : Int,
) -> @v5_postfx.LinearRgba {
  if lut.height <= 0 || lut.rows.length() == 0 {
    return @v5_postfx.LinearRgba::black()
  }
  let clamped = if sky_row < 0 {
    0
  } else if sky_row >= lut.height {
    lut.height - 1
  } else {
    sky_row
  }
  lut.rows[clamped]
}

///|
/// `SWBP-028`: Derives half-open vertical alpha coverage `[art_top, art_bottom)`
/// from positive-alpha rows. Returns `(false, 0, 0)` when every texel has zero
/// alpha so the planner skips haze and draw submission.
pub fn detect_vertical_alpha_bounds(
  width : Int,
  height : Int,
  alpha_u8 : Array[Int],
) -> Result[(Bool, Int, Int), ParallaxError] {
  if width <= 0 || height <= 0 {
    return Err(InvalidDimension(layer_id="", field="art_dims", value=0))
  }
  if alpha_u8.length() != width * height {
    return Err(
      InvalidDimension(layer_id="", field="alpha_len", value=alpha_u8.length()),
    )
  }
  let mut found = false
  let mut top = 0
  let mut bottom = 0
  let mut y = 0
  while y < height {
    let mut row_visible = false
    let mut x = 0
    while x < width {
      if alpha_u8[y * width + x] > 0 {
        row_visible = true
        break
      }
      x += 1
    }
    if row_visible {
      if !found {
        found = true
        top = y
      }
      bottom = y + 1
    }
    y += 1
  }
  if found {
    Ok((true, top, bottom))
  } else {
    Ok((false, 0, 0))
  }
}

///|
/// Validates authored finite haze parameters in `[0, 1]` and half-open bounds.
pub fn validate_layer_haze_config(
  layer_id : String,
  cfg : LayerHazeConfig,
) -> Result[Unit, ParallaxError] {
  if !is_finite_double(cfg.amount) {
    return Err(NonFiniteInput(field="haze.amount"))
  }
  if !is_finite_double(cfg.mist) {
    return Err(NonFiniteInput(field="haze.mist"))
  }
  if !is_finite_double(cfg.strength) {
    return Err(NonFiniteInput(field="haze.strength"))
  }
  if cfg.amount < 0.0 || cfg.amount > 1.0 {
    return Err(
      InvalidHazeParameter(
        layer_id~,
        field="amount",
        reason="amount must lie in [0, 1]",
      ),
    )
  }
  if cfg.mist < 0.0 || cfg.mist > 1.0 {
    return Err(
      InvalidHazeParameter(
        layer_id~,
        field="mist",
        reason="mist must lie in [0, 1]",
      ),
    )
  }
  if cfg.art_height <= 0 {
    return Err(
      InvalidDimension(layer_id~, field="art_height", value=cfg.art_height),
    )
  }
  let tex_h = if cfg.atlas_tex_height > 0 {
    cfg.atlas_tex_height
  } else {
    cfg.art_height
  }
  if cfg.atlas_offset_y < 0 || cfg.atlas_offset_y + cfg.art_height > tex_h {
    return Err(
      InvalidHazeParameter(
        layer_id~,
        field="atlas_offset_y",
        reason="atlas crop [atlas_offset_y, atlas_offset_y + art_height] must fit inside atlas_tex_height",
      ),
    )
  }
  if cfg.has_visible_art && cfg.mode != Disabled {
    if cfg.art_top < 0 ||
      cfg.art_bottom <= cfg.art_top ||
      cfg.art_bottom > cfg.art_height {
      return Err(
        InvalidHazeParameter(
          layer_id~,
          field="art_bounds",
          reason="half-open [art_top, art_bottom) must be nonempty inside [0, art_height]",
        ),
      )
    }
  }
  Ok(())
}

///|
/// `SWBP-029` / `SWBP-035`: Computes vertical gradient `y` and haze blend factor `k`:
/// `y = clamp((art_row + 0.5 - art_top) / (art_bottom - art_top), 0, 1)`
/// `k = clamp(strength, 0, 1) * clamp(amount + mist * y, 0, 1)`
pub fn compute_haze_weight(
  layer_id : String,
  art_row : Int,
  cfg : LayerHazeConfig,
) -> Result[Double, ParallaxError] {
  match validate_layer_haze_config(layer_id, cfg) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  if cfg.mode == Disabled || !cfg.has_visible_art {
    return Ok(0.0)
  }
  let span = (cfg.art_bottom - cfg.art_top).to_double()
  let y = clamp01((art_row.to_double() + 0.5 - cfg.art_top.to_double()) / span)
  let s = clamp01(cfg.strength)
  let base = clamp01(cfg.amount + cfg.mist * y)
  Ok(s * base)
}

///|
/// `SWBP-029`–`SWBP-036`: Evaluates linear atmospheric haze on one source pixel
/// with exact zero/unit endpoint paths, aligned or screen-row LUT selection,
/// gameplay bypass, and bit-exact alpha preservation.
pub fn apply_haze_pixel(
  layer_id : String,
  src : @v5_postfx.LinearRgba,
  src_alpha_u8 : Int,
  art_row : Int,
  screen_row : Int,
  sky_lut : SkyRowLut,
  cfg : LayerHazeConfig,
  bypass_haze : Bool,
) -> Result[(@v5_postfx.LinearRgba, Int), ParallaxError] {
  if bypass_haze || cfg.mode == Disabled || !cfg.has_visible_art {
    return Ok((src, src_alpha_u8))
  }
  let k = match compute_haze_weight(layer_id, art_row, cfg) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  // SWBP-033: Exact zero-haze bit-for-bit identity
  if k == 0.0 ||
    cfg.strength <= 0.0 ||
    (cfg.amount == 0.0 && cfg.mist == 0.0) {
    return Ok((src, src_alpha_u8))
  }
  let sky_row = match cfg.mode {
    AlignedArtRow => art_row
    ScreenRow => screen_row
    Disabled => art_row
  }
  let sky = sample_sky_row_nearest(sky_lut, sky_row)
  // SWBP-034: Exact full-haze sky identity with bit-exact source alpha
  if (cfg.strength >= 1.0 && cfg.amount >= 1.0) || k == 1.0 {
    return Ok(
      (@v5_postfx.LinearRgba::new(sky.r, sky.g, sky.b, src.a), src_alpha_u8),
    )
  }
  // SWBP-029 / SWBP-030 / SWBP-035: Linear RGB blend with bit-exact alpha
  let inv_k = 1.0 - k
  let r = src.r * inv_k + sky.r * k
  let g = src.g * inv_k + sky.g * k
  let b = src.b * inv_k + sky.b * k
  Ok((@v5_postfx.LinearRgba::new(r, g, b, src.a), src_alpha_u8))
}

///|
/// `SWBP-008`: Linear premultiplied source-over compositing from straight
/// foreground RGBA over premultiplied linear background RGBA.
/// `rgb_out = (fg.rgb * fg.a) + bg.rgb * (1 - fg.a)`
/// `a_out = fg.a + bg.a * (1 - fg.a)`
pub fn composite_linear_source_over_straight(
  bg_premul : @v5_postfx.LinearRgba,
  fg_straight : @v5_postfx.LinearRgba,
) -> @v5_postfx.LinearRgba {
  let a_fg = clamp01(fg_straight.a)
  if a_fg == 0.0 {
    return bg_premul
  }
  let inv_a = 1.0 - a_fg
  let r_out = fg_straight.r * a_fg + bg_premul.r * inv_a
  let g_out = fg_straight.g * a_fg + bg_premul.g * inv_a
  let b_out = fg_straight.b * a_fg + bg_premul.b * inv_a
  let a_out = a_fg + clamp01(bg_premul.a) * inv_a
  @v5_postfx.LinearRgba::new(r_out, g_out, b_out, a_out)
}

///|
/// `SWBP-037`: Encodes a linear working-space parallax frame to sRGB u8 RGBA
/// exactly once via `v5_postfx`, refusing missing or double sRGB encoding.
pub fn encode_linear_frame_srgb_once(
  pixels : Array[@v5_postfx.LinearRgba],
  encoding : @v5_postfx.OutputEncodingProfile,
) -> Result[Array[Int], ParallaxError] {
  if encoding.srgb_encode_count != 1 {
    return Err(
      ShaderAbiViolation(
        "srgb_encode_count must equal 1, got " +
        encoding.srgb_encode_count.to_string(),
      ),
    )
  }
  let out : Array[Int] = []
  for px in pixels {
    let sr = @v5_postfx.linear_to_srgb_channel(clamp01(px.r))
    let sg = @v5_postfx.linear_to_srgb_channel(clamp01(px.g))
    let sb = @v5_postfx.linear_to_srgb_channel(clamp01(px.b))
    let sa = clamp01(px.a)
    out.push(@v5_postfx.quantize_unorm8(sr).to_int())
    out.push(@v5_postfx.quantize_unorm8(sg).to_int())
    out.push(@v5_postfx.quantize_unorm8(sb).to_int())
    out.push(@v5_postfx.quantize_unorm8(sa).to_int())
  }
  Ok(out)
}
