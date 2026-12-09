///|
/// Linear-memory Wasm target staging slab (`--target wasm`).
/// Uses a fixed host-visible region strictly below `heap-start-address` (8 MiB)
/// and strictly above MoonBit static data segments (`[262144, 6553600)` = 6 MiB)
/// so MoonBit's RC heap never aliases the staging slab.

///|
const LINEAR_SLAB_BASE : Int32 = 262144

///|
const LINEAR_SLAB_MAX_BYTES : Int32 = 6291456

///|
extern "wasm" fn wasm_mem_size_pages() -> Int32 =
  #|(func (result i32) (memory.size))

///|
extern "wasm" fn wasm_load_u8(off : Int32) -> Int32 =
  #|(func (param i32) (result i32) (i32.load8_u (local.get 0)))

///|
extern "wasm" fn wasm_store_u32(off : Int32, val : Int32) -> Unit =
  #|(func (param i32) (param i32) (i32.store (local.get 0) (local.get 1)))

///|
extern "wasm" fn wasm_load_u32(off : Int32) -> Int32 =
  #|(func (param i32) (result i32) (i32.load (local.get 0)))

///|
extern "wasm" fn wasm_store_f32(off : Int32, val : Float) -> Unit =
  #|(func (param i32) (param f32) (f32.store (local.get 0) (local.get 1)))

///|
extern "wasm" fn wasm_load_f32(off : Int32) -> Float =
  #|(func (param i32) (result f32) (f32.load (local.get 0)))

///|
let linear_cap : Ref[Int32] = { val: 0, }

///|
fn raw_slab_reserve(capacity_bytes : Int32) -> Int32 {
  if capacity_bytes <= 0 || capacity_bytes > LINEAR_SLAB_MAX_BYTES {
    return -1
  }
  let mem_bytes = wasm_mem_size_pages() * 65536
  if LINEAR_SLAB_BASE + capacity_bytes > mem_bytes {
    return -1
  }
  if capacity_bytes > linear_cap.val {
    linear_cap.val = capacity_bytes
  }
  LINEAR_SLAB_BASE
}

///|
fn raw_slab_base() -> Int32 {
  LINEAR_SLAB_BASE
}

///|
fn raw_slab_capacity() -> Int32 {
  linear_cap.val
}

///|
fn raw_slab_read_u8(abs_off : Int32) -> Int32 {
  wasm_load_u8(abs_off)
}

///|
fn raw_slab_write_u32(abs_off : Int32, val : Int32) -> Unit {
  wasm_store_u32(abs_off, val)
}

///|
fn raw_slab_read_u32(abs_off : Int32) -> Int32 {
  wasm_load_u32(abs_off)
}

///|
fn raw_slab_write_f32(abs_off : Int32, val : Float) -> Unit {
  wasm_store_f32(abs_off, val)
}

///|
fn raw_slab_read_f32(abs_off : Int32) -> Float {
  wasm_load_f32(abs_off)
}

///|
fn raw_slab_target_id() -> Int32 {
  3
}
