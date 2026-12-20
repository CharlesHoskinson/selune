///|
/// Non-native (`wasm` / `wasm-gc` / `js`) fail-closed stubs for host epoch clock
/// and git repository tree resolution preserving 4-target portability for `hoskinson/selune_warden`.
pub fn host_unix_epoch_s() -> Result[Int64, String] {
  Err("host POSIX epoch clock unavailable on non-native target")
}

///|
pub fn resolve_repo_tree_oid(repo_root : String) -> Result[String, String] {
  let _ = repo_root
  Err("host git repository tree resolver unavailable on non-native target")
}

///|
pub fn resolve_repo_head_oid(repo_root : String) -> Result[String, String] {
  let _ = repo_root
  Err("host git repository HEAD resolver unavailable on non-native target")
}

///|
pub fn resolve_repo_rev_tree_oid(
  repo_root : String,
  rev : String,
) -> Result[String, String] {
  let _ = repo_root
  let _ = rev
  Err("host git repository revision resolver unavailable on non-native target")
}

///|
pub fn resolve_repo_dirty_count(repo_root : String) -> Result[Int32, String] {
  let _ = repo_root
  Err("host git status --porcelain unavailable on non-native target")
}

///|
pub fn host_monotonic_ns() -> Result[Int64, String] {
  Err("host CLOCK_MONOTONIC unavailable on non-native target")
}

///|
pub fn read_host_file_string(path : String) -> Result[String, String] {
  let _ = path
  Err("host file reading unavailable on non-native target")
}
