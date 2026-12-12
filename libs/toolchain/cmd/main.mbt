///| Native MoonBit 1.0 RC1 host runner & M0 verifier CLI (`hoskinson/agentic_toolchain/cmd`).
///
/// Subcommands:
///   lock-digest [--lock PATH] [--raw]
///   check [--cwd DIR] [--lock PATH] [--frozen] [--deny-warn] [--target T] [--target-dir DIR]
///   test [--cwd DIR] [--lock PATH] [--frozen] [--filter F] [--target T] [--target-dir DIR]
///   info [--cwd DIR] [--lock PATH] [--frozen] [--target T] [--target-dir DIR]
///   prove [--cwd DIR] [--lock PATH] [--frozen] [--why3-config P] [--target-dir DIR]
///   run-ide <subcmd> [args...] [--loc L] [--include-definition] [--apply] [--no-check] [--target T]
///   ide <subcmd> [args...] (alias for run-ide)
///   verify-m0 [--cwd DIR] [--lock PATH] [--runs N] [--scratch-root DIR]
///   m0-repro [--cwd DIR] [--lock PATH] [--runs N] [--scratch-root DIR] (alias for verify-m0)
///   self-test [--cwd DIR] [--lock PATH]

///|
struct RunOutput {
  exit_code : Int
  stdout : String
  stderr : String
}

///|
struct MbtiDigestEntry {
  rel_path : String
  bytes : Int
  sha256 : String
}

///|
struct M0Snapshot {
  run : Int
  check_exit : Int
  info_exit : Int
  check_stdout_stderr_sha256 : String
  check_parsed_sha256 : String
  mbti_files : Array[MbtiDigestEntry]
}

///|
struct M0Report {
  toolchain_digest : String?
  project_dir : String
  runs : Int
  identical_check_bytes : Bool
  identical_parsed_diagnostics : Bool
  identical_mbti_bytes : Bool
  passed : Bool
  snapshots : Array[M0Snapshot]
}

///|
fn write_json_str(buf : StringBuilder, s : String) -> Unit {
  buf.write_char('"')
  for ch in s {
    let cp = ch.to_int()
    match cp {
      34 => buf.write_string("\\\"")
      92 => buf.write_string("\\\\")
      8 => buf.write_string("\\b")
      12 => buf.write_string("\\f")
      10 => buf.write_string("\\n")
      13 => buf.write_string("\\r")
      9 => buf.write_string("\\t")
      _ =>
        if cp < 32 {
          let hex = "0123456789abcdef"
          buf.write_string("\\u00")
          let hi = (cp >> 4) & 0xF
          let lo = cp & 0xF
          buf.write_string(hex[hi:hi + 1].to_owned())
          buf.write_string(hex[lo:lo + 1].to_owned())
        } else {
          buf.write_char(ch)
        }
    }
  }
  buf.write_char('"')
}

///|
fn write_opt_str(buf : StringBuilder, s : String?) -> Unit {
  match s {
    None => buf.write_string("null")
    Some(v) => write_json_str(buf, v)
  }
}

///|
fn write_opt_int(buf : StringBuilder, n : Int?) -> Unit {
  match n {
    None => buf.write_string("null")
    Some(v) => buf.write_string(v.to_string())
  }
}

///|
fn write_source_range(buf : StringBuilder, r : @tc.SourceRange) -> Unit {
  buf.write_string("{\"end\":{\"col\":")
  buf.write_string(r.end.col.to_string())
  buf.write_string(",\"line\":")
  buf.write_string(r.end.line.to_string())
  buf.write_string("},\"start\":{\"col\":")
  buf.write_string(r.start.col.to_string())
  buf.write_string(",\"line\":")
  buf.write_string(r.start.line.to_string())
  buf.write_string("}}")
}

///|
fn write_opt_range(buf : StringBuilder, r : @tc.SourceRange?) -> Unit {
  match r {
    None => buf.write_string("null")
    Some(v) => write_source_range(buf, v)
  }
}

///|
fn write_diagnostic(buf : StringBuilder, d : @tc.Diagnostic) -> Unit {
  buf.write_string("{\"context\":")
  write_json_str(buf, d.context)
  buf.write_string(",\"error_code\":")
  buf.write_string(d.error_code.to_string())
  buf.write_string(",\"level\":")
  write_json_str(buf, d.level)
  buf.write_string(",\"message\":")
  write_json_str(buf, d.message)
  buf.write_string(",\"path\":")
  write_json_str(buf, d.path)
  buf.write_string(",\"range\":")
  write_opt_range(buf, d.range)
  buf.write_char('}')
}

///|
fn check_result_to_json(res : @tc.CheckResult) -> String {
  let buf = StringBuilder()
  buf.write_string("{\"diagnostics\":[")
  for i = 0; i < res.diagnostics.length(); i = i + 1 {
    if i > 0 {
      buf.write_char(',')
    }
    write_diagnostic(buf, res.diagnostics[i])
  }
  buf.write_string("],\"error_count\":")
  buf.write_string(res.error_count.to_string())
  buf.write_string(",\"up_to_date\":")
  buf.write_string(if res.up_to_date { "true" } else { "false" })
  buf.write_string(",\"warning_count\":")
  buf.write_string(res.warning_count.to_string())
  buf.write_char('}')
  buf.to_string()
}

///|
fn test_result_to_json(res : @tc.TestResult) -> String {
  let buf = StringBuilder()
  buf.write_string("{\"failed\":")
  buf.write_string(res.failed.to_string())
  buf.write_string(",\"failures\":[")
  for i = 0; i < res.failures.length(); i = i + 1 {
    if i > 0 {
      buf.write_char(',')
    }
    let f = res.failures[i]
    buf.write_string("{\"filename\":")
    write_json_str(buf, f.filename)
    buf.write_string(",\"index\":")
    write_json_str(buf, f.index)
    buf.write_string(",\"message\":")
    write_json_str(buf, f.message)
    buf.write_string(",\"package\":")
    write_json_str(buf, f.pkg)
    buf.write_string(",\"test_name\":")
    write_json_str(buf, f.test_name)
    buf.write_char('}')
  }
  buf.write_string("],\"passed\":")
  buf.write_string(res.passed.to_string())
  buf.write_string(",\"unsupported\":")
  buf.write_string(res.unsupported.to_string())
  buf.write_string(",\"total\":")
  buf.write_string(res.total.to_string())
  buf.write_char('}')
  buf.to_string()
}

///|
fn prove_status_strings(st : @tc.ProveStatus) -> (String, String) {
  match st {
    Proved => ("proved", "ok")
    Failed => ("failed", "proof_failed")
    MissingSolver(_) => ("tool-error", "missing_solver")
    ToolError(_) => ("tool-error", "prove_error")
  }
}

///|
fn prove_result_to_json(res : @tc.ProveResult) -> String {
  let (status, detail) = prove_status_strings(res.status)
  let buf = StringBuilder()
  buf.write_string("{\"detail\":")
  write_json_str(buf, detail)
  buf.write_string(",\"diagnostics\":[")
  for i = 0; i < res.diagnostics.length(); i = i + 1 {
    if i > 0 {
      buf.write_char(',')
    }
    write_diagnostic(buf, res.diagnostics[i])
  }
  buf.write_string("],\"raw_error\":")
  write_opt_str(buf, res.raw_error)
  buf.write_string(",\"status\":")
  write_json_str(buf, status)
  buf.write_char('}')
  buf.to_string()
}

