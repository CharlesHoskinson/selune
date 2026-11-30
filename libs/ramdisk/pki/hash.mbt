///|
/// Pure MoonBit cryptographic hashes (FIPS 180-4 SHA-256 and SHA-512),
/// strict hex/base64/RFC 7468 PEM codecs, and constant-time byte comparison.
/// Zero external subprocess dependencies.

///|
let sha256_k : FixedArray[UInt] = [
  0x428a2f98U, 0x71374491U, 0xb5c0fbcfU, 0xe9b5dba5U, 0x3956c25bU, 0x59f111f1U,
  0x923f82a4U, 0xab1c5ed5U, 0xd807aa98U, 0x12835b01U, 0x243185beU, 0x550c7dc3U,
  0x72be5d74U, 0x80deb1feU, 0x9bdc06a7U, 0xc19bf174U, 0xe49b69c1U, 0xefbe4786U,
  0x0fc19dc6U, 0x240ca1ccU, 0x2de92c6fU, 0x4a7484aaU, 0x5cb0a9dcU, 0x76f988daU,
  0x983e5152U, 0xa831c66dU, 0xb00327c8U, 0xbf597fc7U, 0xc6e00bf3U, 0xd5a79147U,
  0x06ca6351U, 0x14292967U, 0x27b70a85U, 0x2e1b2138U, 0x4d2c6dfcU, 0x53380d13U,
  0x650a7354U, 0x766a0abbU, 0x81c2c92eU, 0x92722c85U, 0xa2bfe8a1U, 0xa81a664bU,
  0xc24b8b70U, 0xc76c51a3U, 0xd192e819U, 0xd6990624U, 0xf40e3585U, 0x106aa070U,
  0x19a4c116U, 0x1e376c08U, 0x2748774cU, 0x34b0bcb5U, 0x391c0cb3U, 0x4ed8aa4aU,
  0x5b9cca4fU, 0x682e6ff3U, 0x748f82eeU, 0x78a5636fU, 0x84c87814U, 0x8cc70208U,
  0x90befffaU, 0xa4506cebU, 0xbef9a3f7U, 0xc67178f2U,
]

///|
let sha512_k : FixedArray[UInt64] = [
  0x428a2f98d728ae22UL, 0x7137449123ef65cdUL, 0xb5c0fbcfec4d3b2fUL, 0xe9b5dba58189dbbcUL,
  0x3956c25bf348b538UL, 0x59f111f1b605d019UL, 0x923f82a4af194f9bUL, 0xab1c5ed5da6d8118UL,
  0xd807aa98a3030242UL, 0x12835b0145706fbeUL, 0x243185be4ee4b28cUL, 0x550c7dc3d5ffb4e2UL,
  0x72be5d74f27b896fUL, 0x80deb1fe3b1696b1UL, 0x9bdc06a725c71235UL, 0xc19bf174cf692694UL,
  0xe49b69c19ef14ad2UL, 0xefbe4786384f25e3UL, 0x0fc19dc68b8cd5b5UL, 0x240ca1cc77ac9c65UL,
  0x2de92c6f592b0275UL, 0x4a7484aa6ea6e483UL, 0x5cb0a9dcbd41fbd4UL, 0x76f988da831153b5UL,
  0x983e5152ee66dfabUL, 0xa831c66d2db43210UL, 0xb00327c898fb213fUL, 0xbf597fc7beef0ee4UL,
  0xc6e00bf33da88fc2UL, 0xd5a79147930aa725UL, 0x06ca6351e003826fUL, 0x142929670a0e6e70UL,
  0x27b70a8546d22ffcUL, 0x2e1b21385c26c926UL, 0x4d2c6dfc5ac42aedUL, 0x53380d139d95b3dfUL,
  0x650a73548baf63deUL, 0x766a0abb3c77b2a8UL, 0x81c2c92e47edaee6UL, 0x92722c851482353bUL,
  0xa2bfe8a14cf10364UL, 0xa81a664bbc423001UL, 0xc24b8b70d0f89791UL, 0xc76c51a30654be30UL,
  0xd192e819d6ef5218UL, 0xd69906245565a910UL, 0xf40e35855771202aUL, 0x106aa07032bbd1b8UL,
  0x19a4c116b8d2d0c8UL, 0x1e376c085141ab53UL, 0x2748774cdf8eeb99UL, 0x34b0bcb5e19b48a8UL,
  0x391c0cb3c5c95a63UL, 0x4ed8aa4ae3418acbUL, 0x5b9cca4f7763e373UL, 0x682e6ff3d6b2b8a3UL,
  0x748f82ee5defb2fcUL, 0x78a5636f43172f60UL, 0x84c87814a1f0ab72UL, 0x8cc702081a6439ecUL,
  0x90befffa23631e28UL, 0xa4506cebde82bde9UL, 0xbef9a3f7b2c67915UL, 0xc67178f2e372532bUL,
  0xca273eceea26619cUL, 0xd186b8c721c0c207UL, 0xeada7dd6cde0eb1eUL, 0xf57d4f7fee6ed178UL,
  0x06f067aa72176fbaUL, 0x0a637dc5a2c898a6UL, 0x113f9804bef90daeUL, 0x1b710b35131c471bUL,
  0x28db77f523047d84UL, 0x32caab7b40c72493UL, 0x3c9ebe0a15c9bebcUL, 0x431d67c49c100d4cUL,
  0x4cc5d4becb3e42b6UL, 0x597f299cfc657e2aUL, 0x5fcb6fab3ad6faecUL, 0x6c44198c4a475817UL,
]

