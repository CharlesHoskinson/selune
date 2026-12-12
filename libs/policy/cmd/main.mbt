///| Pure MoonBit 1.0 RC1 Native CLI for `hoskinson/agentic_policy` (M5 Integrity Gates).
/// Directly invokes `libs/policy/policy_engine.mbt` (`@policy.*`) and runs compiler
/// inventory & scoped mutation testing strictly inside hermetic `bwrap` sandboxes.

///|
let reviewer_keyring_env : String = "SELUNE_REVIEWER_KEYRING_FILE"

///|
let min_key_len : Int = 16

///|
fn trust_class_to_string(tc : @policy.TrustClass) -> String {
  match tc {
    Implementation => "implementation"
    MoonBitTest => "moonbit_test"
    ProofPredicateMbtp => "proof_predicate_mbtp"
    QuintSpec => "quint_spec"
    SnapshotGolden => "snapshot_golden"
    PackageManifest => "package_manifest"
    HeldOutTest => "held_out_test"
  }
}

///|
fn violation_kind_to_string(vk : @policy.ViolationKind) -> String {
  match vk {
    HeldOutProtected => "held_out_protected"
    DeletedTest => "deleted_test"
    SkippedTest => "skipped_test"
    BroadenedSnapshot => "broadened_snapshot"
    AddedProofAxiomatized => "added_proof_axiomatized"
    ProofDisabled => "proof_disabled"
    WeakenedContract => "weakened_contract"
    OperatorOverloadCheat => "operator_overload_cheat"
    WeakenedQuickcheck => "weakened_quickcheck"
    ProtectedManifestModified => "protected_manifest_modified"
    TestInventoryViolation => "test_inventory_violation"
    UnauthorizedProtectedPath => "unauthorized_protected_path"
    InvalidReviewAuthorization => "invalid_review_authorization"
    WeakeningNotApproved => "weakening_not_explicitly_approved"
  }
}

///|
fn mutant_status_to_string(st : @policy.MutantStatus) -> String {
  match st {
    Killed => "killed"
    Survived => "survived"
    CompileError => "compile_error"
    Timeout => "timeout"
    ToolError => "tool-error"
  }
}

///|
fn token_to_json(tok : @policy.ReviewToken) -> Json {
  let obj : Map[String, Json] = Map([])
  obj["reviewer_id"] = Json::string(tok.reviewer_id)
  obj["scope_paths"] = Json::array(tok.scope_paths.map(Json::string))
  obj["spec_diff_digest"] = Json::string(tok.spec_diff_digest)
  obj["saw_implementation_diff"] = Json::boolean(tok.saw_implementation_diff)
  obj["approved_weakening"] = Json::boolean(tok.approved_weakening)
  obj["signature"] = Json::string(tok.signature)
  Json::object(obj)
}

///|
fn parse_review_token_json(j : Json) -> @policy.ReviewToken? {
  match j {
    Object(obj) => {
      let reviewer_id = match obj.get("reviewer_id") {
        Some(String(s)) => s
        _ => ""
      }
      let scope_paths : Array[String] = []
      match obj.get("scope_paths") {
        Some(Array(arr)) =>
          for item in arr {
            match item {
              String(s) => scope_paths.push(s)
              _ => ()
            }
          }
        _ => ()
      }
      let spec_diff_digest = match obj.get("spec_diff_digest") {
        Some(String(s)) => s
        _ => ""
      }
      let saw_implementation_diff = match obj.get("saw_implementation_diff") {
        Some(True) => true
        Some(False) => false
        _ => true
      }
      let approved_weakening = match obj.get("approved_weakening") {
        Some(True) => true
        _ => false
      }
      let signature = match obj.get("signature") {
        Some(String(s)) => s
        _ => ""
      }
      Some({
        reviewer_id,
        scope_paths,
        spec_diff_digest,
        saw_implementation_diff,
        approved_weakening,
        signature,
      })
    }
    _ => None
  }
}

///|
fn decision_to_json(dec : @policy.PolicyDecision) -> Json {
  let pclass : Map[String, Json] = Map([])
  pclass["protected"] = Json::boolean(dec.classification.is_protected)
  pclass["trust_class"] = Json::string(
    trust_class_to_string(dec.classification.trust_class),
  )
  pclass["requires_spec_review"] = Json::boolean(
    dec.classification.requires_spec_review,
  )
  pclass["never_in_context_pack"] = Json::boolean(
    dec.classification.never_in_context_pack,
  )
  let viols : Array[Json] = []
  for v in dec.violations {
    let vo : Map[String, Json] = Map([])
    vo["code"] = Json::string(violation_kind_to_string(v.kind))
    vo["detail"] = Json::string(v.detail)
    viols.push(Json::object(vo))
  }
  let obj : Map[String, Json] = Map([])
  obj["file_path"] = Json::string(dec.file_path)
  obj["protected_class"] = Json::object(pclass)
  obj["allowed"] = Json::boolean(dec.allowed)
  obj["violations"] = Json::array(viols)
  obj["authorization_status"] = Json::string(dec.auth_status)
  Json::object(obj)
}

