///|
/// Required extension support matrix (`SWB4-044`) and audited pure-MoonBit
/// `EXT_meshopt_compression` vertex/index codec.
///
/// Checks `extensionsRequired` strictly BEFORE invoking any decoder, naming the
/// exact unsupported extension in the typed refusal.

///|
/// Returns the pinned v4 optional extension support matrix (`SWB4-044`).
pub fn v4_extension_support_matrix() -> Array[V4ExtensionMatrixEntry] {
  [
    {
      extension: V4ExtensionId::ExtMeshoptCompression,
      name: "EXT_meshopt_compression",
      status: V4ExtensionMatrixStatus::AuditedDecoderAvailable,
      decoder_id: "jenevelle.v4_gltf.meshopt.v1",
    },
    {
      extension: V4ExtensionId::KhrDracoMeshCompression,
      name: "KHR_draco_mesh_compression",
      status: V4ExtensionMatrixStatus::DisabledInCoreProfile,
      decoder_id: "disabled",
    },
    {
      extension: V4ExtensionId::KhrTextureBasisu,
      name: "KHR_texture_basisu",
      status: V4ExtensionMatrixStatus::DisabledInCoreProfile,
      decoder_id: "disabled",
    },
    {
      extension: V4ExtensionId::KhrAnimationPointer,
      name: "KHR_animation_pointer",
      status: V4ExtensionMatrixStatus::DisabledInCoreProfile,
      decoder_id: "disabled",
    },
  ]
}

///|
/// Validates `extensionsRequired` and `extensionsUsed` against the negotiated
/// `V4ExtensionProfile` BEFORE invoking any asset or bufferView decoder (`SWB4-044`).
pub fn check_required_extensions(
  root : Map[String, Json],
  profile : V4ExtensionProfile,
) -> Result[Array[String], V4GlbError] {
  match root.get("extensionsRequired") {
    Some(Array(req_arr)) =>
      for i = 0; i < req_arr.length(); i = i + 1 {
        match req_arr[i] {
          String(ext_name) =>
            if !profile.supports_name(ext_name) {
              return Err(V4GlbError::UnsupportedRequiredExtension(ext_name))
            }
          _ =>
            return Err(
              V4GlbError::InvalidJson(
                "extensionsRequired[\{i}] must be a string",
              ),
            )
        }
      }
    Some(_) =>
      return Err(
        V4GlbError::InvalidJson("extensionsRequired must be an array"),
      )
    None => ()
  }
  let used : Array[String] = []
  match root.get("extensionsUsed") {
    Some(Array(used_arr)) =>
      for i = 0; i < used_arr.length(); i = i + 1 {
        match used_arr[i] {
          String(ext_name) => used.push(ext_name)
          _ =>
            return Err(
              V4GlbError::InvalidJson("extensionsUsed[\{i}] must be a string"),
            )
        }
      }
    Some(_) =>
      return Err(V4GlbError::InvalidJson("extensionsUsed must be an array"))
    None => ()
  }
  Ok(used)
}

///|
fn zigzag8(delta : Int) -> Int {
  let d = delta & 0xFF
  let s = if (d & 0x80) != 0 { d - 256 } else { d }
  if s >= 0 {
    (s << 1) & 0xFF
  } else {
    (((-s) << 1) - 1) & 0xFF
  }
}

///|
fn unzigzag8(v : Int) -> Int {
  let u = v & 0xFF
  let shifted = u >> 1
  if (u & 1) == 0 {
    shifted
  } else {
    (0 - (shifted + 1)) & 0xFF
  }
}

///|
fn zigzag32(delta : Int) -> UInt {
  let u = delta.reinterpret_as_uint()
  let sign = if delta < 0 { 0xFFFFFFFFU } else { 0U }
  (u << 1) ^ sign
}

///|
fn unzigzag32(v : UInt) -> Int {
  let half = (v >> 1).reinterpret_as_int()
  if (v & 1U) == 0U {
    half
  } else {
    -(half + 1)
  }
}

///|
fn meshopt_vertex_block_size(byte_stride : Int) -> Int {
  let raw = 8192 / byte_stride
  let clamped = if raw > 256 { 256 } else { raw }
  let aligned = clamped & -16
  if aligned < 16 {
    16
  } else {
    aligned
  }
}