///|
fn rename_patches_to_json(patches : Array[@tc.RenameFilePatch]) -> String {
  let buf = StringBuilder()
  buf.write_char('[')
  for i = 0; i < patches.length(); i = i + 1 {
    if i > 0 {
      buf.write_char(',')
    }
    let p = patches[i]
    buf.write_string("{\"hunks\":[")
    for j = 0; j < p.hunks.length(); j = j + 1 {
      if j > 0 {
        buf.write_char(',')
      }
      let h = p.hunks[j]
      buf.write_string("{\"added\":[")
      for k = 0; k < h.added.length(); k = k + 1 {
        if k > 0 {
          buf.write_char(',')
        }
        write_json_str(buf, h.added[k])
      }
      buf.write_string("],\"removed\":[")
      for k = 0; k < h.removed.length(); k = k + 1 {
        if k > 0 {
          buf.write_char(',')
        }
        write_json_str(buf, h.removed[k])
      }
      buf.write_string("]}")
    }
    buf.write_string("],\"path\":")
    write_json_str(buf, p.path)
    buf.write_char('}')
  }
  buf.write_char(']')
  buf.to_string()
}

///|
fn outline_items_to_json(items : Array[@tc.OutlineItem]) -> String {
  let buf = StringBuilder()
  buf.write_char('[')
  for i = 0; i < items.length(); i = i + 1 {
    if i > 0 {
      buf.write_char(',')
    }
    let it = items[i]
    buf.write_string("{\"file\":")
    write_json_str(buf, it.file)
    buf.write_string(",\"line\":")
    buf.write_string(it.line.to_string())
    buf.write_string(",\"signature\":")
    write_json_str(buf, it.signature)
    buf.write_char('}')
  }
  buf.write_char(']')
  buf.to_string()
}

///|
fn analyze_items_to_json(items : Array[@tc.AnalyzeItem]) -> String {
  let buf = StringBuilder()
  buf.write_char('[')
  for i = 0; i < items.length(); i = i + 1 {
    if i > 0 {
      buf.write_char(',')
    }
    let it = items[i]
    buf.write_string("{\"note\":")
    write_opt_str(buf, it.note)
    buf.write_string(",\"pkg\":")
    write_json_str(buf, it.pkg)
    buf.write_string(",\"signature\":")
    write_json_str(buf, it.signature)
    buf.write_string(",\"test_usages\":")
    write_opt_int(buf, it.test_usages)
    buf.write_string(",\"total_usages\":")
    write_opt_int(buf, it.total_usages)
    buf.write_char('}')
  }
  buf.write_char(']')
  buf.to_string()
}

///|
fn doc_summary_to_json(doc : @tc.DocSummary) -> String {
  let buf = StringBuilder()
  buf.write_string("{\"module_version\":")
  write_opt_str(buf, doc.module_version)
  buf.write_string(",\"pkg\":")
  write_json_str(buf, doc.pkg)
  buf.write_string(",\"signatures\":[")
  for i = 0; i < doc.signatures.length(); i = i + 1 {
    if i > 0 {
      buf.write_char(',')
    }
    write_json_str(buf, doc.signatures[i])
  }
  buf.write_string("]}")
  buf.to_string()
}

///|
fn write_mbti_map(buf : StringBuilder, entries : Array[MbtiDigestEntry]) -> Unit {
  buf.write_char('{')
  for i = 0; i < entries.length(); i = i + 1 {
    if i > 0 {
      buf.write_char(',')
    }
    let e = entries[i]
    write_json_str(buf, e.rel_path)
    buf.write_string(":{\"bytes\":")
    buf.write_string(e.bytes.to_string())
    buf.write_string(",\"sha256\":")
    write_json_str(buf, e.sha256)
    buf.write_char('}')
  }
  buf.write_char('}')
}

///|
fn path_join(base : String, name : String) -> String {
  if base.is_empty() || base == "." {
    name
  } else if base.has_suffix("/") {
    base + name
  } else {
    base + "/" + name
  }
}

///|
fn path_parent(p : String) -> String {
  let clean = if p.length() > 1 && p.has_suffix("/") {
    p[0:p.length() - 1].to_owned()
  } else {
    p
  }
  let mut last_slash = -1
  for i = 0; i < clean.length(); i = i + 1 {
    if clean[i].to_int() == 47 {
      last_slash = i
    }
  }
  if last_slash < 0 {
    ""
  } else if last_slash == 0 {
    "/"
  } else {
    clean[0:last_slash].to_owned()
  }
}

///|
fn find_toolchain_lock(start_dir : String) -> String? {
  let mut cur = host_realpath(start_dir)
  for _i = 0; _i < 10; _i = _i + 1 {
    let cand = path_join(cur, "toolchain.lock")
    if @fs.path_exists(cand) {
      return Some(cand)
    }
    let parent = path_parent(cur)
    if parent.is_empty() || parent == cur {
      break
    }
    cur = parent
  }
  None
}

///|
fn read_lock_digest(lock_opt : String?, cwd : String) -> (String?, String?) {
  let path_opt = match lock_opt {
    Some(p) => if @fs.path_exists(p) { Some(p) } else { None }
    None => find_toolchain_lock(cwd)
  }
  match path_opt {
    None => (None, None)
    Some(p) => {
      let text = @fs.read_file_to_string(p) catch { _ => return (Some(p), None) }
      (Some(p), Some(@tc.canonical_toolchain_digest(text)))
    }
  }
}

///|
fn sha256_bytes_hex(data : Bytes) -> String {
  @crypto.bytes_to_hex_string(@crypto.sha256(data))
}

///|
fn parse_int_strict(s : String) -> Int? {
  let t = s.trim().to_owned()
  if t.is_empty() {
    return None
  }
  let mut acc = 0
  for ch in t {
    let cp = ch.to_int()
    if cp < 48 || cp > 57 {
      return None
    }
    acc = acc * 10 + (cp - 48)
  }
  Some(acc)
}

///|
fn run_moon_captured(
  args : Array[String],
  cwd : String,
  custom_env : Array[(String, String)]?,
  clear_env : Bool,
) -> RunOutput {
  guard host_is_native() else {
    return {
      exit_code: 127,
      stdout: "",
      stderr: "native target required to execute moon",
    }
  }
  let tmp = match host_mkdtemp("mbt-tc-run-") {
    Some(d) => d
    None =>
      return {
        exit_code: 126,
        stdout: "",
        stderr: "failed to create temp capture directory",
      }
  }
  let out_path = path_join(tmp, "stdout.txt")
  let err_path = path_join(tmp, "stderr.txt")
  let argv : Array[String] = ["moon"]
  for a in args {
    argv.push(a)
  }
  let env_list : Array[(String, String)] = match custom_env {
    Some(e) => e
    None => [("LC_ALL", "C"), ("TZ", "UTC"), ("NO_COLOR", "1")]
  }
  let rc = host_run_cmd(argv, cwd, env_list, clear_env, out_path, err_path)
  let stdout = @fs.read_file_to_string(out_path) catch { _ => "" }
  let stderr = @fs.read_file_to_string(err_path) catch { _ => "" }
  host_rm_rf(tmp)
  { exit_code: rc, stdout, stderr }
}

///|
fn should_skip_dir(name : String) -> Bool {
  name == "_build" || name == ".mooncakes" || name == ".git" || name == "target"
}

