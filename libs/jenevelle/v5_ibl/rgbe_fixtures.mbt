///|
/// Pure MoonBit Radiance RGBE (`.hdr`) strict decoder and deterministic
/// synthetic binary fixture builders for Jenevelle v5 (`SWB5-041`..`SWB5-048`).
///
/// Matches pinned `mrdoob/three.js@fd2bd09ef84abb6c80d825066d193812aed1e1e4`:
/// - `examples/jsm/loaders/HDRLoader.js` (RGBE decoding & linear float scale)
/// - `src/extras/DataUtils.js:147-156` (inclusive `[-65504, 65504]` half-float clamp)
/// while adding strict bounds, all 8 legal Radiance axis orientations, exact
/// truncation/malformed/nonfinite refusal, and exact clamp counting.

///|
/// Converts one Radiance RGBE 4-byte pixel into scene-linear FP32 RGB using exact
/// IEEE-754 binary64 power-of-two scaling `2^(e - 128) / 255.0`, matching Three.js
/// `HDRLoader.js:355-365` bit-for-bit across `js`, `native`, and `wasm-gc`.
pub fn rgbe_bytes_to_linear_rgb(
  r : Byte,
  g : Byte,
  b : Byte,
  e : Byte,
) -> (Float, Float, Float) {
  let e_int = e.to_int()
  if e_int == 0 && r == b'\x00' && g == b'\x00' && b == b'\x00' {
    let z = Float::from_double(0.0)
    return (z, z, z)
  }
  let pow2 = ((e_int + 895).to_uint64() << 52).reinterpret_as_double()
  let scale = pow2 / 255.0
  (
    Float::from_double(r.to_int().to_double() * scale),
    Float::from_double(g.to_int().to_double() * scale),
    Float::from_double(b.to_int().to_double() * scale),
  )
}

///|
fn trim_ascii(s : String) -> String {
  let n = s.length()
  let mut start = 0
  while start < n && (s[start] == ' ' || s[start] == '\t' || s[start] == '\r') {
    start = start + 1
  }
  let mut end = n
  while end > start &&
    (s[end - 1] == ' ' || s[end - 1] == '\t' || s[end - 1] == '\r') {
    end = end - 1
  }
  if start == 0 && end == n {
    return s
  }
  let buf = StringBuilder()
  for i = start; i < end; i = i + 1 {
    buf.write_char(s[i].unsafe_to_char())
  }
  buf.to_string()
}

///|
fn split_ascii_whitespace(s : String) -> Array[String] {
  let parts : Array[String] = []
  let n = s.length()
  let mut i = 0
  while i < n {
    while i < n && (s[i] == ' ' || s[i] == '\t' || s[i] == '\r') {
      i = i + 1
    }
    if i >= n {
      break
    }
    let buf = StringBuilder()
    while i < n && s[i] != ' ' && s[i] != '\t' && s[i] != '\r' {
      buf.write_char(s[i].unsafe_to_char())
      i = i + 1
    }
    parts.push(buf.to_string())
  }
  parts
}

///|
fn strip_key_value_prefix(line : String, key : String) -> String? {
  let trimmed = trim_ascii(line)
  let klen = key.length()
  if trimmed.length() <= klen {
    return None
  }
  for i = 0; i < klen; i = i + 1 {
    if trimmed[i] != key[i] {
      return None
    }
  }
  let mut pos = klen
  while pos < trimmed.length() && (trimmed[pos] == ' ' || trimmed[pos] == '\t') {
    pos = pos + 1
  }
  if pos >= trimmed.length() || trimmed[pos] != '=' {
    return None
  }
  pos = pos + 1
  let buf = StringBuilder()
  for i = pos; i < trimmed.length(); i = i + 1 {
    buf.write_char(trimmed[i].unsafe_to_char())
  }
  Some(trim_ascii(buf.to_string()))
}

///|
/// Strict base-10 positive integer parser with overflow guard.
fn parse_positive_int(s : String, max_val : Int) -> Int? {
  let n = s.length()
  if n == 0 {
    return None
  }
  let mut acc : Int64 = 0L
  let max64 = max_val.to_int64()
  for i = 0; i < n; i = i + 1 {
    let ch = s[i]
    if ch < '0' || ch > '9' {
      return None
    }
    let digit = (ch.to_int() - '0'.to_int()).to_int64()
    acc = acc * 10L + digit
    if acc > max64 {
      return None
    }
  }
  if acc <= 0L {
    return None
  }
  Some(acc.to_int())
}

