///| Non-native fallback stubs for `hoskinson/agentic_adapter/cmd`.

///|
fn host_is_native() -> Bool {
  ignore(@utf8.encode(""))
  false
}

///|
fn host_exec_cmd(
  _argv : Array[String],
  _cwd : String,
  _timeout_ms : Int64,
) -> AdapterProcResult {
  {
    supported: false,
    exit_code: -1,
    timed_out: false,
    missing_tool: false,
    cancelled: false,
    stdout: "",
    stderr: "process execution requires native target",
    duration_ms: 0L,
  }
}

///|
fn host_realpath(_path : String) -> String? {
  None
}

///|
fn host_which(_bin : String) -> String? {
  None
}

///|
pub fn host_mkdtemp(_prefix : String) -> String? {
  None
}

///|
pub fn host_rm_rf(_path : String) -> Unit {
  ()
}