///|
fn walk_files_matching(
  root : String,
  rel_prefix : String,
  suffix : String,
  exact_name : String?,
  out : Array[(String, String)],
) -> Unit {
  let cur_dir = if rel_prefix.is_empty() {
    root
  } else {
    path_join(root, rel_prefix)
  }
  let entries = @fs.read_dir(cur_dir) catch { _ => return }
  let sorted : Array[String] = []
  for e in entries {
    sorted.push(e)
  }
  sorted.sort()
  for name in sorted {
    if should_skip_dir(name) {
      continue
    }
    let rel = if rel_prefix.is_empty() { name } else { rel_prefix + "/" + name }
    let full = path_join(root, rel)
    let is_d = @fs.is_dir(full) catch { _ => false }
    if is_d {
      walk_files_matching(root, rel, suffix, exact_name, out)
    } else {
      let matched = match exact_name {
        Some(en) => name == en
        None => name.has_suffix(suffix)
      }
      if matched {
        out.push((rel, full))
      }
    }
  }
}

///|
fn collect_mbti_digests(root : String) -> Array[MbtiDigestEntry] {
  let found : Array[(String, String)] = []
  walk_files_matching(root, "", ".mbti", None, found)
  let res : Array[MbtiDigestEntry] = []
  for pair in found {
    let raw = @fs.read_file_to_bytes(pair.1) catch { _ => continue }
    res.push({
      rel_path: pair.0,
      bytes: raw.length(),
      sha256: sha256_bytes_hex(raw),
    })
  }
  res
}

///|
fn remove_generated_mbtis(root : String) -> Unit {
  let found : Array[(String, String)] = []
  walk_files_matching(root, "", "", Some("pkg.generated.mbti"), found)
  for pair in found {
    @fs.remove_file(pair.1) catch { _ => () }
  }
}

///|
fn mbti_lists_equal(
  a : Array[MbtiDigestEntry],
  b : Array[MbtiDigestEntry],
) -> Bool {
  if a.length() != b.length() {
    return false
  }
  for i = 0; i < a.length(); i = i + 1 {
    if a[i].rel_path != b[i].rel_path ||
      a[i].bytes != b[i].bytes ||
      a[i].sha256 != b[i].sha256 {
      return false
    }
  }
  true
}

///|
fn run_verify_m0(
  project_dir : String,
  runs : Int,
  scratch_root : String?,
  lock_opt : String?,
) -> M0Report {
  let (_, tc_digest) = read_lock_digest(lock_opt, project_dir)
  let snapshots : Array[M0Snapshot] = []
  let owned_scratch : String? = match scratch_root {
    Some(_) => None
    None => host_mkdtemp("mbt-m0-repro-")
  }
  let base_scratch = match scratch_root {
    Some(s) => s
    None =>
      match owned_scratch {
        Some(s) => s
        None => path_join(project_dir, "_build")
      }
  }
  ignore(host_mkdir_p(base_scratch))
  for i = 1; i <= runs; i = i + 1 {
    let tdir = path_join(base_scratch, "m0-run-" + i.to_string())
    if @fs.path_exists(tdir) {
      host_rm_rf(tdir)
    }
    remove_generated_mbtis(project_dir)
    let chk = run_moon_captured(
      ["check", "--output-json", "--target-dir", tdir],
      project_dir,
      None,
      false,
    )
    let inf = run_moon_captured(
      ["info", "--target-dir", tdir],
      project_dir,
      None,
      false,
    )
    let mbtis = collect_mbti_digests(project_dir)
    let combined = chk.stdout + "\n" + chk.stderr
    let parsed_json = try {
      check_result_to_json(@tc.parse_check_json(combined))
    } catch {
      _ => "{\"parse_error\":true}"
    }
    let raw_bytes = @utf8.encode(chk.stdout + chk.stderr)
    snapshots.push({
      run: i,
      check_exit: chk.exit_code,
      info_exit: inf.exit_code,
      check_stdout_stderr_sha256: sha256_bytes_hex(raw_bytes),
      check_parsed_sha256: @tc.sha256_utf8_hex(parsed_json),
      mbti_files: mbtis,
    })
    host_rm_rf(tdir)
  }
  match owned_scratch {
    Some(s) => host_rm_rf(s)
    None => ()
  }
  if snapshots.is_empty() {
    return {
      toolchain_digest: tc_digest,
      project_dir,
      runs,
      identical_check_bytes: false,
      identical_parsed_diagnostics: false,
      identical_mbti_bytes: false,
      passed: false,
      snapshots,
    }
  }
  let first = snapshots[0]
  let mut same_check = true
  let mut same_parsed = true
  let mut same_mbti = true
  for s in snapshots {
    if s.check_stdout_stderr_sha256 != first.check_stdout_stderr_sha256 ||
      s.check_exit != first.check_exit {
      same_check = false
    }
    if s.check_parsed_sha256 != first.check_parsed_sha256 {
      same_parsed = false
    }
    if !mbti_lists_equal(s.mbti_files, first.mbti_files) {
      same_mbti = false
    }
  }
  let passed = first.check_exit == 0 &&
    first.info_exit == 0 &&
    !first.mbti_files.is_empty() &&
    same_check &&
    same_parsed &&
    same_mbti
  {
    toolchain_digest: tc_digest,
    project_dir,
    runs,
    identical_check_bytes: same_check,
    identical_parsed_diagnostics: same_parsed,
    identical_mbti_bytes: same_mbti,
    passed,
    snapshots,
  }
}

///|
fn m0_report_to_json(rep : M0Report) -> String {
  let buf = StringBuilder()
  buf.write_string("{\"gate\":\"M0\",\"identical_check_bytes\":")
  buf.write_string(if rep.identical_check_bytes { "true" } else { "false" })
  buf.write_string(",\"identical_mbti_bytes\":")
  buf.write_string(if rep.identical_mbti_bytes { "true" } else { "false" })
  buf.write_string(",\"identical_parsed_diagnostics\":")
  buf.write_string(
    if rep.identical_parsed_diagnostics { "true" } else { "false" },
  )
  buf.write_string(",\"passed\":")
  buf.write_string(if rep.passed { "true" } else { "false" })
  buf.write_string(",\"project_dir\":")
  write_json_str(buf, rep.project_dir)
  buf.write_string(",\"runs\":")
  buf.write_string(rep.runs.to_string())
  buf.write_string(",\"snapshots\":[")
  for i = 0; i < rep.snapshots.length(); i = i + 1 {
    if i > 0 {
      buf.write_char(',')
    }
    let s = rep.snapshots[i]
    buf.write_string("{\"check_exit\":")
    buf.write_string(s.check_exit.to_string())
    buf.write_string(",\"check_parsed_sha256\":")
    write_json_str(buf, s.check_parsed_sha256)
    buf.write_string(",\"check_stdout_stderr_sha256\":")
    write_json_str(buf, s.check_stdout_stderr_sha256)
    buf.write_string(",\"info_exit\":")
    buf.write_string(s.info_exit.to_string())
    buf.write_string(",\"mbti_files\":")
    write_mbti_map(buf, s.mbti_files)
    buf.write_string(",\"run\":")
    buf.write_string(s.run.to_string())
    buf.write_char('}')
  }
  buf.write_string("],\"toolchain_digest\":")
  write_opt_str(buf, rep.toolchain_digest)
  buf.write_char('}')
  buf.to_string()
}

///|
fn is_json_ide_subcmd(subcmd : String) -> Bool {
  subcmd == "peek-def" ||
  subcmd == "find-references" ||
  subcmd == "hover" ||
  subcmd == "workspace-symbols" ||
  subcmd == "codelens"
}

