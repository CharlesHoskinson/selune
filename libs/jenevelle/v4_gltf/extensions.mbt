///|
/// Required extension support matrix (`SWB4-044`) and audited pure-MoonBit
/// `EXT_meshopt_compression` codec conforming to the upstream `zeux/meshoptimizer`
/// specification (`vertexcodec` v0/v1, `indexcodec` `TRIANGLES` v0/v1 and
/// `INDICES` v0/v1, and `OCTAHEDRAL`/`QUATERNION`/`EXPONENTIAL`/`COLOR` filters).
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
  let u = delta & 0xFF
  let s = if (u & 0x80) != 0 { 0xFF } else { 0 }
  ((u << 1) ^ s) & 0xFF
}

///|
fn unzigzag8(v : Int) -> Int {
  let u = v & 0xFF
  let s = if (u & 1) != 0 { 0xFF } else { 0 }
  ((u >> 1) ^ s) & 0xFF
}

///|
fn unzigzag16(v : Int) -> Int {
  let u = v & 0xFFFF
  let s = if (u & 1) != 0 { 0xFFFF } else { 0 }
  ((u >> 1) ^ s) & 0xFFFF
}

///|
fn rotate_u32(v : UInt, r : Int) -> UInt {
  let rr = r & 31
  if rr == 0 {
    v
  } else {
    (v << rr) | (v >> (32 - rr))
  }
}

///|
fn meshopt_vertex_block_size(byte_stride : Int) -> Int {
  let aligned = (8192 / byte_stride) & -16
  let clamped = if aligned > 256 { 256 } else { aligned }
  if clamped < 16 {
    16
  } else {
    clamped
  }
}

///|
fn push_vbyte_u32(out : Array[Byte], value : UInt) -> Unit {
  let mut v = value
  while v >= 0x80U {
    out.push(((v & 0x7FU) | 0x80U).to_byte())
    v = v >> 7
  }
  out.push((v & 0x7FU).to_byte())
}

///|
fn decode_vbyte_u32(
  src : Bytes,
  cursor : Int,
  limit : Int,
) -> Result[(UInt, Int), V4GlbError] {
  if cursor >= limit {
    return Err(V4GlbError::MeshoptDecodeFailed("truncated varint"))
  }
  let lead = src[cursor].to_uint() & 0xFFU
  let mut pos = cursor + 1
  if lead < 128U {
    return Ok((lead, pos))
  }
  let mut result = lead & 127U
  let mut shift = 7
  for _i = 0; _i < 4; _i = _i + 1 {
    if pos >= limit {
      return Err(V4GlbError::MeshoptDecodeFailed("truncated varint"))
    }
    let group = src[pos].to_uint() & 0xFFU
    pos = pos + 1
    result = result | ((group & 127U) << shift)
    shift = shift + 7
    if group < 128U {
      return Ok((result, pos))
    }
  }
  Ok((result, pos))
}

///|
fn encode_delta_index_u32(out : Array[Byte], index : UInt, last : UInt) -> Unit {
  let d = index - last
  let sign_mask = if (d & 0x80000000U) != 0U { 0xFFFFFFFFU } else { 0U }
  let v = (d << 1) ^ sign_mask
  push_vbyte_u32(out, v)
}

///|
fn decode_delta_index_u32(
  src : Bytes,
  cursor : Int,
  limit : Int,
  last : UInt,
) -> Result[(UInt, Int), V4GlbError] {
  let (v, next_pos) = match decode_vbyte_u32(src, cursor, limit) {
    Ok(pair) => pair
    Err(e) => return Err(e)
  }
  let sign_mask = if (v & 1U) != 0U { 0xFFFFFFFFU } else { 0U }
  let d = (v >> 1) ^ sign_mask
  Ok((last + d, next_pos))
}

