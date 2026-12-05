///|
/// Filesystem, path resolution, pure-MoonBit SHA-256 hashing, and subprocess helpers.

///|
fn fs_exists(path : String) -> Bool {
  @fs.path_exists(path)
}

///|
fn fs_is_dir(path : String) -> Bool {
  if !@fs.path_exists(path) {
    return false
  }
  try @fs.is_dir(path) catch {
    _ => false
  }
}

///|
fn fs_is_file(path : String) -> Bool {
  if !@fs.path_exists(path) {
    return false
  }
  try @fs.is_file(path) catch {
    _ => false
  }
}

///|
fn fs_read_string_opt(path : String) -> String? {
  if !fs_is_file(path) {
    return None
  }
  try Some(@fs.read_file_to_string(path)) catch {
    _ => None
  }
}

///|
fn fs_read_bytes_opt(path : String) -> Bytes? {
  if !fs_is_file(path) {
    return None
  }
  try Some(@fs.read_file_to_bytes(path)) catch {
    _ => None
  }
}

///|
fn fs_write_string(path : String, content : String) -> Result[Unit, String] {
  let parent = @core.path_dirname(path)
  if parent.length() > 0 && parent != "." && !fs_is_dir(parent) {
    ignore(host_mkdir_p(parent))
  }
  try {
    @fs.write_string_to_file(path, content)
    Ok(())
  } catch {
    @fs.IOError(msg) => Err("failed to write " + path + ": " + msg)
  }
}

///|
fn fs_remove_file_opt(path : String) -> Unit {
  try @fs.remove_file(path) catch {
    _ => ()
  }
}

///|
fn fs_list_dir_sorted(dir : String) -> Array[String] {
  if !fs_is_dir(dir) {
    return []
  }
  let entries : ArrayView[String] = try @fs.read_dir(dir) catch {
    _ => return []
  }
  let out : Array[String] = []
  for name in entries {
    out.push(name)
  }
  @core.sort_strings_lex(out)
  out
}

///|
fn env_home() -> String {
  match @env.get_env_var("HOME") {
    Some(h) => @core.strip_trailing_char(h, 47)
    None => ""
  }
}

///|
fn env_cwd() -> String {
  match @env.current_dir() {
    Some(d) => d
    None => "."
  }
}

///|
fn expand_home(p : String) -> String {
  let s = @core.trim(p)
  let home = env_home()
  if home.length() == 0 {
    return s
  }
  if s == "~" {
    return home
  }
  if s.has_prefix("~/") {
    return home + @core.slice(s, 1, s.length())
  }
  s
}

///|
fn home_rel(p : String) -> String {
  if p.length() == 0 {
    return p
  }
  let full = expand_home(p)
  let home = env_home()
  if home.length() > 0 && (full == home || full.has_prefix(home + "/")) {
    "~" + @core.slice(full, home.length(), full.length())
  } else {
    p
  }
}

///|
fn resolve_repo_path(raw_path : String, repo_root : String) -> String {
  let s = @core.trim(raw_path)
  if s.has_prefix("~") {
    expand_home(s)
  } else if s.has_prefix("/") {
    s
  } else if repo_root.length() > 0 {
    @core.path_normalize(@core.path_join(repo_root, s))
  } else {
    @core.path_normalize(s)
  }
}

///|
fn repo_rel(raw_path : String, repo_root : String) -> String {
  if raw_path.length() == 0 {
    return raw_path
  }
  if repo_root.length() > 0 {
    let target = host_realpath(resolve_repo_path(raw_path, repo_root))
    let base = host_realpath(repo_root)
    match @core.path_rel_to(target, base) {
      Some(rel) => return rel
      None => ()
    }
  }
  home_rel(raw_path)
}

