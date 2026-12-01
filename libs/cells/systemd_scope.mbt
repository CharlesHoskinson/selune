// Safe `systemd-run --user --scope` `.sh` Script Materialization & Static `rm` Literal-Path Safety
//
// Prevents two real operational hazards surfaced during dogfooding:
// 1. Passing inline `${var}` or `%u`/`%h`/`%t` specifiers directly to `systemd-run --user --scope`
//    gets mangled by systemd specifier expansion (and `bash -s <<'EOF'` hangs on EOF propagation).
//    Materializing a self-contained `.sh` script invoked via
//    `systemd-run --user --scope -p MemoryMax=... -p MemorySwapMax=... -- bash /path/to/script.sh`
//    eliminates specifier expansion and quoting hazards completely.
// 2. Unchecked `rm -rf $VAR` or `rm -rf /` / `$HOME` stops unattended lanes or risks catastrophic loss.
//    `validate_rm_command` statically enforces literal absolute paths or guarded `"${VAR:?}"` on every `rm`.

///|
pub const MIN_SCOPE_MEMORY_MB : Int = 64

///|
pub const MAX_SCOPE_MEMORY_MB : Int = 131_072

///|
pub const MAX_SCOPE_SWAP_MB : Int = 16_384

///|
pub const DEFAULT_SCOPE_MEMORY_MB : Int = 12_288

///|
pub const DEFAULT_SCOPE_SWAP_MB : Int = 2_048

///|
/// Resource limits for a `systemd-run --user --scope` invocation.
#derive(Eq, Debug)
pub(all) struct SystemdScopeLimits {
  memory_max_mb : Int
  memory_swap_max_mb : Int
  tasks_max : Int?
  cpu_quota_pct : Int?
}

///|
pub fn SystemdScopeLimits::default() -> SystemdScopeLimits {
  {
    memory_max_mb: DEFAULT_SCOPE_MEMORY_MB,
    memory_swap_max_mb: DEFAULT_SCOPE_SWAP_MB,
    tasks_max: None,
    cpu_quota_pct: None,
  }
}

///|
pub fn SystemdScopeLimits::git_job() -> SystemdScopeLimits {
  {
    memory_max_mb: 8_192,
    memory_swap_max_mb: DEFAULT_SCOPE_SWAP_MB,
    tasks_max: Some(512),
    cpu_quota_pct: None,
  }
}

///|
pub fn SystemdScopeLimits::validate(
  self : SystemdScopeLimits,
) -> Result[SystemdScopeLimits, CellError] {
  if self.memory_max_mb < MIN_SCOPE_MEMORY_MB ||
    self.memory_max_mb > MAX_SCOPE_MEMORY_MB {
    return Err(
      UnsafeSystemdArg(
        reason="MemoryMax must be between " +
          MIN_SCOPE_MEMORY_MB.to_string() +
          "M and " +
          MAX_SCOPE_MEMORY_MB.to_string() +
          "M",
      ),
    )
  }
  if self.memory_swap_max_mb < 0 || self.memory_swap_max_mb > MAX_SCOPE_SWAP_MB {
    return Err(
      UnsafeSystemdArg(
        reason="MemorySwapMax must be between 0 and " +
          MAX_SCOPE_SWAP_MB.to_string() +
          "M",
      ),
    )
  }
  match self.tasks_max {
    Some(t) =>
      match validate_tasks_max(t) {
        Err(e) => return Err(e)
        Ok(_) => ()
      }
    None => ()
  }
  match self.cpu_quota_pct {
    Some(c) =>
      if c < 1 || c > 10_000 {
        return Err(
          UnsafeSystemdArg(reason="CPUQuota must be between 1% and 10000%"),
        )
      }
    None => ()
  }
  Ok(self)
}

///|
fn format_systemd_mem_mb(mb : Int) -> String {
  if mb == 0 {
    "0"
  } else if mb % 1024 == 0 {
    (mb / 1024).to_string() + "G"
  } else {
    mb.to_string() + "M"
  }
}

///|
/// Declarative specification for materializing a safe, self-contained `.sh` script
/// executed inside `systemd-run --user --scope`.
#derive(Eq, Debug)
pub(all) struct SystemdScopeScriptSpec {
  script_path : String
  unit_name : String?
  limits : SystemdScopeLimits
  working_dir : String?
  source_agent_env : Bool
  agent_env_path : String?
  env_vars : Array[(String, String)]
  body_lines : Array[String]
  cleanup_literal_paths : Array[String]
}

///|
pub fn SystemdScopeScriptSpec::new(
  script_path : String,
  body_lines : Array[String],
  limits? : SystemdScopeLimits = SystemdScopeLimits::default(),
  unit_name? : String? = None,
  working_dir? : String? = None,
  source_agent_env? : Bool = true,
  agent_env_path? : String? = None,
  env_vars? : Array[(String, String)] = [],
  cleanup_literal_paths? : Array[String] = [],
) -> SystemdScopeScriptSpec {
  {
    script_path,
    unit_name,
    limits,
    working_dir,
    source_agent_env,
    agent_env_path,
    env_vars,
    body_lines,
    cleanup_literal_paths,
  }
}