///|
/// Decodes one 16-byte group per upstream `meshoptimizer` `decodeBytesGroup`.
/// - `bits == 0`: 16 zero bytes
/// - `bits == 1`: 2-byte bitmask (LSB-first per byte) with literal byte on bit `1`
/// - `bits == 2`: 4-byte 2-bit MSB-first codes with literal escape on `3`
/// - `bits == 4`: 8-byte 4-bit MSB-first codes with literal escape on `15`
/// - `bits == 8`: 16 literal bytes
fn decode_bytes_group(
  src : Bytes,
  cursor : Int,
  data_end : Int,
  dst : FixedArray[Int],
  dst_off : Int,
  bits : Int,
) -> Result[Int, V4GlbError] {
  match bits {
    0 => {
      for i = 0; i < 16; i = i + 1 {
        dst[dst_off + i] = 0
      }
      Ok(cursor)
    }
    1 => {
      if data_end - cursor < 2 {
        return Err(
          V4GlbError::MeshoptDecodeFailed("truncated 1-bit vertex group"),
        )
      }
      let mut data_var = cursor + 2
      for bi = 0; bi < 2; bi = bi + 1 {
        let byte = src[cursor + bi].to_int() & 0xFF
        for bit = 0; bit < 8; bit = bit + 1 {
          let enc = (byte >> bit) & 1
          if enc == 1 {
            if data_var >= data_end {
              return Err(
                V4GlbError::MeshoptDecodeFailed(
                  "truncated 1-bit escape literal",
                ),
              )
            }
            dst[dst_off + bi * 8 + bit] = src[data_var].to_int() & 0xFF
            data_var = data_var + 1
          } else {
            dst[dst_off + bi * 8 + bit] = 0
          }
        }
      }
      Ok(data_var)
    }
    2 => {
      if data_end - cursor < 4 {
        return Err(
          V4GlbError::MeshoptDecodeFailed("truncated 2-bit vertex group"),
        )
      }
      let mut data_var = cursor + 4
      for bi = 0; bi < 4; bi = bi + 1 {
        let byte = src[cursor + bi].to_int() & 0xFF
        for slot = 0; slot < 4; slot = slot + 1 {
          let enc = (byte >> (6 - slot * 2)) & 3
          if enc == 3 {
            if data_var >= data_end {
              return Err(
                V4GlbError::MeshoptDecodeFailed(
                  "truncated 2-bit escape literal",
                ),
              )
            }
            dst[dst_off + bi * 4 + slot] = src[data_var].to_int() & 0xFF
            data_var = data_var + 1
          } else {
            dst[dst_off + bi * 4 + slot] = enc
          }
        }
      }
      Ok(data_var)
    }
    4 => {
      if data_end - cursor < 8 {
        return Err(
          V4GlbError::MeshoptDecodeFailed("truncated 4-bit vertex group"),
        )
      }
      let mut data_var = cursor + 8
      for bi = 0; bi < 8; bi = bi + 1 {
        let byte = src[cursor + bi].to_int() & 0xFF
        let hi = (byte >> 4) & 15
        if hi == 15 {
          if data_var >= data_end {
            return Err(
              V4GlbError::MeshoptDecodeFailed("truncated 4-bit escape literal"),
            )
          }
          dst[dst_off + bi * 2] = src[data_var].to_int() & 0xFF
          data_var = data_var + 1
        } else {
          dst[dst_off + bi * 2] = hi
        }
        let lo = byte & 15
        if lo == 15 {
          if data_var >= data_end {
            return Err(
              V4GlbError::MeshoptDecodeFailed("truncated 4-bit escape literal"),
            )
          }
          dst[dst_off + bi * 2 + 1] = src[data_var].to_int() & 0xFF
          data_var = data_var + 1
        } else {
          dst[dst_off + bi * 2 + 1] = lo
        }
      }
      Ok(data_var)
    }
    8 => {
      if data_end - cursor < 16 {
        return Err(
          V4GlbError::MeshoptDecodeFailed("truncated 8-bit vertex group"),
        )
      }
      for i = 0; i < 16; i = i + 1 {
        dst[dst_off + i] = src[cursor + i].to_int() & 0xFF
      }
      Ok(cursor + 16)
    }
    _ => Err(V4GlbError::MeshoptDecodeFailed("unexpected group bit width"))
  }
}

///|
fn decode_bytes_plane(
  src : Bytes,
  cursor : Int,
  data_end : Int,
  dst : FixedArray[Int],
  dst_off : Int,
  aligned_n : Int,
  bit_table : FixedArray[Int],
) -> Result[Int, V4GlbError] {
  let group_count = aligned_n / 16
  let header_size = (group_count + 3) / 4
  if data_end - cursor < header_size {
    return Err(
      V4GlbError::MeshoptDecodeFailed("truncated vertex plane headers"),
    )
  }
  let hdr_start = cursor
  let mut cur = cursor + header_size
  for g = 0; g < group_count; g = g + 1 {
    if data_end - cur < 24 {
      return Err(
        V4GlbError::MeshoptDecodeFailed(
          "truncated vertex group payload (below 24-byte decode limit)",
        ),
      )
    }
    let hb = src[hdr_start + g / 4].to_int() & 0xFF
    let bitsk = (hb >> ((g % 4) * 2)) & 3
    let next_cur = match
      decode_bytes_group(src, cur, data_end, dst, dst_off + g * 16, bit_table[bitsk]) {
      Ok(p) => p
      Err(e) => return Err(e)
    }
    cur = next_cur
  }
  Ok(cur)
}