///|
fn push_varint_u32(out : Array[Byte], value : UInt) -> Unit {
  let mut v = value
  while v >= 0x80U {
    out.push(((v & 0x7FU) | 0x80U).to_byte())
    v = v >> 7
  }
  out.push((v & 0x7FU).to_byte())
}

///|
fn read_varint_u32(
  src : Bytes,
  cursor : Int,
  limit : Int,
) -> Result[(UInt, Int), V4GlbError] {
  let mut result = 0U
  let mut shift = 0
  let mut pos = cursor
  while shift <= 28 {
    if pos >= limit {
      return Err(V4GlbError::MeshoptDecodeFailed("truncated varint"))
    }
    let b = src[pos].to_uint() & 0xFFU
    pos = pos + 1
    result = result | ((b & 0x7FU) << shift)
    if (b & 0x80U) == 0U {
      return Ok((result, pos))
    }
    shift = shift + 7
  }
  Err(V4GlbError::MeshoptDecodeFailed("varint exceeds 32 bits"))
}

///|
/// Encodes raw interleaved vertex bytes into the audited meshopt v0 (`0xA0`)
/// transposed 16-vertex byte-group delta format (`SWB4-044`).
pub fn encode_meshopt_vertex_buffer(
  raw : Bytes,
  vertex_count : Int,
  byte_stride : Int,
) -> Result[Bytes, V4GlbError] {
  if vertex_count <= 0 ||
    byte_stride <= 0 ||
    byte_stride > 256 ||
    (byte_stride & 3) != 0 {
    return Err(
      V4GlbError::MeshoptDecodeFailed(
        "invalid meshopt vertex parameters count=\{vertex_count} stride=\{byte_stride}",
      ),
    )
  }
  if !v4_meshopt_decompressed_len_valid(
      vertex_count,
      byte_stride,
      raw.length(),
      V4_MAX_DECOMPRESSED_VIEW_BYTES,
    ) {
    return Err(
      V4GlbError::MeshoptDecodeFailed("raw vertex buffer size mismatch"),
    )
  }
  let out : Array[Byte] = []
  out.push(b'\xA0')
  let block_cap = meshopt_vertex_block_size(byte_stride)
  let last_vertex : FixedArray[Int] = FixedArray::make(byte_stride, 0)
  let mut v_off = 0
  while v_off < vertex_count {
    let rem = vertex_count - v_off
    let block_n = if rem > block_cap { block_cap } else { rem }
    let aligned_n = (block_n + 15) & -16
    let group_count = aligned_n / 16
    let header_bytes = (group_count + 3) / 4
    for col = 0; col < byte_stride; col = col + 1 {
      let col_vals : FixedArray[Int] = FixedArray::make(aligned_n, 0)
      let mut prev = last_vertex[col]
      for i = 0; i < block_n; i = i + 1 {
        let cur = raw[(v_off + i) * byte_stride + col].to_int() & 0xFF
        let delta = (cur - prev) & 0xFF
        col_vals[i] = zigzag8(delta)
        prev = cur
      }
      last_vertex[col] = prev
      let modes : FixedArray[Int] = FixedArray::make(group_count, 0)
      for g = 0; g < group_count; g = g + 1 {
        let mut max_v = 0
        for j = 0; j < 16; j = j + 1 {
          let v = col_vals[g * 16 + j]
          if v > max_v {
            max_v = v
          }
        }
        modes[g] = if max_v == 0 {
          0
        } else if max_v <= 3 {
          1
        } else if max_v <= 15 {
          2
        } else {
          3
        }
      }
      for h = 0; h < header_bytes; h = h + 1 {
        let mut hb = 0
        for slot = 0; slot < 4; slot = slot + 1 {
          let g = h * 4 + slot
          if g < group_count {
            hb = hb | (modes[g] << (slot * 2))
          }
        }
        out.push((hb & 0xFF).to_byte())
      }
      for g = 0; g < group_count; g = g + 1 {
        let base = g * 16
        match modes[g] {
          0 => ()
          1 =>
            for p = 0; p < 4; p = p + 1 {
              let b0 = col_vals[base + p * 4] & 3
              let b1 = col_vals[base + p * 4 + 1] & 3
              let b2 = col_vals[base + p * 4 + 2] & 3
              let b3 = col_vals[base + p * 4 + 3] & 3
              out.push(((b0 << 6) | (b1 << 4) | (b2 << 2) | b3).to_byte())
            }
          2 =>
            for p = 0; p < 8; p = p + 1 {
              let hi = col_vals[base + p * 2] & 15
              let lo = col_vals[base + p * 2 + 1] & 15
              out.push(((hi << 4) | lo).to_byte())
            }
          _ =>
            for j = 0; j < 16; j = j + 1 {
              out.push((col_vals[base + j] & 0xFF).to_byte())
            }
        }
      }
    }
    v_off = v_off + block_n
  }
  // Initial last_vertex trailer (zeros for v0)
  for _k = 0; _k < byte_stride; _k = _k + 1 {
    out.push(b'\x00')
  }
  Ok(Bytes::from_array(out))
}

