///|
/// Portable pure-MoonBit RFC 2104 HMAC-SHA-256 implementation
/// (`ECDSA-011`, `SCR-007`, `SCR-008`).
///
/// Built directly on the register-resident `Sha256Regs` compression engine with
/// zero FFI, zero intermediate `ipad`/`opad` byte-array allocations, and zero
/// intermediate inner-digest byte copies so `native`, `wasm`, `wasm-gc`, and
/// `js` produce bit-for-bit identical MACs at maximum speed.

///|
const HMAC_IPAD_WORD : UInt32 = 0x36363636U

///|
const HMAC_OPAD_WORD : UInt32 = 0x5c5c5c5cU

///|
fn load_key_word(key : Bytes, len : Int32, word_idx : Int32) -> UInt32 {
  let b_off = word_idx << 2
  if b_off + 4 <= len {
    return key.unsafe_read_uint32_be(b_off)
  }
  if b_off >= len {
    return 0U
  }
  let mut w = key.unsafe_get(b_off).to_uint() << 24
  if b_off + 1 < len {
    w = w | (key.unsafe_get(b_off + 1).to_uint() << 16)
  }
  if b_off + 2 < len {
    w = w | (key.unsafe_get(b_off + 2).to_uint() << 8)
  }
  w
}

///|
/// Compute one-shot RFC 2104 HMAC-SHA-256 directly into `st` with zero
/// intermediate byte buffers.
fn hmac_sha256_into_regs(st : Sha256Regs, key : Bytes, message : Bytes) -> Unit {
  let klen = key.length()
  let mut k0 = 0U
  let mut k1 = 0U
  let mut k2 = 0U
  let mut k3 = 0U
  let mut k4 = 0U
  let mut k5 = 0U
  let mut k6 = 0U
  let mut k7 = 0U
  let mut k8 = 0U
  let mut k9 = 0U
  let mut k10 = 0U
  let mut k11 = 0U
  let mut k12 = 0U
  let mut k13 = 0U
  let mut k14 = 0U
  let mut k15 = 0U

  if klen == 32 {
    k0 = key.unsafe_read_uint32_be(0)
    k1 = key.unsafe_read_uint32_be(4)
    k2 = key.unsafe_read_uint32_be(8)
    k3 = key.unsafe_read_uint32_be(12)
    k4 = key.unsafe_read_uint32_be(16)
    k5 = key.unsafe_read_uint32_be(20)
    k6 = key.unsafe_read_uint32_be(24)
    k7 = key.unsafe_read_uint32_be(28)
  } else if klen > 64 {
    st.reset_iv()
    sha256_update_and_pad_bytes(st, key, 0UL)
    k0 = st.h0
    k1 = st.h1
    k2 = st.h2
    k3 = st.h3
    k4 = st.h4
    k5 = st.h5
    k6 = st.h6
    k7 = st.h7
  } else {
    k0 = load_key_word(key, klen, 0)
    k1 = load_key_word(key, klen, 1)
    k2 = load_key_word(key, klen, 2)
    k3 = load_key_word(key, klen, 3)
    k4 = load_key_word(key, klen, 4)
    k5 = load_key_word(key, klen, 5)
    k6 = load_key_word(key, klen, 6)
    k7 = load_key_word(key, klen, 7)
    k8 = load_key_word(key, klen, 8)
    k9 = load_key_word(key, klen, 9)
    k10 = load_key_word(key, klen, 10)
    k11 = load_key_word(key, klen, 11)
    k12 = load_key_word(key, klen, 12)
    k13 = load_key_word(key, klen, 13)
    k14 = load_key_word(key, klen, 14)
    k15 = load_key_word(key, klen, 15)
  }

  // Inner hash: SHA-256((K0 ^ ipad) || message)
  st.reset_iv()
  compress_block(
    st,
    k0 ^ HMAC_IPAD_WORD,
    k1 ^ HMAC_IPAD_WORD,
    k2 ^ HMAC_IPAD_WORD,
    k3 ^ HMAC_IPAD_WORD,
    k4 ^ HMAC_IPAD_WORD,
    k5 ^ HMAC_IPAD_WORD,
    k6 ^ HMAC_IPAD_WORD,
    k7 ^ HMAC_IPAD_WORD,
    k8 ^ HMAC_IPAD_WORD,
    k9 ^ HMAC_IPAD_WORD,
    k10 ^ HMAC_IPAD_WORD,
    k11 ^ HMAC_IPAD_WORD,
    k12 ^ HMAC_IPAD_WORD,
    k13 ^ HMAC_IPAD_WORD,
    k14 ^ HMAC_IPAD_WORD,
    k15 ^ HMAC_IPAD_WORD,
  )
  sha256_update_and_pad_bytes(st, message, 64UL)

  let ih0 = st.h0
  let ih1 = st.h1
  let ih2 = st.h2
  let ih3 = st.h3
  let ih4 = st.h4
  let ih5 = st.h5
  let ih6 = st.h6
  let ih7 = st.h7

  // Outer hash: SHA-256((K0 ^ opad) || inner_digest)
  st.reset_iv()
  compress_block(
    st,
    k0 ^ HMAC_OPAD_WORD,
    k1 ^ HMAC_OPAD_WORD,
    k2 ^ HMAC_OPAD_WORD,
    k3 ^ HMAC_OPAD_WORD,
    k4 ^ HMAC_OPAD_WORD,
    k5 ^ HMAC_OPAD_WORD,
    k6 ^ HMAC_OPAD_WORD,
    k7 ^ HMAC_OPAD_WORD,
    k8 ^ HMAC_OPAD_WORD,
    k9 ^ HMAC_OPAD_WORD,
    k10 ^ HMAC_OPAD_WORD,
    k11 ^ HMAC_OPAD_WORD,
    k12 ^ HMAC_OPAD_WORD,
    k13 ^ HMAC_OPAD_WORD,
    k14 ^ HMAC_OPAD_WORD,
    k15 ^ HMAC_OPAD_WORD,
  )
  // Total outer length = 64 (opad) + 32 (inner digest) = 96 bytes = 768 bits
  compress_block(
    st, ih0, ih1, ih2, ih3, ih4, ih5, ih6, ih7, 0x80000000U, 0U, 0U, 0U, 0U, 0U,
    0U, 768U,
  )
}

