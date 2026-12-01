///| Native CLI entrypoint for Selune Warden (`./bin/selune warden <init|tick|gate|status|brief>`).

///|
#borrow(path_buf)
extern "c" fn ffi_file_exists(path_buf : Bytes, path_len : Int) -> Int = "warden_file_exists"

///|
#borrow(path_buf)
extern "c" fn ffi_file_mtime(path_buf : Bytes, path_len : Int) -> Int64 = "warden_file_mtime"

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
#borrow(out_buf)
extern "c" fn ffi_utc_timestamp(
  out_buf : FixedArray[Byte],
  out_cap : Int,
) -> Int = "warden_utc_timestamp"

///|
#borrow(path_buf)
extern "c" fn ffi_fs_used_pct(path_buf : Bytes, path_len : Int) -> Int = "warden_fs_used_pct"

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
fn read_file_bytes(path : String, max_bytes : Int) -> Bytes? {
  let pb = @utf8.encode(path)
  let buf = FixedArray::make(max_bytes, b'\x00')
  let n = ffi_read_file(pb, pb.length(), buf, max_bytes)
  if n < 0 {
    return None
  }
  let exact = FixedArray::make(n, b'\x00')
  for i = 0; i < n; i = i + 1 {
    exact[i] = buf[i]
  }
  Some(Bytes::from_array(exact[:]))
}

///|
fn read_file_text(path : String, max_bytes : Int) -> String? {
  match read_file_bytes(path, max_bytes) {
    None => None
    Some(b) => Some(@utf8.decode_lossy(b))
  }
}