///|
/// Decodes an audited meshopt v0 (`0xA0`) vertex attribute buffer with full
/// bounds verification and exact stream consumption checking (`SWB4-044`).
pub fn decode_meshopt_vertex_buffer(
  encoded : Bytes,
  vertex_count : Int,
  byte_stride : Int,
) -> Result[FixedArray[Byte], V4GlbError] {
  if vertex_count <= 0 ||
    byte_stride <= 0 ||
    byte_stride > 256 ||
    (byte_stride & 3) != 0 {
    return Err(
      V4GlbError::MeshoptDecodeFailed(
        "invalid meshopt vertex params count=\{vertex_count} stride=\{byte_stride}",
      ),
    )
  }
  if byte_stride > V4_MAX_DECOMPRESSED_VIEW_BYTES / vertex_count {
    return Err(
      V4GlbError::ArithmeticOverflow("meshopt vertex output exceeds cap"),
    )
  }
  let out_len = vertex_count * byte_stride
  if encoded.length() < 1 + byte_stride {
    return Err(V4GlbError::MeshoptDecodeFailed("truncated vertex stream"))
  }
  let header = encoded[0].to_int() & 0xFF
  if header != 0xA0 {
    return Err(
      V4GlbError::MeshoptDecodeFailed(
        "unsupported meshopt vertex header \{header}",
      ),
    )
  }
  let tail_off = encoded.length() - byte_stride
  let last_vertex : FixedArray[Int] = FixedArray::make(byte_stride, 0)
  for k = 0; k < byte_stride; k = k + 1 {
    last_vertex[k] = encoded[tail_off + k].to_int() & 0xFF
  }
  let dst : FixedArray[Byte] = FixedArray::make(out_len, b'\x00')
  let block_cap = meshopt_vertex_block_size(byte_stride)
  let mut cursor = 1
  let mut v_off = 0
  while v_off < vertex_count {
    let rem = vertex_count - v_off
    let block_n = if rem > block_cap { block_cap } else { rem }
    let aligned_n = (block_n + 15) & -16
    let group_count = aligned_n / 16
    let header_bytes = (group_count + 3) / 4
    for col = 0; col < byte_stride; col = col + 1 {
      if tail_off - cursor < header_bytes {
        return Err(
          V4GlbError::MeshoptDecodeFailed("truncated vertex group headers"),
        )
      }
      let hdr_start = cursor
      cursor = cursor + header_bytes
      let col_vals : FixedArray[Int] = FixedArray::make(aligned_n, 0)
      for g = 0; g < group_count; g = g + 1 {
        let hb = encoded[hdr_start + g / 4].to_int() & 0xFF
        let mode = (hb >> ((g % 4) * 2)) & 3
        let base = g * 16
        match mode {
          0 => ()
          1 => {
            if tail_off - cursor < 4 {
              return Err(
                V4GlbError::MeshoptDecodeFailed("truncated 2-bit vertex group"),
              )
            }
            for p = 0; p < 4; p = p + 1 {
              let packed = encoded[cursor + p].to_int() & 0xFF
              col_vals[base + p * 4] = (packed >> 6) & 3
              col_vals[base + p * 4 + 1] = (packed >> 4) & 3
              col_vals[base + p * 4 + 2] = (packed >> 2) & 3
              col_vals[base + p * 4 + 3] = packed & 3
            }
            cursor = cursor + 4
          }
          2 => {
            if tail_off - cursor < 8 {
              return Err(
                V4GlbError::MeshoptDecodeFailed("truncated 4-bit vertex group"),
              )
            }
            for p = 0; p < 8; p = p + 1 {
              let packed = encoded[cursor + p].to_int() & 0xFF
              col_vals[base + p * 2] = (packed >> 4) & 15
              col_vals[base + p * 2 + 1] = packed & 15
            }
            cursor = cursor + 8
          }
          _ => {
            if tail_off - cursor < 16 {
              return Err(
                V4GlbError::MeshoptDecodeFailed("truncated 8-bit vertex group"),
              )
            }
            for j = 0; j < 16; j = j + 1 {
              col_vals[base + j] = encoded[cursor + j].to_int() & 0xFF
            }
            cursor = cursor + 16
          }
        }
      }
      let mut prev = last_vertex[col]
      for i = 0; i < block_n; i = i + 1 {
        let delta = unzigzag8(col_vals[i])
        let cur = (prev + delta) & 0xFF
        dst[(v_off + i) * byte_stride + col] = cur.to_byte()
        prev = cur
      }
      last_vertex[col] = prev
    }
    v_off = v_off + block_n
  }
  if cursor != tail_off {
    return Err(
      V4GlbError::MeshoptDecodeFailed(
        "vertex stream trailing byte mismatch (\{cursor} != \{tail_off})",
      ),
    )
  }
  Ok(dst)
}

