///|
/// Real Git Worktree + Real `moon check` / `moon test` adapter for `CommitQueue`.
/// Uses ONLY injected `@rt.ProcessService` (zero direct syscalls, zero `async`!).
/// Aligns with `@worktree-cells` object-store convergence:
/// - Detached locked worktrees (`git worktree add --detach --lock --reason "cand=<id>"`)
/// - Protected unlock + remove (`git worktree unlock` + `git worktree remove --force`)
/// - Object-store merge verification (`git merge-tree --write-tree`)
/// - Atomic CAS ref publish (`git update-ref refs/heads/<branch> <new_sha> <expected_head>`)
/// - Whole-program `moon check --output-json` and `moon test --test-failure-json`
///   with fixed deterministic `LC_ALL=C` and `TZ=UTC`.

///|
#derive(Eq, Debug)
pub(all) struct GitMoonConfig {
  repo_path : String
  worktree_root : String
  branch : String
  moon_bin : String
  toolchain_digest : String
  command_timeout_ms : Int64
}

///|
pub fn GitMoonConfig::new(
  repo_path : String,
  worktree_root : String,
  toolchain_digest : String,
  branch? : String = "master",
  moon_bin? : String = "moon",
  command_timeout_ms? : Int64 = 60000L,
) -> GitMoonConfig {
  {
    repo_path,
    worktree_root,
    branch,
    moon_bin,
    toolchain_digest,
    command_timeout_ms,
  }
}

///|
fn deterministic_env() -> Map[String, String] {
  let env : Map[String, String] = Map([])
  env["LC_ALL"] = "C"
  env["TZ"] = "UTC"
  env["GIT_NO_LAZY_FETCH"] = "1"
  env
}

///|
fn trim_ascii_whitespace(s : String) -> String {
  s.trim().to_owned()
}

///|
/// Execute a git command inside `cwd` using the injected `ProcessService`.
pub fn run_git(
  procs : @rt.ProcessService,
  cwd : String,
  args : Array[String],
  timeout_ms : Int64,
) -> Result[@rt.ProcessOutput, String] {
  match
    (procs.exec)({
      program: "git",
      args,
      cwd: Some(cwd),
      env: deterministic_env(),
      timeout_ms,
    }) {
    Success(po) =>
      if po.exit_code == 0 {
        Ok(po)
      } else {
        Err("git exit \{po.exit_code}: \{trim_ascii_whitespace(po.stderr)} \{trim_ascii_whitespace(po.stdout)}")
      }
    Failure(pe) => Err(pe.message)
    Interrupted(TimedOut(ms)) => Err("git command timed out after \{ms}ms")
    Interrupted(r) => Err("git command cancelled: \{@debug.to_string(r)}")
    InterruptedWithCleanup(TimedOut(ms), cfs) =>
      Err(
        "git command timed out after \{ms}ms (cleanup failures: \{@debug.to_string(cfs)})",
      )
    InterruptedWithCleanup(r, cfs) =>
      Err(
        "git command cancelled: \{@debug.to_string(r)} (cleanup failures: \{@debug.to_string(cfs)})",
      )
    Defect(d) => Err(d.message)
    FailureWithCleanup(pe, cfs) =>
      Err("\{pe.message} (cleanup failures: \{@debug.to_string(cfs)})")
  }
}

///|
/// Query the current Git SHA of `refs/heads/<branch>`.
pub fn git_head_sha(
  procs : @rt.ProcessService,
  cfg : GitMoonConfig,
) -> Result[String, String] {
  match
    run_git(
      procs,
      cfg.repo_path,
      ["rev-parse", "refs/heads/\{cfg.branch}"],
      cfg.command_timeout_ms,
    ) {
    Ok(po) => Ok(trim_ascii_whitespace(po.stdout))
    Err(e) => Err(e)
  }
}

///|
/// Pure object-store 3-way merge check (`git merge-tree --write-tree <head> <cand>`).
/// Returns the resulting merged tree SHA on clean merge, or Err on conflict.
pub fn git_merge_tree_check(
  procs : @rt.ProcessService,
  cfg : GitMoonConfig,
  head_sha : String,
  candidate_commit : String,
) -> Result[String, String] {
  match
    run_git(
      procs,
      cfg.repo_path,
      ["merge-tree", "--write-tree", head_sha, candidate_commit],
      cfg.command_timeout_ms,
    ) {
    Ok(po) => {
      let trimmed = trim_ascii_whitespace(po.stdout)
      // First line is the tree OID
      let first_line = match trimmed.split("\n").next() {
        Some(sv) => sv.to_owned()
        None => trimmed
      }
      Ok(first_line)
    }
    Err(e) => Err(e)
  }
}

///|
/// Atomic CAS branch publish (`git update-ref refs/heads/<branch> <new_sha> <expected_head>`).
/// Stale landings are rejected atomically by Git itself!
pub fn git_cas_publish_ref(
  procs : @rt.ProcessService,
  cfg : GitMoonConfig,
  expected_head_sha : String,
  new_commit_sha : String,
) -> Result[String, String] {
  match
    run_git(
      procs,
      cfg.repo_path,
      [
        "update-ref",
        "refs/heads/\{cfg.branch}",
        new_commit_sha,
        expected_head_sha,
      ],
      cfg.command_timeout_ms,
    ) {
    Ok(_) => Ok(new_commit_sha)
    Err(e) => Err("CAS update-ref rejected: \{e}")
  }
}

