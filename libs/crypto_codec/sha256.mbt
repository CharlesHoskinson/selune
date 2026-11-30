///|
/// Pure-MoonBit FIPS 180-4 SHA-256 implementation (`SCR-007`, `SCR-008`, `SCR-017`).
/// Uses explicit 32-bit `UInt` and 64-bit `UInt64` operations with zero FFI and
/// zero ambient capabilities so `native`, `wasm`, `wasm-gc`, and `js` produce
/// bit-for-bit identical digests.

///|
let sha256_k : FixedArray[UInt32] = [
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
fn rotr32(x : UInt32, n : Int32) -> UInt32 {
  (x >> n) | (x << (32 - n))
}

///|
fn compress_words(h : FixedArray[UInt32], w : FixedArray[UInt32]) -> Unit {
  for i = 16; i < 64; i = i + 1 {
    let w15 = w[i - 15]
    let w2 = w[i - 2]
    let s0 = rotr32(w15, 7) ^ rotr32(w15, 18) ^ (w15 >> 3)
    let s1 = rotr32(w2, 17) ^ rotr32(w2, 19) ^ (w2 >> 10)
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
    let ch = (e & f) ^ ((e ^ 0xFFFF_FFFFU) & g)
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
fn compress_fixed_block(
  h : FixedArray[UInt32],
  block : FixedArray[Byte],
  w : FixedArray[UInt32],
) -> Unit {
  for i = 0; i < 16; i = i + 1 {
    let j = i * 4
    w[i] = (block[j].to_uint() << 24) |
      (block[j + 1].to_uint() << 16) |
      (block[j + 2].to_uint() << 8) |
      block[j + 3].to_uint()
  }
  compress_words(h, w)
}

///|
fn compress_bytes_block(
  h : FixedArray[UInt32],
  src : Bytes,
  offset : Int32,
  w : FixedArray[UInt32],
) -> Unit {
  for i = 0; i < 16; i = i + 1 {
    let j = offset + i * 4
    w[i] = (src[j].to_uint() << 24) |
      (src[j + 1].to_uint() << 16) |
      (src[j + 2].to_uint() << 8) |
      src[j + 3].to_uint()
  }
  compress_words(h, w)
}

///|
/// Streaming FIPS 180-4 SHA-256 hasher.
/// `finalize()` operates on a snapshot of the internal state so callers may
/// read intermediate digests without mutating the running hasher.
pub struct Sha256Hasher {
  priv h : FixedArray[UInt32]
  priv buf : FixedArray[Byte]
  priv mut buf_len : Int32
  priv mut total_bytes : UInt64
}

///|
pub fn Sha256Hasher::new() -> Sha256Hasher {
  {
    h: [
      0x6a09e667U, 0xbb67ae85U, 0x3c6ef372U, 0xa54ff53aU, 0x510e527fU, 0x9b05688cU,
      0x1f83d9abU, 0x5be0cd19U,
    ],
    buf: FixedArray::make(64, b'\x00'),
    buf_len: 0,
    total_bytes: 0UL,
  }
}

///|
pub fn Sha256Hasher::clone(self : Sha256Hasher) -> Sha256Hasher {
  let h_copy = FixedArray::make(8, 0U)
  for i = 0; i < 8; i = i + 1 {
    h_copy[i] = self.h[i]
  }
  let buf_copy = FixedArray::make(64, b'\x00')
  for i = 0; i < 64; i = i + 1 {
    buf_copy[i] = self.buf[i]
  }
  {
    h: h_copy,
    buf: buf_copy,
    buf_len: self.buf_len,
    total_bytes: self.total_bytes,
  }
}

///|
pub fn Sha256Hasher::update_byte(self : Sha256Hasher, b : Byte) -> Unit {
  self.buf[self.buf_len] = b
  self.buf_len = self.buf_len + 1
  self.total_bytes = self.total_bytes + 1UL
  if self.buf_len == 64 {
    let w = FixedArray::make(64, 0U)
    compress_fixed_block(self.h, self.buf, w)
    self.buf_len = 0
  }
}

///|
pub fn Sha256Hasher::update_slice(
  self : Sha256Hasher,
  data : Bytes,
  start : Int32,
  len : Int32,
) -> Unit {
  if len <= 0 ||
    start < 0 ||
    start > data.length() ||
    len > data.length() - start {
    return
  }
  let w = FixedArray::make(64, 0U)
  let mut pos = start
  let end = start + len
  self.total_bytes = self.total_bytes + len.to_uint64()

  if self.buf_len > 0 {
    while pos < end && self.buf_len < 64 {
      self.buf[self.buf_len] = data[pos]
      self.buf_len = self.buf_len + 1
      pos = pos + 1
    }
    if self.buf_len == 64 {
      compress_fixed_block(self.h, self.buf, w)
      self.buf_len = 0
    }
  }

  while pos + 64 <= end {
    compress_bytes_block(self.h, data, pos, w)
    pos = pos + 64
  }

  while pos < end {
    self.buf[self.buf_len] = data[pos]
    self.buf_len = self.buf_len + 1
    pos = pos + 1
  }
}

///|
pub fn Sha256Hasher::update(self : Sha256Hasher, data : Bytes) -> Unit {
  self.update_slice(data, 0, data.length())
}

///|
pub fn Sha256Hasher::update_utf8(
  self : Sha256Hasher,
  text : String,
) -> Unit raise CodecError {
  self.update(utf8_encode_strict(text))
}

///|
pub fn Sha256Hasher::finalize(self : Sha256Hasher) -> @ct.Digest32 {
  let h = FixedArray::make(8, 0U)
  for i = 0; i < 8; i = i + 1 {
    h[i] = self.h[i]
  }
  let block = FixedArray::make(64, b'\x00')
  for i = 0; i < self.buf_len; i = i + 1 {
    block[i] = self.buf[i]
  }
  let w = FixedArray::make(64, 0U)
  let mut len = self.buf_len
  block[len] = b'\x80'
  len = len + 1
  if len > 56 {
    while len < 64 {
      block[len] = b'\x00'
      len = len + 1
    }
    compress_fixed_block(h, block, w)
    for i = 0; i < 56; i = i + 1 {
      block[i] = b'\x00'
    }
  } else {
    while len < 56 {
      block[len] = b'\x00'
      len = len + 1
    }
  }
  let total_bits = self.total_bytes << 3
  block[56] = ((total_bits >> 56) & 0xFFUL).to_byte()
  block[57] = ((total_bits >> 48) & 0xFFUL).to_byte()
  block[58] = ((total_bits >> 40) & 0xFFUL).to_byte()
  block[59] = ((total_bits >> 32) & 0xFFUL).to_byte()
  block[60] = ((total_bits >> 24) & 0xFFUL).to_byte()
  block[61] = ((total_bits >> 16) & 0xFFUL).to_byte()
  block[62] = ((total_bits >> 8) & 0xFFUL).to_byte()
  block[63] = (total_bits & 0xFFUL).to_byte()
  compress_fixed_block(h, block, w)

  let out = FixedArray::make(32, b'\x00')
  for i = 0; i < 8; i = i + 1 {
    let word = h[i]
    let j = i * 4
    out[j] = ((word >> 24) & 0xFFU).to_byte()
    out[j + 1] = ((word >> 16) & 0xFFU).to_byte()
    out[j + 2] = ((word >> 8) & 0xFFU).to_byte()
    out[j + 3] = (word & 0xFFU).to_byte()
  }
  @ct.Digest32::from_fixed(out).unwrap()
}

///|
pub fn Sha256Hasher::finalize_bytes(self : Sha256Hasher) -> Bytes {
  self.finalize().to_bytes()
}

///|
pub fn Sha256Hasher::finalize_hex(self : Sha256Hasher) -> String {
  self.finalize().to_hex()
}

///|
/// One-shot pure-MoonBit SHA-256 returning `@ct.Digest32`.
pub fn sha256_digest(data : Bytes) -> @ct.Digest32 {
  let h = Sha256Hasher::new()
  h.update(data)
  h.finalize()
}

///|
/// One-shot pure-MoonBit SHA-256 returning raw 32 `Bytes`.
pub fn sha256_bytes(data : Bytes) -> Bytes {
  sha256_digest(data).to_bytes()
}

///|
/// One-shot pure-MoonBit SHA-256 returning lowercase 64-char hex.
pub fn sha256_hex(data : Bytes) -> String {
  sha256_digest(data).to_hex()
}

///|
/// One-shot pure-MoonBit SHA-256 over strict RFC 3629 UTF-8 encoding of `text`.
pub fn sha256_utf8(text : String) -> @ct.Digest32 raise CodecError {
  sha256_digest(utf8_encode_strict(text))
}

///|
/// One-shot pure-MoonBit SHA-256 over strict RFC 3629 UTF-8 returning hex.
pub fn sha256_utf8_hex(text : String) -> String raise CodecError {
  sha256_utf8(text).to_hex()
}
