///|
/// Pure-MoonBit FIPS 180-4 SHA-256 implementation (`SCR-007`, `SCR-008`, `SCR-017`).
/// Uses register-resident 16-word rolling message schedule, 64-round unrolled
/// compression with literal round constants, and zero-bounds-check `Bytes` word
/// loads so `native`, `wasm`, `wasm-gc`, and `js` produce bit-for-bit identical
/// digests at high throughput with zero FFI and zero ambient capabilities.

///|
const SHA256_IV0 : UInt32 = 0x6a09e667U

///|
const SHA256_IV1 : UInt32 = 0xbb67ae85U

///|
const SHA256_IV2 : UInt32 = 0x3c6ef372U

///|
const SHA256_IV3 : UInt32 = 0xa54ff53aU

///|
const SHA256_IV4 : UInt32 = 0x510e527fU

///|
const SHA256_IV5 : UInt32 = 0x9b05688cU

///|
const SHA256_IV6 : UInt32 = 0x1f83d9abU

///|
const SHA256_IV7 : UInt32 = 0x5be0cd19U

///|
priv struct Sha256Regs {
  mut h0 : UInt32
  mut h1 : UInt32
  mut h2 : UInt32
  mut h3 : UInt32
  mut h4 : UInt32
  mut h5 : UInt32
  mut h6 : UInt32
  mut h7 : UInt32
}

///|
fn Sha256Regs::new() -> Sha256Regs {
  {
    h0: SHA256_IV0,
    h1: SHA256_IV1,
    h2: SHA256_IV2,
    h3: SHA256_IV3,
    h4: SHA256_IV4,
    h5: SHA256_IV5,
    h6: SHA256_IV6,
    h7: SHA256_IV7,
  }
}

///|
fn Sha256Regs::reset_iv(self : Sha256Regs) -> Unit {
  self.h0 = SHA256_IV0
  self.h1 = SHA256_IV1
  self.h2 = SHA256_IV2
  self.h3 = SHA256_IV3
  self.h4 = SHA256_IV4
  self.h5 = SHA256_IV5
  self.h6 = SHA256_IV6
  self.h7 = SHA256_IV7
}

///|
fn Sha256Regs::copy_from(self : Sha256Regs, other : Sha256Regs) -> Unit {
  self.h0 = other.h0
  self.h1 = other.h1
  self.h2 = other.h2
  self.h3 = other.h3
  self.h4 = other.h4
  self.h5 = other.h5
  self.h6 = other.h6
  self.h7 = other.h7
}

///|
fn Sha256Regs::clone(self : Sha256Regs) -> Sha256Regs {
  {
    h0: self.h0,
    h1: self.h1,
    h2: self.h2,
    h3: self.h3,
    h4: self.h4,
    h5: self.h5,
    h6: self.h6,
    h7: self.h7,
  }
}

///|
/// Write 8 SHA-256 state words directly into a fresh 32-byte `FixedArray[Byte]`.
fn write_words_to_fixed32(
  h0 : UInt32,
  h1 : UInt32,
  h2 : UInt32,
  h3 : UInt32,
  h4 : UInt32,
  h5 : UInt32,
  h6 : UInt32,
  h7 : UInt32,
) -> FixedArray[Byte] {
  let out = FixedArray::make(32, b'\x00')
  out.unsafe_write_uint32_be(0, h0)
  out.unsafe_write_uint32_be(4, h1)
  out.unsafe_write_uint32_be(8, h2)
  out.unsafe_write_uint32_be(12, h3)
  out.unsafe_write_uint32_be(16, h4)
  out.unsafe_write_uint32_be(20, h5)
  out.unsafe_write_uint32_be(24, h6)
  out.unsafe_write_uint32_be(28, h7)
  out
}

///|
/// Zero-copy conversion from 8 state words to a 32-byte `Bytes` (1 allocation total).
fn words_to_bytes32(
  h0 : UInt32,
  h1 : UInt32,
  h2 : UInt32,
  h3 : UInt32,
  h4 : UInt32,
  h5 : UInt32,
  h6 : UInt32,
  h7 : UInt32,
) -> Bytes {
  write_words_to_fixed32(h0, h1, h2, h3, h4, h5, h6, h7).unsafe_reinterpret_as_bytes()
}

///|
fn Sha256Regs::to_bytes(self : Sha256Regs) -> Bytes {
  words_to_bytes32(
    self.h0,
    self.h1,
    self.h2,
    self.h3,
    self.h4,
    self.h5,
    self.h6,
    self.h7,
  )
}

///|
fn Sha256Regs::to_digest(self : Sha256Regs) -> @ct.Digest32 {
  @ct.Digest32::from_fixed(
    write_words_to_fixed32(
      self.h0,
      self.h1,
      self.h2,
      self.h3,
      self.h4,
      self.h5,
      self.h6,
      self.h7,
    ),
  ).unwrap()
}

