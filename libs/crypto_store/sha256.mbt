///|
/// Pure portable FIPS 180-4 SHA-256 and canonical byte/hex helpers.
/// Zero external FFI or ambient I/O: produces bit-identical digests across
/// `native`, `wasm`, `wasm-gc`, and `js` (`SCR-007`, `SCR-008`, `SCR-018`).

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
fn compress_block(
  h : FixedArray[UInt],
  block : FixedArray[Byte],
  offset : Int,
) -> Unit {
  let w = FixedArray::make(64, 0U)
  for i = 0; i < 16; i = i + 1 {
    let base = offset + i * 4
    w[i] = (block[base].to_uint() << 24) |
      (block[base + 1].to_uint() << 16) |
      (block[base + 2].to_uint() << 8) |
      block[base + 3].to_uint()
  }
  for i = 16; i < 64; i = i + 1 {
    let s0 = rotr32(w[i - 15], 7) ^ rotr32(w[i - 15], 18) ^ (w[i - 15] >> 3)
    let s1 = rotr32(w[i - 2], 17) ^ rotr32(w[i - 2], 19) ^ (w[i - 2] >> 10)
    w[i] = w[i - 16] + s0 + w[i - 7] + s1
  }
  let mut a = h[0]
  let mut b = h[1]
  let mut c = h[2]
  let mut d = h[3]
  let mut e = h[4]
  let mut f = h[5]
  let mut g = h[6]
  let mut hh = h[7]
  for i = 0; i < 64; i = i + 1 {
    let s1 = rotr32(e, 6) ^ rotr32(e, 11) ^ rotr32(e, 25)
    let ch = (e & f) ^ (e.lnot() & g)
    let temp1 = hh + s1 + ch + sha256_k[i] + w[i]
    let s0 = rotr32(a, 2) ^ rotr32(a, 13) ^ rotr32(a, 22)
    let maj = (a & b) ^ (a & c) ^ (b & c)
    let temp2 = s0 + maj
    hh = g
    g = f
    f = e
    e = d + temp1
    d = c
    c = b
    b = a
    a = temp1 + temp2
  }
  h[0] = h[0] + a
  h[1] = h[1] + b
  h[2] = h[2] + c
  h[3] = h[3] + d
  h[4] = h[4] + e
  h[5] = h[5] + f
  h[6] = h[6] + g
  h[7] = h[7] + hh
}

///|
/// Compute FIPS 180-4 SHA-256 over the first `len` bytes of `data`.
pub fn sha256_fixed(data : FixedArray[Byte], len : Int) -> @ct.Digest32 {
  let msg_len = if len < 0 {
    0
  } else if len > data.length() {
    data.length()
  } else {
    len
  }
  let rem = (msg_len + 1 + 8) % 64
  let pad_zero = if rem == 0 { 0 } else { 64 - rem }
  let total_len = msg_len + 1 + pad_zero + 8
  let padded = FixedArray::make(total_len, b'\x00')
  for i = 0; i < msg_len; i = i + 1 {
    padded[i] = data[i]
  }
  padded[msg_len] = b'\x80'
  let bit_len : UInt64 = msg_len.to_uint64() * 8UL
  for i = 0; i < 8; i = i + 1 {
    let shift = (7 - i) * 8
    padded[total_len - 8 + i] = ((bit_len >> shift) & 0xFFUL).to_byte()
  }
  let h : FixedArray[UInt] = [
    0x6a09e667U, 0xbb67ae85U, 0x3c6ef372U, 0xa54ff53aU, 0x510e527fU, 0x9b05688cU, 0x1f83d9abU,
    0x5be0cd19U,
  ]
  let mut off = 0
  while off < total_len {
    compress_block(h, padded, off)
    off = off + 64
  }
  let out = FixedArray::make(32, b'\x00')
  for i = 0; i < 8; i = i + 1 {
    let word = h[i]
    out[i * 4] = ((word >> 24) & 0xFFU).to_byte()
    out[i * 4 + 1] = ((word >> 16) & 0xFFU).to_byte()
    out[i * 4 + 2] = ((word >> 8) & 0xFFU).to_byte()
    out[i * 4 + 3] = (word & 0xFFU).to_byte()
  }
  @ct.Digest32::from_fixed(out).unwrap()
}

