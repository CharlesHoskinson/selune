///|
/// Non-native fallback stubs so `moon check --target wasm|js` compiles cleanly.

///|
fn host_run_cmd(
  _argv : Array[String],
  _cwd : String,
  _stdout_path : String,
  _stderr_path : String,
) -> Int {
  127
}

///|
fn host_realpath(path : String) -> String {
  @core.path_normalize(path)
}

///|
fn host_is_executable(_path : String) -> Bool {
  false
}

///|
fn host_which(_exe : String) -> String {
  ""
}

///|
fn host_mkdir_p(_path : String) -> Bool {
  false
}

///|
fn host_mkdtemp(_prefix : String) -> String? {
  None
}

///|
fn host_rm_rf(_path : String) -> Unit {
  ()
}

///|
fn host_now_utc() -> String {
  "1970-01-01T00:00:00Z"
}

///|
fn host_eprintln(msg : String) -> Unit {
  println(msg)
}