///|
/// Encodes index bytes (`byte_stride` 2 or 4) in meshopt `INDICES` (`0xD1`) or
/// `TRIANGLES` (`0xE1`) varint delta format (`SWB4-044`).
pub fn encode_meshopt_index_buffer(
  raw : Bytes,
  count : Int,
  byte_stride : Int,
  mode : V4MeshoptMode,
) -> Result[Bytes, V4GlbError] {
  if count <= 0 || (byte_stride != 2 && byte_stride != 4) {
    return Err(
      V4GlbError::MeshoptDecodeFailed(
        "invalid meshopt index params count=\{count} stride=\{byte_stride}",
      ),
    )
  }
  if !v4_meshopt_decompressed_len_valid(
      count,
      byte_stride,
      raw.length(),
      V4_MAX_DECOMPRESSED_VIEW_BYTES,
    ) {
    return Err(
      V4GlbError::MeshoptDecodeFailed("raw index buffer size mismatch"),
    )
  }
  let hdr_byte : Byte = match mode {
    Indices => b'\xD1'
    Triangles => {
      if count % 3 != 0 {
        return Err(
          V4GlbError::MeshoptDecodeFailed(
            "TRIANGLES mode count \{count} not divisible by 3",
          ),
        )
      }
      b'\xE1'
    }
    Attributes =>
      return Err(
        V4GlbError::MeshoptDecodeFailed(
          "use encode_meshopt_vertex_buffer for ATTRIBUTES mode",
        ),
      )
  }
  let out : Array[Byte] = [hdr_byte]
  let mut last0 = 0
  let mut last1 = 0
  for i = 0; i < count; i = i + 1 {
    let idx = if byte_stride == 2 {
      read_u16_le(raw, i * 2)
    } else {
      read_u32_le(raw, i * 4).reinterpret_as_int()
    }
    let d0 = idx - last0
    let d1 = idx - last1
    let a0 = if d0 < 0 { -d0 } else { d0 }
    let a1 = if d1 < 0 { -d1 } else { d1 }
    if a0 <= a1 {
      let z = zigzag32(d0)
      push_varint_u32(out, (z << 1) | 0U)
      last0 = idx
    } else {
      let z = zigzag32(d1)
      push_varint_u32(out, (z << 1) | 1U)
      last1 = idx
    }
  }
  // 4-byte zero baseline trailer
  out.push(b'\x00')
  out.push(b'\x00')
  out.push(b'\x00')
  out.push(b'\x00')
  Ok(Bytes::from_array(out))
}

