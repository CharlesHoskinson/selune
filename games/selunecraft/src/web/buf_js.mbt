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
pub fn float32_buf_from_fixed(arr : FixedArray[Float]) -> Float32Buf {
  js_f32_from_fixed(arr)
}

///|
pub fn float32_buf_from_doubles(arr : Array[Double]) -> Float32Buf {
  let n = arr.length()
  let out = FixedArray::make(n, 0.0F)
  for i in 0..<n {
    out[i] = Float::from_double(arr[i])
  }
  js_f32_from_fixed(out)
}

///|
pub fn float32_buf_empty() -> Float32Buf {
  js_f32_empty()
}

///|
pub fn Float32Buf::length(self : Float32Buf) -> Int {
  js_f32_len(self)
}

///|
pub fn Float32Buf::get(self : Float32Buf, idx : Int) -> Float {
  js_f32_get(self, idx)
}
