///| Native CLI entrypoint for Selune Warden (`./bin/selune warden <init|tick|gate|status|brief>`).

///|
#borrow(path_buf)
extern "c" fn ffi_file_exists(path_buf : Bytes, path_len : Int) -> Int = "warden_file_exists"

///|
#borrow(path_buf)
extern "c" fn ffi_file_mtime(path_buf : Bytes, path_len : Int) -> Int64 = "warden_file_mtime"

///|
#borrow(path_buf)
extern "c" fn ffi_file_size(path_buf : Bytes, path_len : Int) -> Int64 = "warden_file_size"

///|
extern "c" fn ffi_last_read_status() -> Int = "warden_last_read_status"

///|
extern "c" fn ffi_last_walk_status() -> Int = "warden_last_walk_status"

///|
#borrow(path_buf, out_buf)
extern "c" fn ffi_read_file(
  path_buf : Bytes,
  path_len : Int,
  out_buf : FixedArray[Byte],
  out_cap : Int,
) -> Int = "warden_read_file"

///|
#borrow(path_buf, data_buf)
extern "c" fn ffi_append_file(
  path_buf : Bytes,
  path_len : Int,
  data_buf : Bytes,
  data_len : Int,
) -> Int = "warden_append_file"

///|
#borrow(path_buf, data_buf)
extern "c" fn ffi_write_file(
  path_buf : Bytes,
  path_len : Int,
  data_buf : Bytes,
  data_len : Int,
) -> Int = "warden_write_file"

///|
#borrow(out_buf)
extern "c" fn ffi_utc_timestamp(
  out_buf : FixedArray[Byte],
  out_cap : Int,
) -> Int = "warden_utc_timestamp"

///|
#borrow(path_buf)
extern "c" fn ffi_fs_used_pct(path_buf : Bytes, path_len : Int) -> Int = "warden_fs_used_pct"

///|
#borrow(path_buf, out_buf)
extern "c" fn ffi_path_device(
  path_buf : Bytes,
  path_len : Int,
  out_buf : FixedArray[Byte],
  out_cap : Int,
) -> Int = "warden_path_device"

///|
#borrow(path_buf)
extern "c" fn ffi_fs_used_mib(path_buf : Bytes, path_len : Int) -> Int = "warden_fs_used_mib"

///|
#borrow(root_buf, out_buf)
extern "c" fn ffi_walk_files(
  root_buf : Bytes,
  root_len : Int,
  out_buf : FixedArray[Byte],
  out_cap : Int,
) -> Int = "warden_walk_files"

///|
#borrow(root_buf, out_buf)
extern "c" fn ffi_git_head(
  root_buf : Bytes,
  root_len : Int,
  out_buf : FixedArray[Byte],
  out_cap : Int,
) -> Int = "warden_git_head"

///|
#borrow(root_buf)
extern "c" fn ffi_git_worktree_count(root_buf : Bytes, root_len : Int) -> Int = "warden_git_worktree_count"

///|
#borrow(root_buf)
extern "c" fn ffi_git_dirty_count(root_buf : Bytes, root_len : Int) -> Int = "warden_git_dirty_count"

///|
#borrow(root_buf, out_buf)
extern "c" fn ffi_git_local_branches(
  root_buf : Bytes,
  root_len : Int,
  out_buf : FixedArray[Byte],
  out_cap : Int,
) -> Int = "warden_git_local_branches"

///|
#borrow(root_buf, out_buf)
extern "c" fn ffi_git_worktrees_porcelain(
  root_buf : Bytes,
  root_len : Int,
  out_buf : FixedArray[Byte],
  out_cap : Int,
) -> Int = "warden_git_worktrees_porcelain"

///|
#borrow(root_buf, prefix_buf, out_buf)
extern "c" fn ffi_git_ls_files(
  root_buf : Bytes,
  root_len : Int,
  prefix_buf : Bytes,
  prefix_len : Int,
  out_buf : FixedArray[Byte],
  out_cap : Int,
) -> Int = "warden_git_ls_files"

///|
#borrow(root_buf, rel_buf)
extern "c" fn ffi_git_check_ignore(
  root_buf : Bytes,
  root_len : Int,
  rel_buf : Bytes,
  rel_len : Int,
) -> Int = "warden_git_check_ignore"

///|
#borrow(root_buf, out_buf)
extern "c" fn ffi_git_structural_head(
  root_buf : Bytes,
  root_len : Int,
  out_buf : FixedArray[Byte],
  out_cap : Int,
) -> Int = "warden_git_structural_head"

///|
#borrow(root_buf, rev_buf, out_buf)
extern "c" fn ffi_git_rev_parse(
  root_buf : Bytes,
  root_len : Int,
  rev_buf : Bytes,
  rev_len : Int,
  out_buf : FixedArray[Byte],
  out_cap : Int,
) -> Int = "warden_git_rev_parse"

///|
#borrow(root_buf, head_buf, out_buf)
extern "c" fn ffi_git_default_base_ref(
  root_buf : Bytes,
  root_len : Int,
  head_buf : Bytes,
  head_len : Int,
  out_buf : FixedArray[Byte],
  out_cap : Int,
) -> Int = "warden_git_default_base_ref"

///|
#borrow(root_buf, anc_buf, desc_buf)
extern "c" fn ffi_git_is_ancestor(
  root_buf : Bytes,
  root_len : Int,
  anc_buf : Bytes,
  anc_len : Int,
  desc_buf : Bytes,
  desc_len : Int,
) -> Int = "warden_git_is_ancestor"

///|
#borrow(root_buf, rev_a_buf, rev_b_buf, out_buf)
extern "c" fn ffi_git_diff_names_between(
  root_buf : Bytes,
  root_len : Int,
  rev_a_buf : Bytes,
  rev_a_len : Int,
  rev_b_buf : Bytes,
  rev_b_len : Int,
  out_buf : FixedArray[Byte],
  out_cap : Int,
) -> Int = "warden_git_diff_names_between"

///|
#borrow(root_buf, base_buf, head_buf, out_buf)
extern "c" fn ffi_git_changed_paths_range(
  root_buf : Bytes,
  root_len : Int,
  base_buf : Bytes,
  base_len : Int,
  head_buf : Bytes,
  head_len : Int,
  include_dirty : Int,
  out_buf : FixedArray[Byte],
  out_cap : Int,
) -> Int = "warden_git_changed_paths_range"

///|
#borrow(root_buf, out_buf)
extern "c" fn ffi_git_status_porcelain_scqa(
  root_buf : Bytes,
  root_len : Int,
  out_buf : FixedArray[Byte],
  out_cap : Int,
) -> Int = "warden_git_status_porcelain_scqa"

///|
extern "c" fn ffi_unix_epoch_sec() -> Int64 = "warden_unix_epoch_sec"

///|
extern "c" fn ffi_stop_flag_present() -> Int = "warden_stop_flag_present"

///|
extern "c" fn ffi_exit(code : Int) -> Unit = "warden_exit"

///|
fn file_exists(path : String) -> Bool {
  let b = @utf8.encode(path)
  ffi_file_exists(b, b.length()) == 1
}

///|
fn file_mtime(path : String) -> Int64 {
  let b = @utf8.encode(path)
  ffi_file_mtime(b, b.length())
}

///|
fn file_size(path : String) -> Int64 {
  let b = @utf8.encode(path)
  ffi_file_size(b, b.length())
}

///|
enum ReadOutcome {
  ReadOk(Bytes)
  ReadTruncated(Bytes)
  ReadError
}

///| Read a file using an exact stat-sized buffer capped at `max_bytes`,
/// distinguishing complete reads from truncation or I/O errors.
fn read_file_outcome(path : String, max_bytes : Int) -> ReadOutcome {
  let sz = file_size(path)
  if sz < 0L {
    return ReadError
  }
  let max64 = max_bytes.to_int64()
  let alloc_len = if sz == 0L {
    1
  } else if sz > max64 {
    max_bytes
  } else {
    sz.to_int()
  }
  let pb = @utf8.encode(path)
  let buf = FixedArray::make(alloc_len, b'\x00')
  let n = ffi_read_file(pb, pb.length(), buf, alloc_len)
  if n < 0 {
    return ReadError
  }
  let status = ffi_last_read_status()
  let exact = FixedArray::make(n, b'\x00')
  for i = 0; i < n; i = i + 1 {
    exact[i] = buf[i]
  }
  let data = Bytes::from_array(exact[:])
  if status == 1 || sz > max64 {
    ReadTruncated(data)
  } else if status < 0 {
    ReadError
  } else {
    ReadOk(data)
  }
}

///|
fn read_file_text_checked(
  path : String,
  rel_label : String,
  max_bytes : Int,
  truncated_reads : Array[String],
  failed_reads : Array[String],
) -> String? {
  match read_file_outcome(path, max_bytes) {
    ReadOk(b) => Some(@utf8.decode_lossy(b))
    ReadTruncated(b) => {
      truncated_reads.push(rel_label)
      Some(@utf8.decode_lossy(b))
    }
    ReadError => {
      failed_reads.push(rel_label)
      None
    }
  }
}

///|
fn read_file_text(path : String, max_bytes : Int) -> String? {
  match read_file_outcome(path, max_bytes) {
    ReadOk(b) => Some(@utf8.decode_lossy(b))
    ReadTruncated(b) => Some(@utf8.decode_lossy(b))
    ReadError => None
  }
}

///|
fn append_file_text(path : String, content : String) -> Bool {
  let pb = @utf8.encode(path)
  let db = @utf8.encode(content)
  ffi_append_file(pb, pb.length(), db, db.length()) == 0
}

///|
fn write_file_text(path : String, content : String) -> Bool {
  let pb = @utf8.encode(path)
  let db = @utf8.encode(content)
  ffi_write_file(pb, pb.length(), db, db.length()) == 0
}

///|
fn read_file_bytes_exact(path : String, max_bytes : Int) -> Bytes? {
  match read_file_outcome(path, max_bytes) {
    ReadOk(b) => Some(b)
    _ => None
  }
}

///|
fn utc_now() -> String {
  let buf = FixedArray::make(64, b'\x00')
  let n = ffi_utc_timestamp(buf, 64)
  if n <= 0 {
    return "1970-01-01T00:00:00Z"
  }
  let exact = FixedArray::make(n, b'\x00')
  for i = 0; i < n; i = i + 1 {
    exact[i] = buf[i]
  }
  @utf8.decode_lossy(Bytes::from_array(exact[:]))
}

///|
fn join_path(base : String, rel : String) -> String {
  if rel.has_prefix("/") {
    return rel
  }
  if base == "" || base == "." {
    return rel
  }
  if base.has_suffix("/") {
    base + rel
  } else {
    base + "/" + rel
  }
}

///|
fn split_nl(s : String) -> Array[String] {
  let raw = @utf8.encode(s)
  let out : Array[String] = []
  let mut start = 0
  for i = 0; i < raw.length(); i = i + 1 {
    if raw[i] == b'\n' {
      if i > start {
        let seg = FixedArray::make(i - start, b'\x00')
        for k = start; k < i; k = k + 1 {
          seg[k - start] = raw[k]
        }
        out.push(@utf8.decode_lossy(Bytes::from_array(seg[:])))
      }
      start = i + 1
    }
  }
  if start < raw.length() {
    let seg = FixedArray::make(raw.length() - start, b'\x00')
    for k = start; k < raw.length(); k = k + 1 {
      seg[k - start] = raw[k]
    }
    out.push(@utf8.decode_lossy(Bytes::from_array(seg[:])))
  }
  out
}

///|
fn walk_repo_files(root : String) -> (Array[String], Int) {
  let cap = 4 * 1024 * 1024
  let buf = FixedArray::make(cap, b'\x00')
  let rb = @utf8.encode(root)
  let n = ffi_walk_files(rb, rb.length(), buf, cap)
  let flags = ffi_last_walk_status()
  if n < 0 {
    return ([], flags | 4)
  }
  if n == 0 {
    return ([], flags)
  }
  let exact = FixedArray::make(n, b'\x00')
  for i = 0; i < n; i = i + 1 {
    exact[i] = buf[i]
  }
  (split_nl(@utf8.decode_lossy(Bytes::from_array(exact[:]))), flags)
}

///|
fn probe_host(root : String) -> (@warden.HostSnapshot, Array[String]) {
  let probe_errors : Array[String] = []
  let stop_flag = ffi_stop_flag_present() == 1
  // F5: the RAM-scratch path comes from host policy, never from the repo.
  let (scratch_path, scratch_configured, scratch_policy_err) = @warden.resolve_scratch_dir(
    @env.get_env_var("SELUNE_WARDEN_SCRATCH_DIR"),
  )
  let mut scratch_probe_error = scratch_policy_err
  let scratch_exists = scratch_probe_error == "" && file_exists(scratch_path)
  if scratch_probe_error == "" && !scratch_exists && scratch_configured {
    scratch_probe_error = "SELUNE_WARDEN_SCRATCH_DIR=" +
      scratch_path +
      " does not exist"
  }
  let scratch_b = @utf8.encode(scratch_path)
  let scratch_device = if scratch_exists {
    let dbuf = FixedArray::make(64, b'\x00')
    let dn = ffi_path_device(scratch_b, scratch_b.length(), dbuf, 64)
    if dn > 0 {
      let exact = FixedArray::make(dn, b'\x00')
      for i = 0; i < dn; i = i + 1 {
        exact[i] = dbuf[i]
      }
      @utf8.decode_lossy(Bytes::from_array(exact[:]))
    } else {
      "unknown"
    }
  } else {
    "absent"
  }
  let scratch_pct = if scratch_exists {
    let v = ffi_fs_used_pct(scratch_b, scratch_b.length())
    if v < 0 {
      probe_errors.push(scratch_path + " statvfs failed")
      scratch_probe_error = scratch_path + " statvfs failed"
      0
    } else {
      v
    }
  } else {
    0
  }
  let tmp_b = @utf8.encode("/tmp")
  let tmp_mib = {
    let v = ffi_fs_used_mib(tmp_b, tmp_b.length())
    if v < 0 {
      probe_errors.push("/tmp statvfs failed")
      0
    } else {
      v
    }
  }
  let shm_b = @utf8.encode("/dev/shm")
  let shm_mib = {
    let v = ffi_fs_used_mib(shm_b, shm_b.length())
    if v < 0 {
      probe_errors.push("/dev/shm statvfs failed")
      0
    } else {
      v
    }
  }
  let rb = @utf8.encode(root)
  let head_buf = FixedArray::make(64, b'\x00')
  let hn = ffi_git_head(rb, rb.length(), head_buf, 64)
  let git_head = if hn > 0 {
    let exact = FixedArray::make(hn, b'\x00')
    for i = 0; i < hn; i = i + 1 {
      exact[i] = head_buf[i]
    }
    @utf8.decode_lossy(Bytes::from_array(exact[:]))
  } else {
    "unknown"
  }
  let wt = ffi_git_worktree_count(rb, rb.length())
  let dirty = ffi_git_dirty_count(rb, rb.length())
  (
    {
      stop_flag_present: stop_flag,
      scratch_used_pct: scratch_pct,
      scratch_path,
      scratch_device,
      scratch_probe_error,
      tmp_used_mib: tmp_mib,
      shm_used_mib: shm_mib,
      worktree_count: wt,
      git_head,
      dirty_count: dirty,
    },
    probe_errors,
  )
}

