///|
/// Wasm-GC target linear staging slab (`moonc 1.0.0-rc1`).
/// Reserves pages strictly above MoonBit static data segments via inline WAT
/// `(memory.size)` / `(memory.grow)` so the JS host can create typed views
/// directly over `instance.exports.memory.buffer`.

///|
extern "wasm" fn wasm_mem_size_pages() -> Int32 =
  #|(func (result i32) (memory.size))

///|
extern "wasm" fn wasm_mem_grow_pages(delta : Int32) -> Int32 =
  #|(func (param i32) (result i32) (memory.grow (local.get 0)))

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
let slab_base : Ref[Int32] = { val: -1, }

///|
let slab_cap : Ref[Int32] = { val: 0, }

///|
fn raw_slab_reserve(capacity_bytes : Int32) -> Int32 {
  if slab_base.val < 0 {
    let cur_pages = wasm_mem_size_pages()
    let base = if cur_pages > 0 { cur_pages * 65536 } else { 65536 }
    let need_pages = (base + capacity_bytes + 65535) / 65536
    if need_pages > cur_pages {
      let prev = wasm_mem_grow_pages(need_pages - cur_pages)
      if prev < 0 {
        return -1
      }
    }
    slab_base.val = base
    slab_cap.val = wasm_mem_size_pages() * 65536 - base
    base
  } else {
    let base = slab_base.val
    if capacity_bytes > slab_cap.val {
      let cur_pages = wasm_mem_size_pages()
      let need_pages = (base + capacity_bytes + 65535) / 65536
      if need_pages > cur_pages {
        let prev = wasm_mem_grow_pages(need_pages - cur_pages)
        if prev < 0 {
          return -1
        }
      }
      slab_cap.val = wasm_mem_size_pages() * 65536 - base
    }
    base
  }
}

///|
fn raw_slab_base() -> Int32 {
  if slab_base.val < 0 {
    0
  } else {
    slab_base.val
  }
}

///|
fn raw_slab_capacity() -> Int32 {
  slab_cap.val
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
  2
}