///|
/// Materialized `.sh` script body and validated `systemd-run --user --scope` argv/command line.
#derive(Eq, Debug)
pub(all) struct MaterializedScopeScript {
  script_path : String
  script_body : String
  argv : Array[String]
  command_line : String
}

///|
fn slice_str(s : String, start : Int, end_idx : Int) -> String {
  let buf = StringBuilder()
  let mut i = if start < 0 { 0 } else { start }
  let stop = if end_idx > s.length() { s.length() } else { end_idx }
  while i < stop {
    buf.write_char(s[i].to_int().unsafe_to_char())
    i = i + 1
  }
  buf.to_string()
}

///|
fn trim_ascii_ws(s : String) -> String {
  let mut start = 0
  while start < s.length() {
    let ch = s[start].to_int()
    if ch == 32 || ch == 9 || ch == 10 || ch == 13 {
      start = start + 1
    } else {
      break
    }
  }
  let mut stop = s.length()
  while stop > start {
    let ch = s[stop - 1].to_int()
    if ch == 32 || ch == 9 || ch == 10 || ch == 13 {
      stop = stop - 1
    } else {
      break
    }
  }
  slice_str(s, start, stop)
}

///|
fn has_suffix(s : String, suffix : String) -> Bool {
  if suffix.length() > s.length() {
    return false
  }
  let off = s.length() - suffix.length()
  let mut i = 0
  while i < suffix.length() {
    if s[off + i] != suffix[i] {
      return false
    }
    i = i + 1
  }
  true
}

///|
fn index_of_substring(s : String, sub : String, from : Int) -> Int {
  if sub.length() == 0 {
    return if from < 0 { 0 } else if from > s.length() { s.length() } else { from }
  }
  if sub.length() > s.length() {
    return -1
  }
  let mut i = if from < 0 { 0 } else { from }
  let limit = s.length() - sub.length()
  while i <= limit {
    let mut j = 0
    let mut ok = true
    while j < sub.length() {
      if s[i + j] != sub[j] {
        ok = false
        break
      }
      j = j + 1
    }
    if ok {
      return i
    }
    i = i + 1
  }
  -1
}

///|
fn is_ascii_alpha(ch : Int) -> Bool {
  (ch >= 65 && ch <= 90) || (ch >= 97 && ch <= 122)
}

///|
fn is_ascii_digit(ch : Int) -> Bool {
  ch >= 48 && ch <= 57
}

///|
fn is_posix_ident(name : String) -> Bool {
  if name.length() == 0 {
    return false
  }
  let c0 = name[0].to_int()
  if !is_ascii_alpha(c0) && c0 != 95 {
    return false
  }
  let mut i = 1
  while i < name.length() {
    let ch = name[i].to_int()
    if !is_ascii_alpha(ch) && !is_ascii_digit(ch) && ch != 95 {
      return false
    }
    i = i + 1
  }
  true
}

///|
fn contains_ctrl_or_nul(s : String) -> Bool {
  let mut i = 0
  while i < s.length() {
    let ch = s[i].to_int()
    if ch == 0 || ch == 10 || ch == 13 {
      return true
    }
    i = i + 1
  }
  false
}

///|
fn posix_single_quote(s : String) -> String {
  let buf = StringBuilder()
  buf.write_char('\'')
  let mut i = 0
  while i < s.length() {
    let ch = s[i].to_int()
    if ch == 39 {
      buf.write_string("'\\''")
    } else {
      buf.write_char(ch.unsafe_to_char())
    }
    i = i + 1
  }
  buf.write_char('\'')
  buf.to_string()
}

///|
fn has_dotdot_segment(path : String) -> Bool {
  if path == ".." {
    return true
  }
  let mut start = 0
  while start <= path.length() {
    let mut end_idx = start
    while end_idx < path.length() && path[end_idx].to_int() != 47 {
      end_idx = end_idx + 1
    }
    if end_idx - start == 2 &&
      path[start].to_int() == 46 &&
      path[start + 1].to_int() == 46 {
      return true
    }
    start = end_idx + 1
  }
  false
}

///|
fn normalize_abs_path_segments(path : String) -> Array[String] {
  let segs : Array[String] = []
  let mut start = 0
  while start < path.length() {
    while start < path.length() && path[start].to_int() == 47 {
      start = start + 1
    }
    let mut end_idx = start
    while end_idx < path.length() && path[end_idx].to_int() != 47 {
      end_idx = end_idx + 1
    }
    if end_idx > start {
      segs.push(slice_str(path, start, end_idx))
    }
    start = end_idx
  }
  segs
}

