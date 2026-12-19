///|
/// Pure portable MoonBit FIPS 180-4 SHA-512 and RFC 8032 PureEdDSA (Ed25519)
/// signature generation and strict verification (`SCR-008`, `SCR-026`, `RB-24`).
/// Zero FFI or ambient I/O so `native`, `wasm`, `wasm-gc`, and `js` agree bit-for-bit.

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
fn rotr64(x : UInt64, n : Int) -> UInt64 {
  (x >> n) | (x << (64 - n))
}

///|
/// FIPS 180-4 SHA-512 returning exact 64-byte digest.
pub fn sha512_bytes(data : Bytes) -> Bytes {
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
fn ed_concat_bytes(parts : Array[Bytes]) -> Bytes {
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
fn ed_slice_bytes(data : Bytes, start : Int, len : Int) -> Bytes {
  let out : FixedArray[Byte] = FixedArray::make(len, b'\x00')
  for i = 0; i < len; i = i + 1 {
    out[i] = data[start + i]
  }
  Bytes::from_array(out)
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
  let sb = StringBuilder(capacity=data.length() * 2)
  for i = 0; i < data.length(); i = i + 1 {
    let b = data[i].to_int()
    sb.write_char(hex_nibble_char((b >> 4) & 0x0f))
    sb.write_char(hex_nibble_char(b & 0x0f))
  }
  sb.to_string()
}

///|
fn decode_hex_nibble_lower(code : Int) -> Int {
  if code >= 48 && code <= 57 {
    code - 48
  } else if code >= 97 && code <= 102 {
    code - 87
  } else {
    -1
  }
}

///|
/// Strict lowercase hexadecimal decoder rejecting uppercase or malformed input.
pub fn hex_to_bytes_strict(hex : String) -> Bytes? {
  let n = hex.length()
  if n % 2 != 0 {
    return None
  }
  let out : FixedArray[Byte] = FixedArray::make(n / 2, b'\x00')
  for i = 0; i < n / 2; i = i + 1 {
    let hi = decode_hex_nibble_lower(hex[i * 2].to_int())
    let lo = decode_hex_nibble_lower(hex[i * 2 + 1].to_int())
    if hi < 0 || lo < 0 {
      return None
    }
    out[i] = ((hi << 4) | lo).to_byte()
  }
  Some(Bytes::from_array(out))
}

///|
/// Field element of GF(2^255 - 19) in radix 2^25.5, as in the `ref10` code:
/// the value is `sum(l_i * 2^ceil(25.5 * i))`. Limbs are signed.
/// Limbs with an even index hold 26 bits and limbs with an odd index hold 25.
///
/// Bound contract, in units of `U_i = 2^25` (even `i`) or `2^24` (odd `i`):
/// - `gf_mul`, `gf_sq`, `gf_carry` and `gf_from_bytes` return limbs with `|l_i| <= 1.01 U_i`.
/// - `gf_mul` and `gf_sq` accept limbs with `|l_i| <= 5 U_i`.
/// - `gf_add`, `gf_sub` and `gf_neg` do not carry. `gf_add` and `gf_sub` add the
///   bounds of their inputs.
/// Thus a multiplication input can be a sum of at most 4 reduced elements.
/// The constants `gf_d`, `gf_d2` and `gf_sqrt_m1` have canonical limbs, in
/// `[0, 2 U_i)`. They are used only as multiplication inputs.
///
/// The limbs are mutable for `gf_sel` only. Points can share a `Gf`, so
/// `gf_sel` must be applied only to elements that its caller owns, as
/// `point_scalar_mult` does with its two working points.
///
/// Overflow margin: for inputs with `|l_i| <= x U_i`, the largest accumulator of
/// `gf_mul` is limb 0, with `|h_0| <= 124.5 * x^2 * 2^50`. For `x = 5` that is
/// below `2^62`. An `Int64` overflow needs `x > 8.1`.
priv struct Gf {
  mut l0 : Int64
  mut l1 : Int64
  mut l2 : Int64
  mut l3 : Int64
  mut l4 : Int64
  mut l5 : Int64
  mut l6 : Int64
  mut l7 : Int64
  mut l8 : Int64
  mut l9 : Int64
}

///|
fn gf_zero() -> Gf {
  {
    l0: 0L,
    l1: 0L,
    l2: 0L,
    l3: 0L,
    l4: 0L,
    l5: 0L,
    l6: 0L,
    l7: 0L,
    l8: 0L,
    l9: 0L,
  }
}

///|
fn gf_one() -> Gf {
  {
    l0: 1L,
    l1: 0L,
    l2: 0L,
    l3: 0L,
    l4: 0L,
    l5: 0L,
    l6: 0L,
    l7: 0L,
    l8: 0L,
    l9: 0L,
  }
}

///|
fn gf_copy(a : Gf) -> Gf {
  {
    l0: a.l0,
    l1: a.l1,
    l2: a.l2,
    l3: a.l3,
    l4: a.l4,
    l5: a.l5,
    l6: a.l6,
    l7: a.l7,
    l8: a.l8,
    l9: a.l9,
  }
}

///|
/// Curve constant `d = -121665/121666`. Canonical limbs.
let gf_d : Gf = {
  l0: 0x35978a3L,
  l1: 0xd37284L,
  l2: 0x3156ebdL,
  l3: 0x6a0a0eL,
  l4: 0x1c029L,
  l5: 0x179e898L,
  l6: 0x3a03cbbL,
  l7: 0x1ce7198L,
  l8: 0x2e2b6ffL,
  l9: 0x1480db3L,
}

///|
/// `2 * d`. Canonical limbs.
let gf_d2 : Gf = {
  l0: 0x2b2f159L,
  l1: 0x1a6e509L,
  l2: 0x22add7aL,
  l3: 0xd4141dL,
  l4: 0x38052L,
  l5: 0xf3d130L,
  l6: 0x3407977L,
  l7: 0x19ce331L,
  l8: 0x1c56dffL,
  l9: 0x901b67L,
}

///|
/// Base point x coordinate. Canonical limbs.
let gf_bx : Gf = {
  l0: 0x325d51aL,
  l1: 0x18b5823L,
  l2: 0xf6592aL,
  l3: 0x104a92dL,
  l4: 0x1a4b31dL,
  l5: 0x1d6dc5cL,
  l6: 0x27118feL,
  l7: 0x7fd814L,
  l8: 0x13cd6e5L,
  l9: 0x85a4dbL,
}

///|
/// Base point y coordinate, `4/5`. Canonical limbs.
let gf_by : Gf = {
  l0: 0x2666658L,
  l1: 0x1999999L,
  l2: 0xccccccL,
  l3: 0x1333333L,
  l4: 0x1999999L,
  l5: 0x666666L,
  l6: 0x3333333L,
  l7: 0xccccccL,
  l8: 0x2666666L,
  l9: 0x1999999L,
}

///|
/// `sqrt(-1) = 2^((p - 1) / 4)`. Canonical limbs.
let gf_sqrt_m1 : Gf = {
  l0: 0x20ea0b0L,
  l1: 0x186c9d2L,
  l2: 0x8f189dL,
  l3: 0x35697fL,
  l4: 0xbd0c60L,
  l5: 0x1fbd7a7L,
  l6: 0x2804c9eL,
  l7: 0x1e16569L,
  l8: 0x4fc1dL,
  l9: 0xae0c92L,
}

///|
/// Carries each limb into the next one and returns limbs with `|l_i| <= 1.01 U_i`.
/// One pass: the bound holds for input limbs with `|l_i| <= 2^40`.
fn gf_carry(a : Gf) -> Gf {
  let mut h0 = a.l0
  let mut h1 = a.l1
  let mut h2 = a.l2
  let mut h3 = a.l3
  let mut h4 = a.l4
  let mut h5 = a.l5
  let mut h6 = a.l6
  let mut h7 = a.l7
  let mut h8 = a.l8
  let mut h9 = a.l9
  let mut c = 0L
  c = (h9 + 16777216L) >> 25
  h0 = h0 + c * 19L
  h9 = h9 - (c << 25)
  c = (h1 + 16777216L) >> 25
  h2 = h2 + c
  h1 = h1 - (c << 25)
  c = (h3 + 16777216L) >> 25
  h4 = h4 + c
  h3 = h3 - (c << 25)
  c = (h5 + 16777216L) >> 25
  h6 = h6 + c
  h5 = h5 - (c << 25)
  c = (h7 + 16777216L) >> 25
  h8 = h8 + c
  h7 = h7 - (c << 25)
  c = (h0 + 33554432L) >> 26
  h1 = h1 + c
  h0 = h0 - (c << 26)
  c = (h2 + 33554432L) >> 26
  h3 = h3 + c
  h2 = h2 - (c << 26)
  c = (h4 + 33554432L) >> 26
  h5 = h5 + c
  h4 = h4 - (c << 26)
  c = (h6 + 33554432L) >> 26
  h7 = h7 + c
  h6 = h6 - (c << 26)
  c = (h8 + 33554432L) >> 26
  h9 = h9 + c
  h8 = h8 - (c << 26)
  {
    l0: h0,
    l1: h1,
    l2: h2,
    l3: h3,
    l4: h4,
    l5: h5,
    l6: h6,
    l7: h7,
    l8: h8,
    l9: h9,
  }
}

///|
/// Constant-time conditional swap: swaps `p` and `q` if `b = 1`, not if `b = 0`.
fn gf_sel(p : Gf, q : Gf, b : Int64) -> Unit {
  let mask = (b - 1L).lnot()
  let t0 = mask & (p.l0 ^ q.l0)
  p.l0 = p.l0 ^ t0
  q.l0 = q.l0 ^ t0
  let t1 = mask & (p.l1 ^ q.l1)
  p.l1 = p.l1 ^ t1
  q.l1 = q.l1 ^ t1
  let t2 = mask & (p.l2 ^ q.l2)
  p.l2 = p.l2 ^ t2
  q.l2 = q.l2 ^ t2
  let t3 = mask & (p.l3 ^ q.l3)
  p.l3 = p.l3 ^ t3
  q.l3 = q.l3 ^ t3
  let t4 = mask & (p.l4 ^ q.l4)
  p.l4 = p.l4 ^ t4
  q.l4 = q.l4 ^ t4
  let t5 = mask & (p.l5 ^ q.l5)
  p.l5 = p.l5 ^ t5
  q.l5 = q.l5 ^ t5
  let t6 = mask & (p.l6 ^ q.l6)
  p.l6 = p.l6 ^ t6
  q.l6 = q.l6 ^ t6
  let t7 = mask & (p.l7 ^ q.l7)
  p.l7 = p.l7 ^ t7
  q.l7 = q.l7 ^ t7
  let t8 = mask & (p.l8 ^ q.l8)
  p.l8 = p.l8 ^ t8
  q.l8 = q.l8 ^ t8
  let t9 = mask & (p.l9 ^ q.l9)
  p.l9 = p.l9 ^ t9
  q.l9 = q.l9 ^ t9
}

///|
fn gf_add(a : Gf, b : Gf) -> Gf {
  {
    l0: a.l0 + b.l0,
    l1: a.l1 + b.l1,
    l2: a.l2 + b.l2,
    l3: a.l3 + b.l3,
    l4: a.l4 + b.l4,
    l5: a.l5 + b.l5,
    l6: a.l6 + b.l6,
    l7: a.l7 + b.l7,
    l8: a.l8 + b.l8,
    l9: a.l9 + b.l9,
  }
}

///|
fn gf_sub(a : Gf, b : Gf) -> Gf {
  {
    l0: a.l0 - b.l0,
    l1: a.l1 - b.l1,
    l2: a.l2 - b.l2,
    l3: a.l3 - b.l3,
    l4: a.l4 - b.l4,
    l5: a.l5 - b.l5,
    l6: a.l6 - b.l6,
    l7: a.l7 - b.l7,
    l8: a.l8 - b.l8,
    l9: a.l9 - b.l9,
  }
}

///|
fn gf_neg(a : Gf) -> Gf {
  {
    l0: -a.l0,
    l1: -a.l1,
    l2: -a.l2,
    l3: -a.l3,
    l4: -a.l4,
    l5: -a.l5,
    l6: -a.l6,
    l7: -a.l7,
    l8: -a.l8,
    l9: -a.l9,
  }
}

///|
/// Product, with the schoolbook terms of `ref10` `fe_mul`: the term `f_i * g_j`
/// goes to limb `(i + j) mod 10`, times 2 if `i` and `j` are odd, times 19 if `i + j >= 10`.
fn gf_mul(a : Gf, b : Gf) -> Gf {
  let f0 = a.l0
  let f1 = a.l1
  let f2 = a.l2
  let f3 = a.l3
  let f4 = a.l4
  let f5 = a.l5
  let f6 = a.l6
  let f7 = a.l7
  let f8 = a.l8
  let f9 = a.l9
  let g0 = b.l0
  let g1 = b.l1
  let g2 = b.l2
  let g3 = b.l3
  let g4 = b.l4
  let g5 = b.l5
  let g6 = b.l6
  let g7 = b.l7
  let g8 = b.l8
  let g9 = b.l9
  let g1_19 = 19L * g1
  let g2_19 = 19L * g2
  let g3_19 = 19L * g3
  let g4_19 = 19L * g4
  let g5_19 = 19L * g5
  let g6_19 = 19L * g6
  let g7_19 = 19L * g7
  let g8_19 = 19L * g8
  let g9_19 = 19L * g9
  let f1_2 = 2L * f1
  let f3_2 = 2L * f3
  let f5_2 = 2L * f5
  let f7_2 = 2L * f7
  let f9_2 = 2L * f9
  let mut h0 = f0 * g0 +
    f1_2 * g9_19 +
    f2 * g8_19 +
    f3_2 * g7_19 +
    f4 * g6_19 +
    f5_2 * g5_19 +
    f6 * g4_19 +
    f7_2 * g3_19 +
    f8 * g2_19 +
    f9_2 * g1_19
  let mut h1 = f0 * g1 +
    f1 * g0 +
    f2 * g9_19 +
    f3 * g8_19 +
    f4 * g7_19 +
    f5 * g6_19 +
    f6 * g5_19 +
    f7 * g4_19 +
    f8 * g3_19 +
    f9 * g2_19
  let mut h2 = f0 * g2 +
    f1_2 * g1 +
    f2 * g0 +
    f3_2 * g9_19 +
    f4 * g8_19 +
    f5_2 * g7_19 +
    f6 * g6_19 +
    f7_2 * g5_19 +
    f8 * g4_19 +
    f9_2 * g3_19
  let mut h3 = f0 * g3 +
    f1 * g2 +
    f2 * g1 +
    f3 * g0 +
    f4 * g9_19 +
    f5 * g8_19 +
    f6 * g7_19 +
    f7 * g6_19 +
    f8 * g5_19 +
    f9 * g4_19
  let mut h4 = f0 * g4 +
    f1_2 * g3 +
    f2 * g2 +
    f3_2 * g1 +
    f4 * g0 +
    f5_2 * g9_19 +
    f6 * g8_19 +
    f7_2 * g7_19 +
    f8 * g6_19 +
    f9_2 * g5_19
  let mut h5 = f0 * g5 +
    f1 * g4 +
    f2 * g3 +
    f3 * g2 +
    f4 * g1 +
    f5 * g0 +
    f6 * g9_19 +
    f7 * g8_19 +
    f8 * g7_19 +
    f9 * g6_19
  let mut h6 = f0 * g6 +
    f1_2 * g5 +
    f2 * g4 +
    f3_2 * g3 +
    f4 * g2 +
    f5_2 * g1 +
    f6 * g0 +
    f7_2 * g9_19 +
    f8 * g8_19 +
    f9_2 * g7_19
  let mut h7 = f0 * g7 +
    f1 * g6 +
    f2 * g5 +
    f3 * g4 +
    f4 * g3 +
    f5 * g2 +
    f6 * g1 +
    f7 * g0 +
    f8 * g9_19 +
    f9 * g8_19
  let mut h8 = f0 * g8 +
    f1_2 * g7 +
    f2 * g6 +
    f3_2 * g5 +
    f4 * g4 +
    f5_2 * g3 +
    f6 * g2 +
    f7_2 * g1 +
    f8 * g0 +
    f9_2 * g9_19
  let mut h9 = f0 * g9 +
    f1 * g8 +
    f2 * g7 +
    f3 * g6 +
    f4 * g5 +
    f5 * g4 +
    f6 * g3 +
    f7 * g2 +
    f8 * g1 +
    f9 * g0
  let mut c = 0L
  c = (h0 + 33554432L) >> 26
  h1 = h1 + c
  h0 = h0 - (c << 26)
  c = (h4 + 33554432L) >> 26
  h5 = h5 + c
  h4 = h4 - (c << 26)
  c = (h1 + 16777216L) >> 25
  h2 = h2 + c
  h1 = h1 - (c << 25)
  c = (h5 + 16777216L) >> 25
  h6 = h6 + c
  h5 = h5 - (c << 25)
  c = (h2 + 33554432L) >> 26
  h3 = h3 + c
  h2 = h2 - (c << 26)
  c = (h6 + 33554432L) >> 26
  h7 = h7 + c
  h6 = h6 - (c << 26)
  c = (h3 + 16777216L) >> 25
  h4 = h4 + c
  h3 = h3 - (c << 25)
  c = (h7 + 16777216L) >> 25
  h8 = h8 + c
  h7 = h7 - (c << 25)
  c = (h4 + 33554432L) >> 26
  h5 = h5 + c
  h4 = h4 - (c << 26)
  c = (h8 + 33554432L) >> 26
  h9 = h9 + c
  h8 = h8 - (c << 26)
  c = (h9 + 16777216L) >> 25
  h0 = h0 + c * 19L
  h9 = h9 - (c << 25)
  c = (h0 + 33554432L) >> 26
  h1 = h1 + c
  h0 = h0 - (c << 26)
  {
    l0: h0,
    l1: h1,
    l2: h2,
    l3: h3,
    l4: h4,
    l5: h5,
    l6: h6,
    l7: h7,
    l8: h8,
    l9: h9,
  }
}

///|
/// Square. It has the same terms as `gf_mul(a, a)`, with each pair of equal terms merged.
fn gf_sq(a : Gf) -> Gf {
  let f0 = a.l0
  let f1 = a.l1
  let f2 = a.l2
  let f3 = a.l3
  let f4 = a.l4
  let f5 = a.l5
  let f6 = a.l6
  let f7 = a.l7
  let f8 = a.l8
  let f9 = a.l9
  let f1_2 = 2L * f1
  let f2_2 = 2L * f2
  let f3_2 = 2L * f3
  let f3_4 = 4L * f3
  let f4_2 = 2L * f4
  let f5_2 = 2L * f5
  let f5_4 = 4L * f5
  let f5_38 = 38L * f5
  let f6_2 = 2L * f6
  let f6_19 = 19L * f6
  let f6_38 = 38L * f6
  let f7_2 = 2L * f7
  let f7_4 = 4L * f7
  let f7_38 = 38L * f7
  let f7_76 = 76L * f7
  let f8_2 = 2L * f8
  let f8_19 = 19L * f8
  let f8_38 = 38L * f8
  let f9_2 = 2L * f9
  let f9_38 = 38L * f9
  let f9_76 = 76L * f9
  let mut h0 = f0 * f0 +
    f1 * f9_76 +
    f2 * f8_38 +
    f3 * f7_76 +
    f4 * f6_38 +
    f5 * f5_38
  let mut h1 = f0 * f1_2 + f2 * f9_38 + f3 * f8_38 + f4 * f7_38 + f5 * f6_38
  let mut h2 = f0 * f2_2 +
    f1 * f1_2 +
    f3 * f9_76 +
    f4 * f8_38 +
    f5 * f7_76 +
    f6 * f6_19
  let mut h3 = f0 * f3_2 + f1 * f2_2 + f4 * f9_38 + f5 * f8_38 + f6 * f7_38
  let mut h4 = f0 * f4_2 +
    f1 * f3_4 +
    f2 * f2 +
    f5 * f9_76 +
    f6 * f8_38 +
    f7 * f7_38
  let mut h5 = f0 * f5_2 + f1 * f4_2 + f2 * f3_2 + f6 * f9_38 + f7 * f8_38
  let mut h6 = f0 * f6_2 +
    f1 * f5_4 +
    f2 * f4_2 +
    f3 * f3_2 +
    f7 * f9_76 +
    f8 * f8_19
  let mut h7 = f0 * f7_2 + f1 * f6_2 + f2 * f5_2 + f3 * f4_2 + f8 * f9_38
  let mut h8 = f0 * f8_2 +
    f1 * f7_4 +
    f2 * f6_2 +
    f3 * f5_4 +
    f4 * f4 +
    f9 * f9_38
  let mut h9 = f0 * f9_2 + f1 * f8_2 + f2 * f7_2 + f3 * f6_2 + f4 * f5_2
  let mut c = 0L
  c = (h0 + 33554432L) >> 26
  h1 = h1 + c
  h0 = h0 - (c << 26)
  c = (h4 + 33554432L) >> 26
  h5 = h5 + c
  h4 = h4 - (c << 26)
  c = (h1 + 16777216L) >> 25
  h2 = h2 + c
  h1 = h1 - (c << 25)
  c = (h5 + 16777216L) >> 25
  h6 = h6 + c
  h5 = h5 - (c << 25)
  c = (h2 + 33554432L) >> 26
  h3 = h3 + c
  h2 = h2 - (c << 26)
  c = (h6 + 33554432L) >> 26
  h7 = h7 + c
  h6 = h6 - (c << 26)
  c = (h3 + 16777216L) >> 25
  h4 = h4 + c
  h3 = h3 - (c << 25)
  c = (h7 + 16777216L) >> 25
  h8 = h8 + c
  h7 = h7 - (c << 25)
  c = (h4 + 33554432L) >> 26
  h5 = h5 + c
  h4 = h4 - (c << 26)
  c = (h8 + 33554432L) >> 26
  h9 = h9 + c
  h8 = h8 - (c << 26)
  c = (h9 + 16777216L) >> 25
  h0 = h0 + c * 19L
  h9 = h9 - (c << 25)
  c = (h0 + 33554432L) >> 26
  h1 = h1 + c
  h0 = h0 - (c << 26)
  {
    l0: h0,
    l1: h1,
    l2: h2,
    l3: h3,
    l4: h4,
    l5: h5,
    l6: h6,
    l7: h7,
    l8: h8,
    l9: h9,
  }
}

///|
/// Canonical 32-byte little-endian encoding: the value reduced to `[0, p)`.
/// Constant time.
fn gf_to_bytes(n : Gf) -> Bytes {
  let r = gf_carry(n)
  let mut h0 = r.l0
  let mut h1 = r.l1
  let mut h2 = r.l2
  let mut h3 = r.l3
  let mut h4 = r.l4
  let mut h5 = r.l5
  let mut h6 = r.l6
  let mut h7 = r.l7
  let mut h8 = r.l8
  let mut h9 = r.l9
  // q = floor(value / p). The carried value is in (-p, p), so q is -1 or 0.
  let mut q = (19L * h9 + 16777216L) >> 25
  q = (h0 + q) >> 26
  q = (h1 + q) >> 25
  q = (h2 + q) >> 26
  q = (h3 + q) >> 25
  q = (h4 + q) >> 26
  q = (h5 + q) >> 25
  q = (h6 + q) >> 26
  q = (h7 + q) >> 25
  q = (h8 + q) >> 26
  q = (h9 + q) >> 25
  // value - q * p = value + 19 * q - q * 2^255. The last carry removes q * 2^255.
  h0 = h0 + 19L * q
  let mut c = 0L
  c = h0 >> 26
  h1 = h1 + c
  h0 = h0 - (c << 26)
  c = h1 >> 25
  h2 = h2 + c
  h1 = h1 - (c << 25)
  c = h2 >> 26
  h3 = h3 + c
  h2 = h2 - (c << 26)
  c = h3 >> 25
  h4 = h4 + c
  h3 = h3 - (c << 25)
  c = h4 >> 26
  h5 = h5 + c
  h4 = h4 - (c << 26)
  c = h5 >> 25
  h6 = h6 + c
  h5 = h5 - (c << 25)
  c = h6 >> 26
  h7 = h7 + c
  h6 = h6 - (c << 26)
  c = h7 >> 25
  h8 = h8 + c
  h7 = h7 - (c << 25)
  c = h8 >> 26
  h9 = h9 + c
  h8 = h8 - (c << 26)
  c = h9 >> 25
  h9 = h9 - (c << 25)
  let limbs : FixedArray[Int64] = [h0, h1, h2, h3, h4, h5, h6, h7, h8, h9]
  let out : FixedArray[Byte] = FixedArray::make(32, b'\x00')
  let mut acc = 0L
  let mut bits = 0
  let mut pos = 0
  for i = 0; i < 10; i = i + 1 {
    acc = acc | (limbs[i] << bits)
    bits = bits + 26 - (i & 1)
    while bits >= 8 {
      out[pos] = (acc & 0xffL).to_byte()
      pos = pos + 1
      acc = acc >> 8
      bits = bits - 8
    }
  }
  out[31] = (acc & 0xffL).to_byte()
  Bytes::from_array(out)
}

///|
/// Reads the low 255 bits of a 32-byte little-endian string. It ignores bit 255.
/// Limb `i` starts at bit `ceil(25.5 * i)`.
fn gf_from_bytes(b : Bytes) -> Gf {
  let l = FixedArray::make(10, 0L)
  for i = 0; i < 10; i = i + 1 {
    let off = (51 * i + 1) / 2
    let k = off / 8
    let word = b[k].to_int64() |
      (b[k + 1].to_int64() << 8) |
      (b[k + 2].to_int64() << 16) |
      (b[k + 3].to_int64() << 24)
    let width = 26 - (i & 1)
    l[i] = (word >> (off & 7)) & ((1L << width) - 1L)
  }
  gf_carry({
    l0: l[0],
    l1: l[1],
    l2: l[2],
    l3: l[3],
    l4: l[4],
    l5: l[5],
    l6: l[6],
    l7: l[7],
    l8: l[8],
    l9: l[9],
  })
}

///|
priv struct EdPoint {
  x : Gf
  y : Gf
  z : Gf
  t : Gf
}

///|
let ed25519_l_bytes : FixedArray[Int] = [
  0xed, 0xd3, 0xf5, 0x5c, 0x1a, 0x63, 0x12, 0x58, 0xd6, 0x9c, 0xf7, 0xa2, 0xde, 0xf9,
  0xde, 0x14, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00,
  0x00, 0x00, 0x00, 0x10,
]

///|
fn y_is_canonical_field(b : Bytes) -> Bool {
  let b31 = b[31].to_int() & 0x7f
  if b31 < 0x7f {
    return true
  }
  for i = 30; i >= 1; i = i - 1 {
    if b[i].to_int() < 0xff {
      return true
    }
  }
  b[0].to_int() < 0xed
}

///|
fn gf_eq(a : Gf, b : Gf) -> Bool {
  ct_bytes_eq(gf_to_bytes(a), gf_to_bytes(b))
}

///|
fn gf_is_zero(a : Gf) -> Bool {
  let bytes = gf_to_bytes(a)
  let mut acc = 0
  for i = 0; i < 32; i = i + 1 {
    acc = acc | bytes[i].to_int()
  }
  acc == 0
}

///|
fn gf_parity(a : Gf) -> Int {
  gf_to_bytes(a)[0].to_int() & 1
}

///|
fn gf_sqn(a : Gf, n : Int) -> Gf {
  let mut c = gf_sq(a)
  for _i = 1; _i < n; _i = _i + 1 {
    c = gf_sq(c)
  }
  c
}

///|
/// Shared prefix of the inversion and square-root addition chains.
/// Returns `(z^(2^250 - 1), z^11)` in 249 squarings and 10 multiplications.
/// The chain is fixed: the sequence of operations does not depend on `z`.
fn gf_pow_2_250_minus_1(z : Gf) -> (Gf, Gf) {
  let z2 = gf_sq(z)
  let z9 = gf_mul(gf_sqn(z2, 2), z)
  let z11 = gf_mul(z9, z2)
  let z_5_0 = gf_mul(gf_sq(z11), z9) // z^(2^5 - 1)
  let z_10_0 = gf_mul(gf_sqn(z_5_0, 5), z_5_0)
  let z_20_0 = gf_mul(gf_sqn(z_10_0, 10), z_10_0)
  let z_40_0 = gf_mul(gf_sqn(z_20_0, 20), z_20_0)
  let z_50_0 = gf_mul(gf_sqn(z_40_0, 10), z_10_0)
  let z_100_0 = gf_mul(gf_sqn(z_50_0, 50), z_50_0)
  let z_200_0 = gf_mul(gf_sqn(z_100_0, 100), z_100_0)
  let z_250_0 = gf_mul(gf_sqn(z_200_0, 50), z_50_0)
  (z_250_0, z11)
}

///|
/// `i^(p - 2) = i^(2^255 - 21)`: the inverse of `i`, and 0 for `i = 0`.
fn gf_inv(i : Gf) -> Gf {
  let (z_250_0, z11) = gf_pow_2_250_minus_1(i)
  gf_mul(gf_sqn(z_250_0, 5), z11)
}

///|
/// `i^((p - 5) / 8) = i^(2^252 - 3)`.
fn gf_pow2523(i : Gf) -> Gf {
  let (z_250_0, _) = gf_pow_2_250_minus_1(i)
  gf_mul(gf_sqn(z_250_0, 2), i)
}

///|
fn point_identity() -> EdPoint {
  { x: gf_zero(), y: gf_one(), z: gf_one(), t: gf_zero(), }
}

///|
fn point_base() -> EdPoint {
  let x = gf_carry(gf_bx)
  let y = gf_carry(gf_by)
  { x, y, z: gf_one(), t: gf_mul(x, y), }
}

///|
fn point_cswap(p : EdPoint, q : EdPoint, b : Int64) -> Unit {
  gf_sel(p.x, q.x, b)
  gf_sel(p.y, q.y, b)
  gf_sel(p.z, q.z, b)
  gf_sel(p.t, q.t, b)
}

///|
fn point_add(p : EdPoint, q : EdPoint) -> EdPoint {
  let a = gf_mul(gf_sub(p.y, p.x), gf_sub(q.y, q.x))
  let b = gf_mul(gf_add(p.y, p.x), gf_add(q.y, q.x))
  let c = gf_mul(gf_mul(p.t, q.t), gf_d2)
  let d = gf_mul(gf_add(p.z, p.z), q.z)
  let e = gf_sub(b, a)
  let f = gf_sub(d, c)
  let g = gf_add(d, c)
  let h = gf_add(b, a)
  { x: gf_mul(e, f), y: gf_mul(g, h), z: gf_mul(f, g), t: gf_mul(e, h), }
}

///|
/// Doubling with the dedicated formulas `dbl-2008-hwcd` for `a = -1`.
/// It has no branch and no exceptional input, as the unified addition has not.
fn point_double(p : EdPoint) -> EdPoint {
  let a = gf_sq(p.x)
  let b = gf_sq(p.y)
  let zz = gf_sq(p.z)
  let c = gf_add(zz, zz)
  let xy = gf_add(p.x, p.y)
  let e = gf_sub(gf_sub(gf_sq(xy), a), b)
  let g = gf_sub(b, a)
  // Bounds: e has 3 U, g, c and h have 2 U, and f has 4 U. The limit is 5 U.
  let f = gf_sub(g, c)
  let h = gf_sub(gf_neg(a), b)
  { x: gf_mul(e, f), y: gf_mul(g, h), z: gf_mul(f, g), t: gf_mul(e, h), }
}

///|
fn point_neg(p : EdPoint) -> EdPoint {
  { x: gf_neg(p.x), y: p.y, z: p.z, t: gf_neg(p.t), }
}

///|
fn point_eq(p : EdPoint, q : EdPoint) -> Bool {
  gf_eq(gf_mul(p.x, q.z), gf_mul(q.x, p.z)) &&
  gf_eq(gf_mul(p.y, q.z), gf_mul(q.y, p.z))
}

///|
fn point_scalar_mult(q : EdPoint, s : Bytes) -> EdPoint {
  let mut r = point_identity()
  let mut p = {
    x: gf_copy(q.x),
    y: gf_copy(q.y),
    z: gf_copy(q.z),
    t: gf_copy(q.t),
  }
  for i = 255; i >= 0; i = i - 1 {
    let bit = ((s[i / 8].to_int() >> (i & 7)) & 1).to_int64()
    point_cswap(r, p, bit)
    p = point_add(p, r)
    r = point_double(r)
    point_cswap(r, p, bit)
  }
  r
}

///|
/// Width-`w` non-adjacent form of a 32-byte little-endian scalar, for `w >= 2`.
/// Digit `i` has weight `2^i`. Each digit is 0 or odd with `|d| < 2^(w-1)`, and
/// any `w` consecutive digits hold at most one that is not 0.
/// VARIABLE TIME: for public scalars only.
fn scalar_wnaf_vartime(s : Bytes, w : Int) -> FixedArray[Int] {
  let bits = FixedArray::make(257, 0)
  for i = 0; i < 256; i = i + 1 {
    bits[i] = (s[i / 8].to_int() >> (i & 7)) & 1
  }
  let digits = FixedArray::make(257, 0)
  let half = 1 << (w - 1)
  let mut i = 0
  while i < 257 {
    if bits[i] == 0 {
      i = i + 1
      continue
    }
    let mut v = 0
    for j = 0; j < w && i + j < 257; j = j + 1 {
      v = v | (bits[i + j] << j)
      bits[i + j] = 0
    }
    if v >= half {
      // Take the window as v - 2^w and carry 1 into the bit above it.
      v = v - (half << 1)
      let mut j = i + w
      while j < 257 && bits[j] == 1 {
        bits[j] = 0
        j = j + 1
      }
      if j < 257 {
        bits[j] = 1
      }
    }
    digits[i] = v
    i = i + w
  }
  digits
}

///|
/// The odd multiples `P, 3P, ..., (2^(w-1) - 1)P`. Entry `i` is `(2i + 1)P`.
fn point_odd_multiples(p : EdPoint, w : Int) -> FixedArray[EdPoint] {
  let n = 1 << (w - 2)
  let table = FixedArray::make(n, p)
  let p2 = point_double(p)
  for i = 1; i < n; i = i + 1 {
    table[i] = point_add(table[i - 1], p2)
  }
  table
}

///|
/// Window width for the fixed base point in verification: 64 table entries.
const ED_BASE_WNAF_WIDTH : Int = 8

///|
/// Window width for the per-signature public key in verification: 8 table entries.
const ED_VAR_WNAF_WIDTH : Int = 5

///|
/// Odd multiples of the base point, built at the first verification. The value
/// is the same for each build, and no code changes a table entry.
let ed_base_table : Ref[FixedArray[EdPoint]?] = { val: None, }

///|
fn ed_base_odd_multiples() -> FixedArray[EdPoint] {
  match ed_base_table.val {
    Some(t) => t
    None => {
      let t = point_odd_multiples(point_base(), ED_BASE_WNAF_WIDTH)
      ed_base_table.val = Some(t)
      t
    }
  }
}

///|
fn point_add_digit(
  q : EdPoint,
  table : FixedArray[EdPoint],
  d : Int,
) -> EdPoint {
  if d > 0 {
    point_add(q, table[d >> 1])
  } else if d < 0 {
    point_add(q, point_neg(table[-d >> 1]))
  } else {
    q
  }
}

///|
/// `[a]B + [b]P` for the base point `B`, by interleaved wNAF (Straus) with one
/// shared chain of doublings.
/// VARIABLE TIME: the sequence of operations depends on `a`, `b` and `P`. Use it
/// only where all three are public, as in signature verification. Signing and key
/// derivation use the constant-time `point_scalar_mult`.
fn point_double_scalar_mult_vartime(
  a : Bytes,
  b : Bytes,
  p : EdPoint,
) -> EdPoint {
  let da = scalar_wnaf_vartime(a, ED_BASE_WNAF_WIDTH)
  let db = scalar_wnaf_vartime(b, ED_VAR_WNAF_WIDTH)
  let mut top = 256
  while top >= 0 && da[top] == 0 && db[top] == 0 {
    top = top - 1
  }
  let mut q = point_identity()
  if top < 0 {
    return q
  }
  let ta = ed_base_odd_multiples()
  let tb = point_odd_multiples(p, ED_VAR_WNAF_WIDTH)
  for i = top; i >= 0; i = i - 1 {
    q = point_double(q)
    q = point_add_digit(q, ta, da[i])
    q = point_add_digit(q, tb, db[i])
  }
  q
}

///|
fn point_encode(p : EdPoint) -> Bytes {
  let zi = gf_inv(p.z)
  let tx = gf_mul(p.x, zi)
  let ty = gf_mul(p.y, zi)
  let encoded = gf_to_bytes(ty)
  let out : FixedArray[Byte] = FixedArray::make(32, b'\x00')
  for i = 0; i < 32; i = i + 1 {
    out[i] = encoded[i]
  }
  out[31] = (out[31].to_int() ^ (gf_parity(tx) << 7)).to_byte()
  Bytes::from_array(out)
}

///|
fn point_decode_strict(b : Bytes) -> Result[EdPoint, String] {
  if b.length() != 32 {
    return Err("Ed25519 point must be 32 bytes")
  }
  if !y_is_canonical_field(b) {
    return Err("non-canonical Ed25519 y coordinate >= p")
  }
  let sign_bit = (b[31].to_int() >> 7) & 1
  let y = gf_from_bytes(b)
  let y2 = gf_sq(y)
  let u = gf_sub(y2, gf_one())
  let v = gf_add(gf_mul(y2, gf_d), gf_one())
  let v2 = gf_sq(v)
  let v3 = gf_mul(v2, v)
  let v4 = gf_sq(v2)
  let v7 = gf_mul(v4, v3)
  let uv7 = gf_mul(u, v7)
  let mut x = gf_mul(gf_mul(u, v3), gf_pow2523(uv7))
  let vx2 = gf_mul(v, gf_sq(x))
  if !gf_eq(vx2, u) {
    let neg_u = gf_neg(u)
    if gf_eq(vx2, neg_u) {
      x = gf_mul(x, gf_sqrt_m1)
    } else {
      return Err("Ed25519 point not on curve")
    }
  }
  if gf_is_zero(x) {
    if sign_bit == 1 {
      return Err("non-canonical Ed25519 negative zero x")
    }
  } else if gf_parity(x) != sign_bit {
    x = gf_neg(x)
  }
  Ok({ x, y, z: gf_one(), t: gf_mul(x, y), })
}

///|
fn point_is_small_order(p : EdPoint) -> Bool {
  let p2 = point_double(p)
  let p4 = point_double(p2)
  let p8 = point_double(p4)
  point_eq(p8, point_identity())
}

///|
fn scalar_is_canonical(s : Bytes) -> Bool {
  if s.length() != 32 {
    return false
  }
  for i = 31; i >= 0; i = i - 1 {
    let sv = s[i].to_int()
    let lv = ed25519_l_bytes[i]
    if sv < lv {
      return true
    }
    if sv > lv {
      return false
    }
  }
  false
}

///|
fn mod_l(x : FixedArray[Int64]) -> Bytes {
  for i = 63; i >= 32; i = i - 1 {
    let mut carry = 0L
    let xi = x[i]
    for j = i - 32; j < i - 12; j = j + 1 {
      x[j] = x[j] + carry - 16L * xi * ed25519_l_bytes[j - (i - 32)].to_int64()
      carry = (x[j] + 128L) >> 8
      x[j] = x[j] - (carry << 8)
    }
    x[i - 12] = x[i - 12] + carry
    x[i] = 0L
  }
  let q = x[31] >> 4
  let mut carry = 0L
  for j = 0; j < 32; j = j + 1 {
    x[j] = x[j] + carry - q * ed25519_l_bytes[j].to_int64()
    carry = x[j] >> 8
    x[j] = x[j] & 255L
  }
  for j = 0; j < 32; j = j + 1 {
    x[j] = x[j] - carry * ed25519_l_bytes[j].to_int64()
  }
  let raw : FixedArray[Int] = FixedArray::make(32, 0)
  for i = 0; i < 32; i = i + 1 {
    if i < 31 {
      x[i + 1] = x[i + 1] + (x[i] >> 8)
    }
    raw[i] = (x[i] & 255L).to_int()
  }
  let sub : FixedArray[Int] = FixedArray::make(32, 0)
  let mut borrow = 0
  for i = 0; i < 32; i = i + 1 {
    let diff = raw[i] - ed25519_l_bytes[i] - borrow
    sub[i] = diff & 255
    borrow = (diff >> 8) & 1
  }
  let mask = borrow - 1
  let out : FixedArray[Byte] = FixedArray::make(32, b'\x00')
  for i = 0; i < 32; i = i + 1 {
    out[i] = ((raw[i] & mask.lnot()) | (sub[i] & mask)).to_byte()
  }
  Bytes::from_array(out)
}

///|
fn scalar_reduce64(h : Bytes) -> Bytes {
  let x = FixedArray::make(64, 0L)
  for i = 0; i < 64; i = i + 1 {
    x[i] = h[i].to_int64()
  }
  mod_l(x)
}

///|
fn clamp_scalar(h : Bytes) -> Bytes {
  let out : FixedArray[Byte] = FixedArray::make(32, b'\x00')
  for i = 0; i < 32; i = i + 1 {
    out[i] = h[i]
  }
  out[0] = (out[0].to_int() & 248).to_byte()
  out[31] = ((out[31].to_int() & 127) | 64).to_byte()
  Bytes::from_array(out)
}

///|
/// Validates that `public_key` is a strictly canonical, non-small-order 32-byte Ed25519 public key.
pub fn ed25519_validate_public_key(public_key : Bytes) -> Result[Unit, String] {
  match point_decode_strict(public_key) {
    Err(e) => Err(e)
    Ok(pt) =>
      if point_is_small_order(pt) {
        Err("small-order Ed25519 public key rejected")
      } else {
        Ok(())
      }
  }
}

///|
/// Derives the 32-byte Ed25519 public key from a 32-byte RFC 8032 private seed.
pub fn ed25519_public_key_from_seed(seed : Bytes) -> Result[Bytes, String] {
  if seed.length() != 32 {
    return Err("Ed25519 seed must be 32 bytes")
  }
  let h = sha512_bytes(seed)
  let a = clamp_scalar(h)
  let pk = point_encode(point_scalar_mult(point_base(), a))
  Ok(pk)
}

///|
/// Deterministic RFC 8032 PureEdDSA signing over raw `message` using a 32-byte seed.
pub fn ed25519_sign(seed : Bytes, message : Bytes) -> Result[Bytes, String] {
  if seed.length() != 32 {
    return Err("Ed25519 seed must be 32 bytes")
  }
  let h = sha512_bytes(seed)
  let a = clamp_scalar(h)
  let prefix = ed_slice_bytes(h, 32, 32)
  let pk = point_encode(point_scalar_mult(point_base(), a))

  let r_digest = sha512_bytes(ed_concat_bytes([prefix, message]))
  let r = scalar_reduce64(r_digest)
  let cap_r = point_encode(point_scalar_mult(point_base(), r))

  let k_digest = sha512_bytes(ed_concat_bytes([cap_r, pk, message]))
  let k = scalar_reduce64(k_digest)

  let acc = FixedArray::make(64, 0L)
  for i = 0; i < 32; i = i + 1 {
    acc[i] = r[i].to_int64()
  }
  for i = 0; i < 32; i = i + 1 {
    let ki = k[i].to_int64()
    for j = 0; j < 32; j = j + 1 {
      acc[i + j] = acc[i + j] + ki * a[j].to_int64()
    }
  }
  let s = mod_l(acc)
  Ok(ed_concat_bytes([cap_r, s]))
}

///|
/// Strict RFC 8032 PureEdDSA verification rejecting non-canonical A/R,
/// small-order A/R, and non-canonical S >= L.
pub fn ed25519_verify_strict(
  public_key : Bytes,
  message : Bytes,
  signature : Bytes,
) -> Result[Unit, String] {
  if public_key.length() != 32 {
    return Err("Ed25519 public key must be 32 bytes")
  }
  if signature.length() != 64 {
    return Err("Ed25519 signature must be 64 bytes")
  }
  let cap_r_bytes = ed_slice_bytes(signature, 0, 32)
  let s_bytes = ed_slice_bytes(signature, 32, 32)
  if !scalar_is_canonical(s_bytes) {
    return Err("non-canonical Ed25519 signature scalar S >= L")
  }
  let pt_a = match point_decode_strict(public_key) {
    Ok(p) => p
    Err(e) => return Err(e)
  }
  if point_is_small_order(pt_a) {
    return Err("small-order Ed25519 public key rejected")
  }
  let pt_r = match point_decode_strict(cap_r_bytes) {
    Ok(p) => p
    Err(e) => return Err(e)
  }
  if point_is_small_order(pt_r) {
    return Err("small-order Ed25519 signature point R rejected")
  }
  let k_digest = sha512_bytes(
    ed_concat_bytes([cap_r_bytes, public_key, message]),
  )
  let k = scalar_reduce64(k_digest)
  // [S]B = R + [k]A  <=>  [S]B + [k](-A) = R. No cofactor multiplication.
  // S, k, A and R are public, so the variable-time multiplication is safe here.
  let lhs = point_double_scalar_mult_vartime(s_bytes, k, point_neg(pt_a))
  if point_eq(lhs, pt_r) {
    Ok(())
  } else {
    Err("Ed25519 signature verification failed")
  }
}

///|
/// Derives a deterministic 32-byte test/fixture Ed25519 seed from a label.
pub fn derive_ed25519_seed(label : String) -> Bytes {
  sha256_domain("selune.v030.ed25519_fixture_seed.v1", [@utf8.encode(label)]).to_bytes()
}
