///| Non-native fallback stubs for whitebox test working-directory helpers.

///|
fn host_getcwd() -> String {
  ""
}

///|
fn host_chdir(_path : String) -> Bool {
  false
}
