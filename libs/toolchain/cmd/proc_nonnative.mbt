///| Non-native target fallback stubs so `moon test --target wasm|js` succeeds cleanly.

///|
fn host_is_native() -> Bool {
  false
}

///|
fn host_run_cmd(
  _argv : Array[String],
  _cwd : String,
  _extra_env : Array[(String, String)],
  _clear_env : Bool,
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
fn host_resolve_executable_path(_path : String) -> String? {
  None
}

///|
fn host_getenv(_name : String) -> String {
  ""
}

///|
fn host_which(_exe : String, _search_path : String) -> String {
  ""
}

///|
fn host_mkdir_p(_path : String) -> Bool {
  false
}

///|
fn host_arch_name() -> String {
  ""
}