///|
/// Encodes raw interleaved vertex bytes into the upstream `meshoptimizer` v0
/// (`0xA0`) format (`SWB4-044`), bit-compatible with `meshopt_decodeVertexBuffer`.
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
    ) ||
    raw.length() != vertex_count * byte_stride {
    return Err(
      V4GlbError::MeshoptDecodeFailed("raw vertex buffer size mismatch"),
    )
  }
  let out : Array[Byte] = []
  out.push(b'\xA0')
  let block_cap = meshopt_vertex_block_size(byte_stride)
  // Upstream v0 initializes last_vertex from vertex 0 stored in the trailer
  let last_vertex : FixedArray[Int] = FixedArray::make(byte_stride, 0)
  for col = 0; col < byte_stride; col = col + 1 {
    last_vertex[col] = raw[col].to_int() & 0xFF
  }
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
        let mut all_zero = true
        let mut esc2 = 0
        let mut esc4 = 0
        for j = 0; j < 16; j = j + 1 {
          let v = col_vals[g * 16 + j]
          if v != 0 {
            all_zero = false
          }
          if v >= 3 {
            esc2 = esc2 + 1
          }
          if v >= 15 {
            esc4 = esc4 + 1
          }
        }
        let cost2 = 4 + esc2
        let cost4 = 8 + esc4
        modes[g] = if all_zero {
          0
        } else if cost2 <= cost4 && cost2 < 16 {
          1
        } else if cost4 < 16 {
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
          1 => {
            let lits : Array[Byte] = []
            for p = 0; p < 4; p = p + 1 {
              let mut packed = 0
              for s = 0; s < 4; s = s + 1 {
                let v = col_vals[base + p * 4 + s]
                let code = if v >= 3 {
                  lits.push((v & 0xFF).to_byte())
                  3
                } else {
                  v
                }
                packed = packed | (code << (6 - s * 2))
              }
              out.push((packed & 0xFF).to_byte())
            }
            for k = 0; k < lits.length(); k = k + 1 {
              out.push(lits[k])
            }
          }
          2 => {
            let lits : Array[Byte] = []
            for p = 0; p < 8; p = p + 1 {
              let v0 = col_vals[base + p * 2]
              let hi = if v0 >= 15 {
                lits.push((v0 & 0xFF).to_byte())
                15
              } else {
                v0
              }
              let v1 = col_vals[base + p * 2 + 1]
              let lo = if v1 >= 15 {
                lits.push((v1 & 0xFF).to_byte())
                15
              } else {
                v1
              }
              out.push(((hi << 4) | lo).to_byte())
            }
            for k = 0; k < lits.length(); k = k + 1 {
              out.push(lits[k])
            }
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
  // Upstream v0 trailer: max(byte_stride, 32) bytes, with initial vertex 0 in the last byte_stride bytes
  let tail_pad = if byte_stride < 32 { 32 - byte_stride } else { 0 }
  for _p = 0; _p < tail_pad; _p = _p + 1 {
    out.push(b'\x00')
  }
  for col = 0; col < byte_stride; col = col + 1 {
    out.push(raw[col])
  }
  Ok(Bytes::from_array(out))
}

///|
/// Decodes an upstream `zeux/meshoptimizer` vertex attribute buffer (`0xA0` v0 or
/// `0xA1` v1) with full bounds verification and exact trailer alignment (`SWB4-044`).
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
  let data_end = encoded.length()
  if data_end < 1 {
    return Err(V4GlbError::MeshoptDecodeFailed("truncated vertex stream"))
  }
  let header = encoded[0].to_int() & 0xFF
  if (header & 0xF0) != 0xA0 {
    return Err(
      V4GlbError::MeshoptDecodeFailed(
        "unsupported meshopt vertex header \{header}",
      ),
    )
  }
  let version = header & 0x0F
  if version > 1 {
    return Err(
      V4GlbError::MeshoptDecodeFailed(
        "unsupported meshopt vertex version \{version}",
      ),
    )
  }
  let tail_size = byte_stride + (if version == 0 { 0 } else { byte_stride / 4 })
  let tail_size_min = if version == 0 { 32 } else { 24 }
  let tail_size_pad = if tail_size < tail_size_min {
    tail_size_min
  } else {
    tail_size
  }
  if data_end - 1 < tail_size_pad {
    return Err(
      V4GlbError::MeshoptDecodeFailed("truncated vertex stream trailer"),
    )
  }
  let tail_off = data_end - tail_size
  let last_vertex : FixedArray[Int] = FixedArray::make(byte_stride, 0)
  for k = 0; k < byte_stride; k = k + 1 {
    last_vertex[k] = encoded[tail_off + k].to_int() & 0xFF
  }
  let channels_off = tail_off + byte_stride
  let dst : FixedArray[Byte] = FixedArray::make(
    vertex_count * byte_stride,
    b'\x00',
  )
  let bits_v0 : FixedArray[Int] = [0, 2, 4, 8]
  let bits_v1_0 : FixedArray[Int] = [0, 1, 2, 4]
  let bits_v1_1 : FixedArray[Int] = [1, 2, 4, 8]
  let block_cap = meshopt_vertex_block_size(byte_stride)
  let mut cursor = 1
  let mut v_off = 0
  while v_off < vertex_count {
    let rem = vertex_count - v_off
    let block_n = if rem > block_cap { block_cap } else { rem }
    let aligned_n = (block_n + 15) & -16
    let control_size = if version == 0 { 0 } else { byte_stride / 4 }
    if data_end - cursor < control_size {
      return Err(
        V4GlbError::MeshoptDecodeFailed("truncated v1 vertex control bytes"),
      )
    }
    let ctrl_start = cursor
    cursor = cursor + control_size
    let quad_buf : FixedArray[Int] = FixedArray::make(aligned_n * 4, 0)
    for k = 0; k < byte_stride; k = k + 4 {
      let ctrl_byte = if version == 0 {
        0
      } else {
        encoded[ctrl_start + k / 4].to_int() & 0xFF
      }
      for j = 0; j < 4; j = j + 1 {
        let ctrl = (ctrl_byte >> (j * 2)) & 3
        let plane_off = j * aligned_n
        if ctrl == 3 {
          if data_end - cursor < block_n {
            return Err(
              V4GlbError::MeshoptDecodeFailed("truncated v1 literal column"),
            )
          }
          for i = 0; i < block_n; i = i + 1 {
            quad_buf[plane_off + i] = encoded[cursor + i].to_int() & 0xFF
          }
          cursor = cursor + block_n
        } else if ctrl == 2 {
          for i = 0; i < block_n; i = i + 1 {
            quad_buf[plane_off + i] = 0
          }
        } else {
          let table = if version == 0 {
            bits_v0
          } else if ctrl == 0 {
            bits_v1_0
          } else {
            bits_v1_1
          }
          let next_cur = match
            decode_bytes_plane(
              encoded, cursor, data_end, quad_buf, plane_off, aligned_n, table,
            ) {
            Ok(p) => p
            Err(e) => return Err(e)
          }
          cursor = next_cur
        }
      }
      let channel = if version == 0 {
        0
      } else {
        encoded[channels_off + k / 4].to_int() & 0xFF
      }
      match channel & 3 {
        0 =>
          // 1-byte zigzag delta
          for c = 0; c < 4; c = c + 1 {
            let mut p = last_vertex[k + c]
            let plane_off = c * aligned_n
            for i = 0; i < block_n; i = i + 1 {
              let v = (unzigzag8(quad_buf[plane_off + i]) + p) & 0xFF
              dst[(v_off + i) * byte_stride + k + c] = v.to_byte()
              p = v
            }
          }
        1 =>
          // 2-byte u16 zigzag delta
          for c = 0; c < 4; c = c + 2 {
            let mut p = last_vertex[k + c] | (last_vertex[k + c + 1] << 8)
            let p0 = c * aligned_n
            let p1 = (c + 1) * aligned_n
            for i = 0; i < block_n; i = i + 1 {
              let raw16 = quad_buf[p0 + i] | (quad_buf[p1 + i] << 8)
              let v = (unzigzag16(raw16) + p) & 0xFFFF
              dst[(v_off + i) * byte_stride + k + c] = (v & 0xFF).to_byte()
              dst[(v_off + i) * byte_stride + k + c + 1] = ((v >> 8) & 0xFF).to_byte()
              p = v
            }
          }
        2 => {
          // 4-byte u32 rotate + XOR
          let rot = (32 - (channel >> 4)) & 31
          let mut p = last_vertex[k].reinterpret_as_uint() |
            (last_vertex[k + 1].reinterpret_as_uint() << 8) |
            (last_vertex[k + 2].reinterpret_as_uint() << 16) |
            (last_vertex[k + 3].reinterpret_as_uint() << 24)
          let p0 = 0
          let p1 = aligned_n
          let p2 = 2 * aligned_n
          let p3 = 3 * aligned_n
          for i = 0; i < block_n; i = i + 1 {
            let raw32 = quad_buf[p0 + i].reinterpret_as_uint() |
              (quad_buf[p1 + i].reinterpret_as_uint() << 8) |
              (quad_buf[p2 + i].reinterpret_as_uint() << 16) |
              (quad_buf[p3 + i].reinterpret_as_uint() << 24)
            let v = rotate_u32(raw32, rot) ^ p
            write_u32_le(dst, (v_off + i) * byte_stride + k, v)
            p = v
          }
        }
        _ =>
          return Err(
            V4GlbError::MeshoptDecodeFailed(
              "invalid v1 vertex channel mode \{channel}",
            ),
          )
      }
    }
    // Update last_vertex from final vertex of decoded block
    let last_base = (v_off + block_n - 1) * byte_stride
    for k = 0; k < byte_stride; k = k + 1 {
      last_vertex[k] = dst[last_base + k].to_int() & 0xFF
    }
    v_off = v_off + block_n
  }
  let expected_end = data_end - tail_size_pad
  if cursor != expected_end {
    return Err(
      V4GlbError::MeshoptDecodeFailed(
        "vertex stream trailing byte mismatch (\{cursor} != \{expected_end})",
      ),
    )
  }
  Ok(dst)
}