///|
/// Fully unrolled, register-resident 64-round SHA-256 block compression.
/// Zero heap allocations, zero array indexing, zero bounds checks.
fn compress_block(
  st : Sha256Regs,
  w0_in : UInt32,
  w1_in : UInt32,
  w2_in : UInt32,
  w3_in : UInt32,
  w4_in : UInt32,
  w5_in : UInt32,
  w6_in : UInt32,
  w7_in : UInt32,
  w8_in : UInt32,
  w9_in : UInt32,
  w10_in : UInt32,
  w11_in : UInt32,
  w12_in : UInt32,
  w13_in : UInt32,
  w14_in : UInt32,
  w15_in : UInt32,
) -> Unit {
  let mut w0 = w0_in
  let mut w1 = w1_in
  let mut w2 = w2_in
  let mut w3 = w3_in
  let mut w4 = w4_in
  let mut w5 = w5_in
  let mut w6 = w6_in
  let mut w7 = w7_in
  let mut w8 = w8_in
  let mut w9 = w9_in
  let mut w10 = w10_in
  let mut w11 = w11_in
  let mut w12 = w12_in
  let mut w13 = w13_in
  let mut w14 = w14_in
  let mut w15 = w15_in

  let mut a = st.h0
  let mut b = st.h1
  let mut c = st.h2
  let mut d = st.h3
  let mut e = st.h4
  let mut f = st.h5
  let mut g = st.h6
  let mut h = st.h7

  // Rounds 0..7
  let t0 = h +
    (((e >> 6) | (e << 26)) ^ ((e >> 11) | (e << 21)) ^ ((e >> 25) | (e << 7))) +
    (g ^ (e & (f ^ g))) +
    0x428a2f98U +
    w0
  d = d + t0
  h = t0 +
    (((a >> 2) | (a << 30)) ^ ((a >> 13) | (a << 19)) ^ ((a >> 22) | (a << 10))) +
    ((a & (b | c)) | (b & c))
  let t1 = g +
    (((d >> 6) | (d << 26)) ^ ((d >> 11) | (d << 21)) ^ ((d >> 25) | (d << 7))) +
    (f ^ (d & (e ^ f))) +
    0x71374491U +
    w1
  c = c + t1
  g = t1 +
    (((h >> 2) | (h << 30)) ^ ((h >> 13) | (h << 19)) ^ ((h >> 22) | (h << 10))) +
    ((h & (a | b)) | (a & b))
  let t2 = f +
    (((c >> 6) | (c << 26)) ^ ((c >> 11) | (c << 21)) ^ ((c >> 25) | (c << 7))) +
    (e ^ (c & (d ^ e))) +
    0xb5c0fbcfU +
    w2
  b = b + t2
  f = t2 +
    (((g >> 2) | (g << 30)) ^ ((g >> 13) | (g << 19)) ^ ((g >> 22) | (g << 10))) +
    ((g & (h | a)) | (h & a))
  let t3 = e +
    (((b >> 6) | (b << 26)) ^ ((b >> 11) | (b << 21)) ^ ((b >> 25) | (b << 7))) +
    (d ^ (b & (c ^ d))) +
    0xe9b5dba5U +
    w3
  a = a + t3
  e = t3 +
    (((f >> 2) | (f << 30)) ^ ((f >> 13) | (f << 19)) ^ ((f >> 22) | (f << 10))) +
    ((f & (g | h)) | (g & h))
  let t4 = d +
    (((a >> 6) | (a << 26)) ^ ((a >> 11) | (a << 21)) ^ ((a >> 25) | (a << 7))) +
    (c ^ (a & (b ^ c))) +
    0x3956c25bU +
    w4
  h = h + t4
  d = t4 +
    (((e >> 2) | (e << 30)) ^ ((e >> 13) | (e << 19)) ^ ((e >> 22) | (e << 10))) +
    ((e & (f | g)) | (f & g))
  let t5 = c +
    (((h >> 6) | (h << 26)) ^ ((h >> 11) | (h << 21)) ^ ((h >> 25) | (h << 7))) +
    (b ^ (h & (a ^ b))) +
    0x59f111f1U +
    w5
  g = g + t5
  c = t5 +
    (((d >> 2) | (d << 30)) ^ ((d >> 13) | (d << 19)) ^ ((d >> 22) | (d << 10))) +
    ((d & (e | f)) | (e & f))
  let t6 = b +
    (((g >> 6) | (g << 26)) ^ ((g >> 11) | (g << 21)) ^ ((g >> 25) | (g << 7))) +
    (a ^ (g & (h ^ a))) +
    0x923f82a4U +
    w6
  f = f + t6
  b = t6 +
    (((c >> 2) | (c << 30)) ^ ((c >> 13) | (c << 19)) ^ ((c >> 22) | (c << 10))) +
    ((c & (d | e)) | (d & e))
  let t7 = a +
    (((f >> 6) | (f << 26)) ^ ((f >> 11) | (f << 21)) ^ ((f >> 25) | (f << 7))) +
    (h ^ (f & (g ^ h))) +
    0xab1c5ed5U +
    w7
  e = e + t7
  a = t7 +
    (((b >> 2) | (b << 30)) ^ ((b >> 13) | (b << 19)) ^ ((b >> 22) | (b << 10))) +
    ((b & (c | d)) | (c & d))

  // Rounds 8..15
  let t8 = h +
    (((e >> 6) | (e << 26)) ^ ((e >> 11) | (e << 21)) ^ ((e >> 25) | (e << 7))) +
    (g ^ (e & (f ^ g))) +
    0xd807aa98U +
    w8
  d = d + t8
  h = t8 +
    (((a >> 2) | (a << 30)) ^ ((a >> 13) | (a << 19)) ^ ((a >> 22) | (a << 10))) +
    ((a & (b | c)) | (b & c))
  let t9 = g +
    (((d >> 6) | (d << 26)) ^ ((d >> 11) | (d << 21)) ^ ((d >> 25) | (d << 7))) +
    (f ^ (d & (e ^ f))) +
    0x12835b01U +
    w9
  c = c + t9
  g = t9 +
    (((h >> 2) | (h << 30)) ^ ((h >> 13) | (h << 19)) ^ ((h >> 22) | (h << 10))) +
    ((h & (a | b)) | (a & b))
  let t10 = f +
    (((c >> 6) | (c << 26)) ^ ((c >> 11) | (c << 21)) ^ ((c >> 25) | (c << 7))) +
    (e ^ (c & (d ^ e))) +
    0x243185beU +
    w10
  b = b + t10
  f = t10 +
    (((g >> 2) | (g << 30)) ^ ((g >> 13) | (g << 19)) ^ ((g >> 22) | (g << 10))) +
    ((g & (h | a)) | (h & a))
  let t11 = e +
    (((b >> 6) | (b << 26)) ^ ((b >> 11) | (b << 21)) ^ ((b >> 25) | (b << 7))) +
    (d ^ (b & (c ^ d))) +
    0x550c7dc3U +
    w11
  a = a + t11
  e = t11 +
    (((f >> 2) | (f << 30)) ^ ((f >> 13) | (f << 19)) ^ ((f >> 22) | (f << 10))) +
    ((f & (g | h)) | (g & h))
  let t12 = d +
    (((a >> 6) | (a << 26)) ^ ((a >> 11) | (a << 21)) ^ ((a >> 25) | (a << 7))) +
    (c ^ (a & (b ^ c))) +
    0x72be5d74U +
    w12
  h = h + t12
  d = t12 +
    (((e >> 2) | (e << 30)) ^ ((e >> 13) | (e << 19)) ^ ((e >> 22) | (e << 10))) +
    ((e & (f | g)) | (f & g))
  let t13 = c +
    (((h >> 6) | (h << 26)) ^ ((h >> 11) | (h << 21)) ^ ((h >> 25) | (h << 7))) +
    (b ^ (h & (a ^ b))) +
    0x80deb1feU +
    w13
  g = g + t13
  c = t13 +
    (((d >> 2) | (d << 30)) ^ ((d >> 13) | (d << 19)) ^ ((d >> 22) | (d << 10))) +
    ((d & (e | f)) | (e & f))
  let t14 = b +
    (((g >> 6) | (g << 26)) ^ ((g >> 11) | (g << 21)) ^ ((g >> 25) | (g << 7))) +
    (a ^ (g & (h ^ a))) +
    0x9bdc06a7U +
    w14
  f = f + t14
  b = t14 +
    (((c >> 2) | (c << 30)) ^ ((c >> 13) | (c << 19)) ^ ((c >> 22) | (c << 10))) +
    ((c & (d | e)) | (d & e))
  let t15 = a +
    (((f >> 6) | (f << 26)) ^ ((f >> 11) | (f << 21)) ^ ((f >> 25) | (f << 7))) +
    (h ^ (f & (g ^ h))) +
    0xc19bf174U +
    w15
  e = e + t15
  a = t15 +
    (((b >> 2) | (b << 30)) ^ ((b >> 13) | (b << 19)) ^ ((b >> 22) | (b << 10))) +
    ((b & (c | d)) | (c & d))

  // Rounds 16..23
  w0 = w0 +
    (((w1 >> 7) | (w1 << 25)) ^ ((w1 >> 18) | (w1 << 14)) ^ (w1 >> 3)) +
    w9 +
    (((w14 >> 17) | (w14 << 15)) ^ ((w14 >> 19) | (w14 << 13)) ^ (w14 >> 10))
  let t16 = h +
    (((e >> 6) | (e << 26)) ^ ((e >> 11) | (e << 21)) ^ ((e >> 25) | (e << 7))) +
    (g ^ (e & (f ^ g))) +
    0xe49b69c1U +
    w0
  d = d + t16
  h = t16 +
    (((a >> 2) | (a << 30)) ^ ((a >> 13) | (a << 19)) ^ ((a >> 22) | (a << 10))) +
    ((a & (b | c)) | (b & c))
  w1 = w1 +
    (((w2 >> 7) | (w2 << 25)) ^ ((w2 >> 18) | (w2 << 14)) ^ (w2 >> 3)) +
    w10 +
    (((w15 >> 17) | (w15 << 15)) ^ ((w15 >> 19) | (w15 << 13)) ^ (w15 >> 10))
  let t17 = g +
    (((d >> 6) | (d << 26)) ^ ((d >> 11) | (d << 21)) ^ ((d >> 25) | (d << 7))) +
    (f ^ (d & (e ^ f))) +
    0xefbe4786U +
    w1
  c = c + t17
  g = t17 +
    (((h >> 2) | (h << 30)) ^ ((h >> 13) | (h << 19)) ^ ((h >> 22) | (h << 10))) +
    ((h & (a | b)) | (a & b))
  w2 = w2 +
    (((w3 >> 7) | (w3 << 25)) ^ ((w3 >> 18) | (w3 << 14)) ^ (w3 >> 3)) +
    w11 +
    (((w0 >> 17) | (w0 << 15)) ^ ((w0 >> 19) | (w0 << 13)) ^ (w0 >> 10))
  let t18 = f +
    (((c >> 6) | (c << 26)) ^ ((c >> 11) | (c << 21)) ^ ((c >> 25) | (c << 7))) +
    (e ^ (c & (d ^ e))) +
    0x0fc19dc6U +
    w2
  b = b + t18
  f = t18 +
    (((g >> 2) | (g << 30)) ^ ((g >> 13) | (g << 19)) ^ ((g >> 22) | (g << 10))) +
    ((g & (h | a)) | (h & a))
  w3 = w3 +
    (((w4 >> 7) | (w4 << 25)) ^ ((w4 >> 18) | (w4 << 14)) ^ (w4 >> 3)) +
    w12 +
    (((w1 >> 17) | (w1 << 15)) ^ ((w1 >> 19) | (w1 << 13)) ^ (w1 >> 10))
  let t19 = e +
    (((b >> 6) | (b << 26)) ^ ((b >> 11) | (b << 21)) ^ ((b >> 25) | (b << 7))) +
    (d ^ (b & (c ^ d))) +
    0x240ca1ccU +
    w3
  a = a + t19
  e = t19 +
    (((f >> 2) | (f << 30)) ^ ((f >> 13) | (f << 19)) ^ ((f >> 22) | (f << 10))) +
    ((f & (g | h)) | (g & h))
  w4 = w4 +
    (((w5 >> 7) | (w5 << 25)) ^ ((w5 >> 18) | (w5 << 14)) ^ (w5 >> 3)) +
    w13 +
    (((w2 >> 17) | (w2 << 15)) ^ ((w2 >> 19) | (w2 << 13)) ^ (w2 >> 10))
  let t20 = d +
    (((a >> 6) | (a << 26)) ^ ((a >> 11) | (a << 21)) ^ ((a >> 25) | (a << 7))) +
    (c ^ (a & (b ^ c))) +
    0x2de92c6fU +
    w4
  h = h + t20
  d = t20 +
    (((e >> 2) | (e << 30)) ^ ((e >> 13) | (e << 19)) ^ ((e >> 22) | (e << 10))) +
    ((e & (f | g)) | (f & g))
  w5 = w5 +
    (((w6 >> 7) | (w6 << 25)) ^ ((w6 >> 18) | (w6 << 14)) ^ (w6 >> 3)) +
    w14 +
    (((w3 >> 17) | (w3 << 15)) ^ ((w3 >> 19) | (w3 << 13)) ^ (w3 >> 10))
  let t21 = c +
    (((h >> 6) | (h << 26)) ^ ((h >> 11) | (h << 21)) ^ ((h >> 25) | (h << 7))) +
    (b ^ (h & (a ^ b))) +
    0x4a7484aaU +
    w5
  g = g + t21
  c = t21 +
    (((d >> 2) | (d << 30)) ^ ((d >> 13) | (d << 19)) ^ ((d >> 22) | (d << 10))) +
    ((d & (e | f)) | (e & f))
  w6 = w6 +
    (((w7 >> 7) | (w7 << 25)) ^ ((w7 >> 18) | (w7 << 14)) ^ (w7 >> 3)) +
    w15 +
    (((w4 >> 17) | (w4 << 15)) ^ ((w4 >> 19) | (w4 << 13)) ^ (w4 >> 10))
  let t22 = b +
    (((g >> 6) | (g << 26)) ^ ((g >> 11) | (g << 21)) ^ ((g >> 25) | (g << 7))) +
    (a ^ (g & (h ^ a))) +
    0x5cb0a9dcU +
    w6
  f = f + t22
  b = t22 +
    (((c >> 2) | (c << 30)) ^ ((c >> 13) | (c << 19)) ^ ((c >> 22) | (c << 10))) +
    ((c & (d | e)) | (d & e))
  w7 = w7 +
    (((w8 >> 7) | (w8 << 25)) ^ ((w8 >> 18) | (w8 << 14)) ^ (w8 >> 3)) +
    w0 +
    (((w5 >> 17) | (w5 << 15)) ^ ((w5 >> 19) | (w5 << 13)) ^ (w5 >> 10))
  let t23 = a +
    (((f >> 6) | (f << 26)) ^ ((f >> 11) | (f << 21)) ^ ((f >> 25) | (f << 7))) +
    (h ^ (f & (g ^ h))) +
    0x76f988daU +
    w7
  e = e + t23
  a = t23 +
    (((b >> 2) | (b << 30)) ^ ((b >> 13) | (b << 19)) ^ ((b >> 22) | (b << 10))) +
    ((b & (c | d)) | (c & d))

  // Rounds 24..31
  w8 = w8 +
    (((w9 >> 7) | (w9 << 25)) ^ ((w9 >> 18) | (w9 << 14)) ^ (w9 >> 3)) +
    w1 +
    (((w6 >> 17) | (w6 << 15)) ^ ((w6 >> 19) | (w6 << 13)) ^ (w6 >> 10))
  let t24 = h +
    (((e >> 6) | (e << 26)) ^ ((e >> 11) | (e << 21)) ^ ((e >> 25) | (e << 7))) +
    (g ^ (e & (f ^ g))) +
    0x983e5152U +
    w8
  d = d + t24
  h = t24 +
    (((a >> 2) | (a << 30)) ^ ((a >> 13) | (a << 19)) ^ ((a >> 22) | (a << 10))) +
    ((a & (b | c)) | (b & c))
  w9 = w9 +
    (((w10 >> 7) | (w10 << 25)) ^ ((w10 >> 18) | (w10 << 14)) ^ (w10 >> 3)) +
    w2 +
    (((w7 >> 17) | (w7 << 15)) ^ ((w7 >> 19) | (w7 << 13)) ^ (w7 >> 10))
  let t25 = g +
    (((d >> 6) | (d << 26)) ^ ((d >> 11) | (d << 21)) ^ ((d >> 25) | (d << 7))) +
    (f ^ (d & (e ^ f))) +
    0xa831c66dU +
    w9
  c = c + t25
  g = t25 +
    (((h >> 2) | (h << 30)) ^ ((h >> 13) | (h << 19)) ^ ((h >> 22) | (h << 10))) +
    ((h & (a | b)) | (a & b))
  w10 = w10 +
    (((w11 >> 7) | (w11 << 25)) ^ ((w11 >> 18) | (w11 << 14)) ^ (w11 >> 3)) +
    w3 +
    (((w8 >> 17) | (w8 << 15)) ^ ((w8 >> 19) | (w8 << 13)) ^ (w8 >> 10))
  let t26 = f +
    (((c >> 6) | (c << 26)) ^ ((c >> 11) | (c << 21)) ^ ((c >> 25) | (c << 7))) +
    (e ^ (c & (d ^ e))) +
    0xb00327c8U +
    w10
  b = b + t26
  f = t26 +
    (((g >> 2) | (g << 30)) ^ ((g >> 13) | (g << 19)) ^ ((g >> 22) | (g << 10))) +
    ((g & (h | a)) | (h & a))
  w11 = w11 +
    (((w12 >> 7) | (w12 << 25)) ^ ((w12 >> 18) | (w12 << 14)) ^ (w12 >> 3)) +
    w4 +
    (((w9 >> 17) | (w9 << 15)) ^ ((w9 >> 19) | (w9 << 13)) ^ (w9 >> 10))
  let t27 = e +
    (((b >> 6) | (b << 26)) ^ ((b >> 11) | (b << 21)) ^ ((b >> 25) | (b << 7))) +
    (d ^ (b & (c ^ d))) +
    0xbf597fc7U +
    w11
  a = a + t27
  e = t27 +
    (((f >> 2) | (f << 30)) ^ ((f >> 13) | (f << 19)) ^ ((f >> 22) | (f << 10))) +
    ((f & (g | h)) | (g & h))
  w12 = w12 +
    (((w13 >> 7) | (w13 << 25)) ^ ((w13 >> 18) | (w13 << 14)) ^ (w13 >> 3)) +
    w5 +
    (((w10 >> 17) | (w10 << 15)) ^ ((w10 >> 19) | (w10 << 13)) ^ (w10 >> 10))
  let t28 = d +
    (((a >> 6) | (a << 26)) ^ ((a >> 11) | (a << 21)) ^ ((a >> 25) | (a << 7))) +
    (c ^ (a & (b ^ c))) +
    0xc6e00bf3U +
    w12
  h = h + t28
  d = t28 +
    (((e >> 2) | (e << 30)) ^ ((e >> 13) | (e << 19)) ^ ((e >> 22) | (e << 10))) +
    ((e & (f | g)) | (f & g))
  w13 = w13 +
    (((w14 >> 7) | (w14 << 25)) ^ ((w14 >> 18) | (w14 << 14)) ^ (w14 >> 3)) +
    w6 +
    (((w11 >> 17) | (w11 << 15)) ^ ((w11 >> 19) | (w11 << 13)) ^ (w11 >> 10))
  let t29 = c +
    (((h >> 6) | (h << 26)) ^ ((h >> 11) | (h << 21)) ^ ((h >> 25) | (h << 7))) +
    (b ^ (h & (a ^ b))) +
    0xd5a79147U +
    w13
  g = g + t29
  c = t29 +
    (((d >> 2) | (d << 30)) ^ ((d >> 13) | (d << 19)) ^ ((d >> 22) | (d << 10))) +
    ((d & (e | f)) | (e & f))
  w14 = w14 +
    (((w15 >> 7) | (w15 << 25)) ^ ((w15 >> 18) | (w15 << 14)) ^ (w15 >> 3)) +
    w7 +
    (((w12 >> 17) | (w12 << 15)) ^ ((w12 >> 19) | (w12 << 13)) ^ (w12 >> 10))
  let t30 = b +
    (((g >> 6) | (g << 26)) ^ ((g >> 11) | (g << 21)) ^ ((g >> 25) | (g << 7))) +
    (a ^ (g & (h ^ a))) +
    0x06ca6351U +
    w14
  f = f + t30
  b = t30 +
    (((c >> 2) | (c << 30)) ^ ((c >> 13) | (c << 19)) ^ ((c >> 22) | (c << 10))) +
    ((c & (d | e)) | (d & e))
  w15 = w15 +
    (((w0 >> 7) | (w0 << 25)) ^ ((w0 >> 18) | (w0 << 14)) ^ (w0 >> 3)) +
    w8 +
    (((w13 >> 17) | (w13 << 15)) ^ ((w13 >> 19) | (w13 << 13)) ^ (w13 >> 10))
  let t31 = a +
    (((f >> 6) | (f << 26)) ^ ((f >> 11) | (f << 21)) ^ ((f >> 25) | (f << 7))) +
    (h ^ (f & (g ^ h))) +
    0x14292967U +
    w15
  e = e + t31
  a = t31 +
    (((b >> 2) | (b << 30)) ^ ((b >> 13) | (b << 19)) ^ ((b >> 22) | (b << 10))) +
    ((b & (c | d)) | (c & d))

  // Rounds 32..39
  w0 = w0 +
    (((w1 >> 7) | (w1 << 25)) ^ ((w1 >> 18) | (w1 << 14)) ^ (w1 >> 3)) +
    w9 +
    (((w14 >> 17) | (w14 << 15)) ^ ((w14 >> 19) | (w14 << 13)) ^ (w14 >> 10))
  let t32 = h +
    (((e >> 6) | (e << 26)) ^ ((e >> 11) | (e << 21)) ^ ((e >> 25) | (e << 7))) +
    (g ^ (e & (f ^ g))) +
    0x27b70a85U +
    w0
  d = d + t32
  h = t32 +
    (((a >> 2) | (a << 30)) ^ ((a >> 13) | (a << 19)) ^ ((a >> 22) | (a << 10))) +
    ((a & (b | c)) | (b & c))
  w1 = w1 +
    (((w2 >> 7) | (w2 << 25)) ^ ((w2 >> 18) | (w2 << 14)) ^ (w2 >> 3)) +
    w10 +
    (((w15 >> 17) | (w15 << 15)) ^ ((w15 >> 19) | (w15 << 13)) ^ (w15 >> 10))
  let t33 = g +
    (((d >> 6) | (d << 26)) ^ ((d >> 11) | (d << 21)) ^ ((d >> 25) | (d << 7))) +
    (f ^ (d & (e ^ f))) +
    0x2e1b2138U +
    w1
  c = c + t33
  g = t33 +
    (((h >> 2) | (h << 30)) ^ ((h >> 13) | (h << 19)) ^ ((h >> 22) | (h << 10))) +
    ((h & (a | b)) | (a & b))
  w2 = w2 +
    (((w3 >> 7) | (w3 << 25)) ^ ((w3 >> 18) | (w3 << 14)) ^ (w3 >> 3)) +
    w11 +
    (((w0 >> 17) | (w0 << 15)) ^ ((w0 >> 19) | (w0 << 13)) ^ (w0 >> 10))
  let t34 = f +
    (((c >> 6) | (c << 26)) ^ ((c >> 11) | (c << 21)) ^ ((c >> 25) | (c << 7))) +
    (e ^ (c & (d ^ e))) +
    0x4d2c6dfcU +
    w2
  b = b + t34
  f = t34 +
    (((g >> 2) | (g << 30)) ^ ((g >> 13) | (g << 19)) ^ ((g >> 22) | (g << 10))) +
    ((g & (h | a)) | (h & a))
  w3 = w3 +
    (((w4 >> 7) | (w4 << 25)) ^ ((w4 >> 18) | (w4 << 14)) ^ (w4 >> 3)) +
    w12 +
    (((w1 >> 17) | (w1 << 15)) ^ ((w1 >> 19) | (w1 << 13)) ^ (w1 >> 10))
  let t35 = e +
    (((b >> 6) | (b << 26)) ^ ((b >> 11) | (b << 21)) ^ ((b >> 25) | (b << 7))) +
    (d ^ (b & (c ^ d))) +
    0x53380d13U +
    w3
  a = a + t35
  e = t35 +
    (((f >> 2) | (f << 30)) ^ ((f >> 13) | (f << 19)) ^ ((f >> 22) | (f << 10))) +
    ((f & (g | h)) | (g & h))
  w4 = w4 +
    (((w5 >> 7) | (w5 << 25)) ^ ((w5 >> 18) | (w5 << 14)) ^ (w5 >> 3)) +
    w13 +
    (((w2 >> 17) | (w2 << 15)) ^ ((w2 >> 19) | (w2 << 13)) ^ (w2 >> 10))
  let t36 = d +
    (((a >> 6) | (a << 26)) ^ ((a >> 11) | (a << 21)) ^ ((a >> 25) | (a << 7))) +
    (c ^ (a & (b ^ c))) +
    0x650a7354U +
    w4
  h = h + t36
  d = t36 +
    (((e >> 2) | (e << 30)) ^ ((e >> 13) | (e << 19)) ^ ((e >> 22) | (e << 10))) +
    ((e & (f | g)) | (f & g))
  w5 = w5 +
    (((w6 >> 7) | (w6 << 25)) ^ ((w6 >> 18) | (w6 << 14)) ^ (w6 >> 3)) +
    w14 +
    (((w3 >> 17) | (w3 << 15)) ^ ((w3 >> 19) | (w3 << 13)) ^ (w3 >> 10))
  let t37 = c +
    (((h >> 6) | (h << 26)) ^ ((h >> 11) | (h << 21)) ^ ((h >> 25) | (h << 7))) +
    (b ^ (h & (a ^ b))) +
    0x766a0abbU +
    w5
  g = g + t37
  c = t37 +
    (((d >> 2) | (d << 30)) ^ ((d >> 13) | (d << 19)) ^ ((d >> 22) | (d << 10))) +
    ((d & (e | f)) | (e & f))
  w6 = w6 +
    (((w7 >> 7) | (w7 << 25)) ^ ((w7 >> 18) | (w7 << 14)) ^ (w7 >> 3)) +
    w15 +
    (((w4 >> 17) | (w4 << 15)) ^ ((w4 >> 19) | (w4 << 13)) ^ (w4 >> 10))
  let t38 = b +
    (((g >> 6) | (g << 26)) ^ ((g >> 11) | (g << 21)) ^ ((g >> 25) | (g << 7))) +
    (a ^ (g & (h ^ a))) +
    0x81c2c92eU +
    w6
  f = f + t38
  b = t38 +
    (((c >> 2) | (c << 30)) ^ ((c >> 13) | (c << 19)) ^ ((c >> 22) | (c << 10))) +
    ((c & (d | e)) | (d & e))
  w7 = w7 +
    (((w8 >> 7) | (w8 << 25)) ^ ((w8 >> 18) | (w8 << 14)) ^ (w8 >> 3)) +
    w0 +
    (((w5 >> 17) | (w5 << 15)) ^ ((w5 >> 19) | (w5 << 13)) ^ (w5 >> 10))
  let t39 = a +
    (((f >> 6) | (f << 26)) ^ ((f >> 11) | (f << 21)) ^ ((f >> 25) | (f << 7))) +
    (h ^ (f & (g ^ h))) +
    0x92722c85U +
    w7
  e = e + t39
  a = t39 +
    (((b >> 2) | (b << 30)) ^ ((b >> 13) | (b << 19)) ^ ((b >> 22) | (b << 10))) +
    ((b & (c | d)) | (c & d))

  // Rounds 40..47
  w8 = w8 +
    (((w9 >> 7) | (w9 << 25)) ^ ((w9 >> 18) | (w9 << 14)) ^ (w9 >> 3)) +
    w1 +
    (((w6 >> 17) | (w6 << 15)) ^ ((w6 >> 19) | (w6 << 13)) ^ (w6 >> 10))
  let t40 = h +
    (((e >> 6) | (e << 26)) ^ ((e >> 11) | (e << 21)) ^ ((e >> 25) | (e << 7))) +
    (g ^ (e & (f ^ g))) +
    0xa2bfe8a1U +
    w8
  d = d + t40
  h = t40 +
    (((a >> 2) | (a << 30)) ^ ((a >> 13) | (a << 19)) ^ ((a >> 22) | (a << 10))) +
    ((a & (b | c)) | (b & c))
  w9 = w9 +
    (((w10 >> 7) | (w10 << 25)) ^ ((w10 >> 18) | (w10 << 14)) ^ (w10 >> 3)) +
    w2 +
    (((w7 >> 17) | (w7 << 15)) ^ ((w7 >> 19) | (w7 << 13)) ^ (w7 >> 10))
  let t41 = g +
    (((d >> 6) | (d << 26)) ^ ((d >> 11) | (d << 21)) ^ ((d >> 25) | (d << 7))) +
    (f ^ (d & (e ^ f))) +
    0xa81a664bU +
    w9
  c = c + t41
  g = t41 +
    (((h >> 2) | (h << 30)) ^ ((h >> 13) | (h << 19)) ^ ((h >> 22) | (h << 10))) +
    ((h & (a | b)) | (a & b))
  w10 = w10 +
    (((w11 >> 7) | (w11 << 25)) ^ ((w11 >> 18) | (w11 << 14)) ^ (w11 >> 3)) +
    w3 +
    (((w8 >> 17) | (w8 << 15)) ^ ((w8 >> 19) | (w8 << 13)) ^ (w8 >> 10))
  let t42 = f +
    (((c >> 6) | (c << 26)) ^ ((c >> 11) | (c << 21)) ^ ((c >> 25) | (c << 7))) +
    (e ^ (c & (d ^ e))) +
    0xc24b8b70U +
    w10
  b = b + t42
  f = t42 +
    (((g >> 2) | (g << 30)) ^ ((g >> 13) | (g << 19)) ^ ((g >> 22) | (g << 10))) +
    ((g & (h | a)) | (h & a))
  w11 = w11 +
    (((w12 >> 7) | (w12 << 25)) ^ ((w12 >> 18) | (w12 << 14)) ^ (w12 >> 3)) +
    w4 +
    (((w9 >> 17) | (w9 << 15)) ^ ((w9 >> 19) | (w9 << 13)) ^ (w9 >> 10))
  let t43 = e +
    (((b >> 6) | (b << 26)) ^ ((b >> 11) | (b << 21)) ^ ((b >> 25) | (b << 7))) +
    (d ^ (b & (c ^ d))) +
    0xc76c51a3U +
    w11
  a = a + t43
  e = t43 +
    (((f >> 2) | (f << 30)) ^ ((f >> 13) | (f << 19)) ^ ((f >> 22) | (f << 10))) +
    ((f & (g | h)) | (g & h))
  w12 = w12 +
    (((w13 >> 7) | (w13 << 25)) ^ ((w13 >> 18) | (w13 << 14)) ^ (w13 >> 3)) +
    w5 +
    (((w10 >> 17) | (w10 << 15)) ^ ((w10 >> 19) | (w10 << 13)) ^ (w10 >> 10))
  let t44 = d +
    (((a >> 6) | (a << 26)) ^ ((a >> 11) | (a << 21)) ^ ((a >> 25) | (a << 7))) +
    (c ^ (a & (b ^ c))) +
    0xd192e819U +
    w12
  h = h + t44
  d = t44 +
    (((e >> 2) | (e << 30)) ^ ((e >> 13) | (e << 19)) ^ ((e >> 22) | (e << 10))) +
    ((e & (f | g)) | (f & g))
  w13 = w13 +
    (((w14 >> 7) | (w14 << 25)) ^ ((w14 >> 18) | (w14 << 14)) ^ (w14 >> 3)) +
    w6 +
    (((w11 >> 17) | (w11 << 15)) ^ ((w11 >> 19) | (w11 << 13)) ^ (w11 >> 10))
  let t45 = c +
    (((h >> 6) | (h << 26)) ^ ((h >> 11) | (h << 21)) ^ ((h >> 25) | (h << 7))) +
    (b ^ (h & (a ^ b))) +
    0xd6990624U +
    w13
  g = g + t45
  c = t45 +
    (((d >> 2) | (d << 30)) ^ ((d >> 13) | (d << 19)) ^ ((d >> 22) | (d << 10))) +
    ((d & (e | f)) | (e & f))
  w14 = w14 +
    (((w15 >> 7) | (w15 << 25)) ^ ((w15 >> 18) | (w15 << 14)) ^ (w15 >> 3)) +
    w7 +
    (((w12 >> 17) | (w12 << 15)) ^ ((w12 >> 19) | (w12 << 13)) ^ (w12 >> 10))
  let t46 = b +
    (((g >> 6) | (g << 26)) ^ ((g >> 11) | (g << 21)) ^ ((g >> 25) | (g << 7))) +
    (a ^ (g & (h ^ a))) +
    0xf40e3585U +
    w14
  f = f + t46
  b = t46 +
    (((c >> 2) | (c << 30)) ^ ((c >> 13) | (c << 19)) ^ ((c >> 22) | (c << 10))) +
    ((c & (d | e)) | (d & e))
  w15 = w15 +
    (((w0 >> 7) | (w0 << 25)) ^ ((w0 >> 18) | (w0 << 14)) ^ (w0 >> 3)) +
    w8 +
    (((w13 >> 17) | (w13 << 15)) ^ ((w13 >> 19) | (w13 << 13)) ^ (w13 >> 10))
  let t47 = a +
    (((f >> 6) | (f << 26)) ^ ((f >> 11) | (f << 21)) ^ ((f >> 25) | (f << 7))) +
    (h ^ (f & (g ^ h))) +
    0x106aa070U +
    w15
  e = e + t47
  a = t47 +
    (((b >> 2) | (b << 30)) ^ ((b >> 13) | (b << 19)) ^ ((b >> 22) | (b << 10))) +
    ((b & (c | d)) | (c & d))

  // Rounds 48..55
  w0 = w0 +
    (((w1 >> 7) | (w1 << 25)) ^ ((w1 >> 18) | (w1 << 14)) ^ (w1 >> 3)) +
    w9 +
    (((w14 >> 17) | (w14 << 15)) ^ ((w14 >> 19) | (w14 << 13)) ^ (w14 >> 10))
  let t48 = h +
    (((e >> 6) | (e << 26)) ^ ((e >> 11) | (e << 21)) ^ ((e >> 25) | (e << 7))) +
    (g ^ (e & (f ^ g))) +
    0x19a4c116U +
    w0
  d = d + t48
  h = t48 +
    (((a >> 2) | (a << 30)) ^ ((a >> 13) | (a << 19)) ^ ((a >> 22) | (a << 10))) +
    ((a & (b | c)) | (b & c))
  w1 = w1 +
    (((w2 >> 7) | (w2 << 25)) ^ ((w2 >> 18) | (w2 << 14)) ^ (w2 >> 3)) +
    w10 +
    (((w15 >> 17) | (w15 << 15)) ^ ((w15 >> 19) | (w15 << 13)) ^ (w15 >> 10))
  let t49 = g +
    (((d >> 6) | (d << 26)) ^ ((d >> 11) | (d << 21)) ^ ((d >> 25) | (d << 7))) +
    (f ^ (d & (e ^ f))) +
    0x1e376c08U +
    w1
  c = c + t49
  g = t49 +
    (((h >> 2) | (h << 30)) ^ ((h >> 13) | (h << 19)) ^ ((h >> 22) | (h << 10))) +
    ((h & (a | b)) | (a & b))
  w2 = w2 +
    (((w3 >> 7) | (w3 << 25)) ^ ((w3 >> 18) | (w3 << 14)) ^ (w3 >> 3)) +
    w11 +
    (((w0 >> 17) | (w0 << 15)) ^ ((w0 >> 19) | (w0 << 13)) ^ (w0 >> 10))
  let t50 = f +
    (((c >> 6) | (c << 26)) ^ ((c >> 11) | (c << 21)) ^ ((c >> 25) | (c << 7))) +
    (e ^ (c & (d ^ e))) +
    0x2748774cU +
    w2
  b = b + t50
  f = t50 +
    (((g >> 2) | (g << 30)) ^ ((g >> 13) | (g << 19)) ^ ((g >> 22) | (g << 10))) +
    ((g & (h | a)) | (h & a))
  w3 = w3 +
    (((w4 >> 7) | (w4 << 25)) ^ ((w4 >> 18) | (w4 << 14)) ^ (w4 >> 3)) +
    w12 +
    (((w1 >> 17) | (w1 << 15)) ^ ((w1 >> 19) | (w1 << 13)) ^ (w1 >> 10))
  let t51 = e +
    (((b >> 6) | (b << 26)) ^ ((b >> 11) | (b << 21)) ^ ((b >> 25) | (b << 7))) +
    (d ^ (b & (c ^ d))) +
    0x34b0bcb5U +
    w3
  a = a + t51
  e = t51 +
    (((f >> 2) | (f << 30)) ^ ((f >> 13) | (f << 19)) ^ ((f >> 22) | (f << 10))) +
    ((f & (g | h)) | (g & h))
  w4 = w4 +
    (((w5 >> 7) | (w5 << 25)) ^ ((w5 >> 18) | (w5 << 14)) ^ (w5 >> 3)) +
    w13 +
    (((w2 >> 17) | (w2 << 15)) ^ ((w2 >> 19) | (w2 << 13)) ^ (w2 >> 10))
  let t52 = d +
    (((a >> 6) | (a << 26)) ^ ((a >> 11) | (a << 21)) ^ ((a >> 25) | (a << 7))) +
    (c ^ (a & (b ^ c))) +
    0x391c0cb3U +
    w4
  h = h + t52
  d = t52 +
    (((e >> 2) | (e << 30)) ^ ((e >> 13) | (e << 19)) ^ ((e >> 22) | (e << 10))) +
    ((e & (f | g)) | (f & g))
  w5 = w5 +
    (((w6 >> 7) | (w6 << 25)) ^ ((w6 >> 18) | (w6 << 14)) ^ (w6 >> 3)) +
    w14 +
    (((w3 >> 17) | (w3 << 15)) ^ ((w3 >> 19) | (w3 << 13)) ^ (w3 >> 10))
  let t53 = c +
    (((h >> 6) | (h << 26)) ^ ((h >> 11) | (h << 21)) ^ ((h >> 25) | (h << 7))) +
    (b ^ (h & (a ^ b))) +
    0x4ed8aa4aU +
    w5
  g = g + t53
  c = t53 +
    (((d >> 2) | (d << 30)) ^ ((d >> 13) | (d << 19)) ^ ((d >> 22) | (d << 10))) +
    ((d & (e | f)) | (e & f))
  w6 = w6 +
    (((w7 >> 7) | (w7 << 25)) ^ ((w7 >> 18) | (w7 << 14)) ^ (w7 >> 3)) +
    w15 +
    (((w4 >> 17) | (w4 << 15)) ^ ((w4 >> 19) | (w4 << 13)) ^ (w4 >> 10))
  let t54 = b +
    (((g >> 6) | (g << 26)) ^ ((g >> 11) | (g << 21)) ^ ((g >> 25) | (g << 7))) +
    (a ^ (g & (h ^ a))) +
    0x5b9cca4fU +
    w6
  f = f + t54
  b = t54 +
    (((c >> 2) | (c << 30)) ^ ((c >> 13) | (c << 19)) ^ ((c >> 22) | (c << 10))) +
    ((c & (d | e)) | (d & e))
  w7 = w7 +
    (((w8 >> 7) | (w8 << 25)) ^ ((w8 >> 18) | (w8 << 14)) ^ (w8 >> 3)) +
    w0 +
    (((w5 >> 17) | (w5 << 15)) ^ ((w5 >> 19) | (w5 << 13)) ^ (w5 >> 10))
  let t55 = a +
    (((f >> 6) | (f << 26)) ^ ((f >> 11) | (f << 21)) ^ ((f >> 25) | (f << 7))) +
    (h ^ (f & (g ^ h))) +
    0x682e6ff3U +
    w7
  e = e + t55
  a = t55 +
    (((b >> 2) | (b << 30)) ^ ((b >> 13) | (b << 19)) ^ ((b >> 22) | (b << 10))) +
    ((b & (c | d)) | (c & d))

  // Rounds 56..63
  w8 = w8 +
    (((w9 >> 7) | (w9 << 25)) ^ ((w9 >> 18) | (w9 << 14)) ^ (w9 >> 3)) +
    w1 +
    (((w6 >> 17) | (w6 << 15)) ^ ((w6 >> 19) | (w6 << 13)) ^ (w6 >> 10))
  let t56 = h +
    (((e >> 6) | (e << 26)) ^ ((e >> 11) | (e << 21)) ^ ((e >> 25) | (e << 7))) +
    (g ^ (e & (f ^ g))) +
    0x748f82eeU +
    w8
  d = d + t56
  h = t56 +
    (((a >> 2) | (a << 30)) ^ ((a >> 13) | (a << 19)) ^ ((a >> 22) | (a << 10))) +
    ((a & (b | c)) | (b & c))
  w9 = w9 +
    (((w10 >> 7) | (w10 << 25)) ^ ((w10 >> 18) | (w10 << 14)) ^ (w10 >> 3)) +
    w2 +
    (((w7 >> 17) | (w7 << 15)) ^ ((w7 >> 19) | (w7 << 13)) ^ (w7 >> 10))
  let t57 = g +
    (((d >> 6) | (d << 26)) ^ ((d >> 11) | (d << 21)) ^ ((d >> 25) | (d << 7))) +
    (f ^ (d & (e ^ f))) +
    0x78a5636fU +
    w9
  c = c + t57
  g = t57 +
    (((h >> 2) | (h << 30)) ^ ((h >> 13) | (h << 19)) ^ ((h >> 22) | (h << 10))) +
    ((h & (a | b)) | (a & b))
  w10 = w10 +
    (((w11 >> 7) | (w11 << 25)) ^ ((w11 >> 18) | (w11 << 14)) ^ (w11 >> 3)) +
    w3 +
    (((w8 >> 17) | (w8 << 15)) ^ ((w8 >> 19) | (w8 << 13)) ^ (w8 >> 10))
  let t58 = f +
    (((c >> 6) | (c << 26)) ^ ((c >> 11) | (c << 21)) ^ ((c >> 25) | (c << 7))) +
    (e ^ (c & (d ^ e))) +
    0x84c87814U +
    w10
  b = b + t58
  f = t58 +
    (((g >> 2) | (g << 30)) ^ ((g >> 13) | (g << 19)) ^ ((g >> 22) | (g << 10))) +
    ((g & (h | a)) | (h & a))
  w11 = w11 +
    (((w12 >> 7) | (w12 << 25)) ^ ((w12 >> 18) | (w12 << 14)) ^ (w12 >> 3)) +
    w4 +
    (((w9 >> 17) | (w9 << 15)) ^ ((w9 >> 19) | (w9 << 13)) ^ (w9 >> 10))
  let t59 = e +
    (((b >> 6) | (b << 26)) ^ ((b >> 11) | (b << 21)) ^ ((b >> 25) | (b << 7))) +
    (d ^ (b & (c ^ d))) +
    0x8cc70208U +
    w11
  a = a + t59
  e = t59 +
    (((f >> 2) | (f << 30)) ^ ((f >> 13) | (f << 19)) ^ ((f >> 22) | (f << 10))) +
    ((f & (g | h)) | (g & h))
  w12 = w12 +
    (((w13 >> 7) | (w13 << 25)) ^ ((w13 >> 18) | (w13 << 14)) ^ (w13 >> 3)) +
    w5 +
    (((w10 >> 17) | (w10 << 15)) ^ ((w10 >> 19) | (w10 << 13)) ^ (w10 >> 10))
  let t60 = d +
    (((a >> 6) | (a << 26)) ^ ((a >> 11) | (a << 21)) ^ ((a >> 25) | (a << 7))) +
    (c ^ (a & (b ^ c))) +
    0x90befffaU +
    w12
  h = h + t60
  d = t60 +
    (((e >> 2) | (e << 30)) ^ ((e >> 13) | (e << 19)) ^ ((e >> 22) | (e << 10))) +
    ((e & (f | g)) | (f & g))
  w13 = w13 +
    (((w14 >> 7) | (w14 << 25)) ^ ((w14 >> 18) | (w14 << 14)) ^ (w14 >> 3)) +
    w6 +
    (((w11 >> 17) | (w11 << 15)) ^ ((w11 >> 19) | (w11 << 13)) ^ (w11 >> 10))
  let t61 = c +
    (((h >> 6) | (h << 26)) ^ ((h >> 11) | (h << 21)) ^ ((h >> 25) | (h << 7))) +
    (b ^ (h & (a ^ b))) +
    0xa4506cebU +
    w13
  g = g + t61
  c = t61 +
    (((d >> 2) | (d << 30)) ^ ((d >> 13) | (d << 19)) ^ ((d >> 22) | (d << 10))) +
    ((d & (e | f)) | (e & f))
  w14 = w14 +
    (((w15 >> 7) | (w15 << 25)) ^ ((w15 >> 18) | (w15 << 14)) ^ (w15 >> 3)) +
    w7 +
    (((w12 >> 17) | (w12 << 15)) ^ ((w12 >> 19) | (w12 << 13)) ^ (w12 >> 10))
  let t62 = b +
    (((g >> 6) | (g << 26)) ^ ((g >> 11) | (g << 21)) ^ ((g >> 25) | (g << 7))) +
    (a ^ (g & (h ^ a))) +
    0xbef9a3f7U +
    w14
  f = f + t62
  b = t62 +
    (((c >> 2) | (c << 30)) ^ ((c >> 13) | (c << 19)) ^ ((c >> 22) | (c << 10))) +
    ((c & (d | e)) | (d & e))
  w15 = w15 +
    (((w0 >> 7) | (w0 << 25)) ^ ((w0 >> 18) | (w0 << 14)) ^ (w0 >> 3)) +
    w8 +
    (((w13 >> 17) | (w13 << 15)) ^ ((w13 >> 19) | (w13 << 13)) ^ (w13 >> 10))
  let t63 = a +
    (((f >> 6) | (f << 26)) ^ ((f >> 11) | (f << 21)) ^ ((f >> 25) | (f << 7))) +
    (h ^ (f & (g ^ h))) +
    0xc67178f2U +
    w15
  e = e + t63
  a = t63 +
    (((b >> 2) | (b << 30)) ^ ((b >> 13) | (b << 19)) ^ ((b >> 22) | (b << 10))) +
    ((b & (c | d)) | (c & d))

  st.h0 = st.h0 + a
  st.h1 = st.h1 + b
  st.h2 = st.h2 + c
  st.h3 = st.h3 + d
  st.h4 = st.h4 + e
  st.h5 = st.h5 + f
  st.h6 = st.h6 + g
  st.h7 = st.h7 + h
}