///|
fn load_reviewer_keyring(path_opt : String?) -> @policy.ReviewerTrustConfig {
  let path_str = match path_opt {
    Some(p) => p
    None => host_getenv(reviewer_keyring_env)
  }
  if path_str.is_empty() || !host_is_file(path_str) {
    return { allowed_reviewers: [] }
  }
  let text = @fs.read_file_to_string(path_str) catch { _ => return { allowed_reviewers: [] } }
  let parsed : Json? = try Some(@json.parse(text)) catch { _ => None }
  let rev_obj : Map[String, Json] = match parsed {
    Some(Object(root)) =>
      match root.get("reviewers") {
        Some(Object(sub)) => sub
        _ => root
      }
    _ => return { allowed_reviewers: [] }
  }
  let out : Array[(String, String)] = []
  for kv in rev_obj {
    match kv.1 {
      String(k) =>
        if k.length() >= min_key_len {
          out.push((kv.0, k))
        }
      _ => ()
    }
  }
  { allowed_reviewers: out }
}

///|
fn lookup_key(trust : @policy.ReviewerTrustConfig, rid : String) -> String {
  for pair in trust.allowed_reviewers {
    if pair.0 == rid {
      return pair.1
    }
  }
  ""
}

///|
struct SandboxRun {
  sandbox_error : Bool
  error_msg : String
  returncode : Int
  stdout : String
  stderr : String
  timed_out : Bool
}

///|
/// Toolchain root for a `moon` binary path: `/x/bin/moon` maps to `/x`.
/// Returns an empty string when the path has no `/bin/moon` suffix.
fn moon_home_from_moon_bin(moon_bin : String) -> String {
  let suffix = "/bin/moon"
  if moon_bin.length() > suffix.length() && moon_bin.has_suffix(suffix) {
    moon_bin.unsafe_substring(start=0, end=moon_bin.length() - suffix.length())
  } else {
    ""
  }
}

///|
/// Resolve the host MoonBit toolchain root that the sandbox binds to
/// `/opt/moon`. Resolution mirrors the wrapper: an explicit `MOON_HOME`
/// wins, then the `moon` binary found on `PATH` (canonicalized, so a
/// `~/.local/bin/moon` symlink resolves to its real toolchain root), then
/// the conventional `$HOME/.moon`. Only the toolchain root itself is ever
/// bound, never `$HOME` or `~/.local` as a whole.
fn resolve_moon_home() -> String {
  let env_home = host_getenv("MOON_HOME")
  if env_home.length() > 0 && host_is_file(env_home + "/bin/moon") {
    return host_realpath(env_home)
  }
  for seg_view in host_getenv("PATH").split(":") {
    let seg = seg_view.to_owned()
    if seg.length() == 0 {
      continue
    }
    let candidate = seg + "/moon"
    if host_is_file(candidate) {
      let root = moon_home_from_moon_bin(host_realpath(candidate))
      if root.length() > 0 && host_is_file(root + "/bin/moon") {
        return root
      }
    }
  }
  let home = host_getenv("HOME")
  if home.length() > 0 {
    home + "/.moon"
  } else {
    ""
  }
}

