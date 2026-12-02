///|
/// Native target hardware-accelerated FIPS 180-4 SHA-256 backend (`ARMv8 sha2` /
/// `x86_64 SHA-NI` with automatic portable C11 fallback). Produces bit-for-bit
/// identical digests to `sha256_portable.mbt` across all 4 MoonBit targets.

///|
#borrow(data, out32)
extern "c" fn ffi_codec_sha256_bytes(
  data : Bytes,
  len : Int,
  out32 : FixedArray[Byte],
) -> Unit = "sf_codec_sha256_bytes"

///|
#borrow(state8, data)
extern "c" fn ffi_codec_sha256_update_and_pad(
  state8 : FixedArray[UInt32],
  data : Bytes,
  len : Int,
  prefix_bytes : UInt64,
) -> Unit = "sf_codec_sha256_update_and_pad"

///|
#borrow(state8, src)
extern "c" fn ffi_codec_sha256_compress_blocks_slice(
  state8 : FixedArray[UInt32],
  src : Bytes,
  offset : Int,
  nblocks : Int,
) -> Unit = "sf_codec_sha256_compress_blocks_slice"

///|
#borrow(state8, buf)
extern "c" fn ffi_codec_sha256_compress_fixed_block(
  state8 : FixedArray[UInt32],
  buf : FixedArray[Byte],
  offset : Int,
  nblocks : Int,
) -> Unit = "sf_codec_sha256_compress_blocks_slice"

///|
#borrow(state8)
extern "c" fn ffi_codec_sha256_compress_words(
  state8 : FixedArray[UInt32],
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
) -> Unit = "sf_codec_sha256_compress_words"

///|
fn regs_to_state8(st : Sha256Regs) -> FixedArray[UInt32] {
  [st.h0, st.h1, st.h2, st.h3, st.h4, st.h5, st.h6, st.h7]
}

///|
fn state8_to_regs(st : Sha256Regs, s : FixedArray[UInt32]) -> Unit {
  st.h0 = s[0]
  st.h1 = s[1]
  st.h2 = s[2]
  st.h3 = s[3]
  st.h4 = s[4]
  st.h5 = s[5]
  st.h6 = s[6]
  st.h7 = s[7]
}

///|
fn compress_block(
  st : Sha256Regs,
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
) -> Unit {
  let s = regs_to_state8(st)
  ffi_codec_sha256_compress_words(
    s, w0, w1, w2, w3, w4, w5, w6, w7, w8, w9, w10, w11, w12, w13, w14, w15,
  )
  state8_to_regs(st, s)
}

///|
fn compress_bytes_block(st : Sha256Regs, src : Bytes, offset : Int32) -> Unit {
  if !has_full_sha256_block(offset, src.length()) {
    abort("compress_bytes_block: block bounds out of range")
  }
  let s = regs_to_state8(st)
  ffi_codec_sha256_compress_blocks_slice(s, src, offset, 1)
  state8_to_regs(st, s)
}

///|
fn compress_bytes_blocks(
  st : Sha256Regs,
  src : Bytes,
  offset : Int32,
  nblocks : Int32,
) -> Unit {
  if nblocks <= 0 {
    return
  }
  if nblocks == 1 {
    compress_bytes_block(st, src, offset)
    return
  }
  if offset < 0 || offset > src.length() || (src.length() - offset) >> 6 < nblocks {
    abort("compress_bytes_blocks: block bounds out of range")
  }
  let s = regs_to_state8(st)
  ffi_codec_sha256_compress_blocks_slice(s, src, offset, nblocks)
  state8_to_regs(st, s)
}

///|
fn compress_fixed_block(st : Sha256Regs, buf : FixedArray[Byte]) -> Unit {
  if buf.length() < 64 {
    abort("compress_fixed_block: buffer shorter than 64 bytes")
  }
  let s = regs_to_state8(st)
  ffi_codec_sha256_compress_fixed_block(s, buf, 0, 1)
  state8_to_regs(st, s)
}

///|
fn sha256_update_and_pad_bytes(
  st : Sha256Regs,
  data : Bytes,
  prefix_bytes : UInt64,
) -> Unit {
  let s = regs_to_state8(st)
  ffi_codec_sha256_update_and_pad(s, data, data.length(), prefix_bytes)
  state8_to_regs(st, s)
}

///|
/// One-shot hardware-accelerated SHA-256 returning raw 32 `Bytes`.
pub fn sha256_bytes(data : Bytes) -> Bytes {
  let len = data.length()
  let out = FixedArray::make(32, b'\x00')
  ffi_codec_sha256_bytes(data, len, out)
  out.unsafe_reinterpret_as_bytes()
}

///|
/// One-shot hardware-accelerated SHA-256 returning `@ct.Digest32`.
pub fn sha256_digest(data : Bytes) -> @ct.Digest32 {
  let len = data.length()
  let out = FixedArray::make(32, b'\x00')
  ffi_codec_sha256_bytes(data, len, out)
  @ct.Digest32::from_fixed(out).unwrap()
}