///|
/// Overflow-free signed 32-bit full-block guard: returns `true` iff
/// `0 <= pos <= end` and at least 64 bytes remain in `[pos, end)`.
/// Using `end - pos >= 64` avoids signed 32-bit wrap-around near `Int::max_value`.
fn has_full_sha256_block(pos : Int32, end : Int32) -> Bool {
  pos >= 0 && pos <= end && end - pos >= 64
}

///|
/// Caller must ensure `offset >= 0 && offset <= src.length() && src.length() - offset >= 64`.
fn compress_bytes_block(st : Sha256Regs, src : Bytes, offset : Int32) -> Unit {
  if !has_full_sha256_block(offset, src.length()) {
    abort("compress_bytes_block: block bounds out of range")
  }
  compress_block(
    st,
    src.unsafe_read_uint32_be(offset),
    src.unsafe_read_uint32_be(offset + 4),
    src.unsafe_read_uint32_be(offset + 8),
    src.unsafe_read_uint32_be(offset + 12),
    src.unsafe_read_uint32_be(offset + 16),
    src.unsafe_read_uint32_be(offset + 20),
    src.unsafe_read_uint32_be(offset + 24),
    src.unsafe_read_uint32_be(offset + 28),
    src.unsafe_read_uint32_be(offset + 32),
    src.unsafe_read_uint32_be(offset + 36),
    src.unsafe_read_uint32_be(offset + 40),
    src.unsafe_read_uint32_be(offset + 44),
    src.unsafe_read_uint32_be(offset + 48),
    src.unsafe_read_uint32_be(offset + 52),
    src.unsafe_read_uint32_be(offset + 56),
    src.unsafe_read_uint32_be(offset + 60),
  )
}

