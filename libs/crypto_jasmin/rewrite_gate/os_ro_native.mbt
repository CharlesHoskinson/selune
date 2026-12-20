///|
/// Native POSIX FFI bindings for `Q12-17` real OS checker-cell read-only verification.

///|
#borrow(dir_buf, out_results)
extern "c" fn ffi_sf_q12_probe_dir_ro(
  dir_buf : Bytes,
  dir_len : Int,
  out_results : FixedArray[Int],
) -> Int = "sf_q12_probe_dir_ro"

///|
fn os_probe_checker_cell_ro(dir_path : String) -> OsRoProbeResult {
  let path_bytes = @utf8.encode(dir_path)
  let out : FixedArray[Int] = FixedArray::make(6, 0)
  let rc = ffi_sf_q12_probe_dir_ro(path_bytes, path_bytes.length(), out)
  if rc != 0 {
    return {
      supported: true,
      is_dir: false,
      is_symlink: false,
      dir_write_bits: 0o222,
      file_write_bits: 0o222,
      write_probe_denied: false,
      probe_errno: out[5],
    }
  }
  {
    supported: true,
    is_dir: out[0] != 0,
    is_symlink: out[1] != 0,
    dir_write_bits: out[2],
    file_write_bits: out[3],
    write_probe_denied: out[4] != 0,
    probe_errno: out[5],
  }
}