///|
/// Strict pure-MoonBit parser for finite strictly positive ASCII decimals /
/// scientific notation (used for Radiance `EXPOSURE` and `GAMMA` headers).
/// Explicitly refuses `NaN`, `Infinity`, negative values, zero, overflow, and junk.
fn parse_strict_positive_finite_double(raw : String) -> Double? {
  let s = trim_ascii(raw)
  let n = s.length()
  if n == 0 {
    return None
  }
  let mut i = 0
  if s[0] == '+' {
    i = 1
    if i >= n {
      return None
    }
  } else if s[0] == '-' {
    return None
  }
  let mut mantissa = 0.0
  let mut int_digits = 0
  let mut frac_digits = 0
  while i < n && s[i] >= '0' && s[i] <= '9' {
    let d = (s[i].to_int() - '0'.to_int()).to_double()
    mantissa = mantissa * 10.0 + d
    int_digits = int_digits + 1
    i = i + 1
  }
  let mut frac_scale = 0.1
  if i < n && s[i] == '.' {
    i = i + 1
    while i < n && s[i] >= '0' && s[i] <= '9' {
      let d = (s[i].to_int() - '0'.to_int()).to_double()
      mantissa = mantissa + d * frac_scale
      frac_scale = frac_scale * 0.1
      frac_digits = frac_digits + 1
      i = i + 1
    }
  }
  if int_digits == 0 && frac_digits == 0 {
    return None
  }
  let mut exp_val = 0
  if i < n && (s[i] == 'e' || s[i] == 'E') {
    i = i + 1
    if i >= n {
      return None
    }
    let mut exp_neg = false
    if s[i] == '+' {
      i = i + 1
    } else if s[i] == '-' {
      exp_neg = true
      i = i + 1
    }
    let mut exp_digits = 0
    while i < n && s[i] >= '0' && s[i] <= '9' {
      let d = s[i].to_int() - '0'.to_int()
      if exp_val < 10000 {
        exp_val = exp_val * 10 + d
      }
      exp_digits = exp_digits + 1
      i = i + 1
    }
    if exp_digits == 0 {
      return None
    }
    if exp_neg {
      exp_val = -exp_val
    }
  }
  if i != n {
    return None
  }
  if mantissa.is_nan() || mantissa.is_inf() || mantissa <= 0.0 {
    return None
  }
  let mut val = mantissa
  if exp_val > 0 {
    if exp_val > 309 {
      return None
    }
    for _k = 0; _k < exp_val; _k = _k + 1 {
      val = val * 10.0
      if val.is_inf() {
        return None
      }
    }
  } else if exp_val < 0 {
    let steps = -exp_val
    if steps > 325 {
      return None
    }
    for _k = 0; _k < steps; _k = _k + 1 {
      val = val * 0.1
    }
  }
  if val.is_nan() || val.is_inf() || val <= 0.0 {
    return None
  }
  Some(val)
}

///|
/// Reads one LF-terminated ASCII header line while enforcing `max_header_bytes`.
fn read_header_line(
  raw : Bytes,
  start_pos : Int,
  max_header_bytes : Int,
) -> Result[(String, Int), V5IblError] {
  let limit = if raw.length() < max_header_bytes {
    raw.length()
  } else {
    max_header_bytes
  }
  if start_pos >= raw.length() {
    return Err(V5IblError::MalformedHeader("unexpected EOF while reading header"))
  }
  if start_pos >= max_header_bytes {
    return Err(
      V5IblError::MalformedHeader(
        "header exceeded max_header_bytes (\{max_header_bytes})",
      ),
    )
  }
  let mut pos = start_pos
  let buf = StringBuilder()
  while pos < limit {
    let b = raw[pos]
    if b == b'\n' {
      return Ok((buf.to_string(), pos + 1))
    }
    if b == b'\x00' {
      return Err(
        V5IblError::MalformedHeader("NUL byte encountered inside RGBE header"),
      )
    }
    if b != b'\r' {
      buf.write_char(b.to_int().unsafe_to_char())
    }
    pos = pos + 1
  }
  if limit < raw.length() {
    Err(
      V5IblError::MalformedHeader(
        "header line exceeded max_header_bytes (\{max_header_bytes})",
      ),
    )
  } else {
    Err(V5IblError::MalformedHeader("unterminated RGBE header line before EOF"))
  }
}

///|
fn is_axis_token(tok : String) -> Bool {
  tok == "-Y" || tok == "+Y" || tok == "-X" || tok == "+X" || tok == "-Z" || tok == "+Z"
}

///|
fn map_orientation_coords(
  orientation : RgbeOrientation,
  width : Int,
  height : Int,
  scanline : Int,
  col : Int,
) -> (Int, Int) {
  match orientation {
    MinusYPlusX => (col, scanline)
    MinusYMinusX => (width - 1 - col, scanline)
    PlusYPlusX => (col, height - 1 - scanline)
    PlusYMinusX => (width - 1 - col, height - 1 - scanline)
    PlusXMinusY => (scanline, col)
    PlusXPlusY => (scanline, height - 1 - col)
    MinusXMinusY => (width - 1 - scanline, col)
    MinusXPlusY => (width - 1 - scanline, height - 1 - col)
  }
}

///|
fn hash_linear_rgba_le(linear_rgba : Array[Float]) -> String {
  let n = linear_rgba.length()
  let out = FixedArray::make(n * 4, b'\x00')
  for i = 0; i < n; i = i + 1 {
    let bits = linear_rgba[i].reinterpret_as_uint()
    let off = i * 4
    out[off] = (bits & 0xFFU).to_byte()
    out[off + 1] = ((bits >> 8) & 0xFFU).to_byte()
    out[off + 2] = ((bits >> 16) & 0xFFU).to_byte()
    out[off + 3] = ((bits >> 24) & 0xFFU).to_byte()
  }
  compute_sha256_bytes(Bytes::from_array(out))
}