///|
/// Resolve the `llm-wiki/` root directory from explicit `--root`/`--wiki`, `$SIM_WIKI`, or upward search.
fn resolve_wiki_root(explicit : String?) -> Result[String, String] {
  match explicit {
    Some(r) => {
      let expanded = expand_home(r)
      let abs_p = if expanded.has_prefix("/") {
        expanded
      } else {
        @core.path_normalize(@core.path_join(env_cwd(), expanded))
      }
      return Ok(host_realpath(abs_p))
    }
    None => ()
  }
  match @env.get_env_var("SIM_WIKI") {
    Some(w) =>
      if @core.trim(w).length() > 0 {
        let expanded = expand_home(w)
        return Ok(host_realpath(expanded))
      }
    None => ()
  }
  // Search upward from current working directory
  let mut cur = host_realpath(env_cwd())
  for _step = 0; _step < 32; _step = _step + 1 {
    let cand = @core.path_join(cur, "llm-wiki")
    if fs_is_dir(@core.path_join(cand, "wiki")) {
      return Ok(cand)
    }
    if @core.path_basename(cur) == "llm-wiki" &&
      fs_is_dir(@core.path_join(cur, "wiki")) {
      return Ok(cur)
    }
    let parent = @core.path_dirname(cur)
    if parent == cur {
      break
    }
    cur = parent
  }
  Err("no llm-wiki/ found: pass --root DIR (or --wiki DIR) or set SIM_WIKI")
}

///|
fn sha256_file_hex(path : String) -> String? {
  match fs_read_bytes_opt(path) {
    Some(bytes) => {
      let digest = @crypto.sha256(bytes)
      Some(@crypto.bytes_to_hex_string(digest))
    }
    None => None
  }
}

///|
/// Run a subprocess and capture (exit_code, stdout, stderr) via private temp directory.
fn run_capture(argv : Array[String], cwd : String) -> (Int, String, String) {
  match host_mkdtemp("wiki-tool-") {
    None => (127, "", "failed to allocate temp dir")
    Some(tmp) => {
      let out_p = @core.path_join(tmp, "out.txt")
      let err_p = @core.path_join(tmp, "err.txt")
      let rc = host_run_cmd(argv, cwd, out_p, err_p)
      let stdout = match fs_read_string_opt(out_p) {
        Some(s) => s
        None => ""
      }
      let stderr = match fs_read_string_opt(err_p) {
        Some(s) => s
        None => ""
      }
      host_rm_rf(tmp)
      (rc, stdout, stderr)
    }
  }
}

///|
fn run_git(repo_dir : String, git_args : Array[String]) -> (Int, String, String) {
  let argv : Array[String] = ["git", "-C", expand_home(repo_dir)]
  for a in git_args {
    argv.push(a)
  }
  run_capture(argv, "")
}

///|
fn is_hex_commit_prefix(raw : String) -> Bool {
  let (sha, _has_at, _rest) = @core.partition(raw, "@")
  if sha.length() < 7 || sha.length() > 40 {
    return false
  }
  for i = 0; i < sha.length(); i = i + 1 {
    let c = sha.code_unit_at(i).to_int()
    if !(@core.is_ascii_digit(c) || (c >= 97 && c <= 102)) {
      return false
    }
  }
  true
}

///|
fn is_unit_name(raw : String) -> Bool {
  if @core.index_of(raw, "/", 0) >= 0 {
    return false
  }
  raw.has_suffix(".service") ||
  raw.has_suffix(".timer") ||
  raw.has_suffix(".socket") ||
  raw.has_suffix(".path") ||
  raw.has_suffix(".target") ||
  raw.has_suffix(".mount")
}

///|
fn is_ledger_id(raw : String) -> Bool {
  let parts = @core.split_by_code(raw, 47)
  if parts.length() != 3 {
    return false
  }
  if parts[0].length() == 0 || parts[1].length() == 0 || parts[2].length() == 0 {
    return false
  }
  for i = 0; i < parts[2].length(); i = i + 1 {
    if !@core.is_ascii_digit(parts[2].code_unit_at(i).to_int()) {
      return false
    }
  }
  true
}

