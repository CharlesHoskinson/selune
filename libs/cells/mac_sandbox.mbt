// Agent Worktree Cells — macOS (Darwin) Seatbelt Sandbox Backend
// OS-switch backend for `HostOS::Darwin`: builds exact argv arrays for
// `/usr/bin/sandbox-exec -p <SBPL profile>` + `/usr/bin/env -i` (cleared env,
// mirroring bwrap `--clearenv`/`--setenv`) + optional `/bin/sh` ulimit wrapper
// (mirroring `/usr/bin/prlimit` on Linux).
//
// Hermetic parity with the Linux bwrap backend (validated empirically on macOS):
//   - `(deny default)` base + `(deny network*)`: no network, no mach-lookup.
//   - Global `(allow file-read*)` is REQUIRED for dyld (the shared cache read in
//     CacheFinder is not covered by `subpath` filters; restricting reads by subpath
//     aborts every exec). Read isolation is instead enforced by explicit DENY rules
//     for user data volumes (`/Users`, `/home`, `/Volumes`, `/private/var`,
//     `/private/tmp`) emitted BEFORE per-path re-allows, so only system trees, the
//     hub, and the cell itself stay readable.
//   - Writes: `(deny default)` with explicit `allow` for the cell and the cell's
//     own `hub.git/worktrees/<cell_id>` only (rootfs read-only parity).
//   - Held-out tests: `(deny file-read* / file-write* subpath <cell>/held_out_tests)`
//     emitted AFTER the cell allow (Seatbelt: last matching rule wins) — hides them
//     from agent processes the same way the bwrap tmpfs overlay does.
//   - Sibling worktrees: `(deny file-read* subpath <hub>/worktrees)` after the hub
//     allow, then re-allow only the cell's own worktree.
//   - process-exec restricted to system prefixes, MOON_HOME/bin, and the cell
//     (built artifacts); `process-fork` allowed.
//
// Documented macOS deviations (no kernel equivalents):
//   - No cgroup v2: MemoryMax/MemorySwapMax/TasksMax/CPUQuota are NOT enforced.
//     RLIMIT_NOFILE / RLIMIT_FSIZE / RLIMIT_CORE are enforced via the `/bin/sh`
//     ulimit wrapper; RLIMIT_AS (address space) does not exist on Darwin.
//   - No user namespaces/UID remap (`--uid/--gid`), no UTS hostname remap.
//   - No per-process cgroup kill; callers supervise the direct child pid and
//     best-effort-kill descendants via the `CELL_ID=` environment marker.
//   - `/tmp`, `/var`, `/etc` are symlinks to `/private/...` on macOS and Seatbelt
//     subpath filters match the canonical path, so both variants are emitted.

///|
/// A single ordered Seatbelt rule. Rules are emitted verbatim in array order;
/// Seatbelt resolves conflicts with "last matching rule wins", so callers MUST
/// place broad denies before the specific re-allows they carve out.
#derive(Eq, Debug)
pub(all) enum MacSandboxRule {
  AllowRead(String) // (allow file-read* (subpath P))
  DenyRead(String) // (deny file-read* (subpath P))
  AllowWrite(String) // (allow file-write* (subpath P))
  DenyWrite(String) // (deny file-write* (subpath P))
  AllowExec(String) // (allow process-exec (subpath P))
}

///|
/// Reject paths that would break out of an SBPL `(subpath "...")` literal or
/// inject profile syntax (quotes, parens, semicolons, control chars).
fn sbpl_safe_path(path : String) -> Bool {
  if path.length() < 2 || path[0].to_int() != 47 {
    return false
  }
  let mut i = 0
  while i < path.length() {
    let c = path[i].to_int()
    let ok = (c >= 48 && c <= 57) ||
      (c >= 65 && c <= 90) ||
      (c >= 97 && c <= 122) ||
      c == 45 ||
      c == 46 ||
      c == 47 ||
      c == 95
    if !ok {
      return false
    }
    i = i + 1
  }
  true
}

///|
fn sbpl_check_path(path : String, what : String) -> Result[String, CellError] {
  if sbpl_safe_path(path) {
    Ok(path)
  } else {
    Err(
      InvalidPath(
        "macOS sandbox profile rejects unsafe " +
        what +
        " path (allowed: absolute, [A-Za-z0-9._/-] only): " +
        path,
      ),
    )
  }
}