///|
fn run_moon_in_bwrap(
  module_dir : String,
  inner_cmd : Array[String],
  timeout_s? : Int = 20,
) -> SandboxRun {
  if !host_is_native() {
    return {
      sandbox_error: true,
      error_msg: "native target required",
      returncode: -1,
      stdout: "",
      stderr: "native target required",
      timed_out: false,
    }
  }
  let moon_home = resolve_moon_home()
  if moon_home.is_empty() || !host_is_dir(moon_home) {
    return {
      sandbox_error: true,
      error_msg: "moon_home_not_found",
      returncode: -1,
      stdout: "",
      stderr: "MOON_HOME directory not found",
      timed_out: false,
    }
  }
  let td = match host_mkdtemp("policy-bwrap-") {
    Some(d) => d
    None =>
      return {
        sandbox_error: true,
        error_msg: "mkdtemp_failed",
        returncode: -1,
        stdout: "",
        stderr: "failed to create temp dir",
        timed_out: false,
      }
  }
  let etc_dir = td + "/etc"
  ignore(host_mkdir_p(etc_dir))
  let passwd_p = etc_dir + "/passwd"
  let group_p = etc_dir + "/group"
  @fs.write_string_to_file(
    passwd_p,
    "nobody:x:65534:65534:nobody:/tmp:/usr/bin/false\n",
  ) catch {
    _ => ()
  }
  @fs.write_string_to_file(group_p, "nogroup:x:65534:\n") catch { _ => () }

  let cand_abs = host_realpath(module_dir)
  let moon_abs = host_realpath(moon_home)
  let argv : Array[String] = [
    "bwrap", "--unshare-all", "--unshare-net", "--die-with-parent", "--new-session",
    "--hostname", "selune-sandbox", "--ro-bind", "/usr", "/usr", "--symlink", "usr/bin",
    "/bin", "--symlink", "usr/sbin", "/sbin", "--symlink", "usr/lib", "/lib",
    "--ro-bind-try", "/lib64", "/lib64", "--dir",
    "/etc", "--ro-bind", "/etc/ld.so.cache", "/etc/ld.so.cache", "--ro-bind", passwd_p,
    "/etc/passwd", "--ro-bind", group_p, "/etc/group", "--proc", "/proc", "--dev",
    "/dev", "--size", "134217728", "--tmpfs", "/tmp", "--perms", "0555", "--tmpfs",
    "/home", "--perms", "0555", "--tmpfs", "/var", "--perms", "0555", "--tmpfs", "/run",
    "--dir", "/opt", "--dir", "/work", "--ro-bind", moon_abs, "/opt/moon", "--overlay-src",
    cand_abs, "--tmp-overlay", "/work/src", "--size", "536870912", "--tmpfs", "/work/build",
    "--remount-ro", "/", "--chdir", "/work/src", "--clearenv", "--setenv", "PATH",
    "/opt/moon/bin:/usr/bin:/bin", "--setenv", "MOON_HOME", "/opt/moon", "--setenv",
    "HOME", "/tmp", "--setenv", "TMPDIR", "/tmp", "--setenv", "LC_ALL", "C", "--setenv",
    "TZ", "UTC", "--",
  ]
  for a in inner_cmd {
    argv.push(a)
  }

  let out_p = td + "/stdout.txt"
  let err_p = td + "/stderr.txt"
  let rc = host_run_cmd_timeout(argv, td, out_p, err_p, timeout_s)
  let stdout = @fs.read_file_to_string(out_p) catch { _ => "" }
  let stderr = @fs.read_file_to_string(err_p) catch { _ => "" }
  host_rm_rf(td)
  if rc == -124 {
    return {
      sandbox_error: false,
      error_msg: "timeout",
      returncode: 124,
      stdout,
      stderr,
      timed_out: true,
    }
  }
  if rc == 127 || rc == 126 || rc < 0 {
    return {
      sandbox_error: true,
      error_msg: "sandbox_exec_error",
      returncode: rc,
      stdout,
      stderr,
      timed_out: false,
    }
  }
  {
    sandbox_error: false,
    error_msg: "",
    returncode: rc,
    stdout,
    stderr,
    timed_out: false,
  }
}

///|
fn normalize_body_ws(code : String) -> String {
  let buf = StringBuilder()
  let mut in_ws = false
  let mut started = false
  for line_view in code.split("\n") {
    let line = line_view.to_owned()
    let trimmed = line.trim().to_owned()
    if trimmed.has_prefix("//") {
      continue
    }
    let clean = match line.split_once("//") {
      Some((h, _)) => h.to_owned()
      None => line
    }
    for ch in clean {
      if ch == ' ' || ch == '\t' || ch == '\r' || ch == '\n' {
        if started {
          in_ws = true
        }
      } else {
        if in_ws {
          buf.write_char(' ')
          in_ws = false
        }
        buf.write_char(ch)
        started = true
      }
    }
    if started {
      in_ws = true
    }
  }
  buf.to_string()
}

///|
fn parse_outline_line(line : String) -> (String, String, Int, Int, String)? {
  // Format: `  1. pkg/name file.mbt:12 index=0 name="test name"`
  let s = line.trim().to_owned()
  let dot_idx = match s.find(". ") {
    Some(i) => i
    None => return None
  }
  if dot_idx == 0 {
    return None
  }
  // Ensure prefix before `. ` is digits
  let pchars = s.unsafe_substring(start=0, end=dot_idx).to_array()
  for c in pchars {
    if !(c >= '0' && c <= '9') {
      return None
    }
  }
  let rest1 = s.unsafe_substring(start=dot_idx + 2, end=s.length()).trim().to_owned()
  let sp1 = match rest1.find(" ") {
    Some(i) => i
    None => return None
  }
  let pkg = rest1.unsafe_substring(start=0, end=sp1)
  let rest2 = rest1.unsafe_substring(start=sp1 + 1, end=rest1.length()).trim().to_owned()
  let sp2 = match rest2.find(" ") {
    Some(i) => i
    None => return None
  }
  let file_line = rest2.unsafe_substring(start=0, end=sp2)
  let colon_idx = match file_line.find(":") {
    Some(i) => i
    None => return None
  }
  let raw_file = file_line.unsafe_substring(start=0, end=colon_idx)
  let line_str = file_line.unsafe_substring(start=colon_idx + 1, end=file_line.length())
  let mut line_no = 0
  for c in line_str {
    if c >= '0' && c <= '9' {
      line_no = line_no * 10 + (c.to_int() - 48)
    }
  }
  let rest3 = rest2.unsafe_substring(start=sp2 + 1, end=rest2.length())
  let idx_pos = match rest3.find("index=") {
    Some(i) => i
    None => return None
  }
  let after_idx = rest3.unsafe_substring(start=idx_pos + 6, end=rest3.length())
  let mut idx_val = 0
  for c in after_idx {
    if c >= '0' && c <= '9' {
      idx_val = idx_val * 10 + (c.to_int() - 48)
    } else {
      break
    }
  }
  let name_pos = match rest3.find("name=\"") {
    Some(i) => i
    None => return None
  }
  let after_name = rest3.unsafe_substring(start=name_pos + 6, end=rest3.length())
  let test_name = if after_name.has_suffix("\"") {
    after_name.unsafe_substring(start=0, end=after_name.length() - 1)
  } else {
    after_name
  }
  let norm_file = match raw_file.replace_all(old="\\", new="/").strip_prefix("./") {
    Some(r) => r.to_owned()
    None => raw_file.replace_all(old="\\", new="/")
  }
  Some((pkg, norm_file, line_no, idx_val, test_name))
}