///|
fn is_protected_delete_target(path : String) -> Bool {
  let segs = normalize_abs_path_segments(path)
  // Root `/` or any top-level directory (`/home`, `/tmp`, `/etc`, `/mnt`, `/usr`, `/var`, ...).
  if segs.length() <= 1 {
    return true
  }
  if segs.length() == 2 {
    let s0 = segs[0]
    let s1 = segs[1]
    if s0 == "home" || s0 == "Users" {
      return true
    }
    if s0 == "mnt" && s1 == "ai-scratch" {
      return true
    }
    if s0 == "run" && s1 == "user" {
      return true
    }
    if s0 == "var" && (s1 == "tmp" || s1 == "log" || s1 == "lib" || s1 == "cache") {
      return true
    }
    if s0 == "usr" && (s1 == "bin" || s1 == "lib" || s1 == "local" || s1 == "share") {
      return true
    }
  }
  if segs.length() == 3 && segs[0] == "run" && segs[1] == "user" {
    return true
  }
  false
}

///|
fn validate_literal_abs_path_common(
  path : String,
  for_delete : Bool,
) -> Result[Unit, CellError] {
  if path.length() == 0 {
    return Err(UnsafeRmCommand(reason="path must be non-empty"))
  }
  if contains_ctrl_or_nul(path) {
    return Err(UnsafeRmCommand(reason="path contains control characters or NUL"))
  }
  if path[0].to_int() != 47 {
    return Err(
      UnsafeRmCommand(
        reason="rm target must be a literal absolute path starting with '/': " +
          path,
      ),
    )
  }
  if has_dotdot_segment(path) {
    return Err(
      UnsafeRmCommand(reason="path traversal '..' forbidden in rm target: " + path),
    )
  }
  let mut i = 0
  while i < path.length() {
    let ch = path[i].to_int()
    if ch == 36 || ch == 96 {
      return Err(
        UnsafeRmCommand(
          reason="unvalidated variable or command expansion in literal path: " +
            path,
        ),
      )
    }
    if ch == 42 || ch == 63 || ch == 91 || ch == 93 {
      return Err(
        UnsafeRmCommand(reason="glob metacharacter forbidden in rm target: " + path),
      )
    }
    i = i + 1
  }
  if for_delete && is_protected_delete_target(path) {
    return Err(
      UnsafeRmCommand(
        reason="refused rm on protected root, home, or mount path: " + path,
      ),
    )
  }
  Ok(())
}

///|
fn append_reason(prefix : String, detail : String) -> String {
  let sb = StringBuilder()
  sb.write_string(prefix)
  sb.write_string(detail)
  sb.to_string()
}

///|
fn is_forbidden_rm_var(var_name : String) -> Bool {
  var_name == "HOME" ||
  var_name == "ROOT" ||
  var_name == "USER" ||
  var_name == "PWD" ||
  var_name == "OLDPWD" ||
  var_name == "PATH" ||
  var_name == "SHELL" ||
  var_name == "XDG_RUNTIME_DIR"
}