///|
fn read_fixed_be32(buf : FixedArray[Byte], off : Int32) -> UInt32 {
  (buf[off].to_uint() << 24) |
  (buf[off + 1].to_uint() << 16) |
  (buf[off + 2].to_uint() << 8) |
  buf[off + 3].to_uint()
}

///|
fn compress_fixed_block(st : Sha256Regs, buf : FixedArray[Byte]) -> Unit {
  compress_block(
    st,
    read_fixed_be32(buf, 0),
    read_fixed_be32(buf, 4),
    read_fixed_be32(buf, 8),
    read_fixed_be32(buf, 12),
    read_fixed_be32(buf, 16),
    read_fixed_be32(buf, 20),
    read_fixed_be32(buf, 24),
    read_fixed_be32(buf, 28),
    read_fixed_be32(buf, 32),
    read_fixed_be32(buf, 36),
    read_fixed_be32(buf, 40),
    read_fixed_be32(buf, 44),
    read_fixed_be32(buf, 48),
    read_fixed_be32(buf, 52),
    read_fixed_be32(buf, 56),
    read_fixed_be32(buf, 60),
  )
}

///|
/// Load 4-byte big-endian word `word_idx` (`0..15`) from a `rem`-byte tail
/// (`0 <= rem <= 63`) starting at `src[pos]`, inserting the SHA-256 `0x80` pad
/// byte immediately after byte `rem - 1`.
fn load_padded_tail_word(
  src : Bytes,
  pos : Int32,
  rem : Int32,
  word_idx : Int32,
) -> UInt32 {
  let b_off = word_idx << 2
  if b_off + 4 <= rem {
    return src.unsafe_read_uint32_be(pos + b_off)
  }
  if b_off > rem {
    return 0U
  }
  let mut w = 0U
  if b_off < rem {
    w = src.unsafe_get(pos + b_off).to_uint() << 24
  } else {
    return 0x80000000U
  }
  let i1 = b_off + 1
  if i1 < rem {
    w = w | (src.unsafe_get(pos + i1).to_uint() << 16)
  } else if i1 == rem {
    return w | 0x00800000U
  } else {
    return w
  }
  let i2 = b_off + 2
  if i2 < rem {
    w = w | (src.unsafe_get(pos + i2).to_uint() << 8)
  } else if i2 == rem {
    return w | 0x00008000U
  } else {
    return w
  }
  let i3 = b_off + 3
  if i3 == rem {
    w | 0x00000080U
  } else {
    w
  }
}

///|
/// Load 4-byte big-endian word `word_idx` (`0..15`) from `buf[0..rem)` with
/// `0x80` pad byte inserted at byte index `rem` (`0 <= rem <= 63`).
fn load_fixed_padded_word(
  buf : FixedArray[Byte],
  rem : Int32,
  word_idx : Int32,
) -> UInt32 {
  let b_off = word_idx << 2
  if b_off + 4 <= rem {
    return read_fixed_be32(buf, b_off)
  }
  if b_off > rem {
    return 0U
  }
  let mut w = 0U
  if b_off < rem {
    w = buf[b_off].to_uint() << 24
  } else {
    return 0x80000000U
  }
  let i1 = b_off + 1
  if i1 < rem {
    w = w | (buf[i1].to_uint() << 16)
  } else if i1 == rem {
    return w | 0x00800000U
  } else {
    return w
  }
  let i2 = b_off + 2
  if i2 < rem {
    w = w | (buf[i2].to_uint() << 8)
  } else if i2 == rem {
    return w | 0x00008000U
  } else {
    return w
  }
  let i3 = b_off + 3
  if i3 == rem {
    w | 0x00000080U
  } else {
    w
  }
}