///|
fn canonical_evidence_fs(
  raw_in : String,
  repo_root : String,
) -> Result[String, String] {
  let raw = @core.trim(raw_in)
  let (k0, has_colon, v0) = @core.partition(raw, ":")
  let (kind, val) = if has_colon &&
    v0.length() > 0 &&
    (k0 == "commit" || k0 == "unit" || k0 == "path" || k0 == "ledger") {
    (k0, v0)
  } else if is_ledger_id(raw) && !fs_exists(resolve_repo_path(raw, repo_root)) {
    ("ledger", raw)
  } else if is_unit_name(raw) {
    ("unit", raw)
  } else if is_hex_commit_prefix(raw) {
    ("commit", raw)
  } else {
    ("path", raw)
  }
  match kind {
    "commit" => {
      // Support both `commit:<sha>:<repo-rel-path>` (S11) and `commit:<sha>[@<repo>]`
      let (head_part, has_path_colon, file_rel_raw) = @core.partition(val, ":")
      if has_path_colon && file_rel_raw.length() > 0 {
        let (sha, _, git_repo_raw) = @core.partition(head_part, "@")
        let git_repo = if git_repo_raw.length() > 0 {
          resolve_repo_path(git_repo_raw, repo_root)
        } else if repo_root.length() > 0 {
          repo_root
        } else {
          "."
        }
        let (rc1, full_out, _) = run_git(git_repo, [
          "rev-parse",
          "--verify",
          "--quiet",
          sha + "^{commit}",
        ])
        if rc1 != 0 {
          return Err("evidence: no commit " + sha + " in repo " + git_repo)
        }
        let full_sha = @core.trim(full_out)
        let clean_rel = @core.trim(file_rel_raw)
        let (rc2, _, _) = run_git(git_repo, [
          "cat-file",
          "-e",
          full_sha + ":" + clean_rel,
        ])
        if rc2 != 0 {
          return Err(
            "evidence: path '" + clean_rel + "' not found at commit " + full_sha,
          )
        }
        return Ok("commit:" + full_sha + ":" + clean_rel)
      }
      let (sha, _, git_repo_raw) = @core.partition(val, "@")
      let git_repo = if git_repo_raw.length() > 0 {
        resolve_repo_path(git_repo_raw, repo_root)
      } else if repo_root.length() > 0 {
        repo_root
      } else {
        "."
      }
      let (rc1, top_out, _) = run_git(git_repo, ["rev-parse", "--show-toplevel"])
      let (rc2, full_out, _) = run_git(git_repo, [
        "rev-parse",
        "--verify",
        "--quiet",
        sha + "^{commit}",
      ])
      if rc1 != 0 || rc2 != 0 {
        return Err("evidence: no commit " + sha + " in repo " + git_repo)
      }
      Ok(
        "commit:" +
        @core.trim(full_out) +
        "@" +
        repo_rel(@core.trim(top_out), repo_root),
      )
    }
    "unit" => {
      if host_which("systemctl").length() == 0 {
        return Err("evidence: systemctl not found, cannot check unit")
      }
      let (rc, _, _) = run_capture(["systemctl", "--user", "cat", val], "")
      if rc != 0 {
        return Err("evidence: no user unit " + val)
      }
      Ok("unit:" + val)
    }
    "ledger" => {
      let sf_name = match @env.get_env_var("SF_BIN") {
        Some(s) => if s.length() > 0 { s } else { "sf" }
        None => "sf"
      }
      let sf = host_which(sf_name)
      if sf.length() > 0 {
        let (rc, _, _) = run_capture([sf, "show", val], "")
        if rc != 0 {
          return Err("evidence: no ledger event " + val)
        }
      }
      Ok("ledger:" + val)
    }
    _ => {
      let (p_raw, _, want) = @core.partition(val, "@")
      let p = host_realpath(resolve_repo_path(p_raw, repo_root))
      if !fs_is_file(p) {
        return Err("evidence: no file " + p_raw)
      }
      let got = match sha256_file_hex(p) {
        Some(h) => h
        None => return Err("evidence: failed to hash " + p_raw)
      }
      if want.length() > 0 && want != got {
        return Err("evidence: " + p_raw + " sha256 is " + got + ", not " + want)
      }
      Ok("path:" + repo_rel(p, repo_root) + "@" + got)
    }
  }
}

