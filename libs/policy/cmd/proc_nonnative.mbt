///| Non-native fallback stubs so `moon test --target wasm|js` compiles cleanly.

///|
fn host_is_native() -> Bool {
  ignore(@utf8.encode(""))
  false
}

///|
fn host_run_cmd_timeout(
  _argv : Array[String],
  _cwd : String,
  _stdout_path : String,
  _stderr_path : String,
  _timeout_s : Int,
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
fn host_mkdir_p(_path : String) -> Bool {
  false
}

///|
fn host_copy_tree(_src : String, _dst : String) -> Bool {
  false
}

///|
fn host_is_file(_path : String) -> Bool {
  false
}

///|
fn host_is_dir(_path : String) -> Bool {
  false
}

///|
fn host_rand_hex() -> String {
  @policy.sha256_utf8_hex("non-native-ephemeral")
}
