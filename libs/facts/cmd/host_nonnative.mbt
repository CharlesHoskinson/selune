///| Non-native fallback stubs so `moon test --target wasm|js` compiles cleanly.

///|
fn host_is_native() -> Bool {
  false
}

///|
fn sql_open(_path : String) -> Int {
  -1
}

///|
fn sql_close(_db : Int) -> Int {
  -1
}

///|
fn sql_exec(_db : Int, _sql : String) -> Int {
  21
}

///|
fn sql_errmsg(_db : Int) -> String {
  "non-native target"
}

///|
fn sql_changes(_db : Int) -> Int {
  0
}

///|
fn sql_prepare(_db : Int, _sql : String) -> Int {
  -21
}

///|
fn sql_bind_text(_stmt : Int, _idx : Int, _val : String) -> Int {
  21
}

///|
fn sql_bind_opt_text(_stmt : Int, _idx : Int, _val : String?) -> Int {
  21
}

///|
fn sql_bind_int64(_stmt : Int, _idx : Int, _val : Int64) -> Int {
  21
}

///|
fn sql_bind_opt_int64(_stmt : Int, _idx : Int, _val : Int64?) -> Int {
  21
}

///|
fn sql_step(_stmt : Int) -> Int {
  21
}

///|
fn sql_col_text_opt(_stmt : Int, _col : Int) -> String? {
  None
}

///|
fn sql_col_text(_stmt : Int, _col : Int) -> String {
  ""
}

///|
fn sql_col_int64(_stmt : Int, _col : Int) -> Int64 {
  0L
}

///|
fn sql_col_int64_opt(_stmt : Int, _col : Int) -> Int64? {
  None
}

///|
fn sql_finalize(_stmt : Int) -> Unit {
  ()
}

///|
fn host_atomic_write_string(_dest : String, _content : String) -> Bool {
  false
}

///|
fn host_read_file_string(_path : String) -> String? {
  None
}

///|
fn host_is_dir(_path : String) -> Bool {
  false
}

///|
fn host_is_file(_path : String) -> Bool {
  false
}

///|
fn host_mkdir_p(_path : String) -> Bool {
  false
}

///|
fn host_unlink(_path : String) -> Unit {
  ()
}

///|
fn host_rm_rf(_path : String) -> Unit {
  ()
}

///|
fn host_mkdtemp(_prefix : String) -> String? {
  None
}

///|
fn host_list_dir(_path : String) -> Array[String] {
  []
}

///|
fn host_realpath(path : String) -> String {
  path
}

///|
fn host_get_self_exe() -> String {
  ""
}

///|
fn host_time_unix_s() -> Int64 {
  0L
}

///|
fn host_sleep_ms(_ms : Int) -> Unit {
  ()
}

///|
fn host_proc_spawn(
  _argv : Array[String],
  _cwd : String,
  _extra_env : Array[(String, String)],
  _stdout_path : String,
  _stderr_path : String,
) -> Int {
  -1
}

///|
fn host_proc_wait(_pid : Int) -> Int {
  -1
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
fn host_exit(_code : Int) -> Unit {
  ()
}