///|
/// Emit both the symlink and canonical `/private/...` variants of a path so
/// Seatbelt subpath filters match regardless of which form the caller holds
/// (on macOS `/tmp` -> `/private/tmp`, `/var` -> `/private/var`,
/// `/etc` -> `/private/etc`).
fn macos_path_variants(path : String) -> Array[String] {
  let out : Array[String] = [path]
  let pairs : Array[(String, String)] = [
    ("/tmp", "/private/tmp"),
    ("/private/tmp", "/tmp"),
    ("/var", "/private/var"),
    ("/private/var", "/var"),
    ("/etc", "/private/etc"),
    ("/private/etc", "/etc"),
  ]
  let mut i = 0
  while i < pairs.length() {
    let (from, to) = pairs[i]
    if contains_substring(path, from + "/") || path == from {
      let alt = to + str_suffix(path, from.length())
      if !alt.is_empty() {
        out.push(alt)
      }
    }
    i = i + 1
  }
  out
}

///|
/// Build the full Seatbelt profile for an ordered rule list. Fixed skeleton:
/// version/deny-default header, process-fork, sysctl-read, metadata reads,
/// global file-read* (dyld constraint) narrowed by the fixed user-data-volume
/// denies, then the caller's ordered rules, then mandatory network denies.
pub fn build_macos_sandbox_profile(
  rules : Array[MacSandboxRule],
) -> Result[String, CellError] {
  let buf = StringBuilder()
  buf.write_string(
    "(version 1)\n" +
    "(deny default)\n" +
    "(allow process-fork)\n" +
    "(allow sysctl-read)\n" +
    "(allow file-read-metadata)\n" +
    "(allow file-read*)\n" +
    "(allow file-write-data (literal \"/dev/null\"))\n" +
    "(allow file-ioctl (literal \"/dev/null\"))\n" +
    "(deny file-read* (subpath \"/Users\"))\n" +
    "(deny file-read* (subpath \"/home\"))\n" +
    "(deny file-read* (subpath \"/Volumes\"))\n" +
    "(deny file-read* (subpath \"/private/var\"))\n" +
    "(deny file-read* (subpath \"/private/tmp\"))\n" +
    "(deny file-read* (subpath \"/tmp\"))\n" +
    "(deny file-read* (subpath \"/etc/master.passwd\"))\n" +
    "(deny file-read* (subpath \"/private/etc/master.passwd\"))\n" +
    "(deny file-write* (subpath \"/Users\"))\n" +
    "(deny file-write* (subpath \"/home\"))\n" +
    "(deny file-write* (subpath \"/Volumes\"))\n" +
    "(deny file-write* (subpath \"/private/var\"))\n" +
    "(deny file-write* (subpath \"/private/tmp\"))\n" +
    "(deny file-write* (subpath \"/tmp\"))\n",
  )
  let mut i = 0
  while i < rules.length() {
    let rule = rules[i]
    match rule {
      AllowRead(p) => {
        match sbpl_check_path(p, "allow-read") {
          Ok(clean) => for v in macos_path_variants(clean) {
            buf.write_string("(allow file-read* (subpath \"" + v + "\"))\n")
          }
          Err(e) => return Err(e)
        }
      }
      DenyRead(p) => {
        match sbpl_check_path(p, "deny-read") {
          Ok(clean) => for v in macos_path_variants(clean) {
            buf.write_string("(deny file-read* (subpath \"" + v + "\"))\n")
          }
          Err(e) => return Err(e)
        }
      }
      AllowWrite(p) => {
        match sbpl_check_path(p, "allow-write") {
          Ok(clean) => for v in macos_path_variants(clean) {
            buf.write_string("(allow file-write* (subpath \"" + v + "\"))\n")
          }
          Err(e) => return Err(e)
        }
      }
      DenyWrite(p) => {
        match sbpl_check_path(p, "deny-write") {
          Ok(clean) => for v in macos_path_variants(clean) {
            buf.write_string("(deny file-write* (subpath \"" + v + "\"))\n")
          }
          Err(e) => return Err(e)
        }
      }
      AllowExec(p) => {
        match sbpl_check_path(p, "allow-exec") {
          Ok(clean) => for v in macos_path_variants(clean) {
            buf.write_string("(allow process-exec (subpath \"" + v + "\"))\n")
          }
          Err(e) => return Err(e)
        }
      }
    }
    i = i + 1
  }
  buf.write_string(
    "(deny network*)\n" +
    "(deny network-bind)\n" +
    "(deny network-outbound)\n" +
    "(deny network-inbound)\n",
  )
  Ok(buf.to_string())
}

