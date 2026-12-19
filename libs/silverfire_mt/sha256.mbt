///|
/// Pure portable FIPS 180-4 streaming SHA-256, strict UTF-8 helpers (backed by
/// `@encoding/utf8`), and little-endian integer framing helpers for
/// `hoskinson/silverfire_mt` (`Q10-07`).
/// Zero crypto or Cardano package imports; bit-identical across all 4 targets
/// (`native`, `wasm`, `wasm-gc`, `js`).

///|
let sfmt_sha256_k : FixedArray[UInt] = [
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
fn sfmt_rotr32(x : UInt, n : Int) -> UInt {
  (x >> n) | (x << (32 - n))
}

///|
/// Streaming FIPS 180-4 SHA-256 hasher (zero external dependencies).
pub struct Sha256Hasher {
  priv state : FixedArray[UInt]
  priv block : FixedArray[Byte]
  priv mut block_len : Int
  priv mut total_bytes : UInt64
}

///|
pub fn Sha256Hasher::new() -> Sha256Hasher {
  {
    state: [
      0x6a09e667U, 0xbb67ae85U, 0x3c6ef372U, 0xa54ff53aU,
      0x510e527fU, 0x9b05688cU, 0x1f83d9abU, 0x5be0cd19U,
    ],
    block: FixedArray::make(64, b'\x00'),
    block_len: 0,
    total_bytes: 0UL,
  }
}

///|
fn Sha256Hasher::compress_block(
  self : Sha256Hasher,
  src : FixedArray[Byte],
  off : Int,
) -> Unit {
  let w = FixedArray::make(64, 0U)
  for i = 0; i < 16; i = i + 1 {
    let idx = off + i * 4
    w[i] = (src[idx].to_uint() << 24) |
      (src[idx + 1].to_uint() << 16) |
      (src[idx + 2].to_uint() << 8) |
      src[idx + 3].to_uint()
  }
  for i = 16; i < 64; i = i + 1 {
    let s0 = sfmt_rotr32(w[i - 15], 7) ^
      sfmt_rotr32(w[i - 15], 18) ^
      (w[i - 15] >> 3)
    let s1 = sfmt_rotr32(w[i - 2], 17) ^
      sfmt_rotr32(w[i - 2], 19) ^
      (w[i - 2] >> 10)
    w[i] = w[i - 16] + s0 + w[i - 7] + s1
  }
  let mut a = self.state[0]
  let mut b = self.state[1]
  let mut c = self.state[2]
  let mut d = self.state[3]
  let mut e = self.state[4]
  let mut f = self.state[5]
  let mut g = self.state[6]
  let mut h = self.state[7]
  for i = 0; i < 64; i = i + 1 {
    let big_s1 = sfmt_rotr32(e, 6) ^ sfmt_rotr32(e, 11) ^ sfmt_rotr32(e, 25)
    let ch = (e & f) ^ ((e ^ 0xFFFFFFFFU) & g)
    let temp1 = h + big_s1 + ch + sfmt_sha256_k[i] + w[i]
    let big_s0 = sfmt_rotr32(a, 2) ^ sfmt_rotr32(a, 13) ^ sfmt_rotr32(a, 22)
    let maj = (a & b) ^ (a & c) ^ (b & c)
    let temp2 = big_s0 + maj
    h = g
    g = f
    f = e
    e = d + temp1
    d = c
    c = b
    b = a
    a = temp1 + temp2
  }
  self.state[0] = self.state[0] + a
  self.state[1] = self.state[1] + b
  self.state[2] = self.state[2] + c
  self.state[3] = self.state[3] + d
  self.state[4] = self.state[4] + e
  self.state[5] = self.state[5] + f
  self.state[6] = self.state[6] + g
  self.state[7] = self.state[7] + h
}

///|
pub fn Sha256Hasher::update(self : Sha256Hasher, data : Bytes) -> Unit {
  let len = data.length()
  if len == 0 {
    return
  }
  self.total_bytes = self.total_bytes + len.to_uint64()
  let mut pos = 0
  if self.block_len > 0 {
    let need = 64 - self.block_len
    let take = if len < need { len } else { need }
    self.block.blit_from_bytes(self.block_len, data, 0, take)
    self.block_len = self.block_len + take
    pos = pos + take
    if self.block_len == 64 {
      self.compress_block(self.block, 0)
      self.block_len = 0
    }
  }
  while pos + 64 <= len {
    self.block.blit_from_bytes(0, data, pos, 64)
    self.compress_block(self.block, 0)
    pos = pos + 64
  }
  if pos < len {
    let rem = len - pos
    self.block.blit_from_bytes(0, data, pos, rem)
    self.block_len = rem
  }
}

///|
pub fn Sha256Hasher::finalize_bytes(self : Sha256Hasher) -> Bytes {
  let bit_len = self.total_bytes * 8UL
  let pad_buf = FixedArray::make(128, b'\x00')
  let mut cur = self.block_len
  for i = 0; i < cur; i = i + 1 {
    pad_buf[i] = self.block[i]
  }
  pad_buf[cur] = b'\x80'
  cur = cur + 1
  let total_pad = if cur <= 56 { 64 } else { 128 }
  for i = 0; i < 8; i = i + 1 {
    let shift = (7 - i) * 8
    pad_buf[total_pad - 8 + i] = ((bit_len >> shift) & 0xFFUL).to_byte()
  }
  self.compress_block(pad_buf, 0)
  if total_pad == 128 {
    self.compress_block(pad_buf, 64)
  }
  let out = FixedArray::make(32, b'\x00')
  for i = 0; i < 8; i = i + 1 {
    let v = self.state[i]
    out[i * 4] = ((v >> 24) & 0xFFU).to_byte()
    out[i * 4 + 1] = ((v >> 16) & 0xFFU).to_byte()
    out[i * 4 + 2] = ((v >> 8) & 0xFFU).to_byte()
    out[i * 4 + 3] = (v & 0xFFU).to_byte()
  }
  out.unsafe_reinterpret_as_bytes()
}

///|
/// One-shot pure FIPS 180-4 SHA-256 returning 32 raw bytes.
pub fn sfmt_sha256_bytes(data : Bytes) -> Bytes {
  let h = Sha256Hasher::new()
  h.update(data)
  h.finalize_bytes()
}

///|
/// Lowercase hex encoder for raw bytes.
pub fn sfmt_bytes_to_hex(data : Bytes) -> String {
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
fn sfmt_hex_nibble(cu : Int) -> Int? {
  if cu >= 48 && cu <= 57 {
    Some(cu - 48)
  } else if cu >= 97 && cu <= 102 {
    Some(cu - 97 + 10)
  } else if cu >= 65 && cu <= 70 {
    Some(cu - 65 + 10)
  } else {
    None
  }
}

///|
/// Strict hex decoder rejecting odd length or non-hex digits.
pub fn sfmt_hex_to_bytes(hex : String) -> Result[Bytes, MtBatchError] {
  let n = hex.length()
  if (n & 1) != 0 {
    return Err(ProtocolError("odd-length hex string"))
  }
  let out = FixedArray::make(n / 2, b'\x00')
  for i = 0; i < n; i = i + 2 {
    let hi = match sfmt_hex_nibble(hex.code_unit_at(i).to_int()) {
      Some(v) => v
      None => return Err(ProtocolError("invalid hex digit"))
    }
    let lo = match sfmt_hex_nibble(hex.code_unit_at(i + 1).to_int()) {
      Some(v) => v
      None => return Err(ProtocolError("invalid hex digit"))
    }
    out[i / 2] = ((hi << 4) | lo).to_byte()
  }
  Ok(out.unsafe_reinterpret_as_bytes())
}

///|
fn sfmt_encode_u32_le(v : UInt) -> Bytes {
  let out = FixedArray::make(4, b'\x00')
  out[0] = (v & 0xFFU).to_byte()
  out[1] = ((v >> 8) & 0xFFU).to_byte()
  out[2] = ((v >> 16) & 0xFFU).to_byte()
  out[3] = ((v >> 24) & 0xFFU).to_byte()
  out.unsafe_reinterpret_as_bytes()
}

///|
/// Strict UTF-8 encoder using `@encoding/utf8`, rejecting unpaired UTF-16 surrogates.
fn sfmt_utf8_encode_strict(s : String) -> Result[Bytes, MtBatchError] {
  let n = s.length()
  let mut i = 0
  while i < n {
    let cu = s.code_unit_at(i).to_int()
    if cu >= 0xD800 && cu <= 0xDBFF {
      if i + 1 >= n {
        return Err(ProtocolError("unpaired high surrogate in UTF-8 encode"))
      }
      let lo = s.code_unit_at(i + 1).to_int()
      if lo < 0xDC00 || lo > 0xDFFF {
        return Err(ProtocolError("invalid surrogate pair in UTF-8 encode"))
      }
      i = i + 2
    } else if cu >= 0xDC00 && cu <= 0xDFFF {
      return Err(ProtocolError("unpaired low surrogate in UTF-8 encode"))
    } else {
      i = i + 1
    }
  }
  Ok(@utf8.encode(s))
}

///|
/// Strict UTF-8 decoder using `@encoding/utf8`, rejecting malformed byte sequences.
fn sfmt_utf8_decode_strict(raw : Bytes) -> Result[String, MtBatchError] {
  try Ok(@utf8.decode(raw)) catch {
    _ => Err(ProtocolError("invalid UTF-8 bytes"))
  }
}
