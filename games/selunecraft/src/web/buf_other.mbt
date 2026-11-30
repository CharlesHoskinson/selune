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
pub fn float32_buf_from_floats(arr : Array[Float]) -> Float32Buf {
  let n = arr.length()
  let out = FixedArray::make(n, 0.0F)
  for i in 0..<n {
    out[i] = arr[i]
  }
  { data: out }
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

///|
pub fn float32_buf_from_fixed_doubles(arr : FixedArray[Double]) -> Float32Buf {
  let n = arr.length()
  let out = FixedArray::make(n, 0.0F)
  for i in 0..<n {
    out[i] = Float::from_double(arr[i])
  }
  { data: out }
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