///|
fn validate_rm_target(raw_token : String) -> Result[Unit, CellError] {
  if raw_token.length() == 0 {
    return Err(UnsafeRmCommand(reason="empty rm target"))
  }
  if contains_ctrl_or_nul(raw_token) {
    return Err(UnsafeRmCommand(reason="rm target contains newline or NUL"))
  }
  let first = raw_token[0].to_int()
  let last = raw_token[raw_token.length() - 1].to_int()

  // Case 1: Double-quoted token `"..."` — allows either `"${VAR:?}"` (with optional literal suffix)
  // or a double-quoted literal absolute path `"/abs/path"`.
  if first == 34 && last == 34 && raw_token.length() >= 2 {
    let inner = slice_str(raw_token, 1, raw_token.length() - 1)
    if contains_substring(inner, "\"") {
      return Err(
        UnsafeRmCommand(
          reason="ambiguous embedded double quote in rm target: " + raw_token,
        ),
      )
    }
    if contains_substring(inner, "`") || contains_substring(inner, "$(") {
      return Err(
        UnsafeRmCommand(
          reason="command substitution forbidden in rm target: " + raw_token,
        ),
      )
    }
    if has_prefix(inner, "${") {
      let close_idx = index_of_substring(inner, "}", 2)
      if close_idx < 0 {
        return Err(
          UnsafeRmCommand(
            reason="unclosed parameter expansion in rm target: " + raw_token,
          ),
        )
      }
      let expr = slice_str(inner, 2, close_idx)
      let suffix = slice_str(inner, close_idx + 1, inner.length())
      let cq_idx = index_of_substring(expr, ":?", 0)
      if cq_idx <= 0 {
        return Err(
          UnsafeRmCommand(
            reason=append_reason(
              "rm parameter expansion must use guarded \"${VAR:?}\" form: ",
              raw_token,
            ),
          ),
        )
      }
      let var_name = slice_str(expr, 0, cq_idx)
      let err_msg = slice_str(expr, cq_idx + 2, expr.length())
      if !is_posix_ident(var_name) {
        return Err(
          UnsafeRmCommand(
            reason=append_reason("invalid variable name in rm target: ", raw_token),
          ),
        )
      }
      if is_forbidden_rm_var(var_name) {
        return Err(
          UnsafeRmCommand(
            reason=append_reason(
              "forbidden root/home variable in rm target: ",
              var_name,
            ),
          ),
        )
      }
      if contains_substring(err_msg, "$") || contains_substring(err_msg, "`") {
        return Err(
          UnsafeRmCommand(
            reason=append_reason(
              "nested expansion forbidden inside ${VAR:?msg}: ",
              raw_token,
            ),
          ),
        )
      }
      if suffix.length() > 0 {
        if suffix[0].to_int() != 47 {
          return Err(
            UnsafeRmCommand(
              reason=append_reason(
                "suffix after \"${VAR:?}\" must start with '/': ",
                raw_token,
              ),
            ),
          )
        }
        if has_dotdot_segment(suffix) {
          return Err(
            UnsafeRmCommand(
              reason=append_reason(
                "path traversal '..' forbidden after \"${VAR:?}\": ",
                raw_token,
              ),
            ),
          )
        }
        let mut si = 0
        while si < suffix.length() {
          let ch = suffix[si].to_int()
          if ch == 36 ||
            ch == 96 ||
            ch == 42 ||
            ch == 63 ||
            ch == 91 ||
            ch == 93 {
            return Err(
              UnsafeRmCommand(
                reason=append_reason(
                  "unsafe metacharacter in rm target suffix: ",
                  raw_token,
                ),
              ),
            )
          }
          si = si + 1
        }
      }
      return Ok(())
    }
    if contains_substring(inner, "$") {
      return Err(
        UnsafeRmCommand(
          reason=append_reason(
            "bare $VAR expansion forbidden in rm target; use \"${VAR:?}\" or literal absolute path: ",
            raw_token,
          ),
        ),
      )
    }
    return validate_literal_abs_path_common(inner, true)
  }

  // Case 2: Single-quoted token `'...'` — must be a safe literal absolute path.
  if first == 39 && last == 39 && raw_token.length() >= 2 {
    let inner = slice_str(raw_token, 1, raw_token.length() - 1)
    if contains_substring(inner, "'") {
      return Err(
        UnsafeRmCommand(
          reason=append_reason(
            "ambiguous embedded single quote in rm target: ",
            raw_token,
          ),
        ),
      )
    }
    return validate_literal_abs_path_common(inner, true)
  }

  // Case 3: Unquoted token — reject any variable, quote, tilde, or command substitution;
  // accept only a safe literal absolute path.
  if contains_substring(raw_token, "${") {
    return Err(
      UnsafeRmCommand(
        reason=append_reason(
          "guarded ${VAR:?} rm target must be double-quoted as \"${VAR:?}\": ",
          raw_token,
        ),
      ),
    )
  }
  if contains_substring(raw_token, "$") ||
    contains_substring(raw_token, "`") ||
    contains_substring(raw_token, "~") ||
    contains_substring(raw_token, "\"") ||
    contains_substring(raw_token, "'") {
    return Err(
      UnsafeRmCommand(
        reason=append_reason(
          "bare variable, tilde, or malformed quote forbidden in rm target; use literal absolute path or \"${VAR:?}\": ",
          raw_token,
        ),
      ),
    )
  }
  validate_literal_abs_path_common(raw_token, true)
}

///|
fn split_shell_segments(cmd : String) -> Result[Array[Array[String]], CellError] {
  let segments : Array[Array[String]] = []
  let mut current_seg : Array[String] = []
  let mut tok = StringBuilder()
  let mut has_tok = false
  let mut in_single = false
  let mut in_double = false
  let mut i = 0
  let n = cmd.length()

  while i < n {
    let ch = cmd[i].to_int()
    if ch == 0 {
      return Err(UnsafeRmCommand(reason="NUL byte forbidden in command"))
    }
    if in_single {
      tok.write_char(ch.unsafe_to_char())
      if ch == 39 {
        in_single = false
      }
      i = i + 1
      continue
    }
    if in_double {
      if ch == 92 && i + 1 < n {
        tok.write_char(ch.unsafe_to_char())
        tok.write_char(cmd[i + 1].to_int().unsafe_to_char())
        i = i + 2
        continue
      }
      tok.write_char(ch.unsafe_to_char())
      if ch == 34 {
        in_double = false
      }
      i = i + 1
      continue
    }
    // Unquoted mode
    if ch == 39 {
      in_single = true
      has_tok = true
      tok.write_char('\'')
      i = i + 1
      continue
    }
    if ch == 34 {
      in_double = true
      has_tok = true
      tok.write_char('"')
      i = i + 1
      continue
    }
    if ch == 35 && !has_tok {
      // Shell comment `# ...` to end of line
      while i < n && cmd[i].to_int() != 10 {
        i = i + 1
      }
      continue
    }
    if ch == 32 || ch == 9 {
      if has_tok {
        current_seg.push(tok.to_string())
        tok = StringBuilder()
        has_tok = false
      }
      i = i + 1
      continue
    }
    if ch == 59 || ch == 10 || ch == 124 || ch == 38 {
      if has_tok {
        current_seg.push(tok.to_string())
        tok = StringBuilder()
        has_tok = false
      }
      if current_seg.length() > 0 {
        segments.push(current_seg)
        current_seg = []
      }
      // Consume `&&` or `||` as a single separator
      if (ch == 124 || ch == 38) && i + 1 < n && cmd[i + 1].to_int() == ch {
        i = i + 2
      } else {
        i = i + 1
      }
      continue
    }
    has_tok = true
    tok.write_char(ch.unsafe_to_char())
    i = i + 1
  }

  if in_single || in_double {
    return Err(UnsafeRmCommand(reason="unclosed quote in shell command"))
  }
  if has_tok {
    current_seg.push(tok.to_string())
  }
  if current_seg.length() > 0 {
    segments.push(current_seg)
  }
  Ok(segments)
}