///|
fn is_valid_ide_subcmd(subcmd : String) -> Bool {
  is_json_ide_subcmd(subcmd) ||
  subcmd == "rename" ||
  subcmd == "outline" ||
  subcmd == "analyze" ||
  subcmd == "doc"
}

///|
fn build_ide_args(
  subcmd : String,
  ide_args : Array[String],
  locs : Array[String],
  include_def : Bool,
  apply_rename : Bool,
  no_check : Bool,
  target : String?,
) -> Array[String] {
  let args : Array[String] = ["ide", subcmd]
  for a in ide_args {
    args.push(a)
  }
  for l in locs {
    args.push("--loc")
    args.push(l)
  }
  if include_def && subcmd == "find-references" {
    args.push("--include-definition")
  }
  if apply_rename && subcmd == "rename" {
    args.push("--apply")
  }
  if is_json_ide_subcmd(subcmd) {
    args.push("--json")
  }
  if no_check {
    args.push("--no-check")
  }
  match target {
    Some(t) => {
      args.push("--target")
      args.push(t)
    }
    None => ()
  }
  args
}

///|
fn parse_ide_to_json(
  subcmd : String,
  ide_args : Array[String],
  stdout : String,
) -> String {
  if is_json_ide_subcmd(subcmd) {
    let trimmed = stdout.trim().to_owned()
    if trimmed.is_empty() {
      "null"
    } else {
      // Validate JSON before emitting verbatim
      try {
        ignore(@json.parse(trimmed))
        trimmed
      } catch {
        _ => {
          let b = StringBuilder()
          write_json_str(b, stdout)
          b.to_string()
        }
      }
    }
  } else if subcmd == "rename" {
    rename_patches_to_json(@tc.parse_rename_patch(stdout))
  } else if subcmd == "outline" {
    let def_file = if ide_args.is_empty() { "" } else { ide_args[0] }
    outline_items_to_json(@tc.parse_outline_text(stdout, default_file=def_file))
  } else if subcmd == "analyze" {
    analyze_items_to_json(@tc.parse_analyze_text(stdout))
  } else if subcmd == "doc" {
    doc_summary_to_json(@tc.parse_doc_text(stdout))
  } else {
    let b = StringBuilder()
    write_json_str(b, stdout)
    b.to_string()
  }
}

///|
fn format_tc_err(e : @tc.ToolchainParseError) -> String {
  match e {
    InvalidLock(msg~) => "InvalidLock(" + msg + ")"
    InvalidRange(input~) => "InvalidRange(" + input + ")"
    InvalidJson(msg~) => "InvalidJson(" + msg + ")"
    InvalidFormat(msg~) => "InvalidFormat(" + msg + ")"
  }
}

///|
fn fail_selftest(msg : String, scratch : String) -> Int {
  host_rm_rf(scratch)
  println("SELF-TEST FAIL: " + msg)
  1
}

///|
fn resolve_toolchain_dir(cwd : String) -> String {
  let abs_cwd = host_realpath(cwd)
  if @fs.path_exists(path_join(abs_cwd, "lock.mbt")) {
    return abs_cwd
  }
  let sub = path_join(abs_cwd, "libs/toolchain")
  if @fs.path_exists(path_join(sub, "lock.mbt")) {
    return sub
  }
  let parent = path_parent(abs_cwd)
  if !parent.is_empty() && @fs.path_exists(path_join(parent, "lock.mbt")) {
    return parent
  }
  abs_cwd
}

///|
fn detect_smt_solver() -> (String?, String) {
  let home = host_getenv("HOME")
  let cur_path = host_getenv("PATH")
  let local_bin = if home.is_empty() { "" } else { path_join(home, ".local/bin") }
  let moon_bin = if home.is_empty() { "" } else { path_join(home, ".moon/bin") }
  let mut full_path = cur_path
  if !local_bin.is_empty() && !full_path.contains(local_bin) {
    full_path = if full_path.is_empty() {
      local_bin
    } else {
      local_bin + ":" + full_path
    }
  }
  if !moon_bin.is_empty() && !full_path.contains(moon_bin) {
    full_path = if full_path.is_empty() {
      moon_bin
    } else {
      moon_bin + ":" + full_path
    }
  }
  let solvers = ["z3", "cvc5", "alt-ergo"]
  for s in solvers {
    let found = host_which(s, full_path)
    if !found.is_empty() {
      return (Some(found), full_path)
    }
  }
  (None, full_path)
}

