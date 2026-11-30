///|
/// Pure portable FIPS 180-4 SHA-256 and canonical length-prefixed domain
/// commitment helpers (`SCR-007`, `SCR-008`, `SCR-017`).
/// Zero ambient I/O or FFI so `native`, `wasm`, `wasm-gc`, and `js` produce
/// bit-for-bit identical digests.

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
fn rotr32(x : UInt, n : Int) -> UInt {
  (x >> n) | (x << (32 - n))
}

///|
fn byte_to_u32(b : Byte) -> UInt {
  (b.to_int() & 0xFF).reinterpret_as_uint()
}

///|
/// Encodes a 32-bit integer in big-endian canonical byte order.
pub fn u32_be_bytes(v : Int) -> Bytes {
  let u = v.reinterpret_as_uint()
  let out : FixedArray[Byte] = [
    ((u >> 24) & 0xFFU).reinterpret_as_int().to_byte(),
    ((u >> 16) & 0xFFU).reinterpret_as_int().to_byte(),
    ((u >> 8) & 0xFFU).reinterpret_as_int().to_byte(),
    (u & 0xFFU).reinterpret_as_int().to_byte(),
  ]
  Bytes::from_array(out)
}

///|
/// Encodes a 64-bit integer in big-endian canonical byte order.
pub fn u64_be_bytes(v : Int64) -> Bytes {
  let u = v.reinterpret_as_uint64()
  let out : FixedArray[Byte] = [
    ((u >> 56) & 0xFFUL).to_int().to_byte(),
    ((u >> 48) & 0xFFUL).to_int().to_byte(),
    ((u >> 40) & 0xFFUL).to_int().to_byte(),
    ((u >> 32) & 0xFFUL).to_int().to_byte(),
    ((u >> 24) & 0xFFUL).to_int().to_byte(),
    ((u >> 16) & 0xFFUL).to_int().to_byte(),
    ((u >> 8) & 0xFFUL).to_int().to_byte(),
    (u & 0xFFUL).to_int().to_byte(),
  ]
  Bytes::from_array(out)
}

///|
/// Computes FIPS 180-4 SHA-256 over arbitrary bytes.
pub fn sha256_bytes(msg : Bytes) -> @ct.Digest32 {
  let msg_len = msg.length()
  let bit_len = msg_len.to_int64() * 8L
  let rem = (msg_len + 9) % 64
  let pad_zeros = if rem == 0 { 0 } else { 64 - rem }
  let total_len = msg_len + 1 + pad_zeros + 8
  let padded = FixedArray::make(total_len, b'\x00')
  for i = 0; i < msg_len; i = i + 1 {
    padded[i] = msg[i]
  }
  padded[msg_len] = b'\x80'
  let len_bytes = u64_be_bytes(bit_len)
  for i = 0; i < 8; i = i + 1 {
    padded[total_len - 8 + i] = len_bytes[i]
  }

  let mut h0 = 0x6a09e667U
  let mut h1 = 0xbb67ae85U
  let mut h2 = 0x3c6ef372U
  let mut h3 = 0xa54ff53aU
  let mut h4 = 0x510e527fU
  let mut h5 = 0x9b05688cU
  let mut h6 = 0x1f83d9abU
  let mut h7 = 0x5be0cd19U

  let w = FixedArray::make(64, 0U)
  let mut off = 0
  while off < total_len {
    for i = 0; i < 16; i = i + 1 {
      let j = off + i * 4
      w[i] = (byte_to_u32(padded[j]) << 24) |
        (byte_to_u32(padded[j + 1]) << 16) |
        (byte_to_u32(padded[j + 2]) << 8) |
        byte_to_u32(padded[j + 3])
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
  let out = FixedArray::make(32, b'\x00')
  for i = 0; i < 8; i = i + 1 {
    let v = hs[i]
    out[i * 4] = ((v >> 24) & 0xFFU).reinterpret_as_int().to_byte()
    out[i * 4 + 1] = ((v >> 16) & 0xFFU).reinterpret_as_int().to_byte()
    out[i * 4 + 2] = ((v >> 8) & 0xFFU).reinterpret_as_int().to_byte()
    out[i * 4 + 3] = (v & 0xFFU).reinterpret_as_int().to_byte()
  }
  @ct.Digest32::from_fixed(out).unwrap()
}

///|
fn append_bytes_to(buf : Array[Byte], src : Bytes) -> Unit {
  for i = 0; i < src.length(); i = i + 1 {
    buf.push(src[i])
  }
}

///|
/// Computes a length-prefixed, domain-separated SHA-256 commitment.
pub fn sha256_domain(domain : String, chunks : Array[Bytes]) -> @ct.Digest32 {
  let domain_bytes = @utf8.encode(domain)
  let buf : Array[Byte] = []
  append_bytes_to(buf, u32_be_bytes(domain_bytes.length()))
  append_bytes_to(buf, domain_bytes)
  append_bytes_to(buf, u32_be_bytes(chunks.length()))
  for chunk in chunks {
    append_bytes_to(buf, u32_be_bytes(chunk.length()))
    append_bytes_to(buf, chunk)
  }
  sha256_bytes(Bytes::from_array(buf))
}