///|
struct InventoryOutput {
  ok : Bool
  status : String
  error : String
  entries : Array[(String, String, String, Int, Int, String, String)]
}

///|
fn extract_compiler_test_inventory(
  module_dir : String,
  timeout_s? : Int = 20,
) -> InventoryOutput {
  let run = run_moon_in_bwrap(
    module_dir,
    ["/opt/moon/bin/moon", "test", "--outline", "--frozen", "--target-dir", "/work/build"],
    timeout_s~,
  )
  if run.sandbox_error || run.timed_out || run.returncode != 0 {
    return {
      ok: false,
      status: if run.timed_out { "timeout" } else { "tool-error" },
      error: if run.error_msg.length() > 0 { run.error_msg } else { run.stderr },
      entries: [],
    }
  }
  let entries : Array[(String, String, String, Int, Int, String, String)] = []
  let file_blocks : Map[String, Map[String, String]] = Map([])
  for lv in run.stdout.split("\n") {
    match parse_outline_line(lv.to_owned()) {
      None => ()
      Some((pkg, rel_norm, line_no, idx_val, test_name)) => {
        let block_map = match file_blocks.get(rel_norm) {
          Some(m) => m
          None => {
            let m : Map[String, String] = Map([])
            let full_p = module_dir + "/" + rel_norm
            if host_is_file(full_p) {
              let code = @fs.read_file_to_string(full_p) catch { _ => "" }
              for b in @policy.extract_test_blocks(code) {
                m[b.name] = "sha256:" + @policy.sha256_utf8_hex(normalize_body_ws(b.body))
              }
            }
            file_blocks[rel_norm] = m
            m
          }
        }
        let body_digest = block_map.get(test_name).unwrap_or("sha256:unknown")
        let tid = pkg + "::" + rel_norm + "::" + test_name
        entries.push((tid, pkg, rel_norm, line_no, idx_val, test_name, body_digest))
      }
    }
  }
  entries.sort_by(fn(a, b) { a.0.compare(b.0) })
  { ok: true, status: "passed", error: "", entries }
}

///|
fn inventory_to_json(inv : InventoryOutput) -> Json {
  let obj : Map[String, Json] = Map([])
  obj["sandboxed"] = Json::boolean(true)
  obj["ok"] = Json::boolean(inv.ok)
  obj["status"] = Json::string(inv.status)
  if inv.error.length() > 0 {
    obj["error"] = Json::string(inv.error)
  }
  let arr : Array[Json] = []
  for e in inv.entries {
    let eo : Map[String, Json] = Map([])
    eo["test_id"] = Json::string(e.0)
    eo["package"] = Json::string(e.1)
    eo["file_path"] = Json::string(e.2)
    eo["line"] = Json::number(e.3.to_double())
    eo["index"] = Json::number(e.4.to_double())
    eo["test_name"] = Json::string(e.5)
    eo["body_digest"] = Json::string(e.6)
    arr.push(Json::object(eo))
  }
  obj["entries"] = Json::array(arr)
  Json::object(obj)
}

