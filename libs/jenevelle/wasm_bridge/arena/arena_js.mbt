///|
/// JS target zero-copy staging arena backed by a single preallocated `ArrayBuffer`
/// with cached `{ u8, u32, f32 }` typed-array views (zero per-frame allocations).

///|
#external
priv type JsStagingSlab

///|
extern "js" fn js_slab_ensure(bytes : Int) -> JsStagingSlab =
  #| (n) => {
  #|   const cur = globalThis.__selune_v3_js_arena;
  #|   if (cur && cur.ab.byteLength >= n) return cur;
  #|   const ab = new ArrayBuffer(n);
  #|   const slab = { ab, u8: new Uint8Array(ab), u32: new Uint32Array(ab), f32: new Float32Array(ab) };
  #|   globalThis.__selune_v3_js_arena = slab;
  #|   return slab;
  #| }

///|
extern "js" fn js_slab_write_u8(s : JsStagingSlab, off : Int, v : Int) -> Unit =
  #| (s, o, v) => { s.u8[o] = v & 0xff; }

///|
extern "js" fn js_slab_read_u8(s : JsStagingSlab, off : Int) -> Int =
  #| (s, o) => s.u8[o] | 0

///|
extern "js" fn js_slab_write_u32(s : JsStagingSlab, off : Int, v : Int) -> Unit =
  #| (s, o, v) => { s.u32[o >>> 2] = v >>> 0; }

///|
extern "js" fn js_slab_read_u32(s : JsStagingSlab, off : Int) -> Int =
  #| (s, o) => s.u32[o >>> 2] | 0

///|
extern "js" fn js_slab_write_f32(s : JsStagingSlab, off : Int, v : Float) -> Unit =
  #| (s, o, v) => { s.f32[o >>> 2] = v; }

///|
extern "js" fn js_slab_read_f32(s : JsStagingSlab, off : Int) -> Float =
  #| (s, o) => s.f32[o >>> 2]

///|
let js_slab_ref : Ref[JsStagingSlab] = { val: js_slab_ensure(65536) }

///|
fn raw_arena_reserve(capacity_bytes : Int) -> Int {
  js_slab_ref.val = js_slab_ensure(capacity_bytes)
  0
}

///|
fn raw_arena_write_u8(abs_off : Int, val : Int) -> Unit {
  js_slab_write_u8(js_slab_ref.val, abs_off, val)
}

///|
fn raw_arena_read_u8(abs_off : Int) -> Int {
  js_slab_read_u8(js_slab_ref.val, abs_off)
}

///|
fn raw_arena_write_u32(abs_off : Int, val : Int) -> Unit {
  js_slab_write_u32(js_slab_ref.val, abs_off, val)
}

///|
fn raw_arena_read_u32(abs_off : Int) -> Int {
  js_slab_read_u32(js_slab_ref.val, abs_off)
}

///|
fn raw_arena_write_f32(abs_off : Int, val : Float) -> Unit {
  js_slab_write_f32(js_slab_ref.val, abs_off, val)
}

///|
fn raw_arena_read_f32(abs_off : Int) -> Float {
  js_slab_read_f32(js_slab_ref.val, abs_off)
}

///|
fn raw_arena_dispose() -> Unit {
  ()
}