///|
/// Encodes index bytes (`byte_stride` 2 or 4) in upstream `meshoptimizer` `INDICES`
/// (`0xD1`) or `TRIANGLES` (`0xE1`) format (`SWB4-044`), bit-compatible with
/// `meshopt_decodeIndexSequence` and `meshopt_decodeIndexBuffer`.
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
    ) ||
    raw.length() != count * byte_stride {
    return Err(
      V4GlbError::MeshoptDecodeFailed("raw index buffer size mismatch"),
    )
  }
  match mode {
    Attributes =>
      Err(
        V4GlbError::MeshoptDecodeFailed(
          "use encode_meshopt_vertex_buffer for ATTRIBUTES mode",
        ),
      )
    Indices => {
      let out : Array[Byte] = [b'\xD1']
      let mut last0 = 0U
      let mut last1 = 0U
      for i = 0; i < count; i = i + 1 {
        let idx = if byte_stride == 2 {
          read_u16_le(raw, i * 2).reinterpret_as_uint()
        } else {
          read_u32_le(raw, i * 4)
        }
        let d0 = idx - last0
        let d1 = idx - last1
        let s0 = d0.reinterpret_as_int()
        let s1 = d1.reinterpret_as_int()
        let a0 = if s0 < 0 { -s0 } else { s0 }
        let a1 = if s1 < 0 { -s1 } else { s1 }
        if a0 <= a1 {
          let sign_mask = if (d0 & 0x80000000U) != 0U { 0xFFFFFFFFU } else { 0U }
          let z = (d0 << 1) ^ sign_mask
          push_vbyte_u32(out, (z << 1) | 0U)
          last0 = idx
        } else {
          let sign_mask = if (d1 & 0x80000000U) != 0U { 0xFFFFFFFFU } else { 0U }
          let z = (d1 << 1) ^ sign_mask
          push_vbyte_u32(out, (z << 1) | 1U)
          last1 = idx
        }
      }
      // Upstream 4-byte zero trailer
      out.push(b'\x00')
      out.push(b'\x00')
      out.push(b'\x00')
      out.push(b'\x00')
      Ok(Bytes::from_array(out))
    }
    Triangles => {
      if count % 3 != 0 {
        return Err(
          V4GlbError::MeshoptDecodeFailed(
            "TRIANGLES mode count \{count} not divisible by 3",
          ),
        )
      }
      // Valid upstream 0xE1 encoding: header 0xE1, 1 code byte per triangle (0xFF slow path),
      // data stream (codeaux=0xFF + 3 delta-coded indices per triangle), 16-byte codeaux table.
      let tri_count = count / 3
      let out : Array[Byte] = [b'\xE1']
      for _t = 0; _t < tri_count; _t = _t + 1 {
        out.push(b'\xFF')
      }
      let mut last = 0U
      for t = 0; t < tri_count; t = t + 1 {
        out.push(b'\xFF')
        for k = 0; k < 3; k = k + 1 {
          let idx = if byte_stride == 2 {
            read_u16_le(raw, (t * 3 + k) * 2).reinterpret_as_uint()
          } else {
            read_u32_le(raw, (t * 3 + k) * 4)
          }
          encode_delta_index_u32(out, idx, last)
          last = idx
        }
      }
      // 16-byte codeaux table
      for _k = 0; _k < 16; _k = _k + 1 {
        out.push(b'\x00')
      }
      Ok(Bytes::from_array(out))
    }
  }
}

