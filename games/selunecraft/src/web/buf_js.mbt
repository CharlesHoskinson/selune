///|
/// JS-backend native `Float32Array` buffer wrapper (confirmed Task 8.1: MoonBit's
/// JS backend lowers `FixedArray[Float]` to JS `Array`, so `Float32Buf` wraps a
/// genuine JS `Float32Array` for zero-JSON-parse WebGL2 uploads on `mc_mesh_buffer`
/// and `mc_entities`).
#external
pub type Float32Buf

///|
extern "js" fn js_f32_from_fixed(arr : FixedArray[Float]) -> Float32Buf =
  #| (a) => new Float32Array(a)

///|
extern "js" fn js_f32_empty() -> Float32Buf =
  #| () => new Float32Array(0)

///|
extern "js" fn js_f32_len(buf : Float32Buf) -> Int =
  #| (b) => b.length

///|
extern "js" fn js_f32_get(buf : Float32Buf, idx : Int) -> Float =
  #| (b, i) => b[i]

///|
extern "js" fn js_f32_alloc(n : Int) -> Float32Buf =
  #| (n) => new Float32Array(n)

///|
extern "js" fn js_f32_set_double(
  buf : Float32Buf,
  idx : Int,
  val : Double,
) -> Unit =
  #| (b, i, v) => { b[i] = v; }

///|
extern "js" fn js_f32_set_float(
  buf : Float32Buf,
  idx : Int,
  val : Float,
) -> Unit =
  #| (b, i, v) => { b[i] = v; }

///|
let cached_empty_f32 : Float32Buf = js_f32_empty()

///|
pub fn float32_buf_from_fixed(arr : FixedArray[Float]) -> Float32Buf {
  let n = arr.length()
  if n == 0 {
    return cached_empty_f32
  }
  render_alloc_record(1)
  js_f32_from_fixed(arr)
}

///|
pub fn float32_buf_from_floats(arr : Array[Float]) -> Float32Buf {
  let n = arr.length()
  if n == 0 {
    return cached_empty_f32
  }
  render_alloc_record(1)
  let out = js_f32_alloc(n)
  for i in 0..<n {
    js_f32_set_float(out, i, arr[i])
  }
  out
}

///|
pub fn float32_buf_from_doubles(arr : Array[Double]) -> Float32Buf {
  let n = arr.length()
  if n == 0 {
    return cached_empty_f32
  }
  render_alloc_record(1)
  let out = js_f32_alloc(n)
  for i in 0..<n {
    js_f32_set_double(out, i, arr[i])
  }
  out
}

///|
pub fn float32_buf_empty() -> Float32Buf {
  cached_empty_f32
}

///|
pub fn Float32Buf::length(self : Float32Buf) -> Int {
  js_f32_len(self)
}

///|
pub fn Float32Buf::get(self : Float32Buf, idx : Int) -> Float {
  js_f32_get(self, idx)
}

///|
pub fn float32_buf_from_fixed_doubles(arr : FixedArray[Double]) -> Float32Buf {
  let n = arr.length()
  if n == 0 {
    return cached_empty_f32
  }
  render_alloc_record(1)
  let out = js_f32_alloc(n)
  for i in 0..<n {
    js_f32_set_double(out, i, arr[i])
  }
  out
}

///|
pub fn float32_buf_alloc(n : Int) -> Float32Buf {
  if n <= 0 {
    return cached_empty_f32
  }
  render_alloc_record(1)
  js_f32_alloc(n)
}

///|
/// Allocates a module-init static fixed-capacity `Float32Buf` without recording
/// a per-frame render allocation (`SC3-B-009`).
pub fn float32_buf_alloc_static(capacity : Int) -> Float32Buf {
  if capacity <= 0 {
    return cached_empty_f32
  }
  js_f32_alloc(capacity)
}

///|
/// Zero-allocation copy from `Array[Float]` into a preallocated static
/// `Float32Buf`; returns the exact number of floats written.
pub fn float32_buf_copy_floats_into(
  dst : Float32Buf,
  src : Array[Float],
) -> Int {
  let cap = js_f32_len(dst)
  let raw_n = src.length()
  let n = if raw_n < cap { raw_n } else { cap }
  for i in 0..<n {
    js_f32_set_float(dst, i, src[i])
  }
  n
}

///|
/// Zero-allocation copy from `FixedArray[Double]` into a preallocated static
/// `Float32Buf`; returns the exact number of floats written.
pub fn float32_buf_copy_fixed_doubles_into(
  dst : Float32Buf,
  src : FixedArray[Double],
) -> Int {
  let cap = js_f32_len(dst)
  let raw_n = src.length()
  let n = if raw_n < cap { raw_n } else { cap }
  for i in 0..<n {
    js_f32_set_double(dst, i, src[i])
  }
  n
}

///|
/// Zero-allocation copy from `FixedArray[Float]` into a preallocated static
/// `Float32Buf`; returns the exact number of floats written.
pub fn float32_buf_copy_fixed_into(
  dst : Float32Buf,
  src : FixedArray[Float],
) -> Int {
  let cap = js_f32_len(dst)
  let raw_n = src.length()
  let n = if raw_n < cap { raw_n } else { cap }
  for i in 0..<n {
    js_f32_set_float(dst, i, src[i])
  }
  n
}