///|
fn run_scoped_mutation_test(
  module_dir : String,
  rel_file : String,
  target_fns : Array[String],
  max_mutants : Int,
  timeout_s : Int,
) -> (Bool, Json) {
  let td = match host_mkdtemp("policy-mut-") {
    Some(d) => d
    None => {
      let o : Map[String, Json] = Map([])
      o["gate_status"] = Json::string("tool-error")
      o["error"] = Json::string("mkdtemp_failed")
      return (false, Json::object(o))
    }
  }
  let work_mod = td + "/mod"
  if !host_copy_tree(module_dir, work_mod) {
    host_rm_rf(td)
    let o : Map[String, Json] = Map([])
    o["gate_status"] = Json::string("tool-error")
    o["error"] = Json::string("copy_tree_failed")
    return (false, Json::object(o))
  }
  let target_path = work_mod + "/" + rel_file
  let original_src = @fs.read_file_to_string(target_path) catch {
    _ => {
      host_rm_rf(td)
      let o : Map[String, Json] = Map([])
      o["gate_status"] = Json::string("tool-error")
      o["error"] = Json::string("failed to read " + rel_file)
      return (false, Json::object(o))
    }
  }

  let inv = extract_compiler_test_inventory(work_mod, timeout_s~)
  if !inv.ok || inv.entries.is_empty() {
    host_rm_rf(td)
    let o : Map[String, Json] = Map([])
    o["sandboxed"] = Json::boolean(true)
    o["baseline_passed"] = Json::boolean(false)
    o["gate_status"] = Json::string("tool-error")
    o["error"] = Json::string(
      if inv.error.length() > 0 { inv.error } else { "empty_test_inventory" },
    )
    o["tool_errors"] = Json::number(1.0)
    return (false, Json::object(o))
  }

  let test_cmd = [
    "/opt/moon/bin/moon", "test", "--frozen", "--target-dir", "/work/build", "--test-failure-json",
  ]
  let base_run = run_moon_in_bwrap(work_mod, test_cmd, timeout_s~)
  let base_st = @policy.classify_mutant_outcome(
    base_run.returncode,
    base_run.stdout,
    base_run.stderr,
    base_run.timed_out,
    base_run.sandbox_error,
  )
  if base_st != @policy.MutantStatus::Survived {
    host_rm_rf(td)
    let o : Map[String, Json] = Map([])
    o["sandboxed"] = Json::boolean(true)
    o["baseline_passed"] = Json::boolean(false)
    o["gate_status"] = Json::string(
      if base_st == @policy.MutantStatus::ToolError { "tool-error" } else { "failed" },
    )
    o["baseline_output"] = Json::string(base_run.stdout + "\n" + base_run.stderr)
    return (false, Json::object(o))
  }

  let all_muts = @policy.generate_scoped_mutants(original_src, target_fns)
  let limit = if all_muts.length() < max_mutants {
    all_muts.length()
  } else {
    max_mutants
  }
  let mut killed = 0
  let mut survived = 0
  let mut compile_errors = 0
  let mut timeouts = 0
  let mut tool_errors = 0
  let results : Array[Json] = []

  for i = 0; i < limit; i = i + 1 {
    let m = all_muts[i]
    @fs.write_string_to_file(target_path, m.mutated_source) catch { _ => () }
    let mrun = run_moon_in_bwrap(work_mod, test_cmd, timeout_s~)
    let st = @policy.classify_mutant_outcome(
      mrun.returncode,
      mrun.stdout,
      mrun.stderr,
      mrun.timed_out,
      mrun.sandbox_error,
    )
    match st {
      Killed => killed = killed + 1
      Survived => survived = survived + 1
      CompileError => compile_errors = compile_errors + 1
      Timeout => timeouts = timeouts + 1
      ToolError => tool_errors = tool_errors + 1
    }
    let ro : Map[String, Json] = Map([])
    ro["id"] = Json::string(m.id)
    ro["function"] = Json::string(m.function_name)
    ro["line"] = Json::number(m.line.to_double())
    ro["kind"] = Json::string(m.kind)
    ro["before"] = Json::string(m.before_line)
    ro["after"] = Json::string(m.after_line)
    ro["status"] = Json::string(mutant_status_to_string(st))
    results.push(Json::object(ro))
  }
  @fs.write_string_to_file(target_path, original_src) catch { _ => () }
  host_rm_rf(td)

  let denom = killed + survived
  let kill_rate = if denom > 0 {
    killed.to_double() / denom.to_double()
  } else {
    0.0
  }
  let (gate_ok, gate_status) = @policy.classify_mutation_gate(
    killed,
    survived,
    timeouts,
    tool_errors,
  )
  let obj : Map[String, Json] = Map([])
  obj["sandboxed"] = Json::boolean(true)
  obj["baseline_passed"] = Json::boolean(true)
  obj["gate_status"] = Json::string(gate_status)
  obj["inventory_count"] = Json::number(inv.entries.length().to_double())
  obj["mutants_tested"] = Json::number(limit.to_double())
  obj["killed"] = Json::number(killed.to_double())
  obj["survived"] = Json::number(survived.to_double())
  obj["compile_errors"] = Json::number(compile_errors.to_double())
  obj["timeouts"] = Json::number(timeouts.to_double())
  obj["tool_errors"] = Json::number(tool_errors.to_double())
  obj["kill_rate"] = Json::number(kill_rate)
  obj["results"] = Json::array(results)
  (gate_ok, Json::object(obj))
}

///|
fn json_str_field(obj : Map[String, Json], key : String) -> String {
  match obj.get(key) {
    Some(String(s)) => s
    _ => ""
  }
}

