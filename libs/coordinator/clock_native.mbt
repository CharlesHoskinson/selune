///|
/// Native POSIX host epoch clock and git repository tree resolver FFI bindings
/// (`coord_clock_stub.c`) for `hoskinson/selune_coordinator` (`Q08-24`, `Q08-25`, `Q08-27`).
extern "c" fn ffi_coord_unix_epoch_sec() -> Int64 = "selune_coord_unix_epoch_sec"

///|
#borrow(root_buf, out_buf)
extern "c" fn ffi_coord_resolve_repo_tree(
  root_buf : Bytes,
  root_len : Int,
  out_buf : FixedArray[Byte],
  out_cap : Int,
) -> Int = "selune_coord_resolve_repo_tree"

///|
#borrow(root_buf, out_buf)
extern "c" fn ffi_coord_resolve_repo_head(
  root_buf : Bytes,
  root_len : Int,
  out_buf : FixedArray[Byte],
  out_cap : Int,
) -> Int = "selune_coord_resolve_repo_head"

///|
#borrow(root_buf, rev_buf, out_buf)
extern "c" fn ffi_coord_resolve_repo_rev_tree(
  root_buf : Bytes,
  root_len : Int,
  rev_buf : Bytes,
  rev_len : Int,
  out_buf : FixedArray[Byte],
  out_cap : Int,
) -> Int = "selune_coord_resolve_repo_rev_tree"

///|
#borrow(root_buf)
extern "c" fn ffi_coord_resolve_repo_dirty_count(
  root_buf : Bytes,
  root_len : Int,
) -> Int = "selune_coord_resolve_repo_dirty_count"

///|
extern "c" fn ffi_coord_monotonic_ns() -> Int64 = "selune_coord_monotonic_ns"

///|
#borrow(path_buf)
extern "c" fn ffi_coord_file_size(
  path_buf : Bytes,
  path_len : Int,
) -> Int64 = "selune_coord_file_size"

///|
#borrow(path_buf, out_buf)
extern "c" fn ffi_coord_read_file(
  path_buf : Bytes,
  path_len : Int,
  out_buf : FixedArray[Byte],
  out_cap : Int,
) -> Int = "selune_coord_read_file"

///|
fn ascii_bytes_to_string(buf : FixedArray[Byte], len : Int) -> String {
  let sb = StringBuilder()
  for i in 0..<len {
    sb.write_char(buf[i].to_int().unsafe_to_char())
  }
  sb.to_string()
}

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

///|
/// Independently resolves the current git repository `HEAD^{tree}` OID at
/// `repo_root` via zero-shell POSIX `git -C <repo_root> rev-parse --verify --quiet HEAD^{tree}`.
pub fn resolve_repo_tree_oid(repo_root : String) -> Result[String, String] {
  let trimmed = repo_root.trim().to_owned()
  if trimmed.is_empty() {
    return Err("repo_root must be non-empty")
  }
  let root_bytes = @utf8.encode(trimmed)
  let out = FixedArray::make(128, b'\x00')
  let n = ffi_coord_resolve_repo_tree(root_bytes, root_bytes.length(), out, 128)
  if n <= 0 {
    return Err(
      "unable to resolve HEAD^{tree} for git repository at '" + trimmed + "'",
    )
  }
  let oid = ascii_bytes_to_string(out, n)
  if !is_git_oid(oid) {
    return Err("resolved HEAD^{tree} is not a valid git OID: " + oid)
  }
  Ok(oid)
}

///|
/// Independently resolves the current git repository `HEAD` commit OID at `repo_root`.
pub fn resolve_repo_head_oid(repo_root : String) -> Result[String, String] {
  let trimmed = repo_root.trim().to_owned()
  if trimmed.is_empty() {
    return Err("repo_root must be non-empty")
  }
  let root_bytes = @utf8.encode(trimmed)
  let out = FixedArray::make(128, b'\x00')
  let n = ffi_coord_resolve_repo_head(root_bytes, root_bytes.length(), out, 128)
  if n <= 0 {
    return Err(
      "unable to resolve HEAD commit for git repository at '" + trimmed + "'",
    )
  }
  let oid = ascii_bytes_to_string(out, n)
  if !is_git_oid(oid) {
    return Err("resolved HEAD is not a valid git OID: " + oid)
  }
  Ok(oid)
}

