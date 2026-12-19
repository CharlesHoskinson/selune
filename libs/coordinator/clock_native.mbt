///|
/// Native POSIX host epoch clock FFI binding (`coord_clock_stub.c`) for
/// `hoskinson/selune_coordinator` (`Q08-27`, `Q08-25`).
extern "c" fn ffi_coord_unix_epoch_sec() -> Int64 = "selune_coord_unix_epoch_sec"

///|
/// Reads the coordinator host OS wall-clock Unix epoch seconds as `Int64`
/// (post-2038 safe). Fails closed if the OS clock returns a negative epoch.
pub fn host_unix_epoch_s() -> Result[Int64, String] {
  let now = ffi_coord_unix_epoch_sec()
  if now < 0L {
    Err("host clock returned negative Unix epoch seconds")
  } else {
    Ok(now)
  }
}