///|
fn run_self_test(cwd : String, lock_opt : String?) -> Int {
  if !host_is_native() {
    println("ERROR: self-test requires native target")
    return 1
  }
  let tc_dir = resolve_toolchain_dir(cwd)
  let (lock_path_opt, tc_digest_opt) = read_lock_digest(lock_opt, tc_dir)
  let expected_tc = match tc_digest_opt {
    Some(d) => d
    None => {
      println("SELF-TEST FAIL: could not locate toolchain.lock from " + tc_dir)
      return 1
    }
  }
  let scratch = match host_mkdtemp("mbt-tc-selftest-") {
    Some(d) => d
    None => {
      println("SELF-TEST FAIL: mkdtemp failed")
      return 1
    }
  }
  let mut checks_verified = 0

  // 1. lock-digest parses cleanly
  match lock_path_opt {
    Some(lp) => {
      let lock_txt = @fs.read_file_to_string(lp) catch {
        _ => return fail_selftest("cannot read lock file", scratch)
      }
      ignore(
        @tc.parse_toolchain_lock(lock_txt) catch {
          err =>
            return fail_selftest(
              "parse_toolchain_lock failed: " + format_tc_err(err),
              scratch,
            )
        },
      )
      checks_verified = checks_verified + 1
    }
    None => return fail_selftest("missing lock path", scratch)
  }

  // 2. moon check --output-json --deny-warn (populates default _build index for moon ide)
  let chk_tdir = path_join(scratch, "chk")
  let chk_raw = run_moon_captured(
    ["check", "--output-json", "--deny-warn"],
    tc_dir,
    None,
    false,
  )
  if chk_raw.exit_code != 0 {
    return fail_selftest(
      "check failed exit=" +
      chk_raw.exit_code.to_string() +
      " stderr=" +
      chk_raw.stderr,
      scratch,
    )
  }
  let chk = @tc.parse_check_json(chk_raw.stdout + "\n" + chk_raw.stderr) catch {
    err =>
      return fail_selftest("parse_check_json: " + format_tc_err(err), scratch)
  }
  if chk.error_count != 0 || chk.warning_count != 0 {
    return fail_selftest("check reported errors or warnings", scratch)
  }
  checks_verified = checks_verified + 1

  // 3. moon test --test-failure-json
  let tst_tdir = path_join(scratch, "tst")
  let tst_raw = run_moon_captured(
    ["test", "--test-failure-json", "--target-dir", tst_tdir],
    tc_dir,
    None,
    false,
  )
  if tst_raw.exit_code != 0 {
    return fail_selftest(
      "test failed exit=" +
      tst_raw.exit_code.to_string() +
      " out=" +
      tst_raw.stdout +
      " err=" +
      tst_raw.stderr,
      scratch,
    )
  }
  let tst = @tc.parse_test_output(tst_raw.stdout + "\n" + tst_raw.stderr) catch {
    err =>
      return fail_selftest("parse_test_output: " + format_tc_err(err), scratch)
  }
  if tst.failed != 0 || tst.passed < 6 {
    return fail_selftest(
      "unexpected test counts passed=" +
      tst.passed.to_string() +
      " failed=" +
      tst.failed.to_string(),
      scratch,
    )
  }
  checks_verified = checks_verified + 1

  // 4. moon info
  let inf_raw = run_moon_captured(
    ["info", "--target-dir", chk_tdir],
    tc_dir,
    None,
    false,
  )
  if inf_raw.exit_code != 0 {
    return fail_selftest("moon info failed", scratch)
  }
  let mbtis = collect_mbti_digests(tc_dir)
  let mut has_root_mbti = false
  for m in mbtis {
    if m.rel_path == "pkg.generated.mbti" {
      has_root_mbti = true
    }
  }
  if !has_root_mbti {
    return fail_selftest("pkg.generated.mbti not generated", scratch)
  }
  checks_verified = checks_verified + 1

  // 5. moon ide peek-def
  let peek_raw = run_moon_captured(
    ["ide", "peek-def", "canonical_toolchain_digest", "--json", "--no-check"],
    tc_dir,
    None,
    false,
  )
  if peek_raw.exit_code != 0 {
    return fail_selftest("ide peek-def failed: " + peek_raw.stderr, scratch)
  }
  let defs = @tc.parse_peek_def_json(peek_raw.stdout) catch {
    err =>
      return fail_selftest("parse_peek_def_json: " + format_tc_err(err), scratch)
  }
  if defs.length() != 1 || !defs[0].path.has_suffix("lock.mbt") {
    return fail_selftest("unexpected peek-def result", scratch)
  }
  checks_verified = checks_verified + 1

  // 6. moon ide find-references
  let refs_raw = run_moon_captured(
    [
      "ide",
      "find-references",
      "canonical_toolchain_digest",
      "--json",
      "--no-check",
    ],
    tc_dir,
    None,
    false,
  )
  if refs_raw.exit_code != 0 {
    return fail_selftest("ide find-references failed", scratch)
  }
  let refs = @tc.parse_find_references_json(refs_raw.stdout) catch {
    err =>
      return fail_selftest(
        "parse_find_references_json: " + format_tc_err(err),
        scratch,
      )
  }
  let mut has_test_ref = false
  for r in refs {
    if r.is_test {
      has_test_ref = true
    }
  }
  if refs.is_empty() || !has_test_ref {
    return fail_selftest("expected >=1 test reference", scratch)
  }
  checks_verified = checks_verified + 1

  // 7. moon ide rename (dry-run)
  let ren_raw = run_moon_captured(
    [
      "ide",
      "rename",
      "canonical_toolchain_digest",
      "compute_tc_digest",
      "--no-check",
    ],
    tc_dir,
    None,
    false,
  )
  if ren_raw.exit_code != 0 {
    return fail_selftest("ide rename failed", scratch)
  }
  let patches = @tc.parse_rename_patch(ren_raw.stdout)
  let mut ren_has_lock = false
  for p in patches {
    if p.path.has_suffix("lock.mbt") {
      ren_has_lock = true
    }
  }
  if patches.length() < 2 || !ren_has_lock {
    return fail_selftest("unexpected rename patch result", scratch)
  }
  checks_verified = checks_verified + 1

  // 8. moon ide hover
  let hover_loc = "./lock.mbt:" +
    defs[0].range.start.line.to_string() +
    ":" +
    defs[0].range.start.col.to_string()
  let hov_raw = run_moon_captured(
    ["ide", "hover", "--loc", hover_loc, "--json", "--no-check"],
    tc_dir,
    None,
    false,
  )
  if hov_raw.exit_code != 0 {
    return fail_selftest("ide hover failed: " + hov_raw.stderr, scratch)
  }
  let hov = @tc.parse_hover_json(hov_raw.stdout) catch {
    err =>
      return fail_selftest("parse_hover_json: " + format_tc_err(err), scratch)
  }
  if hov.contents.is_empty() {
    return fail_selftest("empty hover contents", scratch)
  }
  checks_verified = checks_verified + 1

  // 9. moon ide outline
  let out_raw = run_moon_captured(
    ["ide", "outline", "./lock.mbt", "--no-check"],
    tc_dir,
    None,
    false,
  )
  if out_raw.exit_code != 0 {
    return fail_selftest("ide outline failed", scratch)
  }
  let outlines = @tc.parse_outline_text(
    out_raw.stdout,
    default_file="./lock.mbt",
  )
  let mut out_ok = false
  for it in outlines {
    if it.signature.contains("canonical_toolchain_digest") {
      out_ok = true
    }
  }
  if !out_ok {
    return fail_selftest("outline missing canonical_toolchain_digest", scratch)
  }
  checks_verified = checks_verified + 1

  // 10. moon ide analyze
  let ana_raw = run_moon_captured(
    ["ide", "analyze", "--no-check"],
    tc_dir,
    None,
    false,
  )
  if ana_raw.exit_code != 0 {
    return fail_selftest("ide analyze failed", scratch)
  }
  let anas = @tc.parse_analyze_text(ana_raw.stdout)
  let mut ana_ok = false
  for it in anas {
    if it.signature.contains("canonical_toolchain_digest") {
      ana_ok = true
    }
  }
  if !ana_ok {
    return fail_selftest("analyze missing canonical_toolchain_digest", scratch)
  }
  checks_verified = checks_verified + 1

  // 11. moon ide doc
  let doc_raw = run_moon_captured(
    ["ide", "doc", "canonical_toolchain_digest", "--no-check"],
    tc_dir,
    None,
    false,
  )
  if doc_raw.exit_code != 0 {
    return fail_selftest("ide doc failed", scratch)
  }
  let doc = @tc.parse_doc_text(doc_raw.stdout)
  if doc.pkg != "hoskinson/agentic_toolchain" || doc.signatures.is_empty() {
    return fail_selftest("unexpected ide doc output", scratch)
  }
  checks_verified = checks_verified + 1

  // 12. moon ide workspace-symbols
  let ws_raw = run_moon_captured(
    ["ide", "workspace-symbols", "ToolchainLock", "--json", "--no-check"],
    tc_dir,
    None,
    false,
  )
  if ws_raw.exit_code != 0 {
    return fail_selftest("ide workspace-symbols failed", scratch)
  }
  let syms = @tc.parse_workspace_symbols_json(ws_raw.stdout) catch {
    err =>
      return fail_selftest(
        "parse_workspace_symbols_json: " + format_tc_err(err),
        scratch,
      )
  }
  let mut ws_ok = false
  for s in syms {
    if s.name.contains("ToolchainLock") {
      ws_ok = true
    }
  }
  if !ws_ok {
    return fail_selftest("workspace-symbols missing ToolchainLock", scratch)
  }
  checks_verified = checks_verified + 1

  // 13. moon ide codelens
  let cl_raw = run_moon_captured(
    ["ide", "codelens", "./lock.mbt", "--json", "--no-check"],
    tc_dir,
    None,
    false,
  )
  if cl_raw.exit_code != 0 {
    return fail_selftest("ide codelens failed", scratch)
  }
  let cl = @tc.parse_codelens_json(cl_raw.stdout) catch {
    err =>
      return fail_selftest("parse_codelens_json: " + format_tc_err(err), scratch)
  }
  if cl.is_empty() {
    return fail_selftest("codelens returned empty array", scratch)
  }
  checks_verified = checks_verified + 1

  // 14a. moon prove with solver-less isolated PATH -> honest MissingSolver / tool-error
  let pdir = path_join(scratch, "valid_prove")
  let empty_bin = path_join(scratch, "empty_bin")
  ignore(host_mkdir_p(pdir))
  ignore(host_mkdir_p(empty_bin))
  @fs.write_string_to_file(
    path_join(pdir, "moon.mod"),
    "name = \"hoskinson/prove_probe\"\nversion = \"0.1.0\"\n",
  ) catch {
    _ => return fail_selftest("failed writing prove moon.mod", scratch)
  }
  @fs.write_string_to_file(
    path_join(pdir, "moon.pkg"),
    "proof_enabled = true\n",
  ) catch {
    _ => return fail_selftest("failed writing prove moon.pkg", scratch)
  }
  @fs.write_string_to_file(
    path_join(pdir, "lib.mbt"),
    "///|\npub fn inc(x : Int) -> Int where {\n  proof_require: x < 100,\n  proof_ensure: r => r == x + 1,\n} {\n  x + 1\n}\n",
  ) catch {
    _ => return fail_selftest("failed writing prove lib.mbt", scratch)
  }
  let home = host_getenv("HOME")
  let moon_bin = path_join(home, ".moon/bin")
  let tmpdir = host_getenv("TMPDIR")
  let solverless_env : Array[(String, String)] = [
    ("HOME", home),
    ("PATH", moon_bin + ":" + empty_bin),
    ("LC_ALL", "C"),
    ("TZ", "UTC"),
    ("NO_COLOR", "1"),
  ]
  if !tmpdir.is_empty() {
    solverless_env.push(("TMPDIR", tmpdir))
  }
  let prv_missing_raw = run_moon_captured(
    ["prove", "--output-json"],
    pdir,
    Some(solverless_env),
    true,
  )
  if prv_missing_raw.exit_code == 0 {
    return fail_selftest(
      "expected non-zero exit for solver-less moon prove",
      scratch,
    )
  }
  let prv_missing = @tc.parse_prove_output(
    prv_missing_raw.exit_code,
    prv_missing_raw.stdout + "\n" + prv_missing_raw.stderr,
  ) catch {
    err =>
      return fail_selftest("parse_prove_output: " + format_tc_err(err), scratch)
  }
  let (ms_status, ms_detail) = prove_status_strings(prv_missing.status)
  if ms_status != "tool-error" || ms_detail != "missing_solver" {
    return fail_selftest(
      "expected missing_solver, got " + ms_status + "/" + ms_detail,
      scratch,
    )
  }
  checks_verified = checks_verified + 1

  // 14b. moon prove with installed SMT solver (valid + invalid contract)
  let (detected_solver, solver_path) = detect_smt_solver()
  let mut live_solver_tested = false
  match detected_solver {
    Some(_) => {
      let solver_env : Array[(String, String)] = [
        ("PATH", solver_path),
        ("LC_ALL", "C"),
        ("TZ", "UTC"),
        ("NO_COLOR", "1"),
      ]
      let prv_ok_raw = run_moon_captured(
        ["prove", "--output-json"],
        pdir,
        Some(solver_env),
        false,
      )
      if prv_ok_raw.exit_code != 0 {
        return fail_selftest(
          "live solver prove failed: " +
          prv_ok_raw.stdout +
          "\n" +
          prv_ok_raw.stderr,
          scratch,
        )
      }
      let prv_ok = @tc.parse_prove_output(
        prv_ok_raw.exit_code,
        prv_ok_raw.stdout + "\n" + prv_ok_raw.stderr,
      ) catch {
        err =>
          return fail_selftest(
            "parse_prove_output (ok): " + format_tc_err(err),
            scratch,
          )
      }
      let (ok_st, ok_det) = prove_status_strings(prv_ok.status)
      if ok_st != "proved" || ok_det != "ok" {
        return fail_selftest(
          "expected proved/ok, got " + ok_st + "/" + ok_det,
          scratch,
        )
      }
      checks_verified = checks_verified + 1

      let bad_dir = path_join(scratch, "invalid_prove")
      ignore(host_mkdir_p(bad_dir))
      @fs.write_string_to_file(
        path_join(bad_dir, "moon.mod"),
        "name = \"hoskinson/prove_bad\"\nversion = \"0.1.0\"\n",
      ) catch {
        _ => return fail_selftest("failed writing bad prove moon.mod", scratch)
      }
      @fs.write_string_to_file(
        path_join(bad_dir, "moon.pkg"),
        "proof_enabled = true\n",
      ) catch {
        _ => return fail_selftest("failed writing bad prove moon.pkg", scratch)
      }
      @fs.write_string_to_file(
        path_join(bad_dir, "lib.mbt"),
        "///|\npub fn bad_inc(x : Int) -> Int where {\n  proof_require: x < 100,\n  proof_ensure: r => r == x + 2,\n} {\n  x + 1\n}\n",
      ) catch {
        _ => return fail_selftest("failed writing bad prove lib.mbt", scratch)
      }
      let prv_bad_raw = run_moon_captured(
        ["prove", "--output-json"],
        bad_dir,
        Some(solver_env),
        false,
      )
      if prv_bad_raw.exit_code == 0 {
        return fail_selftest(
          "expected non-zero exit for invalid contract",
          scratch,
        )
      }
      let prv_bad = @tc.parse_prove_output(
        prv_bad_raw.exit_code,
        prv_bad_raw.stdout + "\n" + prv_bad_raw.stderr,
      ) catch {
        err =>
          return fail_selftest(
            "parse_prove_output (bad): " + format_tc_err(err),
            scratch,
          )
      }
      let (bad_st, _) = prove_status_strings(prv_bad.status)
      if bad_st == "proved" {
        return fail_selftest("invalid contract falsely reported proved", scratch)
      }
      checks_verified = checks_verified + 1
      live_solver_tested = true
    }
    None => ()
  }

  // 15. M0 3-run byte-identical reproducibility gate
  let m0_scratch = path_join(scratch, "m0")
  let m0 = run_verify_m0(tc_dir, 3, Some(m0_scratch), lock_opt)
  if !m0.passed ||
    !m0.identical_check_bytes ||
    !m0.identical_mbti_bytes ||
    m0.snapshots.length() != 3 {
    return fail_selftest("M0 gate failed: " + m0_report_to_json(m0), scratch)
  }
  checks_verified = checks_verified + 1

  let mut m0_mbti_sha = ""
  for m in m0.snapshots[0].mbti_files {
    if m.rel_path == "pkg.generated.mbti" {
      m0_mbti_sha = m.sha256
    }
  }
  host_rm_rf(scratch)

  let summary = StringBuilder()
  summary.write_string("{\"checks_verified\":")
  summary.write_string(checks_verified.to_string())
  summary.write_string(",\"detected_solver\":")
  write_opt_str(summary, detected_solver)
  summary.write_string(",\"live_solver_tested\":")
  summary.write_string(if live_solver_tested { "true" } else { "false" })
  summary.write_string(",\"live_tests\":\"PASS\",\"m0_check_sha256\":")
  write_json_str(summary, m0.snapshots[0].check_stdout_stderr_sha256)
  summary.write_string(",\"m0_mbti_sha256\":")
  write_json_str(summary, m0_mbti_sha)
  summary.write_string(",\"toolchain_digest\":")
  write_json_str(summary, expected_tc)
  summary.write_char('}')
  println(summary.to_string())
  0
}

