///|
/// Overflow-safe bufferView and accessor bounds validation and sample decoding (`SWB4-042`).
/// Every byte offset, stride, element size, and element count is checked via pure
/// subtraction-from-capacity helpers in `bounds.mbt` before reading any backing bytes.

///|
fn component_byte_size_opt(comp_type : Int) -> Int? {
  match comp_type {
    5120 | 5121 => Some(1)
    5122 | 5123 => Some(2)
    5125 | 5126 => Some(4)
    _ => None
  }
}

///|
fn type_component_count_opt(ty : String) -> Int? {
  match ty {
    "SCALAR" => Some(1)
    "VEC2" => Some(2)
    "VEC3" => Some(3)
    "VEC4" => Some(4)
    "MAT2" => Some(4)
    "MAT3" => Some(9)
    "MAT4" => Some(16)
    _ => None
  }
}

///|
/// Validates a `V4BufferView` against the declared backing buffer length (`SWB4-042`).
/// Enforces glTF 2.0 `byteStride` alignment (`[4, 252]` multiple of 4 when non-zero)
/// and subtraction-from-capacity bounds (`v4_buffer_view_fits`).
pub fn validate_buffer_view(
  bv : V4BufferView,
  backing_byte_len : Int,
) -> Result[Unit, V4GlbError] {
  if bv.byte_offset < 0 || bv.byte_length <= 0 || bv.byte_stride < 0 {
    return Err(
      V4GlbError::OutOfBounds(
        "bufferView has invalid offset=\{bv.byte_offset} len=\{bv.byte_length} stride=\{bv.byte_stride}",
      ),
    )
  }
  if bv.byte_stride > 0 {
    if bv.byte_stride < 4 || bv.byte_stride > 252 || (bv.byte_stride & 3) != 0 {
      return Err(
        V4GlbError::BadAccessorAlignment(
          "bufferView.byteStride \{bv.byte_stride} must be multiple of 4 in [4, 252]",
        ),
      )
    }
  }
  match bv.decoded_bytes {
    Some(decoded) =>
      if decoded.length() != bv.byte_length || bv.byte_offset != 0 {
        return Err(
          V4GlbError::OutOfBounds(
            "decoded bufferView length \{decoded.length()} disagrees with declared \{bv.byte_length}",
          ),
        )
      }
    None =>
      if !v4_buffer_view_fits(backing_byte_len, bv.byte_offset, bv.byte_length) {
        return Err(
          V4GlbError::OutOfBounds(
            "bufferView [\{bv.byte_offset}, +\{bv.byte_length}) exceeds buffer length \{backing_byte_len}",
          ),
        )
      }
  }
  Ok(())
}

///|
/// Validates a `V4Accessor` against its declared `V4BufferView` (`SWB4-042`).
/// Uses `v4_accessor_span_fits` so overflowed strides, offsets, or counts are
/// rejected without computing any wrapping product or sum.
pub fn validate_accessor(
  acc : V4Accessor,
  buffer_views : Array[V4BufferView],
) -> Result[Unit, V4GlbError] {
  if acc.buffer_view < 0 || acc.buffer_view >= buffer_views.length() {
    return Err(
      V4GlbError::OutOfBounds(
        "accessor.bufferView \{acc.buffer_view} out of range",
      ),
    )
  }
  if acc.count <= 0 || acc.byte_offset < 0 {
    return Err(
      V4GlbError::OutOfBounds(
        "accessor has invalid count=\{acc.count} byteOffset=\{acc.byte_offset}",
      ),
    )
  }
  let comp_size = match component_byte_size_opt(acc.component_type) {
    Some(s) => s
    None =>
      return Err(
        V4GlbError::BadAttributeFormat(
          "unsupported componentType \{acc.component_type}",
        ),
      )
  }
  let comp_count = match type_component_count_opt(acc.ty) {
    Some(c) => c
    None =>
      return Err(V4GlbError::BadAttributeFormat("unsupported type \{acc.ty}"))
  }
  if acc.component_size != comp_size || acc.component_count != comp_count {
    return Err(
      V4GlbError::BadAttributeFormat("accessor component metadata mismatch"),
    )
  }
  let elem_size = v4_accessor_elem_size(comp_size, comp_count)
  if elem_size <= 0 {
    return Err(
      V4GlbError::BadAttributeFormat(
        "unsupported component/type combination \{acc.component_type}/\{acc.ty}",
      ),
    )
  }
  let bv = buffer_views[acc.buffer_view]
  if bv.byte_offset % comp_size != 0 || acc.byte_offset % comp_size != 0 {
    return Err(
      V4GlbError::BadAccessorAlignment(
        "accessor offset \{bv.byte_offset}+\{acc.byte_offset} not aligned to \{comp_size}",
      ),
    )
  }
  if bv.byte_stride > 0 &&
    (bv.byte_stride < elem_size || bv.byte_stride % comp_size != 0) {
    return Err(
      V4GlbError::BadAccessorAlignment(
        "bufferView.byteStride \{bv.byte_stride} invalid for elem_size=\{elem_size} comp_size=\{comp_size}",
      ),
    )
  }
  if !v4_accessor_span_fits(
      bv.byte_length,
      acc.byte_offset,
      acc.count,
      comp_size,
      comp_count,
      bv.byte_stride,
    ) {
    return Err(
      V4GlbError::ArithmeticOverflow(
        "accessor span exceeds bufferView (view_len=\{bv.byte_length}, off=\{acc.byte_offset}, count=\{acc.count}, elem=\{elem_size}, stride=\{bv.byte_stride})",
      ),
    )
  }
  Ok(())
}

