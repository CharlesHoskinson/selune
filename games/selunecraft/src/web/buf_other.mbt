///|
/// Non-JS (`wasm`, `wasm-gc`, `native`) `Float32Buf` backed by `FixedArray[Float]`.
pub struct Float32Buf {
  data : FixedArray[Float]
}

///|
pub fn float32_buf_from_fixed(arr : FixedArray[Float]) -> Float32Buf {
  if arr.length() > 0 {
    render_alloc_record(1)
  }
  { data: arr }
}

///|
pub fn float32_buf_from_floats(arr : Array[Float]) -> Float32Buf {
  let n = arr.length()
  if n > 0 {
    render_alloc_record(1)
  }
  let out = FixedArray::make(n, 0.0F)
  for i in 0..<n {
    out[i] = arr[i]
  }
  { data: out }
}

///|
pub fn float32_buf_from_doubles(arr : Array[Double]) -> Float32Buf {
  let n = arr.length()
  if n > 0 {
    render_alloc_record(1)
  }
  let out = FixedArray::make(n, 0.0F)
  for i in 0..<n {
    out[i] = Float::from_double(arr[i])
  }
  { data: out }
}

///|
pub fn float32_buf_empty() -> Float32Buf {
  { data: FixedArray::make(0, 0.0F) }
}

///|
pub fn Float32Buf::length(self : Float32Buf) -> Int {
  self.data.length()
}

///|
pub fn Float32Buf::get(self : Float32Buf, idx : Int) -> Float {
  self.data[idx]
}

///|
pub fn float32_buf_from_fixed_doubles(arr : FixedArray[Double]) -> Float32Buf {
  let n = arr.length()
  if n > 0 {
    render_alloc_record(1)
  }
  let out = FixedArray::make(n, 0.0F)
  for i in 0..<n {
    out[i] = Float::from_double(arr[i])
  }
  { data: out }
}

///|
pub fn float32_buf_alloc(n : Int) -> Float32Buf {
  if n <= 0 {
    return float32_buf_empty()
  }
  render_alloc_record(1)
  { data: FixedArray::make(n, 0.0F) }
}

///|
/// Allocates a module-init static fixed-capacity `Float32Buf` without recording
/// a per-frame render allocation (`SC3-B-009`).
pub fn float32_buf_alloc_static(capacity : Int) -> Float32Buf {
  if capacity <= 0 {
    return float32_buf_empty()
  }
  { data: FixedArray::make(capacity, 0.0F) }
}

///|
/// Zero-allocation copy from `Array[Float]` into a preallocated static
/// `Float32Buf`; returns the exact number of floats written.
pub fn float32_buf_copy_floats_into(
  dst : Float32Buf,
  src : Array[Float],
) -> Int {
  let cap = dst.data.length()
  let raw_n = src.length()
  let n = if raw_n < cap { raw_n } else { cap }
  for i in 0..<n {
    dst.data[i] = src[i]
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
  let cap = dst.data.length()
  let raw_n = src.length()
  let n = if raw_n < cap { raw_n } else { cap }
  for i in 0..<n {
    dst.data[i] = Float::from_double(src[i])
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
  let cap = dst.data.length()
  let raw_n = src.length()
  let n = if raw_n < cap { raw_n } else { cap }
  for i in 0..<n {
    dst.data[i] = src[i]
  }
  n
}

///|
pub fn float32_buf_set_double(
  buf : Float32Buf,
  idx : Int,
  val : Double,
) -> Unit {
  buf.data[idx] = Float::from_double(val)
}

///|
pub fn float32_buf_set_float(
  buf : Float32Buf,
  idx : Int,
  val : Float,
) -> Unit {
  buf.data[idx] = val
}

///|
pub fn float32_buf_copy_fixed(
  dst : Float32Buf,
  src : FixedArray[Float],
) -> Float32Buf {
  let n = src.length()
  for i in 0..<n {
    dst.data[i] = src[i]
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
    return float32_buf_empty()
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
    dst.data[i] = Float::from_double(src[i])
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
    return float32_buf_empty()
  }
  let dst = match pool.get(n) {
    Some(b) => b
    None => {
      if pool.length() >= 64 {
        pool.clear()
      }
      render_alloc_record(1)
      let b : Float32Buf = { data: FixedArray::make(n, 0.0F) }
      pool[n] = b
      b
    }
  }
  for i in 0..<n {
    dst.data[i] = arr[i]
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
    return float32_buf_empty()
  }
  let key = (tag, n)
  let dst = match pool.get(key) {
    Some(b) => b
    None => {
      if pool.length() >= 128 {
        pool.clear()
      }
      render_alloc_record(1)
      let b : Float32Buf = { data: FixedArray::make(n, 0.0F) }
      pool[key] = b
      b
    }
  }
  for i in 0..<n {
    dst.data[i] = arr[i]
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
    return float32_buf_empty()
  }
  let dst = match pool.get(n) {
    Some(b) => b
    None => {
      if pool.length() >= 64 {
        pool.clear()
      }
      render_alloc_record(1)
      let b : Float32Buf = { data: FixedArray::make(n, 0.0F) }
      pool[n] = b
      b
    }
  }
  for i in 0..<n {
    dst.data[i] = Float::from_double(arr[i])
  }
  dst
}

///|
/// Non-JS (`wasm`, `wasm-gc`, `native`) `Uint8Buf` backed by `FixedArray[Byte]`.
pub struct Uint8Buf {
  data : FixedArray[Byte]
}

///|
pub fn uint8_buf_from_fixed(arr : FixedArray[Byte]) -> Uint8Buf {
  { data: arr }
}

///|
pub fn uint8_buf_empty() -> Uint8Buf {
  { data: FixedArray::make(0, b'\x00') }
}

///|
pub fn Uint8Buf::length(self : Uint8Buf) -> Int {
  self.data.length()
}

///|
pub fn Uint8Buf::get(self : Uint8Buf, idx : Int) -> Int {
  self.data[idx].to_int()
}