///|
fn verify_evidence_fs(ev : String, repo_root : String) -> (String, String) {
  let (kind, _, val) = @core.partition(ev, ":")
  match kind {
    "commit" => {
      let (head_part, has_path_colon, file_rel_raw) = @core.partition(val, ":")
      if has_path_colon && file_rel_raw.length() > 0 {
        let (sha, _, git_repo_raw) = @core.partition(head_part, "@")
        let target = if git_repo_raw.length() > 0 {
          resolve_repo_path(git_repo_raw, repo_root)
        } else if repo_root.length() > 0 {
          repo_root
        } else {
          "."
        }
        let (rc1, _, _) = run_git(target, ["cat-file", "-e", sha + "^{commit}"])
        if rc1 != 0 {
          return ("missing", "commit " + sha + " not found in repo")
        }
        let clean_rel = @core.trim(file_rel_raw)
        let (rc2, _, _) = run_git(target, [
          "cat-file",
          "-e",
          sha + ":" + clean_rel,
        ])
        if rc2 != 0 {
          return (
            "missing",
            "path " + clean_rel + " not found at commit " + sha,
          )
        }
        return ("ok", "")
      }
      let (sha, _, git_repo_raw) = @core.partition(val, "@")
      let target = if git_repo_raw.length() > 0 {
        resolve_repo_path(git_repo_raw, repo_root)
      } else if repo_root.length() > 0 {
        repo_root
      } else {
        "."
      }
      let (rc, _, _) = run_git(target, ["cat-file", "-e", sha + "^{commit}"])
      if rc != 0 {
        let label = if git_repo_raw.length() > 0 { git_repo_raw } else { "." }
        ("missing", "commit " + sha + " not found in " + label)
      } else {
        ("ok", "")
      }
    }
    "unit" => {
      if host_which("systemctl").length() == 0 {
        return ("skip", "systemctl not found")
      }
      let (rc, _, _) = run_capture(["systemctl", "--user", "cat", val], "")
      if rc != 0 {
        ("missing", "user unit " + val + " not found")
      } else {
        ("ok", "")
      }
    }
    "ledger" => {
      let sf_name = match @env.get_env_var("SF_BIN") {
        Some(s) => if s.length() > 0 { s } else { "sf" }
        None => "sf"
      }
      let sf = host_which(sf_name)
      if sf.length() == 0 {
        return ("skip", "sf not found")
      }
      let (rc, _, _) = run_capture([sf, "show", val], "")
      if rc != 0 {
        ("missing", "ledger event " + val + " not found")
      } else {
        ("ok", "")
      }
    }
    "path" => {
      let (p_raw, _, want) = @core.partition(val, "@")
      let p = resolve_repo_path(p_raw, repo_root)
      if !fs_is_file(p) {
        return ("missing", "file " + p_raw + " not found")
      }
      if want.length() > 0 {
        match sha256_file_hex(p) {
          Some(got) =>
            if got != want {
              return (
                "changed",
                "file " + p_raw + " changed since deploy (sha256 differs)",
              )
            }
          None => return ("missing", "file " + p_raw + " could not be read")
        }
      }
      ("ok", "")
    }
    _ =>
      (
        "missing",
        "evidence '" + ev + "' has no kind (commit:, unit:, path:, ledger:)",
      )
  }
}

///|
fn collector_problem_fs(
  spec : @core.MetricSpec,
  repo_root : String,
) -> String {
  match spec.collector {
    CollectorInvalid(msg) => msg
    CollectorNull(_) => ""
    CollectorArgv(argv) => {
      let exe_expanded = expand_home(argv[0])
      let exe_path = resolve_repo_path(argv[0], repo_root)
      if host_which(exe_expanded).length() == 0 && !host_is_executable(exe_path) {
        return "missing collector: " + argv[0] + " is not an executable"
      }
      for i = 1; i < argv.length(); i = i + 1 {
        let x = argv[i]
        if x.has_suffix(".py") || x.has_suffix(".sh") || x.has_suffix(".pl") {
          if !fs_is_file(resolve_repo_path(x, repo_root)) {
            return "missing collector: " + x + " does not exist"
          }
        }
      }
      ""
    }
  }
}

