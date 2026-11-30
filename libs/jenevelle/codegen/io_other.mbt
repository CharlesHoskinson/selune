///|
/// Non-JS (`native`, `wasm`, `wasm-gc`) filesystem stubs for `libs/jenevelle/codegen`.
/// Signatures match `io_js.mbt` strictly for identical per-target `.mbti`.

///|
let staging_seq : Ref[Int] = Ref(0)

///|
pub fn disk_io_supported() -> Bool {
  false
}

///|
pub fn staging_nonce() -> String {
  staging_seq.val += 1
  "host-" + staging_seq.val.to_string()
}

///|
pub fn read_text_file(path : String) -> Result[String?, IoError] {
  Err({ path, message: "disk I/O unsupported on this target" })
}

///|
pub fn write_text_file(path : String, content : String) -> Result[Unit, IoError] {
  ignore(content)
  Err({ path, message: "disk I/O unsupported on this target" })
}

///|
pub fn remove_text_file(path : String) -> Result[Unit, IoError] {
  Err({ path, message: "disk I/O unsupported on this target" })
}

///|
pub fn rename_text_file(from : String, to : String) -> Result[Unit, IoError] {
  ignore(from)
  Err({ path: to, message: "disk I/O unsupported on this target" })
}

///|
pub fn acquire_publish_lock(path : String) -> Result[String, IoError] {
  Err({ path, message: "disk I/O unsupported on this target" })
}

///|
pub fn release_publish_lock(path : String, token : String) -> Result[Unit, IoError] {
  ignore(token)
  Err({ path, message: "disk I/O unsupported on this target" })
}

///|
pub fn run_with_cleanup(body : () -> Unit, cleanup : () -> Unit) -> Unit {
  body()
  cleanup()
}

///|
pub fn exit_process(code : Int) -> Unit {
  if code != 0 {
    abort("exit(" + code.to_string() + ")")
  }
}
