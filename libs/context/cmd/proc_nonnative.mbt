///| Non-native fallback stubs for `hoskinson/agentic_context` CLI.

///|
fn host_is_file(_path : String) -> Bool {
  ignore(@utf8.encode(""))
  false
}

///|
fn host_mkdir_p(_path : String) -> Bool {
  false
}