///|
/// Kernel rlimits enforced inside the macOS sandbox via the `/bin/sh` `ulimit`
/// wrapper (RLIMIT_AS does not exist on Darwin and is not enforced).
#derive(Eq, Debug)
pub(all) struct MacSandboxRlimits {
  nofile : Int
  fsize_mb : Int
  core_bytes : Int
}

///|
fn build_macos_ulimit_script(rlimits : MacSandboxRlimits) -> String {
  let buf = StringBuilder()
  if rlimits.nofile > 0 {
    buf.write_string("ulimit -n " + rlimits.nofile.to_string() + "; ")
  }
  // ulimit -f is in 512-byte blocks on macOS: 1 MiB = 2048 blocks.
  buf.write_string(
    "ulimit -f " +
    (rlimits.fsize_mb.to_int64() * 2048L).to_string() +
    "; ",
  )
  buf.write_string("ulimit -c 0; ")
  buf.write_string("exec \"$@\"")
  buf.to_string()
}

///|
/// Build the full macOS sandbox-exec argv:
///   ["/usr/bin/sandbox-exec", "-p", profile,
///    "/usr/bin/env", "-i", "K1=V1", ...,          // --clearenv/--setenv parity
///    ("/bin/sh", "-c", ulimit-script, "sandbox")?  // prlimit parity
///    cmd, ...args]
/// Exit codes and stdout/stderr of the inner command propagate unchanged.
pub fn build_macos_sandbox_exec_argv(
  profile : String,
  env_pairs : Array[String],
  inner_cmd : Array[String],
  rlimits? : MacSandboxRlimits? = None,
) -> Result[Array[String], CellError] {
  if inner_cmd.length() == 0 {
    return Err(InvalidPath("macOS sandbox requires a non-empty inner command"))
  }
  let argv : Array[String] = ["/usr/bin/sandbox-exec", "-p", profile]
  argv.push("/usr/bin/env")
  argv.push("-i")
  let mut i = 0
  while i < env_pairs.length() {
    argv.push(env_pairs[i])
    i = i + 1
  }
  match rlimits {
    Some(rl) => {
      argv.push("/bin/sh")
      argv.push("-c")
      argv.push(build_macos_ulimit_script(rl))
      argv.push("sandbox")
    }
    None => ()
  }
  let mut c = 0
  while c < inner_cmd.length() {
    argv.push(inner_cmd[c])
    c = c + 1
  }
  Ok(argv)
}

///|
/// Compose the ordered Seatbelt rule list for an agent cell sandbox
/// (bwrap `build_sandbox_exec_args` parity for `HostOS::Darwin`).
fn macos_cell_sandbox_rules(
  config : HubConfig,
  policy : SandboxPolicy,
  cell_id : String,
  cell_path : String,
) -> Result[Array[MacSandboxRule], CellError] {
  let cell_wt = config.hub_path + "/worktrees/" + cell_id
  let rules : Array[MacSandboxRule] = []
  // Hide sibling cells + trash BEFORE re-allowing this cell (last match wins).
  rules.push(DenyRead(config.cells_root))
  // Hub read-only, sibling worktrees hidden, own worktree re-allowed.
  rules.push(AllowRead(config.hub_path))
  rules.push(DenyRead(config.hub_path + "/worktrees"))
  rules.push(AllowRead(cell_wt))
  // This cell only.
  rules.push(AllowRead(cell_path))
  match policy.moon_home {
    Some(mh) if mh.length() > 0 => {
      match sbpl_check_path(trim_trailing_slash(mh), "moon_home") {
        Ok(clean) => {
          rules.push(AllowRead(clean))
          rules.push(AllowExec(clean + "/bin"))
        }
        Err(e) => return Err(e)
      }
    }
    _ => ()
  }
  let mut i = 0
  while i < policy.extra_ro_binds.length() {
    match sbpl_check_path(policy.extra_ro_binds[i], "extra_ro_bind") {
      Ok(clean) => rules.push(AllowRead(clean))
      Err(e) => return Err(e)
    }
    i = i + 1
  }
  // Gap L5: hide held_out_tests AFTER the cell allow so agents cannot read them.
  if policy.hide_held_out_tests {
    rules.push(DenyRead(cell_path + "/held_out_tests"))
  }
  // Writes: cell + own worktree only (rootfs read-only parity).
  rules.push(AllowWrite(cell_path))
  rules.push(AllowWrite(cell_wt))
  if policy.hide_held_out_tests {
    rules.push(DenyWrite(cell_path + "/held_out_tests"))
  }
  // Exec allowlist: system prefixes + cell-built artifacts.
  let exec_roots = [
    "/usr/bin", "/bin", "/sbin", "/usr/sbin", "/System", "/Library", "/opt", "/usr/local/bin",
  ]
  let mut e = 0
  while e < exec_roots.length() {
    rules.push(AllowExec(exec_roots[e]))
    e = e + 1
  }
  rules.push(AllowExec(cell_path))
  Ok(rules)
}

