///| Native POSIX filesystem bindings for `hoskinson/agentic_context` CLI.

///|
#borrow(path_buf)
extern "c" fn ffi_ctx_is_file(path_buf : Bytes, path_len : Int) -> Int = "ctx_proc_is_file"

///|
#borrow(path_buf)
extern "c" fn ffi_ctx_mkdir_p(path_buf : Bytes, path_len : Int) -> Int = "ctx_proc_mkdir_p"

///|
fn host_is_file(path : String) -> Bool {
  let pb = @utf8.encode(path)
  ffi_ctx_is_file(pb, pb.length()) == 1
}

///|
fn host_mkdir_p(path : String) -> Bool {
  let pb = @utf8.encode(path)
  ffi_ctx_mkdir_p(pb, pb.length()) == 0
}
