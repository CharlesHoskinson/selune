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