///|
/// Compute FIPS 180-4 SHA-256 over immutable `Bytes`.
pub fn sha256_bytes(data : Bytes) -> @ct.Digest32 {
  let n = data.length()
  let buf = FixedArray::make(n, b'\x00')
  for i = 0; i < n; i = i + 1 {
    buf[i] = data[i]
  }
  sha256_fixed(buf, n)
}

///|
/// Canonical UTF-8 encoding of a MoonBit `String` (handles full Unicode scalar values).
pub fn utf8_encode(text : String) -> Bytes {
  let out : Array[Byte] = []
  for ch in text {
    let cp = ch.to_int()
    if cp < 0x80 {
      out.push(cp.to_byte())
    } else if cp < 0x800 {
      out.push((0xC0 | (cp >> 6)).to_byte())
      out.push((0x80 | (cp & 0x3F)).to_byte())
    } else if cp < 0x10000 {
      out.push((0xE0 | (cp >> 12)).to_byte())
      out.push((0x80 | ((cp >> 6) & 0x3F)).to_byte())
      out.push((0x80 | (cp & 0x3F)).to_byte())
    } else {
      out.push((0xF0 | (cp >> 18)).to_byte())
      out.push((0x80 | ((cp >> 12) & 0x3F)).to_byte())
      out.push((0x80 | ((cp >> 6) & 0x3F)).to_byte())
      out.push((0x80 | (cp & 0x3F)).to_byte())
    }
  }
  Bytes::from_array(out)
}

///|
/// Compute FIPS 180-4 SHA-256 over the UTF-8 encoding of `text`.
pub fn sha256_utf8(text : String) -> @ct.Digest32 {
  sha256_bytes(utf8_encode(text))
}

///|
/// Encode arbitrary bytes to lowercase hexadecimal.
pub fn bytes_to_hex(data : Bytes) -> String {
  let lut = "0123456789abcdef"
  let sb = StringBuilder(capacity=data.length() * 2)
  for i = 0; i < data.length(); i = i + 1 {
    let b = data[i].to_int()
    sb.write_char(lut.get_char((b >> 4) & 0xF).unwrap())
    sb.write_char(lut.get_char(b & 0xF).unwrap())
  }
  sb.to_string()
}

///|
fn hex_nibble(cu : Int) -> Int {
  if cu >= 48 && cu <= 57 {
    cu - 48
  } else if cu >= 97 && cu <= 102 {
    cu - 97 + 10
  } else if cu >= 65 && cu <= 70 {
    cu - 65 + 10
  } else {
    -1
  }
}

///|
/// Strictly decode even-length hexadecimal into `Bytes` (rejects invalid chars or odd length).
pub fn hex_to_bytes(hex : String) -> Bytes? {
  let n = hex.length()
  if n % 2 != 0 {
    return None
  }
  let out = FixedArray::make(n / 2, b'\x00')
  for i = 0; i < n / 2; i = i + 1 {
    let hi = hex_nibble(hex.code_unit_at(i * 2).to_int())
    let lo = hex_nibble(hex.code_unit_at(i * 2 + 1).to_int())
    if hi < 0 || lo < 0 {
      return None
    }
    out[i] = ((hi << 4) | lo).to_byte()
  }
  Some(Bytes::from_array(out))
}

///|
/// Strictly parse a 64-character lowercase/uppercase hex string into `Digest32`.
pub fn hex_to_digest32(hex : String) -> @ct.Digest32? {
  if hex.length() != 64 {
    return None
  }
  match hex_to_bytes(hex) {
    Some(b) => @ct.Digest32::from_bytes(b)
    None => None
  }
}

///|
/// Constant-time byte slice equality.
pub fn bytes_eq_ct(a : Bytes, b : Bytes) -> Bool {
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
/// Lexicographic comparison of two `Bytes` values (-1, 0, +1).
pub fn compare_bytes_lex(a : Bytes, b : Bytes) -> Int {
  let min_len = if a.length() < b.length() { a.length() } else { b.length() }
  for i = 0; i < min_len; i = i + 1 {
    let ai = a[i].to_int()
    let bi = b[i].to_int()
    if ai < bi {
      return -1
    } else if ai > bi {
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