///|
/// Resolve the git repository toplevel for `start_dir` via `git rev-parse --show-toplevel`
/// (compatible with linked git worktrees and subdirectories; walks up if `start_dir` was deleted).
fn git_toplevel_opt(start_dir : String) -> String? {
  let mut probe = expand_home(start_dir)
  for _step = 0; _step < 16; _step = _step + 1 {
    if fs_is_dir(probe) {
      break
    }
    let parent = @core.path_dirname(probe)
    if parent == probe || parent.length() == 0 {
      return None
    }
    probe = parent
  }
  if !fs_is_dir(probe) {
    return None
  }
  let (rc, out, _) = run_git(probe, ["rev-parse", "--show-toplevel"])
  let top = @core.trim(out)
  if rc == 0 && top.length() > 0 {
    Some(host_realpath(top))
  } else {
    None
  }
}

///|
/// Compute a POSIX relative path from `git_root` to `abs_path`, even when `abs_path`
/// (or its parent directory) has been deleted from the working tree.
fn git_rel_path(abs_path : String, git_root : String) -> String? {
  let base = host_realpath(git_root)
  let mut cur = @core.path_normalize(expand_home(abs_path))
  let tail : Array[String] = []
  for _step = 0; _step < 32; _step = _step + 1 {
    if fs_exists(cur) {
      cur = host_realpath(cur)
      break
    }
    let parent = @core.path_dirname(cur)
    let name = @core.path_basename(cur)
    if parent == cur || name.length() == 0 {
      break
    }
    tail.push(name)
    cur = parent
  }
  let mut resolved = cur
  for i = tail.length() - 1; i >= 0; i = i - 1 {
    resolved = @core.path_join(resolved, tail[i])
  }
  @core.path_rel_to(resolved, base)
}

///|
/// Append-only git baseline configuration for `wiki lint` and `wiki sim lint`.
struct BaselineConfig {
  baseline_ref : String?
  require_baseline : Bool
}

///|
fn default_baseline_config() -> BaselineConfig {
  { baseline_ref: None, require_baseline: false }
}

///|
enum BaselineResolution {
  Resolved(String, String) // (git_root, base_sha)
  LocalSkip(String?) // optional warning in local non-strict mode
  Failed(String) // hard failure (strict mode or invalid/non-ancestor baseline)
}

///|
enum GitTreeFile {
  BlobContent(String)
  AbsentInTree
  InvalidEntryType(String)
  GitReadError(String)
}

///|
fn is_valid_git_sha(raw : String) -> Bool {
  let s = @core.trim(raw)
  let n = s.length()
  if n != 40 && n != 64 {
    return false
  }
  for i = 0; i < n; i = i + 1 {
    if @core.hex_val(s.code_unit_at(i).to_int()) < 0 {
      return false
    }
  }
  true
}

///|
fn is_all_zeros_sha(raw : String) -> Bool {
  let s = @core.trim(raw)
  let n = s.length()
  if n != 40 && n != 64 {
    return false
  }
  for i = 0; i < n; i = i + 1 {
    if s.code_unit_at(i).to_int() != 48 {
      return false
    }
  }
  true
}

///|
fn validate_baseline_ref_syntax(raw : String) -> Result[String, String] {
  let s = @core.trim(raw)
  if s.length() == 0 {
    return Err("baseline ref must not be empty")
  }
  if s.has_prefix("-") {
    return Err("malformed baseline ref '" + s + "': flag-like ref rejected")
  }
  if @core.index_of(s, ":", 0) >= 0 || @core.index_of(s, "..", 0) >= 0 {
    return Err("malformed baseline ref '" + s + "': disallowed ':' or '..'")
  }
  for i = 0; i < s.length(); i = i + 1 {
    let c = s.code_unit_at(i).to_int()
    if c <= 32 || c == 127 {
      return Err(
        "malformed baseline ref '" +
        s +
        "': whitespace or control characters are not allowed",
      )
    }
  }
  Ok(s)
}