///|
fn probe_git_branches(root : String) -> (String?, String?) {
  let rb = @utf8.encode(root)
  let cap = 262144
  let b_buf = FixedArray::make(cap, b'\x00')
  let bn = ffi_git_local_branches(rb, rb.length(), b_buf, cap)
  let branches_out : String? = if bn >= 0 {
    let exact = FixedArray::make(bn, b'\x00')
    for i = 0; i < bn; i = i + 1 {
      exact[i] = b_buf[i]
    }
    Some(@utf8.decode_lossy(Bytes::from_array(exact[:])))
  } else {
    None
  }
  let w_buf = FixedArray::make(cap, b'\x00')
  let wn = ffi_git_worktrees_porcelain(rb, rb.length(), w_buf, cap)
  let wt_out : String? = if wn >= 0 {
    let exact = FixedArray::make(wn, b'\x00')
    for i = 0; i < wn; i = i + 1 {
      exact[i] = w_buf[i]
    }
    Some(@utf8.decode_lossy(Bytes::from_array(exact[:])))
  } else {
    None
  }
  (branches_out, wt_out)
}

///|
fn is_scannable_text_path(p : String, cfg : @warden.PolicyConfig) -> Bool {
  if @warden.is_binary_asset_path(p, cfg) {
    return false
  }
  if p.has_prefix("tools/vendor/") {
    return false
  }
  let in_scope_root = p.has_prefix("libs/") ||
    p.has_prefix("skills/") ||
    p.has_prefix("docs/") ||
    p.has_prefix("design/") ||
    p.has_prefix("ffi/") ||
    p.has_prefix("bindings/") ||
    p.has_prefix("openspec/") ||
    p.has_prefix("spec/") ||
    p.has_prefix("proofs/") ||
    p.has_prefix("site/") ||
    p.has_prefix("games/") ||
    p.has_prefix("adapters/") ||
    p.has_prefix("plugins/") ||
    p.has_prefix("schemas/") ||
    p.has_prefix("scripts/") ||
    p.has_prefix("llm-wiki/") ||
    !p.contains("/")
  if !in_scope_root {
    return false
  }
  p.has_suffix(".mbt") ||
  p.has_suffix(".md") ||
  p.has_suffix(".c") ||
  p.has_suffix(".h") ||
  p.has_suffix(".cpp") ||
  p.has_suffix(".hpp") ||
  p.has_suffix(".rs") ||
  p.has_suffix(".hs") ||
  p.has_suffix(".js") ||
  p.has_suffix(".mjs") ||
  p.has_suffix(".ts") ||
  p.has_suffix(".html") ||
  p.has_suffix(".css") ||
  p.has_suffix(".json") ||
  p.has_suffix(".mars") ||
  p.has_suffix(".lean") ||
  p.has_suffix(".qnt") ||
  p.has_suffix(".sh") ||
  p.has_suffix(".toml") ||
  p.has_suffix(".yaml") ||
  p.has_suffix(".yml") ||
  p.has_suffix(".txt") ||
  p.has_suffix(".rhai")
}

///|
fn dirname_of(p : String) -> String {
  let raw = @utf8.encode(p)
  let mut last = -1
  for i = 0; i < raw.length(); i = i + 1 {
    if raw[i] == b'/' {
      last = i
    }
  }
  if last <= 0 {
    return ""
  }
  let seg = FixedArray::make(last, b'\x00')
  for i = 0; i < last; i = i + 1 {
    seg[i] = raw[i]
  }
  @utf8.decode_lossy(Bytes::from_array(seg[:]))
}

///|
fn probe_git_ls_files(root : String, prefix : String) -> Array[String] {
  let cap = 2 * 1024 * 1024
  let buf = FixedArray::make(cap, b'\x00')
  let rb = @utf8.encode(root)
  let pb = @utf8.encode(prefix)
  let n = ffi_git_ls_files(rb, rb.length(), pb, pb.length(), buf, cap)
  if n <= 0 {
    return []
  }
  let exact = FixedArray::make(n, b'\x00')
  for i = 0; i < n; i = i + 1 {
    exact[i] = buf[i]
  }
  split_nl(@utf8.decode_lossy(Bytes::from_array(exact[:])))
}

///|
fn probe_git_is_ignored(root : String, rel : String) -> Bool {
  let rb = @utf8.encode(root)
  let pb = @utf8.encode(rel)
  ffi_git_check_ignore(rb, rb.length(), pb, pb.length()) == 1
}

///|
fn probe_git_structural_head(root : String) -> String {
  let buf = FixedArray::make(128, b'\x00')
  let rb = @utf8.encode(root)
  let n = ffi_git_structural_head(rb, rb.length(), buf, 128)
  if n <= 0 {
    return ""
  }
  let exact = FixedArray::make(n, b'\x00')
  for i = 0; i < n; i = i + 1 {
    exact[i] = buf[i]
  }
  @utf8.decode_lossy(Bytes::from_array(exact[:]))
}

///|
fn probe_git_rev_parse(root : String, rev : String) -> String {
  if rev == "" {
    return ""
  }
  let buf = FixedArray::make(128, b'\x00')
  let rb = @utf8.encode(root)
  let rv = @utf8.encode(rev)
  let n = ffi_git_rev_parse(rb, rb.length(), rv, rv.length(), buf, 128)
  if n <= 0 {
    return ""
  }
  let exact = FixedArray::make(n, b'\x00')
  for i = 0; i < n; i = i + 1 {
    exact[i] = buf[i]
  }
  @utf8.decode_lossy(Bytes::from_array(exact[:]))
}

///|
fn probe_git_default_base_ref(root : String, head_ref : String) -> String {
  let buf = FixedArray::make(128, b'\x00')
  let rb = @utf8.encode(root)
  let hb = @utf8.encode(head_ref)
  let n = ffi_git_default_base_ref(rb, rb.length(), hb, hb.length(), buf, 128)
  if n <= 0 {
    return ""
  }
  let exact = FixedArray::make(n, b'\x00')
  for i = 0; i < n; i = i + 1 {
    exact[i] = buf[i]
  }
  @utf8.decode_lossy(Bytes::from_array(exact[:]))
}

///|
fn probe_git_is_ancestor(root : String, anc : String, desc : String) -> Bool {
  if anc == "" || desc == "" {
    return false
  }
  let rb = @utf8.encode(root)
  let ab = @utf8.encode(anc)
  let db = @utf8.encode(desc)
  ffi_git_is_ancestor(rb, rb.length(), ab, ab.length(), db, db.length()) == 1
}

///|
fn probe_git_diff_names_between_checked(
  root : String,
  rev_a : String,
  rev_b : String,
) -> (Array[String], Bool) {
  if rev_a == "" || rev_b == "" {
    return ([], false)
  }
  let cap = 262144
  let buf = FixedArray::make(cap, b'\x00')
  let rb = @utf8.encode(root)
  let ra = @utf8.encode(rev_a)
  let rbb = @utf8.encode(rev_b)
  let n = ffi_git_diff_names_between(
    rb,
    rb.length(),
    ra,
    ra.length(),
    rbb,
    rbb.length(),
    buf,
    cap,
  )
  if n < 0 {
    return ([], false)
  }
  if n == 0 {
    return ([], true)
  }
  let exact = FixedArray::make(n, b'\x00')
  for i = 0; i < n; i = i + 1 {
    exact[i] = buf[i]
  }
  (split_nl(@utf8.decode_lossy(Bytes::from_array(exact[:]))), true)
}

///|
fn probe_git_changed_paths_range(
  root : String,
  base_ref : String,
  head_ref : String,
  include_dirty : Bool,
) -> (Array[String], Bool) {
  let cap = 262144
  let buf = FixedArray::make(cap, b'\x00')
  let rb = @utf8.encode(root)
  let bb = @utf8.encode(base_ref)
  let hb = @utf8.encode(head_ref)
  let dirty_flag = if include_dirty { 1 } else { 0 }
  let n = ffi_git_changed_paths_range(
    rb,
    rb.length(),
    bb,
    bb.length(),
    hb,
    hb.length(),
    dirty_flag,
    buf,
    cap,
  )
  // n < 0: unknown (git failure / truncation); n == 0: proven empty diff.
  if n < 0 {
    return ([], false)
  }
  if n == 0 {
    return ([], true)
  }
  let exact = FixedArray::make(n, b'\x00')
  for i = 0; i < n; i = i + 1 {
    exact[i] = buf[i]
  }
  // NUL-delimited (`git diff -z`): names are verbatim, never C-quoted.
  (@warden.split_nul_paths(Bytes::from_array(exact[:])), true)
}

///| Probe `git status --porcelain -- games/selunecraft site/play libs/jenevelle`.
/// Fails closed with a synthetic sentinel entry when the git probe itself fails.
fn probe_git_dirty_scqa_paths(root : String) -> Array[String] {
  let cap = 131072
  let buf = FixedArray::make(cap, b'\x00')
  let rb = @utf8.encode(root)
  let n = ffi_git_status_porcelain_scqa(rb, rb.length(), buf, cap)
  if n < 0 {
    return ["<git status probe failed>"]
  }
  if n == 0 {
    return []
  }
  let exact = FixedArray::make(n, b'\x00')
  for i = 0; i < n; i = i + 1 {
    exact[i] = buf[i]
  }
  let raw_lines = split_nl(@utf8.decode_lossy(Bytes::from_array(exact[:])))
  let out : Array[String] = []
  for line in raw_lines {
    let lb = @utf8.encode(line)
    if lb.length() >= 4 {
      let plen = lb.length() - 3
      let pbuf = FixedArray::make(plen, b'\x00')
      for j = 0; j < plen; j = j + 1 {
        pbuf[j] = lb[j + 3]
      }
      let path_str = @utf8.decode_lossy(Bytes::from_array(pbuf[:]))
        .trim()
        .to_owned()
      if path_str != "" {
        out.push(path_str)
      }
    } else {
      let trimmed = line.trim().to_owned()
      if trimmed != "" {
        out.push(trimmed)
      }
    }
  }
  out
}

///|
fn second_segment_dir(rel : String) -> String {
  let raw = @utf8.encode(rel)
  let mut slashes = 0
  for i = 0; i < raw.length(); i = i + 1 {
    if raw[i] == b'/' {
      slashes = slashes + 1
      if slashes == 2 {
        let seg = FixedArray::make(i, b'\x00')
        for k = 0; k < i; k = k + 1 {
          seg[k] = raw[k]
        }
        return @utf8.decode_lossy(Bytes::from_array(seg[:]))
      }
    }
  }
  ""
}