///|
fn is_env_assignment_token(tok : String) -> Bool {
  let eq_idx = index_of_substring(tok, "=", 0)
  if eq_idx <= 0 {
    return false
  }
  is_posix_ident(slice_str(tok, 0, eq_idx))
}

///|
fn unquote_simple_cmd(tok : String) -> String {
  if tok.length() >= 2 &&
    ((tok[0].to_int() == 39 && tok[tok.length() - 1].to_int() == 39) ||
      (tok[0].to_int() == 34 && tok[tok.length() - 1].to_int() == 34)) {
    slice_str(tok, 1, tok.length() - 1)
  } else {
    tok
  }
}

///|
fn is_rm_executable_token(tok : String) -> Bool {
  let base = unquote_simple_cmd(tok)
  base == "rm" || has_suffix(base, "/rm")
}

///|
fn validate_rm_segment(seg : Array[String]) -> Result[Unit, CellError] {
  let mut idx = 0
  // Skip leading env assignments and wrapper commands (`sudo`, `command`, `env`, `nice`, `time`)
  while idx < seg.length() {
    let t = seg[idx]
    if is_env_assignment_token(t) {
      idx = idx + 1
      continue
    }
    let u = unquote_simple_cmd(t)
    if u == "command" || u == "env" || u == "time" || u == "builtin" {
      idx = idx + 1
      continue
    }
    if u == "sudo" {
      idx = idx + 1
      while idx < seg.length() && has_prefix(seg[idx], "-") {
        idx = idx + 1
      }
      continue
    }
    if u == "nice" {
      idx = idx + 1
      if idx < seg.length() && seg[idx] == "-n" && idx + 1 < seg.length() {
        idx = idx + 2
      }
      continue
    }
    break
  }
  if idx >= seg.length() || !is_rm_executable_token(seg[idx]) {
    return Ok(())
  }
  idx = idx + 1
  let mut after_dashdash = false
  let mut target_count = 0
  while idx < seg.length() {
    let arg = seg[idx]
    if !after_dashdash && arg == "--" {
      after_dashdash = true
      idx = idx + 1
      continue
    }
    if !after_dashdash && has_prefix(arg, "-") {
      if contains_substring(arg, "no-preserve-root") {
        return Err(
          UnsafeRmCommand(reason="--no-preserve-root is unconditionally forbidden"),
        )
      }
      idx = idx + 1
      continue
    }
    // Skip shell redirection tokens like `2>/dev/null` or `2>&1`
    if contains_substring(arg, ">") && !has_prefix(arg, "/") && !has_prefix(arg, "\"") && !has_prefix(arg, "'") {
      idx = idx + 1
      continue
    }
    match validate_rm_target(arg) {
      Err(e) => return Err(e)
      Ok(_) => ()
    }
    target_count = target_count + 1
    idx = idx + 1
  }
  if target_count == 0 {
    return Err(UnsafeRmCommand(reason="rm command has no target paths"))
  }
  Ok(())
}