///|
/// Decodes an audited meshopt `INDICES` (`0xD1`) or `TRIANGLES` (`0xE1`) stream (`SWB4-044`).
pub fn decode_meshopt_index_buffer(
  encoded : Bytes,
  count : Int,
  byte_stride : Int,
  mode : V4MeshoptMode,
) -> Result[FixedArray[Byte], V4GlbError] {
  if count <= 0 || (byte_stride != 2 && byte_stride != 4) {
    return Err(
      V4GlbError::MeshoptDecodeFailed(
        "invalid meshopt index params count=\{count} stride=\{byte_stride}",
      ),
    )
  }
  if byte_stride > V4_MAX_DECOMPRESSED_VIEW_BYTES / count {
    return Err(
      V4GlbError::ArithmeticOverflow("meshopt index output exceeds cap"),
    )
  }
  let expected_hdr = match mode {
    Indices => 0xD1
    Triangles => {
      if count % 3 != 0 {
        return Err(
          V4GlbError::MeshoptDecodeFailed(
            "TRIANGLES mode count \{count} not divisible by 3",
          ),
        )
      }
      0xE1
    }
    Attributes =>
      return Err(
        V4GlbError::MeshoptDecodeFailed(
          "use decode_meshopt_vertex_buffer for ATTRIBUTES mode",
        ),
      )
  }
  if encoded.length() < 5 {
    return Err(V4GlbError::MeshoptDecodeFailed("truncated index stream"))
  }
  let header = encoded[0].to_int() & 0xFF
  if header != expected_hdr {
    return Err(
      V4GlbError::MeshoptDecodeFailed(
        "unexpected meshopt index header \{header} (expected \{expected_hdr})",
      ),
    )
  }
  let tail_off = encoded.length() - 4
  let baseline = read_u32_le(encoded, tail_off).reinterpret_as_int()
  let dst : FixedArray[Byte] = FixedArray::make(count * byte_stride, b'\x00')
  let mut last0 = baseline
  let mut last1 = baseline
  let mut cursor = 1
  for i = 0; i < count; i = i + 1 {
    let (v, next_cursor) = match read_varint_u32(encoded, cursor, tail_off) {
      Ok(pair) => pair
      Err(e) => return Err(e)
    }
    cursor = next_cursor
    let op = (v & 1U).reinterpret_as_int()
    let delta = unzigzag32(v >> 1)
    let val = if op == 0 {
      last0 = last0 + delta
      last0
    } else {
      last1 = last1 + delta
      last1
    }
    if val < 0 {
      return Err(
        V4GlbError::MeshoptDecodeFailed("negative decoded index \{val}"),
      )
    }
    if byte_stride == 2 {
      if val > 65535 {
        return Err(
          V4GlbError::MeshoptDecodeFailed("decoded u16 index \{val} overflow"),
        )
      }
      write_u16_le(dst, i * 2, val)
    } else {
      write_u32_le(dst, i * 4, val.reinterpret_as_uint())
    }
  }
  if cursor != tail_off {
    return Err(
      V4GlbError::MeshoptDecodeFailed(
        "index stream trailing byte mismatch (\{cursor} != \{tail_off})",
      ),
    )
  }
  Ok(dst)
}