///|
/// Streaming RFC 2104 HMAC-SHA-256 state.
/// `finalize()` operates on a snapshot of the internal hashers so callers may
/// read intermediate MACs without mutating the running state.
pub struct HmacSha256 {
  priv inner : Sha256Hasher
  priv outer_state : Sha256Regs
}

///|
pub fn HmacSha256::new(key : Bytes) -> HmacSha256 {
  let klen = key.length()
  let mut k0 = 0U
  let mut k1 = 0U
  let mut k2 = 0U
  let mut k3 = 0U
  let mut k4 = 0U
  let mut k5 = 0U
  let mut k6 = 0U
  let mut k7 = 0U
  let mut k8 = 0U
  let mut k9 = 0U
  let mut k10 = 0U
  let mut k11 = 0U
  let mut k12 = 0U
  let mut k13 = 0U
  let mut k14 = 0U
  let mut k15 = 0U

  if klen == 32 {
    k0 = key.unsafe_read_uint32_be(0)
    k1 = key.unsafe_read_uint32_be(4)
    k2 = key.unsafe_read_uint32_be(8)
    k3 = key.unsafe_read_uint32_be(12)
    k4 = key.unsafe_read_uint32_be(16)
    k5 = key.unsafe_read_uint32_be(20)
    k6 = key.unsafe_read_uint32_be(24)
    k7 = key.unsafe_read_uint32_be(28)
  } else if klen > 64 {
    let tmp = Sha256Regs::new()
    sha256_update_and_pad_bytes(tmp, key, 0UL)
    k0 = tmp.h0
    k1 = tmp.h1
    k2 = tmp.h2
    k3 = tmp.h3
    k4 = tmp.h4
    k5 = tmp.h5
    k6 = tmp.h6
    k7 = tmp.h7
  } else {
    k0 = load_key_word(key, klen, 0)
    k1 = load_key_word(key, klen, 1)
    k2 = load_key_word(key, klen, 2)
    k3 = load_key_word(key, klen, 3)
    k4 = load_key_word(key, klen, 4)
    k5 = load_key_word(key, klen, 5)
    k6 = load_key_word(key, klen, 6)
    k7 = load_key_word(key, klen, 7)
    k8 = load_key_word(key, klen, 8)
    k9 = load_key_word(key, klen, 9)
    k10 = load_key_word(key, klen, 10)
    k11 = load_key_word(key, klen, 11)
    k12 = load_key_word(key, klen, 12)
    k13 = load_key_word(key, klen, 13)
    k14 = load_key_word(key, klen, 14)
    k15 = load_key_word(key, klen, 15)
  }

  let inner = Sha256Hasher::from_precompressed_block(
    k0 ^ HMAC_IPAD_WORD,
    k1 ^ HMAC_IPAD_WORD,
    k2 ^ HMAC_IPAD_WORD,
    k3 ^ HMAC_IPAD_WORD,
    k4 ^ HMAC_IPAD_WORD,
    k5 ^ HMAC_IPAD_WORD,
    k6 ^ HMAC_IPAD_WORD,
    k7 ^ HMAC_IPAD_WORD,
    k8 ^ HMAC_IPAD_WORD,
    k9 ^ HMAC_IPAD_WORD,
    k10 ^ HMAC_IPAD_WORD,
    k11 ^ HMAC_IPAD_WORD,
    k12 ^ HMAC_IPAD_WORD,
    k13 ^ HMAC_IPAD_WORD,
    k14 ^ HMAC_IPAD_WORD,
    k15 ^ HMAC_IPAD_WORD,
  )
  let outer_state = Sha256Regs::new()
  compress_block(
    outer_state,
    k0 ^ HMAC_OPAD_WORD,
    k1 ^ HMAC_OPAD_WORD,
    k2 ^ HMAC_OPAD_WORD,
    k3 ^ HMAC_OPAD_WORD,
    k4 ^ HMAC_OPAD_WORD,
    k5 ^ HMAC_OPAD_WORD,
    k6 ^ HMAC_OPAD_WORD,
    k7 ^ HMAC_OPAD_WORD,
    k8 ^ HMAC_OPAD_WORD,
    k9 ^ HMAC_OPAD_WORD,
    k10 ^ HMAC_OPAD_WORD,
    k11 ^ HMAC_OPAD_WORD,
    k12 ^ HMAC_OPAD_WORD,
    k13 ^ HMAC_OPAD_WORD,
    k14 ^ HMAC_OPAD_WORD,
    k15 ^ HMAC_OPAD_WORD,
  )
  { inner, outer_state, }
}