///|
/// Build the macOS agent-cell sandbox argv (OS switch target of
/// `build_sandbox_exec_args` when `host_os` is `Darwin`).
pub fn build_macos_cell_sandbox_argv(
  config : HubConfig,
  policy : SandboxPolicy,
  cell_id : String,
  cell_path : String,
  inner_cmd : Array[String],
) -> Result[Array[String], CellError] {
  let rules = match macos_cell_sandbox_rules(config, policy, cell_id, cell_path) {
    Ok(r) => r
    Err(e) => return Err(e)
  }
  let profile = match build_macos_sandbox_profile(rules) {
    Ok(p) => p
    Err(e) => return Err(e)
  }
  let mut path_env = "/usr/bin:/bin"
  let env_pairs : Array[String] = []
  match policy.moon_home {
    Some(mh) if mh.length() > 0 => {
      let clean_mh = trim_trailing_slash(mh)
      env_pairs.push("MOON_HOME=" + clean_mh)
      path_env = clean_mh + "/bin:" + path_env
    }
    _ => ()
  }
  env_pairs.push("PATH=" + path_env)
  env_pairs.push("HOME=" + cell_path + "/.cell_home")
  env_pairs.push("TMPDIR=" + cell_path + "/.cell_tmp")
  env_pairs.push("GIT_OBJECT_DIRECTORY=" + cell_path + "/.cell_objects")
  env_pairs.push("GIT_ALTERNATE_OBJECT_DIRECTORIES=" + config.hub_path + "/objects")
  env_pairs.push("LC_ALL=C")
  env_pairs.push("TZ=UTC")
  env_pairs.push("GIT_NO_LAZY_FETCH=1")
  env_pairs.push("CELL_ID=" + cell_id)
  env_pairs.push("CELL_ROLE=agent")
  let rlimits : MacSandboxRlimits? = if policy.enable_rlimits {
    Some({
      nofile: policy.rlimit_nofile,
      fsize_mb: policy.rlimit_fsize_mb,
      core_bytes: policy.rlimit_core_bytes,
    })
  } else {
    None
  }
  build_macos_sandbox_exec_argv(profile, env_pairs, inner_cmd, rlimits~)
}