///|
/// Compress `data` and its SHA-256 final padding into `st` given `prefix_bytes`
/// already hashed into `st` (0 for standalone SHA-256, 64 for HMAC inner pass).
fn sha256_update_and_pad_bytes(
  st : Sha256Regs,
  data : Bytes,
  prefix_bytes : UInt64,
) -> Unit {
  let len = data.length()
  let total_bits = (prefix_bytes + len.to_uint64()) << 3
  let hi_bits = ((total_bits >> 32) & 0xFFFF_FFFFUL).to_uint()
  let lo_bits = (total_bits & 0xFFFF_FFFFUL).to_uint()

  // Fast path: exact 32-byte message (digests, keys, RFC 6979 V blocks)
  if len == 32 {
    compress_block(
      st,
      data.unsafe_read_uint32_be(0),
      data.unsafe_read_uint32_be(4),
      data.unsafe_read_uint32_be(8),
      data.unsafe_read_uint32_be(12),
      data.unsafe_read_uint32_be(16),
      data.unsafe_read_uint32_be(20),
      data.unsafe_read_uint32_be(24),
      data.unsafe_read_uint32_be(28),
      0x80000000U,
      0U,
      0U,
      0U,
      0U,
      0U,
      hi_bits,
      lo_bits,
    )
    return
  }

  let mut pos = 0
  while has_full_sha256_block(pos, len) {
    compress_bytes_block(st, data, pos)
    pos = pos + 64
  }
  let rem = len - pos
  if rem == 0 {
    compress_block(
      st, 0x80000000U, 0U, 0U, 0U, 0U, 0U, 0U, 0U, 0U, 0U, 0U, 0U, 0U, 0U, hi_bits,
      lo_bits,
    )
    return
  }
  let w0 = load_padded_tail_word(data, pos, rem, 0)
  let w1 = load_padded_tail_word(data, pos, rem, 1)
  let w2 = load_padded_tail_word(data, pos, rem, 2)
  let w3 = load_padded_tail_word(data, pos, rem, 3)
  let w4 = load_padded_tail_word(data, pos, rem, 4)
  let w5 = load_padded_tail_word(data, pos, rem, 5)
  let w6 = load_padded_tail_word(data, pos, rem, 6)
  let w7 = load_padded_tail_word(data, pos, rem, 7)
  let w8 = load_padded_tail_word(data, pos, rem, 8)
  let w9 = load_padded_tail_word(data, pos, rem, 9)
  let w10 = load_padded_tail_word(data, pos, rem, 10)
  let w11 = load_padded_tail_word(data, pos, rem, 11)
  let w12 = load_padded_tail_word(data, pos, rem, 12)
  let w13 = load_padded_tail_word(data, pos, rem, 13)
  if rem < 56 {
    compress_block(
      st, w0, w1, w2, w3, w4, w5, w6, w7, w8, w9, w10, w11, w12, w13, hi_bits, lo_bits,
    )
  } else {
    let w14 = load_padded_tail_word(data, pos, rem, 14)
    let w15 = load_padded_tail_word(data, pos, rem, 15)
    compress_block(
      st, w0, w1, w2, w3, w4, w5, w6, w7, w8, w9, w10, w11, w12, w13, w14, w15,
    )
    compress_block(
      st, 0U, 0U, 0U, 0U, 0U, 0U, 0U, 0U, 0U, 0U, 0U, 0U, 0U, 0U, hi_bits, lo_bits,
    )
  }
}

///|
/// Streaming FIPS 180-4 SHA-256 hasher.
/// `finalize()` operates on a snapshot of the internal state so callers may
/// read intermediate digests without mutating the running hasher.
pub struct Sha256Hasher {
  priv st : Sha256Regs
  priv buf : FixedArray[Byte]
  priv mut buf_len : Int32
  priv mut total_bytes : UInt64
}

///|
pub fn Sha256Hasher::new() -> Sha256Hasher {
  {
    st: Sha256Regs::new(),
    buf: FixedArray::make(64, b'\x00'),
    buf_len: 0,
    total_bytes: 0UL,
  }
}

///|
fn Sha256Hasher::from_precompressed_block(
  w0 : UInt32,
  w1 : UInt32,
  w2 : UInt32,
  w3 : UInt32,
  w4 : UInt32,
  w5 : UInt32,
  w6 : UInt32,
  w7 : UInt32,
  w8 : UInt32,
  w9 : UInt32,
  w10 : UInt32,
  w11 : UInt32,
  w12 : UInt32,
  w13 : UInt32,
  w14 : UInt32,
  w15 : UInt32,
) -> Sha256Hasher {
  let st = Sha256Regs::new()
  compress_block(
    st, w0, w1, w2, w3, w4, w5, w6, w7, w8, w9, w10, w11, w12, w13, w14, w15,
  )
  { st, buf: FixedArray::make(64, b'\x00'), buf_len: 0, total_bytes: 64UL, }
}

