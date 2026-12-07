///|
/// Target-private non-JS stubs for `BrowserDurablePublisher` (`native`, `wasm-gc`)
/// preserving byte-identical `pkg.generated.mbti` across all targets.

///|
fn browser_opfs_host_is_supported() -> Bool {
  false
}

///|
fn browser_opfs_host_stage_immutable(
  _opfs_dir : String,
  _filename : String,
  _expected_digest : String,
  _payload : Bytes,
  _on_ok : (Bytes) -> Unit,
  on_err : (String) -> Unit,
) -> Unit {
  on_err("Browser OPFS is only supported on the js target")
}

///|
fn browser_opfs_host_read_blob(
  _opfs_dir : String,
  _filename : String,
  _on_found : (Bytes) -> Unit,
  _on_missing : () -> Unit,
  on_err : (String) -> Unit,
) -> Unit {
  on_err("Browser OPFS is only supported on the js target")
}
