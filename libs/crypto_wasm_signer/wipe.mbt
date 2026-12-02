///|
/// Mutable secret scratch zeroization and non-short-circuiting slice checks
/// for `libs/crypto_wasm_signer/` (`["wasm", "native"]` only).

///|
pub fn wipe_bytes(buf : FixedArray[Byte]) -> Unit {
  for i = 0; i < buf.length(); i = i + 1 {
    buf[i] = b'\x00'
  }
}

///|
pub fn wipe_bytes_range(buf : FixedArray[Byte], off : Int, len : Int) -> Unit {
  for i = 0; i < len; i = i + 1 {
    buf[off + i] = b'\x00'
  }
}

///|
pub fn wipe_u32s(buf : FixedArray[UInt]) -> Unit {
  for i = 0; i < buf.length(); i = i + 1 {
    buf[i] = 0U
  }
}

///|
pub fn wipe_u64s(buf : FixedArray[UInt64]) -> Unit {
  for i = 0; i < buf.length(); i = i + 1 {
    buf[i] = 0UL
  }
}

///|
/// Fixed-length bitwise OR reduction over `buf[off..off+len)`.
/// Returns `0` iff every byte in the range is `0x00`.
pub fn ct_or_reduce_slice(buf : FixedArray[Byte], off : Int, len : Int) -> Int {
  let mut acc = 0
  for i = 0; i < len; i = i + 1 {
    acc = acc | buf[off + i].to_int()
  }
  acc
}

///|
pub fn ct_is_all_zero_slice(
  buf : FixedArray[Byte],
  off : Int,
  len : Int,
) -> Bool {
  ct_or_reduce_slice(buf, off, len) == 0
}

///|
pub fn ct_eq_fixed_slices(
  a : FixedArray[Byte],
  a_off : Int,
  b : FixedArray[Byte],
  b_off : Int,
  len : Int,
) -> Bool {
  let mut diff = 0
  for i = 0; i < len; i = i + 1 {
    diff = diff | (a[a_off + i].to_int() ^ b[b_off + i].to_int())
  }
  diff == 0
}

///|
pub fn ct_eq_fixed_and_bytes(
  a : FixedArray[Byte],
  a_off : Int,
  b : Bytes,
  len : Int,
) -> Bool {
  if b.length() != len {
    return false
  }
  let mut diff = 0
  for i = 0; i < len; i = i + 1 {
    diff = diff | (a[a_off + i].to_int() ^ b[i].to_int())
  }
  diff == 0
}

///|
fn read_u64_be_fixed(src : FixedArray[Byte], off : Int) -> UInt64 {
  (src[off].to_uint64() << 56) |
  (src[off + 1].to_uint64() << 48) |
  (src[off + 2].to_uint64() << 40) |
  (src[off + 3].to_uint64() << 32) |
  (src[off + 4].to_uint64() << 24) |
  (src[off + 5].to_uint64() << 16) |
  (src[off + 6].to_uint64() << 8) |
  src[off + 7].to_uint64()
}

///|
fn write_u64_be_fixed(dst : FixedArray[Byte], off : Int, v : UInt64) -> Unit {
  dst[off] = ((v >> 56) & 0xFFUL).to_byte()
  dst[off + 1] = ((v >> 48) & 0xFFUL).to_byte()
  dst[off + 2] = ((v >> 40) & 0xFFUL).to_byte()
  dst[off + 3] = ((v >> 32) & 0xFFUL).to_byte()
  dst[off + 4] = ((v >> 24) & 0xFFUL).to_byte()
  dst[off + 5] = ((v >> 16) & 0xFFUL).to_byte()
  dst[off + 6] = ((v >> 8) & 0xFFUL).to_byte()
  dst[off + 7] = (v & 0xFFUL).to_byte()
}

///|
fn u256_from_be_fixed(src : FixedArray[Byte], off : Int) -> @core.U256 {
  @core.U256::from_limbs(
    read_u64_be_fixed(src, off + 24),
    read_u64_be_fixed(src, off + 16),
    read_u64_be_fixed(src, off + 8),
    read_u64_be_fixed(src, off),
  )
}

///|
fn u256_to_be_fixed(u : @core.U256, dst : FixedArray[Byte], off : Int) -> Unit {
  write_u64_be_fixed(dst, off, u.l3)
  write_u64_be_fixed(dst, off + 8, u.l2)
  write_u64_be_fixed(dst, off + 16, u.l1)
  write_u64_be_fixed(dst, off + 24, u.l0)
}

///|
fn ct_sub_if_ge_u256(a : @core.U256, modulus : @core.U256) -> @core.U256 {
  let diff = a.sbb(modulus, 0UL)
  let borrow_is_zero = @core.ct_is_zero_u64(diff.borrow)
  @core.ct_select_u256(borrow_is_zero, diff.value, a)
}

///|
fn copy_fixed_slice(
  dst : FixedArray[Byte],
  dst_off : Int,
  src : FixedArray[Byte],
  src_off : Int,
  len : Int,
) -> Unit {
  for i = 0; i < len; i = i + 1 {
    dst[dst_off + i] = src[src_off + i]
  }
}
