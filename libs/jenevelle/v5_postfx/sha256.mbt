///|
/// Pure-MoonBit FIPS 180-4 SHA-256 digest helpers for `hoskinson/jenevelle/v5_postfx`
/// (`SWB6-037`, `SWB6-055`..`SWB6-063`).

///|
fn postfx_rotr32(x : UInt32, n : Int32) -> UInt32 {
  (x >> n) | (x << (32 - n))
}

///|
fn postfx_bytes_to_hex(data : Bytes) -> String {
  let hex = "0123456789abcdef"
  let sb = StringBuilder(capacity=data.length() * 2)
  for i = 0; i < data.length(); i = i + 1 {
    let b = data[i].to_int()
    sb.write_char(hex[(b >> 4) & 0xF].to_int().unsafe_to_char())
    sb.write_char(hex[b & 0xF].to_int().unsafe_to_char())
  }
  sb.to_string()
}

///|
/// Computes FIPS 180-4 SHA-256 over raw `Bytes`, returning lowercase 64-char hex.
pub fn sha256_bytes_hex(data : Bytes) -> String {
  let k : FixedArray[UInt32] = [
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
  let mut h0 : UInt32 = 0x6a09e667U
  let mut h1 : UInt32 = 0xbb67ae85U
  let mut h2 : UInt32 = 0x3c6ef372U
  let mut h3 : UInt32 = 0xa54ff53aU
  let mut h4 : UInt32 = 0x510e527fU
  let mut h5 : UInt32 = 0x9b05688cU
  let mut h6 : UInt32 = 0x1f83d9abU
  let mut h7 : UInt32 = 0x5be0cd19U
  let msg_len = data.length()
  let bit_len = msg_len.to_int64() * 8L
  let rem = (msg_len + 9) % 64
  let pad_zeros = if rem == 0 { 0 } else { 64 - rem }
  let total_len = msg_len + 1 + pad_zeros + 8
  let padded : FixedArray[Byte] = FixedArray::make(total_len, b'\x00')
  for i = 0; i < msg_len; i = i + 1 {
    padded[i] = data[i]
  }
  padded[msg_len] = b'\x80'
  for i = 0; i < 8; i = i + 1 {
    let shift = (7 - i) * 8
    padded[total_len - 8 + i] = ((bit_len >> shift) & 0xFFL).to_byte()
  }
  let w : FixedArray[UInt32] = FixedArray::make(64, 0U)
  let block_count = total_len / 64
  for blk = 0; blk < block_count; blk = blk + 1 {
    let boff = blk * 64
    for i = 0; i < 16; i = i + 1 {
      let o = boff + i * 4
      let b0 = padded[o].to_int().reinterpret_as_uint()
      let b1 = padded[o + 1].to_int().reinterpret_as_uint()
      let b2 = padded[o + 2].to_int().reinterpret_as_uint()
      let b3 = padded[o + 3].to_int().reinterpret_as_uint()
      w[i] = (b0 << 24) | (b1 << 16) | (b2 << 8) | b3
    }
    for i = 16; i < 64; i = i + 1 {
      let s0 = postfx_rotr32(w[i - 15], 7) ^
        postfx_rotr32(w[i - 15], 18) ^
        (w[i - 15] >> 3)
      let s1 = postfx_rotr32(w[i - 2], 17) ^
        postfx_rotr32(w[i - 2], 19) ^
        (w[i - 2] >> 10)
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
      let s1 = postfx_rotr32(e, 6) ^ postfx_rotr32(e, 11) ^ postfx_rotr32(e, 25)
      let ch = (e & f) ^ (e.lnot() & g)
      let temp1 = h + s1 + ch + k[i] + w[i]
      let s0 = postfx_rotr32(a, 2) ^ postfx_rotr32(a, 13) ^ postfx_rotr32(a, 22)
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
  }
  let digest : FixedArray[Byte] = FixedArray::make(32, b'\x00')
  let hs : Array[UInt32] = [h0, h1, h2, h3, h4, h5, h6, h7]
  for i = 0; i < 8; i = i + 1 {
    let v = hs[i]
    digest[i * 4] = ((v >> 24) & 0xFFU).to_byte()
    digest[i * 4 + 1] = ((v >> 16) & 0xFFU).to_byte()
    digest[i * 4 + 2] = ((v >> 8) & 0xFFU).to_byte()
    digest[i * 4 + 3] = (v & 0xFFU).to_byte()
  }
  postfx_bytes_to_hex(Bytes::from_array(digest))
}

///|
/// Computes FIPS 180-4 SHA-256 over a UTF-8 encoded `String`.
pub fn sha256_utf8_hex(text : String) -> String {
  sha256_bytes_hex(@utf8.encode(text))
}

///|
/// Returns true iff `hex` is a valid 64-character lowercase hexadecimal digest.
pub fn is_valid_sha256_hex(hex : String) -> Bool {
  if hex.length() != 64 {
    return false
  }
  for i = 0; i < 64; i = i + 1 {
    let c = hex[i].to_int()
    let is_digit = c >= 48 && c <= 57
    let is_lower_hex = c >= 97 && c <= 102
    if !is_digit && !is_lower_hex {
      return false
    }
  }
  true
}

///|
/// Verifies that a shader source string's UTF-8 SHA-256 digest exactly matches
/// `expected_sha256` (`SWB6-037`).
pub fn verify_shader_digest(source : String, expected_sha256 : String) -> Bool {
  is_valid_sha256_hex(expected_sha256) &&
  sha256_utf8_hex(source) == expected_sha256
}
