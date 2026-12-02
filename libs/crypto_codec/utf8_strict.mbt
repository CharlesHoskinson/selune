///|
/// Pure portable strict RFC 3629 UTF-8 encoding/decoding and explicit
/// unsigned-byte lexicographical comparators (`SCR-008`, `SCR-017`).
///
/// Never relies on host `TextEncoder`/`TextDecoder` or `String::compare`
/// (which is shortlex in MoonBit 1.0 RC1) so `native`, `wasm`, `wasm-gc`,
/// and `js` execute the exact same algorithm bit-for-bit.

///|
/// Encode a MoonBit UTF-16 `String` into strict RFC 3629 UTF-8 bytes.
/// Rejects unpaired UTF-16 surrogates with `InvalidEncoding` so encoding and
/// decoding form a strict bijection on valid Unicode scalar sequences.
pub fn utf8_encode_strict(s : String) -> Bytes raise CodecError {
  let units = s.code_units()
  let n = units.length()
  let out : Array[Byte] = Array(capacity=n)
  let mut i = 0
  while i < n {
    let u = units[i].to_int()
    if u < 0x80 {
      out.push(u.to_byte())
      i = i + 1
    } else if u < 0x800 {
      out.push((0xC0 | (u >> 6)).to_byte())
      out.push((0x80 | (u & 0x3F)).to_byte())
      i = i + 1
    } else if u >= 0xD800 && u <= 0xDBFF {
      if i + 1 >= n {
        raise CodecError::invalid_encoding(i, "unpaired UTF-16 high surrogate")
      }
      let lo = units[i + 1].to_int()
      if lo < 0xDC00 || lo > 0xDFFF {
        raise CodecError::invalid_encoding(i, "unpaired UTF-16 high surrogate")
      }
      let cp = 0x10000 + ((u - 0xD800) << 10) + (lo - 0xDC00)
      out.push((0xF0 | (cp >> 18)).to_byte())
      out.push((0x80 | ((cp >> 12) & 0x3F)).to_byte())
      out.push((0x80 | ((cp >> 6) & 0x3F)).to_byte())
      out.push((0x80 | (cp & 0x3F)).to_byte())
      i = i + 2
    } else if u >= 0xDC00 && u <= 0xDFFF {
      raise CodecError::invalid_encoding(i, "unpaired UTF-16 low surrogate")
    } else {
      out.push((0xE0 | (u >> 12)).to_byte())
      out.push((0x80 | ((u >> 6) & 0x3F)).to_byte())
      out.push((0x80 | (u & 0x3F)).to_byte())
      i = i + 1
    }
  }
  Bytes::from_array(out)
}

///|
/// Decode a slice `[start, start + len)` of `src` as strict RFC 3629 UTF-8.
/// Rejects overlong sequences, UTF-16 surrogate code points, code points above
/// `U+10FFFF`, unexpected continuation bytes, and truncated sequences.
pub fn utf8_decode_slice_strict(
  src : Bytes,
  start : Int32,
  len : Int32,
) -> String raise CodecError {
  if start < 0 || len < 0 || start > src.length() || len > src.length() - start {
    raise CodecError::invalid_encoding(start, "UTF-8 slice out of bounds")
  }
  let end = start + len
  let sb = StringBuilder(capacity=len)
  let mut i = start
  while i < end {
    let b0 = src[i].to_int()
    if b0 < 0x80 {
      match b0.to_char() {
        Some(c) => sb.write_char(c)
        None => raise CodecError::invalid_encoding(i, "invalid ASCII byte")
      }
      i = i + 1
    } else if b0 >= 0xC2 && b0 <= 0xDF {
      if i + 1 >= end {
        raise CodecError::invalid_encoding(i, "truncated 2-byte UTF-8 sequence")
      }
      let b1 = src[i + 1].to_int()
      if (b1 & 0xC0) != 0x80 {
        raise CodecError::invalid_encoding(
          i + 1,
          "invalid UTF-8 continuation byte",
        )
      }
      let cp = ((b0 & 0x1F) << 6) | (b1 & 0x3F)
      match cp.to_char() {
        Some(c) => sb.write_char(c)
        None =>
          raise CodecError::invalid_encoding(i, "invalid 2-byte UTF-8 scalar")
      }
      i = i + 2
    } else if b0 >= 0xE0 && b0 <= 0xEF {
      if i + 2 >= end {
        raise CodecError::invalid_encoding(i, "truncated 3-byte UTF-8 sequence")
      }
      let b1 = src[i + 1].to_int()
      let b2 = src[i + 2].to_int()
      if (b1 & 0xC0) != 0x80 || (b2 & 0xC0) != 0x80 {
        raise CodecError::invalid_encoding(
          i, "invalid 3-byte UTF-8 continuation",
        )
      }
      if b0 == 0xE0 && b1 < 0xA0 {
        raise CodecError::invalid_encoding(i, "overlong 3-byte UTF-8 sequence")
      }
      if b0 == 0xED && b1 >= 0xA0 {
        raise CodecError::invalid_encoding(i, "UTF-8 encoded surrogate scalar")
      }
      let cp = ((b0 & 0x0F) << 12) | ((b1 & 0x3F) << 6) | (b2 & 0x3F)
      match cp.to_char() {
        Some(c) => sb.write_char(c)
        None =>
          raise CodecError::invalid_encoding(i, "invalid 3-byte UTF-8 scalar")
      }
      i = i + 3
    } else if b0 >= 0xF0 && b0 <= 0xF4 {
      if i + 3 >= end {
        raise CodecError::invalid_encoding(i, "truncated 4-byte UTF-8 sequence")
      }
      let b1 = src[i + 1].to_int()
      let b2 = src[i + 2].to_int()
      let b3 = src[i + 3].to_int()
      if (b1 & 0xC0) != 0x80 || (b2 & 0xC0) != 0x80 || (b3 & 0xC0) != 0x80 {
        raise CodecError::invalid_encoding(
          i, "invalid 4-byte UTF-8 continuation",
        )
      }
      if b0 == 0xF0 && b1 < 0x90 {
        raise CodecError::invalid_encoding(i, "overlong 4-byte UTF-8 sequence")
      }
      if b0 == 0xF4 && b1 > 0x8F {
        raise CodecError::invalid_encoding(i, "UTF-8 scalar above U+10FFFF")
      }
      let cp = ((b0 & 0x07) << 18) |
        ((b1 & 0x3F) << 12) |
        ((b2 & 0x3F) << 6) |
        (b3 & 0x3F)
      match cp.to_char() {
        Some(c) => sb.write_char(c)
        None =>
          raise CodecError::invalid_encoding(i, "invalid 4-byte UTF-8 scalar")
      }
      i = i + 4
    } else {
      raise CodecError::invalid_encoding(i, "invalid UTF-8 leading byte")
    }
  }
  sb.to_string()
}

