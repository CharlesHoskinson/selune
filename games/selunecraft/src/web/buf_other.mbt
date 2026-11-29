///|
/// Non-JS (`wasm`, `wasm-gc`, `native`) `Float32Buf` backed by `FixedArray[Float]`.
pub struct Float32Buf {
  data : FixedArray[Float]
}

///|
pub fn float32_buf_from_fixed(arr : FixedArray[Float]) -> Float32Buf {
  { data: arr }
}

///|
pub fn float32_buf_from_doubles(arr : Array[Double]) -> Float32Buf {
  let n = arr.length()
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
