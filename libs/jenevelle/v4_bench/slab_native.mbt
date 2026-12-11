///|
/// Native target staging slab backed by a single flat `FixedArray[Byte]`
/// with little-endian u32/f32 encoding for cross-target parity verification.

///|
let native_slab : Ref[FixedArray[Byte]] = { val: FixedArray::make(0, b'\x00'), }

///|
fn raw_slab_reserve(capacity_bytes : Int32) -> Int32 {
  if capacity_bytes <= 0 {
    return -1
  }
  if native_slab.val.length() < capacity_bytes {
    native_slab.val = FixedArray::make(capacity_bytes, b'\x00')
  }
  0
}

///|
fn raw_slab_base() -> Int32 {
  0
}

///|
fn raw_slab_capacity() -> Int32 {
  native_slab.val.length()
}

///|
fn raw_slab_read_u8(abs_off : Int32) -> Int32 {
  native_slab.val[abs_off].to_int() & 0xFF
}

///|
fn raw_slab_write_u32(abs_off : Int32, val : Int32) -> Unit {
  let u = val.reinterpret_as_uint()
  let buf = native_slab.val
  buf[abs_off] = (u & 0xFFU).reinterpret_as_int().to_byte()
  buf[abs_off + 1] = ((u >> 8) & 0xFFU).reinterpret_as_int().to_byte()
  buf[abs_off + 2] = ((u >> 16) & 0xFFU).reinterpret_as_int().to_byte()
  buf[abs_off + 3] = ((u >> 24) & 0xFFU).reinterpret_as_int().to_byte()
}

///|
fn raw_slab_read_u32(abs_off : Int32) -> Int32 {
  let buf = native_slab.val
  let b0 = buf[abs_off].to_int() & 0xFF
  let b1 = buf[abs_off + 1].to_int() & 0xFF
  let b2 = buf[abs_off + 2].to_int() & 0xFF
  let b3 = buf[abs_off + 3].to_int() & 0xFF
  b0 | (b1 << 8) | (b2 << 16) | (b3 << 24)
}

///|
fn raw_slab_write_f32(abs_off : Int32, val : Float) -> Unit {
  raw_slab_write_u32(abs_off, val.reinterpret_as_int())
}

///|
fn raw_slab_read_f32(abs_off : Int32) -> Float {
  Float::reinterpret_from_int(raw_slab_read_u32(abs_off))
}

///|
fn raw_slab_target_id() -> Int32 {
  0
}
