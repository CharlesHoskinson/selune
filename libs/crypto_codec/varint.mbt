///|
/// Strict minimal unsigned varint (canonical ULEB128) and explicit fixed-width
/// integer wire encoding/decoding (`SCR-008`, `SCR-017`).

///|
/// Return the exact canonical ULEB128 byte length (`1..=10`) for `value`.
pub fn uvarint_encoded_len(value : UInt64) -> Int32 {
  let mut v = value
  let mut n = 1
  while v >= 0x80UL {
    v = v >> 7
    n = n + 1
  }
  n
}

///|
/// Append the minimal unsigned varint encoding of `value` to `out`.
pub fn encode_uvarint_to(out : Array[Byte], value : UInt64) -> Unit {
  let mut v = value
  for ;; {
    let low = (v & 0x7FUL).to_int()
    v = v >> 7
    if v == 0UL {
      out.push(low.to_byte())
      break
    } else {
      out.push((low | 0x80).to_byte())
    }
  }
}

///|
/// Encode `value` into minimal unsigned varint `Bytes`.
pub fn encode_uvarint(value : UInt64) -> Bytes {
  let out : Array[Byte] = Array(capacity=uvarint_encoded_len(value))
  encode_uvarint_to(out, value)
  Bytes::from_array(out)
}

///|
/// Decode a strictly minimal unsigned varint starting at `offset`.
/// Rejects:
/// - truncated input or >10 bytes or uint64 overflow -> `InvalidEncoding`
/// - non-minimal encoding (multi-byte with trailing zero chunk) -> `NonMinimalLength`
pub fn decode_uvarint_at(
  src : Bytes,
  offset : Int32,
) -> (UInt64, Int32) raise CodecError {
  if offset < 0 || offset >= src.length() {
    raise CodecError::invalid_encoding(
      offset, "unexpected EOF while decoding uvarint",
    )
  }
  let mut result = 0UL
  let mut shift = 0
  let mut pos = offset
  let mut count = 0
  for ;; {
    if pos >= src.length() {
      raise CodecError::invalid_encoding(
        pos, "unexpected EOF in middle of uvarint",
      )
    }
    let b = src[pos].to_int()
    pos = pos + 1
    count = count + 1
    if count == 10 {
      if (b & 0x80) != 0 {
        raise CodecError::invalid_encoding(
          pos - 1,
          "uvarint exceeds 10-byte uint64 limit",
        )
      }
      if b == 0 {
        raise CodecError::non_minimal_length(
          offset, "non-minimal 10-byte uvarint encoding",
        )
      }
      if b > 1 {
        raise CodecError::invalid_encoding(pos - 1, "uvarint overflows uint64")
      }
      result = result | (1UL << 63)
      return (result, pos)
    }
    let low = b & 0x7F
    let cont = (b & 0x80) != 0
    if !cont {
      if count > 1 && low == 0 {
        raise CodecError::non_minimal_length(
          offset, "non-minimal uvarint encoding",
        )
      }
      result = result | (low.to_uint64() << shift)
      return (result, pos)
    }
    result = result | (low.to_uint64() << shift)
    shift = shift + 7
  }
}

///|
/// Decode a standalone minimal unsigned varint with zero trailing bytes.
pub fn decode_uvarint_exact(src : Bytes) -> UInt64 raise CodecError {
  let (v, next_pos) = decode_uvarint_at(src, 0)
  if next_pos != src.length() {
    raise CodecError::trailing_bytes(
      next_pos, "trailing bytes after standalone uvarint",
    )
  }
  v
}

///|
pub fn encode_u16_be(v : UInt16) -> Bytes {
  let n = v.to_int()
  Bytes::from_array([((n >> 8) & 0xFF).to_byte(), (n & 0xFF).to_byte()])
}

///|
pub fn decode_u16_be_at(
  src : Bytes,
  offset : Int32,
) -> (UInt16, Int32) raise CodecError {
  if offset < 0 || offset + 2 > src.length() {
    raise CodecError::invalid_encoding(offset, "truncated u16_be")
  }
  let v = (src[offset].to_int() << 8) | src[offset + 1].to_int()
  (v.to_uint16(), offset + 2)
}

///|
pub fn encode_u32_be(v : UInt32) -> Bytes {
  Bytes::from_array([
    ((v >> 24) & 0xFFU).to_byte(),
    ((v >> 16) & 0xFFU).to_byte(),
    ((v >> 8) & 0xFFU).to_byte(),
    (v & 0xFFU).to_byte(),
  ])
}

