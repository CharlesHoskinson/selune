///| Native POSIX C-FFI bindings for `hoskinson/agentic_edit` CLI.

///|
#borrow(argv_buf, cwd_buf, env_buf, out_buf, err_buf)
extern "c" fn ffi_edit_proc_run(
  argv_buf : Bytes,
  argv_len : Int,
  cwd_buf : Bytes,
  cwd_len : Int,
  env_buf : Bytes,
  env_len : Int,
  out_buf : Bytes,
  out_len : Int,
  err_buf : Bytes,
  err_len : Int,
) -> Int = "edit_proc_run"

///|
#borrow(prefix_buf, out_buf)
extern "c" fn ffi_edit_proc_mkdtemp(
  prefix_buf : Bytes,
  prefix_len : Int,
  out_buf : FixedArray[Byte],
  out_cap : Int,
) -> Int = "edit_proc_mkdtemp"

///|
#borrow(path_buf)
extern "c" fn ffi_edit_proc_rm_rf(path_buf : Bytes, path_len : Int) -> Int = "edit_proc_rm_rf"

///|
#borrow(path_buf, out_buf)
extern "c" fn ffi_edit_proc_realpath(
  path_buf : Bytes,
  path_len : Int,
  out_buf : FixedArray[Byte],
  out_cap : Int,
) -> Int = "edit_proc_realpath"

///|
#borrow(path_buf)
extern "c" fn ffi_edit_proc_mkdir_p(path_buf : Bytes, path_len : Int) -> Int = "edit_proc_mkdir_p"

///|
#borrow(src_buf, dst_buf)
extern "c" fn ffi_edit_proc_copy_tree(
  src_buf : Bytes,
  src_len : Int,
  dst_buf : Bytes,
  dst_len : Int,
  skip_git : Int,
) -> Int = "edit_proc_copy_tree"

///|
#borrow(root_buf, out_buf)
extern "c" fn ffi_edit_proc_walk_files(
  root_buf : Bytes,
  root_len : Int,
  out_buf : Bytes,
  out_len : Int,
) -> Int = "edit_proc_walk_files"

///|
#borrow(path_buf)
extern "c" fn ffi_edit_proc_is_file(path_buf : Bytes, path_len : Int) -> Int = "edit_proc_is_file"

///|
fn pack_nul_strings(items : Array[String]) -> Bytes {
  let chunks : Array[Bytes] = []
  let mut total = 0
  for item in items {
    let b = @utf8.encode(item)
    chunks.push(b)
    total = total + b.length() + 1
  }
  let buf = FixedArray::make(total, b'\x00')
  let mut off = 0
  for c in chunks {
    for i = 0; i < c.length(); i = i + 1 {
      buf[off + i] = c[i]
    }
    buf[off + c.length()] = b'\x00'
    off = off + c.length() + 1
  }
  Bytes::makei(total, fn(i) { buf[i] })
}

///|
fn decode_out_buf(buf : FixedArray[Byte], n : Int) -> String {
  if n <= 0 {
    return ""
  }
  let b = Bytes::makei(n, fn(i) { buf[i] })
  @utf8.decode_lossy(b)
}

///|
fn host_is_native() -> Bool {
  true
}

///|
fn host_run_cmd(
  argv : Array[String],
  cwd : String,
  extra_env : Array[(String, String)],
  stdout_path : String,
  stderr_path : String,
) -> Int {
  let argv_b = pack_nul_strings(argv)
  let cwd_b = @utf8.encode(cwd)
  let env_items : Array[String] = []
  for pair in extra_env {
    env_items.push(pair.0 + "=" + pair.1)
  }
  let env_b = pack_nul_strings(env_items)
  let out_b = @utf8.encode(stdout_path)
  let err_b = @utf8.encode(stderr_path)
  ffi_edit_proc_run(
    argv_b,
    argv_b.length(),
    cwd_b,
    cwd_b.length(),
    env_b,
    env_b.length(),
    out_b,
    out_b.length(),
    err_b,
    err_b.length(),
  )
}

///|
fn host_mkdtemp(prefix : String) -> String? {
  let pb = @utf8.encode(prefix)
  let out = FixedArray::make(4096, b'\x00')
  let n = ffi_edit_proc_mkdtemp(pb, pb.length(), out, 4096)
  if n <= 0 {
    None
  } else {
    Some(decode_out_buf(out, n))
  }
}

///|
fn host_rm_rf(path : String) -> Unit {
  if path.length() > 1 {
    let pb = @utf8.encode(path)
    ignore(ffi_edit_proc_rm_rf(pb, pb.length()))
  }
}

///|
fn host_realpath(path : String) -> String? {
  let pb = @utf8.encode(path)
  let out = FixedArray::make(4096, b'\x00')
  let n = ffi_edit_proc_realpath(pb, pb.length(), out, 4096)
  if n <= 0 {
    None
  } else {
    Some(decode_out_buf(out, n))
  }
}

///|
fn host_mkdir_p(path : String) -> Bool {
  let pb = @utf8.encode(path)
  ffi_edit_proc_mkdir_p(pb, pb.length()) == 0
}

///|
fn host_copy_tree(src : String, dst : String, skip_git : Bool) -> Bool {
  let sb = @utf8.encode(src)
  let db = @utf8.encode(dst)
  ffi_edit_proc_copy_tree(
    sb,
    sb.length(),
    db,
    db.length(),
    if skip_git { 1 } else { 0 },
  ) == 0
}

///|
fn host_walk_files(root : String) -> Array[String] {
  match host_mkdtemp("edit-walk-") {
    None => []
    Some(td) => {
      let out_p = td + "/files.txt"
      let rb = @utf8.encode(root)
      let ob = @utf8.encode(out_p)
      let rc = ffi_edit_proc_walk_files(rb, rb.length(), ob, ob.length())
      let files : Array[String] = []
      if rc == 0 {
        let text = @fs.read_file_to_string(out_p) catch { _ => "" }
        for line in text.split("\n") {
          let s = line.to_owned()
          if s.length() > 0 {
            files.push(s)
          }
        }
        files.sort()
      }
      host_rm_rf(td)
      files
    }
  }
}

///|
fn host_is_file(path : String) -> Bool {
  let pb = @utf8.encode(path)
  ffi_edit_proc_is_file(pb, pb.length()) == 1
}