///|
/// Parse `--baseline-ref <REF>` (or `--baseline-ref=<REF>`) and `--require-baseline`
/// along with `SELUNE_WIKI_BASELINE_REF` / `SELUNE_APPEND_ONLY_BASE_REF` and
/// `SELUNE_WIKI_REQUIRE_BASELINE` environment variables.
fn parse_baseline_flags_and_env(
  args : Array[String],
  cmd_name : String,
) -> Result[(BaselineConfig, Array[String]), String] {
  let rest : Array[String] = []
  let mut cli_ref : String? = None
  let mut cli_require = false
  let mut i = 0
  while i < args.length() {
    let a = args[i]
    if a == "--require-baseline" {
      cli_require = true
      i = i + 1
    } else if a == "--baseline-ref" {
      if i + 1 >= args.length() {
        return Err(cmd_name + ": missing value for --baseline-ref")
      }
      let raw_val = args[i + 1]
      let valid_val = match validate_baseline_ref_syntax(raw_val) {
        Ok(v) => v
        Err(msg) => return Err(cmd_name + ": " + msg)
      }
      match cli_ref {
        Some(prev) =>
          if prev != valid_val {
            return Err(
              cmd_name +
              ": conflicting --baseline-ref values '" +
              prev +
              "' vs '" +
              valid_val +
              "'",
            )
          }
        None => cli_ref = Some(valid_val)
      }
      i = i + 2
    } else if a.has_prefix("--baseline-ref=") {
      let raw_val = @core.slice(a, 15, a.length())
      let valid_val = match validate_baseline_ref_syntax(raw_val) {
        Ok(v) => v
        Err(msg) => return Err(cmd_name + ": " + msg)
      }
      match cli_ref {
        Some(prev) =>
          if prev != valid_val {
            return Err(
              cmd_name +
              ": conflicting --baseline-ref values '" +
              prev +
              "' vs '" +
              valid_val +
              "'",
            )
          }
        None => cli_ref = Some(valid_val)
      }
      i = i + 1
    } else {
      rest.push(a)
      i = i + 1
    }
  }
  let env_require = match @env.get_env_var("SELUNE_WIKI_REQUIRE_BASELINE") {
    None => false
    Some(v) =>
      match @core.to_lower_ascii(@core.trim(v)) {
        "" | "0" | "false" | "no" => false
        "1" | "true" | "yes" => true
        _ =>
          return Err(
            cmd_name +
            ": invalid SELUNE_WIKI_REQUIRE_BASELINE value '" +
            v +
            "' (expected 0 or 1)",
          )
      }
  }
  let require_baseline = cli_require || env_require
  let final_ref : String? = match cli_ref {
    Some(r) => Some(r)
    None => {
      let env1 = @env.get_env_var("SELUNE_WIKI_BASELINE_REF")
      let env2 = @env.get_env_var("SELUNE_APPEND_ONLY_BASE_REF")
      match (env1, env2) {
        (Some(a), Some(b)) => {
          let ta = @core.trim(a)
          let tb = @core.trim(b)
          if ta.length() > 0 && tb.length() > 0 && ta != tb {
            return Err(
              cmd_name +
              ": conflicting baseline env vars SELUNE_WIKI_BASELINE_REF ('" +
              ta +
              "') and SELUNE_APPEND_ONLY_BASE_REF ('" +
              tb +
              "')",
            )
          }
          let chosen = if ta.length() > 0 { ta } else { tb }
          if chosen.length() == 0 {
            if require_baseline { Some("") } else { None }
          } else {
            match validate_baseline_ref_syntax(chosen) {
              Ok(v) => Some(v)
              Err(msg) => return Err(cmd_name + ": " + msg)
            }
          }
        }
        (Some(a), None) => {
          let ta = @core.trim(a)
          if ta.length() == 0 {
            if require_baseline { Some("") } else { None }
          } else {
            match validate_baseline_ref_syntax(ta) {
              Ok(v) => Some(v)
              Err(msg) => return Err(cmd_name + ": " + msg)
            }
          }
        }
        (None, Some(b)) => {
          let tb = @core.trim(b)
          if tb.length() == 0 {
            if require_baseline { Some("") } else { None }
          } else {
            match validate_baseline_ref_syntax(tb) {
              Ok(v) => Some(v)
              Err(msg) => return Err(cmd_name + ": " + msg)
            }
          }
        }
        (None, None) => None
      }
    }
  }
  Ok(({ baseline_ref: final_ref, require_baseline }, rest))
}