///|
/// Run real whole-program `moon check --output-json` in `worktree_path`.
pub fn run_real_moon_check(
  procs : @rt.ProcessService,
  cfg : GitMoonConfig,
  worktree_path : String,
  subject : String,
  closure_digest : String,
) -> @rt.CheckResult {
  match
    (procs.exec)({
      program: cfg.moon_bin,
      args: ["check", "--output-json"],
      cwd: Some(worktree_path),
      env: deterministic_env(),
      timeout_ms: cfg.command_timeout_ms,
    }) {
    Success(po) => {
      let ok = po.exit_code == 0
      let diags : Array[String] = if ok {
        []
      } else {
        [trim_ascii_whitespace(po.stdout), trim_ascii_whitespace(po.stderr)]
      }
      {
        status: if ok { Passed } else { Failed },
        subject_candidate: subject,
        closure_digest,
        toolchain_digest: cfg.toolchain_digest,
        receipt_digest: "rcpt:moon-check:\{subject}:\{closure_digest}",
        diagnostics: diags,
        duration_ms: po.duration_ms,
      }
    }
    Failure(pe) =>
      {
        status: if pe.timed_out { Timeout } else { ToolError },
        subject_candidate: subject,
        closure_digest,
        toolchain_digest: cfg.toolchain_digest,
        receipt_digest: "rcpt:moon-check:err:\{subject}",
        diagnostics: [pe.message],
        duration_ms: 0L,
      }
    Interrupted(TimedOut(ms)) =>
      {
        status: Timeout,
        subject_candidate: subject,
        closure_digest,
        toolchain_digest: cfg.toolchain_digest,
        receipt_digest: "rcpt:moon-check:timeout:\{subject}",
        diagnostics: ["timed out after \{ms}ms"],
        duration_ms: ms,
      }
    Interrupted(r) =>
      {
        status: Cancelled,
        subject_candidate: subject,
        closure_digest,
        toolchain_digest: cfg.toolchain_digest,
        receipt_digest: "rcpt:moon-check:cancelled:\{subject}",
        diagnostics: ["cancelled: \{@debug.to_string(r)}"],
        duration_ms: 0L,
      }
    InterruptedWithCleanup(TimedOut(ms), cfs) =>
      {
        status: Timeout,
        subject_candidate: subject,
        closure_digest,
        toolchain_digest: cfg.toolchain_digest,
        receipt_digest: "rcpt:moon-check:timeout:\{subject}",
        diagnostics: [
          "timed out after \{ms}ms",
          "cleanup failures: \{@debug.to_string(cfs)}",
        ],
        duration_ms: ms,
      }
    InterruptedWithCleanup(r, cfs) =>
      {
        status: Cancelled,
        subject_candidate: subject,
        closure_digest,
        toolchain_digest: cfg.toolchain_digest,
        receipt_digest: "rcpt:moon-check:cancelled:\{subject}",
        diagnostics: [
          "cancelled: \{@debug.to_string(r)}",
          "cleanup failures: \{@debug.to_string(cfs)}",
        ],
        duration_ms: 0L,
      }
    Defect(d) =>
      {
        status: ToolError,
        subject_candidate: subject,
        closure_digest,
        toolchain_digest: cfg.toolchain_digest,
        receipt_digest: "rcpt:moon-check:defect:\{subject}",
        diagnostics: [d.message],
        duration_ms: 0L,
      }
    FailureWithCleanup(pe, cfs) =>
      {
        status: if pe.timed_out { Timeout } else { ToolError },
        subject_candidate: subject,
        closure_digest,
        toolchain_digest: cfg.toolchain_digest,
        receipt_digest: "rcpt:moon-check:err:\{subject}",
        diagnostics: [pe.message, "cleanup failures: \{@debug.to_string(cfs)}"],
        duration_ms: 0L,
      }
  }
}

///|
/// Run real `moon test --test-failure-json` in `worktree_path`.
pub fn run_real_moon_test(
  procs : @rt.ProcessService,
  cfg : GitMoonConfig,
  worktree_path : String,
  spec : @rt.ObligationSpec,
) -> @rt.EvidenceVerdict {
  match
    (procs.exec)({
      program: cfg.moon_bin,
      args: ["test", "--test-failure-json"],
      cwd: Some(worktree_path),
      env: deterministic_env(),
      timeout_ms: cfg.command_timeout_ms,
    }) {
    Success(po) =>
      {
        evidence_id: "ev:moon-test:\{spec.subject_candidate}:\{spec.id}:\{spec.closure_digest}",
        subject_candidate: spec.subject_candidate,
        closure_digest: spec.closure_digest,
        obligation_id: spec.id,
        status: if po.exit_code == 0 { Passed } else { Failed },
        verification_method: "moon-test",
        toolchain_digest: cfg.toolchain_digest,
        receipt_digest: "rcpt:moon-test:\{spec.subject_candidate}:\{spec.id}",
        duration_ms: po.duration_ms,
        superseded: false,
      }
    Failure(pe) =>
      {
        evidence_id: "ev:moon-test:\{spec.subject_candidate}:\{spec.id}:\{spec.closure_digest}",
        subject_candidate: spec.subject_candidate,
        closure_digest: spec.closure_digest,
        obligation_id: spec.id,
        status: if pe.timed_out { Timeout } else { ToolError },
        verification_method: "moon-test",
        toolchain_digest: cfg.toolchain_digest,
        receipt_digest: "rcpt:moon-test:err:\{spec.subject_candidate}",
        duration_ms: 0L,
        superseded: false,
      }
    Interrupted(TimedOut(ms)) | InterruptedWithCleanup(TimedOut(ms), _) =>
      {
        evidence_id: "ev:moon-test:\{spec.subject_candidate}:\{spec.id}:\{spec.closure_digest}",
        subject_candidate: spec.subject_candidate,
        closure_digest: spec.closure_digest,
        obligation_id: spec.id,
        status: Timeout,
        verification_method: "moon-test",
        toolchain_digest: cfg.toolchain_digest,
        receipt_digest: "rcpt:moon-test:timeout:\{spec.subject_candidate}",
        duration_ms: ms,
        superseded: false,
      }
    Interrupted(_) | InterruptedWithCleanup(_, _) =>
      {
        evidence_id: "ev:moon-test:\{spec.subject_candidate}:\{spec.id}:\{spec.closure_digest}",
        subject_candidate: spec.subject_candidate,
        closure_digest: spec.closure_digest,
        obligation_id: spec.id,
        status: Cancelled,
        verification_method: "moon-test",
        toolchain_digest: cfg.toolchain_digest,
        receipt_digest: "rcpt:moon-test:cancelled:\{spec.subject_candidate}",
        duration_ms: 0L,
        superseded: false,
      }
    Defect(_) | FailureWithCleanup(_, _) =>
      {
        evidence_id: "ev:moon-test:\{spec.subject_candidate}:\{spec.id}:\{spec.closure_digest}",
        subject_candidate: spec.subject_candidate,
        closure_digest: spec.closure_digest,
        obligation_id: spec.id,
        status: ToolError,
        verification_method: "moon-test",
        toolchain_digest: cfg.toolchain_digest,
        receipt_digest: "rcpt:moon-test:err:\{spec.subject_candidate}",
        duration_ms: 0L,
        superseded: false,
      }
  }
}

///|
/// Per-package proof summary parsed from `moon prove` stdout.
#derive(Eq, Debug)
pub(all) struct PackageProofSummary {
  package_name : String
  succeeded : Bool
  goals_proved : Int
}

///|
/// Named goal verification record parsed from Why3 `why3session.xml`.
#derive(Eq, Debug)
pub(all) struct ProvedGoalRecord {
  theory_name : String
  goal_name : String
  base_name : String
  valid : Bool
  status : String
}

///|
/// Structured summary parsed from `<pkg>.proof.json`.
#derive(Eq, Debug)
pub(all) struct ProofJsonSummary {
  result_ok : Bool
  valid_count : Int
  invalid_count : Int
  timeout_count : Int
  oom_count : Int
  step_limit_count : Int
  unknown_count : Int
  failure_count : Int
}