///|
fn apply_meshopt_filter(
  buf : FixedArray[Byte],
  count : Int,
  byte_stride : Int,
  filter : V4MeshoptFilter,
) -> Result[Unit, V4GlbError] {
  match filter {
    FilterNone => Ok(())
    Octahedral => {
      if byte_stride != 4 && byte_stride != 8 {
        return Err(
          V4GlbError::MeshoptDecodeFailed(
            "OCTAHEDRAL filter requires stride 4 or 8",
          ),
        )
      }
      for i = 0; i < count; i = i + 1 {
        let base = i * byte_stride
        if byte_stride == 4 {
          let x0 = buf[base].to_int()
          let x = (if x0 >= 128 { x0 - 256 } else { x0 }).to_double()
          let y0 = buf[base + 1].to_int()
          let y = (if y0 >= 128 { y0 - 256 } else { y0 }).to_double()
          let one0 = buf[base + 2].to_int()
          let one = (if one0 >= 128 { one0 - 256 } else { one0 }).to_double()
          let ax = if x < 0.0 { -x } else { x }
          let ay = if y < 0.0 { -y } else { y }
          let z = one - ax - ay
          let t = if z < 0.0 { -z } else { 0.0 }
          let nx = x + (if x >= 0.0 { -t } else { t })
          let ny = y + (if y >= 0.0 { -t } else { t })
          let len = (nx * nx + ny * ny + z * z).sqrt()
          if len <= 0.0 || !double_is_finite(len) {
            return Err(
              V4GlbError::MeshoptDecodeFailed("degenerate octahedral normal"),
            )
          }
          let scale = 127.0 / len
          buf[base] = ((nx * scale).to_int() & 0xFF).to_byte()
          buf[base + 1] = ((ny * scale).to_int() & 0xFF).to_byte()
          buf[base + 2] = ((z * scale).to_int() & 0xFF).to_byte()
        } else {
          let x = read_i16_le(Bytes::from_array(buf), base).to_double()
          let y = read_i16_le(Bytes::from_array(buf), base + 2).to_double()
          let one = read_i16_le(Bytes::from_array(buf), base + 4).to_double()
          let ax = if x < 0.0 { -x } else { x }
          let ay = if y < 0.0 { -y } else { y }
          let z = one - ax - ay
          let t = if z < 0.0 { -z } else { 0.0 }
          let nx = x + (if x >= 0.0 { -t } else { t })
          let ny = y + (if y >= 0.0 { -t } else { t })
          let len = (nx * nx + ny * ny + z * z).sqrt()
          if len <= 0.0 || !double_is_finite(len) {
            return Err(
              V4GlbError::MeshoptDecodeFailed("degenerate octahedral normal"),
            )
          }
          let scale = 32767.0 / len
          write_u16_le(buf, base, (nx * scale).to_int() & 0xFFFF)
          write_u16_le(buf, base + 2, (ny * scale).to_int() & 0xFFFF)
          write_u16_le(buf, base + 4, (z * scale).to_int() & 0xFFFF)
        }
      }
      Ok(())
    }
    Quaternion => {
      if byte_stride != 8 {
        return Err(
          V4GlbError::MeshoptDecodeFailed("QUATERNION filter requires stride 8"),
        )
      }
      let snap = Bytes::from_array(buf)
      let inv_sqrt2 = 0.7071067811865476
      for i = 0; i < count; i = i + 1 {
        let base = i * 8
        let input0 = read_i16_le(snap, base).to_double()
        let input1 = read_i16_le(snap, base + 2).to_double()
        let input2 = read_i16_le(snap, base + 4).to_double()
        let input3 = read_i16_le(snap, base + 6)
        let qc = input3 & 3
        let scale_int = (input3 >> 2) | 3
        let scale = inv_sqrt2 / scale_int.to_double()
        let x = input0 * scale
        let y = input1 * scale
        let z = input2 * scale
        let rem = 1.0 - x * x - y * y - z * z
        let w = if rem > 0.0 { rem.sqrt() } else { 0.0 }
        let comps : FixedArray[Double] = FixedArray::make(4, 0.0)
        comps[(qc + 1) & 3] = x
        comps[(qc + 2) & 3] = y
        comps[(qc + 3) & 3] = z
        comps[qc] = w
        for c = 0; c < 4; c = c + 1 {
          write_u16_le(
            buf,
            base + c * 2,
            (comps[c] * 32767.0).to_int() & 0xFFFF,
          )
        }
      }
      Ok(())
    }
    Exponential => {
      if (byte_stride & 3) != 0 {
        return Err(
          V4GlbError::MeshoptDecodeFailed(
            "EXPONENTIAL filter requires stride multiple of 4",
          ),
        )
      }
      let snap = Bytes::from_array(buf)
      let words = count * (byte_stride / 4)
      for i = 0; i < words; i = i + 1 {
        let v = read_u32_le(snap, i * 4)
        let exp_raw = ((v >> 24) & 0xFFU).reinterpret_as_int()
        let exp = if exp_raw >= 128 { exp_raw - 256 } else { exp_raw }
        let mant_raw = (v & 0xFFFFFFU).reinterpret_as_int()
        let mant = if (mant_raw & 0x800000) != 0 {
          mant_raw - 16777216
        } else {
          mant_raw
        }
        let mut factor = 1.0
        if exp > 0 {
          for _e = 0; _e < exp; _e = _e + 1 {
            factor = factor * 2.0
          }
        } else if exp < 0 {
          for _e = 0; _e < -exp; _e = _e + 1 {
            factor = factor * 0.5
          }
        }
        let f = Float::from_double(mant.to_double() * factor)
        if !float_is_finite(f) {
          return Err(
            V4GlbError::NonFiniteFloat("EXPONENTIAL filter produced non-finite"),
          )
        }
        write_u32_le(buf, i * 4, f.reinterpret_as_uint())
      }
      Ok(())
    }
  }
}