///|
/// Resolves the backing byte source, base offset, backing length, element size,
/// and effective stride for a validated accessor.
fn accessor_source(
  glb_bytes : Bytes,
  bin_offset : Int,
  declared_buf_len : Int,
  bv : V4BufferView,
  acc : V4Accessor,
) -> (Bytes, Int, Int, Int, Int) {
  let elem_size = v4_accessor_elem_size(acc.component_size, acc.component_count)
  let stride = if bv.byte_stride == 0 { elem_size } else { bv.byte_stride }
  match bv.decoded_bytes {
    Some(decoded) => (decoded, 0, decoded.length(), elem_size, stride)
    None =>
      (
        glb_bytes,
        bin_offset + bv.byte_offset,
        bin_offset + declared_buf_len,
        elem_size,
        stride,
      )
  }
}

///|
/// Decodes an interleaved or tightly packed `FLOAT` (`5126`) accessor (`SCALAR`, `VEC2`,
/// `VEC3`, `VEC4`, or `MAT4`) into a flat finite `Array[Float]` (`SWB4-042`).
/// Refuses out-of-range access, arithmetic overflow, or any non-finite IEEE 754 value.
pub fn decode_f32_accessor_samples(
  glb_bytes : Bytes,
  bin_offset : Int,
  declared_buf_len : Int,
  buffer_views : Array[V4BufferView],
  acc : V4Accessor,
  expected_ty : String,
  label : String,
) -> Result[Array[Float], V4GlbError] {
  if acc.component_type != 5126 || acc.ty != expected_ty {
    return Err(
      V4GlbError::BadAttributeFormat(
        "\{label}: expected \{expected_ty}:f32, got \{acc.ty}:\{acc.component_type}",
      ),
    )
  }
  match validate_accessor(acc, buffer_views) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let bv = buffer_views[acc.buffer_view]
  let (src, base_off, limit_len, elem_size, stride) = accessor_source(
    glb_bytes, bin_offset, declared_buf_len, bv, acc,
  )
  let comps = acc.component_count
  let out : Array[Float] = Array(capacity=acc.count * comps)
  for i = 0; i < acc.count; i = i + 1 {
    let off = v4_accessor_element_offset(
      base_off,
      acc.byte_offset,
      i,
      stride,
      limit_len,
      elem_size,
    )
    if off < 0 {
      return Err(
        V4GlbError::OutOfBounds("\{label}: element \{i} out of bounds"),
      )
    }
    for c = 0; c < comps; c = c + 1 {
      let v = read_f32_le(src, off + c * 4)
      if !float_is_finite(v) {
        return Err(
          V4GlbError::NonFiniteFloat("\{label}: non-finite float at elem \{i}[\{c}]"),
        )
      }
      out.push(v)
    }
  }
  Ok(out)
}