///|
/// Decode `src` completely as strict RFC 3629 UTF-8.
pub fn utf8_decode_strict(src : Bytes) -> String raise CodecError {
  utf8_decode_slice_strict(src, 0, src.length())
}

///|
/// Explicit unsigned-byte lexicographical comparator (`-1`, `0`, `1`).
pub fn compare_bytes_lex(a : Bytes, b : Bytes) -> Int32 {
  let len_a = a.length()
  let len_b = b.length()
  let min_len = if len_a < len_b { len_a } else { len_b }
  for i = 0; i < min_len; i = i + 1 {
    let ba = a[i].to_int()
    let bb = b[i].to_int()
    if ba < bb {
      return -1
    } else if ba > bb {
      return 1
    }
  }
  if len_a < len_b {
    -1
  } else if len_a > len_b {
    1
  } else {
    0
  }
}

///|
/// Compare two slices inside `src` lexicographically by unsigned byte value.
fn compare_byte_slices_lex(
  src : Bytes,
  start_a : Int32,
  len_a : Int32,
  start_b : Int32,
  len_b : Int32,
) -> Int32 {
  let min_len = if len_a < len_b { len_a } else { len_b }
  for i = 0; i < min_len; i = i + 1 {
    let ba = src[start_a + i].to_int()
    let bb = src[start_b + i].to_int()
    if ba < bb {
      return -1
    } else if ba > bb {
      return 1
    }
  }
  if len_a < len_b {
    -1
  } else if len_a > len_b {
    1
  } else {
    0
  }
}

///|
/// Explicit UTF-8 byte-order lexicographical string comparator (`-1`, `0`, `1`).
/// Avoids MoonBit's shortlex `String::compare` so canonical map/record ordering
/// matches standard UTF-8 / Unicode scalar lexicographical order.
pub fn compare_utf8_lex(a : String, b : String) -> Int32 raise CodecError {
  let ba = utf8_encode_strict(a)
  let bb = utf8_encode_strict(b)
  compare_bytes_lex(ba, bb)
}

///|
/// Encode bytes as lowercase hexadecimal.
pub fn bytes_to_hex(src : Bytes) -> String {
  let lut = "0123456789abcdef"
  let n = src.length()
  let sb = StringBuilder(capacity=n * 2)
  for i = 0; i < n; i = i + 1 {
    let b = src[i].to_int()
    sb.write_char(lut.get_char((b >> 4) & 0xF).unwrap())
    sb.write_char(lut.get_char(b & 0xF).unwrap())
  }
  sb.to_string()
}

///|
fn hex_nibble(code_unit : Int32, offset : Int32) -> Int32 raise CodecError {
  if code_unit >= 0x30 && code_unit <= 0x39 {
    code_unit - 0x30
  } else if code_unit >= 0x61 && code_unit <= 0x66 {
    code_unit - 0x61 + 10
  } else if code_unit >= 0x41 && code_unit <= 0x46 {
    code_unit - 0x41 + 10
  } else {
    raise CodecError::invalid_encoding(offset, "invalid hexadecimal character")
  }
}

///|
/// Decode even-length ASCII hexadecimal string into `Bytes` (`V032-H-008`).
///
/// Documented case policy:
/// - Accepts lowercase (`0-9`, `a-f`), uppercase (`0-9`, `A-F`), and mixed-case
///   ASCII hex digits identically across all 4 targets.
/// - Rejects odd-length strings, prefixes (`0x`), whitespace, non-ASCII characters,
///   and any non-hex character with `CodecError::invalid_encoding`.
/// - For strict canonical lowercase-only 64-char scalar/field parsing, callers use
///   `@core.U256::from_hex_be` instead.
pub fn hex_to_bytes(hex : String) -> Bytes raise CodecError {
  let units = hex.code_units()
  let n = units.length()
  if (n & 1) != 0 {
    raise CodecError::invalid_encoding(n, "odd hexadecimal string length")
  }
  let out : Array[Byte] = Array(capacity=n / 2)
  let mut i = 0
  while i < n {
    let hi = hex_nibble(units[i].to_int(), i)
    let lo = hex_nibble(units[i + 1].to_int(), i + 1)
    out.push(((hi << 4) | lo).to_byte())
    i = i + 2
  }
  Bytes::from_array(out)
}
