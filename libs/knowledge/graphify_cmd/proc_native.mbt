///| Native POSIX filesystem bindings for `hoskinson/agentic_knowledge/graphify_cmd`.

///|
#borrow(prefix_buf, out_buf)
extern "c" fn ffi_know_mkdtemp(
  prefix_buf : Bytes,
  prefix_len : Int,
  out_buf : FixedArray[Byte],
  out_cap : Int,
) -> Int = "know_proc_mkdtemp"

///|
#borrow(path_buf)
extern "c" fn ffi_know_rm_rf(path_buf : Bytes, path_len : Int) -> Int = "know_proc_rm_rf"

///|
#borrow(path_buf, out_buf)
extern "c" fn ffi_know_realpath(
  path_buf : Bytes,
  path_len : Int,
  out_buf : FixedArray[Byte],
  out_cap : Int,
) -> Int = "know_proc_realpath"

///|
#borrow(path_buf)
extern "c" fn ffi_know_mkdir_p(path_buf : Bytes, path_len : Int) -> Int = "know_proc_mkdir_p"

///|
#borrow(target_buf, link_buf)
extern "c" fn ffi_know_symlink(
  target_buf : Bytes,
  target_len : Int,
  link_buf : Bytes,
  link_len : Int,
) -> Int = "know_proc_symlink"

///|
#borrow(root_buf, out_buf)
extern "c" fn ffi_know_walk_files(
  root_buf : Bytes,
  root_len : Int,
  out_buf : Bytes,
  out_len : Int,
) -> Int = "know_proc_walk_files"

///|
#borrow(path_buf)
extern "c" fn ffi_know_is_file(path_buf : Bytes, path_len : Int) -> Int = "know_proc_is_file"

///|
#borrow(path_buf)
extern "c" fn ffi_know_is_dir(path_buf : Bytes, path_len : Int) -> Int = "know_proc_is_dir"

///|
fn decode_out_buf(buf : FixedArray[Byte], n : Int) -> String {
  if n <= 0 {
    return ""
  }
  let b = Bytes::makei(n, fn(i) { buf[i] })
  @utf8.decode_lossy(b)
}

///|
fn host_mkdtemp(prefix : String) -> String? {
  let pb = @utf8.encode(prefix)
  let out = FixedArray::make(4096, b'\x00')
  let n = ffi_know_mkdtemp(pb, pb.length(), out, 4096)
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
    ignore(ffi_know_rm_rf(pb, pb.length()))
  }
}

///|
fn host_realpath(path : String) -> String? {
  let pb = @utf8.encode(path)
  let out = FixedArray::make(4096, b'\x00')
  let n = ffi_know_realpath(pb, pb.length(), out, 4096)
  if n <= 0 {
    None
  } else {
    Some(decode_out_buf(out, n))
  }
}

///|
fn host_mkdir_p(path : String) -> Bool {
  let pb = @utf8.encode(path)
  ffi_know_mkdir_p(pb, pb.length()) == 0
}

///|
fn host_symlink(target : String, link_path : String) -> Bool {
  let tb = @utf8.encode(target)
  let lb = @utf8.encode(link_path)
  ffi_know_symlink(tb, tb.length(), lb, lb.length()) == 0
}

///|
fn host_walk_files(root : String) -> Array[String] {
  match host_mkdtemp("know-walk-") {
    None => []
    Some(td) => {
      let out_p = td + "/files.txt"
      let rb = @utf8.encode(root)
      let ob = @utf8.encode(out_p)
      let rc = ffi_know_walk_files(rb, rb.length(), ob, ob.length())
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
  ffi_know_is_file(pb, pb.length()) == 1
}

///|
fn host_is_dir(path : String) -> Bool {
  let pb = @utf8.encode(path)
  ffi_know_is_dir(pb, pb.length()) == 1
}