///|
/// Canonical target identity extracted from `ObligationSpec.id`.
#derive(Eq, Debug)
pub(all) struct RequiredProofIdentity {
  pkg_qualifier : String?
  theory_qualifier : String?
  goal_name : String
}

///|
fn extract_int_before_goal(line : String) -> Int {
  let mut cur = 0
  let mut in_num = false
  let mut last_num = 0
  for ch in line {
    if ch >= '0' && ch <= '9' {
      cur = cur * 10 + (ch.to_int() - '0'.to_int())
      in_num = true
    } else if in_num {
      last_num = cur
      cur = 0
      in_num = false
    }
  }
  if in_num {
    last_num = cur
  }
  last_num
}

///|
fn extract_first_int(text : String) -> Int? {
  let mut cur = 0
  let mut found = false
  for ch in text {
    if ch >= '0' && ch <= '9' {
      cur = cur * 10 + (ch.to_int() - '0'.to_int())
      found = true
    } else if found {
      return Some(cur)
    }
  }
  if found {
    Some(cur)
  } else {
    None
  }
}

///|
fn find_substring_from(haystack : String, needle : String, start : Int) -> Int? {
  let hlen = haystack.length()
  let nlen = needle.length()
  if nlen == 0 {
    return Some(start)
  }
  if start < 0 || start + nlen > hlen {
    return None
  }
  let mut i = start
  while i + nlen <= hlen {
    let mut ok = true
    let mut j = 0
    while j < nlen {
      if haystack[i + j] != needle[j] {
        ok = false
        break
      }
      j = j + 1
    }
    if ok {
      return Some(i)
    }
    i = i + 1
  }
  None
}

///|
fn find_last_substring(haystack : String, needle : String) -> Int? {
  let mut pos = 0
  let mut last : Int? = None
  for ;; {
    match find_substring_from(haystack, needle, pos) {
      Some(idx) => {
        last = Some(idx)
        pos = idx + 1
      }
      None => break
    }
  }
  last
}

///|
fn unescape_why3_xml(s : String) -> String {
  let sb = StringBuilder()
  let n = s.length()
  let mut i = 0
  while i < n {
    if i + 5 <= n && s.unsafe_substring(start=i, end=i + 5) == "&#39;" {
      sb.write_char('\'')
      i = i + 5
    } else if i + 6 <= n && s.unsafe_substring(start=i, end=i + 6) == "&apos;" {
      sb.write_char('\'')
      i = i + 6
    } else if i + 5 <= n && s.unsafe_substring(start=i, end=i + 5) == "&amp;" {
      sb.write_char('&')
      i = i + 5
    } else {
      sb.write_string(s.unsafe_substring(start=i, end=i + 1))
      i = i + 1
    }
  }
  sb.to_string()
}

///|
fn strip_vc_suffix(name : String) -> String {
  if name.has_suffix("'vc") && name.length() > 3 {
    name.unsafe_substring(start=0, end=name.length() - 3)
  } else {
    name
  }
}

///|
fn xml_attr(tag : String, attr_name : String) -> String? {
  let pat = "\{attr_name}=\""
  match find_substring_from(tag, pat, 0) {
    None => None
    Some(start_idx) => {
      let val_start = start_idx + pat.length()
      match find_substring_from(tag, "\"", val_start) {
        None => None
        Some(end_idx) =>
          Some(unescape_why3_xml(tag.unsafe_substring(start=val_start, end=end_idx)))
      }
    }
  }
}

///|
/// Encode a MoonBit full package path (e.g. `hoskinson/agentic_queue/proofs`) into its
/// exact `moon prove` Why3 theory name (`Pkg_9_hoskinson_14_agentic_uqueue_6_proofs`).
pub fn encode_why3_pkg_theory(full_pkg_name : String) -> String {
  let sb = StringBuilder()
  sb.write_string("Pkg")
  for seg_view in full_pkg_name.split("/") {
    let seg = seg_view.to_owned()
    if seg.is_empty() {
      continue
    }
    let esc = StringBuilder()
    for ch in seg {
      if ch == '_' {
        esc.write_string("_u")
      } else if ch == '-' {
        esc.write_string("_d")
      } else {
        esc.write_char(ch)
      }
    }
    let encoded_seg = esc.to_string()
    sb.write_char('_')
    sb.write_string(encoded_seg.length().to_string())
    sb.write_char('_')
    sb.write_string(encoded_seg)
  }
  sb.to_string()
}

///|
fn why3_mlw_filename(theory_name : String) -> String {
  if theory_name.has_prefix("Pkg_") {
    let tail = theory_name.unsafe_substring(start=3, end=theory_name.length())
    "pkg\{tail}.mlw"
  } else {
    "\{theory_name}.mlw"
  }
}

///|
/// Extract exact required obligation identity from `ObligationSpec.id`.
/// Supports `<goal>`, `ob:<goal>`, `proof:<goal>`, `ob:proof:<goal>`,
/// `<pkg>::<goal>`, and `<Theory>.<goal>'vc`. Fails closed on empty or whitespace names.
pub fn parse_required_proof_identity(spec_id : String) -> RequiredProofIdentity? {
  let trimmed = trim_ascii_whitespace(spec_id)
  if trimmed.is_empty() {
    return None
  }
  for ch in trimmed {
    if ch == ' ' || ch == '\t' || ch == '\n' || ch == '\r' {
      return None
    }
  }
  let mut rest = trimmed
  if rest.has_prefix("ob:proof:") {
    rest = rest.unsafe_substring(start=9, end=rest.length())
  } else if rest.has_prefix("proof:") {
    rest = rest.unsafe_substring(start=6, end=rest.length())
  } else if rest.has_prefix("ob:") {
    rest = rest.unsafe_substring(start=3, end=rest.length())
  }
  if rest.is_empty() {
    return None
  }
  let mut pkg_qualifier : String? = None
  match find_last_substring(rest, "::") {
    Some(idx) => {
      let left = rest.unsafe_substring(start=0, end=idx)
      let right = rest.unsafe_substring(start=idx + 2, end=rest.length())
      if left.is_empty() || right.is_empty() {
        return None
      }
      pkg_qualifier = Some(left)
      rest = right
    }
    None => ()
  }
  let mut theory_qualifier : String? = None
  match find_last_substring(rest, ".") {
    Some(idx) => {
      let left = rest.unsafe_substring(start=0, end=idx)
      let right = rest.unsafe_substring(start=idx + 1, end=rest.length())
      if left.is_empty() || right.is_empty() {
        return None
      }
      theory_qualifier = Some(left)
      rest = right
    }
    None => ()
  }
  let canonical = strip_vc_suffix(unescape_why3_xml(rest))
  if canonical.is_empty() {
    return None
  }
  Some({ pkg_qualifier, theory_qualifier, goal_name: canonical })
}

