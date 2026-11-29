///| Non-native fallback stubs so `moon test --target wasm|js` compiles cleanly.

///|
fn host_is_native() -> Bool {
  ignore(@utf8.encode(""))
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
fn host_realpath(_path : String) -> String? {
  None
}

///|
fn host_mkdir_p(_path : String) -> Bool {
  false
}

///|
fn host_copy_tree(_src : String, _dst : String, _skip_git : Bool) -> Bool {
  false
}

///|
fn host_walk_files(_root : String) -> Array[String] {
  []
}

///|
fn host_is_file(_path : String) -> Bool {
  false
}
