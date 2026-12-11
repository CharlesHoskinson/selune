///|
/// Bounded GLB 2.0 envelope admission (`SWB4-041`).
/// Validates magic, version, declared total length, chunk order (`JSON` then optional `BIN`),
/// 4-byte alignment, and padding bytes BEFORE allocating from declared lengths.

///|
fn read_u16_le(bytes : Bytes, off : Int) -> Int {
  let b0 = bytes[off].to_int() & 0xFF
  let b1 = bytes[off + 1].to_int() & 0xFF
  b0 | (b1 << 8)
}

///|
fn read_i16_le(bytes : Bytes, off : Int) -> Int {
  let u = read_u16_le(bytes, off)
  if (u & 0x8000) != 0 {
    u - 65536
  } else {
    u
  }
}

///|
fn read_u32_le(bytes : Bytes, off : Int) -> UInt {
  let b0 = bytes[off].to_uint() & 0xFFU
  let b1 = bytes[off + 1].to_uint() & 0xFFU
  let b2 = bytes[off + 2].to_uint() & 0xFFU
  let b3 = bytes[off + 3].to_uint() & 0xFFU
  b0 | (b1 << 8) | (b2 << 16) | (b3 << 24)
}

///|
fn read_f32_le(bytes : Bytes, off : Int) -> Float {
  Float::reinterpret_from_uint(read_u32_le(bytes, off))
}

///|
fn write_u16_le(dst : FixedArray[Byte], off : Int, v : Int) -> Unit {
  dst[off] = (v & 0xFF).to_byte()
  dst[off + 1] = ((v >> 8) & 0xFF).to_byte()
}

///|
fn write_u32_le(dst : FixedArray[Byte], off : Int, v : UInt) -> Unit {
  dst[off] = (v & 0xFFU).to_byte()
  dst[off + 1] = ((v >> 8) & 0xFFU).to_byte()
  dst[off + 2] = ((v >> 16) & 0xFFU).to_byte()
  dst[off + 3] = ((v >> 24) & 0xFFU).to_byte()
}

///|
fn float_is_finite(f : Float) -> Bool {
  let bits = f.reinterpret_as_uint()
  let exp = (bits >> 23) & 0xFFU
  exp != 0xFFU
}

///|
fn double_is_finite(d : Double) -> Bool {
  let bits = d.reinterpret_as_uint64()
  let exp = (bits >> 52) & 0x7FFUL
  exp != 0x7FFUL
}

///|
fn validate_json_chunk_padding(
  bytes : Bytes,
  json_offset : Int,
  json_length : Int,
) -> Result[Unit, V4GlbError] {
  if json_length <= 0 {
    return Err(V4GlbError::InvalidJson("empty JSON chunk"))
  }
  let end = json_offset + json_length
  let mut last_brace = -1
  for i = json_offset; i < end; i = i + 1 {
    let b = bytes[i]
    if b == b'\x00' {
      return Err(
        V4GlbError::InvalidPadding(
          "JSON chunk contains NUL byte (0x00) at offset \{i}; must pad with 0x20",
        ),
      )
    }
    if b == b'}' {
      last_brace = i
    }
  }
  if last_brace < 0 {
    return Err(V4GlbError::InvalidJson("JSON chunk missing closing brace"))
  }
  let pad_len = end - 1 - last_brace
  if pad_len > 3 {
    return Err(
      V4GlbError::InvalidPadding(
        "JSON chunk trailing padding length \{pad_len} exceeds 3 bytes",
      ),
    )
  }
  for i = last_brace + 1; i < end; i = i + 1 {
    if bytes[i] != b' ' {
      let code = bytes[i].to_int() & 0xFF
      return Err(
        V4GlbError::InvalidPadding(
          "JSON chunk trailing byte at \{i} is \{code}; must be 0x20 space",
        ),
      )
    }
  }
  Ok(())
}