///|
/// Parse per-package proof summaries from `moon prove` stdout/stderr.
/// Returns `(package_summaries, solver_missing)`.
pub fn parse_moon_prove_packages(
  stdout : String,
  stderr : String,
) -> (Array[PackageProofSummary], Bool) {
  let combined = "\{stdout}\n\{stderr}"
  if combined.contains("failed to locate any SMT solver") ||
    combined.contains("No SMT solver") {
    return ([], true)
  }
  let out : Array[PackageProofSummary] = []
  let mut current_pkg = ""
  for line_view in combined.split("\n") {
    let raw = line_view.to_owned()
    let trimmed = trim_ascii_whitespace(raw)
    if trimmed.is_empty() {
      current_pkg = ""
      continue
    }
    let indented = raw.has_prefix(" ") || raw.has_prefix("\t")
    if !indented {
      if trimmed == "Summary:" ||
        trimmed.has_prefix("Error") ||
        trimmed.has_prefix("Warning") {
        current_pkg = ""
      } else {
        current_pkg = trimmed
      }
    } else if !current_pkg.is_empty() {
      if trimmed.has_prefix("Succeeded:") {
        let goals = match find_substring_from(trimmed, "goal", 0) {
          Some(gidx) =>
            extract_int_before_goal(trimmed.unsafe_substring(start=0, end=gidx))
          None => 0
        }
        out.push({ package_name: current_pkg, succeeded: true, goals_proved: goals })
        current_pkg = ""
      } else if trimmed.has_prefix("Failed:") {
        let goals = match find_substring_from(trimmed, "goal", 0) {
          Some(gidx) =>
            extract_int_before_goal(trimmed.unsafe_substring(start=0, end=gidx))
          None => 0
        }
        out.push({ package_name: current_pkg, succeeded: false, goals_proved: goals })
        current_pkg = ""
      }
    }
  }
  (out, false)
}

///|
/// Parse `moon prove` stdout/stderr for proved goal count and missing SMT solver.
/// Returns `(goals_proved, solver_missing)`. Never equates exit code 0 alone with proof!
pub fn parse_moon_prove_goals(stdout : String, stderr : String) -> (Int, Bool) {
  let (pkgs, solver_missing) = parse_moon_prove_packages(stdout, stderr)
  if solver_missing {
    return (0, true)
  }
  let mut total = 0
  for pkg in pkgs {
    if pkg.succeeded {
      total = total + pkg.goals_proved
    }
  }
  (total, false)
}

///|
fn extract_json_int_field(json_text : String, key : String) -> Int? {
  let pat = "\"\{key}\":"
  match find_substring_from(json_text, pat, 0) {
    None => None
    Some(idx) => {
      let tail = json_text.unsafe_substring(
        start=idx + pat.length(),
        end=json_text.length(),
      )
      extract_first_int(tail)
    }
  }
}

///|
/// Parse structured summary counts from `moon prove`'s `<pkg>.proof.json`.
pub fn parse_proof_json_summary(raw_json : String) -> ProofJsonSummary? {
  let trimmed = trim_ascii_whitespace(raw_json)
  if trimmed.is_empty() {
    return None
  }
  let summary_slice = match find_substring_from(trimmed, "\"summary\"", 0) {
    Some(idx) => trimmed.unsafe_substring(start=idx, end=trimmed.length())
    None => return None
  }
  let valid_count = match extract_json_int_field(summary_slice, "valid") {
    Some(v) => v
    None => return None
  }
  let invalid_count = match extract_json_int_field(summary_slice, "invalid") {
    Some(v) => v
    None => return None
  }
  let timeout_count = match extract_json_int_field(summary_slice, "timeout") {
    Some(v) => v
    None => return None
  }
  let oom_count = match extract_json_int_field(summary_slice, "oom") {
    Some(v) => v
    None => return None
  }
  let step_limit_count = match extract_json_int_field(summary_slice, "step_limit") {
    Some(v) => v
    None => return None
  }
  let unknown_count = match extract_json_int_field(summary_slice, "unknown") {
    Some(v) => v
    None => return None
  }
  let failure_count = match extract_json_int_field(summary_slice, "failure") {
    Some(v) => v
    None => return None
  }
  let failures_empty = trimmed.contains("\"failures\":[]") ||
    trimmed.contains("\"failures\": []")
  let result_ok = (trimmed.contains("\"result\":\"success\"") ||
    trimmed.contains("\"result\": \"success\"")) &&
    failures_empty
  Some({
    result_ok,
    valid_count,
    invalid_count,
    timeout_count,
    oom_count,
    step_limit_count,
    unknown_count,
    failure_count,
  })
}

///|
/// Parse exact named goal verification records from the latest `<file>` block in `why3session.xml`.
pub fn parse_why3_session_goals(xml : String) -> Array[ProvedGoalRecord] {
  let trimmed = trim_ascii_whitespace(xml)
  if trimmed.is_empty() {
    return []
  }
  let active_xml = match find_last_substring(trimmed, "<file ") {
    Some(idx) => trimmed.unsafe_substring(start=idx, end=trimmed.length())
    None => trimmed
  }
  let records : Array[ProvedGoalRecord] = []
  let mut current_theory = ""
  let mut goal_depth = 0
  let mut transf_depth = 0
  let mut top_goal_name = ""
  let mut top_base_name = ""
  let mut top_proved_attr = false
  let mut top_direct_valid = false
  let mut top_last_status = "unknown"
  let mut subgoal_total = 0
  let mut subgoal_valid = 0
  let mut cur_subgoal_valid = false

  for line_view in active_xml.split("\n") {
    let line = trim_ascii_whitespace(line_view.to_owned())
    if line.is_empty() {
      continue
    }
    if line.contains("<theory ") {
      match xml_attr(line, "name") {
        Some(tn) => current_theory = tn
        None => ()
      }
    }
    if line.contains("<transf ") {
      transf_depth = transf_depth + 1
    }
    if line.contains("<goal ") {
      goal_depth = goal_depth + 1
      if goal_depth == 1 {
        top_goal_name = match xml_attr(line, "name") {
          Some(gn) => gn
          None => ""
        }
        top_base_name = strip_vc_suffix(top_goal_name)
        top_proved_attr = xml_attr(line, "proved") == Some("true")
        top_direct_valid = false
        top_last_status = "unknown"
        subgoal_total = 0
        subgoal_valid = 0
        cur_subgoal_valid = false
      } else if goal_depth == 2 {
        subgoal_total = subgoal_total + 1
        cur_subgoal_valid = xml_attr(line, "proved") == Some("true")
      }
    }
    if line.contains("<result ") {
      let st = match xml_attr(line, "status") {
        Some(s) => s
        None => "unknown"
      }
      if goal_depth == 1 && transf_depth == 0 {
        top_last_status = st
        if st == "valid" {
          top_direct_valid = true
        }
      } else if goal_depth >= 2 {
        if st == "valid" {
          cur_subgoal_valid = true
        }
      }
    }
    if line.contains("</goal>") {
      if goal_depth == 2 {
        if cur_subgoal_valid {
          subgoal_valid = subgoal_valid + 1
        }
        cur_subgoal_valid = false
      } else if goal_depth == 1 && !top_goal_name.is_empty() {
        let all_subgoals_valid = subgoal_total > 0 && subgoal_valid == subgoal_total
        let valid = top_proved_attr || top_direct_valid || all_subgoals_valid
        let status = if valid { "valid" } else { top_last_status }
        records.push({
          theory_name: current_theory,
          goal_name: top_goal_name,
          base_name: top_base_name,
          valid,
          status,
        })
        top_goal_name = ""
        top_base_name = ""
      }
      if goal_depth > 0 {
        goal_depth = goal_depth - 1
      }
    }
    if line.contains("</transf>") && transf_depth > 0 {
      transf_depth = transf_depth - 1
    }
  }
  records
}

