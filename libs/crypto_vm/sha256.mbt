///|
/// Pure portable FIPS 180-4 SHA-256 and canonical byte/string ordering helpers.
/// Zero FFI, zero floating-point, bit-identical across native, wasm, wasm-gc, and js (`SCR-008`).

///|
let sha256_k : FixedArray[UInt] = [
  0x428a2f98U, 0x71374491U, 0xb5c0fbcfU, 0xe9b5dba5U, 0x3956c25bU, 0x59f111f1U, 0x923f82a4U,
  0xab1c5ed5U, 0xd807aa98U, 0x12835b01U, 0x243185beU, 0x550c7dc3U, 0x72be5d74U, 0x80deb1feU,
  0x9bdc06a7U, 0xc19bf174U, 0xe49b69c1U, 0xefbe4786U, 0x0fc19dc6U, 0x240ca1ccU, 0x2de92c6fU,
  0x4a7484aaU, 0x5cb0a9dcU, 0x76f988daU, 0x983e5152U, 0xa831c66dU, 0xb00327c8U, 0xbf597fc7U,
  0xc6e00bf3U, 0xd5a79147U, 0x06ca6351U, 0x14292967U, 0x27b70a85U, 0x2e1b2138U, 0x4d2c6dfcU,
  0x53380d13U, 0x650a7354U, 0x766a0abbU, 0x81c2c92eU, 0x92722c85U, 0xa2bfe8a1U, 0xa81a664bU,
  0xc24b8b70U, 0xc76c51a3U, 0xd192e819U, 0xd6990624U, 0xf40e3585U, 0x106aa070U, 0x19a4c116U,
  0x1e376c08U, 0x2748774cU, 0x34b0bcb5U, 0x391c0cb3U, 0x4ed8aa4aU, 0x5b9cca4fU, 0x682e6ff3U,
  0x748f82eeU, 0x78a5636fU, 0x84c87814U, 0x8cc70208U, 0x90befffaU, 0xa4506cebU, 0xbef9a3f7U,
  0xc67178f2U,
]

///|
fn rotr32(x : UInt, n : Int) -> UInt {
  (x >> n) | (x << (32 - n))
}

///|
/// Computes canonical FIPS 180-4 SHA-256 digest over raw bytes.
pub fn sha256_digest(data : Bytes) -> @ct.Digest32 {
  let msg_len = data.length()
  let bit_len : UInt64 = msg_len.to_uint64() << 3
  let rem = (msg_len + 9) % 64
  let pad_zeros = if rem == 0 { 0 } else { 64 - rem }
  let total_len = msg_len + 1 + pad_zeros + 8
  let buf = FixedArray::make(total_len, b'\x00')
  for i = 0; i < msg_len; i = i + 1 {
    buf[i] = data[i]
  }
  buf[msg_len] = b'\x80'
  for i = 0; i < 8; i = i + 1 {
    let shift = (7 - i) * 8
    buf[total_len - 8 + i] = ((bit_len >> shift) & 0xFFUL).to_byte()
  }

  let mut h0 : UInt = 0x6a09e667U
  let mut h1 : UInt = 0xbb67ae85U
  let mut h2 : UInt = 0x3c6ef372U
  let mut h3 : UInt = 0xa54ff53aU
  let mut h4 : UInt = 0x510e527fU
  let mut h5 : UInt = 0x9b05688cU
  let mut h6 : UInt = 0x1f83d9abU
  let mut h7 : UInt = 0x5be0cd19U

  let w = FixedArray::make(64, 0U)
  let mut off = 0
  while off < total_len {
    for i = 0; i < 16; i = i + 1 {
      let j = off + i * 4
      w[i] = (buf[j].to_uint() << 24) |
        (buf[j + 1].to_uint() << 16) |
        (buf[j + 2].to_uint() << 8) |
        buf[j + 3].to_uint()
    }
    for i = 16; i < 64; i = i + 1 {
      let s0 = rotr32(w[i - 15], 7) ^ rotr32(w[i - 15], 18) ^ (w[i - 15] >> 3)
      let s1 = rotr32(w[i - 2], 17) ^ rotr32(w[i - 2], 19) ^ (w[i - 2] >> 10)
      w[i] = w[i - 16] + s0 + w[i - 7] + s1
    }

    let mut a = h0
    let mut b = h1
    let mut c = h2
    let mut d = h3
    let mut e = h4
    let mut f = h5
    let mut g = h6
    let mut h = h7

    for i = 0; i < 64; i = i + 1 {
      let s1 = rotr32(e, 6) ^ rotr32(e, 11) ^ rotr32(e, 25)
      let ch = (e & f) ^ ((e ^ 0xFFFFFFFFU) & g)
      let temp1 = h + s1 + ch + sha256_k[i] + w[i]
      let s0 = rotr32(a, 2) ^ rotr32(a, 13) ^ rotr32(a, 22)
      let maj = (a & b) ^ (a & c) ^ (b & c)
      let temp2 = s0 + maj

      h = g
      g = f
      f = e
      e = d + temp1
      d = c
      c = b
      b = a
      a = temp1 + temp2
    }

    h0 = h0 + a
    h1 = h1 + b
    h2 = h2 + c
    h3 = h3 + d
    h4 = h4 + e
    h5 = h5 + f
    h6 = h6 + g
    h7 = h7 + h
    off = off + 64
  }

  let out = FixedArray::make(32, b'\x00')
  let hs : FixedArray[UInt] = [h0, h1, h2, h3, h4, h5, h6, h7]
  for i = 0; i < 8; i = i + 1 {
    let v = hs[i]
    out[i * 4] = ((v >> 24) & 0xFFU).to_byte()
    out[i * 4 + 1] = ((v >> 16) & 0xFFU).to_byte()
    out[i * 4 + 2] = ((v >> 8) & 0xFFU).to_byte()
    out[i * 4 + 3] = (v & 0xFFU).to_byte()
  }
  @ct.Digest32::from_fixed(out).unwrap()
}