///|
/// Static shell safety checker enforcing that EVERY `rm` invocation in `cmd` targets
/// ONLY a safe literal absolute path (never `/`, `$HOME`, `/home/<user>`, `/mnt/ai-scratch`,
/// top-level system roots, relative paths, or globs) OR a double-quoted guarded expansion
/// `"${VAR:?}"` (never bare `$VAR`, never unguarded `"${VAR}"`, never `"${HOME:?}"`).
pub fn validate_rm_command(cmd : String) -> Result[Unit, CellError] {
  let trimmed = trim_ascii_ws(cmd)
  if trimmed.length() == 0 {
    return Err(UnsafeRmCommand(reason="empty command"))
  }
  // Reject hidden `rm` invocations buried inside command substitutions `$(...)` or backticks.
  if (contains_substring(trimmed, "$(") || contains_substring(trimmed, "`")) &&
    (contains_substring(trimmed, "rm ") || contains_substring(trimmed, "/rm ")) {
    return Err(
      UnsafeRmCommand(
        reason="rm inside command substitution $(...) or backticks is forbidden",
      ),
    )
  }
  let segments = match split_shell_segments(trimmed) {
    Err(e) => return Err(e)
    Ok(s) => s
  }
  let mut i = 0
  while i < segments.length() {
    match validate_rm_segment(segments[i]) {
      Err(e) => return Err(e)
      Ok(_) => ()
    }
    i = i + 1
  }
  Ok(())
}

///|
fn is_cpu_quota_percent_at(s : String, pct_idx : Int) -> Bool {
  // Accept `CPUQuota=<digits>%` followed by end-of-string or whitespace.
  if pct_idx + 1 < s.length() {
    let next_ch = s[pct_idx + 1].to_int()
    if next_ch != 32 && next_ch != 9 {
      return false
    }
  }
  let mut j = pct_idx - 1
  let mut digits = 0
  while j >= 0 && is_ascii_digit(s[j].to_int()) {
    digits = digits + 1
    j = j - 1
  }
  if digits == 0 {
    return false
  }
  // Expect `CPUQuota=` immediately preceding the digits.
  let prefix = "CPUQuota="
  let start = j - prefix.length() + 1
  if start < 0 {
    return false
  }
  slice_str(s, start, j + 1) == prefix
}

///|
/// Validate a single direct argument passed to `systemd-run --user --scope`:
/// rejects NUL/newlines, inline `${...}` expansions, and systemd `%` specifier traps
/// (except explicit `CPUQuota=<digits>%` property strings).
pub fn validate_direct_systemd_run_arg(arg : String) -> Result[Unit, CellError] {
  if contains_ctrl_or_nul(arg) {
    return Err(
      UnsafeSystemdArg(
        reason="direct systemd-run argument contains newline or NUL; materialize a .sh script",
      ),
    )
  }
  if contains_substring(arg, "${") {
    return Err(
      UnsafeSystemdArg(
        reason=append_reason(
          "inline ${...} expression in direct systemd-run argument gets mangled by systemd/shell; materialize a .sh script: ",
          arg,
        ),
      ),
    )
  }
  let mut i = 0
  while i < arg.length() {
    if arg[i].to_int() == 37 {
      if !is_cpu_quota_percent_at(arg, i) {
        return Err(
          UnsafeSystemdArg(
            reason="systemd specifier '%' in direct systemd-run argument must be materialized into a .sh script: " +
              arg,
          ),
        )
      }
    }
    i = i + 1
  }
  Ok(())
}

///|
/// Validate a direct `systemd-run` command string (e.g. from shell wrappers or briefs).
/// Rejects raw inline `${...}`, systemd `%` specifier traps (`%u`, `%h`, `%t`, `%%`, ...),
/// heredocs (`<<`) that hang under `systemd-run --scope`, and unsafe `rm` invocations.
pub fn validate_direct_systemd_run_command(
  cmd : String,
) -> Result[Unit, CellError] {
  let trimmed = trim_ascii_ws(cmd)
  if trimmed.length() == 0 {
    return Err(UnsafeSystemdArg(reason="empty systemd-run command"))
  }
  if contains_ctrl_or_nul(trimmed) {
    return Err(
      UnsafeSystemdArg(
        reason="multiline or NUL-containing systemd-run command must be materialized into a .sh script",
      ),
    )
  }
  if contains_substring(trimmed, "${") {
    return Err(
      UnsafeSystemdArg(
        reason="inline ${...} expression inside direct systemd-run command is unsafe; materialize a .sh script",
      ),
    )
  }
  if contains_substring(trimmed, "<<") {
    return Err(
      UnsafeSystemdArg(
        reason="heredoc stdin ('<<') hangs under systemd-run --scope; materialize a .sh script",
      ),
    )
  }
  let mut i = 0
  while i < trimmed.length() {
    if trimmed[i].to_int() == 37 {
      if !is_cpu_quota_percent_at(trimmed, i) {
        return Err(
          UnsafeSystemdArg(
            reason="systemd specifier '%' inside direct systemd-run command is unsafe; materialize a .sh script",
          ),
        )
      }
    }
    i = i + 1
  }
  Ok(())
}

///|
/// Validate a complete `systemd-run` argv array against inline `${...}` and `%` specifier traps.
pub fn validate_direct_systemd_run_argv(
  argv : Array[String],
) -> Result[Unit, CellError] {
  if argv.length() == 0 {
    return Err(UnsafeSystemdArg(reason="empty systemd-run argv"))
  }
  let mut i = 0
  while i < argv.length() {
    match validate_direct_systemd_run_arg(argv[i]) {
      Err(e) => return Err(e)
      Ok(_) => ()
    }
    i = i + 1
  }
  Ok(())
}