///|
fn package_matches_target(full_pkg_name : String, target : String) -> Bool {
  let clean_target = trim_ascii_whitespace(target)
  if clean_target.is_empty() {
    return false
  }
  full_pkg_name == clean_target || full_pkg_name.has_suffix("/\{clean_target}")
}

///|
fn resolve_target_package(
  packages : Array[PackageProofSummary],
  target_pkg : String,
  pkg_qualifier : String?,
) -> PackageProofSummary? {
  let clean_target = trim_ascii_whitespace(target_pkg)
  let use_explicit_target = !clean_target.is_empty() &&
    clean_target != "root" &&
    clean_target != "default"
  let matched : Array[PackageProofSummary] = []
  for pkg in packages {
    let target_ok = if use_explicit_target {
      package_matches_target(pkg.package_name, clean_target)
    } else {
      true
    }
    let qual_ok = match pkg_qualifier {
      Some(pq) => package_matches_target(pkg.package_name, pq)
      None => true
    }
    if target_ok && qual_ok {
      matched.push(pkg)
    }
  }
  if matched.length() == 1 {
    Some(matched[0])
  } else {
    None
  }
}

///|
/// Verify a `ProofContract` obligation against real `moon prove` stdout/stderr, `<pkg>.proof.json`,
/// and `why3session.xml`.
/// Enforces P1-08: requires an exact named goal match inside the exact requested package's Why3
/// theory with `valid == true` and matching `.proof.json` integrity — NEVER substitutes a numeric
/// goal count for named obligation identity!
pub fn verify_moon_prove_artifacts(
  spec : @rt.ObligationSpec,
  exit_code : Int,
  stdout : String,
  stderr : String,
  proof_json : String,
  why3_session_xml : String,
) -> (@rt.EvidenceStatus, String) {
  let (pkgs, solver_missing) = parse_moon_prove_packages(stdout, stderr)
  if solver_missing {
    return (
      Unsupported,
      "rcpt:moon-prove:\{spec.subject_candidate}:\{spec.id}:solver-missing",
    )
  }
  if exit_code != 0 {
    return (
      Failed,
      "rcpt:moon-prove:\{spec.subject_candidate}:\{spec.id}:exit=\{exit_code}",
    )
  }
  let req = match parse_required_proof_identity(spec.id) {
    Some(r) => r
    None =>
      return (
        Unknown,
        "rcpt:moon-prove:\{spec.subject_candidate}:\{spec.id}:invalid-obligation-id",
      )
  }
  let matched_pkg = match
    resolve_target_package(pkgs, spec.target_pkg, req.pkg_qualifier) {
    Some(p) => p
    None =>
      return (
        Unknown,
        "rcpt:moon-prove:\{spec.subject_candidate}:\{spec.id}:pkg-mismatch",
      )
  }
  if !matched_pkg.succeeded {
    return (
      Failed,
      "rcpt:moon-prove:\{spec.subject_candidate}:\{spec.id}:pkg-failed:\{matched_pkg.package_name}",
    )
  }
  if matched_pkg.goals_proved <= 0 {
    return (
      Unknown,
      "rcpt:moon-prove:\{spec.subject_candidate}:\{spec.id}:zero-goals:\{matched_pkg.package_name}",
    )
  }
  let pj = match parse_proof_json_summary(proof_json) {
    Some(s) => s
    None =>
      return (
        Unknown,
        "rcpt:moon-prove:\{spec.subject_candidate}:\{spec.id}:missing-proof-json",
      )
  }
  let has_json_error = pj.invalid_count > 0 ||
    pj.timeout_count > 0 ||
    pj.oom_count > 0 ||
    pj.step_limit_count > 0 ||
    pj.unknown_count > 0 ||
    pj.failure_count > 0
  if has_json_error {
    return (
      Failed,
      "rcpt:moon-prove:\{spec.subject_candidate}:\{spec.id}:proof-json-failed",
    )
  }
  if !pj.result_ok || pj.valid_count <= 0 || pj.valid_count != matched_pkg.goals_proved {
    return (
      Unknown,
      "rcpt:moon-prove:\{spec.subject_candidate}:\{spec.id}:proof-json-mismatch",
    )
  }
  let expected_theory = encode_why3_pkg_theory(matched_pkg.package_name)
  match req.theory_qualifier {
    Some(tq) =>
      if tq != expected_theory {
        return (
          Unknown,
          "rcpt:moon-prove:\{spec.subject_candidate}:\{spec.id}:theory-mismatch:\{tq}",
        )
      }
    None => ()
  }
  let goals = parse_why3_session_goals(why3_session_xml)
  for g in goals {
    if g.theory_name == expected_theory &&
      (g.base_name == req.goal_name || g.goal_name == req.goal_name) {
      if g.valid {
        return (
          Proved,
          "rcpt:moon-prove:\{spec.subject_candidate}:\{matched_pkg.package_name}::\{g.goal_name}:goals=\{matched_pkg.goals_proved}",
        )
      } else {
        return (
          Failed,
          "rcpt:moon-prove:\{spec.subject_candidate}:\{matched_pkg.package_name}::\{g.goal_name}:status=\{g.status}",
        )
      }
    }
  }
  // Exact requested obligation/goal name was NOT proved in this package — fail closed!
  (
    Unknown,
    "rcpt:moon-prove:\{spec.subject_candidate}:\{spec.id}:goal-not-found:\{req.goal_name}",
  )
}

///|
fn cleanup_prove_target_dir(
  procs : @rt.ProcessService,
  worktree_path : String,
  timeout_ms : Int64,
) -> Unit {
  ignore(
    (procs.exec)({
      program: "/bin/sh",
      args: ["-c", "rm -rf \".moon-prove-verify\""],
      cwd: Some(worktree_path),
      env: deterministic_env(),
      timeout_ms,
    }),
  )
}

