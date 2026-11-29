///| Native C-FFI I/O helpers for `hoskinson/agentic_sarif/cmd`.

///|
#borrow(path_buf)
extern "c" fn ffi_sarif_mkdir_p(path_buf : Bytes, path_len : Int) -> Int = "sarif_io_mkdir_p"

///|
extern "c" fn ffi_sarif_stdin_is_tty() -> Int = "sarif_io_stdin_is_tty"

///|
#borrow(out_buf)
extern "c" fn ffi_sarif_read_stdin_chunk(
  out_buf : FixedArray[Byte],
  out_cap : Int,
) -> Int = "sarif_io_read_stdin_chunk"

///|
#borrow(buf)
extern "c" fn ffi_sarif_write_stdout(buf : Bytes, len : Int) -> Int = "sarif_io_write_stdout"

///|
fn io_mkdir_p(path : String) -> Unit {
  if !path.is_empty() && path != "." {
    let b = @utf8.encode(path)
    ignore(ffi_sarif_mkdir_p(b, b.length()))
  }
}

///|
fn io_read_stdin_if_piped() -> String {
  if ffi_sarif_stdin_is_tty() != 0 {
    return ""
  }
  let all : Array[Byte] = []
  let chunk = FixedArray::make(8192, b'\x00')
  while true {
    let n = ffi_sarif_read_stdin_chunk(chunk, 8192)
    if n <= 0 {
      break
    }
    for i = 0; i < n; i = i + 1 {
      all.push(chunk[i])
    }
  }
  if all.is_empty() {
    ""
  } else {
    @utf8.decode_lossy(Bytes::from_array(all))
  }
}

///|
fn io_write_stdout(_text : String, utf8_bytes : Bytes) -> Unit {
  ignore(ffi_sarif_write_stdout(utf8_bytes, utf8_bytes.length()))
}
