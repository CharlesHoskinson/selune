///| Non-native fallback stubs for `hoskinson/agentic_knowledge/graphify_cmd`.

///|
fn host_mkdtemp(_prefix : String) -> String? {
  ignore(@utf8.encode(""))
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
fn host_symlink(_target : String, _link_path : String) -> Bool {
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

///|
fn host_is_dir(_path : String) -> Bool {
  false
}

///|
fn kg_sql_open(_path : String) -> Int {
  -1
}

///|
fn kg_sql_close(_db : Int) -> Unit {
  ()
}

///|
fn kg_sql_exec(_db : Int, _sql : String) -> Int {
  -1
}

///|
fn kg_sql_errmsg(_db : Int) -> String {
  "non-native target"
}

///|
fn kg_sql_prepare(_db : Int, _sql : String) -> Int {
  -1
}

///|
fn kg_sql_bind_text(_stmt : Int, _idx : Int, _val : String) -> Int {
  -1
}

///|
fn kg_sql_bind_int64(_stmt : Int, _idx : Int, _val : Int64) -> Int {
  -1
}

///|
fn kg_sql_step(_stmt : Int) -> Int {
  -1
}

///|
fn kg_sql_col_text(_stmt : Int, _col : Int) -> String {
  ""
}

///|
fn kg_sql_col_int64(_stmt : Int, _col : Int) -> Int64 {
  0L
}

///|
fn kg_sql_finalize(_stmt : Int) -> Unit {
  ()
}

///|
fn kg_time_unix_s() -> Int64 {
  0L
}