///|
fn read_and_cleanup_prove_artifacts(
  procs : @rt.ProcessService,
  worktree_path : String,
  mlw_filename : String,
  timeout_ms : Int64,
) -> (String, String) {
  let sep = "===SELUNE_PROVE_ARTIFACT_SEP==="
  let script =
    #|mlw="$1"
    #|f=$(find ".moon-prove-verify/verif" -type f -name "$mlw" 2>/dev/null | head -n 1)
    #|if [ -n "$f" ]; then
    #|  d=$(dirname "$f")
    #|  pj=$(find "$d" -maxdepth 1 -type f -name "*.proof.json" 2>/dev/null | head -n 1)
    #|  if [ -n "$pj" ]; then cat "$pj"; fi
    #|  printf '\n===SELUNE_PROVE_ARTIFACT_SEP===\n'
    #|  ws=$(find "$d/.why3harness" -type f -name "why3session.xml" 2>/dev/null | head -n 1)
    #|  if [ -n "$ws" ]; then cat "$ws"; fi
    #|fi
    #|rm -rf ".moon-prove-verify"
  match
    (procs.exec)({
      program: "/bin/sh",
      args: ["-c", script, "prove-read", mlw_filename],
      cwd: Some(worktree_path),
      env: deterministic_env(),
      timeout_ms,
    }) {
    Success(po) =>
      match find_substring_from(po.stdout, sep, 0) {
        Some(idx) => {
          let pj = po.stdout.unsafe_substring(start=0, end=idx)
          let xml = po.stdout.unsafe_substring(
            start=idx + sep.length(),
            end=po.stdout.length(),
          )
          (pj, xml)
        }
        None => ("", "")
      }
    _ => ("", "")
  }
}

///|
/// Execute real `moon prove` in an isolated clean target dir inside `worktree_path`
/// and bind the verdict strictly to the exact named goal/obligation in the target
/// package's `.proof.json` and `why3session.xml` (P1-08).
pub fn run_real_moon_prove(
  procs : @rt.ProcessService,
  cfg : GitMoonConfig,
  worktree_path : String,
  spec : @rt.ObligationSpec,
) -> @rt.EvidenceVerdict {
  cleanup_prove_target_dir(procs, worktree_path, cfg.command_timeout_ms)
  let args : Array[String] = ["prove", "--target-dir", ".moon-prove-verify"]
  if !spec.target_pkg.is_empty() &&
    spec.target_pkg != "root" &&
    spec.target_pkg != "default" {
    args.push(spec.target_pkg)
  }
  match
    (procs.exec)({
      program: cfg.moon_bin,
      args,
      cwd: Some(worktree_path),
      env: deterministic_env(),
      timeout_ms: cfg.command_timeout_ms,
    }) {
    Success(po) => {
      let (pkgs, solver_missing) = parse_moon_prove_packages(po.stdout, po.stderr)
      let (proof_json, why3_xml) = if !solver_missing && po.exit_code == 0 {
        match parse_required_proof_identity(spec.id) {
          Some(req) =>
            match resolve_target_package(pkgs, spec.target_pkg, req.pkg_qualifier) {
              Some(matched_pkg) =>
                if matched_pkg.succeeded && matched_pkg.goals_proved > 0 {
                  let mlw_file = why3_mlw_filename(
                    encode_why3_pkg_theory(matched_pkg.package_name),
                  )
                  read_and_cleanup_prove_artifacts(
                    procs,
                    worktree_path,
                    mlw_file,
                    cfg.command_timeout_ms,
                  )
                } else {
                  cleanup_prove_target_dir(
                    procs,
                    worktree_path,
                    cfg.command_timeout_ms,
                  )
                  ("", "")
                }
              None => {
                cleanup_prove_target_dir(
                  procs,
                  worktree_path,
                  cfg.command_timeout_ms,
                )
                ("", "")
              }
            }
          None => {
            cleanup_prove_target_dir(procs, worktree_path, cfg.command_timeout_ms)
            ("", "")
          }
        }
      } else {
        cleanup_prove_target_dir(procs, worktree_path, cfg.command_timeout_ms)
        ("", "")
      }
      let (status, receipt_digest) = verify_moon_prove_artifacts(
        spec,
        po.exit_code,
        po.stdout,
        po.stderr,
        proof_json,
        why3_xml,
      )
      {
        evidence_id: "ev:moon-prove:\{spec.subject_candidate}:\{spec.id}:\{spec.closure_digest}",
        subject_candidate: spec.subject_candidate,
        closure_digest: spec.closure_digest,
        obligation_id: spec.id,
        status,
        verification_method: "moon-prove",
        toolchain_digest: cfg.toolchain_digest,
        receipt_digest,
        duration_ms: po.duration_ms,
        superseded: false,
      }
    }
    Failure(pe) => {
      cleanup_prove_target_dir(procs, worktree_path, cfg.command_timeout_ms)
      {
        evidence_id: "ev:moon-prove:\{spec.subject_candidate}:\{spec.id}:\{spec.closure_digest}",
        subject_candidate: spec.subject_candidate,
        closure_digest: spec.closure_digest,
        obligation_id: spec.id,
        status: if pe.timed_out { Timeout } else { ToolError },
        verification_method: "moon-prove",
        toolchain_digest: cfg.toolchain_digest,
        receipt_digest: "rcpt:moon-prove:err:\{spec.subject_candidate}",
        duration_ms: 0L,
        superseded: false,
      }
    }
    Interrupted(TimedOut(ms)) | InterruptedWithCleanup(TimedOut(ms), _) => {
      cleanup_prove_target_dir(procs, worktree_path, cfg.command_timeout_ms)
      {
        evidence_id: "ev:moon-prove:\{spec.subject_candidate}:\{spec.id}:\{spec.closure_digest}",
        subject_candidate: spec.subject_candidate,
        closure_digest: spec.closure_digest,
        obligation_id: spec.id,
        status: Timeout,
        verification_method: "moon-prove",
        toolchain_digest: cfg.toolchain_digest,
        receipt_digest: "rcpt:moon-prove:timeout:\{spec.subject_candidate}",
        duration_ms: ms,
        superseded: false,
      }
    }
    Interrupted(_) | InterruptedWithCleanup(_, _) => {
      cleanup_prove_target_dir(procs, worktree_path, cfg.command_timeout_ms)
      {
        evidence_id: "ev:moon-prove:\{spec.subject_candidate}:\{spec.id}:\{spec.closure_digest}",
        subject_candidate: spec.subject_candidate,
        closure_digest: spec.closure_digest,
        obligation_id: spec.id,
        status: Cancelled,
        verification_method: "moon-prove",
        toolchain_digest: cfg.toolchain_digest,
        receipt_digest: "rcpt:moon-prove:cancelled:\{spec.subject_candidate}",
        duration_ms: 0L,
        superseded: false,
      }
    }
    Defect(_) | FailureWithCleanup(_, _) => {
      cleanup_prove_target_dir(procs, worktree_path, cfg.command_timeout_ms)
      {
        evidence_id: "ev:moon-prove:\{spec.subject_candidate}:\{spec.id}:\{spec.closure_digest}",
        subject_candidate: spec.subject_candidate,
        closure_digest: spec.closure_digest,
        obligation_id: spec.id,
        status: ToolError,
        verification_method: "moon-prove",
        toolchain_digest: cfg.toolchain_digest,
        receipt_digest: "rcpt:moon-prove:err:\{spec.subject_candidate}",
        duration_ms: 0L,
        superseded: false,
      }
    }
  }
}

