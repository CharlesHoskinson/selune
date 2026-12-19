///| Native-only whitebox test helpers for working-directory isolation tests.

///|
#borrow(out_buf)
extern "c" fn ffi_tc_proc_getcwd(
  out_buf : FixedArray[Byte],
  out_cap : Int,
) -> Int = "tc_proc_getcwd"

///|
#borrow(path_buf)
extern "c" fn ffi_tc_proc_chdir(path_buf : Bytes, path_len : Int) -> Int = "tc_proc_chdir"

///|
fn host_getcwd() -> String {
  let out = FixedArray::make(4096, b'\x00')
  let n = ffi_tc_proc_getcwd(out, 4096)
  if n <= 0 {
    ""
  } else {
    decode_out_buf(out, n)
  }
}

///|
fn host_chdir(path : String) -> Bool {
  let pb = @utf8.encode(path)
  ffi_tc_proc_chdir(pb, pb.length()) == 0
}
