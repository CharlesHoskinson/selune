///| Wasm fallback I/O stubs so `moon test --target wasm` passes cleanly.

///|
fn io_mkdir_p(_path : String) -> Unit {
  ()
}

///|
fn io_read_stdin_if_piped() -> String {
  ""
}

///|
fn io_write_stdout(text : String, _utf8_bytes : Bytes) -> Unit {
  println(text)
}
