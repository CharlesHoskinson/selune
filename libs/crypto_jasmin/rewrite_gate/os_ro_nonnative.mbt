///|
/// Non-native fail-closed stub for `Q12-17` OS checker-cell read-only probe.

///|
fn os_probe_checker_cell_ro(_dir_path : String) -> OsRoProbeResult {
  {
    supported: false,
    is_dir: false,
    is_symlink: false,
    dir_write_bits: 0o222,
    file_write_bits: 0o222,
    write_probe_denied: false,
    probe_errno: -1,
  }
}