///|
pub fn HmacSha256::clone(self : HmacSha256) -> HmacSha256 {
  { inner: self.inner.clone(), outer_state: self.outer_state.clone(), }
}

///|
pub fn HmacSha256::update_byte(self : HmacSha256, b : Byte) -> Unit {
  self.inner.update_byte(b)
}

///|
pub fn HmacSha256::update_slice(
  self : HmacSha256,
  data : Bytes,
  start : Int32,
  len : Int32,
) -> Unit {
  self.inner.update_slice(data, start, len)
}

///|
pub fn HmacSha256::update(self : HmacSha256, data : Bytes) -> Unit {
  self.inner.update(data)
}

///|
fn HmacSha256::finalize_into_regs(self : HmacSha256, out : Sha256Regs) -> Unit {
  self.inner.finalize_into_regs(out)
  let ih0 = out.h0
  let ih1 = out.h1
  let ih2 = out.h2
  let ih3 = out.h3
  let ih4 = out.h4
  let ih5 = out.h5
  let ih6 = out.h6
  let ih7 = out.h7
  out.copy_from(self.outer_state)
  compress_block(
    out, ih0, ih1, ih2, ih3, ih4, ih5, ih6, ih7, 0x80000000U, 0U, 0U, 0U, 0U, 0U,
    0U, 768U,
  )
}

///|
pub fn HmacSha256::finalize(self : HmacSha256) -> @ct.Digest32 {
  let out = Sha256Regs::new()
  self.finalize_into_regs(out)
  out.to_digest()
}

///|
pub fn HmacSha256::finalize_bytes(self : HmacSha256) -> Bytes {
  let out = Sha256Regs::new()
  self.finalize_into_regs(out)
  out.to_bytes()
}

///|
pub fn HmacSha256::finalize_hex(self : HmacSha256) -> String {
  bytes_to_hex(self.finalize_bytes())
}

///|
/// One-shot RFC 2104 HMAC-SHA-256 returning `@ct.Digest32`.
pub fn hmac_sha256_digest(key : Bytes, message : Bytes) -> @ct.Digest32 {
  let st = Sha256Regs::new()
  hmac_sha256_into_regs(st, key, message)
  st.to_digest()
}

///|
/// One-shot RFC 2104 HMAC-SHA-256 returning raw 32 `Bytes`.
pub fn hmac_sha256_bytes(key : Bytes, message : Bytes) -> Bytes {
  let st = Sha256Regs::new()
  hmac_sha256_into_regs(st, key, message)
  st.to_bytes()
}

///|
/// One-shot RFC 2104 HMAC-SHA-256 returning lowercase 64-char hex.
pub fn hmac_sha256_hex(key : Bytes, message : Bytes) -> String {
  bytes_to_hex(hmac_sha256_bytes(key, message))
}
