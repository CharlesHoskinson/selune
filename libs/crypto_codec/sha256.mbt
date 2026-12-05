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
/// Overflow-free signed 32-bit full-block guard: returns `true` iff
/// `0 <= pos <= end` and at least 64 bytes remain in `[pos, end)`.
/// Using `end - pos >= 64` avoids signed 32-bit wrap-around near `Int::max_value`.
fn has_full_sha256_block(pos : Int32, end : Int32) -> Bool {
  pos >= 0 && pos <= end && end - pos >= 64
}

///|
fn read_fixed_be32(buf : FixedArray[Byte], off : Int32) -> UInt32 {
  (buf[off].to_uint() << 24) |
  (buf[off + 1].to_uint() << 16) |
  (buf[off + 2].to_uint() << 8) |
  buf[off + 3].to_uint()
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

  if has_full_sha256_block(pos, end) {
    let nblocks = (end - pos) >> 6
    compress_bytes_blocks(self.st, data, pos, nblocks)
    pos = pos + (nblocks << 6)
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