///|
pub fn float32_buf_set_double(
  buf : Float32Buf,
  idx : Int,
  val : Double,
) -> Unit {
  js_f32_set_double(buf, idx, val)
}

///|
pub fn float32_buf_set_float(
  buf : Float32Buf,
  idx : Int,
  val : Float,
) -> Unit {
  js_f32_set_float(buf, idx, val)
}

///|
pub fn float32_buf_copy_fixed(
  dst : Float32Buf,
  src : FixedArray[Float],
) -> Float32Buf {
  let n = src.length()
  for i in 0..<n {
    js_f32_set_float(dst, i, src[i])
  }
  dst
}

///|
/// Zero-allocation copy from `FixedArray[Float]` into the next slot of a
/// preallocated `Float32Buf` ring (`SC3-B-009`).
pub fn float32_buf_copy_fixed_ring(
  ring : FixedArray[Float32Buf],
  ring_idx : Ref[Int],
  src : FixedArray[Float],
) -> Float32Buf {
  let len = ring.length()
  if len == 0 || src.length() == 0 {
    return cached_empty_f32
  }
  let idx = ring_idx.val % len
  ring_idx.val = (idx + 1) % len
  float32_buf_copy_fixed(ring[idx], src)
}

///|
pub fn float32_buf_copy_fixed_doubles(
  dst : Float32Buf,
  src : FixedArray[Double],
) -> Float32Buf {
  let n = src.length()
  for i in 0..<n {
    js_f32_set_double(dst, i, src[i])
  }
  dst
}

///|
pub fn float32_buf_copy_floats_pooled(
  pool : Map[Int, Float32Buf],
  arr : Array[Float],
) -> Float32Buf {
  let n = arr.length()
  if n == 0 {
    return cached_empty_f32
  }
  let dst = match pool.get(n) {
    Some(b) => b
    None => {
      if pool.length() >= 64 {
        pool.clear()
      }
      render_alloc_record(1)
      let b = js_f32_alloc(n)
      pool[n] = b
      b
    }
  }
  for i in 0..<n {
    js_f32_set_float(dst, i, arr[i])
  }
  dst
}

///|
/// Copies `arr` into a pooled `Float32Buf` keyed by `(tag, len)` so distinct
/// entity/gear IDs with equal instance counts never alias each other's buffers.
/// Records 1 allocation event via `render_alloc_record(1)` ONLY on cache miss.
pub fn float32_buf_copy_floats_keyed_pool(
  pool : Map[(Int, Int), Float32Buf],
  tag : Int,
  arr : Array[Float],
) -> Float32Buf {
  let n = arr.length()
  if n == 0 {
    return cached_empty_f32
  }
  let key = (tag, n)
  let dst = match pool.get(key) {
    Some(b) => b
    None => {
      if pool.length() >= 128 {
        pool.clear()
      }
      render_alloc_record(1)
      let b = js_f32_alloc(n)
      pool[key] = b
      b
    }
  }
  for i in 0..<n {
    js_f32_set_float(dst, i, arr[i])
  }
  dst
}

///|
pub fn float32_buf_copy_fixed_doubles_pooled(
  pool : Map[Int, Float32Buf],
  arr : FixedArray[Double],
) -> Float32Buf {
  let n = arr.length()
  if n == 0 {
    return cached_empty_f32
  }
  let dst = match pool.get(n) {
    Some(b) => b
    None => {
      if pool.length() >= 64 {
        pool.clear()
      }
      render_alloc_record(1)
      let b = js_f32_alloc(n)
      pool[n] = b
      b
    }
  }
  for i in 0..<n {
    js_f32_set_double(dst, i, arr[i])
  }
  dst
}

///|
/// JS-backend native `Uint8Array` buffer wrapper for zero-copy RGBA texture &
/// sprite uploads (`mc_atlas_rgba`, `mc_atlas_tile_rgba`, `mc_atlas_item_rgba`).
#external
pub type Uint8Buf

///|
extern "js" fn js_u8_from_fixed(arr : FixedArray[Byte]) -> Uint8Buf =
  #| (a) => a instanceof Uint8Array ? a : new Uint8Array(a)

///|
extern "js" fn js_u8_empty() -> Uint8Buf =
  #| () => new Uint8Array(0)

///|
extern "js" fn js_u8_len(buf : Uint8Buf) -> Int =
  #| (b) => b.length

///|
extern "js" fn js_u8_get(buf : Uint8Buf, idx : Int) -> Int =
  #| (b, i) => b[i] | 0

///|
pub fn uint8_buf_from_fixed(arr : FixedArray[Byte]) -> Uint8Buf {
  js_u8_from_fixed(arr)
}

///|
pub fn uint8_buf_empty() -> Uint8Buf {
  js_u8_empty()
}

///|
pub fn Uint8Buf::length(self : Uint8Buf) -> Int {
  js_u8_len(self)
}

///|
pub fn Uint8Buf::get(self : Uint8Buf, idx : Int) -> Int {
  js_u8_get(self, idx)
}
