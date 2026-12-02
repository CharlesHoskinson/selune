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
  let stop_flag = file_exists("/run/user/1000/disk-governor/STOP")
  let scratch_exists = file_exists("/mnt/ai-scratch")
  let scratch_b = @utf8.encode("/mnt/ai-scratch")
  let scratch_pct = if scratch_exists {
    let v = ffi_fs_used_pct(scratch_b, scratch_b.length())
    if v < 0 {
      probe_errors.push("/mnt/ai-scratch statvfs failed")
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
fn run_live_tick(
  root : String,
  log_path : String,
  scope : String,
) -> @warden.TickReport {
  let cfg = @warden.PolicyConfig::default()
  let crypto_only = scope == "crypto"
  let (files, walk_flags) = walk_repo_files(root)
  let (host, host_probe_errors) = probe_host(root)
  let findings : Array[@warden.Finding] = []
  let truncated_reads : Array[String] = []
  let failed_reads : Array[String] = []
  let max_read_bytes = 16 * 1024 * 1024

  // 1. Host safety + stale local git branch guard WD-GIT-001 (skipped in --scope crypto)
  if !crypto_only {
    for f in @warden.check_host_safety(host, cfg) {
      findings.push(f)
    }
    match probe_git_branches(root) {
      (Some(branches_txt), Some(wt_txt)) =>
        for f in @warden.check_stale_branches_from_git_outputs(
          branches_txt,
          wt_txt,
        ) {
          findings.push(f)
        }
      _ =>
        if file_exists(join_path(root, ".git")) {
          host_probe_errors.push("git branch/worktree probe failed")
        }
    }
  }

  // 2. Zero-Python check (skipped in --scope crypto)
  if !crypto_only {
    for f in @warden.check_zero_python(files, cfg) {
      findings.push(f)
    }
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
            for f in @warden.check_crypto_unsafe_api(rel, src) {
              findings.push(f)
            }
            for f in @warden.check_negative_crypto_api(rel, src) {
              findings.push(f)
            }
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
          for f in @warden.evaluate_mars_checks(sum, actual) {
            findings.push(f)
          }
        }
      }
    }

    if !crypto_only && is_scannable_text_path(rel, cfg) {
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

  if !crypto_only && attr_high_evidences.length() > 0 {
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
  if !crypto_only {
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
    for f in @warden.check_mtime_staleness(pairs) {
      findings.push(f)
    }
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

  // 5b. SF-01 (`WD-CAG-006`) + `WD-ARENA-001` on RFC 6979 CT & guarded workspace sources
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
          for f in @warden.check_rfc6979_ct_hygiene(ct_rel, ct_src) {
            findings.push(f)
          }
          if ct_rel == "libs/crypto_ffi/csrc/mbcrypto.c" {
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
      Some(mbti_src) =>
        for f in @warden.check_negative_crypto_api(neg_mbti_rel, mbti_src) {
          findings.push(f)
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
        Some(err_src) =>
          for f in @warden.check_error_discard_and_shell_loops(err_rel, err_src) {
            findings.push(f)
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
      Some(hdr_src) =>
        for f in @warden.check_secret_workspace_stack_escape(
          mbcrypto_h_rel,
          hdr_src,
        ) {
          findings.push(f)
        }
    }
  }

  // 6. SIM-6 (`WD-RCPT-001`): OpenSpec JSON receipt integrity check
  for f in @warden.check_receipt_integrity(receipt_entries) {
    findings.push(f)
  }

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

  // 8. Collector completeness & I/O integrity guard (`WD-COLLECT-001..003`)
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

  let scoped_findings = @warden.filter_findings_by_scope(findings, scope)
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

  // Compute next tick number from existing log
  let full_log = join_path(root, log_path)
  let tick_num = match read_file_text(full_log, max_read_bytes) {
    None => 1
    Some(txt) => @warden.parse_watch_log_status(true, txt).total_ticks + 1
  }
  @warden.build_tick_report_with_metrics(
    utc_now(),
    tick_num,
    root,
    host,
    scoped_findings,
    metrics,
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
    "  selune warden tick   [--root DIR] [--log PATH] [--scope all|crypto] [--json] [--append]",
  )
  println("  selune warden gate   [--root DIR] [--scope all|crypto] [--strict]")
  println("  selune warden status [--root DIR] [--log PATH]")
  println("  selune warden brief  [--root DIR] [--log PATH] [--interval MIN]")
  println("")
  println("Defaults: --root .  --log docs/warden/WARDEN-LOG.md  --scope all  --interval 5")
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
  let mut scope = "all"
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
    } else if a == "--scope" && i + 1 < args.length() {
      scope = args[i + 1]
      i = i + 2
    } else if a == "--scope=all" {
      scope = "all"
      i = i + 1
    } else if a == "--scope=crypto" {
      scope = "crypto"
      i = i + 1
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
  if scope != "all" && scope != "crypto" {
    println("[warden] ERROR: invalid --scope '" + scope + "' (expected 'all' or 'crypto')")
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
      let rep = run_live_tick(root, log_path, scope)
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
      let rep = run_live_tick(root, log_path, scope)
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