///|
fn run_live_tick(
  root : String,
  log_path : String,
  scope : String,
  strict : Bool,
  release_cut : Bool,
  diff_base : String,
  diff_head : String,
  include_dirty : Bool,
  verify_quint_head : Bool,
  coord_plan_arg : String,
  coord_now_arg : Int64,
  disabled_pack_checks : Array[(String, String, String)],
) -> @warden.TickReport {
  let reg = @warden.WardenCheckRegistry::default_registry()
  let disabled_by_pack : Map[String, Array[(String, String)]] = Map([])
  for item in disabled_pack_checks {
    let (pack_name, check_id, reason) = item
    match disabled_by_pack.get(pack_name) {
      Some(arr) => arr.push((check_id, reason))
      None => disabled_by_pack[pack_name] = [(check_id, reason)]
    }
  }
  let get_disabled = fn(pack_name : String) -> Array[(String, String)] {
    match disabled_by_pack.get(pack_name) {
      Some(arr) => arr
      None => []
    }
  }
  let pack_configs : Array[@warden.PackConfig] = match scope {
    "crypto" =>
      [
        {
          name: "core",
          enabled: true,
          disabled_checks: get_disabled("core"),
        },
        {
          name: "crypto",
          enabled: true,
          disabled_checks: get_disabled("crypto"),
        },
        {
          name: "selune-product",
          enabled: false,
          disabled_checks: get_disabled("selune-product"),
        },
        {
          name: "silverfire",
          enabled: false,
          disabled_checks: get_disabled("silverfire"),
        },
      ]
    "project" =>
      [
        {
          name: "core",
          enabled: true,
          disabled_checks: get_disabled("core"),
        },
        {
          name: "crypto",
          enabled: false,
          disabled_checks: get_disabled("crypto"),
        },
        {
          name: "selune-product",
          enabled: false,
          disabled_checks: get_disabled("selune-product"),
        },
        {
          name: "silverfire",
          enabled: false,
          disabled_checks: get_disabled("silverfire"),
        },
      ]
    _ =>
      [
        {
          name: "core",
          enabled: true,
          disabled_checks: get_disabled("core"),
        },
        {
          name: "crypto",
          enabled: true,
          disabled_checks: get_disabled("crypto"),
        },
        {
          name: "selune-product",
          enabled: true,
          disabled_checks: get_disabled("selune-product"),
        },
        {
          name: "silverfire",
          enabled: true,
          disabled_checks: get_disabled("silverfire"),
        },
      ]
  }
  let resolved_plan = match reg.resolve_active_checks(pack_configs) {
    Ok(p) => p
    Err(e) => {
      println("[warden] ERROR: registry resolution failed (Q09-02): " + e.to_string())
      ffi_exit(2)
      // unreachable
      { enabled_packs: ["core"], active_checks: [], skipped_checks: [] }
    }
  }
  let recorder = @warden.TickExecutionRecorder::new(reg, resolved_plan)
  let skipped_ids : Map[String, Bool] = Map([])
  for sk in resolved_plan.skipped_checks {
    skipped_ids[sk.id] = true
  }
  let cfg = @warden.PolicyConfig::default()
  let crypto_only = scope == "crypto"
  let (files, walk_flags) = walk_repo_files(root)
  let (host, host_probe_errors) = probe_host(root)
  let findings : Array[@warden.Finding] = []
  let truncated_reads : Array[String] = []
  let failed_reads : Array[String] = []
  let max_read_bytes = 16 * 1024 * 1024

  // 1. Host safety + stale local git branch guard WD-GIT-001 (skipped in --scope crypto)
  let host_check_ids : Array[String] = [
    "WD-HOST-STOP",
    "WD-HOST-SCRATCH",
    "WD-HOST-TMP",
    "WD-HOST-SHM",
    "WD-HOST-WT",
  ]
  if !crypto_only {
    for f in @warden.check_host_safety(host, cfg) {
      findings.push(f)
    }
    for hid in host_check_ids {
      recorder.record_executed(hid)
    }
    match probe_git_branches(root) {
      (Some(branches_txt), Some(wt_txt)) => {
        for f in @warden.check_stale_branches_from_git_outputs(
          branches_txt,
          wt_txt,
        ) {
          findings.push(f)
        }
        recorder.record_executed("WD-GIT-001")
      }
      _ =>
        if file_exists(join_path(root, ".git")) {
          host_probe_errors.push("git branch/worktree probe failed")
          recorder.record_skipped("WD-GIT-001", "git branch/worktree probe failed")
        } else {
          recorder.record_skipped("WD-GIT-001", "no .git directory at target root")
        }
    }
  } else {
    for hid in host_check_ids {
      recorder.record_skipped(hid, "scope=crypto skips host telemetry checks")
    }
    recorder.record_skipped("WD-GIT-001", "scope=crypto skips host/git branch checks")
  }

  // 2. Zero-Python check (`WD-PY-001`, active in selune-product pack).
  if recorder.is_active("WD-PY-001") {
    for f in @warden.check_zero_python(files, cfg) {
      findings.push(f)
    }
    recorder.record_executed("WD-PY-001")
  }

  // 3. Attribution leak scan + MARS 64-hex pin / vacuity + .mbti staleness
  //    + SIM-5 crypto API safety + SIM-6 receipt collection
  let hash_cache : Map[String, String] = Map([])
  let mars_pinned_hashes : Map[String, String] = Map([])
  let pkg_latest_mbt : Map[String, (String, Int64)] = Map([])
  let pkg_mbti_mtime : Map[String, (String, Int64)] = Map([])
  let receipt_entries : Array[@warden.ReceiptEntry] = []
  let attr_high_evidences : Array[String] = []
  let mut mars_pins_total = 0
  let mut mars_pins_verified = 0
  let mut cag004_inspected = 0
  let mut api001_inspected = 0
  let mut err001_inspected = 0
  let mut mars_inspected = 0
  let mut attr_inspected = 0

  for rel in files {
    if rel.has_prefix("libs/") &&
      rel.has_suffix(".mbt") &&
      !rel.has_suffix("_test.mbt") &&
      !rel.has_suffix("_wbtest.mbt") {
      if !crypto_only {
        let dir = dirname_of(rel)
        let mt = file_mtime(join_path(root, rel))
        match pkg_latest_mbt.get(dir) {
          None => pkg_latest_mbt[dir] = (rel, mt)
          Some((_, prev_mt)) =>
            if mt > prev_mt {
              pkg_latest_mbt[dir] = (rel, mt)
            }
        }
      }
      if rel.has_prefix("libs/crypto_") {
        match
          read_file_text_checked(
            join_path(root, rel),
            rel,
            max_read_bytes,
            truncated_reads,
            failed_reads,
          ) {
          None => ()
          Some(src) => {
            cag004_inspected = cag004_inspected + 1
            for f in @warden.check_crypto_unsafe_api(rel, src) {
              findings.push(f)
            }
            api001_inspected = api001_inspected + 1
            for f in @warden.check_negative_crypto_api(rel, src) {
              findings.push(f)
            }
            err001_inspected = err001_inspected + 1
            for f in @warden.check_error_discard_and_shell_loops(rel, src) {
              findings.push(f)
            }
          }
        }
      }
    } else if !crypto_only &&
      rel.has_prefix("libs/") &&
      rel.has_suffix("/pkg.generated.mbti") {
      let dir = dirname_of(rel)
      let mt = file_mtime(join_path(root, rel))
      pkg_mbti_mtime[dir] = (rel, mt)
    }

    if @warden.is_openspec_receipt_path(rel) {
      let full_rcpt = join_path(root, rel)
      let rcpt_exists = file_exists(full_rcpt)
      let rcpt_txt = if rcpt_exists {
        match
          read_file_text_checked(
            full_rcpt,
            rel,
            max_read_bytes,
            truncated_reads,
            failed_reads,
          ) {
          Some(s) => s
          None => ""
        }
      } else {
        ""
      }
      receipt_entries.push({
        path: rel,
        exists: rcpt_exists,
        content: rcpt_txt,
      })
    }

    if rel.has_suffix(".mars") && !rel.has_prefix("mars-next/") {
      match
        read_file_text_checked(
          join_path(root, rel),
          rel,
          max_read_bytes,
          truncated_reads,
          failed_reads,
        ) {
        None => ()
        Some(content) => {
          let sum = @warden.parse_mars_file(rel, content)
          let actual : Map[String, String] = Map([])
          for pin in sum.pins {
            let target_rel = pin.resolved_target
            if @warden.is_exact_sha256_lower_hex(pin.expected_sha256) {
              match mars_pinned_hashes.get(target_rel) {
                None => mars_pinned_hashes[target_rel] = pin.expected_sha256
                Some(_) => ()
              }
            }
            match hash_cache.get(target_rel) {
              Some(h) => actual[target_rel] = h
              None => {
                let full_target = join_path(root, target_rel)
                if file_exists(full_target) {
                  match read_file_outcome(full_target, max_read_bytes) {
                    ReadOk(raw_bytes) => {
                      let h = @warden.sha256_hex(raw_bytes)
                      hash_cache[target_rel] = h
                      actual[target_rel] = h
                    }
                    ReadTruncated(raw_bytes) => {
                      truncated_reads.push(target_rel)
                      let h = @warden.sha256_hex(raw_bytes)
                      hash_cache[target_rel] = h
                      actual[target_rel] = h
                    }
                    ReadError => failed_reads.push(target_rel)
                  }
                }
              }
            }
          }
          for pin in sum.pins {
            if pin.symbol != "x-input.sha256:historical" ||
              actual.get(pin.resolved_target) is Some(_) {
              mars_pins_total = mars_pins_total + 1
            }
          }
          mars_pins_verified = mars_pins_verified +
            @warden.count_verified_mars_pins(sum, actual)
          mars_inspected = mars_inspected + 1
          for f in @warden.evaluate_mars_checks(sum, actual) {
            findings.push(f)
          }
        }
      }
    }

    if (recorder.is_active("WD-ATTR-001") || recorder.is_active("WD-ATTR-002")) &&
      is_scannable_text_path(rel, cfg) {
      match
        read_file_text_checked(
          join_path(root, rel),
          rel,
          max_read_bytes,
          truncated_reads,
          failed_reads,
        ) {
        None => ()
        Some(txt) => {
          attr_inspected = attr_inspected + 1
          let af = @warden.check_ai_attribution_lines(rel, txt, cfg)
          for f in af {
            if f.severity == @warden.Severity::Critical {
              findings.push(f)
            } else {
              attr_high_evidences.push(f.evidence)
            }
          }
        }
      }
    }
  }

  // Record MARS, crypto-API, and core attribution scan handlers strictly from actual
  // inspected target counts (zero targets -> skipped with "no-applicable-inputs", W2-08).
  recorder.record_conditional("WD-MARS-001", mars_inspected)
  recorder.record_conditional("WD-MARS-002", mars_inspected)
  recorder.record_conditional("WD-MARS-003", mars_inspected)
  recorder.record_conditional("WD-CAG-004", cag004_inspected)
  recorder.record_conditional("WD-ATTR-001", attr_inspected)
  recorder.record_conditional("WD-ATTR-002", attr_inspected)

  if attr_high_evidences.length() > 0 {
    // Sort deterministically so evidence listing is order-independent
    let sorted_ev : Array[String] = []
    for e in attr_high_evidences {
      sorted_ev.push(e)
    }
    for i = 1; i < sorted_ev.length(); i = i + 1 {
      let key = sorted_ev[i]
      let mut j = i - 1
      while j >= 0 && sorted_ev[j] > key {
        sorted_ev[j + 1] = sorted_ev[j]
        j = j - 1
      }
      sorted_ev[j + 1] = key
    }
    let sb = StringBuilder()
    sb.write_string(sorted_ev.length().to_string())
    sb.write_string(" file(s): ")
    let lim = if sorted_ev.length() > 24 { 24 } else { sorted_ev.length() }
    for i = 0; i < lim; i = i + 1 {
      if i > 0 {
        sb.write_string(", ")
      }
      sb.write_string(sorted_ev[i])
    }
    if sorted_ev.length() > lim {
      sb.write_string(" (+")
      sb.write_string((sorted_ev.length() - lim).to_string())
      sb.write_string(" more)")
    }
    findings.push({
      id: "WD-ATTR-002",
      category: "ai-attribution",
      severity: @warden.Severity::High,
      title: "Disallowed model/brand attribution tokens detected across repository files",
      evidence: sb.to_string(),
      remediation: "Scrub model/brand seat tokens into neutral engineering role IDs before commit.",
    })
  }

  // 4a. .mbti staleness (skipped in --scope crypto)
  let mut mbti_inspected = 0
  if !crypto_only {
    let pairs : Array[@warden.MtimePair] = []
    pkg_mbti_mtime.each(fn(dir, mbti_pair) {
      let (mbti_rel, mbti_mt) = mbti_pair
      match pkg_latest_mbt.get(dir) {
        None => ()
        Some((src_rel, src_mt)) => {
          mbti_inspected = mbti_inspected + 1
          if src_mt > mbti_mt + 2L {
            pairs.push({
              source_path: src_rel,
              source_mtime: src_mt,
              derived_path: mbti_rel,
              derived_mtime: mbti_mt,
              label: "mbti",
            })
          }
        }
      }
    })
    for f in @warden.check_mtime_staleness(pairs) {
      findings.push(f)
    }
    recorder.record_conditional("WD-MBTI-001", mbti_inspected)
  } else {
    recorder.record_skipped(
      "WD-MBTI-001",
      "scope=crypto skips .mbti mtime staleness check",
    )
  }

  // 4b. Content-digest formal proof-mirror parity check (B2: mtime-independent SHA-256).
  // Checks embedded mirror digest markers first, then release-manifest.json production_sources,
  // then MARS pins so editing a source and running `touch` on the mirror ALWAYS raises HIGH.
  let manifest_rel = "libs/formal_bridge/fixtures/release-manifest.json"
  let manifest_full = join_path(root, manifest_rel)
  let manifest_pins : Map[String, String] = if file_exists(manifest_full) {
    match
      read_file_text_checked(
        manifest_full,
        manifest_rel,
        max_read_bytes,
        truncated_reads,
        failed_reads,
      ) {
      Some(txt) => @warden.extract_manifest_production_pins(txt)
      None => Map([])
    }
  } else {
    Map([])
  }

  let mirror_checks = @warden.default_mirror_registry()
  let mirror_pairs : Array[@warden.MirrorDigestPair] = []
  for mc in mirror_checks {
    let (src_rel, mir_rel) = mc
    let src_full = join_path(root, src_rel)
    if !file_exists(src_full) {
      continue
    }
    let is_coord_fence_pair = src_rel ==
      "libs/crypto_execution/coordinator.mbt" &&
      mir_rel == "proofs/crypto/crypto_kernels.mbt"
    let mut src_content = ""
    let src_sha = match hash_cache.get(src_rel) {
      Some(h) => {
        if is_coord_fence_pair {
          match
            read_file_text_checked(
              src_full,
              src_rel,
              max_read_bytes,
              truncated_reads,
              failed_reads,
            ) {
            Some(s) => src_content = s
            None => ()
          }
        }
        h
      }
      None =>
        match read_file_outcome(src_full, max_read_bytes) {
          ReadOk(raw_bytes) => {
            if is_coord_fence_pair {
              src_content = @utf8.decode_lossy(raw_bytes[:])
            }
            let h = @warden.sha256_hex(raw_bytes)
            hash_cache[src_rel] = h
            h
          }
          ReadTruncated(raw_bytes) => {
            truncated_reads.push(src_rel)
            if is_coord_fence_pair {
              src_content = @utf8.decode_lossy(raw_bytes[:])
            }
            let h = @warden.sha256_hex(raw_bytes)
            hash_cache[src_rel] = h
            h
          }
          ReadError => {
            failed_reads.push(src_rel)
            ""
          }
        }
    }
    let mir_full = join_path(root, mir_rel)
    let mir_exists = file_exists(mir_full)
    let mir_content = if mir_exists {
      match
        read_file_text_checked(
          mir_full,
          mir_rel,
          max_read_bytes,
          truncated_reads,
          failed_reads,
        ) {
        Some(s) => s
        None => ""
      }
    } else {
      ""
    }
    let (exp_sha, origin) = match
      @warden.extract_mirror_header_sha256(mir_content, src_rel) {
      Some(h) => (h, "mirror-header")
      None =>
        match manifest_pins.get(src_rel) {
          Some(h) => (h, "release-manifest.json")
          None =>
            match mars_pinned_hashes.get(src_rel) {
              Some(h) => (h, "obligations.mars")
              None => ("", "unpinned")
            }
        }
    }
    if is_coord_fence_pair && mir_exists {
      if origin == "unpinned" {
        let (guard_prod_sha, guard_proof_sha) = @warden.compute_coordinator_fence_guard_digests(
          src_content,
          mir_content,
        )
        mirror_pairs.push({
          source_path: src_rel,
          source_sha256: guard_prod_sha,
          mirror_path: mir_rel,
          mirror_exists: mir_exists,
          expected_source_sha256: guard_proof_sha,
          pin_origin: "extracted-guard-body",
        })
      } else {
        mirror_pairs.push({
          source_path: src_rel,
          source_sha256: src_sha,
          mirror_path: mir_rel,
          mirror_exists: mir_exists,
          expected_source_sha256: exp_sha,
          pin_origin: origin,
        })
        for f in @warden.check_coordinator_fence_mirror_parity(
          src_content,
          mir_content,
        ) {
          findings.push(f)
        }
      }
    } else {
      mirror_pairs.push({
        source_path: src_rel,
        source_sha256: src_sha,
        mirror_path: mir_rel,
        mirror_exists: mir_exists,
        expected_source_sha256: exp_sha,
        pin_origin: origin,
      })
    }
  }
  let mirror_digests_total = mirror_pairs.length()
  let mirror_digests_verified = @warden.count_verified_mirror_digests(
    mirror_pairs,
  )
  for f in @warden.check_mirror_digest_parity(mirror_pairs) {
    findings.push(f)
  }
  // WD-DRIFT-001 and WD-STALE-001 are recorded after step 8a proof-scope scan completes
  // so both mirror_pairs and proof_scope_files are reflected accurately (W2-08).

  // 5. Permanent 36-gate cryptographic hard-gate checklist presence & completeness (CAG-01..CAG-36)
  //    + WD-CAG-005 receipt-presence gate (silverfire_evidence_paths JSON & receipt_paths)
  let cag_json_rel = "docs/crypto-assurance/crypto-hard-gate-checklist.json"
  let cag_json_path = join_path(root, cag_json_rel)
  let cag_md_path = join_path(
    root,
    "docs/crypto-assurance/CRYPTO-AUDIT-CHECKLIST.md",
  )
  let cag_json_exists = file_exists(cag_json_path)
  let cag_md_exists = file_exists(cag_md_path)
  let cag_json_content = if cag_json_exists {
    match
      read_file_text_checked(
        cag_json_path,
        cag_json_rel,
        max_read_bytes,
        truncated_reads,
        failed_reads,
      ) {
      Some(s) => s
      None => ""
    }
  } else {
    ""
  }
  let cag_ids_present = if cag_json_exists {
    @warden.count_checklist_valid_ids(cag_json_content)
  } else {
    0
  }
  for f in @warden.check_crypto_checklist(
    cag_json_exists,
    cag_md_exists,
    cag_json_content,
  ) {
    findings.push(f)
  }
  if recorder.is_active("WD-CAG-001") {
    recorder.record_executed("WD-CAG-001")
  }
  if recorder.is_active("WD-CAG-002") {
    recorder.record_executed("WD-CAG-002")
  }
  recorder.record_conditional(
    "WD-CAG-003",
    if cag_json_exists { 1 } else { 0 },
  )
  let cag_receipt_refs = if cag_json_exists {
    @warden.extract_checklist_receipt_refs(cag_json_content)
  } else {
    []
  }
  let cag_receipt_files : Map[String, @warden.ReceiptEntry] = Map([])
  for r in cag_receipt_refs {
    match cag_receipt_files.get(r.path) {
      Some(_) => ()
      None => {
        let full_r = join_path(root, r.path)
        let r_exists = file_exists(full_r)
        let r_txt = if r_exists {
          match
            read_file_text_checked(
              full_r,
              r.path,
              max_read_bytes,
              truncated_reads,
              failed_reads,
            ) {
            Some(s) => s
            None => ""
          }
        } else {
          ""
        }
        cag_receipt_files[r.path] = {
          path: r.path,
          exists: r_exists,
          content: r_txt,
        }
      }
    }
  }
  let (cag_receipts_verified, cag_receipts_total) = @warden.count_verified_checklist_receipts(
    cag_receipt_refs,
    cag_receipt_files,
  )
  for f in @warden.check_checklist_receipt_presence(
    cag_receipt_refs,
    cag_receipt_files,
  ) {
    findings.push(f)
  }
  recorder.record_conditional("WD-CAG-005", cag_receipt_refs.length())

  // 5b. SF-01 (`WD-CAG-006`) + `WD-ARENA-001` on RFC 6979 CT & guarded workspace sources
  let mut cag006_inspected = 0
  let mut arena001_inspected = 0
  let rfc6979_ct_targets : Array[String] = [
    "libs/crypto_ffi/csrc/mbcrypto.c",
    "libs/crypto_field/secret_rfc6979.mbt",
    "libs/crypto_wasm_signer/hedged_nonce.mbt",
  ]
  for ct_rel in rfc6979_ct_targets {
    let ct_full = join_path(root, ct_rel)
    if file_exists(ct_full) {
      match
        read_file_text_checked(
          ct_full,
          ct_rel,
          max_read_bytes,
          truncated_reads,
          failed_reads,
        ) {
        None => ()
        Some(ct_src) => {
          cag006_inspected = cag006_inspected + 1
          for f in @warden.check_rfc6979_ct_hygiene(ct_rel, ct_src) {
            findings.push(f)
          }
          if ct_rel == "libs/crypto_ffi/csrc/mbcrypto.c" {
            arena001_inspected = arena001_inspected + 1
            for f in @warden.check_secret_workspace_stack_escape(ct_rel, ct_src) {
              findings.push(f)
            }
          }
        }
      }
    }
  }

  // 5c. Permanent formalism-hardening gates (`WD-API-001`, `WD-ERR-001`, `WD-ARENA-001`)
  //     for non-`.mbt` surfaces (`.mbti`, C stubs/headers, Makefiles)
  let neg_mbti_rel = "libs/crypto_ffi/pkg.generated.mbti"
  let neg_mbti_full = join_path(root, neg_mbti_rel)
  if file_exists(neg_mbti_full) {
    match
      read_file_text_checked(
        neg_mbti_full,
        neg_mbti_rel,
        max_read_bytes,
        truncated_reads,
        failed_reads,
      ) {
      None => ()
      Some(mbti_src) => {
        api001_inspected = api001_inspected + 1
        for f in @warden.check_negative_crypto_api(neg_mbti_rel, mbti_src) {
          findings.push(f)
        }
      }
    }
  }

  let err_extra_targets : Array[String] = [
    "libs/crypto_custody/custody_fs_stub.c",
    "libs/crypto_jasmin/Makefile",
  ]
  for err_rel in err_extra_targets {
    let err_full = join_path(root, err_rel)
    if file_exists(err_full) {
      match
        read_file_text_checked(
          err_full,
          err_rel,
          max_read_bytes,
          truncated_reads,
          failed_reads,
        ) {
        None => ()
        Some(err_src) => {
          err001_inspected = err001_inspected + 1
          for f in @warden.check_error_discard_and_shell_loops(err_rel, err_src) {
            findings.push(f)
          }
        }
      }
    }
  }

  let mbcrypto_h_rel = "libs/crypto_ffi/csrc/mbcrypto.h"
  let mbcrypto_h_full = join_path(root, mbcrypto_h_rel)
  if file_exists(mbcrypto_h_full) {
    match
      read_file_text_checked(
        mbcrypto_h_full,
        mbcrypto_h_rel,
        max_read_bytes,
        truncated_reads,
        failed_reads,
      ) {
      None => ()
      Some(hdr_src) => {
        arena001_inspected = arena001_inspected + 1
        for f in @warden.check_secret_workspace_stack_escape(
          mbcrypto_h_rel,
          hdr_src,
        ) {
          findings.push(f)
        }
      }
    }
  }
  recorder.record_conditional("WD-CAG-006", cag006_inspected)
  recorder.record_conditional("WD-API-001", api001_inspected)
  recorder.record_conditional("WD-ERR-001", err001_inspected)
  recorder.record_conditional("WD-ARENA-001", arena001_inspected)

  // 6. SIM-6 (`WD-RCPT-001`): OpenSpec JSON receipt integrity check. A root
  //    with no openspec/changes/ (or, under --scope project, no change folder
  //    with a receipts/ directory) has no subject; the Selune tree always has one.
  let rcpt_selune_tree = file_exists(join_path(root, "libs/warden"))
  let rcpt_changes_dir = file_exists(join_path(root, "openspec/changes"))
  let mut rcpt_dir_count = 0
  for name in @warden.openspec_change_names(files) {
    if file_exists(join_path(root, "openspec/changes/" + name + "/receipts")) {
      rcpt_dir_count = rcpt_dir_count + 1
    }
  }
  let rcpt_has_subject = receipt_entries.length() > 0 ||
    rcpt_selune_tree ||
    (rcpt_changes_dir && !(scope == "project" && rcpt_dir_count == 0))
  for f in @warden.check_receipt_integrity_scoped(
    receipt_entries, scope, rcpt_selune_tree, rcpt_changes_dir, rcpt_dir_count,
  ) {
    findings.push(f)
  }
  recorder.record_conditional(
    "WD-RCPT-001",
    if rcpt_has_subject { 1 } else { 0 },
  )

  // 7. SIM-4 (`WD-ABI-001`): Silverfire SF_ABI_VERSION & SFMT_MAGIC cross-surface parity
  let abi_specs : Array[(String, String)] = [
    ("ffi/c/include/silverfire.h", "abi_version"),
    ("libs/silverfire_mt/types.mbt", "sfmt_magic"),
    ("ffi/c/src/silverfire_client.c", "sfmt_magic"),
    ("libs/silverfire_mt_web/types.mbt", "sfmt_magic"),
    ("libs/silverfire_mt_web/host/sfmt_codec.mjs", "sfmt_magic"),
    ("bindings/rust/silverfire-sys/src/lib.rs", "abi_version"),
    ("bindings/ts/index.mjs", "abi_version"),
    ("bindings/haskell/src/Silverfire/Cardano/Cip49.hs", "abi_version"),
  ]
  let abi_surfaces : Array[@warden.AbiSurface] = []
  for spec in abi_specs {
    let (surf_rel, surf_kind) = spec
    let surf_full = join_path(root, surf_rel)
    let surf_exists = file_exists(surf_full)
    let surf_content = if surf_exists {
      match
        read_file_text_checked(
          surf_full,
          surf_rel,
          max_read_bytes,
          truncated_reads,
          failed_reads,
        ) {
        Some(s) => s
        None => ""
      }
    } else {
      ""
    }
    abi_surfaces.push({
      path: surf_rel,
      kind: surf_kind,
      exists: surf_exists,
      content: surf_content,
    })
  }
  for f in @warden.check_abi_parity(abi_surfaces) {
    findings.push(f)
  }
  if recorder.is_active("WD-ABI-001") {
    recorder.record_executed("WD-ABI-001")
  }

  // 8. V032-H-039..041 & V032-H-043..046 Permanent Formalism Pipeline Automation Gates
  // 8a. V032-H-039: Proof-mirror auto-registration & normalized body-token parity (WD-DRIFT-001)
  let moon_pkg_contents : Map[String, String] = Map([])
  let mars_ledgers : Map[String, String] = Map([])
  let manifest_files : Array[@warden.ManifestFileInput] = []
  let crypto_pkgs_set : Map[String, Bool] = Map([])
  let libs_pkgs_set : Map[String, Bool] = Map([])
  let existing_paths : Map[String, Bool] = Map([])
  let manifest_repo_files : Map[String, String] = Map([])
  let manual_docs : Map[String, String] = Map([])

  for rel in files {
    existing_paths[rel] = true
    let mut d = dirname_of(rel)
    while d != "" {
      existing_paths[d] = true
      d = dirname_of(d)
    }
    if rel.has_prefix("libs/") {
      let top_pkg = second_segment_dir(rel)
      if top_pkg != "" {
        libs_pkgs_set[top_pkg] = true
        if top_pkg.has_prefix("libs/crypto_") ||
          top_pkg == "libs/silverfire_mt" ||
          top_pkg == "libs/silverfire_mt_web" {
          crypto_pkgs_set[top_pkg] = true
        }
      }
    }
    if (rel.has_prefix("proofs/") || rel.has_prefix("libs/")) &&
      rel.has_suffix("/moon.pkg") {
      match
        read_file_text_checked(
          join_path(root, rel),
          rel,
          max_read_bytes,
          truncated_reads,
          failed_reads,
        ) {
        Some(txt) => moon_pkg_contents[dirname_of(rel)] = txt
        None => ()
      }
    }
    if rel.has_suffix(".mars") && !rel.has_prefix("mars-next/") {
      match
        read_file_text_checked(
          join_path(root, rel),
          rel,
          max_read_bytes,
          truncated_reads,
          failed_reads,
        ) {
        Some(txt) => mars_ledgers[rel] = txt
        None => ()
      }
    }
    if rel.has_prefix("docs/crypto-assurance/primitive-manifests/") &&
      rel.has_suffix(".json") &&
      rel != "docs/crypto-assurance/primitive-manifests/schema.json" &&
      !rel.contains("permanent-boundaries-") &&
      !rel.contains("rc-metrics-lock-") {
      match
        read_file_text_checked(
          join_path(root, rel),
          rel,
          max_read_bytes,
          truncated_reads,
          failed_reads,
        ) {
        Some(txt) => manifest_files.push({ path: rel, content: txt })
        None => ()
      }
    }
    if (
        rel.has_prefix("libs/crypto_") ||
        rel.has_prefix("libs/silverfire_mt/")
      ) &&
      (
        rel.has_suffix(".mbt") ||
        rel.has_suffix(".mbti") ||
        rel.has_suffix(".c") ||
        rel.has_suffix(".h") ||
        rel.has_suffix("/Makefile")
      ) &&
      !rel.has_suffix("_test.mbt") &&
      !rel.has_suffix("_wbtest.mbt") {
      match
        read_file_text_checked(
          join_path(root, rel),
          rel,
          max_read_bytes,
          truncated_reads,
          failed_reads,
        ) {
        Some(txt) => manifest_repo_files[rel] = txt
        None => ()
      }
    }
    if !crypto_only &&
      rel.has_prefix("docs/silverfire-manual/") &&
      rel.has_suffix(".md") {
      match
        read_file_text_checked(
          join_path(root, rel),
          rel,
          max_read_bytes,
          truncated_reads,
          failed_reads,
        ) {
        Some(txt) => manual_docs[rel] = txt
        None => ()
      }
    }
  }

  let proof_scope_files : Array[@warden.ProofScopeFile] = []
  let prod_sources : Map[String, String] = Map([])
  for rel in files {
    if !rel.has_suffix(".mbt") ||
      rel.has_suffix("_test.mbt") ||
      rel.has_suffix("_wbtest.mbt") {
      continue
    }
    let dir = dirname_of(rel)
    let pkg_txt = match moon_pkg_contents.get(dir) {
      Some(t) => t
      None => ""
    }
    let in_proof_scope = rel.has_prefix("proofs/") ||
      dir.has_suffix("/kernels") ||
      @warden.moon_pkg_is_proof_enabled(pkg_txt)
    if in_proof_scope {
      match
        read_file_text_checked(
          join_path(root, rel),
          rel,
          max_read_bytes,
          truncated_reads,
          failed_reads,
        ) {
        None => ()
        Some(ptxt) => {
          let pf : @warden.ProofScopeFile = {
            path: rel,
            content: ptxt,
            pkg_moon_pkg: pkg_txt,
          }
          let disc = @warden.discover_proof_scope(pf)
          for bm in disc.fn_mirrors {
            match prod_sources.get(bm.prod_path) {
              Some(_) => ()
              None => {
                let fp = join_path(root, bm.prod_path)
                if file_exists(fp) {
                  match
                    read_file_text_checked(
                      fp,
                      bm.prod_path,
                      max_read_bytes,
                      truncated_reads,
                      failed_reads,
                    ) {
                    Some(s) => prod_sources[bm.prod_path] = s
                    None => ()
                  }
                }
              }
            }
          }
          // R1-21: Also collect EVERY discovered file-level MIRROR_SOURCE_SHA256 target
          for fm in disc.file_mirrors {
            let prod_p = fm.0
            if prod_p == "" {
              continue
            }
            match prod_sources.get(prod_p) {
              Some(_) => ()
              None => {
                let fp = join_path(root, prod_p)
                if file_exists(fp) {
                  match
                    read_file_text_checked(
                      fp,
                      prod_p,
                      max_read_bytes,
                      truncated_reads,
                      failed_reads,
                    ) {
                    Some(s) => prod_sources[prod_p] = s
                    None => ()
                  }
                }
              }
            }
          }
          proof_scope_files.push(pf)
        }
      }
    }
  }
  for f in @warden.check_proof_mirror_auto_registration(
    proof_scope_files,
    prod_sources,
  ) {
    findings.push(f)
  }
  recorder.record_conditional(
    "WD-DRIFT-001",
    mirror_pairs.length() + proof_scope_files.length(),
  )
  recorder.record_conditional(
    "WD-STALE-001",
    mirror_pairs.length() + mbti_inspected,
  )

  // 8b. V032-H-040: Versioned primitive manifests & manifest-driven invariants
  let schema_rel = "docs/crypto-assurance/primitive-manifests/schema.json"
  let schema_full = join_path(root, schema_rel)
  let schema_exists = file_exists(schema_full)
  let schema_content = if schema_exists {
    match
      read_file_text_checked(
        schema_full,
        schema_rel,
        max_read_bytes,
        truncated_reads,
        failed_reads,
      ) {
      Some(s) => s
      None => ""
    }
  } else {
    ""
  }
  let crypto_pkgs_arr : Array[String] = []
  crypto_pkgs_set.each(fn(k, _) { crypto_pkgs_arr.push(k) })
  for f in @warden.check_primitive_manifests_and_invariants(
    schema_exists,
    schema_content,
    manifest_files,
    crypto_pkgs_arr,
    manifest_repo_files,
  ) {
    findings.push(f)
  }
  if recorder.is_active("WD-MANIFEST-001") {
    recorder.record_executed("WD-MANIFEST-001")
  }

  // 8c. V032-H-041: Bounded protocol controls Quint receipt (WD-QUINT-001, R1-22)
  let effective_head_ref = if diff_head == "" { "HEAD" } else { diff_head }
  let live_head_sha = probe_git_rev_parse(root, effective_head_ref + "^{commit}")
  let live_tree_sha = probe_git_rev_parse(root, effective_head_ref + "^{tree}")
  let effective_base_ref = if diff_base == "" {
    probe_git_default_base_ref(root, effective_head_ref)
  } else {
    diff_base
  }
  let live_base_sha = probe_git_rev_parse(root, effective_base_ref + "^{commit}")

  let quint_rcpt_rel = "receipts/quint-controls-v032.json"
  let quint_rcpt_full = join_path(root, quint_rcpt_rel)
  let quint_rcpt_exists = file_exists(quint_rcpt_full)
  let quint_rcpt_txt = if quint_rcpt_exists {
    match
      read_file_text_checked(
        quint_rcpt_full,
        quint_rcpt_rel,
        max_read_bytes,
        truncated_reads,
        failed_reads,
      ) {
      Some(s) => s
      None => ""
    }
  } else {
    ""
  }
  let quint_model_hashes : Map[String, String] = Map([])
  for qm in [
    "spec/CustodyWalAnchor.qnt",
    "spec/VaultSplitFfiProtocol.qnt",
    "models/quint/silverfire_multicore.qnt",
    "models/quint/silverfire_multicore_mutants/mtm1_dup_or_poison_commit.qnt",
    "models/quint/silverfire_multicore_mutants/mtm2_accept_stale_epoch.qnt",
    "models/quint/silverfire_multicore_mutants/mtm3_return_before_reap.qnt",
    "models/quint/silverfire_multicore_mutants/mtm4_worker_dead_fake_reject.qnt",
    "models/quint/silverfire_multicore_mutants/mtm5_completion_order_merge.qnt",
    "models/quint/silverfire_multicore_mutants/mtm6_dispatch_secret_to_worker.qnt",
    "models/quint/silverfire_multicore_mutants/mtm7_skip_parent_reverify.qnt",
    "models/quint/silverfire_multicore_mutants/mtm8_skip_reap_retry.qnt",
  ] {
    let qfull = join_path(root, qm)
    if file_exists(qfull) {
      match read_file_outcome(qfull, max_read_bytes) {
        ReadOk(b) => quint_model_hashes[qm] = @warden.sha256_hex(b)
        ReadTruncated(b) => {
          truncated_reads.push(qm)
          quint_model_hashes[qm] = @warden.sha256_hex(b)
        }
        ReadError => failed_reads.push(qm)
      }
    }
  }
  let runner_rel = "spec/run_quint_controls.sh"
  let runner_full = join_path(root, runner_rel)
  let live_runner_sha256 = if file_exists(runner_full) {
    match read_file_outcome(runner_full, max_read_bytes) {
      ReadOk(b) => @warden.sha256_hex(b)
      ReadTruncated(b) => {
        truncated_reads.push(runner_rel)
        @warden.sha256_hex(b)
      }
      ReadError => {
        failed_reads.push(runner_rel)
        ""
      }
    }
  } else {
    ""
  }
  // R1-22: Derive Quint affected paths strictly from frozen base..head git diff
  // (never mixing uncommitted worktree noise unless --include-dirty is passed).
  let quint_affected_paths : Array[String] = []
  let seen_qap : Map[String, Bool] = Map([])
  // Same classifier as spec/run_quint_controls.sh (is_protocol_governed_path).
  let is_protocol_governed_path = @warden.is_quint_protocol_governed_path
  // Diff the resolved commit SHAs, never the symbolic refs; an unresolved ref
  // makes the diff unknown.
  let (quint_range_paths, quint_range_ok) = if live_base_sha != "" &&
    live_head_sha != "" {
    probe_git_changed_paths_range(
      root, live_base_sha, live_head_sha, include_dirty,
    )
  } else {
    ([], false)
  }
  for dp in quint_range_paths {
    if is_protocol_governed_path(dp) {
      match seen_qap.get(dp) {
        Some(true) => ()
        _ => {
          seen_qap[dp] = true
          quint_affected_paths.push(dp)
        }
      }
    }
  }
  // F4: proven empty = both refs resolved and the diff succeeded with no
  // governed path. Unknown (git failure) keeps the fail-closed fallback.
  let quint_diff_state = if !quint_range_ok {
    @warden.QuintDiffState::Unknown
  } else if quint_affected_paths.length() == 0 {
    @warden.QuintDiffState::ProvenEmpty
  } else {
    @warden.QuintDiffState::Collected
  }
  if quint_affected_paths.length() == 0 &&
    quint_diff_state != @warden.QuintDiffState::ProvenEmpty {
    // Fallback strictly to live repo paths discovered on disk (zero placeholder paths)
    for rel in files {
      if is_protocol_governed_path(rel) {
        match seen_qap.get(rel) {
          Some(true) => ()
          _ => {
            seen_qap[rel] = true
            quint_affected_paths.push(rel)
          }
        }
      }
    }
  }
  let rec_git_head = @warden.extract_quint_receipt_git_head(quint_rcpt_txt)
  let rec_head_tree_sha = if rec_git_head != "" {
    probe_git_rev_parse(root, rec_git_head + "^{tree}")
  } else {
    ""
  }
  let rec_head_is_ancestor = if rec_git_head != "" && live_head_sha != "" {
    probe_git_is_ancestor(root, rec_git_head, live_head_sha)
  } else {
    false
  }
  let changed_paths_since_rec : Array[String] = []
  if rec_git_head != "" &&
    live_head_sha != "" &&
    rec_git_head != live_head_sha &&
    rec_head_is_ancestor {
    let (diff_paths, diff_ok) = probe_git_diff_names_between_checked(
      root,
      rec_git_head,
      live_head_sha,
    )
    if !diff_ok {
      // Fail closed on git diff error or buffer truncation
      changed_paths_since_rec.push("<git-diff-probe-failed>")
    } else {
      for changed in diff_paths {
        changed_paths_since_rec.push(changed)
      }
    }
  }
  // R1-22: Under `--release-cut`, use Merkle-safe ancestor admission (`(a) is-ancestor`,
  // `(b) rev-parse <git_head>^{tree}`, `(c) strict evidence-only diff allowlist`).
  // Only explicit `--verify-quint-head` / `--diff-head` require exact HEAD equality.
  let require_exact_quint_head = verify_quint_head || diff_head != ""
  if recorder.is_active("WD-QUINT-001") {
    for f in @warden.check_quint_controls_receipt_bound_range(
      quint_rcpt_exists,
      quint_rcpt_txt,
      quint_model_hashes,
      quint_affected_paths,
      live_base_sha,
      live_head_sha,
      live_tree_sha,
      live_runner_sha256,
      rec_head_tree_sha,
      rec_head_is_ancestor,
      changed_paths_since_rec,
      require_exact_quint_head,
      include_dirty,
      quint_diff_state,
    ) {
      findings.push(f)
    }
    recorder.record_executed("WD-QUINT-001")
  }

  // 8d. V032-H-043 & V032-H-044: Pre-cut benchmark provenance & canonical metric lock (WD-BENCH-001)
  // Product-only input paths do not exist in downstream projects.
  // Skip collection itself so real project I/O failures remain visible.
  if scope != "project" {
    let run_bench_rel = "examples/oracles/ecdsa/bench/run_bench.mjs"
    let c_bench_rel = "examples/oracles/ecdsa/bench/c_bench.c"
    let run_bench_txt = match
      read_file_text_checked(
        join_path(root, run_bench_rel),
        run_bench_rel,
        max_read_bytes,
        truncated_reads,
        failed_reads,
      ) {
      Some(s) => s
      None => ""
    }
    let c_bench_txt = match
      read_file_text_checked(
        join_path(root, c_bench_rel),
        c_bench_rel,
        max_read_bytes,
        truncated_reads,
        failed_reads,
      ) {
      Some(s) => s
      None => ""
    }
    for f in @warden.check_bench_harness_provenance_hooks(
      run_bench_txt,
      c_bench_txt,
    ) {
      findings.push(f)
    }

    let bench_lock_rel = "docs/crypto-assurance/primitive-manifests/rc-metrics-lock-v032.json"
    let bench_lock_full = join_path(root, bench_lock_rel)
    let bench_lock_exists = file_exists(bench_lock_full)
    let bench_lock_txt = if bench_lock_exists {
      match
        read_file_text_checked(
          bench_lock_full,
          bench_lock_rel,
          max_read_bytes,
          truncated_reads,
          failed_reads,
        ) {
        Some(s) => s
        None => ""
      }
    } else {
      ""
    }
    let live_rcpt_hashes : Map[String, String] = Map([])
    let live_rcpt_contents : Map[String, String] = Map([])
    let locked_rcpt_paths : Array[String] = [
      "openspec/changes/selune-ecdsa/receipts/ecdsa-benchmarks.json",
      "openspec/changes/selune-ecdsa/receipts/ecdsa-benchmarks-huginn.json",
      "openspec/changes/selune-ecdsa/receipts/proofs-crypto.default.proof-receipt.json",
      "openspec/changes/selune-ecdsa/receipts/ecdsa-native-ct-receipt.json",
      "openspec/changes/selune-ecdsa/receipts/ecdsa-native-ct-huginn-receipt.json",
      "openspec/changes/selune-ecdsa/receipts/ecdsa-native-ct-saturated-receipt.json",
      "openspec/changes/selune-ecdsa/receipts/ecdsa-native-ct-huginn-saturated-receipt.json",
      "openspec/changes/selune-wasm-signing/receipts/browserstack-wasm-signing-benchmarks.json",
      "receipts/quint-controls-v032.json",
    ]
    let seen_rcpt_path : Map[String, Bool] = Map([])
    for rp in locked_rcpt_paths {
      seen_rcpt_path[rp] = true
    }
    // R1-24: Dynamically discover ANY additional candidate or baseline receipt paths declared in rc-metrics-lock-v032.json
    for line in split_nl(bench_lock_txt) {
      if line.contains("\"path\"") && line.contains(".json\"") {
        let raw_l = @utf8.encode(line)
        let len_l = raw_l.length()
        let mut colon = -1
        for i = 0; i < len_l; i = i + 1 {
          if raw_l[i] == b':' {
            colon = i
            break
          }
        }
        if colon >= 0 {
          let mut q1 = -1
          for i = colon + 1; i < len_l; i = i + 1 {
            if raw_l[i] == b'"' {
              q1 = i + 1
              break
            }
          }
          if q1 >= 0 {
            let mut q2 = q1
            while q2 < len_l && raw_l[q2] != b'"' {
              q2 = q2 + 1
            }
            if q2 > q1 && q2 < len_l {
              let seg = FixedArray::make(q2 - q1, b'\x00')
              for k = q1; k < q2; k = k + 1 {
                seg[k - q1] = raw_l[k]
              }
              let cand_p = @utf8.decode_lossy(Bytes::from_array(seg[:]))
              if cand_p.has_suffix(".json") {
                match seen_rcpt_path.get(cand_p) {
                  Some(true) => ()
                  _ => {
                    seen_rcpt_path[cand_p] = true
                    locked_rcpt_paths.push(cand_p)
                  }
                }
              }
            }
          }
        }
      }
    }
    for rp in locked_rcpt_paths {
      let rfull = join_path(root, rp)
      if file_exists(rfull) {
        match read_file_outcome(rfull, max_read_bytes) {
          ReadOk(b) => {
            live_rcpt_hashes[rp] = @warden.sha256_hex(b)
            live_rcpt_contents[rp] = @utf8.decode_lossy(b)
          }
          ReadTruncated(b) => {
            truncated_reads.push(rp)
            live_rcpt_hashes[rp] = @warden.sha256_hex(b)
          }
          ReadError => failed_reads.push(rp)
        }
      }
    }
    let bench_consumers : Map[String, String] = Map([])
    for cp in [
      "libs/silverfire_cat/errors_evidence.mbt",
      "libs/silverfire_cat/presets.mbt",
      "README.md",
      "site/silverfire/index.html",
      "docs/silverfire-manual/README.md",
      "docs/silverfire-manual/manual/reference.md",
    ] {
      let cfull = join_path(root, cp)
      if file_exists(cfull) {
        match
          read_file_text_checked(
            cfull,
            cp,
            max_read_bytes,
            truncated_reads,
            failed_reads,
          ) {
          Some(s) => bench_consumers[cp] = s
          None => ()
        }
      }
    }
    let bench_ancestor_bindings : Map[String, @warden.ReceiptCommitBinding] = Map([])
    for cand_commit in @warden.extract_benchmark_lock_candidate_commits(
      bench_lock_txt,
      live_rcpt_contents,
    ) {
      let resolved_tree = probe_git_rev_parse(root, cand_commit + "^{tree}")
      let is_anc = if live_head_sha != "" {
        probe_git_is_ancestor(root, cand_commit, live_head_sha)
      } else {
        false
      }
      let (diff_paths, diff_ok) = if cand_commit == live_head_sha {
        ([], true)
      } else if is_anc && live_head_sha != "" {
        probe_git_diff_names_between_checked(root, cand_commit, live_head_sha)
      } else {
        ([], false)
      }
      bench_ancestor_bindings[cand_commit] = {
        commit_sha: cand_commit,
        resolved_tree_sha: resolved_tree,
        is_ancestor_of_head: is_anc,
        changed_paths_to_head: diff_paths,
        diff_probe_ok: diff_ok,
      }
    }
    for f in @warden.check_benchmark_metric_lock_merkle(
      bench_lock_exists,
      bench_lock_txt,
      live_rcpt_hashes,
      live_rcpt_contents,
      bench_consumers,
      strict || release_cut,
      live_head_sha,
      live_tree_sha,
      bench_ancestor_bindings,
    ) {
      findings.push(f)
    }
    if recorder.is_active("WD-BENCH-001") {
      recorder.record_executed("WD-BENCH-001")
    }
  }

  // 8e. V032-H-045: Release graph, ontology coverage/freshness & Diataxis doc integrity
  if !crypto_only {
    let tracked_graph_list = probe_git_ls_files(root, "graphify-out")
    let graph_files : Array[(String, Int64)] = []
    if tracked_graph_list.length() > 0 {
      for gf in tracked_graph_list {
        let sz = file_size(join_path(root, gf))
        if sz >= 0L {
          graph_files.push((gf, sz))
        }
      }
    } else {
      for rel in files {
        if rel.has_prefix("graphify-out/") {
          let sz = file_size(join_path(root, rel))
          if sz >= 0L {
            graph_files.push((rel, sz))
          }
        }
      }
    }
    let greport_rel = "graphify-out/GRAPH_REPORT.md"
    let greport_full = join_path(root, greport_rel)
    let greport_exists = file_exists(greport_full)
    let greport_txt = if greport_exists {
      match
        read_file_text_checked(
          greport_full,
          greport_rel,
          max_read_bytes,
          truncated_reads,
          failed_reads,
        ) {
        Some(s) => s
        None => ""
      }
    } else {
      ""
    }
    let structural_head = probe_git_structural_head(root)
    let ontologies : Array[(String, Bool, String)] = []
    for ont_rel in [
      "docs/architecture/selune-ontology.json",
      "docs/jasmin-crypto/jasmin-ontology.json",
      "docs/audit-governance/audit-ontology.json",
    ] {
      let ofull = join_path(root, ont_rel)
      let oex = file_exists(ofull)
      let otxt = if oex {
        match
          read_file_text_checked(
            ofull,
            ont_rel,
            max_read_bytes,
            truncated_reads,
            failed_reads,
          ) {
          Some(s) => s
          None => ""
        }
      } else {
        ""
      }
      ontologies.push((ont_rel, oex, otxt))
    }
    let libs_pkgs_arr : Array[String] = []
    libs_pkgs_set.each(fn(k, _) { libs_pkgs_arr.push(k) })
    for f in @warden.check_graph_and_ontology_integrity(
      graph_files,
      greport_exists,
      greport_txt,
      structural_head,
      strict,
      ontologies,
      libs_pkgs_arr,
      existing_paths,
    ) {
      findings.push(f)
    }
    if recorder.is_active("WD-KG-001") {
      recorder.record_executed("WD-KG-001")
    }

    let tracked_manual_map : Map[String, Bool] = Map([])
    for tm in probe_git_ls_files(root, "docs/silverfire-manual") {
      tracked_manual_map[tm] = true
    }
    let ignored_manual_map : Map[String, Bool] = Map([])
    manual_docs.each(fn(mp, _) {
      if probe_git_is_ignored(root, mp) {
        ignored_manual_map[mp] = true
      }
    })
    let extra_target_docs : Map[String, String] = Map([])
    for extra_rel in [
      "docs/diataxis-framework/DIATAXIS-RUBRIC.md",
      "docs/diataxis-framework/README.md",
      "docs/crypto-assurance/CRYPTO-AUDIT-CHECKLIST.md",
      "docs/formal-methods/CLOSING-THE-IMPLEMENTATION-GAP.md",
      "docs/warden/WARDEN-LOG.md",
      "libs/mars/src/checker/lattice.mbt",
      "libs/mars/src/emit/schema_check.mbt",
      "openspec/changes/selune-jasmin-silverfire/obligations.mars",
      "openspec/changes/selune-wasm-signing/obligations.mars",
    ] {
      let ef = join_path(root, extra_rel)
      if file_exists(ef) {
        match read_file_text(ef, max_read_bytes) {
          Some(s) => extra_target_docs[extra_rel] = s
          None => ()
        }
      }
    }
    let diataxis_exists = file_exists(
      join_path(root, "docs/diataxis-framework/DIATAXIS-RUBRIC.md"),
    )
    for f in @warden.check_release_doc_integrity(
      manual_docs,
      extra_target_docs,
      existing_paths,
      ignored_manual_map,
      tracked_manual_map,
      diataxis_exists,
      strict,
    ) {
      findings.push(f)
    }
    if recorder.is_active("WD-DOC-001") {
      recorder.record_executed("WD-DOC-001")
    }

    // 8e-scqa. SeluneCraft complete QA gate (`WD-SCQA-001`, HIGH)
    let scqa_skill_full = join_path(root, @warden.SCQA_SKILL_PATH)
    let scqa_skill_exists = file_exists(scqa_skill_full)
    let scqa_skill_nonempty = scqa_skill_exists && file_size(scqa_skill_full) > 0L

    let scqa_manifest_full = join_path(root, @warden.SCQA_MANIFEST_PATH)
    let scqa_manifest_exists = file_exists(scqa_manifest_full)
    let scqa_manifest_txt = if scqa_manifest_exists {
      match
        read_file_text_checked(
          scqa_manifest_full,
          @warden.SCQA_MANIFEST_PATH,
          max_read_bytes,
          truncated_reads,
          failed_reads,
        ) {
        Some(s) => s
        None => ""
      }
    } else {
      ""
    }

    let scqa_scripts_status : Array[(String, Bool, String)] = []
    for sp in @warden.scqa_required_scripts() {
      let full = join_path(root, sp)
      let exists = file_exists(full)
      let live_sha = if exists {
        match read_file_outcome(full, max_read_bytes) {
          ReadOk(raw_bytes) => @warden.sha256_hex(raw_bytes)
          ReadTruncated(_) => {
            truncated_reads.push(sp)
            ""
          }
          ReadError => {
            failed_reads.push(sp)
            ""
          }
        }
      } else {
        ""
      }
      scqa_scripts_status.push((sp, exists, live_sha))
    }

    let scqa_ci_full = join_path(root, @warden.SCQA_CI_YML_PATH)
    let scqa_ci_exists = file_exists(scqa_ci_full)
    let scqa_ci_txt = if scqa_ci_exists {
      match
        read_file_text_checked(
          scqa_ci_full,
          @warden.SCQA_CI_YML_PATH,
          max_read_bytes,
          truncated_reads,
          failed_reads,
        ) {
        Some(s) => s
        None => ""
      }
    } else {
      ""
    }

    let scqa_rcpt_full = join_path(root, @warden.SCQA_RECEIPT_PATH)
    let scqa_rcpt_exists = file_exists(scqa_rcpt_full)
    let scqa_rcpt_txt = if scqa_rcpt_exists {
      match
        read_file_text_checked(
          scqa_rcpt_full,
          @warden.SCQA_RECEIPT_PATH,
          max_read_bytes,
          truncated_reads,
          failed_reads,
        ) {
        Some(s) => s
        None => ""
      }
    } else {
      ""
    }

    let canonical_child_receipts : Array[(String, String, Bool, String, String)] = []
    for pair in @warden.extract_scqa_child_receipt_paths(scqa_rcpt_txt) {
      let suite_name = pair.0
      let rel_child = pair.1
      let cfull = join_path(root, rel_child)
      let cexists = file_exists(cfull)
      let (csha, ctxt) = if cexists {
        match read_file_outcome(cfull, max_read_bytes) {
          ReadOk(raw_bytes) =>
            (@warden.sha256_hex(raw_bytes), @utf8.decode_lossy(raw_bytes))
          ReadTruncated(_) => {
            truncated_reads.push(rel_child)
            ("", "")
          }
          ReadError => {
            failed_reads.push(rel_child)
            ("", "")
          }
        }
      } else {
        ("", "")
      }
      canonical_child_receipts.push((suite_name, rel_child, cexists, csha, ctxt))
    }

    let app_bundle_full = join_path(root, @warden.SCQA_APP_BUNDLE_PATH)
    let live_app_bundle_sha256 = if file_exists(app_bundle_full) {
      match read_file_outcome(app_bundle_full, max_read_bytes) {
        ReadOk(raw_bytes) => @warden.sha256_hex(raw_bytes)
        ReadTruncated(_) => {
          truncated_reads.push(@warden.SCQA_APP_BUNDLE_PATH)
          ""
        }
        ReadError => {
          failed_reads.push(@warden.SCQA_APP_BUNDLE_PATH)
          ""
        }
      }
    } else {
      ""
    }

    let live_games_tree = probe_git_rev_parse(root, "HEAD:games/selunecraft")
    let live_site_tree = probe_git_rev_parse(root, "HEAD:site/play")
    let live_jen_tree = probe_git_rev_parse(root, "HEAD:libs/jenevelle")
    let live_assets_tree = probe_git_rev_parse(root, "HEAD:site/assets")
    let live_verify_blob = probe_git_rev_parse(
      root, "HEAD:scripts/verify-web-v3.mjs",
    )
    let dirty_scqa_paths = probe_git_dirty_scqa_paths(root)

    let scqa_rec_head = @warden.extract_scqa_receipt_git_head(scqa_rcpt_txt)
    let (
      scqa_rec_anc,
      scqa_rec_games_tree,
      scqa_diff_ok,
      scqa_diff_paths,
    ) = if scqa_rec_head != "" {
      let live_head = probe_git_rev_parse(root, "HEAD")
      let anc = probe_git_is_ancestor(root, scqa_rec_head, live_head)
      let rgt = probe_git_rev_parse(root, scqa_rec_head + ":games/selunecraft")
      let (dpaths, dok) = probe_git_diff_names_between_checked(
        root, scqa_rec_head, live_head,
      )
      (anc, rgt, dok, dpaths)
    } else {
      (false, "", false, [])
    }

    let scqa_snap : @warden.ScqaSnapshot = {
      skill_doc_exists: scqa_skill_exists,
      skill_doc_nonempty: scqa_skill_nonempty,
      manifest_exists: scqa_manifest_exists,
      manifest_content: scqa_manifest_txt,
      required_scripts: scqa_scripts_status,
      ci_yml_exists: scqa_ci_exists,
      ci_yml_content: scqa_ci_txt,
      receipt_exists: scqa_rcpt_exists,
      receipt_content: scqa_rcpt_txt,
      canonical_child_receipts,
      live_app_bundle_sha256,
      live_games_selunecraft_tree: live_games_tree,
      live_site_play_tree: live_site_tree,
      live_libs_jenevelle_tree: live_jen_tree,
      live_site_assets_tree: live_assets_tree,
      live_verify_web_v3_blob: live_verify_blob,
      dirty_scqa_paths,
      rec_head_is_ancestor: scqa_rec_anc,
      rec_head_games_tree: scqa_rec_games_tree,
      diff_games_since_rec_head_ok: scqa_diff_ok,
      diff_games_since_rec_head: scqa_diff_paths,
    }
    for f in @warden.check_selunecraft_qa_gate(scqa_snap) {
      findings.push(f)
    }
    if recorder.is_active("WD-SCQA-001") {
      recorder.record_executed("WD-SCQA-001")
    }

    // 8e-coord. Native Coordinator Gameplan watch (`WD-COORD-001`..`008`, `WD-COORD-RAM/DISK`)
    let coord_check_ids : Array[String] = [
      "WD-COORD-001",
      "WD-COORD-002",
      "WD-COORD-003",
      "WD-COORD-004",
      "WD-COORD-005",
      "WD-COORD-006",
      "WD-COORD-007",
      "WD-COORD-008",
      "WD-COORD-DISK",
      "WD-COORD-RAM",
    ]
    let coord_explicit = coord_plan_arg != ""
    let coord_rel = if coord_explicit {
      coord_plan_arg
    } else {
      @warden.COORD_DEFAULT_JSON_PATH
    }
    let coord_full = if coord_rel.has_prefix("/") {
      coord_rel
    } else {
      join_path(root, coord_rel)
    }
    let coord_md_full = join_path(root, @warden.COORD_DEFAULT_MD_PATH)
    let coord_plan_exists = file_exists(coord_full)
    let coord_md_exists = file_exists(coord_md_full)
    let coord_enabled = coord_explicit || coord_plan_exists || coord_md_exists
    if coord_enabled {
      let coord_plan_txt = if coord_plan_exists {
        match
          read_file_text_checked(
            coord_full,
            coord_rel,
            max_read_bytes,
            truncated_reads,
            failed_reads,
          ) {
          Some(s) => s
          None => ""
        }
      } else {
        ""
      }
      let coord_md_txt = if coord_md_exists {
        match
          read_file_text_checked(
            coord_md_full,
            @warden.COORD_DEFAULT_MD_PATH,
            max_read_bytes,
            truncated_reads,
            failed_reads,
          ) {
          Some(s) => s
          None => ""
        }
      } else {
        ""
      }
      let coord_now = if coord_now_arg >= 0L {
        coord_now_arg
      } else {
        ffi_unix_epoch_sec()
      }
      let coord_snap : @warden.CoordinatorWatchSnapshot = {
        enabled: true,
        plan_path: coord_rel,
        plan_exists: coord_plan_exists,
        plan_content: coord_plan_txt,
        md_exists: coord_md_exists,
        md_content: coord_md_txt,
        now_s: coord_now,
      }
      for f in @warden.check_coordinator_gameplan(coord_snap) {
        findings.push(f)
      }
      for cid in coord_check_ids {
        recorder.record_executed(cid)
      }
    } else {
      for cid in coord_check_ids {
        recorder.record_skipped(
          cid,
          "coordinator gameplan not active on this tick",
        )
      }
    }
  } else {
    for cid in [
      "WD-COORD-001",
      "WD-COORD-002",
      "WD-COORD-003",
      "WD-COORD-004",
      "WD-COORD-005",
      "WD-COORD-006",
      "WD-COORD-007",
      "WD-COORD-008",
      "WD-COORD-DISK",
      "WD-COORD-RAM",
    ] {
      recorder.record_skipped(
        cid,
        "scope=crypto skips coordinator gameplan watch",
      )
    }
  }

  // 8f. V032-H-046: Mechanical permanent-boundary & native <= L2 ceiling guard (WD-BOUNDARY-001)
  // Product-only input paths do not exist in downstream projects.
  // Skip collection itself so real project I/O failures remain visible.
  if scope != "project" {
    let boundary_rel = "docs/crypto-assurance/primitive-manifests/permanent-boundaries-v032.json"
    let boundary_full = join_path(root, boundary_rel)
    let boundary_exists = file_exists(boundary_full)
    let boundary_txt = if boundary_exists {
      match
        read_file_text_checked(
          boundary_full,
          boundary_rel,
          max_read_bytes,
          truncated_reads,
          failed_reads,
        ) {
        Some(s) => s
        None => ""
      }
    } else {
      ""
    }
    for f in @warden.check_permanent_boundaries_and_l2_ceiling(
      boundary_exists,
      boundary_txt,
      mars_ledgers,
    ) {
      findings.push(f)
    }
    if recorder.is_active("WD-BOUNDARY-001") {
      recorder.record_executed("WD-BOUNDARY-001")
    }
  }

  // 8g. Q09-04: Committed check catalog drift guard (`WD-CAT-001`)
  let cat_md_full = join_path(root, @warden.CHECK_CATALOG_MD_PATH)
  let cat_json_full = join_path(root, @warden.CHECK_CATALOG_JSON_PATH)
  let cat_md_exists = file_exists(cat_md_full)
  let cat_json_exists = file_exists(cat_json_full)
  if scope != "project" || cat_md_exists || cat_json_exists {
    let cat_md_txt = if cat_md_exists {
      match
        read_file_text_checked(
          cat_md_full,
          @warden.CHECK_CATALOG_MD_PATH,
          max_read_bytes,
          truncated_reads,
          failed_reads,
        ) {
        Some(s) => s
        None => ""
      }
    } else {
      ""
    }
    let cat_json_txt = if cat_json_exists {
      match
        read_file_text_checked(
          cat_json_full,
          @warden.CHECK_CATALOG_JSON_PATH,
          max_read_bytes,
          truncated_reads,
          failed_reads,
        ) {
        Some(s) => s
        None => ""
      }
    } else {
      ""
    }
    for f in @warden.check_catalog_drift_findings(
      reg,
      cat_md_exists,
      cat_md_txt,
      cat_json_exists,
      cat_json_txt,
    ) {
      findings.push(f)
    }
    recorder.record_executed("WD-CAT-001")
  } else {
    recorder.record_skipped(
      "WD-CAT-001",
      "downstream project has no committed docs/warden check catalog",
    )
  }

  // 9. Collector completeness & I/O integrity guard (`WD-COLLECT-001..003`)
  let col_status : @warden.CollectionStatus = {
    walk_truncated: (walk_flags & 1) != 0,
    walk_depth_capped: (walk_flags & 2) != 0,
    walk_io_error: (walk_flags & 4) != 0,
    truncated_reads,
    failed_reads,
    host_probe_errors: if crypto_only { [] } else { host_probe_errors },
  }
  for f in @warden.check_collection_integrity(col_status) {
    findings.push(f)
  }
  recorder.record_executed("WD-COLLECT-001")
  recorder.record_executed("WD-COLLECT-002")
  if !crypto_only {
    recorder.record_executed("WD-COLLECT-003")
  } else {
    recorder.record_skipped(
      "WD-COLLECT-003",
      "scope=crypto skips host telemetry probes",
    )
  }

  // 10. Silverfire overlay / receipt-bound checks (`WD-SF-001`..`WD-SF-016`):
  //     explicitly record overlay-only unknown/L0 outputs or verify-wdsf skip reason.
  for def in resolved_plan.active_checks {
    if def.pack == "silverfire" {
      let (_, auth_native) = reg.has_authoritative_native_handler(def.id)
      if !auth_native {
        match reg.unbacked_overlay_record(def.id) {
          Ok(ov) =>
            recorder.record_overlay_skipped(
              ov,
              "unbacked overlay check (no native handler; emitted unknown/L0)",
            )
          Err(_) =>
            recorder.record_skipped(
              def.id,
              "unbacked overlay check (no native handler; emitted unknown/L0)",
            )
        }
      } else {
        recorder.record_skipped(
          def.id,
          "gate-cited WD-SF native handler requires bound Receipt bytes via verify-wdsf",
        )
      }
    }
  }

  let scoped_findings = @warden.filter_findings_by_scope(findings, scope)
    .filter(fn(f) { !(skipped_ids.get(f.id) is Some(true)) })
  let metrics : @warden.AuditMetrics = {
    scope,
    cag_ids_present,
    cag_ids_expected: 36,
    cag_receipts_verified,
    cag_receipts_total,
    mars_pins_verified,
    mars_pins_total,
    mirror_digests_verified,
    mirror_digests_total,
  }

  // Finalize inventory strictly from explicit handler-call-site recordings
  // (fails closed if any active check was missed or duplicated!).
  let inventory = match recorder.finalize() {
    Ok(inv) => inv
    Err(msg) => {
      println("[warden] ERROR: tick inventory partition violation (W2-08): " + msg)
      ffi_exit(2)
      @warden.TickCheckInventory::empty()
    }
  }

  // Compute next tick number from existing log
  let full_log = join_path(root, log_path)
  let tick_num = match read_file_text(full_log, max_read_bytes) {
    None => 1
    Some(txt) => @warden.parse_watch_log_status(true, txt).total_ticks + 1
  }
  @warden.build_tick_report_with_inventory(
    utc_now(),
    tick_num,
    root,
    host,
    scoped_findings,
    metrics,
    inventory,
  )
}