///|
/// Independently resolves `<rev>^{tree}` in the git repository at `repo_root`.
/// Accepts only `"HEAD"` or a 4..64-hex revision prefix/OID.
pub fn resolve_repo_rev_tree_oid(
  repo_root : String,
  rev : String,
) -> Result[String, String] {
  let trimmed_root = repo_root.trim().to_owned()
  let trimmed_rev = rev.trim().to_owned()
  if trimmed_root.is_empty() || trimmed_rev.is_empty() {
    return Err("repo_root and rev must be non-empty")
  }
  let root_bytes = @utf8.encode(trimmed_root)
  let rev_bytes = @utf8.encode(trimmed_rev)
  let out = FixedArray::make(128, b'\x00')
  let n = ffi_coord_resolve_repo_rev_tree(
    root_bytes,
    root_bytes.length(),
    rev_bytes,
    rev_bytes.length(),
    out,
    128,
  )
  if n <= 0 {
    return Err(
      "unable to resolve '" +
      trimmed_rev +
      "^{tree}' in git repository at '" +
      trimmed_root +
      "'",
    )
  }
  let oid = ascii_bytes_to_string(out, n)
  if !is_git_oid(oid) {
    return Err("resolved revision tree is not a valid git OID: " + oid)
  }
  Ok(oid)
}

///|
/// Independently counts dirty working-tree entries at `repo_root` via zero-shell
/// POSIX `git -C <repo_root> status --porcelain`.
pub fn resolve_repo_dirty_count(repo_root : String) -> Result[Int32, String] {
  let trimmed = repo_root.trim().to_owned()
  if trimmed.is_empty() {
    return Err("repo_root must be non-empty")
  }
  let root_bytes = @utf8.encode(trimmed)
  let n = ffi_coord_resolve_repo_dirty_count(root_bytes, root_bytes.length())
  if n < 0 {
    return Err(
      "unable to inspect git status --porcelain for repository at '" +
      trimmed +
      "'",
    )
  }
  Ok(n)
}

///|
/// Reads the host monotonic nanosecond clock (`CLOCK_MONOTONIC`) for ABBA
/// benchmark timing (`Q13-21`, `Q13-23`). Fails closed if unavailable.
pub fn host_monotonic_ns() -> Result[Int64, String] {
  let ns = ffi_coord_monotonic_ns()
  if ns < 0L {
    Err("host CLOCK_MONOTONIC returned negative nanoseconds")
  } else {
    Ok(ns)
  }
}

///|
/// Reads a UTF-8 file from the host filesystem (bounded at 16 MiB) without
/// requiring external filesystem package dependencies.
pub fn read_host_file_string(path : String) -> Result[String, String] {
  let trimmed = path.trim().to_owned()
  if trimmed.is_empty() {
    return Err("file path must be non-empty")
  }
  let path_bytes = @utf8.encode(trimmed)
  let sz = ffi_coord_file_size(path_bytes, path_bytes.length())
  if sz < 0L || sz > 16777216L {
    return Err("unable to stat readable file '" + trimmed + "'")
  }
  let cap = sz.to_int()
  if cap == 0 {
    return Ok("")
  }
  let buf = FixedArray::make(cap, b'\x00')
  let n = ffi_coord_read_file(path_bytes, path_bytes.length(), buf, cap)
  if n < 0 {
    return Err("unable to read file '" + trimmed + "'")
  }
  let raw = Bytes::makei(n, fn(i) { buf[i] })
  let text = @utf8.decode(raw) catch {
    _ => return Err("file '" + trimmed + "' is not valid UTF-8")
  }
  Ok(text)
}