///|
/// Canonical unsigned byte-lexicographical comparator (`SCR-008`).
pub fn lex_compare_bytes(a : Bytes, b : Bytes) -> Int {
  let la = a.length()
  let lb = b.length()
  let n = if la < lb { la } else { lb }
  for i = 0; i < n; i = i + 1 {
    let ba = a[i].to_int()
    let bb = b[i].to_int()
    if ba < bb {
      return -1
    }
    if ba > bb {
      return 1
    }
  }
  if la < lb {
    -1
  } else if la > lb {
    1
  } else {
    0
  }
}

///|
/// Canonical UTF-16 code-unit lexicographical comparator (NOT shortlex).
pub fn lex_compare_string(a : String, b : String) -> Int {
  let la = a.length()
  let lb = b.length()
  let n = if la < lb { la } else { lb }
  for i = 0; i < n; i = i + 1 {
    let ca = a.code_unit_at(i).to_int()
    let cb = b.code_unit_at(i).to_int()
    if ca < cb {
      return -1
    }
    if ca > cb {
      return 1
    }
  }
  if la < lb {
    -1
  } else if la > lb {
    1
  } else {
    0
  }
}

///|
/// Encodes ASCII/UTF-8 string to canonical UTF-8 bytes without external dependencies.
pub fn string_to_utf8_bytes(s : String) -> Bytes {
  let out : Array[Byte] = []
  let len = s.length()
  let mut i = 0
  while i < len {
    let cu = s.code_unit_at(i).to_int()
    if cu < 0x80 {
      out.push(cu.to_byte())
      i = i + 1
    } else if cu < 0x800 {
      out.push((0xC0 | (cu >> 6)).to_byte())
      out.push((0x80 | (cu & 0x3F)).to_byte())
      i = i + 1
    } else if cu >= 0xD800 && cu <= 0xDBFF && i + 1 < len {
      let lo = s.code_unit_at(i + 1).to_int()
      if lo >= 0xDC00 && lo <= 0xDFFF {
        let cp = 0x10000 + (((cu - 0xD800) << 10) | (lo - 0xDC00))
        out.push((0xF0 | (cp >> 18)).to_byte())
        out.push((0x80 | ((cp >> 12) & 0x3F)).to_byte())
        out.push((0x80 | ((cp >> 6) & 0x3F)).to_byte())
        out.push((0x80 | (cp & 0x3F)).to_byte())
        i = i + 2
      } else {
        out.push(b'\xEF')
        out.push(b'\xBF')
        out.push(b'\xBD')
        i = i + 1
      }
    } else {
      out.push((0xE0 | (cu >> 12)).to_byte())
      out.push((0x80 | ((cu >> 6) & 0x3F)).to_byte())
      out.push((0x80 | (cu & 0x3F)).to_byte())
      i = i + 1
    }
  }
  Bytes::from_array(out)
}