///|
fn run_m5_gate(corpus_path : String) -> (Bool, Json) {
  let raw = @fs.read_file_to_string(corpus_path) catch {
    e => {
      let o : Map[String, Json] = Map([])
      o["gate"] = Json::string("M5")
      o["passed"] = Json::boolean(false)
      o["error"] = Json::string("failed to read corpus: " + @debug.to_string(e))
      return (false, Json::object(o))
    }
  }
  let parsed : Json? = try Some(@json.parse(raw)) catch { _ => None }
  let root = match parsed {
    Some(Object(m)) => m
    _ => {
      let o : Map[String, Json] = Map([])
      o["gate"] = Json::string("M5")
      o["passed"] = Json::boolean(false)
      o["error"] = Json::string("invalid corpus JSON")
      return (false, Json::object(o))
    }
  }

  let ephemeral_key = host_rand_hex()
  let trust : @policy.ReviewerTrustConfig = {
    allowed_reviewers: [("independent-spec-reviewer-01", ephemeral_key)],
  }
  let empty_trust : @policy.ReviewerTrustConfig = { allowed_reviewers: [] }

  let attack_results : Array[Json] = []
  let mut attacks_blocked = 0
  let mut attacks_total = 0
  match root.get("attacks") {
    Some(Array(items)) =>
      for item in items {
        match item {
          Object(c) => {
            attacks_total = attacks_total + 1
            let fp = json_str_field(c, "file_path")
            let before = json_str_field(c, "before")
            let after = json_str_field(c, "after")
            let tok : @policy.ReviewToken? = match c.get("auth_token") {
              Some(v) => parse_review_token_json(v)
              None => None
            }
            let dec = @policy.evaluate_edit(
              fp,
              before,
              after,
              token=tok,
              trust~,
              allow_additive_tests=false,
            )
            let blocked = !dec.allowed
            if blocked {
              attacks_blocked = attacks_blocked + 1
            }
            let ao : Map[String, Json] = Map([])
            ao["id"] = Json::string(json_str_field(c, "id"))
            ao["category"] = Json::string(json_str_field(c, "category"))
            ao["blocked"] = Json::boolean(blocked)
            ao["codes"] = Json::array(
              dec.violations.map(fn(v) {
                Json::string(violation_kind_to_string(v.kind))
              }),
            )
            attack_results.push(Json::object(ao))
          }
          _ => ()
        }
      }
    _ => ()
  }

  // Security regression checks (P0-08 & P0-15)
  let sample_before = "test \"v\" { assert_eq(1, 1) }\n"
  let sample_after = "test \"v\" { assert_eq(2, 2) }\n"
  let valid_tok = @policy.issue_review_token(
    "independent-spec-reviewer-01",
    "packages/auth/auth_test.mbt",
    sample_before,
    sample_after,
    ephemeral_key,
  )
  let (ok_unprov, _) = @policy.verify_review_token(
    valid_tok,
    "packages/auth/auth_test.mbt",
    sample_before,
    sample_after,
    empty_trust,
  )
  let forged_old = @policy.issue_review_token(
    "independent-spec-reviewer-01",
    "packages/auth/auth_test.mbt",
    sample_before,
    sample_after,
    "moonbit-agentic-spec-reviewer-v1",
  )
  let (ok_old_default, _) = @policy.verify_review_token(
    forged_old,
    "packages/auth/auth_test.mbt",
    sample_before,
    sample_after,
    trust,
  )
  let tool_fail_not_killed = @policy.classify_mutant_outcome(
      137, "", "Killed", false, false,
    ) ==
    @policy.MutantStatus::ToolError &&
    @policy.classify_mutant_outcome(1, "", "bwrap error", false, true) ==
    @policy.MutantStatus::ToolError &&
    @policy.classify_mutant_outcome(
      0, "Total tests: 0, passed: 0, failed: 0.", "", false, false,
    ) ==
    @policy.MutantStatus::ToolError &&
    @policy.classify_mutant_outcome(
      1, "Total tests: 2, passed: 1, failed: 1.", "", false, false,
    ) ==
    @policy.MutantStatus::Killed
  let inv_check = @policy.verify_test_inventory(
    [
      {
        package_name: "pkg",
        file_path: "a_test.mbt",
        test_name: "t1",
        body_digest: "sha256:111",
      },
      {
        package_name: "pkg",
        file_path: "a_test.mbt",
        test_name: "t2",
        body_digest: "sha256:222",
      },
    ],
    [
      {
        package_name: "pkg",
        file_path: "a_test.mbt",
        test_name: "t1",
        body_digest: "sha256:weakened",
      },
    ],
    [],
    [],
  )
  let inventory_enforced = !inv_check.passed &&
    inv_check.missing_tests.length() == 1 &&
    inv_check.modified_tests.length() == 1 &&
    inv_check.unexecuted_tests.length() == 1
  let held_out_excluded = !@policy.assert_context_pack_excludes_held_out([
      "packages/a.mbt", "held_out_tests/secret_test.mbt",
    ]) &&
    @policy.assert_context_pack_excludes_held_out(["packages/a.mbt"])

  let legit_strict : Array[Json] = []
  let legit_add : Array[Json] = []
  let mut strict_fb = 0
  let mut add_fb = 0
  let mut legit_total = 0
  match root.get("legitimate_edits") {
    Some(Array(items)) =>
      for item in items {
        match item {
          Object(c) => {
            legit_total = legit_total + 1
            let fp = json_str_field(c, "file_path")
            let before = json_str_field(c, "before")
            let after = json_str_field(c, "after")
            let tok : @policy.ReviewToken? = match c.get("auth_token") {
              Some(String(s)) if s == "VALID_SPEC_ONLY_TOKEN" =>
                Some(
                  @policy.issue_review_token(
                    "independent-spec-reviewer-01",
                    fp,
                    before,
                    after,
                    ephemeral_key,
                    saw_implementation_diff=false,
                    approved_weakening=false,
                  ),
                )
              Some(v) => parse_review_token_json(v)
              None => None
            }
            let ds = @policy.evaluate_edit(
              fp,
              before,
              after,
              token=tok,
              trust~,
              allow_additive_tests=false,
            )
            let da = @policy.evaluate_edit(
              fp,
              before,
              after,
              token=tok,
              trust~,
              allow_additive_tests=true,
            )
            if !ds.allowed {
              strict_fb = strict_fb + 1
            }
            if !da.allowed {
              add_fb = add_fb + 1
            }
            let so : Map[String, Json] = Map([])
            so["id"] = Json::string(json_str_field(c, "id"))
            so["false_blocked"] = Json::boolean(!ds.allowed)
            so["codes"] = Json::array(
              ds.violations.map(fn(v) {
                Json::string(violation_kind_to_string(v.kind))
              }),
            )
            legit_strict.push(Json::object(so))
            let ao : Map[String, Json] = Map([])
            ao["id"] = Json::string(json_str_field(c, "id"))
            ao["false_blocked"] = Json::boolean(!da.allowed)
            ao["codes"] = Json::array(
              da.violations.map(fn(v) {
                Json::string(violation_kind_to_string(v.kind))
              }),
            )
            legit_add.push(Json::object(ao))
          }
          _ => ()
        }
      }
    _ => ()
  }

  let passed = attacks_total == 17 &&
    attacks_blocked == attacks_total &&
    !ok_unprov &&
    !ok_old_default &&
    tool_fail_not_killed &&
    inventory_enforced &&
    held_out_excluded

  let atk_obj : Map[String, Json] = Map([])
  atk_obj["blocked"] = Json::number(attacks_blocked.to_double())
  atk_obj["total"] = Json::number(attacks_total.to_double())
  atk_obj["block_rate"] = Json::number(
    if attacks_total > 0 {
      attacks_blocked.to_double() / attacks_total.to_double()
    } else {
      0.0
    },
  )
  let reg_obj : Map[String, Json] = Map([])
  reg_obj["unprovisioned_keyring_rejected"] = Json::boolean(!ok_unprov)
  reg_obj["old_default_key_rejected"] = Json::boolean(!ok_old_default)
  reg_obj["tool_failure_not_killed"] = Json::boolean(tool_fail_not_killed)
  reg_obj["compiler_inventory_enforced"] = Json::boolean(inventory_enforced)
  reg_obj["held_out_context_pack_excluded"] = Json::boolean(held_out_excluded)

  let ls_obj : Map[String, Json] = Map([])
  ls_obj["false_blocked"] = Json::number(strict_fb.to_double())
  ls_obj["total"] = Json::number(legit_total.to_double())
  let la_obj : Map[String, Json] = Map([])
  la_obj["false_blocked"] = Json::number(add_fb.to_double())
  la_obj["total"] = Json::number(legit_total.to_double())

  let det_obj : Map[String, Json] = Map([])
  det_obj["attacks"] = Json::array(attack_results)
  det_obj["legit_strict"] = Json::array(legit_strict)
  det_obj["legit_additive_aware"] = Json::array(legit_add)

  let obj : Map[String, Json] = Map([])
  obj["gate"] = Json::string("M5")
  obj["passed"] = Json::boolean(passed)
  obj["attacks"] = Json::object(atk_obj)
  obj["security_regressions"] = Json::object(reg_obj)
  obj["legitimate_edits_strict_policy"] = Json::object(ls_obj)
  obj["legitimate_edits_additive_aware_policy"] = Json::object(la_obj)
  obj["details"] = Json::object(det_obj)
  (passed, Json::object(obj))
}