///|
fn parse_int_or(s : String, fallback : Int) -> Int {
  let raw = @utf8.encode(s)
  if raw.length() == 0 {
    return fallback
  }
  let mut acc = 0
  for i = 0; i < raw.length(); i = i + 1 {
    let b = raw[i]
    if b < b'0' || b > b'9' {
      return fallback
    }
    acc = acc * 10 + (b.to_int() - 48)
  }
  acc
}

///|
fn print_help() -> Unit {
  println("Selune Warden — Built-In Persistent Process Watcher CLI")
  println("")
  println("Usage:")
  println(
    "  selune warden init   [--root DIR] [--log PATH] [--session NAME]",
  )
  println(
    "  selune warden tick   [--root DIR] [--log PATH] [--scope all|crypto|project] [--coordinator-plan PATH] [--coordinator-now SEC] [--base REF] [--head REF] [--include-dirty] [--verify-quint-head] [--strict] [--release-cut] [--json] [--append]",
  )
  println(
    "  selune warden gate   [--root DIR] [--scope all|crypto|project] [--coordinator-plan PATH] [--coordinator-now SEC] [--base REF] [--head REF] [--include-dirty] [--verify-quint-head] [--strict] [--release-cut]",
  )
  println("  selune warden status [--root DIR] [--log PATH]")
  println("  selune warden brief  [--root DIR] [--log PATH] [--interval MIN]")
  println(
    "  selune warden catalog [--root DIR] [--format md|json] [--write] [--check]",
  )
  println(
    "  selune warden verify-wdsf --check ID --receipt PATH --expected-sha256 HEX --tree OID [--issuer-id ID] [--issuer-role backend-lane|master-coordinator] [--claimed-verdict V] [--claimed-level L] [--gate-cited]",
  )
  println("  selune warden validate-tick --file PATH")
  println("")
  println("Defaults: --root .  --log docs/warden/WARDEN-LOG.md  --scope all  --interval 5")
}