///|
/// Resolve and validate the trusted append-only git baseline commit once.
/// Strict mode (`require_baseline = true`) fails closed on missing/empty/all-zero refs,
/// unresolvable or shallow-missing commits, non-ancestor commits, vacuous `HEAD` baselines,
/// or git errors.
fn resolve_git_baseline(
  wiki_root : String,
  cfg : BaselineConfig,
) -> BaselineResolution {
  let (eff_ref, explicit) = match cfg.baseline_ref {
    None =>
      if cfg.require_baseline {
        return Failed(
          "append-only baseline required (--require-baseline / SELUNE_WIKI_REQUIRE_BASELINE=1), but neither --baseline-ref nor SELUNE_WIKI_BASELINE_REF was provided",
        )
      } else {
        ("HEAD", false)
      }
    Some(raw) => {
      let s = @core.trim(raw)
      if s.length() == 0 {
        return Failed("append-only baseline ref is empty")
      }
      if is_all_zeros_sha(s) {
        if cfg.require_baseline {
          return Failed(
            "append-only baseline ref '" +
            s +
            "' is the all-zeros sentinel (missing/initial push base); refusing fail-open",
          )
        } else {
          return LocalSkip(
            Some(
              "baseline ref '" +
              s +
              "' is the all-zeros sentinel; skipping append-only check in non-strict mode",
            ),
          )
        }
      }
      match validate_baseline_ref_syntax(s) {
        Ok(valid) => (valid, true)
        Err(msg) => return Failed(msg)
      }
    }
  }
  let git_root = match git_toplevel_opt(wiki_root) {
    Some(r) => r
    None =>
      if cfg.require_baseline {
        return Failed(
          "append-only baseline required, but no git repository was found for '" +
          wiki_root +
          "'",
        )
      } else if explicit {
        return LocalSkip(
          Some(
            "no git repository found for '" +
            wiki_root +
            "'; skipping baseline '" +
            eff_ref +
            "' in non-strict mode",
          ),
        )
      } else {
        return LocalSkip(None)
      }
  }
  let (brc, bout, berr) = run_git(git_root, [
    "rev-parse",
    "--verify",
    "--end-of-options",
    eff_ref + "^{commit}",
  ])
  let base_sha = @core.to_lower_ascii(@core.trim(bout))
  if brc != 0 || !is_valid_git_sha(base_sha) {
    let reason = @core.one_line(berr)
    if cfg.require_baseline {
      return Failed(
        "cannot resolve trusted baseline commit '" +
        eff_ref +
        "' (missing object, shallow clone, or invalid ref)" +
        (if reason.length() > 0 { ": " + reason } else { "" }),
      )
    } else if explicit {
      return LocalSkip(
        Some(
          "cannot resolve baseline ref '" +
          eff_ref +
          "'; skipping append-only check in non-strict mode",
        ),
      )
    } else {
      return LocalSkip(None)
    }
  }
  let (hrc, hout, herr) = run_git(git_root, [
    "rev-parse",
    "--verify",
    "--end-of-options",
    "HEAD^{commit}",
  ])
  let head_sha = @core.to_lower_ascii(@core.trim(hout))
  if hrc != 0 || !is_valid_git_sha(head_sha) {
    let reason = @core.one_line(herr)
    if cfg.require_baseline {
      return Failed(
        "cannot resolve HEAD commit in '" +
        git_root +
        "'" +
        (if reason.length() > 0 { ": " + reason } else { "" }),
      )
    } else {
      return LocalSkip(
        Some("cannot resolve HEAD commit; skipping append-only check"),
      )
    }
  }
  let (arc, _, _) = run_git(git_root, [
    "merge-base", "--is-ancestor", base_sha, head_sha,
  ])
  if arc != 0 {
    return Failed(
      "baseline commit " +
      base_sha +
      " ('" +
      eff_ref +
      "') is not an ancestor of HEAD " +
      head_sha +
      " (non-ancestor branch, force-push, or incomplete history)",
    )
  }
  if cfg.require_baseline && base_sha == head_sha {
    return Failed(
      "vacuous append-only baseline: resolved ref '" +
      eff_ref +
      "' (" +
      base_sha +
      ") equals HEAD (" +
      head_sha +
      "); supply a strictly earlier trusted ancestor commit",
    )
  }
  Resolved(git_root, base_sha)
}

