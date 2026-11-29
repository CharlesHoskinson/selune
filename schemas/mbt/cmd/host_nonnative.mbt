///| Non-native target fallback stubs so `moon test --target wasm|js` passes cleanly.

///|
fn host_is_native() -> Bool {
  false
}

///|
fn host_sqlite_open_memory() -> Int {
  -1
}

///|
fn host_sqlite_close(_handle : Int) -> Unit {
  ()
}

///|
fn host_sqlite_exec(_handle : Int, sql : String) -> (Int, String) {
  ignore(@utf8.encode(sql))
  (-1, "sqlite3 execution requires native target")
}

///|
fn host_sqlite_query_int(_handle : Int, _sql : String) -> (Int, Int) {
  (-1, 0)
}

///|
fn host_run_scip_lint(_scip_path : String) -> (Int, String) {
  (-2, "scip CLI check requires native target")
}