///|
/// Decodes strict UTF-8 bytes into a String; returns None on invalid UTF-8 sequences.
pub fn utf8_bytes_to_string(b : Bytes) -> String? {
  let len = b.length()
  let sb = StringBuilder(capacity=len)
  let mut i = 0
  while i < len {
    let c0 = b[i].to_int()
    if c0 < 0x80 {
      sb.write_char(Int::unsafe_to_char(c0))
      i = i + 1
    } else if c0 >= 0xC2 && c0 <= 0xDF {
      if i + 1 >= len {
        return None
      }
      let c1 = b[i + 1].to_int()
      if (c1 & 0xC0) != 0x80 {
        return None
      }
      let cp = ((c0 & 0x1F) << 6) | (c1 & 0x3F)
      sb.write_char(Int::unsafe_to_char(cp))
      i = i + 2
    } else if c0 >= 0xE0 && c0 <= 0xEF {
      if i + 2 >= len {
        return None
      }
      let c1 = b[i + 1].to_int()
      let c2 = b[i + 2].to_int()
      if (c1 & 0xC0) != 0x80 || (c2 & 0xC0) != 0x80 {
        return None
      }
      let cp = ((c0 & 0x0F) << 12) | ((c1 & 0x3F) << 6) | (c2 & 0x3F)
      if cp < 0x800 || (cp >= 0xD800 && cp <= 0xDFFF) {
        return None
      }
      sb.write_char(Int::unsafe_to_char(cp))
      i = i + 3
    } else if c0 >= 0xF0 && c0 <= 0xF4 {
      if i + 3 >= len {
        return None
      }
      let c1 = b[i + 1].to_int()
      let c2 = b[i + 2].to_int()
      let c3 = b[i + 3].to_int()
      if (c1 & 0xC0) != 0x80 || (c2 & 0xC0) != 0x80 || (c3 & 0xC0) != 0x80 {
        return None
      }
      let cp = ((c0 & 0x07) << 18) |
        ((c1 & 0x3F) << 12) |
        ((c2 & 0x3F) << 6) |
        (c3 & 0x3F)
      if cp < 0x10000 || cp > 0x10FFFF {
        return None
      }
      sb.write_char(Int::unsafe_to_char(cp))
      i = i + 4
    } else {
      return None
    }
  }
  Some(sb.to_string())
}

///|
/// Appends a canonical little-endian 32-bit integer to a byte buffer.
fn push_u32_le(buf : Array[Byte], v : UInt) -> Unit {
  buf.push((v & 0xFFU).to_byte())
  buf.push(((v >> 8) & 0xFFU).to_byte())
  buf.push(((v >> 16) & 0xFFU).to_byte())
  buf.push(((v >> 24) & 0xFFU).to_byte())
}

///|
/// Appends a canonical little-endian 64-bit integer to a byte buffer.
fn push_u64_le(buf : Array[Byte], v : UInt64) -> Unit {
  for i = 0; i < 8; i = i + 1 {
    buf.push(((v >> (i * 8)) & 0xFFUL).to_byte())
  }
}

///|
/// Appends length-prefixed raw bytes to a canonical hash buffer.
fn push_len_bytes(buf : Array[Byte], data : Bytes) -> Unit {
  push_u32_le(buf, data.length().reinterpret_as_uint())
  for i = 0; i < data.length(); i = i + 1 {
    buf.push(data[i])
  }
}

///|
/// Appends length-prefixed UTF-8 string bytes to a canonical hash buffer.
fn push_len_string(buf : Array[Byte], s : String) -> Unit {
  push_len_bytes(buf, string_to_utf8_bytes(s))
}

///|
/// Lowercase hex encoding for arbitrary byte slices.
pub fn bytes_to_hex(src : Bytes) -> String {
  let lut = "0123456789abcdef"
  let sb = StringBuilder(capacity=src.length() * 2)
  for i = 0; i < src.length(); i = i + 1 {
    let b = src[i].to_int()
    sb.write_char(lut.get_char((b >> 4) & 0xF).unwrap())
    sb.write_char(lut.get_char(b & 0xF).unwrap())
  }
  sb.to_string()
}