///|
/// Decodes an accessor containing `FLOAT` (`5126`) or glTF-normalized integer
/// components (`BYTE` 5120, `UNSIGNED_BYTE` 5121, `SHORT` 5122, `UNSIGNED_SHORT` 5123)
/// into finite `Float` samples (`SWB4-042`, `SWB4-043`, `SWB4-044`).
/// Used for animation rotation/weights outputs (including `EXT_meshopt_compression`
/// `QUATERNION`-filtered `SHORT` normalized rotations).
pub fn decode_f32_or_normalized_accessor_samples(
  glb_bytes : Bytes,
  bin_offset : Int,
  declared_buf_len : Int,
  buffer_views : Array[V4BufferView],
  acc : V4Accessor,
  expected_ty : String,
  label : String,
) -> Result[Array[Float], V4GlbError] {
  if acc.component_type == 5126 {
    return decode_f32_accessor_samples(
      glb_bytes, bin_offset, declared_buf_len, buffer_views, acc, expected_ty, label,
    )
  }
  let valid_norm_int = acc.normalized &&
    (acc.component_type == 5120 ||
    acc.component_type == 5121 ||
    acc.component_type == 5122 ||
    acc.component_type == 5123)
  if !valid_norm_int || acc.ty != expected_ty {
    return Err(
      V4GlbError::BadAttributeFormat(
        "\{label}: expected \{expected_ty}:f32 or normalized int, got \{acc.ty}:\{acc.component_type} (normalized=\{acc.normalized})",
      ),
    )
  }
  match validate_accessor(acc, buffer_views) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let bv = buffer_views[acc.buffer_view]
  let (src, base_off, limit_len, elem_size, stride) = accessor_source(
    glb_bytes, bin_offset, declared_buf_len, bv, acc,
  )
  let comps = acc.component_count
  let out : Array[Float] = Array(capacity=acc.count * comps)
  for i = 0; i < acc.count; i = i + 1 {
    let off = v4_accessor_element_offset(
      base_off,
      acc.byte_offset,
      i,
      stride,
      limit_len,
      elem_size,
    )
    if off < 0 {
      return Err(
        V4GlbError::OutOfBounds("\{label}: element \{i} out of bounds"),
      )
    }
    for c = 0; c < comps; c = c + 1 {
      let val : Double = match acc.component_type {
        5120 => {
          let b = src[off + c].to_int() & 0xFF
          let s = if b >= 128 { b - 256 } else { b }
          let f = s.to_double() / 127.0
          if f < -1.0 { -1.0 } else { f }
        }
        5121 => (src[off + c].to_int() & 0xFF).to_double() / 255.0
        5122 => {
          let s = read_i16_le(src, off + c * 2)
          let f = s.to_double() / 32767.0
          if f < -1.0 { -1.0 } else { f }
        }
        _ => read_u16_le(src, off + c * 2).to_double() / 65535.0
      }
      out.push(Float::from_double(val))
    }
  }
  Ok(out)
}

///|
/// Decodes an index accessor (`SCALAR` of `u8`/`u16`/`u32`) into validated vertex indices (`SWB4-042`, `SWB4-043`).
pub fn decode_index_accessor_samples(
  glb_bytes : Bytes,
  bin_offset : Int,
  declared_buf_len : Int,
  buffer_views : Array[V4BufferView],
  acc : V4Accessor,
  vertex_count : Int,
) -> Result[Array[Int], V4GlbError] {
  if acc.ty != "SCALAR" ||
    (acc.component_type != 5121 &&
    acc.component_type != 5123 &&
    acc.component_type != 5125) {
    return Err(
      V4GlbError::BadAttributeFormat(
        "indices must be SCALAR u8/u16/u32, got \{acc.ty}:\{acc.component_type}",
      ),
    )
  }
  match validate_accessor(acc, buffer_views) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let bv = buffer_views[acc.buffer_view]
  let (src, base_off, limit_len, elem_size, stride) = accessor_source(
    glb_bytes, bin_offset, declared_buf_len, bv, acc,
  )
  let out : Array[Int] = Array(capacity=acc.count)
  for i = 0; i < acc.count; i = i + 1 {
    let off = v4_accessor_element_offset(
      base_off,
      acc.byte_offset,
      i,
      stride,
      limit_len,
      elem_size,
    )
    if off < 0 {
      return Err(V4GlbError::OutOfBounds("indices[\{i}] out of bounds"))
    }
    let idx = match acc.component_type {
      5121 => src[off].to_int() & 0xFF
      5123 => read_u16_le(src, off)
      _ => {
        let u = read_u32_le(src, off)
        if u > 0x7FFFFFFFU {
          return Err(
            V4GlbError::IndexOutOfRange(
              index=u.reinterpret_as_int(),
              vertex_count~,
            ),
          )
        }
        u.reinterpret_as_int()
      }
    }
    if idx < 0 || idx >= vertex_count {
      return Err(V4GlbError::IndexOutOfRange(index=idx, vertex_count~))
    }
    out.push(idx)
  }
  Ok(out)
}

