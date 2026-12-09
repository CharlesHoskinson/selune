///|
/// JS target staging slab backed by a single preallocated `ArrayBuffer`
/// with cached `{ ab, u8, u32, f32 }` views (zero per-frame allocations).

///|
#external
priv type JsBenchSlab

///|
extern "js" fn js_bench_slab_ensure(bytes : Int32) -> JsBenchSlab =
  #| (n) => {
  #|   const cur = globalThis.__jenevelle_v4_bench_slab;
  #|   if (cur && cur.ab.byteLength >= n) return cur;
  #|   const ab = new ArrayBuffer(n);
  #|   const slab = { ab, u8: new Uint8Array(ab), u32: new Uint32Array(ab), f32: new Float32Array(ab) };
  #|   globalThis.__jenevelle_v4_bench_slab = slab;
  #|   return slab;
  #| }

///|
extern "js" fn js_bench_slab_cap(s : JsBenchSlab) -> Int32 =
  #| (s) => s.ab.byteLength | 0

///|
extern "js" fn js_bench_slab_read_u8(s : JsBenchSlab, off : Int32) -> Int32 =
  #| (s, o) => s.u8[o] | 0

///|
extern "js" fn js_bench_slab_write_u32(
  s : JsBenchSlab,
  off : Int32,
  v : Int32,
) -> Unit =
  #| (s, o, v) => { s.u32[o >>> 2] = v >>> 0; }

///|
extern "js" fn js_bench_slab_read_u32(s : JsBenchSlab, off : Int32) -> Int32 =
  #| (s, o) => s.u32[o >>> 2] | 0

///|
extern "js" fn js_bench_slab_write_f32(
  s : JsBenchSlab,
  off : Int32,
  v : Float,
) -> Unit =
  #| (s, o, v) => { s.f32[o >>> 2] = v; }

///|
extern "js" fn js_bench_slab_read_f32(s : JsBenchSlab, off : Int32) -> Float =
  #| (s, o) => s.f32[o >>> 2]

///|
let js_slab_ref : Ref[JsBenchSlab] = { val: js_bench_slab_ensure(65536), }

///|
fn raw_slab_reserve(capacity_bytes : Int32) -> Int32 {
  js_slab_ref.val = js_bench_slab_ensure(capacity_bytes)
  0
}

///|
fn raw_slab_base() -> Int32 {
  0
}

///|
fn raw_slab_capacity() -> Int32 {
  js_bench_slab_cap(js_slab_ref.val)
}

///|
fn raw_slab_read_u8(abs_off : Int32) -> Int32 {
  js_bench_slab_read_u8(js_slab_ref.val, abs_off)
}

///|
fn raw_slab_write_u32(abs_off : Int32, val : Int32) -> Unit {
  js_bench_slab_write_u32(js_slab_ref.val, abs_off, val)
}

///|
fn raw_slab_read_u32(abs_off : Int32) -> Int32 {
  js_bench_slab_read_u32(js_slab_ref.val, abs_off)
}

///|
fn raw_slab_write_f32(abs_off : Int32, val : Float) -> Unit {
  js_bench_slab_write_f32(js_slab_ref.val, abs_off, val)
}

///|
fn raw_slab_read_f32(abs_off : Int32) -> Float {
  js_bench_slab_read_f32(js_slab_ref.val, abs_off)
}

///|
fn raw_slab_target_id() -> Int32 {
  1
}