///|
/// Validates and frames a GLB 2.0 binary envelope (`SWB4-041`).
/// Performs zero heap allocation derived from declared header or chunk lengths;
/// all offset and length checks use subtraction from actual buffer capacity.
pub fn parse_glb_envelope(bytes : Bytes) -> Result[V4GlbEnvelope, V4GlbError] {
  let actual_len = bytes.length()
  if actual_len < V4_GLB_HEADER_BYTES {
    return Err(V4GlbError::TruncatedHeader(actual_len))
  }
  let magic = read_u32_le(bytes, 0)
  if magic != V4_GLB_MAGIC {
    return Err(V4GlbError::BadMagic(magic))
  }
  let version = read_u32_le(bytes, 4)
  if version != V4_GLB_VERSION {
    return Err(V4GlbError::UnsupportedVersion(version))
  }
  let declared_u = read_u32_le(bytes, 8)
  if declared_u > 0x7FFFFFFFU {
    return Err(
      V4GlbError::LengthMismatch(declared=declared_u, actual=actual_len),
    )
  }
  let declared_len = declared_u.reinterpret_as_int()
  if declared_len != actual_len {
    return Err(
      V4GlbError::LengthMismatch(declared=declared_u, actual=actual_len),
    )
  }
  if (declared_len & 3) != 0 {
    return Err(V4GlbError::BadAlignment(declared_len))
  }
  if !v4_glb_header_valid(magic, version, declared_len, actual_len) {
    return Err(V4GlbError::TruncatedChunk(actual_len))
  }

  let mut cursor = V4_GLB_HEADER_BYTES
  let mut chunk_idx = 0
  let mut json_offset = -1
  let mut json_length = 0
  let mut has_bin = false
  let mut bin_offset = -1
  let mut bin_length = 0

  while cursor < actual_len {
    if actual_len - cursor < V4_GLB_CHUNK_HEADER_BYTES {
      return Err(V4GlbError::TruncatedChunk(cursor))
    }
    let chunk_len_u = read_u32_le(bytes, cursor)
    let chunk_type = read_u32_le(bytes, cursor + 4)
    if (chunk_len_u & 3U) != 0U {
      return Err(V4GlbError::BadAlignment(chunk_len_u.reinterpret_as_int()))
    }
    if chunk_len_u > 0x7FFFFFFFU {
      return Err(V4GlbError::TruncatedChunk(cursor))
    }
    let chunk_len = chunk_len_u.reinterpret_as_int()
    if !v4_glb_chunk_fits(actual_len, cursor, chunk_len) {
      return Err(V4GlbError::TruncatedChunk(cursor))
    }
    let payload_off = cursor + V4_GLB_CHUNK_HEADER_BYTES
    if chunk_idx == 0 {
      if chunk_type != V4_GLB_CHUNK_JSON {
        return Err(V4GlbError::BadChunkOrder("chunk 0 must be JSON"))
      }
      match validate_json_chunk_padding(bytes, payload_off, chunk_len) {
        Err(e) => return Err(e)
        Ok(_) => ()
      }
      json_offset = payload_off
      json_length = chunk_len
    } else if chunk_idx == 1 {
      if chunk_type == V4_GLB_CHUNK_JSON {
        return Err(V4GlbError::DuplicateChunk("JSON"))
      }
      if chunk_type != V4_GLB_CHUNK_BIN {
        return Err(V4GlbError::BadChunkOrder("chunk 1 must be BIN"))
      }
      has_bin = true
      bin_offset = payload_off
      bin_length = chunk_len
    } else {
      if chunk_type == V4_GLB_CHUNK_JSON {
        return Err(V4GlbError::DuplicateChunk("JSON"))
      }
      if chunk_type == V4_GLB_CHUNK_BIN {
        return Err(V4GlbError::DuplicateChunk("BIN"))
      }
      return Err(V4GlbError::BadChunkOrder("unexpected chunk after BIN"))
    }
    cursor = payload_off + chunk_len
    chunk_idx = chunk_idx + 1
  }

  if chunk_idx == 0 || json_offset < 0 || json_length <= 0 {
    return Err(V4GlbError::InvalidJson("missing JSON chunk"))
  }

  Ok({
    header: { magic, version, total_length: declared_len },
    json_offset,
    json_length,
    has_bin,
    bin_offset,
    bin_length,
    chunk_count: chunk_idx,
  })
}

///|
/// Validates that the embedded BIN chunk satisfies 4-byte alignment, padding length (`0..3`),
/// and strictly `0x00` trailing pad bytes (`SWB4-041`).
pub fn validate_bin_chunk_padding(
  bytes : Bytes,
  env : V4GlbEnvelope,
  declared_buf_len : Int,
) -> Result[Unit, V4GlbError] {
  if !env.has_bin || env.bin_offset < 0 {
    return Err(V4GlbError::OutOfBounds("missing embedded BIN chunk"))
  }
  if declared_buf_len < 0 || declared_buf_len > env.bin_length {
    return Err(
      V4GlbError::OutOfBounds(
        "buffer[0].byteLength \{declared_buf_len} exceeds BIN chunk \{env.bin_length}",
      ),
    )
  }
  if !v4_bin_padding_valid(declared_buf_len, env.bin_length) {
    return Err(
      V4GlbError::InvalidPadding(
        "BIN chunk padding \{env.bin_length - declared_buf_len} exceeds 3 bytes",
      ),
    )
  }
  let pad_start = env.bin_offset + declared_buf_len
  let pad_end = env.bin_offset + env.bin_length
  for i = pad_start; i < pad_end; i = i + 1 {
    if bytes[i] != b'\x00' {
      let code = bytes[i].to_int() & 0xFF
      return Err(
        V4GlbError::InvalidPadding(
          "BIN chunk padding byte at \{i} is \{code}; must be 0x00",
        ),
      )
    }
  }
  Ok(())
}
