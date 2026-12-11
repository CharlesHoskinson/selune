///|
/// Native/wasm fallback staging arena backed by a preallocated `FixedArray[Byte]`
/// with IEEE-754 little-endian `u32`/`f32` load/store for deterministic mock testing.

///|
let native_slab_ref : Ref[FixedArray[Byte]] = {
  val: FixedArray::make(65536, b'\x00'),
}

///|
fn raw_arena_reserve(capacity_bytes : Int) -> Int {
  if native_slab_ref.val.length() < capacity_bytes {
    native_slab_ref.val = FixedArray::make(capacity_bytes, b'\x00')
  }
  0
}

///|
fn raw_arena_write_u8(abs_off : Int, val : Int) -> Unit {
  native_slab_ref.val[abs_off] = (val & 0xFF).to_byte()
}

///|
fn raw_arena_read_u8(abs_off : Int) -> Int {
  native_slab_ref.val[abs_off].to_int() & 0xFF
}

///|
fn raw_arena_write_u32(abs_off : Int, val : Int) -> Unit {
  let b = native_slab_ref.val
  b[abs_off] = (val & 0xFF).to_byte()
  b[abs_off + 1] = ((val >> 8) & 0xFF).to_byte()
  b[abs_off + 2] = ((val >> 16) & 0xFF).to_byte()
  b[abs_off + 3] = ((val >> 24) & 0xFF).to_byte()
}

///|
fn raw_arena_read_u32(abs_off : Int) -> Int {
  let b = native_slab_ref.val
  (b[abs_off].to_int() & 0xFF) |
  ((b[abs_off + 1].to_int() & 0xFF) << 8) |
  ((b[abs_off + 2].to_int() & 0xFF) << 16) |
  ((b[abs_off + 3].to_int() & 0xFF) << 24)
}

///|
fn raw_arena_write_f32(abs_off : Int, val : Float) -> Unit {
  raw_arena_write_u32(abs_off, val.reinterpret_as_int())
}

///|
fn raw_arena_read_f32(abs_off : Int) -> Float {
  Float::reinterpret_from_int(raw_arena_read_u32(abs_off))
}

///|
fn raw_arena_dispose() -> Unit {
  ()
}
