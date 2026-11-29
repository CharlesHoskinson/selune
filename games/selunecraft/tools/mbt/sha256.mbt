///| Pure MoonBit FIPS 180-4 SHA-256 implementation (zero external dependencies).

///|
let sha256_k : FixedArray[UInt] = [
  0x428a2f98U, 0x71374491U, 0xb5c0fbcfU, 0xe9b5dba5U,
  0x3956c25bU, 0x59f111f1U, 0x923f82a4U, 0xab1c5ed5U,
  0xd807aa98U, 0x12835b01U, 0x243185beU, 0x550c7dc3U,
  0x72be5d74U, 0x80deb1feU, 0x9bdc06a7U, 0xc19bf174U,
  0xe49b69c1U, 0xefbe4786U, 0x0fc19dc6U, 0x240ca1ccU,
  0x2de92c6fU, 0x4a7484aaU, 0x5cb0a9dcU, 0x76f988daU,
  0x983e5152U, 0xa831c66dU, 0xb00327c8U, 0xbf597fc7U,
  0xc6e00bf3U, 0xd5a79147U, 0x06ca6351U, 0x14292967U,
  0x27b70a85U, 0x2e1b2138U, 0x4d2c6dfcU, 0x53380d13U,
  0x650a7354U, 0x766a0abbU, 0x81c2c92eU, 0x92722c85U,
  0xa2bfe8a1U, 0xa81a664bU, 0xc24b8b70U, 0xc76c51a3U,
  0xd192e819U, 0xd6990624U, 0xf40e3585U, 0x106aa070U,
  0x19a4c116U, 0x1e376c08U, 0x2748774cU, 0x34b0bcb5U,
  0x391c0cb3U, 0x4ed8aa4aU, 0x5b9cca4fU, 0x682e6ff3U,
  0x748f82eeU, 0x78a5636fU, 0x84c87814U, 0x8cc70208U,
  0x90befffaU, 0xa4506cebU, 0xbef9a3f7U, 0xc67178f2U,
]

///|
fn rotr32(x : UInt, n : Int) -> UInt {
  (x >> n) | (x << (32 - n))
}

///|
fn hex_nibble(n : UInt) -> Char {
  let v = n.reinterpret_as_int() & 0xF
  if v < 10 {
    (48 + v).unsafe_to_char()
  } else {
    (97 + (v - 10)).unsafe_to_char()
  }
}

///|
fn append_u32_hex(buf : StringBuilder, x : UInt) -> Unit {
  for shift = 28; shift >= 0; shift = shift - 4 {
    buf.write_char(hex_nibble((x >> shift) & 0xFU))
  }
}

///| Compute lowercase 64-character hex SHA-256 digest of raw bytes.
fn sha256_bytes(data : Bytes) -> String {
  let mlen = data.length()
  let bit_len = mlen.to_uint64() * 8UL
  let padded_len = (mlen + 9 + 63) / 64 * 64
  let msg = FixedArray::make(padded_len, b'\x00')
  for i = 0; i < mlen; i = i + 1 {
    msg[i] = data[i]
  }
  msg[mlen] = b'\x80'
  for i = 0; i < 8; i = i + 1 {
    let shift = (7 - i) * 8
    msg[padded_len - 8 + i] = ((bit_len >> shift) & 0xFFUL).to_byte()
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
  let mut offset = 0
  while offset < padded_len {
    for i = 0; i < 16; i = i + 1 {
      let j = offset + i * 4
      w[i] = (msg[j].to_uint() << 24) |
        (msg[j + 1].to_uint() << 16) |
        (msg[j + 2].to_uint() << 8) |
        msg[j + 3].to_uint()
    }
    for i = 16; i < 64; i = i + 1 {
      let x0 = w[i - 15]
      let s0 = rotr32(x0, 7) ^ rotr32(x0, 18) ^ (x0 >> 3)
      let x1 = w[i - 2]
      let s1 = rotr32(x1, 17) ^ rotr32(x1, 19) ^ (x1 >> 10)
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
    offset = offset + 64
  }

  let out = StringBuilder()
  append_u32_hex(out, h0)
  append_u32_hex(out, h1)
  append_u32_hex(out, h2)
  append_u32_hex(out, h3)
  append_u32_hex(out, h4)
  append_u32_hex(out, h5)
  append_u32_hex(out, h6)
  append_u32_hex(out, h7)
  out.to_string()
}
