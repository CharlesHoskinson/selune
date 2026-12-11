///|
/// Wasm-GC target linear staging arena primitives (`moonc 1.0.0-rc1`).
/// Reserves pages strictly above MoonBit's initial static linear memory so static
/// data segments are never aliased; reuses the reserved slab across re-inits.

///|
extern "wasm" fn wasm_mem_size_pages() -> Int =
  #|(func (result i32) (memory.size))

///|
extern "wasm" fn wasm_mem_grow_pages(delta : Int) -> Int =
  #|(func (param i32) (result i32) (memory.grow (local.get 0)))

///|
extern "wasm" fn wasm_store_u8(off : Int, val : Int) -> Unit =
  #|(func (param i32) (param i32) (i32.store8 (local.get 0) (local.get 1)))

///|
extern "wasm" fn wasm_load_u8(off : Int) -> Int =
  #|(func (param i32) (result i32) (i32.load8_u (local.get 0)))

///|
extern "wasm" fn wasm_store_u32(off : Int, val : Int) -> Unit =
  #|(func (param i32) (param i32) (i32.store (local.get 0) (local.get 1)))

///|
extern "wasm" fn wasm_load_u32(off : Int) -> Int =
  #|(func (param i32) (result i32) (i32.load (local.get 0)))

///|
extern "wasm" fn wasm_store_f32(off : Int, val : Float) -> Unit =
  #|(func (param i32) (param f32) (f32.store (local.get 0) (local.get 1)))

///|
extern "wasm" fn wasm_load_f32(off : Int) -> Float =
  #|(func (param i32) (result f32) (f32.load (local.get 0)))

///|
let wasm_arena_base : Ref[Int] = { val: -1 }

///|
let wasm_arena_cap : Ref[Int] = { val: 0 }

///|
fn raw_arena_reserve(capacity_bytes : Int) -> Int {
  if wasm_arena_base.val < 0 {
    let cur_pages = wasm_mem_size_pages()
    let base = if cur_pages > 0 { cur_pages * 65536 } else { 65536 }
    let need_pages = (base + capacity_bytes + 65535) / 65536
    if need_pages > cur_pages {
      let prev = wasm_mem_grow_pages(need_pages - cur_pages)
      if prev < 0 {
        return -1
      }
    }
    wasm_arena_base.val = base
    wasm_arena_cap.val = (wasm_mem_size_pages() * 65536) - base
    base
  } else {
    let base = wasm_arena_base.val
    if capacity_bytes > wasm_arena_cap.val {
      let cur_pages = wasm_mem_size_pages()
      let need_pages = (base + capacity_bytes + 65535) / 65536
      if need_pages > cur_pages {
        let prev = wasm_mem_grow_pages(need_pages - cur_pages)
        if prev < 0 {
          return -1
        }
      }
      wasm_arena_cap.val = (wasm_mem_size_pages() * 65536) - base
    }
    base
  }
}

///|
fn raw_arena_write_u8(abs_off : Int, val : Int) -> Unit {
  wasm_store_u8(abs_off, val)
}

///|
fn raw_arena_read_u8(abs_off : Int) -> Int {
  wasm_load_u8(abs_off)
}

///|
fn raw_arena_write_u32(abs_off : Int, val : Int) -> Unit {
  wasm_store_u32(abs_off, val)
}

///|
fn raw_arena_read_u32(abs_off : Int) -> Int {
  wasm_load_u32(abs_off)
}

///|
fn raw_arena_write_f32(abs_off : Int, val : Float) -> Unit {
  wasm_store_f32(abs_off, val)
}

///|
fn raw_arena_read_f32(abs_off : Int) -> Float {
  wasm_load_f32(abs_off)
}

///|
fn raw_arena_dispose() -> Unit {
  ()
}
