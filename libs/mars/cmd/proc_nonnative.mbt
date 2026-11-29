///| Non-native target fallback stubs so `moon check --target wasm|js` succeeds cleanly.

///|
fn host_is_native() -> Bool {
  false
}

///|
fn host_run_cmd(
  _argv : Array[String],
  _cwd : String,
  _extra_env : Array[(String, String)],
  _stdout_path : String,
  _stderr_path : String,
) -> Int {
  127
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
fn host_realpath(path : String) -> String {
  path
}

///|
fn host_getenv(_name : String) -> String {
  ""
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
fn host_flush_stdout() -> Unit {
  ()
}