///|
/// Build the macOS validation-slot sandbox argv (OS switch target of
/// `build_validation_sandbox_args` when `host_os` is `Darwin`).
/// The validator keeps held_out_tests readable (it executes them) and may
/// write only inside its slot.
pub fn build_macos_validation_sandbox_argv(
  hub_path : String,
  slot_path : String,
  validator_cmd : Array[String],
  policy? : SandboxPolicy = SandboxPolicy::default(),
) -> Result[Array[String], CellError] {
  let slot_parent = parent_dir_of(slot_path)
  let rules : Array[MacSandboxRule] = []
  // Hub read-only; worktrees hidden (validator works in its slot, not worktrees).
  rules.push(AllowRead(hub_path))
  rules.push(DenyRead(hub_path + "/worktrees"))
  // Hide sibling validation slots, then re-allow this slot.
  if slot_parent.length() > 1 && slot_parent != "/" {
    rules.push(DenyRead(slot_parent))
  }
  rules.push(AllowRead(slot_path))
  match policy.moon_home {
    Some(mh) if mh.length() > 0 => {
      match sbpl_check_path(trim_trailing_slash(mh), "moon_home") {
        Ok(clean) => {
          rules.push(AllowRead(clean))
          rules.push(AllowExec(clean + "/bin"))
        }
        Err(e) => return Err(e)
      }
    }
    _ => ()
  }
  rules.push(AllowWrite(slot_path))
  let exec_roots = [
    "/usr/bin", "/bin", "/sbin", "/usr/sbin", "/System", "/Library", "/opt", "/usr/local/bin",
  ]
  let mut e = 0
  while e < exec_roots.length() {
    rules.push(AllowExec(exec_roots[e]))
    e = e + 1
  }
  rules.push(AllowExec(slot_path))
  let profile = match build_macos_sandbox_profile(rules) {
    Ok(p) => p
    Err(e) => return Err(e)
  }
  let mut path_env = "/usr/bin:/bin"
  let env_pairs : Array[String] = []
  match policy.moon_home {
    Some(mh) if mh.length() > 0 => {
      let clean_mh = trim_trailing_slash(mh)
      env_pairs.push("MOON_HOME=" + clean_mh)
      path_env = clean_mh + "/bin:" + path_env
    }
    _ => ()
  }
  env_pairs.push("PATH=" + path_env)
  env_pairs.push("HOME=" + slot_path + "/.val_home")
  env_pairs.push("TMPDIR=" + slot_path + "/.val_tmp")
  env_pairs.push("LC_ALL=C")
  env_pairs.push("TZ=UTC")
  env_pairs.push("GIT_NO_LAZY_FETCH=1")
  let rlimits : MacSandboxRlimits? = if policy.enable_rlimits {
    Some({
      nofile: policy.rlimit_nofile,
      fsize_mb: policy.rlimit_fsize_mb,
      core_bytes: policy.rlimit_core_bytes,
    })
  } else {
    None
  }
  build_macos_sandbox_exec_argv(profile, env_pairs, validator_cmd, rlimits~)
}

///|
/// Pure dirname (no FFI): strip the last path component.
fn parent_dir_of(path : String) -> String {
  if path.length() <= 1 {
    return "/"
  }
  let mut end = path.length()
  // ignore trailing slashes
  while end > 1 && path[end - 1].to_int() == 47 {
    end = end - 1
  }
  let mut i = end - 1
  while i > 0 {
    if path[i].to_int() == 47 {
      if i == 0 {
        return "/"
      }
      return str_prefix_of(path, i)
    }
    i = i - 1
  }
  "/"
}

///|
fn str_prefix_of(s : String, n : Int) -> String {
  let buf = StringBuilder()
  let mut i = 0
  while i < n && i < s.length() {
    buf.write_char(s[i].to_int().unsafe_to_char())
    i = i + 1
  }
  buf.to_string()
}

///|
fn str_suffix(s : String, start : Int) -> String {
  let buf = StringBuilder()
  let mut i = if start < 0 { 0 } else { start }
  while i < s.length() {
    buf.write_char(s[i].to_int().unsafe_to_char())
    i = i + 1
  }
  buf.to_string()
}

///|
/// Fail-closed argv emitted by the OS-switch builders when the macOS Seatbelt
/// profile cannot be built (unsafe path characters, empty command, ...).
/// `/usr/bin/false` exits 1 with a diagnostic on stderr and deliberately matches
/// NO sandbox backend, so `verify_sandbox_argv_hermetic` rejects it.
fn darwin_sandbox_fail_argv(e : CellError) -> Array[String] {
  ["/usr/bin/false", "selune-macos-sandbox-build-failed", debug_string_of_cell_error(e)]
}

///|
fn debug_string_of_cell_error(e : CellError) -> String {
  match e {
    InvalidPath(msg) => "InvalidPath: " + msg
    UsageError(msg) => "UsageError: " + msg
    _ => "cell sandbox build error"
  }
}