///|
/// Decodes an `EXT_meshopt_compression` bufferView extension object into isolated
/// decompressed bytes, validating compressed source bounds and decompressed length cap (`SWB4-044`).
pub fn decode_meshopt_buffer_view(
  glb_bytes : Bytes,
  bin_offset : Int,
  declared_buf_len : Int,
  declared_view_len : Int,
  ext_obj : Map[String, Json],
) -> Result[Bytes, V4GlbError] {
  let src_buf = match ext_obj.get("buffer") {
    Some(Number(n, ..)) => n.to_int()
    _ => -1
  }
  if src_buf != 0 {
    return Err(
      V4GlbError::MeshoptDecodeFailed(
        "EXT_meshopt_compression.buffer must reference embedded BIN buffer 0",
      ),
    )
  }
  let src_off = match ext_obj.get("byteOffset") {
    Some(Number(n, ..)) => n.to_int()
    None => 0
    _ =>
      return Err(
        V4GlbError::MeshoptDecodeFailed("invalid meshopt byteOffset"),
      )
  }
  let src_len = match ext_obj.get("byteLength") {
    Some(Number(n, ..)) => n.to_int()
    _ =>
      return Err(
        V4GlbError::MeshoptDecodeFailed("missing meshopt byteLength"),
      )
  }
  let stride = match ext_obj.get("byteStride") {
    Some(Number(n, ..)) => n.to_int()
    _ =>
      return Err(
        V4GlbError::MeshoptDecodeFailed("missing meshopt byteStride"),
      )
  }
  let count = match ext_obj.get("count") {
    Some(Number(n, ..)) => n.to_int()
    _ =>
      return Err(V4GlbError::MeshoptDecodeFailed("missing meshopt count"))
  }
  let mode = match ext_obj.get("mode") {
    Some(String("ATTRIBUTES")) => V4MeshoptMode::Attributes
    Some(String("TRIANGLES")) => V4MeshoptMode::Triangles
    Some(String("INDICES")) => V4MeshoptMode::Indices
    _ =>
      return Err(
        V4GlbError::MeshoptDecodeFailed("unsupported meshopt mode"),
      )
  }
  let filter = match ext_obj.get("filter") {
    None | Some(String("NONE")) => V4MeshoptFilter::FilterNone
    Some(String("OCTAHEDRAL")) => V4MeshoptFilter::Octahedral
    Some(String("QUATERNION")) => V4MeshoptFilter::Quaternion
    Some(String("EXPONENTIAL")) => V4MeshoptFilter::Exponential
    _ =>
      return Err(
        V4GlbError::MeshoptDecodeFailed("unsupported meshopt filter"),
      )
  }
  if !v4_buffer_view_fits(declared_buf_len, src_off, src_len) {
    return Err(
      V4GlbError::OutOfBounds(
        "meshopt compressed slice [\{src_off}, +\{src_len}) exceeds BIN buffer \{declared_buf_len}",
      ),
    )
  }
  if !v4_meshopt_decompressed_len_valid(
      count,
      stride,
      declared_view_len,
      V4_MAX_DECOMPRESSED_VIEW_BYTES,
    ) {
    return Err(
      V4GlbError::ArithmeticOverflow(
        "meshopt decompressed size count=\{count}*stride=\{stride} invalid for view_len=\{declared_view_len}",
      ),
    )
  }
  let compressed = glb_bytes[bin_offset + src_off:bin_offset + src_off + src_len].to_owned()
  let decoded_arr = match mode {
    Attributes =>
      match decode_meshopt_vertex_buffer(compressed, count, stride) {
        Ok(arr) => arr
        Err(e) => return Err(e)
      }
    Indices | Triangles =>
      match decode_meshopt_index_buffer(compressed, count, stride, mode) {
        Ok(arr) => arr
        Err(e) => return Err(e)
      }
  }
  match apply_meshopt_filter(decoded_arr, count, stride, filter) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  Ok(Bytes::from_array(decoded_arr))
}