///|
fn write_decoded_index(
  dst : FixedArray[Byte],
  elem_index : Int,
  byte_stride : Int,
  val : UInt,
) -> Unit {
  if byte_stride == 2 {
    write_u16_le(dst, elem_index * 2, (val & 0xFFFFU).reinterpret_as_int())
  } else {
    write_u32_le(dst, elem_index * 4, val)
  }
}

///|
/// Decodes an upstream `zeux/meshoptimizer` `TRIANGLES` (`0xE0`/`0xE1`,
/// `meshopt_decodeIndexBuffer`) or `INDICES` (`0xD0`/`0xD1`,
/// `meshopt_decodeIndexSequence`) stream (`SWB4-044`).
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
  match mode {
    Attributes =>
      Err(
        V4GlbError::MeshoptDecodeFailed(
          "use decode_meshopt_vertex_buffer for ATTRIBUTES mode",
        ),
      )
    Indices => {
      if encoded.length() < 1 + count + 4 {
        return Err(
          V4GlbError::MeshoptDecodeFailed("truncated index sequence stream"),
        )
      }
      let header = encoded[0].to_int() & 0xFF
      if (header & 0xF0) != 0xD0 {
        return Err(
          V4GlbError::MeshoptDecodeFailed(
            "unexpected meshopt index sequence header \{header}",
          ),
        )
      }
      let version = header & 0x0F
      if version > 1 {
        return Err(
          V4GlbError::MeshoptDecodeFailed(
            "unsupported meshopt index sequence version \{version}",
          ),
        )
      }
      let data_safe_end = encoded.length() - 4
      let dst : FixedArray[Byte] = FixedArray::make(count * byte_stride, b'\x00')
      let last : FixedArray[UInt] = [0U, 0U]
      let mut cursor = 1
      for i = 0; i < count; i = i + 1 {
        if cursor >= data_safe_end {
          return Err(
            V4GlbError::MeshoptDecodeFailed(
              "truncated index sequence element \{i}",
            ),
          )
        }
        let (v_raw, next_cursor) = match
          decode_vbyte_u32(encoded, cursor, encoded.length()) {
          Ok(pair) => pair
          Err(e) => return Err(e)
        }
        cursor = next_cursor
        let current = (v_raw & 1U).reinterpret_as_int()
        let v = v_raw >> 1
        let sign_mask = if (v & 1U) != 0U { 0xFFFFFFFFU } else { 0U }
        let d = (v >> 1) ^ sign_mask
        let index = last[current] + d
        last[current] = index
        write_decoded_index(dst, i, byte_stride, index)
      }
      if cursor != data_safe_end {
        return Err(
          V4GlbError::MeshoptDecodeFailed(
            "index sequence trailing byte mismatch (\{cursor} != \{data_safe_end})",
          ),
        )
      }
      Ok(dst)
    }
    Triangles => {
      if count % 3 != 0 {
        return Err(
          V4GlbError::MeshoptDecodeFailed(
            "TRIANGLES mode count \{count} not divisible by 3",
          ),
        )
      }
      let tri_count = count / 3
      if encoded.length() < 1 + tri_count + 16 {
        return Err(
          V4GlbError::MeshoptDecodeFailed("truncated triangle index stream"),
        )
      }
      let header = encoded[0].to_int() & 0xFF
      if (header & 0xF0) != 0xE0 {
        return Err(
          V4GlbError::MeshoptDecodeFailed(
            "unexpected meshopt triangle header \{header}",
          ),
        )
      }
      let version = header & 0x0F
      if version > 1 {
        return Err(
          V4GlbError::MeshoptDecodeFailed(
            "unsupported meshopt triangle version \{version}",
          ),
        )
      }
      let edge_fifo_a : FixedArray[UInt] = FixedArray::make(16, 0xFFFFFFFFU)
      let edge_fifo_b : FixedArray[UInt] = FixedArray::make(16, 0xFFFFFFFFU)
      let vertex_fifo : FixedArray[UInt] = FixedArray::make(16, 0xFFFFFFFFU)
      let mut edge_off = 0
      let mut vert_off = 0
      let mut next = 0U
      let mut last = 0U
      let fecmax = if version >= 1 { 13 } else { 15 }

      let code_end = 1 + tri_count
      let mut data_pos = code_end
      let data_safe_end = encoded.length() - 16
      let dst : FixedArray[Byte] = FixedArray::make(count * byte_stride, b'\x00')

      for t = 0; t < tri_count; t = t + 1 {
        let codetri = encoded[1 + t].to_int() & 0xFF
        if codetri < 0xF0 {
          let fe = codetri >> 4
          let eidx = (edge_off - 1 - fe) & 15
          let a = edge_fifo_a[eidx]
          let b = edge_fifo_b[eidx]
          let fec = codetri & 15
          let c = if fec < fecmax {
            let cf = vertex_fifo[(vert_off - 1 - fec) & 15]
            let c_val = if fec == 0 { next } else { cf }
            let fec0 = if fec == 0 { 1 } else { 0 }
            next = next + fec0.reinterpret_as_uint()
            vertex_fifo[vert_off] = c_val
            vert_off = (vert_off + fec0) & 15
            c_val
          } else {
            if data_pos > data_safe_end {
              return Err(
                V4GlbError::MeshoptDecodeFailed(
                  "truncated triangle index data at tri \{t}",
                ),
              )
            }
            let c_val = if fec != 15 {
              let delta = (fec * 2 - 27).reinterpret_as_uint()
              last + delta
            } else {
              let (dec_v, np) = match
                decode_delta_index_u32(encoded, data_pos, encoded.length(), last) {
                Ok(pair) => pair
                Err(e) => return Err(e)
              }
              data_pos = np
              dec_v
            }
            last = c_val
            vertex_fifo[vert_off] = c_val
            vert_off = (vert_off + 1) & 15
            c_val
          }
          edge_fifo_a[edge_off] = c
          edge_fifo_b[edge_off] = b
          edge_off = (edge_off + 1) & 15
          edge_fifo_a[edge_off] = a
          edge_fifo_b[edge_off] = c
          edge_off = (edge_off + 1) & 15
          write_decoded_index(dst, t * 3, byte_stride, a)
          write_decoded_index(dst, t * 3 + 1, byte_stride, b)
          write_decoded_index(dst, t * 3 + 2, byte_stride, c)
        } else if codetri < 0xFE {
          let codeaux = encoded[data_safe_end + (codetri & 15)].to_int() & 0xFF
          let feb = codeaux >> 4
          let fec = codeaux & 15
          let a = next
          next = next + 1U
          let bf = vertex_fifo[(vert_off - feb) & 15]
          let b = if feb == 0 { next } else { bf }
          let feb0 = if feb == 0 { 1 } else { 0 }
          next = next + feb0.reinterpret_as_uint()
          let cf = vertex_fifo[(vert_off - fec) & 15]
          let c = if fec == 0 { next } else { cf }
          let fec0 = if fec == 0 { 1 } else { 0 }
          next = next + fec0.reinterpret_as_uint()

          write_decoded_index(dst, t * 3, byte_stride, a)
          write_decoded_index(dst, t * 3 + 1, byte_stride, b)
          write_decoded_index(dst, t * 3 + 2, byte_stride, c)

          vertex_fifo[vert_off] = a
          vert_off = (vert_off + 1) & 15
          vertex_fifo[vert_off] = b
          vert_off = (vert_off + feb0) & 15
          vertex_fifo[vert_off] = c
          vert_off = (vert_off + fec0) & 15

          edge_fifo_a[edge_off] = b
          edge_fifo_b[edge_off] = a
          edge_off = (edge_off + 1) & 15
          edge_fifo_a[edge_off] = c
          edge_fifo_b[edge_off] = b
          edge_off = (edge_off + 1) & 15
          edge_fifo_a[edge_off] = a
          edge_fifo_b[edge_off] = c
          edge_off = (edge_off + 1) & 15
        } else {
          if data_pos >= data_safe_end {
            return Err(
              V4GlbError::MeshoptDecodeFailed(
                "truncated slow-path triangle data at tri \{t}",
              ),
            )
          }
          let codeaux = encoded[data_pos].to_int() & 0xFF
          data_pos = data_pos + 1
          let fea = if codetri == 0xFE { 0 } else { 15 }
          let feb = codeaux >> 4
          let fec = codeaux & 15
          if codeaux == 0 {
            next = 0U
          }
          let mut a = if fea == 0 {
            let v = next
            next = next + 1U
            v
          } else {
            0U
          }
          let mut b = if feb == 0 {
            let v = next
            next = next + 1U
            v
          } else {
            vertex_fifo[(vert_off - feb) & 15]
          }
          let mut c = if fec == 0 {
            let v = next
            next = next + 1U
            v
          } else {
            vertex_fifo[(vert_off - fec) & 15]
          }
          if fea == 15 {
            let (v, np) = match
              decode_delta_index_u32(encoded, data_pos, encoded.length(), last) {
              Ok(pair) => pair
              Err(e) => return Err(e)
            }
            data_pos = np
            last = v
            a = v
          }
          if feb == 15 {
            let (v, np) = match
              decode_delta_index_u32(encoded, data_pos, encoded.length(), last) {
              Ok(pair) => pair
              Err(e) => return Err(e)
            }
            data_pos = np
            last = v
            b = v
          }
          if fec == 15 {
            let (v, np) = match
              decode_delta_index_u32(encoded, data_pos, encoded.length(), last) {
              Ok(pair) => pair
              Err(e) => return Err(e)
            }
            data_pos = np
            last = v
            c = v
          }
          write_decoded_index(dst, t * 3, byte_stride, a)
          write_decoded_index(dst, t * 3 + 1, byte_stride, b)
          write_decoded_index(dst, t * 3 + 2, byte_stride, c)

          vertex_fifo[vert_off] = a
          vert_off = (vert_off + 1) & 15
          let push_b = if feb == 0 || feb == 15 { 1 } else { 0 }
          vertex_fifo[vert_off] = b
          vert_off = (vert_off + push_b) & 15
          let push_c = if fec == 0 || fec == 15 { 1 } else { 0 }
          vertex_fifo[vert_off] = c
          vert_off = (vert_off + push_c) & 15

          edge_fifo_a[edge_off] = b
          edge_fifo_b[edge_off] = a
          edge_off = (edge_off + 1) & 15
          edge_fifo_a[edge_off] = c
          edge_fifo_b[edge_off] = b
          edge_off = (edge_off + 1) & 15
          edge_fifo_a[edge_off] = a
          edge_fifo_b[edge_off] = c
          edge_off = (edge_off + 1) & 15
        }
      }
      if data_pos != data_safe_end {
        return Err(
          V4GlbError::MeshoptDecodeFailed(
            "triangle stream trailing byte mismatch (\{data_pos} != \{data_safe_end})",
          ),
        )
      }
      Ok(dst)
    }
  }
}