///|
priv struct ValidatedBatchTree {
  member_commits : Array[String]
  merged_tree_sha : String
  merged_commit_sha : String
}

///|
fn batch_validation_key(base_sha : String, cand_ids : Array[String]) -> String {
  let sb = StringBuilder()
  sb.write_string(base_sha)
  sb.write_string("::")
  for i in 0..<cand_ids.length() {
    if i > 0 {
      sb.write_string(",")
    }
    sb.write_string(cand_ids[i])
  }
  sb.to_string()
}

///|
/// Resolve EVERY member ID in `cand_ids` to its immutable commit SHA up front (P0-10 / F02).
/// Fails closed if `cand_ids` is empty or ANY member is unmapped (never skips silently!).
fn resolve_all_member_commits(
  cand_ids : Array[String],
  candidate_commits : Map[String, String],
) -> Result[Array[(String, String)], String] {
  if cand_ids.is_empty() {
    return Err("batch has zero candidate members")
  }
  let resolved : Array[(String, String)] = []
  for cid in cand_ids {
    match candidate_commits.get(cid) {
      Some(csha) =>
        if trim_ascii_whitespace(csha).is_empty() {
          return Err("empty commit SHA mapped for candidate \{cid}")
        } else {
          resolved.push((cid, trim_ascii_whitespace(csha)))
        }
      None => return Err("unmapped candidate in batch: \{cid}")
    }
  }
  Ok(resolved)
}