///|
/// Parse a single `git ls-tree` output line (`<mode> <type> <oid>\t<path>`).
fn parse_ls_tree_line(line : String) -> (String, String, String, String)? {
  let (left, has_tab, path) = @core.partition(line, "\t")
  if !has_tab || path.length() == 0 {
    return None
  }
  let toks = @core.split_whitespace(left)
  if toks.length() != 3 {
    return None
  }
  Some((toks[0], toks[1], toks[2], path))
}

///|
/// Enumerate all git tree entries under `rel_dir` at verified commit `base_sha`.
fn git_list_tree_entries(
  git_root : String,
  base_sha : String,
  rel_dir : String,
) -> Result[Array[(String, String, String, String)], String] {
  let (rc, out, err) = run_git(git_root, [
    "-c", "core.quotePath=false", "ls-tree", "-r", base_sha, "--", rel_dir,
  ])
  if rc != 0 {
    return Err(
      "git ls-tree failed for '" +
      rel_dir +
      "' at " +
      base_sha +
      ": " +
      @core.one_line(err),
    )
  }
  let entries : Array[(String, String, String, String)] = []
  for raw in @core.split_lines(out) {
    if raw.length() == 0 {
      continue
    }
    match parse_ls_tree_line(raw) {
      Some(item) => entries.push(item)
      None =>
        return Err(
          "unparseable git ls-tree line for '" +
          rel_dir +
          "' at " +
          base_sha +
          ": " +
          raw,
        )
    }
  }
  Ok(entries)
}

///|
/// Read a verified regular-file blob from `base_sha` at `rel_path` with three distinct outcomes:
/// present (`BlobContent`), verified absent (`AbsentInTree`), invalid entry type, or git error.
fn git_read_blob_checked(
  git_root : String,
  base_sha : String,
  rel_path : String,
) -> GitTreeFile {
  let (rc, out, err) = run_git(git_root, [
    "-c", "core.quotePath=false", "ls-tree", base_sha, "--", rel_path,
  ])
  if rc != 0 {
    return GitReadError(
      "git ls-tree failed for '" +
      rel_path +
      "' at " +
      base_sha +
      ": " +
      @core.one_line(err),
    )
  }
  let trimmed = @core.trim(out)
  if trimmed.length() == 0 {
    return AbsentInTree
  }
  let lines = @core.split_lines(out)
  let mut first = ""
  for ln in lines {
    if ln.length() > 0 {
      first = ln
      break
    }
  }
  match parse_ls_tree_line(first) {
    None =>
      GitReadError(
        "unparseable git ls-tree output for '" +
        rel_path +
        "' at " +
        base_sha,
      )
    Some((mode, typ, oid, _path)) => {
      if typ != "blob" || (mode != "100644" && mode != "100755") {
        return InvalidEntryType(
          "baseline path '" +
          rel_path +
          "' at " +
          base_sha +
          " has non-regular mode/type '" +
          mode +
          " " +
          typ +
          "'",
        )
      }
      let (crc, content, cerr) = run_git(git_root, ["cat-file", "blob", oid])
      if crc != 0 {
        return GitReadError(
          "git cat-file blob failed for '" +
          rel_path +
          "' (" +
          oid +
          "): " +
          @core.one_line(cerr),
        )
      }
      BlobContent(content)
    }
  }
}