///|
fn round_signed_f64_to_int(v : Double) -> Int {
  if v >= 0.0 {
    (v + 0.5).to_int()
  } else {
    (v - 0.5).to_int()
  }
}

///|
/// Applies upstream `zeux/meshoptimizer` vertex post-decode filters (`NONE`,
/// `OCTAHEDRAL`, `QUATERNION`, `EXPONENTIAL`, `COLOR`).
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
      let snap = Bytes::from_array(buf)
      for i = 0; i < count; i = i + 1 {
        let base = i * byte_stride
        if byte_stride == 4 {
          let x0 = snap[base].to_int() & 0xFF
          let x = (if x0 >= 128 { x0 - 256 } else { x0 }).to_double()
          let y0 = snap[base + 1].to_int() & 0xFF
          let y = (if y0 >= 128 { y0 - 256 } else { y0 }).to_double()
          let one0 = snap[base + 2].to_int() & 0xFF
          let one = (if one0 >= 128 { one0 - 256 } else { one0 }).to_double()
          let ax = if x < 0.0 { -x } else { x }
          let ay = if y < 0.0 { -y } else { y }
          let z = one - ax - ay
          let t = if z >= 0.0 { 0.0 } else { z }
          let nx = x + (if x >= 0.0 { t } else { -t })
          let ny = y + (if y >= 0.0 { t } else { -t })
          let len = (nx * nx + ny * ny + z * z).sqrt()
          if len <= 0.0 || !double_is_finite(len) {
            return Err(
              V4GlbError::MeshoptDecodeFailed("degenerate octahedral normal"),
            )
          }
          let s = 127.0 / len
          buf[base] = (round_signed_f64_to_int(nx * s) & 0xFF).to_byte()
          buf[base + 1] = (round_signed_f64_to_int(ny * s) & 0xFF).to_byte()
          buf[base + 2] = (round_signed_f64_to_int(z * s) & 0xFF).to_byte()
        } else {
          let x = read_i16_le(snap, base).to_double()
          let y = read_i16_le(snap, base + 2).to_double()
          let one = read_i16_le(snap, base + 4).to_double()
          let ax = if x < 0.0 { -x } else { x }
          let ay = if y < 0.0 { -y } else { y }
          let z = one - ax - ay
          let t = if z >= 0.0 { 0.0 } else { z }
          let nx = x + (if x >= 0.0 { t } else { -t })
          let ny = y + (if y >= 0.0 { t } else { -t })
          let len = (nx * nx + ny * ny + z * z).sqrt()
          if len <= 0.0 || !double_is_finite(len) {
            return Err(
              V4GlbError::MeshoptDecodeFailed("degenerate octahedral normal"),
            )
          }
          let s = 32767.0 / len
          write_u16_le(buf, base, round_signed_f64_to_int(nx * s) & 0xFFFF)
          write_u16_le(buf, base + 2, round_signed_f64_to_int(ny * s) & 0xFFFF)
          write_u16_le(buf, base + 4, round_signed_f64_to_int(z * s) & 0xFFFF)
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
      let scale = 32767.0 / 2.0.sqrt()
      for i = 0; i < count; i = i + 1 {
        let base = i * 8
        let x = read_i16_le(snap, base).to_double()
        let y = read_i16_le(snap, base + 2).to_double()
        let z = read_i16_le(snap, base + 4).to_double()
        let input3 = read_i16_le(snap, base + 6)
        let sf = input3 | 3
        let s = sf.to_double()
        if s == 0.0 {
          return Err(
            V4GlbError::MeshoptDecodeFailed("degenerate quaternion filter scale"),
          )
        }
        let ws = s * s
        let ww = ws * 2.0 - x * x - y * y - z * z
        let w = if ww >= 0.0 { ww.sqrt() } else { 0.0 }
        let ss = scale / s
        let xf = round_signed_f64_to_int(x * ss)
        let yf = round_signed_f64_to_int(y * ss)
        let zf = round_signed_f64_to_int(z * ss)
        let wf = (w * ss + 0.5).to_int()
        let qc = input3 & 3
        write_u16_le(buf, base + ((qc + 1) & 3) * 2, xf & 0xFFFF)
        write_u16_le(buf, base + ((qc + 2) & 3) * 2, yf & 0xFFFF)
        write_u16_le(buf, base + ((qc + 3) & 3) * 2, zf & 0xFFFF)
        write_u16_le(buf, base + ((qc + 0) & 3) * 2, wf & 0xFFFF)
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
        let vi = v.reinterpret_as_int()
        let e = vi >> 24
        let m = (vi << 8) >> 8
        let biased = e + 127
        if biased < 0 || biased > 255 {
          return Err(
            V4GlbError::NonFiniteFloat(
              "EXPONENTIAL filter exponent out of float32 range",
            ),
          )
        }
        let scale_f = Float::reinterpret_from_uint(
          biased.reinterpret_as_uint() << 23,
        )
        let f = scale_f * Float::from_int(m)
        if !float_is_finite(f) {
          return Err(
            V4GlbError::NonFiniteFloat("EXPONENTIAL filter produced non-finite"),
          )
        }
        write_u32_le(buf, i * 4, f.reinterpret_as_uint())
      }
      Ok(())
    }
    Color => {
      if byte_stride != 4 && byte_stride != 8 {
        return Err(
          V4GlbError::MeshoptDecodeFailed("COLOR filter requires stride 4 or 8"),
        )
      }
      let snap = Bytes::from_array(buf)
      for i = 0; i < count; i = i + 1 {
        let base = i * byte_stride
        if byte_stride == 4 {
          let y = snap[base].to_int() & 0xFF
          let co0 = snap[base + 1].to_int() & 0xFF
          let co = if co0 >= 128 { co0 - 256 } else { co0 }
          let cg0 = snap[base + 2].to_int() & 0xFF
          let cg = if cg0 >= 128 { cg0 - 256 } else { cg0 }
          let a_raw = snap[base + 3].to_int() & 0xFF
          let mut asc = a_raw
          asc = asc | (asc >> 1)
          asc = asc | (asc >> 2)
          asc = asc | (asc >> 4)
          if asc == 0 {
            return Err(
              V4GlbError::MeshoptDecodeFailed("degenerate COLOR filter alpha"),
            )
          }
          let r = y + co - cg
          let g = y + cg
          let b = y - co - cg
          let a = ((a_raw << 1) & asc) | (a_raw & 1)
          let ss = 255.0 / asc.to_double()
          buf[base] = ((r.to_double() * ss + 0.5).to_int() & 0xFF).to_byte()
          buf[base + 1] = ((g.to_double() * ss + 0.5).to_int() & 0xFF).to_byte()
          buf[base + 2] = ((b.to_double() * ss + 0.5).to_int() & 0xFF).to_byte()
          buf[base + 3] = ((a.to_double() * ss + 0.5).to_int() & 0xFF).to_byte()
        } else {
          let y = read_u16_le(snap, base)
          let co = read_i16_le(snap, base + 2)
          let cg = read_i16_le(snap, base + 4)
          let a_raw = read_u16_le(snap, base + 6)
          let mut asc = a_raw
          asc = asc | (asc >> 1)
          asc = asc | (asc >> 2)
          asc = asc | (asc >> 4)
          asc = asc | (asc >> 8)
          if asc == 0 {
            return Err(
              V4GlbError::MeshoptDecodeFailed("degenerate COLOR filter alpha"),
            )
          }
          let r = y + co - cg
          let g = y + cg
          let b = y - co - cg
          let a = ((a_raw << 1) & asc) | (a_raw & 1)
          let ss = 65535.0 / asc.to_double()
          write_u16_le(buf, base, (r.to_double() * ss + 0.5).to_int() & 0xFFFF)
          write_u16_le(
            buf,
            base + 2,
            (g.to_double() * ss + 0.5).to_int() & 0xFFFF,
          )
          write_u16_le(
            buf,
            base + 4,
            (b.to_double() * ss + 0.5).to_int() & 0xFFFF,
          )
          write_u16_le(
            buf,
            base + 6,
            (a.to_double() * ss + 0.5).to_int() & 0xFFFF,
          )
        }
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
    Some(String("COLOR")) => V4MeshoptFilter::Color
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
