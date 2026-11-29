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
