///|
/// Non-native (`wasm` / `wasm-gc` / `js`) fail-closed stub for host epoch clock
/// preserving 4-target portability for `hoskinson/selune_warden`.
pub fn host_unix_epoch_s() -> Result[Int64, String] {
  Err("host POSIX epoch clock unavailable on non-native target")
}