///|
fn rotr32(x : UInt, n : Int) -> UInt {
  (x >> n) | (x << (32 - n))
}

///|
fn rotr64(x : UInt64, n : Int) -> UInt64 {
  (x >> n) | (x << (64 - n))
}

///|
/// FIPS 180-4 SHA-256 returning exact 32-byte digest.
pub fn sha256(data : Bytes) -> Bytes {
  let msg_len = data.length()
  let bit_len : UInt64 = msg_len.to_uint64() * 8UL
  let rem = (msg_len + 1 + 8) % 64
  let pad_zeros = if rem == 0 { 0 } else { 64 - rem }
  let total = msg_len + 1 + pad_zeros + 8
  let padded : FixedArray[Byte] = FixedArray::make(total, b'\x00')
  for i = 0; i < msg_len; i = i + 1 {
    padded[i] = data[i]
  }
  padded[msg_len] = b'\x80'
  for i = 0; i < 8; i = i + 1 {
    let shift = (7 - i) * 8
    padded[total - 8 + i] = ((bit_len >> shift) & 0xffUL).to_byte()
  }

  let mut h0 : UInt = 0x6a09e667U
  let mut h1 : UInt = 0xbb67ae85U
  let mut h2 : UInt = 0x3c6ef372U
  let mut h3 : UInt = 0xa54ff53aU
  let mut h4 : UInt = 0x510e527fU
  let mut h5 : UInt = 0x9b05688cU
  let mut h6 : UInt = 0x1f83d9abU
  let mut h7 : UInt = 0x5be0cd19U

  let w : FixedArray[UInt] = FixedArray::make(64, 0U)
  let mut off = 0
  while off < total {
    for i = 0; i < 16; i = i + 1 {
      let j = off + i * 4
      w[i] = (padded[j].to_uint() << 24) |
        (padded[j + 1].to_uint() << 16) |
        (padded[j + 2].to_uint() << 8) |
        padded[j + 3].to_uint()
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
      let ch = (e & f) ^ (e.lnot() & g)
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

  let hs : FixedArray[UInt] = [h0, h1, h2, h3, h4, h5, h6, h7]
  let out : FixedArray[Byte] = FixedArray::make(32, b'\x00')
  for i = 0; i < 8; i = i + 1 {
    let v = hs[i]
    out[i * 4] = ((v >> 24) & 0xffU).to_byte()
    out[i * 4 + 1] = ((v >> 16) & 0xffU).to_byte()
    out[i * 4 + 2] = ((v >> 8) & 0xffU).to_byte()
    out[i * 4 + 3] = (v & 0xffU).to_byte()
  }
  Bytes::from_array(out)
}

///|
/// FIPS 180-4 SHA-256 returning 64-char lowercase hex string.
pub fn sha256_hex(data : Bytes) -> String {
  bytes_to_hex(sha256(data))
}

///|
/// FIPS 180-4 SHA-512 returning exact 64-byte digest.
pub fn sha512(data : Bytes) -> Bytes {
  let msg_len = data.length()
  let bit_len_lo : UInt64 = msg_len.to_uint64() * 8UL
  let bit_len_hi : UInt64 = msg_len.to_uint64() >> 61
  let rem = (msg_len + 1 + 16) % 128
  let pad_zeros = if rem == 0 { 0 } else { 128 - rem }
  let total = msg_len + 1 + pad_zeros + 16
  let padded : FixedArray[Byte] = FixedArray::make(total, b'\x00')
  for i = 0; i < msg_len; i = i + 1 {
    padded[i] = data[i]
  }
  padded[msg_len] = b'\x80'
  for i = 0; i < 8; i = i + 1 {
    let shift = (7 - i) * 8
    padded[total - 16 + i] = ((bit_len_hi >> shift) & 0xffUL).to_byte()
    padded[total - 8 + i] = ((bit_len_lo >> shift) & 0xffUL).to_byte()
  }

  let mut h0 : UInt64 = 0x6a09e667f3bcc908UL
  let mut h1 : UInt64 = 0xbb67ae8584caa73bUL
  let mut h2 : UInt64 = 0x3c6ef372fe94f82bUL
  let mut h3 : UInt64 = 0xa54ff53a5f1d36f1UL
  let mut h4 : UInt64 = 0x510e527fade682d1UL
  let mut h5 : UInt64 = 0x9b05688c2b3e6c1fUL
  let mut h6 : UInt64 = 0x1f83d9abfb41bd6bUL
  let mut h7 : UInt64 = 0x5be0cd19137e2179UL

  let w : FixedArray[UInt64] = FixedArray::make(80, 0UL)
  let mut off = 0
  while off < total {
    for i = 0; i < 16; i = i + 1 {
      let j = off + i * 8
      w[i] = (padded[j].to_uint64() << 56) |
        (padded[j + 1].to_uint64() << 48) |
        (padded[j + 2].to_uint64() << 40) |
        (padded[j + 3].to_uint64() << 32) |
        (padded[j + 4].to_uint64() << 24) |
        (padded[j + 5].to_uint64() << 16) |
        (padded[j + 6].to_uint64() << 8) |
        padded[j + 7].to_uint64()
    }
    for i = 16; i < 80; i = i + 1 {
      let s0 = rotr64(w[i - 15], 1) ^ rotr64(w[i - 15], 8) ^ (w[i - 15] >> 7)
      let s1 = rotr64(w[i - 2], 19) ^ rotr64(w[i - 2], 61) ^ (w[i - 2] >> 6)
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
    for i = 0; i < 80; i = i + 1 {
      let s1 = rotr64(e, 14) ^ rotr64(e, 18) ^ rotr64(e, 41)
      let ch = (e & f) ^ (e.lnot() & g)
      let temp1 = h + s1 + ch + sha512_k[i] + w[i]
      let s0 = rotr64(a, 28) ^ rotr64(a, 34) ^ rotr64(a, 39)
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
    off = off + 128
  }

  let hs : FixedArray[UInt64] = [h0, h1, h2, h3, h4, h5, h6, h7]
  let out : FixedArray[Byte] = FixedArray::make(64, b'\x00')
  for i = 0; i < 8; i = i + 1 {
    let v = hs[i]
    for k = 0; k < 8; k = k + 1 {
      let shift = (7 - k) * 8
      out[i * 8 + k] = ((v >> shift) & 0xffUL).to_byte()
    }
  }
  Bytes::from_array(out)
}

///|
/// Constant-time byte slice equality.
pub fn ct_bytes_eq(a : Bytes, b : Bytes) -> Bool {
  if a.length() != b.length() {
    return false
  }
  let mut diff = 0
  for i = 0; i < a.length(); i = i + 1 {
    diff = diff | (a[i].to_int() ^ b[i].to_int())
  }
  diff == 0
}

///|
/// Concatenate an array of byte buffers into one `Bytes`.
pub fn concat_bytes(parts : Array[Bytes]) -> Bytes {
  let mut total = 0
  for p in parts {
    total = total + p.length()
  }
  let out : FixedArray[Byte] = FixedArray::make(total, b'\x00')
  let mut pos = 0
  for p in parts {
    for i = 0; i < p.length(); i = i + 1 {
      out[pos] = p[i]
      pos = pos + 1
    }
  }
  Bytes::from_array(out)
}

///|
/// Slice `Bytes` from `[start, start + len)` returning a newly owned `Bytes`.
/// Validates bounds safely without integer wraparound (never allocates negative or OOB length).
pub fn slice_bytes(data : Bytes, start : Int, len : Int) -> Bytes {
  let n = data.length()
  if start < 0 || len <= 0 || start > n || len > n - start {
    return Bytes::from_array([])
  }
  let out : FixedArray[Byte] = FixedArray::make(len, b'\x00')
  for i = 0; i < len; i = i + 1 {
    out[i] = data[start + i]
  }
  Bytes::from_array(out)
}

///|
/// Checked slice returning `Err(PkiError::DerMalformed)` when `[start, start + len)` is out of bounds.
pub fn checked_slice_bytes(
  data : Bytes,
  start : Int,
  len : Int,
) -> Result[Bytes, PkiError] {
  let n = data.length()
  if start < 0 || len < 0 || start > n || len > n - start {
    return Err(
      PkiError::DerMalformed("byte slice out of bounds or negative length"),
    )
  }
  if len == 0 {
    return Ok(Bytes::from_array([]))
  }
  let out : FixedArray[Byte] = FixedArray::make(len, b'\x00')
  for i = 0; i < len; i = i + 1 {
    out[i] = data[start + i]
  }
  Ok(Bytes::from_array(out))
}

///|
/// Lexicographic unsigned byte comparison (-1, 0, +1).
pub fn compare_bytes(a : Bytes, b : Bytes) -> Int {
  let min_len = if a.length() < b.length() { a.length() } else { b.length() }
  for i = 0; i < min_len; i = i + 1 {
    let av = a[i].to_int()
    let bv = b[i].to_int()
    if av < bv {
      return -1
    }
    if av > bv {
      return 1
    }
  }
  if a.length() < b.length() {
    -1
  } else if a.length() > b.length() {
    1
  } else {
    0
  }
}

///|
fn hex_nibble_char(v : Int) -> Char {
  if v < 10 {
    Int::unsafe_to_char(48 + v)
  } else {
    Int::unsafe_to_char(87 + v)
  }
}

///|
/// Encode bytes as lowercase hexadecimal string.
pub fn bytes_to_hex(data : Bytes) -> String {
  let sb = StringBuilder()
  for i = 0; i < data.length(); i = i + 1 {
    let b = data[i].to_int()
    sb.write_char(hex_nibble_char((b >> 4) & 0x0f))
    sb.write_char(hex_nibble_char(b & 0x0f))
  }
  sb.to_string()
}

///|
fn decode_hex_nibble(code : Int, require_lower : Bool) -> Int {
  if code >= 48 && code <= 57 {
    code - 48
  } else if code >= 97 && code <= 102 {
    code - 87
  } else if !require_lower && code >= 65 && code <= 70 {
    code - 55
  } else {
    -1
  }
}

///|
/// Decode hex string to bytes. If `require_lower` is true, rejects uppercase hex digits.
pub fn hex_to_bytes(
  hex : String,
  require_lower? : Bool = false,
) -> Result[Bytes, PkiError] {
  let n = hex.length()
  if n % 2 != 0 {
    return Err(PkiError::InvalidInput("hex string must have even length"))
  }
  let out : FixedArray[Byte] = FixedArray::make(n / 2, b'\x00')
  for i = 0; i < n / 2; i = i + 1 {
    let hi = decode_hex_nibble(hex[i * 2].to_int(), require_lower)
    let lo = decode_hex_nibble(hex[i * 2 + 1].to_int(), require_lower)
    if hi < 0 || lo < 0 {
      return Err(PkiError::InvalidInput("invalid hex digit"))
    }
    out[i] = ((hi << 4) | lo).to_byte()
  }
  Ok(Bytes::from_array(out))
}

///|
/// Check whether string is exact lowercase hex of `expected_len` chars.
pub fn is_exact_lower_hex(s : String, expected_len : Int) -> Bool {
  if s.length() != expected_len {
    return false
  }
  for i = 0; i < expected_len; i = i + 1 {
    let c = s[i].to_int()
    let ok = (c >= 48 && c <= 57) || (c >= 97 && c <= 102)
    if !ok {
      return false
    }
  }
  true
}

///|
let b64_alphabet : String = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"

///|
/// Standard RFC 4648 base64 encoding.
pub fn base64_encode(data : Bytes) -> String {
  let n = data.length()
  let sb = StringBuilder()
  let mut i = 0
  while i + 3 <= n {
    let v = (data[i].to_int() << 16) |
      (data[i + 1].to_int() << 8) |
      data[i + 2].to_int()
    sb.write_char(Int::unsafe_to_char(b64_alphabet[(v >> 18) & 63].to_int()))
    sb.write_char(Int::unsafe_to_char(b64_alphabet[(v >> 12) & 63].to_int()))
    sb.write_char(Int::unsafe_to_char(b64_alphabet[(v >> 6) & 63].to_int()))
    sb.write_char(Int::unsafe_to_char(b64_alphabet[v & 63].to_int()))
    i = i + 3
  }
  let rem = n - i
  if rem == 1 {
    let v = data[i].to_int() << 16
    sb.write_char(Int::unsafe_to_char(b64_alphabet[(v >> 18) & 63].to_int()))
    sb.write_char(Int::unsafe_to_char(b64_alphabet[(v >> 12) & 63].to_int()))
    sb.write_char('=')
    sb.write_char('=')
  } else if rem == 2 {
    let v = (data[i].to_int() << 16) | (data[i + 1].to_int() << 8)
    sb.write_char(Int::unsafe_to_char(b64_alphabet[(v >> 18) & 63].to_int()))
    sb.write_char(Int::unsafe_to_char(b64_alphabet[(v >> 12) & 63].to_int()))
    sb.write_char(Int::unsafe_to_char(b64_alphabet[(v >> 6) & 63].to_int()))
    sb.write_char('=')
  }
  sb.to_string()
}

///|
fn b64_decode_char(code : Int) -> Int {
  if code >= 65 && code <= 90 {
    code - 65
  } else if code >= 97 && code <= 122 {
    code - 97 + 26
  } else if code >= 48 && code <= 57 {
    code - 48 + 52
  } else if code == 43 {
    62
  } else if code == 47 {
    63
  } else {
    -1
  }
}

///|
/// Strict canonical RFC 4648 base64 decoder (no whitespace, rejects non-zero padding bits).
pub fn base64_decode_strict(s : String) -> Result[Bytes, PkiError] {
  let n = s.length()
  if n == 0 || n % 4 != 0 {
    return Err(PkiError::PemMalformed("base64 length must be positive multiple of 4"))
  }
  let mut pad = 0
  if s[n - 1].to_int() == 61 {
    pad = pad + 1
    if s[n - 2].to_int() == 61 {
      pad = pad + 1
    }
  }
  let out_len = n / 4 * 3 - pad
  let out : FixedArray[Byte] = FixedArray::make(out_len, b'\x00')
  let mut out_pos = 0
  let mut i = 0
  while i < n {
    let is_last = i + 4 == n
    let c0 = s[i].to_int()
    let c1 = s[i + 1].to_int()
    let c2 = s[i + 2].to_int()
    let c3 = s[i + 3].to_int()
    let v0 = b64_decode_char(c0)
    let v1 = b64_decode_char(c1)
    if v0 < 0 || v1 < 0 {
      return Err(PkiError::PemMalformed("invalid base64 character"))
    }
    if is_last && pad == 2 {
      if c2 != 61 || c3 != 61 {
        return Err(PkiError::PemMalformed("invalid base64 padding"))
      }
      if (v1 & 0x0f) != 0 {
        return Err(PkiError::PemMalformed("non-canonical base64 padding bits"))
      }
      out[out_pos] = ((v0 << 2) | (v1 >> 4)).to_byte()
      out_pos = out_pos + 1
    } else if is_last && pad == 1 {
      let v2 = b64_decode_char(c2)
      if v2 < 0 || c3 != 61 {
        return Err(PkiError::PemMalformed("invalid base64 padding"))
      }
      if (v2 & 0x03) != 0 {
        return Err(PkiError::PemMalformed("non-canonical base64 padding bits"))
      }
      out[out_pos] = ((v0 << 2) | (v1 >> 4)).to_byte()
      out[out_pos + 1] = (((v1 & 0x0f) << 4) | (v2 >> 2)).to_byte()
      out_pos = out_pos + 2
    } else {
      let v2 = b64_decode_char(c2)
      let v3 = b64_decode_char(c3)
      if v2 < 0 || v3 < 0 {
        return Err(PkiError::PemMalformed("invalid base64 character or premature padding"))
      }
      out[out_pos] = ((v0 << 2) | (v1 >> 4)).to_byte()
      out[out_pos + 1] = (((v1 & 0x0f) << 4) | (v2 >> 2)).to_byte()
      out[out_pos + 2] = (((v2 & 0x03) << 6) | v3).to_byte()
      out_pos = out_pos + 3
    }
    i = i + 4
  }
  Ok(Bytes::from_array(out))
}

///|
/// Encode DER bytes as strict RFC 7468 `CERTIFICATE` PEM with 64-char lines.
pub fn encode_cert_pem(der : Bytes) -> String {
  let b64 = base64_encode(der)
  let sb = StringBuilder()
  sb.write_string("-----BEGIN CERTIFICATE-----\n")
  let mut i = 0
  while i < b64.length() {
    let end = if i + 64 < b64.length() { i + 64 } else { b64.length() }
    for j = i; j < end; j = j + 1 {
      sb.write_char(Int::unsafe_to_char(b64[j].to_int()))
    }
    sb.write_char('\n')
    i = end
  }
  sb.write_string("-----END CERTIFICATE-----\n")
  sb.to_string()
}

///|
/// Decode a single RFC 7468 `CERTIFICATE` PEM block strictly.
/// Rejects multiple PEM blocks, trailing data, pre/post encapsulation junk, or non-canonical base64.
pub fn decode_single_cert_pem(pem : String) -> Result[Bytes, PkiError] {
  let lines : Array[String] = []
  let mut start = 0
  for i = 0; i < pem.length(); i = i + 1 {
    if pem[i].to_int() == 10 {
      let mut end = i
      if end > start && pem[end - 1].to_int() == 13 {
        end = end - 1
      }
      let sb = StringBuilder()
      for k = start; k < end; k = k + 1 {
        sb.write_char(Int::unsafe_to_char(pem[k].to_int()))
      }
      lines.push(sb.to_string())
      start = i + 1
    }
  }
  if start < pem.length() {
    let mut end = pem.length()
    if end > start && pem[end - 1].to_int() == 13 {
      end = end - 1
    }
    let sb = StringBuilder()
    for k = start; k < end; k = k + 1 {
      sb.write_char(Int::unsafe_to_char(pem[k].to_int()))
    }
    lines.push(sb.to_string())
  }
  if lines.length() < 3 {
    return Err(PkiError::PemMalformed("PEM block too short"))
  }
  if lines[0] != "-----BEGIN CERTIFICATE-----" {
    return Err(PkiError::PemMalformed("missing or unexpected PEM header"))
  }
  let mut end_idx = -1
  for i = 1; i < lines.length(); i = i + 1 {
    if lines[i] == "-----END CERTIFICATE-----" {
      if end_idx >= 0 {
        return Err(PkiError::PemMalformed("multiple PEM end boundaries"))
      }
      end_idx = i
    } else if lines[i] == "-----BEGIN CERTIFICATE-----" {
      return Err(PkiError::PemMalformed("multiple PEM blocks rejected"))
    }
  }
  if end_idx < 2 {
    return Err(PkiError::PemMalformed("missing PEM footer or empty body"))
  }
  for i = end_idx + 1; i < lines.length(); i = i + 1 {
    if lines[i].length() > 0 {
      return Err(PkiError::PemMalformed("trailing data after PEM block"))
    }
  }
  let body = StringBuilder()
  for i = 1; i < end_idx; i = i + 1 {
    let line = lines[i]
    if line.length() == 0 || line.length() > 64 {
      return Err(PkiError::PemMalformed("invalid PEM base64 line length"))
    }
    if i < end_idx - 1 && line.length() != 64 {
      return Err(PkiError::PemMalformed("non-final PEM line must be 64 chars"))
    }
    body.write_string(line)
  }
  base64_decode_strict(body.to_string())
}