///|
/// Hermetic audit of a macOS sandbox-exec argv (bwrap `verify_sandbox_argv_hermetic`
/// parity): requires the absolute `/usr/bin/sandbox-exec` entrypoint, an inline
/// `-p` profile with `(deny default)` + network denies and no network/default allows,
/// `/usr/bin/env -i` cleared-environment emulation carrying `LC_ALL=C` and `TZ=UTC`,
/// zero forbidden secret env keys, and zero credential paths on allow lines.
pub fn verify_macos_sandbox_argv_hermetic(
  argv : Array[String],
) -> Result[Unit, CellError] {
  if argv.length() < 4 {
    return Err(InvalidPath("macOS sandbox argv too short"))
  }
  if argv[0] != "/usr/bin/sandbox-exec" {
    return Err(
      InvalidPath(
        "macOS sandbox argv must start with the absolute /usr/bin/sandbox-exec entrypoint",
      ),
    )
  }
  if argv[1] != "-p" {
    return Err(InvalidPath("macOS sandbox argv missing -p profile"))
  }
  let profile = argv[2]
  if !contains_substring(profile, "(version 1)") {
    return Err(InvalidPath("macOS sandbox profile missing (version 1) header"))
  }
  if !contains_substring(profile, "(deny default)") {
    return Err(InvalidPath("macOS sandbox profile missing (deny default)"))
  }
  if !contains_substring(profile, "(deny network") {
    return Err(InvalidPath("macOS sandbox profile missing (deny network*)"))
  }
  if contains_substring(profile, "(allow network") {
    return Err(InvalidPath("macOS sandbox profile forbids (allow network...)"))
  }
  if contains_substring(profile, "(allow default)") {
    return Err(InvalidPath("macOS sandbox profile forbids (allow default)"))
  }
  // Allow rules must never reference forbidden credential paths.
  let mut li = 0
  while li < profile.length() {
    let line_end = profile_line_end(profile, li)
    let line = str_slice_range(profile, li, line_end)
    if contains_substring(line, "(allow file-") {
      if is_forbidden_credential_mount(line) {
        return Err(
          InvalidPath("macOS sandbox profile forbids credential allow: " + line),
        )
      }
    }
    li = line_end + 1
  }
  // Cleared-environment parity: /usr/bin/env -i after the profile.
  let mut env_idx = -1
  let mut i = 3
  while i < argv.length() {
    if argv[i] == "/usr/bin/env" {
      env_idx = i
      break
    }
    i = i + 1
  }
  if env_idx < 0 || env_idx + 1 >= argv.length() || argv[env_idx + 1] != "-i" {
    return Err(
      InvalidPath("macOS sandbox argv missing /usr/bin/env -i cleared environment"),
    )
  }
  let mut has_lc_all = false
  let mut has_tz = false
  let mut has_cmd = false
  let mut k = env_idx + 2
  while k < argv.length() {
    let tok = argv[k]
    let eq = index_of_char(tok, '=')
    if eq <= 0 {
      // First non KEY=VALUE token starts the inner command.
      has_cmd = true
      break
    }
    let key = str_prefix_of(tok, eq)
    if is_forbidden_secret_env_key(key) {
      return Err(InvalidPath("macOS sandbox argv forbids secret env key: " + key))
    }
    let val = str_suffix(tok, eq + 1)
    if key == "LC_ALL" && val == "C" {
      has_lc_all = true
    }
    if key == "TZ" && val == "UTC" {
      has_tz = true
    }
    k = k + 1
  }
  if !has_cmd {
    return Err(InvalidPath("macOS sandbox argv missing inner command"))
  }
  if !has_lc_all {
    return Err(InvalidPath("macOS sandbox argv missing LC_ALL=C"))
  }
  if !has_tz {
    return Err(InvalidPath("macOS sandbox argv missing TZ=UTC"))
  }
  Ok(())
}

///|
fn profile_line_end(s : String, start : Int) -> Int {
  let mut i = start
  while i < s.length() {
    if s[i].to_int() == 10 {
      return i
    }
    i = i + 1
  }
  s.length()
}

///|
fn str_slice_range(s : String, start : Int, stop : Int) -> String {
  let buf = StringBuilder()
  let mut i = if start < 0 { 0 } else { start }
  let end = if stop > s.length() { s.length() } else { stop }
  while i < end {
    buf.write_char(s[i].to_int().unsafe_to_char())
    i = i + 1
  }
  buf.to_string()
}

///|
fn index_of_char(s : String, target : Int) -> Int {
  let mut i = 0
  while i < s.length() {
    if s[i].to_int() == target {
      return i
    }
    i = i + 1
  }
  -1
}