///|
pub fn Sha256Hasher::clone(self : Sha256Hasher) -> Sha256Hasher {
  let buf_copy = FixedArray::make(64, b'\x00')
  if self.buf_len > 0 {
    FixedArray::unsafe_blit(buf_copy, 0, self.buf, 0, self.buf_len)
  }
  {
    st: self.st.clone(),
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
    compress_fixed_block(self.st, self.buf)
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
  if start < 0 ||
    len < 0 ||
    start > data.length() ||
    len > data.length() - start {
    abort("Sha256Hasher::update_slice: slice bounds out of range")
  }
  if len == 0 {
    return
  }
  let mut pos = start
  let end = start + len
  self.total_bytes = self.total_bytes + len.to_uint64()

  if self.buf_len > 0 {
    while pos < end && self.buf_len < 64 {
      self.buf[self.buf_len] = data.unsafe_get(pos)
      self.buf_len = self.buf_len + 1
      pos = pos + 1
    }
    if self.buf_len == 64 {
      compress_fixed_block(self.st, self.buf)
      self.buf_len = 0
    }
  }

  while has_full_sha256_block(pos, end) {
    compress_bytes_block(self.st, data, pos)
    pos = pos + 64
  }

  while pos < end {
    self.buf[self.buf_len] = data.unsafe_get(pos)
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
fn Sha256Hasher::finalize_into_regs(
  self : Sha256Hasher,
  out : Sha256Regs,
) -> Unit {
  out.copy_from(self.st)
  let rem = self.buf_len
  let total_bits = self.total_bytes << 3
  let hi_bits = ((total_bits >> 32) & 0xFFFF_FFFFUL).to_uint()
  let lo_bits = (total_bits & 0xFFFF_FFFFUL).to_uint()
  let w0 = load_fixed_padded_word(self.buf, rem, 0)
  let w1 = load_fixed_padded_word(self.buf, rem, 1)
  let w2 = load_fixed_padded_word(self.buf, rem, 2)
  let w3 = load_fixed_padded_word(self.buf, rem, 3)
  let w4 = load_fixed_padded_word(self.buf, rem, 4)
  let w5 = load_fixed_padded_word(self.buf, rem, 5)
  let w6 = load_fixed_padded_word(self.buf, rem, 6)
  let w7 = load_fixed_padded_word(self.buf, rem, 7)
  let w8 = load_fixed_padded_word(self.buf, rem, 8)
  let w9 = load_fixed_padded_word(self.buf, rem, 9)
  let w10 = load_fixed_padded_word(self.buf, rem, 10)
  let w11 = load_fixed_padded_word(self.buf, rem, 11)
  let w12 = load_fixed_padded_word(self.buf, rem, 12)
  let w13 = load_fixed_padded_word(self.buf, rem, 13)
  if rem < 56 {
    compress_block(
      out, w0, w1, w2, w3, w4, w5, w6, w7, w8, w9, w10, w11, w12, w13, hi_bits, lo_bits,
    )
  } else {
    let w14 = load_fixed_padded_word(self.buf, rem, 14)
    let w15 = load_fixed_padded_word(self.buf, rem, 15)
    compress_block(
      out, w0, w1, w2, w3, w4, w5, w6, w7, w8, w9, w10, w11, w12, w13, w14, w15,
    )
    compress_block(
      out, 0U, 0U, 0U, 0U, 0U, 0U, 0U, 0U, 0U, 0U, 0U, 0U, 0U, 0U, hi_bits, lo_bits,
    )
  }
}

///|
pub fn Sha256Hasher::finalize(self : Sha256Hasher) -> @ct.Digest32 {
  let out = Sha256Regs::new()
  self.finalize_into_regs(out)
  out.to_digest()
}

///|
pub fn Sha256Hasher::finalize_bytes(self : Sha256Hasher) -> Bytes {
  let out = Sha256Regs::new()
  self.finalize_into_regs(out)
  out.to_bytes()
}

///|
pub fn Sha256Hasher::finalize_hex(self : Sha256Hasher) -> String {
  self.finalize().to_hex()
}

///|
/// Zero-temp-allocation single-block SHA-256 starting from IV, writing directly
/// into a fresh 32-byte `FixedArray[Byte]`. Eliminates even the `Sha256Regs`
/// allocation on short one-shot messages (`<= 55` bytes, e.g. 32-byte digests).
fn compress_iv_to_fixed32(
  w0_in : UInt32,
  w1_in : UInt32,
  w2_in : UInt32,
  w3_in : UInt32,
  w4_in : UInt32,
  w5_in : UInt32,
  w6_in : UInt32,
  w7_in : UInt32,
  w8_in : UInt32,
  w9_in : UInt32,
  w10_in : UInt32,
  w11_in : UInt32,
  w12_in : UInt32,
  w13_in : UInt32,
  w14_in : UInt32,
  w15_in : UInt32,
) -> FixedArray[Byte] {
  let mut w0 = w0_in
  let mut w1 = w1_in
  let mut w2 = w2_in
  let mut w3 = w3_in
  let mut w4 = w4_in
  let mut w5 = w5_in
  let mut w6 = w6_in
  let mut w7 = w7_in
  let mut w8 = w8_in
  let mut w9 = w9_in
  let mut w10 = w10_in
  let mut w11 = w11_in
  let mut w12 = w12_in
  let mut w13 = w13_in
  let mut w14 = w14_in
  let mut w15 = w15_in

  let mut a = SHA256_IV0
  let mut b = SHA256_IV1
  let mut c = SHA256_IV2
  let mut d = SHA256_IV3
  let mut e = SHA256_IV4
  let mut f = SHA256_IV5
  let mut g = SHA256_IV6
  let mut h = SHA256_IV7

  // Rounds 0..7
  let t0 = h +
    (((e >> 6) | (e << 26)) ^ ((e >> 11) | (e << 21)) ^ ((e >> 25) | (e << 7))) +
    (g ^ (e & (f ^ g))) +
    0x428a2f98U +
    w0
  d = d + t0
  h = t0 +
    (((a >> 2) | (a << 30)) ^ ((a >> 13) | (a << 19)) ^ ((a >> 22) | (a << 10))) +
    ((a & (b | c)) | (b & c))
  let t1 = g +
    (((d >> 6) | (d << 26)) ^ ((d >> 11) | (d << 21)) ^ ((d >> 25) | (d << 7))) +
    (f ^ (d & (e ^ f))) +
    0x71374491U +
    w1
  c = c + t1
  g = t1 +
    (((h >> 2) | (h << 30)) ^ ((h >> 13) | (h << 19)) ^ ((h >> 22) | (h << 10))) +
    ((h & (a | b)) | (a & b))
  let t2 = f +
    (((c >> 6) | (c << 26)) ^ ((c >> 11) | (c << 21)) ^ ((c >> 25) | (c << 7))) +
    (e ^ (c & (d ^ e))) +
    0xb5c0fbcfU +
    w2
  b = b + t2
  f = t2 +
    (((g >> 2) | (g << 30)) ^ ((g >> 13) | (g << 19)) ^ ((g >> 22) | (g << 10))) +
    ((g & (h | a)) | (h & a))
  let t3 = e +
    (((b >> 6) | (b << 26)) ^ ((b >> 11) | (b << 21)) ^ ((b >> 25) | (b << 7))) +
    (d ^ (b & (c ^ d))) +
    0xe9b5dba5U +
    w3
  a = a + t3
  e = t3 +
    (((f >> 2) | (f << 30)) ^ ((f >> 13) | (f << 19)) ^ ((f >> 22) | (f << 10))) +
    ((f & (g | h)) | (g & h))
  let t4 = d +
    (((a >> 6) | (a << 26)) ^ ((a >> 11) | (a << 21)) ^ ((a >> 25) | (a << 7))) +
    (c ^ (a & (b ^ c))) +
    0x3956c25bU +
    w4
  h = h + t4
  d = t4 +
    (((e >> 2) | (e << 30)) ^ ((e >> 13) | (e << 19)) ^ ((e >> 22) | (e << 10))) +
    ((e & (f | g)) | (f & g))
  let t5 = c +
    (((h >> 6) | (h << 26)) ^ ((h >> 11) | (h << 21)) ^ ((h >> 25) | (h << 7))) +
    (b ^ (h & (a ^ b))) +
    0x59f111f1U +
    w5
  g = g + t5
  c = t5 +
    (((d >> 2) | (d << 30)) ^ ((d >> 13) | (d << 19)) ^ ((d >> 22) | (d << 10))) +
    ((d & (e | f)) | (e & f))
  let t6 = b +
    (((g >> 6) | (g << 26)) ^ ((g >> 11) | (g << 21)) ^ ((g >> 25) | (g << 7))) +
    (a ^ (g & (h ^ a))) +
    0x923f82a4U +
    w6
  f = f + t6
  b = t6 +
    (((c >> 2) | (c << 30)) ^ ((c >> 13) | (c << 19)) ^ ((c >> 22) | (c << 10))) +
    ((c & (d | e)) | (d & e))
  let t7 = a +
    (((f >> 6) | (f << 26)) ^ ((f >> 11) | (f << 21)) ^ ((f >> 25) | (f << 7))) +
    (h ^ (f & (g ^ h))) +
    0xab1c5ed5U +
    w7
  e = e + t7
  a = t7 +
    (((b >> 2) | (b << 30)) ^ ((b >> 13) | (b << 19)) ^ ((b >> 22) | (b << 10))) +
    ((b & (c | d)) | (c & d))

  // Rounds 8..15
  let t8 = h +
    (((e >> 6) | (e << 26)) ^ ((e >> 11) | (e << 21)) ^ ((e >> 25) | (e << 7))) +
    (g ^ (e & (f ^ g))) +
    0xd807aa98U +
    w8
  d = d + t8
  h = t8 +
    (((a >> 2) | (a << 30)) ^ ((a >> 13) | (a << 19)) ^ ((a >> 22) | (a << 10))) +
    ((a & (b | c)) | (b & c))
  let t9 = g +
    (((d >> 6) | (d << 26)) ^ ((d >> 11) | (d << 21)) ^ ((d >> 25) | (d << 7))) +
    (f ^ (d & (e ^ f))) +
    0x12835b01U +
    w9
  c = c + t9
  g = t9 +
    (((h >> 2) | (h << 30)) ^ ((h >> 13) | (h << 19)) ^ ((h >> 22) | (h << 10))) +
    ((h & (a | b)) | (a & b))
  let t10 = f +
    (((c >> 6) | (c << 26)) ^ ((c >> 11) | (c << 21)) ^ ((c >> 25) | (c << 7))) +
    (e ^ (c & (d ^ e))) +
    0x243185beU +
    w10
  b = b + t10
  f = t10 +
    (((g >> 2) | (g << 30)) ^ ((g >> 13) | (g << 19)) ^ ((g >> 22) | (g << 10))) +
    ((g & (h | a)) | (h & a))
  let t11 = e +
    (((b >> 6) | (b << 26)) ^ ((b >> 11) | (b << 21)) ^ ((b >> 25) | (b << 7))) +
    (d ^ (b & (c ^ d))) +
    0x550c7dc3U +
    w11
  a = a + t11
  e = t11 +
    (((f >> 2) | (f << 30)) ^ ((f >> 13) | (f << 19)) ^ ((f >> 22) | (f << 10))) +
    ((f & (g | h)) | (g & h))
  let t12 = d +
    (((a >> 6) | (a << 26)) ^ ((a >> 11) | (a << 21)) ^ ((a >> 25) | (a << 7))) +
    (c ^ (a & (b ^ c))) +
    0x72be5d74U +
    w12
  h = h + t12
  d = t12 +
    (((e >> 2) | (e << 30)) ^ ((e >> 13) | (e << 19)) ^ ((e >> 22) | (e << 10))) +
    ((e & (f | g)) | (f & g))
  let t13 = c +
    (((h >> 6) | (h << 26)) ^ ((h >> 11) | (h << 21)) ^ ((h >> 25) | (h << 7))) +
    (b ^ (h & (a ^ b))) +
    0x80deb1feU +
    w13
  g = g + t13
  c = t13 +
    (((d >> 2) | (d << 30)) ^ ((d >> 13) | (d << 19)) ^ ((d >> 22) | (d << 10))) +
    ((d & (e | f)) | (e & f))
  let t14 = b +
    (((g >> 6) | (g << 26)) ^ ((g >> 11) | (g << 21)) ^ ((g >> 25) | (g << 7))) +
    (a ^ (g & (h ^ a))) +
    0x9bdc06a7U +
    w14
  f = f + t14
  b = t14 +
    (((c >> 2) | (c << 30)) ^ ((c >> 13) | (c << 19)) ^ ((c >> 22) | (c << 10))) +
    ((c & (d | e)) | (d & e))
  let t15 = a +
    (((f >> 6) | (f << 26)) ^ ((f >> 11) | (f << 21)) ^ ((f >> 25) | (f << 7))) +
    (h ^ (f & (g ^ h))) +
    0xc19bf174U +
    w15
  e = e + t15
  a = t15 +
    (((b >> 2) | (b << 30)) ^ ((b >> 13) | (b << 19)) ^ ((b >> 22) | (b << 10))) +
    ((b & (c | d)) | (c & d))

  // Rounds 16..23
  w0 = w0 +
    (((w1 >> 7) | (w1 << 25)) ^ ((w1 >> 18) | (w1 << 14)) ^ (w1 >> 3)) +
    w9 +
    (((w14 >> 17) | (w14 << 15)) ^ ((w14 >> 19) | (w14 << 13)) ^ (w14 >> 10))
  let t16 = h +
    (((e >> 6) | (e << 26)) ^ ((e >> 11) | (e << 21)) ^ ((e >> 25) | (e << 7))) +
    (g ^ (e & (f ^ g))) +
    0xe49b69c1U +
    w0
  d = d + t16
  h = t16 +
    (((a >> 2) | (a << 30)) ^ ((a >> 13) | (a << 19)) ^ ((a >> 22) | (a << 10))) +
    ((a & (b | c)) | (b & c))
  w1 = w1 +
    (((w2 >> 7) | (w2 << 25)) ^ ((w2 >> 18) | (w2 << 14)) ^ (w2 >> 3)) +
    w10 +
    (((w15 >> 17) | (w15 << 15)) ^ ((w15 >> 19) | (w15 << 13)) ^ (w15 >> 10))
  let t17 = g +
    (((d >> 6) | (d << 26)) ^ ((d >> 11) | (d << 21)) ^ ((d >> 25) | (d << 7))) +
    (f ^ (d & (e ^ f))) +
    0xefbe4786U +
    w1
  c = c + t17
  g = t17 +
    (((h >> 2) | (h << 30)) ^ ((h >> 13) | (h << 19)) ^ ((h >> 22) | (h << 10))) +
    ((h & (a | b)) | (a & b))
  w2 = w2 +
    (((w3 >> 7) | (w3 << 25)) ^ ((w3 >> 18) | (w3 << 14)) ^ (w3 >> 3)) +
    w11 +
    (((w0 >> 17) | (w0 << 15)) ^ ((w0 >> 19) | (w0 << 13)) ^ (w0 >> 10))
  let t18 = f +
    (((c >> 6) | (c << 26)) ^ ((c >> 11) | (c << 21)) ^ ((c >> 25) | (c << 7))) +
    (e ^ (c & (d ^ e))) +
    0x0fc19dc6U +
    w2
  b = b + t18
  f = t18 +
    (((g >> 2) | (g << 30)) ^ ((g >> 13) | (g << 19)) ^ ((g >> 22) | (g << 10))) +
    ((g & (h | a)) | (h & a))
  w3 = w3 +
    (((w4 >> 7) | (w4 << 25)) ^ ((w4 >> 18) | (w4 << 14)) ^ (w4 >> 3)) +
    w12 +
    (((w1 >> 17) | (w1 << 15)) ^ ((w1 >> 19) | (w1 << 13)) ^ (w1 >> 10))
  let t19 = e +
    (((b >> 6) | (b << 26)) ^ ((b >> 11) | (b << 21)) ^ ((b >> 25) | (b << 7))) +
    (d ^ (b & (c ^ d))) +
    0x240ca1ccU +
    w3
  a = a + t19
  e = t19 +
    (((f >> 2) | (f << 30)) ^ ((f >> 13) | (f << 19)) ^ ((f >> 22) | (f << 10))) +
    ((f & (g | h)) | (g & h))
  w4 = w4 +
    (((w5 >> 7) | (w5 << 25)) ^ ((w5 >> 18) | (w5 << 14)) ^ (w5 >> 3)) +
    w13 +
    (((w2 >> 17) | (w2 << 15)) ^ ((w2 >> 19) | (w2 << 13)) ^ (w2 >> 10))
  let t20 = d +
    (((a >> 6) | (a << 26)) ^ ((a >> 11) | (a << 21)) ^ ((a >> 25) | (a << 7))) +
    (c ^ (a & (b ^ c))) +
    0x2de92c6fU +
    w4
  h = h + t20
  d = t20 +
    (((e >> 2) | (e << 30)) ^ ((e >> 13) | (e << 19)) ^ ((e >> 22) | (e << 10))) +
    ((e & (f | g)) | (f & g))
  w5 = w5 +
    (((w6 >> 7) | (w6 << 25)) ^ ((w6 >> 18) | (w6 << 14)) ^ (w6 >> 3)) +
    w14 +
    (((w3 >> 17) | (w3 << 15)) ^ ((w3 >> 19) | (w3 << 13)) ^ (w3 >> 10))
  let t21 = c +
    (((h >> 6) | (h << 26)) ^ ((h >> 11) | (h << 21)) ^ ((h >> 25) | (h << 7))) +
    (b ^ (h & (a ^ b))) +
    0x4a7484aaU +
    w5
  g = g + t21
  c = t21 +
    (((d >> 2) | (d << 30)) ^ ((d >> 13) | (d << 19)) ^ ((d >> 22) | (d << 10))) +
    ((d & (e | f)) | (e & f))
  w6 = w6 +
    (((w7 >> 7) | (w7 << 25)) ^ ((w7 >> 18) | (w7 << 14)) ^ (w7 >> 3)) +
    w15 +
    (((w4 >> 17) | (w4 << 15)) ^ ((w4 >> 19) | (w4 << 13)) ^ (w4 >> 10))
  let t22 = b +
    (((g >> 6) | (g << 26)) ^ ((g >> 11) | (g << 21)) ^ ((g >> 25) | (g << 7))) +
    (a ^ (g & (h ^ a))) +
    0x5cb0a9dcU +
    w6
  f = f + t22
  b = t22 +
    (((c >> 2) | (c << 30)) ^ ((c >> 13) | (c << 19)) ^ ((c >> 22) | (c << 10))) +
    ((c & (d | e)) | (d & e))
  w7 = w7 +
    (((w8 >> 7) | (w8 << 25)) ^ ((w8 >> 18) | (w8 << 14)) ^ (w8 >> 3)) +
    w0 +
    (((w5 >> 17) | (w5 << 15)) ^ ((w5 >> 19) | (w5 << 13)) ^ (w5 >> 10))
  let t23 = a +
    (((f >> 6) | (f << 26)) ^ ((f >> 11) | (f << 21)) ^ ((f >> 25) | (f << 7))) +
    (h ^ (f & (g ^ h))) +
    0x76f988daU +
    w7
  e = e + t23
  a = t23 +
    (((b >> 2) | (b << 30)) ^ ((b >> 13) | (b << 19)) ^ ((b >> 22) | (b << 10))) +
    ((b & (c | d)) | (c & d))

  // Rounds 24..31
  w8 = w8 +
    (((w9 >> 7) | (w9 << 25)) ^ ((w9 >> 18) | (w9 << 14)) ^ (w9 >> 3)) +
    w1 +
    (((w6 >> 17) | (w6 << 15)) ^ ((w6 >> 19) | (w6 << 13)) ^ (w6 >> 10))
  let t24 = h +
    (((e >> 6) | (e << 26)) ^ ((e >> 11) | (e << 21)) ^ ((e >> 25) | (e << 7))) +
    (g ^ (e & (f ^ g))) +
    0x983e5152U +
    w8
  d = d + t24
  h = t24 +
    (((a >> 2) | (a << 30)) ^ ((a >> 13) | (a << 19)) ^ ((a >> 22) | (a << 10))) +
    ((a & (b | c)) | (b & c))
  w9 = w9 +
    (((w10 >> 7) | (w10 << 25)) ^ ((w10 >> 18) | (w10 << 14)) ^ (w10 >> 3)) +
    w2 +
    (((w7 >> 17) | (w7 << 15)) ^ ((w7 >> 19) | (w7 << 13)) ^ (w7 >> 10))
  let t25 = g +
    (((d >> 6) | (d << 26)) ^ ((d >> 11) | (d << 21)) ^ ((d >> 25) | (d << 7))) +
    (f ^ (d & (e ^ f))) +
    0xa831c66dU +
    w9
  c = c + t25
  g = t25 +
    (((h >> 2) | (h << 30)) ^ ((h >> 13) | (h << 19)) ^ ((h >> 22) | (h << 10))) +
    ((h & (a | b)) | (a & b))
  w10 = w10 +
    (((w11 >> 7) | (w11 << 25)) ^ ((w11 >> 18) | (w11 << 14)) ^ (w11 >> 3)) +
    w3 +
    (((w8 >> 17) | (w8 << 15)) ^ ((w8 >> 19) | (w8 << 13)) ^ (w8 >> 10))
  let t26 = f +
    (((c >> 6) | (c << 26)) ^ ((c >> 11) | (c << 21)) ^ ((c >> 25) | (c << 7))) +
    (e ^ (c & (d ^ e))) +
    0xb00327c8U +
    w10
  b = b + t26
  f = t26 +
    (((g >> 2) | (g << 30)) ^ ((g >> 13) | (g << 19)) ^ ((g >> 22) | (g << 10))) +
    ((g & (h | a)) | (h & a))
  w11 = w11 +
    (((w12 >> 7) | (w12 << 25)) ^ ((w12 >> 18) | (w12 << 14)) ^ (w12 >> 3)) +
    w4 +
    (((w9 >> 17) | (w9 << 15)) ^ ((w9 >> 19) | (w9 << 13)) ^ (w9 >> 10))
  let t27 = e +
    (((b >> 6) | (b << 26)) ^ ((b >> 11) | (b << 21)) ^ ((b >> 25) | (b << 7))) +
    (d ^ (b & (c ^ d))) +
    0xbf597fc7U +
    w11
  a = a + t27
  e = t27 +
    (((f >> 2) | (f << 30)) ^ ((f >> 13) | (f << 19)) ^ ((f >> 22) | (f << 10))) +
    ((f & (g | h)) | (g & h))
  w12 = w12 +
    (((w13 >> 7) | (w13 << 25)) ^ ((w13 >> 18) | (w13 << 14)) ^ (w13 >> 3)) +
    w5 +
    (((w10 >> 17) | (w10 << 15)) ^ ((w10 >> 19) | (w10 << 13)) ^ (w10 >> 10))
  let t28 = d +
    (((a >> 6) | (a << 26)) ^ ((a >> 11) | (a << 21)) ^ ((a >> 25) | (a << 7))) +
    (c ^ (a & (b ^ c))) +
    0xc6e00bf3U +
    w12
  h = h + t28
  d = t28 +
    (((e >> 2) | (e << 30)) ^ ((e >> 13) | (e << 19)) ^ ((e >> 22) | (e << 10))) +
    ((e & (f | g)) | (f & g))
  w13 = w13 +
    (((w14 >> 7) | (w14 << 25)) ^ ((w14 >> 18) | (w14 << 14)) ^ (w14 >> 3)) +
    w6 +
    (((w11 >> 17) | (w11 << 15)) ^ ((w11 >> 19) | (w11 << 13)) ^ (w11 >> 10))
  let t29 = c +
    (((h >> 6) | (h << 26)) ^ ((h >> 11) | (h << 21)) ^ ((h >> 25) | (h << 7))) +
    (b ^ (h & (a ^ b))) +
    0xd5a79147U +
    w13
  g = g + t29
  c = t29 +
    (((d >> 2) | (d << 30)) ^ ((d >> 13) | (d << 19)) ^ ((d >> 22) | (d << 10))) +
    ((d & (e | f)) | (e & f))
  w14 = w14 +
    (((w15 >> 7) | (w15 << 25)) ^ ((w15 >> 18) | (w15 << 14)) ^ (w15 >> 3)) +
    w7 +
    (((w12 >> 17) | (w12 << 15)) ^ ((w12 >> 19) | (w12 << 13)) ^ (w12 >> 10))
  let t30 = b +
    (((g >> 6) | (g << 26)) ^ ((g >> 11) | (g << 21)) ^ ((g >> 25) | (g << 7))) +
    (a ^ (g & (h ^ a))) +
    0x06ca6351U +
    w14
  f = f + t30
  b = t30 +
    (((c >> 2) | (c << 30)) ^ ((c >> 13) | (c << 19)) ^ ((c >> 22) | (c << 10))) +
    ((c & (d | e)) | (d & e))
  w15 = w15 +
    (((w0 >> 7) | (w0 << 25)) ^ ((w0 >> 18) | (w0 << 14)) ^ (w0 >> 3)) +
    w8 +
    (((w13 >> 17) | (w13 << 15)) ^ ((w13 >> 19) | (w13 << 13)) ^ (w13 >> 10))
  let t31 = a +
    (((f >> 6) | (f << 26)) ^ ((f >> 11) | (f << 21)) ^ ((f >> 25) | (f << 7))) +
    (h ^ (f & (g ^ h))) +
    0x14292967U +
    w15
  e = e + t31
  a = t31 +
    (((b >> 2) | (b << 30)) ^ ((b >> 13) | (b << 19)) ^ ((b >> 22) | (b << 10))) +
    ((b & (c | d)) | (c & d))

  // Rounds 32..39
  w0 = w0 +
    (((w1 >> 7) | (w1 << 25)) ^ ((w1 >> 18) | (w1 << 14)) ^ (w1 >> 3)) +
    w9 +
    (((w14 >> 17) | (w14 << 15)) ^ ((w14 >> 19) | (w14 << 13)) ^ (w14 >> 10))
  let t32 = h +
    (((e >> 6) | (e << 26)) ^ ((e >> 11) | (e << 21)) ^ ((e >> 25) | (e << 7))) +
    (g ^ (e & (f ^ g))) +
    0x27b70a85U +
    w0
  d = d + t32
  h = t32 +
    (((a >> 2) | (a << 30)) ^ ((a >> 13) | (a << 19)) ^ ((a >> 22) | (a << 10))) +
    ((a & (b | c)) | (b & c))
  w1 = w1 +
    (((w2 >> 7) | (w2 << 25)) ^ ((w2 >> 18) | (w2 << 14)) ^ (w2 >> 3)) +
    w10 +
    (((w15 >> 17) | (w15 << 15)) ^ ((w15 >> 19) | (w15 << 13)) ^ (w15 >> 10))
  let t33 = g +
    (((d >> 6) | (d << 26)) ^ ((d >> 11) | (d << 21)) ^ ((d >> 25) | (d << 7))) +
    (f ^ (d & (e ^ f))) +
    0x2e1b2138U +
    w1
  c = c + t33
  g = t33 +
    (((h >> 2) | (h << 30)) ^ ((h >> 13) | (h << 19)) ^ ((h >> 22) | (h << 10))) +
    ((h & (a | b)) | (a & b))
  w2 = w2 +
    (((w3 >> 7) | (w3 << 25)) ^ ((w3 >> 18) | (w3 << 14)) ^ (w3 >> 3)) +
    w11 +
    (((w0 >> 17) | (w0 << 15)) ^ ((w0 >> 19) | (w0 << 13)) ^ (w0 >> 10))
  let t34 = f +
    (((c >> 6) | (c << 26)) ^ ((c >> 11) | (c << 21)) ^ ((c >> 25) | (c << 7))) +
    (e ^ (c & (d ^ e))) +
    0x4d2c6dfcU +
    w2
  b = b + t34
  f = t34 +
    (((g >> 2) | (g << 30)) ^ ((g >> 13) | (g << 19)) ^ ((g >> 22) | (g << 10))) +
    ((g & (h | a)) | (h & a))
  w3 = w3 +
    (((w4 >> 7) | (w4 << 25)) ^ ((w4 >> 18) | (w4 << 14)) ^ (w4 >> 3)) +
    w12 +
    (((w1 >> 17) | (w1 << 15)) ^ ((w1 >> 19) | (w1 << 13)) ^ (w1 >> 10))
  let t35 = e +
    (((b >> 6) | (b << 26)) ^ ((b >> 11) | (b << 21)) ^ ((b >> 25) | (b << 7))) +
    (d ^ (b & (c ^ d))) +
    0x53380d13U +
    w3
  a = a + t35
  e = t35 +
    (((f >> 2) | (f << 30)) ^ ((f >> 13) | (f << 19)) ^ ((f >> 22) | (f << 10))) +
    ((f & (g | h)) | (g & h))
  w4 = w4 +
    (((w5 >> 7) | (w5 << 25)) ^ ((w5 >> 18) | (w5 << 14)) ^ (w5 >> 3)) +
    w13 +
    (((w2 >> 17) | (w2 << 15)) ^ ((w2 >> 19) | (w2 << 13)) ^ (w2 >> 10))
  let t36 = d +
    (((a >> 6) | (a << 26)) ^ ((a >> 11) | (a << 21)) ^ ((a >> 25) | (a << 7))) +
    (c ^ (a & (b ^ c))) +
    0x650a7354U +
    w4
  h = h + t36
  d = t36 +
    (((e >> 2) | (e << 30)) ^ ((e >> 13) | (e << 19)) ^ ((e >> 22) | (e << 10))) +
    ((e & (f | g)) | (f & g))
  w5 = w5 +
    (((w6 >> 7) | (w6 << 25)) ^ ((w6 >> 18) | (w6 << 14)) ^ (w6 >> 3)) +
    w14 +
    (((w3 >> 17) | (w3 << 15)) ^ ((w3 >> 19) | (w3 << 13)) ^ (w3 >> 10))
  let t37 = c +
    (((h >> 6) | (h << 26)) ^ ((h >> 11) | (h << 21)) ^ ((h >> 25) | (h << 7))) +
    (b ^ (h & (a ^ b))) +
    0x766a0abbU +
    w5
  g = g + t37
  c = t37 +
    (((d >> 2) | (d << 30)) ^ ((d >> 13) | (d << 19)) ^ ((d >> 22) | (d << 10))) +
    ((d & (e | f)) | (e & f))
  w6 = w6 +
    (((w7 >> 7) | (w7 << 25)) ^ ((w7 >> 18) | (w7 << 14)) ^ (w7 >> 3)) +
    w15 +
    (((w4 >> 17) | (w4 << 15)) ^ ((w4 >> 19) | (w4 << 13)) ^ (w4 >> 10))
  let t38 = b +
    (((g >> 6) | (g << 26)) ^ ((g >> 11) | (g << 21)) ^ ((g >> 25) | (g << 7))) +
    (a ^ (g & (h ^ a))) +
    0x81c2c92eU +
    w6
  f = f + t38
  b = t38 +
    (((c >> 2) | (c << 30)) ^ ((c >> 13) | (c << 19)) ^ ((c >> 22) | (c << 10))) +
    ((c & (d | e)) | (d & e))
  w7 = w7 +
    (((w8 >> 7) | (w8 << 25)) ^ ((w8 >> 18) | (w8 << 14)) ^ (w8 >> 3)) +
    w0 +
    (((w5 >> 17) | (w5 << 15)) ^ ((w5 >> 19) | (w5 << 13)) ^ (w5 >> 10))
  let t39 = a +
    (((f >> 6) | (f << 26)) ^ ((f >> 11) | (f << 21)) ^ ((f >> 25) | (f << 7))) +
    (h ^ (f & (g ^ h))) +
    0x92722c85U +
    w7
  e = e + t39
  a = t39 +
    (((b >> 2) | (b << 30)) ^ ((b >> 13) | (b << 19)) ^ ((b >> 22) | (b << 10))) +
    ((b & (c | d)) | (c & d))

  // Rounds 40..47
  w8 = w8 +
    (((w9 >> 7) | (w9 << 25)) ^ ((w9 >> 18) | (w9 << 14)) ^ (w9 >> 3)) +
    w1 +
    (((w6 >> 17) | (w6 << 15)) ^ ((w6 >> 19) | (w6 << 13)) ^ (w6 >> 10))
  let t40 = h +
    (((e >> 6) | (e << 26)) ^ ((e >> 11) | (e << 21)) ^ ((e >> 25) | (e << 7))) +
    (g ^ (e & (f ^ g))) +
    0xa2bfe8a1U +
    w8
  d = d + t40
  h = t40 +
    (((a >> 2) | (a << 30)) ^ ((a >> 13) | (a << 19)) ^ ((a >> 22) | (a << 10))) +
    ((a & (b | c)) | (b & c))
  w9 = w9 +
    (((w10 >> 7) | (w10 << 25)) ^ ((w10 >> 18) | (w10 << 14)) ^ (w10 >> 3)) +
    w2 +
    (((w7 >> 17) | (w7 << 15)) ^ ((w7 >> 19) | (w7 << 13)) ^ (w7 >> 10))
  let t41 = g +
    (((d >> 6) | (d << 26)) ^ ((d >> 11) | (d << 21)) ^ ((d >> 25) | (d << 7))) +
    (f ^ (d & (e ^ f))) +
    0xa81a664bU +
    w9
  c = c + t41
  g = t41 +
    (((h >> 2) | (h << 30)) ^ ((h >> 13) | (h << 19)) ^ ((h >> 22) | (h << 10))) +
    ((h & (a | b)) | (a & b))
  w10 = w10 +
    (((w11 >> 7) | (w11 << 25)) ^ ((w11 >> 18) | (w11 << 14)) ^ (w11 >> 3)) +
    w3 +
    (((w8 >> 17) | (w8 << 15)) ^ ((w8 >> 19) | (w8 << 13)) ^ (w8 >> 10))
  let t42 = f +
    (((c >> 6) | (c << 26)) ^ ((c >> 11) | (c << 21)) ^ ((c >> 25) | (c << 7))) +
    (e ^ (c & (d ^ e))) +
    0xc24b8b70U +
    w10
  b = b + t42
  f = t42 +
    (((g >> 2) | (g << 30)) ^ ((g >> 13) | (g << 19)) ^ ((g >> 22) | (g << 10))) +
    ((g & (h | a)) | (h & a))
  w11 = w11 +
    (((w12 >> 7) | (w12 << 25)) ^ ((w12 >> 18) | (w12 << 14)) ^ (w12 >> 3)) +
    w4 +
    (((w9 >> 17) | (w9 << 15)) ^ ((w9 >> 19) | (w9 << 13)) ^ (w9 >> 10))
  let t43 = e +
    (((b >> 6) | (b << 26)) ^ ((b >> 11) | (b << 21)) ^ ((b >> 25) | (b << 7))) +
    (d ^ (b & (c ^ d))) +
    0xc76c51a3U +
    w11
  a = a + t43
  e = t43 +
    (((f >> 2) | (f << 30)) ^ ((f >> 13) | (f << 19)) ^ ((f >> 22) | (f << 10))) +
    ((f & (g | h)) | (g & h))
  w12 = w12 +
    (((w13 >> 7) | (w13 << 25)) ^ ((w13 >> 18) | (w13 << 14)) ^ (w13 >> 3)) +
    w5 +
    (((w10 >> 17) | (w10 << 15)) ^ ((w10 >> 19) | (w10 << 13)) ^ (w10 >> 10))
  let t44 = d +
    (((a >> 6) | (a << 26)) ^ ((a >> 11) | (a << 21)) ^ ((a >> 25) | (a << 7))) +
    (c ^ (a & (b ^ c))) +
    0xd192e819U +
    w12
  h = h + t44
  d = t44 +
    (((e >> 2) | (e << 30)) ^ ((e >> 13) | (e << 19)) ^ ((e >> 22) | (e << 10))) +
    ((e & (f | g)) | (f & g))
  w13 = w13 +
    (((w14 >> 7) | (w14 << 25)) ^ ((w14 >> 18) | (w14 << 14)) ^ (w14 >> 3)) +
    w6 +
    (((w11 >> 17) | (w11 << 15)) ^ ((w11 >> 19) | (w11 << 13)) ^ (w11 >> 10))
  let t45 = c +
    (((h >> 6) | (h << 26)) ^ ((h >> 11) | (h << 21)) ^ ((h >> 25) | (h << 7))) +
    (b ^ (h & (a ^ b))) +
    0xd6990624U +
    w13
  g = g + t45
  c = t45 +
    (((d >> 2) | (d << 30)) ^ ((d >> 13) | (d << 19)) ^ ((d >> 22) | (d << 10))) +
    ((d & (e | f)) | (e & f))
  w14 = w14 +
    (((w15 >> 7) | (w15 << 25)) ^ ((w15 >> 18) | (w15 << 14)) ^ (w15 >> 3)) +
    w7 +
    (((w12 >> 17) | (w12 << 15)) ^ ((w12 >> 19) | (w12 << 13)) ^ (w12 >> 10))
  let t46 = b +
    (((g >> 6) | (g << 26)) ^ ((g >> 11) | (g << 21)) ^ ((g >> 25) | (g << 7))) +
    (a ^ (g & (h ^ a))) +
    0xf40e3585U +
    w14
  f = f + t46
  b = t46 +
    (((c >> 2) | (c << 30)) ^ ((c >> 13) | (c << 19)) ^ ((c >> 22) | (c << 10))) +
    ((c & (d | e)) | (d & e))
  w15 = w15 +
    (((w0 >> 7) | (w0 << 25)) ^ ((w0 >> 18) | (w0 << 14)) ^ (w0 >> 3)) +
    w8 +
    (((w13 >> 17) | (w13 << 15)) ^ ((w13 >> 19) | (w13 << 13)) ^ (w13 >> 10))
  let t47 = a +
    (((f >> 6) | (f << 26)) ^ ((f >> 11) | (f << 21)) ^ ((f >> 25) | (f << 7))) +
    (h ^ (f & (g ^ h))) +
    0x106aa070U +
    w15
  e = e + t47
  a = t47 +
    (((b >> 2) | (b << 30)) ^ ((b >> 13) | (b << 19)) ^ ((b >> 22) | (b << 10))) +
    ((b & (c | d)) | (c & d))

  // Rounds 48..55
  w0 = w0 +
    (((w1 >> 7) | (w1 << 25)) ^ ((w1 >> 18) | (w1 << 14)) ^ (w1 >> 3)) +
    w9 +
    (((w14 >> 17) | (w14 << 15)) ^ ((w14 >> 19) | (w14 << 13)) ^ (w14 >> 10))
  let t48 = h +
    (((e >> 6) | (e << 26)) ^ ((e >> 11) | (e << 21)) ^ ((e >> 25) | (e << 7))) +
    (g ^ (e & (f ^ g))) +
    0x19a4c116U +
    w0
  d = d + t48
  h = t48 +
    (((a >> 2) | (a << 30)) ^ ((a >> 13) | (a << 19)) ^ ((a >> 22) | (a << 10))) +
    ((a & (b | c)) | (b & c))
  w1 = w1 +
    (((w2 >> 7) | (w2 << 25)) ^ ((w2 >> 18) | (w2 << 14)) ^ (w2 >> 3)) +
    w10 +
    (((w15 >> 17) | (w15 << 15)) ^ ((w15 >> 19) | (w15 << 13)) ^ (w15 >> 10))
  let t49 = g +
    (((d >> 6) | (d << 26)) ^ ((d >> 11) | (d << 21)) ^ ((d >> 25) | (d << 7))) +
    (f ^ (d & (e ^ f))) +
    0x1e376c08U +
    w1
  c = c + t49
  g = t49 +
    (((h >> 2) | (h << 30)) ^ ((h >> 13) | (h << 19)) ^ ((h >> 22) | (h << 10))) +
    ((h & (a | b)) | (a & b))
  w2 = w2 +
    (((w3 >> 7) | (w3 << 25)) ^ ((w3 >> 18) | (w3 << 14)) ^ (w3 >> 3)) +
    w11 +
    (((w0 >> 17) | (w0 << 15)) ^ ((w0 >> 19) | (w0 << 13)) ^ (w0 >> 10))
  let t50 = f +
    (((c >> 6) | (c << 26)) ^ ((c >> 11) | (c << 21)) ^ ((c >> 25) | (c << 7))) +
    (e ^ (c & (d ^ e))) +
    0x2748774cU +
    w2
  b = b + t50
  f = t50 +
    (((g >> 2) | (g << 30)) ^ ((g >> 13) | (g << 19)) ^ ((g >> 22) | (g << 10))) +
    ((g & (h | a)) | (h & a))
  w3 = w3 +
    (((w4 >> 7) | (w4 << 25)) ^ ((w4 >> 18) | (w4 << 14)) ^ (w4 >> 3)) +
    w12 +
    (((w1 >> 17) | (w1 << 15)) ^ ((w1 >> 19) | (w1 << 13)) ^ (w1 >> 10))
  let t51 = e +
    (((b >> 6) | (b << 26)) ^ ((b >> 11) | (b << 21)) ^ ((b >> 25) | (b << 7))) +
    (d ^ (b & (c ^ d))) +
    0x34b0bcb5U +
    w3
  a = a + t51
  e = t51 +
    (((f >> 2) | (f << 30)) ^ ((f >> 13) | (f << 19)) ^ ((f >> 22) | (f << 10))) +
    ((f & (g | h)) | (g & h))
  w4 = w4 +
    (((w5 >> 7) | (w5 << 25)) ^ ((w5 >> 18) | (w5 << 14)) ^ (w5 >> 3)) +
    w13 +
    (((w2 >> 17) | (w2 << 15)) ^ ((w2 >> 19) | (w2 << 13)) ^ (w2 >> 10))
  let t52 = d +
    (((a >> 6) | (a << 26)) ^ ((a >> 11) | (a << 21)) ^ ((a >> 25) | (a << 7))) +
    (c ^ (a & (b ^ c))) +
    0x391c0cb3U +
    w4
  h = h + t52
  d = t52 +
    (((e >> 2) | (e << 30)) ^ ((e >> 13) | (e << 19)) ^ ((e >> 22) | (e << 10))) +
    ((e & (f | g)) | (f & g))
  w5 = w5 +
    (((w6 >> 7) | (w6 << 25)) ^ ((w6 >> 18) | (w6 << 14)) ^ (w6 >> 3)) +
    w14 +
    (((w3 >> 17) | (w3 << 15)) ^ ((w3 >> 19) | (w3 << 13)) ^ (w3 >> 10))
  let t53 = c +
    (((h >> 6) | (h << 26)) ^ ((h >> 11) | (h << 21)) ^ ((h >> 25) | (h << 7))) +
    (b ^ (h & (a ^ b))) +
    0x4ed8aa4aU +
    w5
  g = g + t53
  c = t53 +
    (((d >> 2) | (d << 30)) ^ ((d >> 13) | (d << 19)) ^ ((d >> 22) | (d << 10))) +
    ((d & (e | f)) | (e & f))
  w6 = w6 +
    (((w7 >> 7) | (w7 << 25)) ^ ((w7 >> 18) | (w7 << 14)) ^ (w7 >> 3)) +
    w15 +
    (((w4 >> 17) | (w4 << 15)) ^ ((w4 >> 19) | (w4 << 13)) ^ (w4 >> 10))
  let t54 = b +
    (((g >> 6) | (g << 26)) ^ ((g >> 11) | (g << 21)) ^ ((g >> 25) | (g << 7))) +
    (a ^ (g & (h ^ a))) +
    0x5b9cca4fU +
    w6
  f = f + t54
  b = t54 +
    (((c >> 2) | (c << 30)) ^ ((c >> 13) | (c << 19)) ^ ((c >> 22) | (c << 10))) +
    ((c & (d | e)) | (d & e))
  w7 = w7 +
    (((w8 >> 7) | (w8 << 25)) ^ ((w8 >> 18) | (w8 << 14)) ^ (w8 >> 3)) +
    w0 +
    (((w5 >> 17) | (w5 << 15)) ^ ((w5 >> 19) | (w5 << 13)) ^ (w5 >> 10))
  let t55 = a +
    (((f >> 6) | (f << 26)) ^ ((f >> 11) | (f << 21)) ^ ((f >> 25) | (f << 7))) +
    (h ^ (f & (g ^ h))) +
    0x682e6ff3U +
    w7
  e = e + t55
  a = t55 +
    (((b >> 2) | (b << 30)) ^ ((b >> 13) | (b << 19)) ^ ((b >> 22) | (b << 10))) +
    ((b & (c | d)) | (c & d))

  // Rounds 56..63
  w8 = w8 +
    (((w9 >> 7) | (w9 << 25)) ^ ((w9 >> 18) | (w9 << 14)) ^ (w9 >> 3)) +
    w1 +
    (((w6 >> 17) | (w6 << 15)) ^ ((w6 >> 19) | (w6 << 13)) ^ (w6 >> 10))
  let t56 = h +
    (((e >> 6) | (e << 26)) ^ ((e >> 11) | (e << 21)) ^ ((e >> 25) | (e << 7))) +
    (g ^ (e & (f ^ g))) +
    0x748f82eeU +
    w8
  d = d + t56
  h = t56 +
    (((a >> 2) | (a << 30)) ^ ((a >> 13) | (a << 19)) ^ ((a >> 22) | (a << 10))) +
    ((a & (b | c)) | (b & c))
  w9 = w9 +
    (((w10 >> 7) | (w10 << 25)) ^ ((w10 >> 18) | (w10 << 14)) ^ (w10 >> 3)) +
    w2 +
    (((w7 >> 17) | (w7 << 15)) ^ ((w7 >> 19) | (w7 << 13)) ^ (w7 >> 10))
  let t57 = g +
    (((d >> 6) | (d << 26)) ^ ((d >> 11) | (d << 21)) ^ ((d >> 25) | (d << 7))) +
    (f ^ (d & (e ^ f))) +
    0x78a5636fU +
    w9
  c = c + t57
  g = t57 +
    (((h >> 2) | (h << 30)) ^ ((h >> 13) | (h << 19)) ^ ((h >> 22) | (h << 10))) +
    ((h & (a | b)) | (a & b))
  w10 = w10 +
    (((w11 >> 7) | (w11 << 25)) ^ ((w11 >> 18) | (w11 << 14)) ^ (w11 >> 3)) +
    w3 +
    (((w8 >> 17) | (w8 << 15)) ^ ((w8 >> 19) | (w8 << 13)) ^ (w8 >> 10))
  let t58 = f +
    (((c >> 6) | (c << 26)) ^ ((c >> 11) | (c << 21)) ^ ((c >> 25) | (c << 7))) +
    (e ^ (c & (d ^ e))) +
    0x84c87814U +
    w10
  b = b + t58
  f = t58 +
    (((g >> 2) | (g << 30)) ^ ((g >> 13) | (g << 19)) ^ ((g >> 22) | (g << 10))) +
    ((g & (h | a)) | (h & a))
  w11 = w11 +
    (((w12 >> 7) | (w12 << 25)) ^ ((w12 >> 18) | (w12 << 14)) ^ (w12 >> 3)) +
    w4 +
    (((w9 >> 17) | (w9 << 15)) ^ ((w9 >> 19) | (w9 << 13)) ^ (w9 >> 10))
  let t59 = e +
    (((b >> 6) | (b << 26)) ^ ((b >> 11) | (b << 21)) ^ ((b >> 25) | (b << 7))) +
    (d ^ (b & (c ^ d))) +
    0x8cc70208U +
    w11
  a = a + t59
  e = t59 +
    (((f >> 2) | (f << 30)) ^ ((f >> 13) | (f << 19)) ^ ((f >> 22) | (f << 10))) +
    ((f & (g | h)) | (g & h))
  w12 = w12 +
    (((w13 >> 7) | (w13 << 25)) ^ ((w13 >> 18) | (w13 << 14)) ^ (w13 >> 3)) +
    w5 +
    (((w10 >> 17) | (w10 << 15)) ^ ((w10 >> 19) | (w10 << 13)) ^ (w10 >> 10))
  let t60 = d +
    (((a >> 6) | (a << 26)) ^ ((a >> 11) | (a << 21)) ^ ((a >> 25) | (a << 7))) +
    (c ^ (a & (b ^ c))) +
    0x90befffaU +
    w12
  h = h + t60
  d = t60 +
    (((e >> 2) | (e << 30)) ^ ((e >> 13) | (e << 19)) ^ ((e >> 22) | (e << 10))) +
    ((e & (f | g)) | (f & g))
  w13 = w13 +
    (((w14 >> 7) | (w14 << 25)) ^ ((w14 >> 18) | (w14 << 14)) ^ (w14 >> 3)) +
    w6 +
    (((w11 >> 17) | (w11 << 15)) ^ ((w11 >> 19) | (w11 << 13)) ^ (w11 >> 10))
  let t61 = c +
    (((h >> 6) | (h << 26)) ^ ((h >> 11) | (h << 21)) ^ ((h >> 25) | (h << 7))) +
    (b ^ (h & (a ^ b))) +
    0xa4506cebU +
    w13
  g = g + t61
  c = t61 +
    (((d >> 2) | (d << 30)) ^ ((d >> 13) | (d << 19)) ^ ((d >> 22) | (d << 10))) +
    ((d & (e | f)) | (e & f))
  w14 = w14 +
    (((w15 >> 7) | (w15 << 25)) ^ ((w15 >> 18) | (w15 << 14)) ^ (w15 >> 3)) +
    w7 +
    (((w12 >> 17) | (w12 << 15)) ^ ((w12 >> 19) | (w12 << 13)) ^ (w12 >> 10))
  let t62 = b +
    (((g >> 6) | (g << 26)) ^ ((g >> 11) | (g << 21)) ^ ((g >> 25) | (g << 7))) +
    (a ^ (g & (h ^ a))) +
    0xbef9a3f7U +
    w14
  f = f + t62
  b = t62 +
    (((c >> 2) | (c << 30)) ^ ((c >> 13) | (c << 19)) ^ ((c >> 22) | (c << 10))) +
    ((c & (d | e)) | (d & e))
  w15 = w15 +
    (((w0 >> 7) | (w0 << 25)) ^ ((w0 >> 18) | (w0 << 14)) ^ (w0 >> 3)) +
    w8 +
    (((w13 >> 17) | (w13 << 15)) ^ ((w13 >> 19) | (w13 << 13)) ^ (w13 >> 10))
  let t63 = a +
    (((f >> 6) | (f << 26)) ^ ((f >> 11) | (f << 21)) ^ ((f >> 25) | (f << 7))) +
    (h ^ (f & (g ^ h))) +
    0xc67178f2U +
    w15
  e = e + t63
  a = t63 +
    (((b >> 2) | (b << 30)) ^ ((b >> 13) | (b << 19)) ^ ((b >> 22) | (b << 10))) +
    ((b & (c | d)) | (c & d))

  write_words_to_fixed32(
    SHA256_IV0 + a,
    SHA256_IV1 + b,
    SHA256_IV2 + c,
    SHA256_IV3 + d,
    SHA256_IV4 + e,
    SHA256_IV5 + f,
    SHA256_IV6 + g,
    SHA256_IV7 + h,
  )
}

///|
/// One-shot pure-MoonBit SHA-256 returning raw 32 `Bytes`.
pub fn sha256_bytes(data : Bytes) -> Bytes {
  let len = data.length()
  if len == 32 {
    return compress_iv_to_fixed32(
      data.unsafe_read_uint32_be(0),
      data.unsafe_read_uint32_be(4),
      data.unsafe_read_uint32_be(8),
      data.unsafe_read_uint32_be(12),
      data.unsafe_read_uint32_be(16),
      data.unsafe_read_uint32_be(20),
      data.unsafe_read_uint32_be(24),
      data.unsafe_read_uint32_be(28),
      0x80000000U,
      0U,
      0U,
      0U,
      0U,
      0U,
      0U,
      256U,
    ).unsafe_reinterpret_as_bytes()
  }
  if len < 56 {
    let bits = (len << 3).reinterpret_as_uint()
    return compress_iv_to_fixed32(
      load_padded_tail_word(data, 0, len, 0),
      load_padded_tail_word(data, 0, len, 1),
      load_padded_tail_word(data, 0, len, 2),
      load_padded_tail_word(data, 0, len, 3),
      load_padded_tail_word(data, 0, len, 4),
      load_padded_tail_word(data, 0, len, 5),
      load_padded_tail_word(data, 0, len, 6),
      load_padded_tail_word(data, 0, len, 7),
      load_padded_tail_word(data, 0, len, 8),
      load_padded_tail_word(data, 0, len, 9),
      load_padded_tail_word(data, 0, len, 10),
      load_padded_tail_word(data, 0, len, 11),
      load_padded_tail_word(data, 0, len, 12),
      load_padded_tail_word(data, 0, len, 13),
      0U,
      bits,
    ).unsafe_reinterpret_as_bytes()
  }
  let st = Sha256Regs::new()
  sha256_update_and_pad_bytes(st, data, 0UL)
  st.to_bytes()
}

///|
/// One-shot pure-MoonBit SHA-256 returning `@ct.Digest32`.
pub fn sha256_digest(data : Bytes) -> @ct.Digest32 {
  let len = data.length()
  if len == 32 {
    return @ct.Digest32::from_fixed(
      compress_iv_to_fixed32(
        data.unsafe_read_uint32_be(0),
        data.unsafe_read_uint32_be(4),
        data.unsafe_read_uint32_be(8),
        data.unsafe_read_uint32_be(12),
        data.unsafe_read_uint32_be(16),
        data.unsafe_read_uint32_be(20),
        data.unsafe_read_uint32_be(24),
        data.unsafe_read_uint32_be(28),
        0x80000000U,
        0U,
        0U,
        0U,
        0U,
        0U,
        0U,
        256U,
      ),
    ).unwrap()
  }
  let st = Sha256Regs::new()
  sha256_update_and_pad_bytes(st, data, 0UL)
  st.to_digest()
}

///|
/// One-shot pure-MoonBit SHA-256 returning lowercase 64-char hex.
pub fn sha256_hex(data : Bytes) -> String {
  bytes_to_hex(sha256_bytes(data))
}

///|
/// One-shot pure-MoonBit SHA-256 over strict RFC 3629 UTF-8 encoding of `text`.
pub fn sha256_utf8(text : String) -> @ct.Digest32 raise CodecError {
  sha256_digest(utf8_encode_strict(text))
}

///|
/// One-shot pure-MoonBit SHA-256 over strict RFC 3629 UTF-8 returning hex.
pub fn sha256_utf8_hex(text : String) -> String raise CodecError {
  bytes_to_hex(sha256_bytes(utf8_encode_strict(text)))
}