///|
pub fn decode_u32_be_at(
  src : Bytes,
  offset : Int32,
) -> (UInt32, Int32) raise CodecError {
  if offset < 0 || offset + 4 > src.length() {
    raise CodecError::invalid_encoding(offset, "truncated u32_be")
  }
  let v = (src[offset].to_uint() << 24) |
    (src[offset + 1].to_uint() << 16) |
    (src[offset + 2].to_uint() << 8) |
    src[offset + 3].to_uint()
  (v, offset + 4)
}

///|
pub fn encode_u64_be(v : UInt64) -> Bytes {
  Bytes::from_array([
    ((v >> 56) & 0xFFUL).to_byte(),
    ((v >> 48) & 0xFFUL).to_byte(),
    ((v >> 40) & 0xFFUL).to_byte(),
    ((v >> 32) & 0xFFUL).to_byte(),
    ((v >> 24) & 0xFFUL).to_byte(),
    ((v >> 16) & 0xFFUL).to_byte(),
    ((v >> 8) & 0xFFUL).to_byte(),
    (v & 0xFFUL).to_byte(),
  ])
}

///|
pub fn decode_u64_be_at(
  src : Bytes,
  offset : Int32,
) -> (UInt64, Int32) raise CodecError {
  if offset < 0 || offset + 8 > src.length() {
    raise CodecError::invalid_encoding(offset, "truncated u64_be")
  }
  let v = (src[offset].to_uint64() << 56) |
    (src[offset + 1].to_uint64() << 48) |
    (src[offset + 2].to_uint64() << 40) |
    (src[offset + 3].to_uint64() << 32) |
    (src[offset + 4].to_uint64() << 24) |
    (src[offset + 5].to_uint64() << 16) |
    (src[offset + 6].to_uint64() << 8) |
    src[offset + 7].to_uint64()
  (v, offset + 8)
}

///|
pub fn encode_u32_le(v : UInt32) -> Bytes {
  Bytes::from_array([
    (v & 0xFFU).to_byte(),
    ((v >> 8) & 0xFFU).to_byte(),
    ((v >> 16) & 0xFFU).to_byte(),
    ((v >> 24) & 0xFFU).to_byte(),
  ])
}

///|
pub fn decode_u32_le_at(
  src : Bytes,
  offset : Int32,
) -> (UInt32, Int32) raise CodecError {
  if offset < 0 || offset + 4 > src.length() {
    raise CodecError::invalid_encoding(offset, "truncated u32_le")
  }
  let v = src[offset].to_uint() |
    (src[offset + 1].to_uint() << 8) |
    (src[offset + 2].to_uint() << 16) |
    (src[offset + 3].to_uint() << 24)
  (v, offset + 4)
}

///|
pub fn encode_u64_le(v : UInt64) -> Bytes {
  Bytes::from_array([
    (v & 0xFFUL).to_byte(),
    ((v >> 8) & 0xFFUL).to_byte(),
    ((v >> 16) & 0xFFUL).to_byte(),
    ((v >> 24) & 0xFFUL).to_byte(),
    ((v >> 32) & 0xFFUL).to_byte(),
    ((v >> 40) & 0xFFUL).to_byte(),
    ((v >> 48) & 0xFFUL).to_byte(),
    ((v >> 56) & 0xFFUL).to_byte(),
  ])
}

///|
pub fn decode_u64_le_at(
  src : Bytes,
  offset : Int32,
) -> (UInt64, Int32) raise CodecError {
  if offset < 0 || offset + 8 > src.length() {
    raise CodecError::invalid_encoding(offset, "truncated u64_le")
  }
  let v = src[offset].to_uint64() |
    (src[offset + 1].to_uint64() << 8) |
    (src[offset + 2].to_uint64() << 16) |
    (src[offset + 3].to_uint64() << 24) |
    (src[offset + 4].to_uint64() << 32) |
    (src[offset + 5].to_uint64() << 40) |
    (src[offset + 6].to_uint64() << 48) |
    (src[offset + 7].to_uint64() << 56)
  (v, offset + 8)
}

///|
pub fn encode_i32_be(v : Int32) -> Bytes {
  encode_u32_be(v.reinterpret_as_uint())
}

///|
pub fn decode_i32_be_at(
  src : Bytes,
  offset : Int32,
) -> (Int32, Int32) raise CodecError {
  let (u, next_pos) = decode_u32_be_at(src, offset)
  (u.reinterpret_as_int(), next_pos)
}

///|
pub fn encode_i64_be(v : Int64) -> Bytes {
  encode_u64_be(v.reinterpret_as_uint64())
}

///|
pub fn decode_i64_be_at(
  src : Bytes,
  offset : Int32,
) -> (Int64, Int32) raise CodecError {
  let (u, next_pos) = decode_u64_be_at(src, offset)
  (u.reinterpret_as_int64(), next_pos)
}