///|
fn print_usage() -> Unit {
  println(
    "Usage: toolchain-cli [--cwd DIR] [--lock PATH] <subcommand> [options]\nSubcommands:\n  lock-digest [--raw]\n  verify-m0 [--runs N] [--scratch-root DIR]\n  run-ide <subcmd> [args...] [--loc L] [--include-definition] [--apply] [--no-check] [--target T]\n  self-test\n  check [--frozen] [--deny-warn] [--target T] [--target-dir DIR]\n  test [--frozen] [--filter F] [--target T] [--target-dir DIR]\n  info [--frozen] [--target T] [--target-dir DIR]\n  prove [--frozen] [--why3-config P] [--target-dir DIR]",
  )
}

///|
fn main {
  let args = @env.args()
  if args.length() < 2 {
    print_usage()
    @env.exit(2)
  }
  let mut cwd = "."
  let mut lock_opt : String? = None
  let mut idx = 1
  while idx < args.length() {
    let a = args[idx]
    if a == "--cwd" && idx + 1 < args.length() {
      cwd = args[idx + 1]
      idx = idx + 2
    } else if a == "--lock" && idx + 1 < args.length() {
      lock_opt = Some(args[idx + 1])
      idx = idx + 2
    } else if a == "-h" || a == "--help" {
      print_usage()
      @env.exit(0)
    } else {
      break
    }
  }
  if idx >= args.length() {
    print_usage()
    @env.exit(2)
  }
  let cmd = args[idx]
  idx = idx + 1

  if cmd == "lock-digest" {
    let mut raw_only = false
    while idx < args.length() {
      let a = args[idx]
      if a == "--lock" && idx + 1 < args.length() {
        lock_opt = Some(args[idx + 1])
        idx = idx + 2
      } else if a == "--cwd" && idx + 1 < args.length() {
        cwd = args[idx + 1]
        idx = idx + 2
      } else if a == "--raw" {
        raw_only = true
        idx = idx + 1
      } else {
        idx = idx + 1
      }
    }
    let (lp_opt, dig_opt) = read_lock_digest(lock_opt, cwd)
    match (lp_opt, dig_opt) {
      (Some(lp), Some(dig)) => {
        if raw_only {
          println(dig)
        } else {
          let buf = StringBuilder()
          buf.write_string("{\"lock_path\":")
          write_json_str(buf, lp)
          buf.write_string(",\"toolchain_digest\":")
          write_json_str(buf, dig)
          buf.write_char('}')
          println(buf.to_string())
        }
        @env.exit(0)
      }
      _ => {
        println("ERROR: unable to locate or read toolchain.lock")
        @env.exit(1)
      }
    }
  } else if cmd == "verify-m0" || cmd == "m0-repro" {
    let mut runs = 3
    let mut scratch_root : String? = None
    while idx < args.length() {
      let a = args[idx]
      if a == "--runs" && idx + 1 < args.length() {
        runs = match parse_int_strict(args[idx + 1]) {
          Some(n) => if n > 0 { n } else { 3 }
          None => 3
        }
        idx = idx + 2
      } else if a == "--scratch-root" && idx + 1 < args.length() {
        scratch_root = Some(args[idx + 1])
        idx = idx + 2
      } else if a == "--cwd" && idx + 1 < args.length() {
        cwd = args[idx + 1]
        idx = idx + 2
      } else if a == "--lock" && idx + 1 < args.length() {
        lock_opt = Some(args[idx + 1])
        idx = idx + 2
      } else {
        idx = idx + 1
      }
    }
    let rep = run_verify_m0(host_realpath(cwd), runs, scratch_root, lock_opt)
    println(m0_report_to_json(rep))
    @env.exit(if rep.passed { 0 } else { 1 })
  } else if cmd == "run-ide" || cmd == "ide" {
    if idx >= args.length() {
      println("ERROR: missing moon ide subcommand")
      @env.exit(2)
    }
    let subcmd = args[idx]
    idx = idx + 1
    if !is_valid_ide_subcmd(subcmd) {
      println("ERROR: unsupported moon ide subcommand: " + subcmd)
      @env.exit(2)
    }
    let ide_args : Array[String] = []
    let locs : Array[String] = []
    let mut include_def = false
    let mut apply_rename = false
    let mut no_check = false
    let mut target : String? = None
    while idx < args.length() {
      let a = args[idx]
      if a == "--loc" && idx + 1 < args.length() {
        locs.push(args[idx + 1])
        idx = idx + 2
      } else if a == "--include-definition" {
        include_def = true
        idx = idx + 1
      } else if a == "--apply" {
        apply_rename = true
        idx = idx + 1
      } else if a == "--no-check" {
        no_check = true
        idx = idx + 1
      } else if a == "--target" && idx + 1 < args.length() {
        target = Some(args[idx + 1])
        idx = idx + 2
      } else if a == "--cwd" && idx + 1 < args.length() {
        cwd = args[idx + 1]
        idx = idx + 2
      } else if a == "--lock" && idx + 1 < args.length() {
        lock_opt = Some(args[idx + 1])
        idx = idx + 2
      } else {
        ide_args.push(a)
        idx = idx + 1
      }
    }
    let (_, tc_dig) = read_lock_digest(lock_opt, cwd)
    let margs = build_ide_args(
      subcmd,
      ide_args,
      locs,
      include_def,
      apply_rename,
      no_check,
      target,
    )
    let raw = run_moon_captured(margs, host_realpath(cwd), None, false)
    let parsed_json = parse_ide_to_json(subcmd, ide_args, raw.stdout)
    let buf = StringBuilder()
    buf.write_string("{\"exit_code\":")
    buf.write_string(raw.exit_code.to_string())
    buf.write_string(",\"parsed\":")
    buf.write_string(parsed_json)
    buf.write_string(",\"stderr\":")
    write_json_str(buf, raw.stderr)
    buf.write_string(",\"subcmd\":")
    write_json_str(buf, subcmd)
    buf.write_string(",\"toolchain_digest\":")
    write_opt_str(buf, tc_dig)
    buf.write_char('}')
    println(buf.to_string())
    @env.exit(if raw.exit_code == 0 { 0 } else { 1 })
  } else if cmd == "check" {
    let mut frozen = false
    let mut deny_warn = false
    let mut target : String? = None
    let mut target_dir : String? = None
    while idx < args.length() {
      let a = args[idx]
      if a == "--frozen" {
        frozen = true
        idx = idx + 1
      } else if a == "--deny-warn" {
        deny_warn = true
        idx = idx + 1
      } else if a == "--target" && idx + 1 < args.length() {
        target = Some(args[idx + 1])
        idx = idx + 2
      } else if a == "--target-dir" && idx + 1 < args.length() {
        target_dir = Some(args[idx + 1])
        idx = idx + 2
      } else if a == "--cwd" && idx + 1 < args.length() {
        cwd = args[idx + 1]
        idx = idx + 2
      } else if a == "--lock" && idx + 1 < args.length() {
        lock_opt = Some(args[idx + 1])
        idx = idx + 2
      } else {
        idx = idx + 1
      }
    }
    let margs : Array[String] = ["check", "--output-json"]
    if frozen {
      margs.push("--frozen")
    }
    if deny_warn {
      margs.push("--deny-warn")
    }
    match target {
      Some(t) => {
        margs.push("--target")
        margs.push(t)
      }
      None => ()
    }
    match target_dir {
      Some(td) => {
        margs.push("--target-dir")
        margs.push(td)
      }
      None => ()
    }
    let (_, tc_dig) = read_lock_digest(lock_opt, cwd)
    let raw = run_moon_captured(margs, host_realpath(cwd), None, false)
    let parsed_str = try {
      check_result_to_json(
        @tc.parse_check_json(raw.stdout + "\n" + raw.stderr),
      )
    } catch {
      _ => "{\"parse_error\":true}"
    }
    let buf = StringBuilder()
    buf.write_string("{\"exit_code\":")
    buf.write_string(raw.exit_code.to_string())
    buf.write_string(",\"parsed\":")
    buf.write_string(parsed_str)
    buf.write_string(",\"toolchain_digest\":")
    write_opt_str(buf, tc_dig)
    buf.write_char('}')
    println(buf.to_string())
    @env.exit(if raw.exit_code == 0 { 0 } else { 1 })
  } else if cmd == "test" {
    let mut frozen = false
    let mut filter : String? = None
    let mut target : String? = None
    let mut target_dir : String? = None
    while idx < args.length() {
      let a = args[idx]
      if a == "--frozen" {
        frozen = true
        idx = idx + 1
      } else if a == "--filter" && idx + 1 < args.length() {
        filter = Some(args[idx + 1])
        idx = idx + 2
      } else if a == "--target" && idx + 1 < args.length() {
        target = Some(args[idx + 1])
        idx = idx + 2
      } else if a == "--target-dir" && idx + 1 < args.length() {
        target_dir = Some(args[idx + 1])
        idx = idx + 2
      } else if a == "--cwd" && idx + 1 < args.length() {
        cwd = args[idx + 1]
        idx = idx + 2
      } else if a == "--lock" && idx + 1 < args.length() {
        lock_opt = Some(args[idx + 1])
        idx = idx + 2
      } else {
        idx = idx + 1
      }
    }
    let margs : Array[String] = ["test", "--test-failure-json"]
    if frozen {
      margs.push("--frozen")
    }
    match filter {
      Some(f) => {
        margs.push("-f")
        margs.push(f)
      }
      None => ()
    }
    match target {
      Some(t) => {
        margs.push("--target")
        margs.push(t)
      }
      None => ()
    }
    match target_dir {
      Some(td) => {
        margs.push("--target-dir")
        margs.push(td)
      }
      None => ()
    }
    let (_, tc_dig) = read_lock_digest(lock_opt, cwd)
    let raw = run_moon_captured(margs, host_realpath(cwd), None, false)
    let parsed_str = try {
      test_result_to_json(
        @tc.parse_test_output(raw.stdout + "\n" + raw.stderr),
      )
    } catch {
      _ => "{\"parse_error\":true}"
    }
    let buf = StringBuilder()
    buf.write_string("{\"exit_code\":")
    buf.write_string(raw.exit_code.to_string())
    buf.write_string(",\"parsed\":")
    buf.write_string(parsed_str)
    buf.write_string(",\"toolchain_digest\":")
    write_opt_str(buf, tc_dig)
    buf.write_char('}')
    println(buf.to_string())
    @env.exit(if raw.exit_code == 0 { 0 } else { 1 })
  } else if cmd == "info" {
    let mut frozen = false
    let mut target : String? = None
    let mut target_dir : String? = None
    while idx < args.length() {
      let a = args[idx]
      if a == "--frozen" {
        frozen = true
        idx = idx + 1
      } else if a == "--target" && idx + 1 < args.length() {
        target = Some(args[idx + 1])
        idx = idx + 2
      } else if a == "--target-dir" && idx + 1 < args.length() {
        target_dir = Some(args[idx + 1])
        idx = idx + 2
      } else if a == "--cwd" && idx + 1 < args.length() {
        cwd = args[idx + 1]
        idx = idx + 2
      } else if a == "--lock" && idx + 1 < args.length() {
        lock_opt = Some(args[idx + 1])
        idx = idx + 2
      } else {
        idx = idx + 1
      }
    }
    let margs : Array[String] = ["info"]
    if frozen {
      margs.push("--frozen")
    }
    match target {
      Some(t) => {
        margs.push("--target")
        margs.push(t)
      }
      None => ()
    }
    match target_dir {
      Some(td) => {
        margs.push("--target-dir")
        margs.push(td)
      }
      None => ()
    }
    let abs_cwd = host_realpath(cwd)
    let (_, tc_dig) = read_lock_digest(lock_opt, abs_cwd)
    let raw = run_moon_captured(margs, abs_cwd, None, false)
    let mbtis = collect_mbti_digests(abs_cwd)
    let buf = StringBuilder()
    buf.write_string("{\"exit_code\":")
    buf.write_string(raw.exit_code.to_string())
    buf.write_string(",\"mbti_files\":")
    write_mbti_map(buf, mbtis)
    buf.write_string(",\"toolchain_digest\":")
    write_opt_str(buf, tc_dig)
    buf.write_char('}')
    println(buf.to_string())
    @env.exit(if raw.exit_code == 0 { 0 } else { 1 })
  } else if cmd == "prove" {
    let mut frozen = false
    let mut why3_cfg : String? = None
    let mut target_dir : String? = None
    while idx < args.length() {
      let a = args[idx]
      if a == "--frozen" {
        frozen = true
        idx = idx + 1
      } else if a == "--why3-config" && idx + 1 < args.length() {
        why3_cfg = Some(args[idx + 1])
        idx = idx + 2
      } else if a == "--target-dir" && idx + 1 < args.length() {
        target_dir = Some(args[idx + 1])
        idx = idx + 2
      } else if a == "--cwd" && idx + 1 < args.length() {
        cwd = args[idx + 1]
        idx = idx + 2
      } else if a == "--lock" && idx + 1 < args.length() {
        lock_opt = Some(args[idx + 1])
        idx = idx + 2
      } else {
        idx = idx + 1
      }
    }
    let margs : Array[String] = ["prove", "--output-json"]
    if frozen {
      margs.push("--frozen")
    }
    match why3_cfg {
      Some(w) => {
        margs.push("--why3-config")
        margs.push(w)
      }
      None => ()
    }
    match target_dir {
      Some(td) => {
        margs.push("--target-dir")
        margs.push(td)
      }
      None => ()
    }
    let (_, tc_dig) = read_lock_digest(lock_opt, cwd)
    let raw = run_moon_captured(margs, host_realpath(cwd), None, false)
    let parsed_str = try {
      prove_result_to_json(
        @tc.parse_prove_output(raw.exit_code, raw.stdout + "\n" + raw.stderr),
      )
    } catch {
      _ => "{\"parse_error\":true}"
    }
    let buf = StringBuilder()
    buf.write_string("{\"exit_code\":")
    buf.write_string(raw.exit_code.to_string())
    buf.write_string(",\"parsed\":")
    buf.write_string(parsed_str)
    buf.write_string(",\"toolchain_digest\":")
    write_opt_str(buf, tc_dig)
    buf.write_char('}')
    println(buf.to_string())
    @env.exit(if raw.exit_code == 0 { 0 } else { 1 })
  } else if cmd == "self-test" {
    while idx < args.length() {
      let a = args[idx]
      if a == "--cwd" && idx + 1 < args.length() {
        cwd = args[idx + 1]
        idx = idx + 2
      } else if a == "--lock" && idx + 1 < args.length() {
        lock_opt = Some(args[idx + 1])
        idx = idx + 2
      } else {
        idx = idx + 1
      }
    }
    let rc = run_self_test(cwd, lock_opt)
    @env.exit(rc)
  } else {
    println("ERROR: unknown subcommand: " + cmd)
    print_usage()
    @env.exit(2)
  }
}