///|
fn validate_scope_script_path(path : String) -> Result[Unit, CellError] {
  if path.length() == 0 {
    return Err(UnsafeSystemdArg(reason="script_path must be non-empty"))
  }
  if contains_ctrl_or_nul(path) {
    return Err(
      UnsafeSystemdArg(reason="script_path contains newline or NUL"),
    )
  }
  if path[0].to_int() != 47 {
    return Err(
      UnsafeSystemdArg(
        reason="script_path must be a literal absolute path starting with '/': " +
          path,
      ),
    )
  }
  if !has_suffix(path, ".sh") {
    return Err(
      UnsafeSystemdArg(reason="script_path must end with '.sh': " + path),
    )
  }
  if has_dotdot_segment(path) {
    return Err(
      UnsafeSystemdArg(reason="script_path must not contain '..': " + path),
    )
  }
  let mut i = 0
  while i < path.length() {
    let ch = path[i].to_int()
    if ch == 32 ||
      ch == 9 ||
      ch == 34 ||
      ch == 39 ||
      ch == 36 ||
      ch == 37 ||
      ch == 96 ||
      ch == 59 ||
      ch == 38 ||
      ch == 124 ||
      ch == 42 ||
      ch == 63 ||
      ch == 91 ||
      ch == 93 {
      return Err(
        UnsafeSystemdArg(
          reason="script_path contains unsafe shell or systemd metacharacter: " +
            path,
        ),
      )
    }
    i = i + 1
  }
  Ok(())
}

///|
fn validate_scope_unit_name(unit : String) -> Result[Unit, CellError] {
  if unit.length() == 0 {
    return Err(UnsafeSystemdArg(reason="unit_name must be non-empty"))
  }
  let mut i = 0
  while i < unit.length() {
    let ch = unit[i].to_int()
    let ok = is_ascii_alpha(ch) ||
      is_ascii_digit(ch) ||
      ch == 45 ||
      ch == 95 ||
      ch == 46 ||
      ch == 58 ||
      ch == 64
    if !ok {
      return Err(
        UnsafeSystemdArg(
          reason="unit_name contains invalid character (must be [A-Za-z0-9._:@-]): " +
            unit,
        ),
      )
    }
    i = i + 1
  }
  Ok(())
}

///|
fn validate_safe_abs_dir_path(
  path : String,
  label : String,
) -> Result[Unit, CellError] {
  if path.length() == 0 || path[0].to_int() != 47 {
    return Err(
      UnsafeSystemdArg(reason=label + " must be a literal absolute path: " + path),
    )
  }
  if contains_ctrl_or_nul(path) || has_dotdot_segment(path) {
    return Err(
      UnsafeSystemdArg(
        reason=label + " contains control character or '..': " + path,
      ),
    )
  }
  if contains_substring(path, "$") ||
    contains_substring(path, "`") ||
    contains_substring(path, "%") {
    return Err(
      UnsafeSystemdArg(
        reason=label + " contains expansion/specifier metacharacter: " + path,
      ),
    )
  }
  Ok(())
}