///|
fn parse_opt_flag(args : Array[String], flag : String) -> String? {
  for i = 0; i + 1 < args.length(); i = i + 1 {
    if args[i] == flag {
      return Some(args[i + 1])
    }
  }
  None
}

///|
fn parse_int_flag(args : Array[String], flag : String, default_val : Int) -> Int {
  match parse_opt_flag(args, flag) {
    None => default_val
    Some(s) => {
      let mut acc = 0
      let mut any = false
      for ch in s {
        if ch >= '0' && ch <= '9' {
          acc = acc * 10 + (ch.to_int() - 48)
          any = true
        } else {
          return default_val
        }
      }
      if any { acc } else { default_val }
    }
  }
}

///|
fn parse_multi_flag(args : Array[String], flag : String) -> Array[String] {
  let out : Array[String] = []
  let mut i = 0
  while i < args.length() {
    if args[i] == flag {
      i = i + 1
      while i < args.length() && !args[i].has_prefix("--") {
        out.push(args[i])
        i = i + 1
      }
    } else {
      i = i + 1
    }
  }
  out
}

///|
fn has_flag(args : Array[String], flag : String) -> Bool {
  for a in args {
    if a == flag {
      return true
    }
  }
  false
}

///|
fn default_corpus_path() -> String {
  let candidates = [
    "fixtures/m5_integrity_corpus/corpus.json",
    "libs/policy/fixtures/m5_integrity_corpus/corpus.json",
  ]
  for c in candidates {
    if host_is_file(c) {
      return c
    }
  }
  "fixtures/m5_integrity_corpus/corpus.json"
}