///|
/// Decodes a Radiance RGBE (`.hdr`) binary payload into a retained scene-linear
/// FP32 RGBA image plus a counted, `[-65504, 65504]`-clamped half-float upload
/// matching `three.js/src/extras/DataUtils.js:147-156` (`SWB5-041`).
pub fn decode_rgbe_environment(
  source_id : String,
  raw : Bytes,
  limits? : RgbeDecodeLimits = RgbeDecodeLimits::default(),
) -> Result[DecodedRgbeImage, V5IblError] {
  if source_id.is_empty() {
    return Err(V5IblError::MalformedHeader("source_id must not be empty"))
  }
  match limits.validate() {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  let raw_len = raw.length()
  if raw_len == 0 {
    return Err(V5IblError::EmptyInput)
  }
  if raw_len > limits.max_encoded_bytes {
    return Err(
      V5IblError::EncodedSizeExceeded(
        actual=raw_len,
        limit=limits.max_encoded_bytes,
      ),
    )
  }

  // 1. Parse initial magic line (`#?<program_type>`).
  let (first_line, next_pos) = match
    read_header_line(raw, 0, limits.max_header_bytes) {
    Ok(pair) => pair
    Err(e) => return Err(e)
  }
  if first_line.length() < 3 || first_line[0] != '#' || first_line[1] != '?' {
    return Err(
      V5IblError::MalformedHeader(
        "missing Radiance '#?' magic token on first header line",
      ),
    )
  }
  let prog_buf = StringBuilder()
  for i = 2; i < first_line.length(); i = i + 1 {
    let ch = first_line[i]
    if ch == ' ' || ch == '\t' {
      break
    }
    prog_buf.write_char(ch.unsafe_to_char())
  }
  let program_type = prog_buf.to_string()
  if program_type.is_empty() {
    return Err(V5IblError::MalformedHeader("empty program type after '#?'"))
  }

  // 2. Parse header directives until blank line + resolution line (or direct resolution line).
  let mut pos = next_pos
  let mut format_str = ""
  let mut has_format = false
  let mut exposure = 1.0
  let mut gamma = 1.0
  let mut saw_blank_line = false
  let mut resolved_orientation : RgbeOrientation? = None
  let mut width = 0
  let mut height = 0
  let mut num_scanlines = 0
  let mut scanline_width = 0

  let mut line_count = 0
  while true {
    line_count = line_count + 1
    if line_count > 1024 {
      return Err(V5IblError::MalformedHeader("too many RGBE header lines"))
    }
    let (line, p2) = match read_header_line(raw, pos, limits.max_header_bytes) {
      Ok(pair) => pair
      Err(e) => return Err(e)
    }
    pos = p2
    let trimmed = trim_ascii(line)
    if trimmed.is_empty() {
      saw_blank_line = true
      continue
    }
    if !saw_blank_line && trimmed[0] == '#' {
      continue
    }
    let parts = split_ascii_whitespace(trimmed)
    let looks_like_resolution = saw_blank_line ||
      (parts.length() == 4 && is_axis_token(parts[0]))
    if looks_like_resolution {
      if parts.length() != 4 {
        return Err(
          V5IblError::MalformedHeader(
            "expected 4-token Radiance resolution line, got '\{trimmed}'",
          ),
        )
      }
      let orient = match parse_rgbe_orientation(parts[0], parts[2]) {
        Ok(o) => o
        Err(e) => return Err(e)
      }
      let major_len = match parse_positive_int(parts[1], limits.max_dimension) {
        Some(v) => v
        None =>
          return Err(
            V5IblError::InvalidDimensions(
              width=0,
              height=0,
              reason="invalid or out-of-range major dimension '\{parts[1]}'",
            ),
          )
      }
      let minor_len = match parse_positive_int(parts[3], limits.max_dimension) {
        Some(v) => v
        None =>
          return Err(
            V5IblError::InvalidDimensions(
              width=0,
              height=0,
              reason="invalid or out-of-range minor dimension '\{parts[3]}'",
            ),
          )
      }
      resolved_orientation = Some(orient)
      num_scanlines = major_len
      scanline_width = minor_len
      if orient.is_column_major() {
        width = major_len
        height = minor_len
      } else {
        height = major_len
        width = minor_len
      }
      break
    }
    match strip_key_value_prefix(trimmed, "FORMAT") {
      Some(v) => {
        if v != "32-bit_rle_rgbe" {
          return Err(V5IblError::UnsupportedFormat(v))
        }
        format_str = v
        has_format = true
        continue
      }
      None => ()
    }
    match strip_key_value_prefix(trimmed, "EXPOSURE") {
      Some(v) =>
        match parse_strict_positive_finite_double(v) {
          Some(parsed) => {
            let next_exp = exposure * parsed
            if next_exp.is_nan() || next_exp.is_inf() || next_exp <= 0.0 {
              return Err(
                V5IblError::InvalidExposure(
                  "cumulative EXPOSURE overflowed or became non-finite: '\{v}'",
                ),
              )
            }
            exposure = next_exp
            continue
          }
          None =>
            return Err(
              V5IblError::InvalidExposure(
                "malformed, non-positive, or non-finite EXPOSURE value '\{v}'",
              ),
            )
        }
      None => ()
    }
    match strip_key_value_prefix(trimmed, "GAMMA") {
      Some(v) =>
        match parse_strict_positive_finite_double(v) {
          Some(parsed) => {
            gamma = parsed
            continue
          }
          None =>
            return Err(
              V5IblError::InvalidGamma(
                "malformed, non-positive, or non-finite GAMMA value '\{v}'",
              ),
            )
        }
      None => ()
    }
    // Other standard Radiance header metadata lines (e.g. SOFTWARE=..., VIEW=...) are allowed before the blank line.
  }

  if !has_format {
    return Err(V5IblError::MalformedHeader("missing required FORMAT=32-bit_rle_rgbe"))
  }
  let orientation = match resolved_orientation {
    Some(o) => o
    None =>
      return Err(V5IblError::MalformedHeader("missing Radiance resolution line"))
  }

  // 3. Enforce dimension and decoded byte product bounds BEFORE allocation.
  let pixels_i64 = match
    checked_mul_i64(width.to_int64(), height.to_int64(), "RGBE pixel product") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let linear_bytes_i64 = match
    checked_mul_i64(pixels_i64, 16L, "RGBE linear byte product") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  if linear_bytes_i64 > limits.max_decoded_linear_bytes {
    return Err(
      V5IblError::DecodedBytesBudgetExceeded(
        required_bytes=linear_bytes_i64,
        limit_bytes=limits.max_decoded_linear_bytes,
      ),
    )
  }
  let half_bytes_i64 = match
    checked_mul_i64(pixels_i64, 8L, "RGBE half-float byte product") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  if half_bytes_i64 > limits.max_half_float_bytes {
    return Err(
      V5IblError::DecodedBytesBudgetExceeded(
        required_bytes=half_bytes_i64,
        limit_bytes=limits.max_half_float_bytes,
      ),
    )
  }
  let rgbe_bytes_i64 = match
    checked_mul_i64(pixels_i64, 4L, "RGBE raw byte product") {
    Ok(v) => v
    Err(e) => return Err(e)
  }

  // 4. Decode scanlines (new-style RLE or uncompressed flat) into canonical top-left RGBA.
  let total_floats = (pixels_i64 * 4L).to_int()
  let linear_rgba : Array[Float] = Array::make(
    total_floats,
    Float::from_double(0.0),
  )
  let remaining = raw_len - pos
  let is_new_rle = scanline_width >= 8 &&
    scanline_width <= 0x7FFF &&
    remaining >= 4 &&
    raw[pos] == b'\x02' &&
    raw[pos + 1] == b'\x02' &&
    (raw[pos + 2].to_int() & 0x80) == 0

  let encoding_form : RgbeEncodingForm = if is_new_rle {
    let scanline_buf = FixedArray::make(scanline_width * 4, b'\x00')
    for s = 0; s < num_scanlines; s = s + 1 {
      if pos + 4 > raw_len {
        return Err(
          V5IblError::TruncatedScanline(
            scanline=s,
            expected_bytes=4,
            actual_bytes=raw_len - pos,
          ),
        )
      }
      let b0 = raw[pos]
      let b1 = raw[pos + 1]
      let b2 = raw[pos + 2].to_int()
      let b3 = raw[pos + 3].to_int()
      let declared_w = (b2 << 8) | b3
      if b0 != b'\x02' || b1 != b'\x02' || declared_w != scanline_width {
        return Err(
          V5IblError::MalformedScanline(
            scanline=s,
            reason="invalid RLE scanline header (expected width \{scanline_width}, got \{declared_w})",
          ),
        )
      }
      pos = pos + 4
      for ch = 0; ch < 4; ch = ch + 1 {
        let ch_base = ch * scanline_width
        let mut col = 0
        while col < scanline_width {
          if pos >= raw_len {
            return Err(
              V5IblError::TruncatedScanline(
                scanline=s,
                expected_bytes=scanline_width - col,
                actual_bytes=0,
              ),
            )
          }
          let code = raw[pos].to_int()
          pos = pos + 1
          if code > 128 {
            let run_len = code - 128
            if run_len == 0 || col + run_len > scanline_width {
              return Err(
                V5IblError::MalformedScanline(
                  scanline=s,
                  reason="RLE repeat run length \{run_len} overflows channel \{ch} at col \{col}",
                ),
              )
            }
            if pos >= raw_len {
              return Err(
                V5IblError::TruncatedScanline(
                  scanline=s,
                  expected_bytes=1,
                  actual_bytes=0,
                ),
              )
            }
            let val = raw[pos]
            pos = pos + 1
            for k = 0; k < run_len; k = k + 1 {
              scanline_buf[ch_base + col + k] = val
            }
            col = col + run_len
          } else {
            if code == 0 || col + code > scanline_width {
              return Err(
                V5IblError::MalformedScanline(
                  scanline=s,
                  reason="RLE literal run length \{code} invalid or overflows channel \{ch} at col \{col}",
                ),
              )
            }
            if pos + code > raw_len {
              return Err(
                V5IblError::TruncatedScanline(
                  scanline=s,
                  expected_bytes=code,
                  actual_bytes=raw_len - pos,
                ),
              )
            }
            for k = 0; k < code; k = k + 1 {
              scanline_buf[ch_base + col + k] = raw[pos + k]
            }
            pos = pos + code
            col = col + code
          }
        }
      }
      let one_f = Float::from_double(1.0)
      for col = 0; col < scanline_width; col = col + 1 {
        let r_b = scanline_buf[col]
        let g_b = scanline_buf[scanline_width + col]
        let b_b = scanline_buf[scanline_width * 2 + col]
        let e_b = scanline_buf[scanline_width * 3 + col]
        let (rf, gf, bf) = rgbe_bytes_to_linear_rgb(r_b, g_b, b_b, e_b)
        let (dx, dy) = map_orientation_coords(
          orientation,
          width,
          height,
          s,
          col,
        )
        let dst = (dy * width + dx) * 4
        linear_rgba[dst] = rf
        linear_rgba[dst + 1] = gf
        linear_rgba[dst + 2] = bf
        linear_rgba[dst + 3] = one_f
      }
    }
    if pos < raw_len {
      return Err(V5IblError::TrailingData(extra_bytes=raw_len - pos))
    }
    RgbeEncodingForm::RunLengthEncoded
  } else {
    let expected_rgbe = rgbe_bytes_i64.to_int()
    if remaining < expected_rgbe {
      return Err(
        V5IblError::TruncatedScanline(
          scanline=remaining / (scanline_width * 4),
          expected_bytes=expected_rgbe,
          actual_bytes=remaining,
        ),
      )
    }
    if remaining > expected_rgbe {
      return Err(
        V5IblError::TrailingData(extra_bytes=remaining - expected_rgbe),
      )
    }
    let one_f = Float::from_double(1.0)
    for s = 0; s < num_scanlines; s = s + 1 {
      for col = 0; col < scanline_width; col = col + 1 {
        let r_b = raw[pos]
        let g_b = raw[pos + 1]
        let b_b = raw[pos + 2]
        let e_b = raw[pos + 3]
        pos = pos + 4
        let (rf, gf, bf) = rgbe_bytes_to_linear_rgb(r_b, g_b, b_b, e_b)
        let (dx, dy) = map_orientation_coords(
          orientation,
          width,
          height,
          s,
          col,
        )
        let dst = (dy * width + dx) * 4
        linear_rgba[dst] = rf
        linear_rgba[dst + 1] = gf
        linear_rgba[dst + 2] = bf
        linear_rgba[dst + 3] = one_f
      }
    }
    RgbeEncodingForm::UncompressedFlat
  }

  // 5. Encode counted clamped half-float upload (`DataUtils.js:147-156`) and bind digests.
  let upload = match encode_linear_rgba_to_half_float(linear_rgba) {
    Ok(u) => u
    Err(e) => return Err(e)
  }
  let hdr_sha256 = compute_sha256_bytes(raw)
  let linear_sha256 = hash_linear_rgba_le(linear_rgba)
  let source : EnvironmentSource = {
    source_id,
    hdr_sha256,
    encoded_byte_length: raw_len,
    program_type,
    format: format_str,
    encoding_form,
    orientation,
    exposure,
    gamma,
    width,
    height,
    linear_byte_length: linear_bytes_i64,
    half_float_byte_length: half_bytes_i64,
    clamp_stats: upload.clamp_stats,
    linear_sha256,
    half_float_sha256: upload.upload_sha256,
  }
  Ok({ source, linear_rgba, upload })
}

// ============================================================================
// Deterministic Synthetic Binary `.hdr` Fixture Builders (`N04-A`)
// ============================================================================

///|
fn append_bytes(dst : Array[Byte], src : Bytes) -> Unit {
  for i = 0; i < src.length(); i = i + 1 {
    dst.push(src[i])
  }
}

///|
fn append_ascii(dst : Array[Byte], s : String) -> Unit {
  append_bytes(dst, @utf8.encode(s))
}

///|
fn push_rle_channel(dst : Array[Byte], ch : Array[Byte]) -> Unit {
  let n = ch.length()
  let mut i = 0
  while i < n {
    let v = ch[i]
    let mut run = 1
    while i + run < n && run < 127 && ch[i + run] == v {
      run = run + 1
    }
    if run >= 3 {
      dst.push((128 + run).to_byte())
      dst.push(v)
      i = i + run
    } else {
      let start = i
      let mut lit = 0
      while i < n && lit < 128 {
        let cur = ch[i]
        let mut ahead = 1
        while i + ahead < n && ahead < 3 && ch[i + ahead] == cur {
          ahead = ahead + 1
        }
        if ahead >= 3 && lit > 0 {
          break
        }
        i = i + 1
        lit = lit + 1
      }
      dst.push(lit.to_byte())
      for k = 0; k < lit; k = k + 1 {
        dst.push(ch[start + k])
      }
    }
  }
}

///|
fn push_rle_scanline(
  dst : Array[Byte],
  pixels : Array[(Byte, Byte, Byte, Byte)],
) -> Unit {
  let w = pixels.length()
  dst.push(b'\x02')
  dst.push(b'\x02')
  dst.push(((w >> 8) & 0xFF).to_byte())
  dst.push((w & 0xFF).to_byte())
  let ch_r : Array[Byte] = Array::make(w, b'\x00')
  let ch_g : Array[Byte] = Array::make(w, b'\x00')
  let ch_b : Array[Byte] = Array::make(w, b'\x00')
  let ch_e : Array[Byte] = Array::make(w, b'\x00')
  for i = 0; i < w; i = i + 1 {
    let (r, g, b, e) = pixels[i]
    ch_r[i] = r
    ch_g[i] = g
    ch_b[i] = b
    ch_e[i] = e
  }
  push_rle_channel(dst, ch_r)
  push_rle_channel(dst, ch_g)
  push_rle_channel(dst, ch_b)
  push_rle_channel(dst, ch_e)
}

///|
/// Positive fixture 1: small legacy uncompressed flat RGBE image (4x2, `-Y 2 +X 4`).
/// Width < 8 enforces flat uncompressed scanline representation (`SWB5-041`).
pub fn build_fixture_valid_uncompressed_legacy() -> Bytes {
  let out : Array[Byte] = []
  append_ascii(
    out,
    "#?RADIANCE\nFORMAT=32-bit_rle_rgbe\nEXPOSURE=1.0\nGAMMA=1.0\n\n-Y 2 +X 4\n",
  )
  let pixels : Array[(Int, Int, Int, Int)] = [
    (0, 0, 0, 0),
    (255, 0, 0, 128),
    (0, 255, 0, 129),
    (0, 0, 255, 130),
    (255, 255, 255, 127),
    (128, 64, 32, 132),
    (255, 128, 64, 135),
    (255, 255, 255, 128),
  ]
  for i = 0; i < pixels.length(); i = i + 1 {
    let (r, g, b, e) = pixels[i]
    out.push(r.to_byte())
    out.push(g.to_byte())
    out.push(b.to_byte())
    out.push(e.to_byte())
  }
  Bytes::from_array(out)
}

///|
/// Positive fixture 2: valid RLE RGBE image (8x4, `-Y 4 +X 8`, `EXPOSURE=1.25`)
/// exercising encoded repeat runs, literal runs, mixed runs, and a header line
/// exceeding 128 bytes.
pub fn build_fixture_valid_rle_standard() -> Bytes {
  let out : Array[Byte] = []
  append_ascii(
    out,
    "#?RADIANCE\n# Jenevelle v5 synthetic RLE reference fixture padded beyond 128 bytes for header line regression coverage 0123456789abcdef0123456789abcdef\nFORMAT=32-bit_rle_rgbe\nEXPOSURE=1.25\nGAMMA=1.0\n\n-Y 4 +X 8\n",
  )
  // Row 0: constant sky (RLE repeat runs).
  let row0 : Array[(Byte, Byte, Byte, Byte)] = Array::make(
    8,
    (b'\x80', b'\xC0', b'\xFF', b'\x80'),
  )
  // Row 1: horizontal gradient (RLE literal runs).
  let row1 : Array[(Byte, Byte, Byte, Byte)] = [
    ((32).to_byte(), (48).to_byte(), (64).to_byte(), (127).to_byte()),
    ((48).to_byte(), (64).to_byte(), (80).to_byte(), (127).to_byte()),
    ((64).to_byte(), (80).to_byte(), (96).to_byte(), (128).to_byte()),
    ((80).to_byte(), (96).to_byte(), (112).to_byte(), (128).to_byte()),
    ((96).to_byte(), (112).to_byte(), (128).to_byte(), (128).to_byte()),
    ((112).to_byte(), (128).to_byte(), (144).to_byte(), (129).to_byte()),
    ((128).to_byte(), (144).to_byte(), (160).to_byte(), (129).to_byte()),
    ((144).to_byte(), (160).to_byte(), (176).to_byte(), (130).to_byte()),
  ]
  // Row 2: mixed repeat (4) + literal (4).
  let row2 : Array[(Byte, Byte, Byte, Byte)] = [
    ((200).to_byte(), (150).to_byte(), (100).to_byte(), (128).to_byte()),
    ((200).to_byte(), (150).to_byte(), (100).to_byte(), (128).to_byte()),
    ((200).to_byte(), (150).to_byte(), (100).to_byte(), (128).to_byte()),
    ((200).to_byte(), (150).to_byte(), (100).to_byte(), (128).to_byte()),
    ((180).to_byte(), (120).to_byte(), (90).to_byte(), (129).to_byte()),
    ((160).to_byte(), (100).to_byte(), (80).to_byte(), (129).to_byte()),
    ((140).to_byte(), (80).to_byte(), (70).to_byte(), (130).to_byte()),
    ((120).to_byte(), (60).to_byte(), (60).to_byte(), (130).to_byte()),
  ]
  // Row 3: constant ground (RLE repeat runs).
  let row3 : Array[(Byte, Byte, Byte, Byte)] = Array::make(
    8,
    ((64).to_byte(), (48).to_byte(), (32).to_byte(), (127).to_byte()),
  )
  push_rle_scanline(out, row0)
  push_rle_scanline(out, row1)
  push_rle_scanline(out, row2)
  push_rle_scanline(out, row3)
  Bytes::from_array(out)
}

///|
/// Positive fixture 3: valid RLE RGBE image with alternate legal axis option
/// `+Y 2 -X 8` (bottom-to-top, right-to-left) verifying orientation preservation
/// and canonical top-left pixel remapping.
pub fn build_fixture_valid_rle_plus_y_minus_x() -> Bytes {
  let out : Array[Byte] = []
  append_ascii(
    out,
    "#?RADIANCE\nFORMAT=32-bit_rle_rgbe\nEXPOSURE=1.0\nGAMMA=1.0\n\n+Y 2 -X 8\n",
  )
  // Scanline 0 maps to bottom row (y = 1), right-to-left (x = 7..0).
  // col=0 -> (x=7, y=1) is bright red (1, 0, 0).
  let s0 : Array[(Byte, Byte, Byte, Byte)] = [
    ((255).to_byte(), (0).to_byte(), (0).to_byte(), (128).to_byte()),
    ((64).to_byte(), (64).to_byte(), (64).to_byte(), (128).to_byte()),
    ((64).to_byte(), (64).to_byte(), (64).to_byte(), (128).to_byte()),
    ((64).to_byte(), (64).to_byte(), (64).to_byte(), (128).to_byte()),
    ((64).to_byte(), (64).to_byte(), (64).to_byte(), (128).to_byte()),
    ((64).to_byte(), (64).to_byte(), (64).to_byte(), (128).to_byte()),
    ((64).to_byte(), (64).to_byte(), (64).to_byte(), (128).to_byte()),
    ((0).to_byte(), (255).to_byte(), (0).to_byte(), (128).to_byte()),
  ]
  // Scanline 1 maps to top row (y = 0), right-to-left (x = 7..0).
  // col=7 -> (x=0, y=0) is bright blue (0, 0, 2).
  let s1 : Array[(Byte, Byte, Byte, Byte)] = [
    ((255).to_byte(), (255).to_byte(), (0).to_byte(), (128).to_byte()),
    ((32).to_byte(), (32).to_byte(), (32).to_byte(), (128).to_byte()),
    ((32).to_byte(), (32).to_byte(), (32).to_byte(), (128).to_byte()),
    ((32).to_byte(), (32).to_byte(), (32).to_byte(), (128).to_byte()),
    ((32).to_byte(), (32).to_byte(), (32).to_byte(), (128).to_byte()),
    ((32).to_byte(), (32).to_byte(), (32).to_byte(), (128).to_byte()),
    ((32).to_byte(), (32).to_byte(), (32).to_byte(), (128).to_byte()),
    ((0).to_byte(), (0).to_byte(), (255).to_byte(), (129).to_byte()),
  ]
  push_rle_scanline(out, s0)
  push_rle_scanline(out, s1)
  Bytes::from_array(out)
}

///|
/// Positive fixture 4 (`SWB5-041` outdoor sun fixture): valid RLE RGBE (8x4, `-Y 4 +X 8`)
/// with EXACTLY ONE finite component strictly above `65504`:
/// - Pixel `(3, 1)` (component index `44` = `(1 * 8 + 3) * 4 + 0`): RGBE `(200, 100, 50, 145)`
///   -> R ≈ 102801.57 (`> 65504`, clamps to `65504` / `0x7BFF`), G ≈ 51400.785 (`<= 65504`),
///   B ≈ 25700.393 (`<= 65504`).
/// - Pixel `(4, 1)`: RGBE `(127, 127, 127, 145)` -> ≈ 65279.0 (`<= 65504`, NOT clamped).
pub fn build_fixture_outdoor_sun_single_clamp() -> Bytes {
  let out : Array[Byte] = []
  append_ascii(
    out,
    "#?RADIANCE\n# Jenevelle v5 outdoor sun clamp fixture (exact single finite component > 65504)\nFORMAT=32-bit_rle_rgbe\nEXPOSURE=1.0\nGAMMA=1.0\n\n-Y 4 +X 8\n",
  )
  let sky = ((128).to_byte(), (180).to_byte(), (240).to_byte(), (128).to_byte())
  let ground = ((48).to_byte(), (42).to_byte(), (36).to_byte(), (127).to_byte())
  let row0 : Array[(Byte, Byte, Byte, Byte)] = Array::make(8, sky)
  let row1 : Array[(Byte, Byte, Byte, Byte)] = [
    sky,
    sky,
    sky,
    ((200).to_byte(), (100).to_byte(), (50).to_byte(), (145).to_byte()),
    ((127).to_byte(), (127).to_byte(), (127).to_byte(), (145).to_byte()),
    sky,
    sky,
    sky,
  ]
  let row2 : Array[(Byte, Byte, Byte, Byte)] = Array::make(8, sky)
  let row3 : Array[(Byte, Byte, Byte, Byte)] = Array::make(8, ground)
  push_rle_scanline(out, row0)
  push_rle_scanline(out, row1)
  push_rle_scanline(out, row2)
  push_rle_scanline(out, row3)
  Bytes::from_array(out)
}

///|
/// Negative control 1: truncated RLE scanline (outdoor sun fixture missing final 10 bytes).
pub fn build_fixture_neg_truncated_rle_scanline() -> Bytes {
  let full = build_fixture_outdoor_sun_single_clamp()
  let keep = full.length() - 10
  let out = FixedArray::make(keep, b'\x00')
  for i = 0; i < keep; i = i + 1 {
    out[i] = full[i]
  }
  Bytes::from_array(out)
}

///|
/// Negative control 2: truncated uncompressed flat scanline (missing final 4 bytes).
pub fn build_fixture_neg_truncated_uncompressed() -> Bytes {
  let full = build_fixture_valid_uncompressed_legacy()
  let keep = full.length() - 4
  let out = FixedArray::make(keep, b'\x00')
  for i = 0; i < keep; i = i + 1 {
    out[i] = full[i]
  }
  Bytes::from_array(out)
}

///|
/// Negative control 3: malformed header magic token (missing `#?`).
pub fn build_fixture_neg_malformed_magic() -> Bytes {
  let out : Array[Byte] = []
  append_ascii(
    out,
    "NOT_RADIANCE\nFORMAT=32-bit_rle_rgbe\n\n-Y 2 +X 4\n",
  )
  for _i = 0; _i < 32; _i = _i + 1 {
    out.push(b'\x80')
  }
  Bytes::from_array(out)
}

///|
/// Negative control 4: illegal duplicate axis orientation (`-Y 2 +Y 4`).
pub fn build_fixture_neg_malformed_axis() -> Bytes {
  let out : Array[Byte] = []
  append_ascii(
    out,
    "#?RADIANCE\nFORMAT=32-bit_rle_rgbe\n\n-Y 2 +Y 4\n",
  )
  for _i = 0; _i < 32; _i = _i + 1 {
    out.push(b'\x80')
  }
  Bytes::from_array(out)
}

///|
/// Negative control 5: malformed RLE scanline width mismatch (declares width 8, scanline says 16).
pub fn build_fixture_neg_malformed_rle_width() -> Bytes {
  let out : Array[Byte] = []
  append_ascii(
    out,
    "#?RADIANCE\nFORMAT=32-bit_rle_rgbe\n\n-Y 2 +X 8\n",
  )
  out.push(b'\x02')
  out.push(b'\x02')
  out.push(b'\x00')
  out.push(b'\x10')
  for _i = 0; _i < 32; _i = _i + 1 {
    out.push(b'\x80')
  }
  Bytes::from_array(out)
}

///|
/// Negative control 6: non-finite `EXPOSURE=NaN` header directive.
pub fn build_fixture_neg_nonfinite_exposure() -> Bytes {
  let out : Array[Byte] = []
  append_ascii(
    out,
    "#?RADIANCE\nFORMAT=32-bit_rle_rgbe\nEXPOSURE=NaN\n\n-Y 2 +X 4\n",
  )
  for _i = 0; _i < 32; _i = _i + 1 {
    out.push(b'\x80')
  }
  Bytes::from_array(out)
}

///|
/// Fixture catalog metadata descriptor frozen for Wave 1 (`N04-A`).
#derive(Debug, Eq)
pub(all) struct RgbeFixtureSpec {
  fixture_id : String
  filename : String
  expect_valid : Bool
  expected_width : Int
  expected_height : Int
  expected_orientation : RgbeOrientation?
  expected_encoding : RgbeEncodingForm?
  expected_exposure : Double
  expected_clamped_count : Int
  payload : Bytes
  payload_sha256 : String
}

///|
/// Returns the canonical Wave 1 catalog of 10 synthetic binary `.hdr` fixtures
/// (4 positive controls + 6 malformed/truncated/nonfinite negative controls).
pub fn v5_rgbe_fixture_catalog() -> Array[RgbeFixtureSpec] {
  let f1 = build_fixture_valid_uncompressed_legacy()
  let f2 = build_fixture_valid_rle_standard()
  let f3 = build_fixture_valid_rle_plus_y_minus_x()
  let f4 = build_fixture_outdoor_sun_single_clamp()
  let n1 = build_fixture_neg_truncated_rle_scanline()
  let n2 = build_fixture_neg_truncated_uncompressed()
  let n3 = build_fixture_neg_malformed_magic()
  let n4 = build_fixture_neg_malformed_axis()
  let n5 = build_fixture_neg_malformed_rle_width()
  let n6 = build_fixture_neg_nonfinite_exposure()
  [
    {
      fixture_id: "valid_uncompressed_legacy",
      filename: "valid_uncompressed_legacy.hdr",
      expect_valid: true,
      expected_width: 4,
      expected_height: 2,
      expected_orientation: Some(MinusYPlusX),
      expected_encoding: Some(UncompressedFlat),
      expected_exposure: 1.0,
      expected_clamped_count: 0,
      payload: f1,
      payload_sha256: compute_sha256_bytes(f1),
    },
    {
      fixture_id: "valid_rle_standard",
      filename: "valid_rle_standard.hdr",
      expect_valid: true,
      expected_width: 8,
      expected_height: 4,
      expected_orientation: Some(MinusYPlusX),
      expected_encoding: Some(RunLengthEncoded),
      expected_exposure: 1.25,
      expected_clamped_count: 0,
      payload: f2,
      payload_sha256: compute_sha256_bytes(f2),
    },
    {
      fixture_id: "valid_rle_plus_y_minus_x",
      filename: "valid_rle_plus_y_minus_x.hdr",
      expect_valid: true,
      expected_width: 8,
      expected_height: 2,
      expected_orientation: Some(PlusYMinusX),
      expected_encoding: Some(RunLengthEncoded),
      expected_exposure: 1.0,
      expected_clamped_count: 0,
      payload: f3,
      payload_sha256: compute_sha256_bytes(f3),
    },
    {
      fixture_id: "outdoor_sun_single_clamp",
      filename: "outdoor_sun_single_clamp.hdr",
      expect_valid: true,
      expected_width: 8,
      expected_height: 4,
      expected_orientation: Some(MinusYPlusX),
      expected_encoding: Some(RunLengthEncoded),
      expected_exposure: 1.0,
      expected_clamped_count: 1,
      payload: f4,
      payload_sha256: compute_sha256_bytes(f4),
    },
    {
      fixture_id: "neg_truncated_rle_scanline",
      filename: "neg_truncated_rle_scanline.hdr",
      expect_valid: false,
      expected_width: 0,
      expected_height: 0,
      expected_orientation: None,
      expected_encoding: None,
      expected_exposure: 1.0,
      expected_clamped_count: 0,
      payload: n1,
      payload_sha256: compute_sha256_bytes(n1),
    },
    {
      fixture_id: "neg_truncated_uncompressed",
      filename: "neg_truncated_uncompressed.hdr",
      expect_valid: false,
      expected_width: 0,
      expected_height: 0,
      expected_orientation: None,
      expected_encoding: None,
      expected_exposure: 1.0,
      expected_clamped_count: 0,
      payload: n2,
      payload_sha256: compute_sha256_bytes(n2),
    },
    {
      fixture_id: "neg_malformed_magic",
      filename: "neg_malformed_magic.hdr",
      expect_valid: false,
      expected_width: 0,
      expected_height: 0,
      expected_orientation: None,
      expected_encoding: None,
      expected_exposure: 1.0,
      expected_clamped_count: 0,
      payload: n3,
      payload_sha256: compute_sha256_bytes(n3),
    },
    {
      fixture_id: "neg_malformed_axis",
      filename: "neg_malformed_axis.hdr",
      expect_valid: false,
      expected_width: 0,
      expected_height: 0,
      expected_orientation: None,
      expected_encoding: None,
      expected_exposure: 1.0,
      expected_clamped_count: 0,
      payload: n4,
      payload_sha256: compute_sha256_bytes(n4),
    },
    {
      fixture_id: "neg_malformed_rle_width",
      filename: "neg_malformed_rle_width.hdr",
      expect_valid: false,
      expected_width: 0,
      expected_height: 0,
      expected_orientation: None,
      expected_encoding: None,
      expected_exposure: 1.0,
      expected_clamped_count: 0,
      payload: n5,
      payload_sha256: compute_sha256_bytes(n5),
    },
    {
      fixture_id: "neg_nonfinite_exposure",
      filename: "neg_nonfinite_exposure.hdr",
      expect_valid: false,
      expected_width: 0,
      expected_height: 0,
      expected_orientation: None,
      expected_encoding: None,
      expected_exposure: 1.0,
      expected_clamped_count: 0,
      payload: n6,
      payload_sha256: compute_sha256_bytes(n6),
    },
  ]
}