///|
/// Materialize a self-contained, `set -euo pipefail` `.sh` script and its clean
/// `systemd-run --user --scope -p MemoryMax=... -p MemorySwapMax=... -- bash /path/to/script.sh`
/// invocation argv.
///
/// Enforces:
/// - Validated scope memory/swap/tasks/CPU limits
/// - Literal absolute `.sh` script path free of shell/systemd metacharacters
/// - Optional `agent-env.sh` sourcing inside the script (never on `systemd-run` CLI)
/// - Validated literal-path `EXIT` cleanup trap (`rm -rf -- '<path>'`)
/// - Static `validate_rm_command` verification on EVERY line of `body_lines`
/// - Final `validate_direct_systemd_run_argv` proof on emitted argv
pub fn materialize_systemd_scope_script(
  spec : SystemdScopeScriptSpec,
) -> Result[MaterializedScopeScript, CellError] {
  let limits = match spec.limits.validate() {
    Err(e) => return Err(e)
    Ok(l) => l
  }
  match validate_scope_script_path(spec.script_path) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match spec.unit_name {
    Some(u) =>
      match validate_scope_unit_name(u) {
        Err(e) => return Err(e)
        Ok(_) => ()
      }
    None => ()
  }
  match spec.working_dir {
    Some(wd) =>
      match validate_safe_abs_dir_path(wd, "working_dir") {
        Err(e) => return Err(e)
        Ok(_) => ()
      }
    None => ()
  }
  if spec.source_agent_env {
    match spec.agent_env_path {
      Some(p) =>
        match validate_safe_abs_dir_path(p, "agent_env_path") {
          Err(e) => return Err(e)
          Ok(_) => ()
        }
      None => ()
    }
  }
  let mut ei = 0
  while ei < spec.env_vars.length() {
    let (k, v) = spec.env_vars[ei]
    if !is_posix_ident(k) {
      return Err(
        UnsafeSystemdArg(reason="invalid environment variable name: " + k),
      )
    }
    if contains_ctrl_or_nul(v) {
      return Err(
        UnsafeSystemdArg(
          reason="environment variable value contains newline or NUL: " + k,
        ),
      )
    }
    ei = ei + 1
  }
  let mut ci = 0
  while ci < spec.cleanup_literal_paths.length() {
    let p = spec.cleanup_literal_paths[ci]
    match validate_literal_abs_path_common(p, true) {
      Err(e) => return Err(e)
      Ok(_) => ()
    }
    match validate_rm_command("rm -rf -- " + posix_single_quote(p)) {
      Err(e) => return Err(e)
      Ok(_) => ()
    }
    ci = ci + 1
  }
  let mut non_empty_lines = 0
  let mut bi = 0
  while bi < spec.body_lines.length() {
    let line = spec.body_lines[bi]
    if contains_ctrl_or_nul(line) {
      return Err(
        UnsafeSystemdArg(
          reason="body_lines entries must be single lines without embedded newlines or NUL",
        ),
      )
    }
    let trimmed = trim_ascii_ws(line)
    if trimmed.length() > 0 && !has_prefix(trimmed, "#") {
      match validate_rm_command(trimmed) {
        Err(e) => return Err(e)
        Ok(_) => ()
      }
      non_empty_lines = non_empty_lines + 1
    }
    bi = bi + 1
  }
  if non_empty_lines == 0 {
    return Err(
      UnsafeSystemdArg(
        reason="body_lines must contain at least one executable command",
      ),
    )
  }

  let body = StringBuilder()
  body.write_string("#!/usr/bin/env bash\n")
  body.write_string("set -euo pipefail\n")
  if spec.source_agent_env {
    match spec.agent_env_path {
      Some(p) => {
        let qp = posix_single_quote(p)
        body.write_string("if [ -f " + qp + " ]; then\n")
        body.write_string("  . " + qp + "\n")
        body.write_string("fi\n")
      }
      None => {
        body.write_string(
          "if [ -f \"${HOME:?}/.config/ai-scratch/agent-env.sh\" ]; then\n",
        )
        body.write_string(
          "  . \"${HOME:?}/.config/ai-scratch/agent-env.sh\"\n",
        )
        body.write_string("fi\n")
      }
    }
  }
  if spec.cleanup_literal_paths.length() > 0 {
    body.write_string("_selune_cleanup() {\n")
    let mut k = 0
    while k < spec.cleanup_literal_paths.length() {
      body.write_string(
        "  rm -rf -- " + posix_single_quote(spec.cleanup_literal_paths[k]) + "\n",
      )
      k = k + 1
    }
    body.write_string("}\n")
    body.write_string("trap _selune_cleanup EXIT\n")
  }
  let mut ek = 0
  while ek < spec.env_vars.length() {
    let (k, v) = spec.env_vars[ek]
    body.write_string("export " + k + "=" + posix_single_quote(v) + "\n")
    ek = ek + 1
  }
  match spec.working_dir {
    Some(wd) => body.write_string("cd " + posix_single_quote(wd) + "\n")
    None => ()
  }
  let mut bk = 0
  while bk < spec.body_lines.length() {
    body.write_string(spec.body_lines[bk])
    body.write_string("\n")
    bk = bk + 1
  }

  let argv : Array[String] = ["systemd-run", "--user", "--scope"]
  match spec.unit_name {
    Some(u) => argv.push("--unit=" + u)
    None => ()
  }
  argv.push("-p")
  argv.push("MemoryMax=" + format_systemd_mem_mb(limits.memory_max_mb))
  argv.push("-p")
  argv.push("MemorySwapMax=" + format_systemd_mem_mb(limits.memory_swap_max_mb))
  match limits.tasks_max {
    Some(t) => {
      argv.push("-p")
      argv.push("TasksMax=" + t.to_string())
    }
    None => ()
  }
  match limits.cpu_quota_pct {
    Some(c) => {
      argv.push("-p")
      argv.push("CPUQuota=" + c.to_string() + "%")
    }
    None => ()
  }
  argv.push("--")
  argv.push("bash")
  argv.push(spec.script_path)

  match validate_direct_systemd_run_argv(argv) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }

  let cmd_line = StringBuilder()
  let mut ai = 0
  while ai < argv.length() {
    if ai > 0 {
      cmd_line.write_char(' ')
    }
    cmd_line.write_string(argv[ai])
    ai = ai + 1
  }
  Ok({
    script_path: spec.script_path,
    script_body: body.to_string(),
    argv,
    command_line: cmd_line.to_string(),
  })
}