///|
fn append_file_text(path : String, content : String) -> Bool {
  let pb = @utf8.encode(path)
  let db = @utf8.encode(content)
  ffi_append_file(pb, pb.length(), db, db.length()) == 0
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
fn walk_repo_files(root : String) -> Array[String] {
  let cap = 1024 * 1024
  let buf = FixedArray::make(cap, b'\x00')
  let rb = @utf8.encode(root)
  let n = ffi_walk_files(rb, rb.length(), buf, cap)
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
fn probe_host(root : String) -> @warden.HostSnapshot {
  let stop_flag = file_exists("/run/user/1000/disk-governor/STOP")
  let scratch_b = @utf8.encode("/mnt/ai-scratch")
  let scratch_pct = {
    let v = ffi_fs_used_pct(scratch_b, scratch_b.length())
    if v < 0 { 0 } else { v }
  }
  let tmp_b = @utf8.encode("/tmp")
  let tmp_mib = {
    let v = ffi_fs_used_mib(tmp_b, tmp_b.length())
    if v < 0 { 0 } else { v }
  }
  let shm_b = @utf8.encode("/dev/shm")
  let shm_mib = {
    let v = ffi_fs_used_mib(shm_b, shm_b.length())
    if v < 0 { 0 } else { v }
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
  {
    stop_flag_present: stop_flag,
    scratch_used_pct: scratch_pct,
    tmp_used_mib: tmp_mib,
    shm_used_mib: shm_mib,
    worktree_count: wt,
    git_head,
    dirty_count: dirty,
  }
}

///|
fn is_scannable_text_path(p : String) -> Bool {
  (
    p.has_prefix("libs/") ||
    p.has_prefix("skills/") ||
    p.has_prefix("docs/") ||
    p.has_prefix("ffi/") ||
    p.has_prefix("bindings/") ||
    p.has_prefix("openspec/")
  ) &&
  (
    p.has_suffix(".mbt") ||
    p.has_suffix(".md") ||
    p.has_suffix(".c") ||
    p.has_suffix(".h") ||
    p.has_suffix(".json") ||
    p.has_suffix(".mars")
  )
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
fn run_live_tick(root : String, log_path : String) -> @warden.TickReport {
  let cfg = @warden.PolicyConfig::default()
  let files = walk_repo_files(root)
  let host = probe_host(root)
  let findings : Array[@warden.Finding] = []

  // 1. Host safety
  for f in @warden.check_host_safety(host, cfg) {
    findings.push(f)
  }

  // 2. Zero-Python check
  for f in @warden.check_zero_python(files, cfg) {
    findings.push(f)
  }

  // 3. Attribution leak scan + MARS code_pin / vacuity + .mbti staleness
  let hash_cache : Map[String, String] = Map([])
  let pkg_latest_mbt : Map[String, (String, Int64)] = Map([])
  let pkg_mbti_mtime : Map[String, (String, Int64)] = Map([])
  let mut attr_critical_files = 0
  let mut attr_high_files = 0
  let mut attr_sample = ""

  for rel in files {
    if rel.has_prefix("libs/") &&
      rel.has_suffix(".mbt") &&
      !rel.has_suffix("_test.mbt") &&
      !rel.has_suffix("_wbtest.mbt") {
      let dir = dirname_of(rel)
      let mt = file_mtime(join_path(root, rel))
      match pkg_latest_mbt.get(dir) {
        None => pkg_latest_mbt[dir] = (rel, mt)
        Some((_, prev_mt)) =>
          if mt > prev_mt {
            pkg_latest_mbt[dir] = (rel, mt)
          }
      }
    } else if rel.has_prefix("libs/") && rel.has_suffix("/pkg.generated.mbti") {
      let dir = dirname_of(rel)
      let mt = file_mtime(join_path(root, rel))
      pkg_mbti_mtime[dir] = (rel, mt)
    }

    if rel.has_suffix(".mars") && !rel.has_prefix("mars-next/") {
      match read_file_text(join_path(root, rel), 512 * 1024) {
        None => ()
        Some(content) => {
          let sum = @warden.parse_mars_file(rel, content)
          let actual : Map[String, String] = Map([])
          for pin in sum.pins {
            let target_rel = pin.resolved_target
            match hash_cache.get(target_rel) {
              Some(h) => actual[target_rel] = h
              None => {
                let full_target = join_path(root, target_rel)
                match read_file_bytes(full_target, 4 * 1024 * 1024) {
                  None => ()
                  Some(raw_bytes) => {
                    let h = @warden.sha256_hex(raw_bytes)
                    hash_cache[target_rel] = h
                    actual[target_rel] = h
                  }
                }
              }
            }
          }
          for f in @warden.evaluate_mars_checks(sum, actual) {
            findings.push(f)
          }
        }
      }
    }

    if is_scannable_text_path(rel) {
      match read_file_text(join_path(root, rel), 256 * 1024) {
        None => ()
        Some(txt) => {
          let af = @warden.check_ai_attribution_lines(rel, txt, cfg)
          for f in af {
            if f.severity == @warden.Severity::Critical {
              attr_critical_files = attr_critical_files + 1
              findings.push(f)
            } else {
              attr_high_files = attr_high_files + 1
              if attr_sample == "" {
                attr_sample = f.evidence
              }
            }
          }
        }
      }
    }
  }

  if attr_high_files > 0 {
    findings.push({
      id: "WD-ATTR-002",
      category: "ai-attribution",
      severity: @warden.Severity::High,
      title: "Disallowed model/brand attribution tokens detected across repository files",
      evidence: attr_high_files.to_string() +
      " file(s); first=" +
      attr_sample,
      remediation: "Scrub model/brand seat tokens into neutral engineering role IDs before commit.",
    })
  }

  // 4. .mbti staleness & known formal proof-mirror pairs
  let pairs : Array[@warden.MtimePair] = []
  pkg_mbti_mtime.each(fn(dir, mbti_pair) {
    let (mbti_rel, mbti_mt) = mbti_pair
    match pkg_latest_mbt.get(dir) {
      None => ()
      Some((src_rel, src_mt)) =>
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
  })

  // Known proof-mirror freshness check (crypto_field -> proofs/crypto; cardano_ledger -> proofs/cardano)
  let mirror_checks : Array[(String, String)] = [
    ("libs/crypto_field/mont.mbt", "proofs/crypto/ecdsa_kernels.mbt"),
    ("libs/cardano_ledger/bbody_exec.mbt", "proofs/cardano/conway_kernels.mbt"),
  ]
  for mc in mirror_checks {
    let (src_rel, mir_rel) = mc
    let src_mt = file_mtime(join_path(root, src_rel))
    let mir_mt = file_mtime(join_path(root, mir_rel))
    if src_mt > 0L && mir_mt > 0L && src_mt > mir_mt + 2L {
      pairs.push({
        source_path: src_rel,
        source_mtime: src_mt,
        derived_path: mir_rel,
        derived_mtime: mir_mt,
        label: "proof-mirror",
      })
    }
  }
  for f in @warden.check_mtime_staleness(pairs) {
    findings.push(f)
  }

  // 5. Permanent 36-gate cryptographic hard-gate checklist presence & completeness (CAG-01..CAG-36)
  let cag_json_path = join_path(
    root,
    "docs/crypto-assurance/crypto-hard-gate-checklist.json",
  )
  let cag_md_path = join_path(
    root,
    "docs/crypto-assurance/CRYPTO-AUDIT-CHECKLIST.md",
  )
  let cag_json_exists = file_exists(cag_json_path)
  let cag_md_exists = file_exists(cag_md_path)
  let cag_json_content = if cag_json_exists {
    match read_file_text(cag_json_path, 512 * 1024) {
      Some(s) => s
      None => ""
    }
  } else {
    ""
  }
  for f in @warden.check_crypto_checklist(
    cag_json_exists,
    cag_md_exists,
    cag_json_content,
  ) {
    findings.push(f)
  }

  // Compute next tick number from existing log
  let full_log = join_path(root, log_path)
  let tick_num = match read_file_text(full_log, 1024 * 1024) {
    None => 1
    Some(txt) => @warden.parse_watch_log_status(true, txt).total_ticks + 1
  }
  @warden.build_tick_report(utc_now(), tick_num, root, host, findings)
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
    "  selune warden tick   [--root DIR] [--log PATH] [--json] [--append]",
  )
  println("  selune warden gate   [--root DIR] [--strict]")
  println("  selune warden status [--root DIR] [--log PATH]")
  println("  selune warden brief  [--root DIR] [--log PATH] [--interval MIN]")
  println("")
  println("Defaults: --root .  --log docs/warden/WARDEN-LOG.md  --interval 5")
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
  let mut log_path = "docs/warden/WARDEN-LOG.md"
  let mut session_name = "Selune"
  let mut as_json = false
  let mut do_append = false
  let mut strict = false
  let mut interval_min = 5

  let mut i = 2
  while i < args.length() {
    let a = args[i]
    if a == "--root" && i + 1 < args.length() {
      root = args[i + 1]
      i = i + 2
    } else if a == "--log" && i + 1 < args.length() {
      log_path = args[i + 1]
      i = i + 2
    } else if a == "--session" && i + 1 < args.length() {
      session_name = args[i + 1]
      i = i + 2
    } else if a == "--interval" && i + 1 < args.length() {
      interval_min = parse_int_or(args[i + 1], 5)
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
      let rep = run_live_tick(root, log_path)
      if do_append {
        if !file_exists(full_log) {
          let _ = append_file_text(full_log, @warden.render_init_header(session_name))
        }
        let _ = append_file_text(full_log, @warden.render_markdown_tick(rep))
      }
      if as_json {
        println(@warden.render_json_report(rep))
      } else {
        println(@warden.render_markdown_tick(rep))
      }
    }
    "gate" => {
      let rep = run_live_tick(root, log_path)
      println(@warden.render_gate_table(rep, strict))
      let code = @warden.gate_exit_code(rep, strict)
      if code != 0 {
        ffi_exit(code)
      }
    }
    _ => {
      println("[warden] ERROR: unknown subcommand: " + cmd)
      print_help()
      ffi_exit(2)
    }
  }
}