///|
/// Decodes `JOINTS_0` (`VEC4` of `u8`/`u16`) into `count * 4` joint slot indices (`SWB4-043`).
pub fn decode_joints_accessor_samples(
  glb_bytes : Bytes,
  bin_offset : Int,
  declared_buf_len : Int,
  buffer_views : Array[V4BufferView],
  acc : V4Accessor,
) -> Result[Array[Int], V4GlbError] {
  if acc.ty != "VEC4" || (acc.component_type != 5121 && acc.component_type != 5123) {
    return Err(
      V4GlbError::BadAttributeFormat(
        "JOINTS_0 must be VEC4 u8/u16, got \{acc.ty}:\{acc.component_type}",
      ),
    )
  }
  match validate_accessor(acc, buffer_views) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let bv = buffer_views[acc.buffer_view]
  let (src, base_off, limit_len, elem_size, stride) = accessor_source(
    glb_bytes, bin_offset, declared_buf_len, bv, acc,
  )
  let out : Array[Int] = Array(capacity=acc.count * 4)
  for i = 0; i < acc.count; i = i + 1 {
    let off = v4_accessor_element_offset(
      base_off,
      acc.byte_offset,
      i,
      stride,
      limit_len,
      elem_size,
    )
    if off < 0 {
      return Err(V4GlbError::OutOfBounds("JOINTS_0[\{i}] out of bounds"))
    }
    for c = 0; c < 4; c = c + 1 {
      let j = if acc.component_type == 5121 {
        src[off + c].to_int() & 0xFF
      } else {
        read_u16_le(src, off + c * 2)
      }
      out.push(j)
    }
  }
  Ok(out)
}

///|
/// Decodes `WEIGHTS_0` (`VEC4` of `f32`, normalized `u8`, or normalized `u16`), enforces
/// finite non-negative weights whose sum lies within `weight_tolerance` of `1.0`,
/// and returns normalized weights summing to `1.0` (`SWB4-043`).
pub fn decode_weights_accessor_samples(
  glb_bytes : Bytes,
  bin_offset : Int,
  declared_buf_len : Int,
  buffer_views : Array[V4BufferView],
  acc : V4Accessor,
  weight_tolerance? : Double = 0.01,
) -> Result[Array[Float], V4GlbError] {
  let valid_fmt = acc.ty == "VEC4" &&
    (acc.component_type == 5126 ||
    acc.component_type == 5121 ||
    acc.component_type == 5123)
  if !valid_fmt {
    return Err(
      V4GlbError::BadAttributeFormat(
        "WEIGHTS_0 must be VEC4 f32/u8/u16, got \{acc.ty}:\{acc.component_type}",
      ),
    )
  }
  match validate_accessor(acc, buffer_views) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let bv = buffer_views[acc.buffer_view]
  let (src, base_off, limit_len, elem_size, stride) = accessor_source(
    glb_bytes, bin_offset, declared_buf_len, bv, acc,
  )
  let out : Array[Float] = Array(capacity=acc.count * 4)
  for i = 0; i < acc.count; i = i + 1 {
    let off = v4_accessor_element_offset(
      base_off,
      acc.byte_offset,
      i,
      stride,
      limit_len,
      elem_size,
    )
    if off < 0 {
      return Err(V4GlbError::OutOfBounds("WEIGHTS_0[\{i}] out of bounds"))
    }
    let w : FixedArray[Double] = FixedArray::make(4, 0.0)
    let mut sum = 0.0
    for c = 0; c < 4; c = c + 1 {
      let val : Double = match acc.component_type {
        5126 => {
          let f = read_f32_le(src, off + c * 4)
          if !float_is_finite(f) {
            return Err(
              V4GlbError::NonFiniteFloat("WEIGHTS_0[\{i}][\{c}] non-finite"),
            )
          }
          f.to_double()
        }
        5121 => (src[off + c].to_int() & 0xFF).to_double() / 255.0
        _ => read_u16_le(src, off + c * 2).to_double() / 65535.0
      }
      if val < 0.0 {
        return Err(
          V4GlbError::InvalidSkinWeights(
            "WEIGHTS_0[\{i}][\{c}] is negative (\{val})",
          ),
        )
      }
      w[c] = val
      sum = sum + val
    }
    let diff = if sum >= 1.0 { sum - 1.0 } else { 1.0 - sum }
    if sum <= 0.0 || !double_is_finite(sum) || diff > weight_tolerance {
      return Err(
        V4GlbError::InvalidSkinWeights(
          "WEIGHTS_0[\{i}] sum \{sum} outside tolerance \{weight_tolerance}",
        ),
      )
    }
    for c = 0; c < 4; c = c + 1 {
      out.push(Float::from_double(w[c] / sum))
    }
  }
  Ok(out)
}
