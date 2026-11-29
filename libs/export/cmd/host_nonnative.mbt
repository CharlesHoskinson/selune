///| Non-native fallback stubs so `moon test --target wasm|js` succeeds cleanly.

///|
fn host_is_native() -> Bool {
  false
}

///|
fn sql_open(_path : String) -> Int {
  -1
}

///|
fn sql_close(_db : Int) -> Unit {
  ()
}

///|
fn sql_exec(_db : Int, _sql : String) -> Int {
  21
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
fn sql_finalize(_stmt : Int) -> Unit {
  ()
}

///|
fn host_write_bytes(_dest : String, _data : Bytes) -> Bool {
  false
}

///|
fn host_write_string(_dest : String, _s : String) -> Bool {
  false
}

///|
fn host_read_file_bytes(_path : String) -> Bytes? {
  None
}

///|
fn host_read_file_string(_path : String) -> String? {
  None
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
fn host_exit(_code : Int) -> Unit {
  ()
}