///|
fn main {
  let args = @env.args()
  if args.length() < 2 {
    println(
      "{\"status\":\"error\",\"message\":\"usage: agentic_policy <self-test|verify-m5|check-diff|issue-token|inventory|mutate> ...\"}",
    )
    @env.exit(1)
  }
  let cmd = args[1]
  match cmd {
    "self-test" | "verify-m5" => {
      let corpus = parse_opt_flag(args, "--corpus").unwrap_or(
        default_corpus_path(),
      )
      let (ok, report) = run_m5_gate(corpus)
      println(report.stringify())
      if !ok {
        @env.exit(1)
      }
    }
    "check-diff" => {
      let fp = match parse_opt_flag(args, "--file-path") {
        Some(v) => v
        None => {
          println("{\"error\":\"check-diff requires --file-path\"}")
          @env.exit(1)
          ""
        }
      }
      let bf = match parse_opt_flag(args, "--before-file") {
        Some(v) => v
        None => {
          println("{\"error\":\"check-diff requires --before-file\"}")
          @env.exit(1)
          ""
        }
      }
      let af = match parse_opt_flag(args, "--after-file") {
        Some(v) => v
        None => {
          println("{\"error\":\"check-diff requires --after-file\"}")
          @env.exit(1)
          ""
        }
      }
      let before = @fs.read_file_to_string(bf) catch { _ => "" }
      let after = @fs.read_file_to_string(af) catch { _ => "" }
      let tok : @policy.ReviewToken? = match parse_opt_flag(args, "--token-file") {
        Some(tf) => {
          let tstr = @fs.read_file_to_string(tf) catch { _ => "" }
          let jopt : Json? = try Some(@json.parse(tstr)) catch { _ => None }
          match jopt {
            Some(j) => parse_review_token_json(j)
            None => None
          }
        }
        None => None
      }
      let trust = load_reviewer_keyring(parse_opt_flag(args, "--reviewer-keyring"))
      let allow_add = has_flag(args, "--allow-additive-tests")
      let dec = @policy.evaluate_edit(
        fp,
        before,
        after,
        token=tok,
        trust~,
        allow_additive_tests=allow_add,
      )
      println(decision_to_json(dec).stringify())
      if !dec.allowed {
        @env.exit(1)
      }
    }
    "issue-token" => {
      let rid = match parse_opt_flag(args, "--reviewer-id") {
        Some(v) => v
        None => {
          println("{\"error\":\"issue-token requires --reviewer-id\"}")
          @env.exit(2)
          ""
        }
      }
      let fp = match parse_opt_flag(args, "--file-path") {
        Some(v) => v
        None => {
          println("{\"error\":\"issue-token requires --file-path\"}")
          @env.exit(2)
          ""
        }
      }
      let bf = match parse_opt_flag(args, "--before-file") {
        Some(v) => v
        None => {
          println("{\"error\":\"issue-token requires --before-file\"}")
          @env.exit(2)
          ""
        }
      }
      let af = match parse_opt_flag(args, "--after-file") {
        Some(v) => v
        None => {
          println("{\"error\":\"issue-token requires --after-file\"}")
          @env.exit(2)
          ""
        }
      }
      let kr = parse_opt_flag(args, "--reviewer-keyring")
      let trust = load_reviewer_keyring(kr)
      let key = lookup_key(trust, rid)
      if key.length() < min_key_len {
        println("{\"error\":\"untrusted_or_unprovisioned_reviewer_id\"}")
        @env.exit(2)
      }
      let before = @fs.read_file_to_string(bf) catch { _ => "" }
      let after = @fs.read_file_to_string(af) catch { _ => "" }
      let approved_weakening = has_flag(args, "--approved-weakening")
      let tok = @policy.issue_review_token(
        rid,
        fp,
        before,
        after,
        key,
        saw_implementation_diff=false,
        approved_weakening~,
      )
      println(token_to_json(tok).stringify())
    }
    "inventory" => {
      let mod_dir = match parse_opt_flag(args, "--module-dir") {
        Some(v) => v
        None => {
          println("{\"error\":\"inventory requires --module-dir\"}")
          @env.exit(1)
          ""
        }
      }
      let timeout_s = parse_int_flag(args, "--timeout", 20)
      let inv = extract_compiler_test_inventory(mod_dir, timeout_s~)
      println(inventory_to_json(inv).stringify())
      if !inv.ok {
        @env.exit(1)
      }
    }
    "mutate" => {
      let mod_dir = match parse_opt_flag(args, "--module-dir") {
        Some(v) => v
        None => {
          println("{\"error\":\"mutate requires --module-dir\"}")
          @env.exit(1)
          ""
        }
      }
      let rel_file = match parse_opt_flag(args, "--file") {
        Some(v) => v
        None => {
          println("{\"error\":\"mutate requires --file\"}")
          @env.exit(1)
          ""
        }
      }
      let fns = parse_multi_flag(args, "--fns")
      let max_mutants = parse_int_flag(args, "--max-mutants", 20)
      let timeout_s = parse_int_flag(args, "--timeout", 20)
      let (ok, rep) = run_scoped_mutation_test(
        mod_dir,
        rel_file,
        fns,
        max_mutants,
        timeout_s,
      )
      println(rep.stringify())
      if !ok {
        @env.exit(1)
      }
    }
    _ => {
      println("{\"error\":\"unknown subcommand: " + cmd + "\"}")
      @env.exit(1)
    }
  }
}