///|
/// Build a real Git-worktree + real `moon check` / `moon test` / `moon prove`
/// `ValidationServices` bundle driven entirely by `ProcessService`, `ClockService`,
/// and `TraceService`.
/// Enforces P0-10 (fail-closed complete member resolution & exact validated merged tree
/// verification at CAS publication) and P1-08 (live `moon prove` invocation).
pub fn build_real_git_moon_services(
  cfg : GitMoonConfig,
  procs : @rt.ProcessService,
  clock : @rt.ClockService,
  trace : @rt.TraceService,
  initial_digests : Map[String, String],
  candidate_commits : Map[String, String],
) -> Result[@rt.ValidationServices, String] {
  let init_sha = match git_head_sha(procs, cfg) {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  let init_rev = "rev:\{init_sha}"
  let history : Array[String] = [init_rev]
  let rev_snapshots : Map[String, Map[String, String]] = Map([])
  rev_snapshots[init_rev] = clone_str_map(initial_digests)
  let validated_batches : Map[String, ValidatedBatchTree] = Map([])
  let wt_seq : Ref[Int] = { val: 0 }

  let strip_rev_prefix = (rev : String) => {
    if rev.has_prefix("rev:") {
      rev.unsafe_substring(start=4, end=rev.length())
    } else {
      rev
    }
  }

  let store : @rt.ProjectStore = {
    head_revision: () =>
      match git_head_sha(procs, cfg) {
        Ok(s) => "rev:\{s}"
        Err(_) => history[history.length() - 1]
      },
    digest_at: (rev, def_id) =>
      match rev_snapshots.get(rev) {
        Some(m) => m.get(def_id)
        None => None
      },
    head_digests: () => {
      let cur = match git_head_sha(procs, cfg) {
        Ok(s) => "rev:\{s}"
        Err(_) => history[history.length() - 1]
      }
      match rev_snapshots.get(cur) {
        Some(m) => clone_str_map(m)
        None => Map([])
      }
    },
    create_worktree: (cand_id, base_rev) => {
      wt_seq.val = wt_seq.val + 1
      let wt_id = "cell-\{cand_id}-\{wt_seq.val}"
      let wt_path = "\{cfg.worktree_root}/\{wt_id}"
      // Batch worktrees start at base_rev and immediately materialize the frozen merged tree.
      // Individual candidate worktrees MUST have an explicit immutable commit mapping (P0-10)!
      let target_ref = if cand_id.has_prefix("batch-") {
        strip_rev_prefix(base_rev)
      } else {
        match candidate_commits.get(cand_id) {
          Some(csha) =>
            if trim_ascii_whitespace(csha).is_empty() {
              return Err({
                code: "UNMAPPED_CANDIDATE",
                message: "empty commit SHA mapped for candidate \{cand_id}",
              })
            } else {
              trim_ascii_whitespace(csha)
            }
          None =>
            return Err({
              code: "UNMAPPED_CANDIDATE",
              message: "no immutable commit mapped for candidate \{cand_id}",
            })
        }
      }
      match
        run_git(
          procs,
          cfg.repo_path,
          [
            "worktree",
            "add",
            "--detach",
            "--lock",
            "--reason",
            "cell=\{wt_id}",
            wt_path,
            target_ref,
          ],
          cfg.command_timeout_ms,
        ) {
        Ok(_) => Ok({ id: wt_id, path: wt_path, base_rev })
        Err(e) => Err({ code: "WORKTREE_ADD_FAILED", message: e })
      }
    },
    remove_worktree: wt => {
      // Enforce a bounded OS timeout on worktree cleanup (capped at 5s or cfg.command_timeout_ms).
      let cleanup_cap_ms = if cfg.command_timeout_ms > 0L &&
        cfg.command_timeout_ms < 5000L {
        cfg.command_timeout_ms
      } else {
        5000L
      }
      ignore(
        run_git(
          procs,
          cfg.repo_path,
          ["worktree", "unlock", wt.path],
          cleanup_cap_ms,
        ),
      )
      match
        run_git(
          procs,
          cfg.repo_path,
          ["worktree", "remove", "--force", wt.path],
          cleanup_cap_ms,
        ) {
        Ok(_) => Ok(())
        Err(e) => Err({ code: "WORKTREE_REMOVE_FAILED", message: e })
      }
    },
    publish_atomic: (expected_head, _proposed_rev, cand_ids, new_digests) => {
      let expected_sha = strip_rev_prefix(expected_head)
      // P0-10: Fail closed unless EVERY requested candidate is mapped!
      let resolved = match resolve_all_member_commits(cand_ids, candidate_commits) {
        Ok(r) => r
        Err(e) => return Err({ code: "UNMAPPED_CANDIDATE", message: e })
      }
      let key = batch_validation_key(expected_sha, cand_ids)
      // P0-10: Require exact validated merged tree matching ALL frozen member commit SHAs!
      let validated = match validated_batches.get(key) {
        Some(v) => v
        None =>
          return Err({
            code: "UNVALIDATED_BATCH_TREE",
            message: "refusing to publish unvalidated batch on \{expected_sha}",
          })
      }
      let cur_commits : Array[String] = []
      for item in resolved {
        cur_commits.push(item.1)
      }
      if cur_commits != validated.member_commits {
        return Err({
          code: "COMMIT_MAPPING_CHANGED",
          message: "candidate commit mapping mutated after whole-program validation",
        })
      }
      // Verify the merged commit's exact tree OID still matches the validated tree OID!
      let commit_tree_sha = match
        run_git(
          procs,
          cfg.repo_path,
          ["rev-parse", "\{validated.merged_commit_sha}^{tree}"],
          cfg.command_timeout_ms,
        ) {
        Ok(po) => trim_ascii_whitespace(po.stdout)
        Err(e) =>
          return Err({
            code: "TREE_VERIFY_FAILED",
            message: "failed to verify validated commit tree: \{e}",
          })
      }
      if commit_tree_sha != validated.merged_tree_sha {
        return Err({
          code: "VALIDATED_TREE_MISMATCH",
          message: "expected validated tree \{validated.merged_tree_sha}, got \{commit_tree_sha}",
        })
      }
      match
        git_cas_publish_ref(
          procs,
          cfg,
          expected_sha,
          validated.merged_commit_sha,
        ) {
        Ok(landed_sha) => {
          let landed_rev = "rev:\{landed_sha}"
          rev_snapshots[landed_rev] = clone_str_map(new_digests)
          history.push(landed_rev)
          Ok(landed_rev)
        }
        Err(e) => Err({ code: "CAS_PUBLISH_REJECTED", message: e })
      }
    },
    accepted_history: () => history.copy(),
    expire_overlay: _cand_id => Ok(()),
  }

  let compiler : @rt.CompilerService = {
    check_package: (wt, cand_id, _pkg, closure_digest) =>
      run_real_moon_check(procs, cfg, wt.path, cand_id, closure_digest),
    check_whole_program: (wt, cand_ids, batch_closure) => {
      // P0-10: Freeze ALL member commit SHAs up front; fail closed if any member is unmapped!
      let resolved = match resolve_all_member_commits(cand_ids, candidate_commits) {
        Ok(r) => r
        Err(e) =>
          return {
            status: Failed,
            subject_candidate: "batch",
            closure_digest: batch_closure,
            toolchain_digest: cfg.toolchain_digest,
            receipt_digest: "rcpt:wp:unmapped-member",
            diagnostics: [e],
            duration_ms: 0L,
          }
      }
      let base_sha = strip_rev_prefix(wt.base_rev)
      let mut cur_tree_base = base_sha
      let mut last_tree_sha = ""
      let member_commits : Array[String] = []
      let member_names = StringBuilder()
      for i in 0..<resolved.length() {
        let (cid, csha) = resolved[i]
        member_commits.push(csha)
        if i > 0 {
          member_names.write_string("+")
        }
        member_names.write_string(cid)
        let tree_sha = match git_merge_tree_check(procs, cfg, cur_tree_base, csha) {
          Ok(t) => t
          Err(e) =>
            return {
              status: Failed,
              subject_candidate: cid,
              closure_digest: batch_closure,
              toolchain_digest: cfg.toolchain_digest,
              receipt_digest: "rcpt:wp:merge-conflict",
              diagnostics: [e],
              duration_ms: 0L,
            }
        }
        last_tree_sha = tree_sha
        // Use temporary intermediate commit ONLY if more members remain to merge;
        // the final published commit has parent directly equal to `base_sha` (1:1 with P0-11 Option A!).
        if i + 1 < resolved.length() {
          cur_tree_base = match
            run_git(
              procs,
              cfg.repo_path,
              [
                "commit-tree",
                tree_sha,
                "-p",
                cur_tree_base,
                "-m",
                "ephemeral merge scratch \{cid}",
              ],
              cfg.command_timeout_ms,
            ) {
            Ok(po) => trim_ascii_whitespace(po.stdout)
            Err(e) =>
              return {
                status: ToolError,
                subject_candidate: cid,
                closure_digest: batch_closure,
                toolchain_digest: cfg.toolchain_digest,
                receipt_digest: "rcpt:wp:commit-tree-err",
                diagnostics: [e],
                duration_ms: 0L,
              }
          }
        }
      }
      // Single atomic batch-tip commit directly descending from `base_sha` with exact `last_tree_sha`!
      let batch_tip_commit = match
        run_git(
          procs,
          cfg.repo_path,
          [
            "commit-tree",
            last_tree_sha,
            "-p",
            base_sha,
            "-m",
            "land validated batch \{member_names.to_string()}",
          ],
          cfg.command_timeout_ms,
        ) {
        Ok(po) => trim_ascii_whitespace(po.stdout)
        Err(e) =>
          return {
            status: ToolError,
            subject_candidate: "batch",
            closure_digest: batch_closure,
            toolchain_digest: cfg.toolchain_digest,
            receipt_digest: "rcpt:wp:commit-tree-err",
            diagnostics: [e],
            duration_ms: 0L,
          }
      }
      match
        run_git(
          procs,
          wt.path,
          ["checkout", "--detach", "--force", batch_tip_commit],
          cfg.command_timeout_ms,
        ) {
        Ok(_) => ()
        Err(e) =>
          return {
            status: ToolError,
            subject_candidate: "batch",
            closure_digest: batch_closure,
            toolchain_digest: cfg.toolchain_digest,
            receipt_digest: "rcpt:wp:checkout-err",
            diagnostics: [e],
            duration_ms: 0L,
          }
      }
      let ck = run_real_moon_check(procs, cfg, wt.path, "batch", batch_closure)
      if ck.status == Passed && !last_tree_sha.is_empty() {
        validated_batches[batch_validation_key(base_sha, cand_ids)] = {
          member_commits,
          merged_tree_sha: last_tree_sha,
          merged_commit_sha: batch_tip_commit,
        }
        { ..ck, receipt_digest: "rcpt:tree:\{last_tree_sha}" }
      } else {
        ck
      }
    },
  }

  let tests : @rt.TestService = {
    run_obligation: (wt, spec) => run_real_moon_test(procs, cfg, wt.path, spec),
  }

  let proofs : @rt.ProofService = {
    run_proof: (wt, spec) => run_real_moon_prove(procs, cfg, wt.path, spec),
  }

  Ok({ store, compiler, tests, proofs, processes: procs, clock, trace })
}