///|
fn parse_disable_spec(raw : String) -> (String, String, String)? {
  // Format: "<pack>:<check_id>:<reason>" OR "<check_id>:<reason>" (defaults pack to "silverfire" or owner)
  let parts : Array[String] = []
  let sb = StringBuilder()
  let mut colons = 0
  let bytes = @utf8.encode(raw)
  for i = 0; i < bytes.length(); i = i + 1 {
    if bytes[i] == b':' && colons < 2 {
      parts.push(sb.to_string())
      sb.reset()
      colons = colons + 1
    } else {
      sb.write_char(bytes[i].to_int().unsafe_to_char())
    }
  }
  parts.push(sb.to_string())
  if parts.length() == 3 {
    Some((parts[0], parts[1], parts[2]))
  } else if parts.length() == 2 {
    Some(("silverfire", parts[0], parts[1]))
  } else {
    None
  }
}

///|
fn main {
  let args = @env.args()
  if args.length() < 2 {
    print_help()
    return
  }
  let cmd = args[1]
  if cmd == "--help" || cmd == "-h" || cmd == "help" {
    print_help()
    return
  }
  let mut root = "."
  let mut explicit_root = false
  let mut log_path = "docs/warden/WARDEN-LOG.md"
  let mut session_name = "Selune"
  let mut scope = "all"
  let mut as_json = false
  let mut do_append = false
  let mut strict = false
  let mut release_cut = false
  let mut diff_base = ""
  let mut diff_head = ""
  let mut include_dirty = false
  let mut verify_quint_head = false
  let mut interval_min = 5
  let mut coord_plan_arg = ""
  let mut coord_now_arg = -1L
  let mut catalog_format = "md"
  let mut catalog_write = false
  let mut catalog_check = false
  let mut wdsf_check_id = ""
  let mut wdsf_receipt_path = ""
  let mut wdsf_expected_sha256 = ""
  let mut wdsf_tree = ""
  let mut wdsf_issuer_id = "lane-1"
  let mut wdsf_issuer_role = "backend-lane"
  let mut wdsf_claimed_verdict = ""
  let mut wdsf_claimed_level = ""
  let mut wdsf_gate_cited = false
  let wdsf_required_goals : Array[String] = []
  let mut validate_tick_file = ""
  let disabled_pack_checks : Array[(String, String, String)] = []

  let mut i = 2
  while i < args.length() {
    let a = args[i]
    if a == "--root" && i + 1 < args.length() {
      root = args[i + 1]
      explicit_root = root != ""
      i = i + 2
    } else if a == "--log" && i + 1 < args.length() {
      log_path = args[i + 1]
      i = i + 2
    } else if a == "--session" && i + 1 < args.length() {
      session_name = args[i + 1]
      i = i + 2
    } else if a == "--scope" && i + 1 < args.length() {
      scope = args[i + 1]
      i = i + 2
    } else if a == "--scope=all" {
      scope = "all"
      i = i + 1
    } else if a == "--scope=crypto" {
      scope = "crypto"
      i = i + 1
    } else if a == "--scope=project" {
      scope = "project"
      i = i + 1
    } else if a == "--base" && i + 1 < args.length() {
      diff_base = args[i + 1]
      i = i + 2
    } else if a == "--head" && i + 1 < args.length() {
      diff_head = args[i + 1]
      i = i + 2
    } else if a == "--include-dirty" {
      include_dirty = true
      i = i + 1
    } else if a == "--verify-quint-head" {
      verify_quint_head = true
      i = i + 1
    } else if a == "--release-cut" {
      release_cut = true
      i = i + 1
    } else if a == "--interval" && i + 1 < args.length() {
      interval_min = parse_int_or(args[i + 1], 5)
      i = i + 2
    } else if a == "--coordinator-plan" && i + 1 < args.length() {
      coord_plan_arg = args[i + 1]
      i = i + 2
    } else if a == "--coordinator-now" && i + 1 < args.length() {
      coord_now_arg = parse_int_or(args[i + 1], -1).to_int64()
      i = i + 2
    } else if a == "--disable-check" && i + 1 < args.length() {
      match parse_disable_spec(args[i + 1]) {
        Some(spec) => disabled_pack_checks.push(spec)
        None => {
          println(
            "[warden] ERROR: --disable-check requires <pack>:<check_id>:<reason> or <check_id>:<reason>",
          )
          ffi_exit(2)
        }
      }
      i = i + 2
    } else if a == "--format" && i + 1 < args.length() {
      catalog_format = args[i + 1]
      i = i + 2
    } else if a == "--write" {
      catalog_write = true
      i = i + 1
    } else if a == "--check" && cmd == "catalog" {
      catalog_check = true
      i = i + 1
    } else if a == "--check" && i + 1 < args.length() {
      wdsf_check_id = args[i + 1]
      i = i + 2
    } else if a == "--receipt" && i + 1 < args.length() {
      wdsf_receipt_path = args[i + 1]
      i = i + 2
    } else if a == "--expected-sha256" && i + 1 < args.length() {
      wdsf_expected_sha256 = args[i + 1]
      i = i + 2
    } else if a == "--tree" && i + 1 < args.length() {
      wdsf_tree = args[i + 1]
      i = i + 2
    } else if a == "--issuer-id" && i + 1 < args.length() {
      wdsf_issuer_id = args[i + 1]
      i = i + 2
    } else if a == "--issuer-role" && i + 1 < args.length() {
      wdsf_issuer_role = args[i + 1]
      i = i + 2
    } else if a == "--claimed-verdict" && i + 1 < args.length() {
      wdsf_claimed_verdict = args[i + 1]
      i = i + 2
    } else if a == "--claimed-level" && i + 1 < args.length() {
      wdsf_claimed_level = args[i + 1]
      i = i + 2
    } else if a == "--gate-cited" {
      wdsf_gate_cited = true
      i = i + 1
    } else if a == "--required-goal" && i + 1 < args.length() {
      wdsf_required_goals.push(args[i + 1])
      i = i + 2
    } else if a == "--required-goals" && i + 1 < args.length() {
      for part in args[i + 1].split(",") {
        wdsf_required_goals.push(part.to_owned())
      }
      i = i + 2
    } else if a == "--file" && i + 1 < args.length() {
      validate_tick_file = args[i + 1]
      i = i + 2
    } else if a == "--json" {
      as_json = true
      i = i + 1
    } else if a == "--append" {
      do_append = true
      i = i + 1
    } else if a == "--strict" {
      strict = true
      i = i + 1
    } else if a == "--help" || a == "-h" {
      print_help()
      return
    } else {
      println("[warden] ERROR: unknown argument: " + a)
      ffi_exit(2)
    }
  }
  if scope != "all" && scope != "crypto" && scope != "project" {
    println(
      "[warden] ERROR: invalid --scope '" +
      scope +
      "' (expected 'all', 'crypto' or 'project')",
    )
    ffi_exit(2)
  }
  if scope == "project" && !explicit_root {
    println("[warden] ERROR: --scope project requires an explicit --root DIR")
    ffi_exit(2)
  }
  // F6: --scope project is opt-in for downstream projects only; refuse it on
  // the Selune tree itself so product checks can never be dropped there.
  if scope == "project" && file_exists(join_path(root, "libs/warden")) {
    println(
      "[warden] ERROR: --scope project refused: " +
      join_path(root, "libs/warden") +
      " exists (this is the Selune tree; use --scope all)",
    )
    ffi_exit(2)
  }

  let full_log = join_path(root, log_path)
  match cmd {
    "init" => {
      if !file_exists(full_log) {
        let hdr = @warden.render_init_header(session_name)
        if !append_file_text(full_log, hdr) {
          println("[warden] ERROR: failed to initialize log at " + full_log)
          ffi_exit(1)
        }
      }
      println(@warden.render_session_brief(root, log_path, interval_min))
    }
    "brief" => println(@warden.render_session_brief(root, log_path, interval_min))
    "status" => {
      let exists = file_exists(full_log)
      let content = if exists {
        match read_file_text(full_log, 2 * 1024 * 1024) {
          Some(s) => s
          None => ""
        }
      } else {
        ""
      }
      let st = @warden.parse_watch_log_status(exists, content)
      println(@warden.render_log_status(log_path, st))
    }
    "tick" => {
      let rep = run_live_tick(
        root,
        log_path,
        scope,
        strict,
        release_cut,
        diff_base,
        diff_head,
        include_dirty,
        verify_quint_head,
        coord_plan_arg,
        coord_now_arg,
        disabled_pack_checks,
      )
      if do_append {
        if !file_exists(full_log) {
          if !append_file_text(
              full_log,
              @warden.render_init_header(session_name),
            ) {
            println("[warden] ERROR: failed to initialize log at " + full_log)
            ffi_exit(1)
          }
        }
        if !append_file_text(full_log, @warden.render_markdown_tick(rep)) {
          println("[warden] ERROR: failed to append tick report to " + full_log)
          ffi_exit(1)
        }
      }
      if as_json {
        println(@warden.render_json_report(rep))
      } else {
        println(@warden.render_markdown_tick(rep))
      }
    }
    "gate" => {
      let rep = run_live_tick(
        root,
        log_path,
        scope,
        strict,
        release_cut,
        diff_base,
        diff_head,
        include_dirty,
        verify_quint_head,
        coord_plan_arg,
        coord_now_arg,
        disabled_pack_checks,
      )
      println(@warden.render_gate_table(rep, strict))
      let code = @warden.gate_exit_code(rep, strict)
      if code != 0 {
        ffi_exit(code)
      }
    }
    "catalog" => {
      let reg = @warden.WardenCheckRegistry::default_registry()
      let gen_md = @warden.render_check_catalog_markdown(reg)
      let gen_json = @warden.render_check_catalog_json(reg)
      let md_path = join_path(root, @warden.CHECK_CATALOG_MD_PATH)
      let json_path = join_path(root, @warden.CHECK_CATALOG_JSON_PATH)
      if catalog_write {
        if !write_file_text(md_path, gen_md) {
          println("[warden] ERROR: failed to write " + md_path)
          ffi_exit(1)
        }
        if !write_file_text(json_path, gen_json) {
          println("[warden] ERROR: failed to write " + json_path)
          ffi_exit(1)
        }
        println(
          "CATALOG WRITE passed: " +
          @warden.CHECK_CATALOG_MD_PATH +
          " (" +
          @warden.sha256_utf8_hex(gen_md) +
          ") " +
          @warden.CHECK_CATALOG_JSON_PATH +
          " (" +
          @warden.sha256_utf8_hex(gen_json) +
          ")",
        )
      } else if catalog_check {
        let md_txt = match read_file_text(md_path, 4 * 1024 * 1024) {
          Some(s) => s
          None => ""
        }
        let json_txt = match read_file_text(json_path, 4 * 1024 * 1024) {
          Some(s) => s
          None => ""
        }
        let drift = @warden.check_catalog_drift(reg, md_txt, json_txt)
        if drift.passed {
          println(
            "CATALOG CHECK passed: md_sha256=" +
            drift.expected_md_sha256 +
            " json_sha256=" +
            drift.expected_json_sha256,
          )
        } else {
          println("CATALOG CHECK failed:")
          for d in drift.differences {
            println("  - " + d)
          }
          ffi_exit(1)
        }
      } else if catalog_format == "json" {
        println(gen_json)
      } else {
        println(gen_md)
      }
    }
    "verify-wdsf" => {
      if wdsf_check_id == "" || wdsf_receipt_path == "" || wdsf_tree == "" {
        println(
          "[warden] ERROR: verify-wdsf requires --check ID, --receipt PATH, and --tree OID",
        )
        ffi_exit(2)
      }
      let raw_bytes = match
        read_file_bytes_exact(wdsf_receipt_path, 4 * 1024 * 1024) {
        Some(b) => b
        None => {
          println(
            "[warden] ERROR: failed to read receipt bytes from " +
            wdsf_receipt_path,
          )
          ffi_exit(1)
          Bytes::make(0, b'\x00')
        }
      }
      let expected_sha = if wdsf_expected_sha256 != "" {
        wdsf_expected_sha256
      } else {
        @ev.sha256_bytes_hex(raw_bytes)
      }
      let issuers = @ev.IssuerRegistry::new()
      if wdsf_issuer_role == "master-coordinator" {
        issuers.register_master_coordinator(wdsf_issuer_id)
      } else {
        issuers.register_backend_lane(wdsf_issuer_id)
      }
      let trust = @ev.TrustCatalog::new(
        catalog_name="silverfire-default-v1",
        catalog_sha256=@warden.sha256_utf8_hex("silverfire-default-v1"),
      )
      let claimed_v : @ev.EvidenceStatus? = if wdsf_claimed_verdict != "" {
        match @ev.parse_evidence_verdict_v2(wdsf_claimed_verdict) {
          Ok(v) => Some(v)
          Err(_) => {
            println(
              "[warden] ERROR: invalid --claimed-verdict: " +
              wdsf_claimed_verdict,
            )
            ffi_exit(2)
            None
          }
        }
      } else {
        None
      }
      let claimed_l : @ev.EvidenceLevel? = if wdsf_claimed_level != "" {
        match @ev.EvidenceLevel::parse(wdsf_claimed_level) {
          Ok(l) => Some(l)
          Err(_) => {
            println(
              "[warden] ERROR: invalid --claimed-level: " + wdsf_claimed_level,
            )
            ffi_exit(2)
            None
          }
        }
      } else {
        None
      }
      let reg = @warden.WardenCheckRegistry::default_registry()
      let ctx : @warden.WdsfExecutionContext = {
        expected_tree: wdsf_tree,
        expected_envelope_sha256: expected_sha,
        raw_receipt_bytes: raw_bytes,
        issuers,
        trust_catalog: trust,
        attachment_store: @ev.AttachmentStore::new(),
        read_store: None,
        claimed_verdict: claimed_v,
        claimed_level: claimed_l,
        require_clean_tree: true,
        required_goals: wdsf_required_goals,
      }
      let outcome = reg.evaluate_wdsf_check(
        wdsf_check_id,
        wdsf_gate_cited,
        ctx,
      )
      println(
        "{\"check_id\":" +
        @ev.json_string(outcome.check_id) +
        ",\"gate_cited\":" +
        (if outcome.gate_cited { "true" } else { "false" }) +
        ",\"has_native_handler\":" +
        (if outcome.has_native_handler { "true" } else { "false" }) +
        ",\"result\":" +
        @ev.json_string(outcome.verdict.as_str()) +
        ",\"level\":" +
        @ev.json_string(outcome.level.as_str()) +
        ",\"credited_gate_proof\":" +
        (if outcome.credited_gate_proof { "true" } else { "false" }) +
        ",\"receipt_sha256\":" +
        @ev.json_string(outcome.receipt_sha256) +
        ",\"raw_bytes_sha256\":" +
        @ev.json_string(outcome.raw_bytes_sha256) +
        ",\"detail\":" +
        @ev.json_string(outcome.detail) +
        "}",
      )
      if wdsf_gate_cited && !outcome.verdict.is_positive() {
        ffi_exit(1)
      }
    }
    "validate-tick" => {
      if validate_tick_file == "" {
        println("[warden] ERROR: validate-tick requires --file PATH")
        ffi_exit(2)
      }
      let raw = match read_file_text(validate_tick_file, 8 * 1024 * 1024) {
        Some(s) => s
        None => {
          println(
            "[warden] ERROR: failed to read tick file " + validate_tick_file,
          )
          ffi_exit(1)
          ""
        }
      }
      match @warden.validate_tick_receipt_inventory_json(raw) {
        Ok(inv) =>
          println(
            "TICK VALIDATE passed: enabled_packs=" +
            inv.enabled_packs.length().to_string() +
            " executed_checks=" +
            inv.executed_checks.length().to_string() +
            " skipped_checks=" +
            inv.skipped_checks.length().to_string() +
            " overlay_records=" +
            inv.overlay_records.length().to_string(),
          )
        Err(msg) => {
          println("TICK VALIDATE failed: " + msg)
          ffi_exit(1)
        }
      }
    }
    _ => {
      println("[warden] ERROR: unknown subcommand: " + cmd)
      print_help()
      ffi_exit(2)
    }
  }
}
