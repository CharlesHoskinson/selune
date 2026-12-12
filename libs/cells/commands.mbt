// Agent Worktree Cells — Command & Sandbox Spec Builders
// Produces exact argv arrays for git, cp --reflink=auto, bwrap, systemd-run,
// and the hub's operator-owned reference-transaction hook.

///|
/// Build `git worktree add` argv for detached, locked cell creation with repo filters & hooks disabled (Sec 4, p.5).
pub fn build_worktree_add_args(
  hub_path : String,
  cell_id : String,
  cell_path : String,
  base_commit : String,
) -> Array[String] {
  [
    "git",
    "-c", "core.hooksPath=/dev/null",
    "-c", "core.fsmonitor=false",
    "-c", "core.symlinks=false",
    "-c", "filter.lfs.clean=",
    "-c", "filter.lfs.smudge=",
    "-c", "filter.lfs.process=",
    "-C", hub_path,
    "worktree", "add",
    "--detach",
    "--lock",
    "--reason", "cell=" + cell_id,
    cell_path,
    base_commit,
  ]
}

///|
/// Build `cp --reflink=auto` argv to copy-on-write seed `_build/` from a golden worktree (Sec 4, p.5).
pub fn build_cow_seed_args(
  golden_build_dir : String,
  cell_build_dir : String,
) -> Array[String] {
  ["cp", "--reflink=auto", "-a", golden_build_dir, cell_build_dir]
}

///|
/// Build `git update-ref` CAS argv for supervisor candidate ref publication.
/// Empty `expected_old_oid` creates only if absent; non-empty `expected_old_oid` atomically
/// CAS-advances an already-submitted candidate ref without force-overwriting.
pub fn build_publish_candidate_args(
  hub_path : String,
  cell_id : String,
  commit_oid : String,
  expected_old_oid? : String = "",
) -> Array[String] {
  [
    "git", "-C", hub_path,
    "update-ref",
    "refs/candidates/" + cell_id,
    commit_oid,
    expected_old_oid,
  ]
}

///|
/// Build `git merge-tree --write-tree` argv for checkout-free object-store three-way merge (Sec 8, p.10).
pub fn build_merge_tree_args(
  hub_path : String,
  head_oid : String,
  candidate_ref : String,
) -> Array[String] {
  [
    "git", "-C", hub_path,
    "merge-tree", "--write-tree",
    head_oid,
    candidate_ref,
  ]
}

///|
/// Build `git update-ref` CAS argv for main branch landing (Sec 8, p.10).
pub fn build_cas_land_args(
  hub_path : String,
  new_commit : String,
  expected_head : String,
) -> Array[String] {
  [
    "git", "-C", hub_path,
    "update-ref",
    "refs/heads/main",
    new_commit,
    expected_head,
  ]
}

///|
/// Sanitize a string for systemd unit naming (ASCII alphanumeric or `-`, `_`, `.`).
fn sanitize_unit_part(s : String) -> String {
  let buf = StringBuilder()
  let mut i = 0
  while i < s.length() {
    let ch = s[i].to_int()
    let ok = (ch >= 48 && ch <= 57) ||
      (ch >= 65 && ch <= 90) ||
      (ch >= 97 && ch <= 122) ||
      ch == 45 ||
      ch == 95 ||
      ch == 46
    if ok {
      buf.write_char(ch.unsafe_to_char())
    } else {
      buf.write_char('-')
    }
    i = i + 1
  }
  buf.to_string()
}

///|
/// Canonical per-registry systemd scope unit name for a cell (P1-02 multi-registry isolation).
pub fn cell_cgroup_unit(
  cell_id : String,
  unit_namespace? : String = "",
) -> String {
  let safe = sanitize_unit_part(cell_id)
  if unit_namespace.length() > 0 {
    let safe_ns = sanitize_unit_part(unit_namespace)
    "cell-" + safe_ns + "-" + safe + ".scope"
  } else {
    "cell-" + safe + ".scope"
  }
}

///|
fn append_prlimit_wrapped_cmd(
  bwrap_args : Array[String],
  policy : SandboxPolicy,
  use_cgroup : Bool,
  inner_cmd : Array[String],
) -> Unit {
  bwrap_args.push("--")
  if policy.enable_rlimits {
    bwrap_args.push("/usr/bin/prlimit")
    if policy.rlimit_nofile > 0 {
      let nf = policy.rlimit_nofile.to_string()
      bwrap_args.push("--nofile=" + nf + ":" + nf)
    }
    if policy.rlimit_fsize_mb > 0 {
      let fb = (policy.rlimit_fsize_mb.to_int64() * 1_048_576L).to_string()
      bwrap_args.push("--fsize=" + fb + ":" + fb)
    }
    if policy.rlimit_core_bytes >= 0 {
      let cb = policy.rlimit_core_bytes.to_string()
      bwrap_args.push("--core=" + cb + ":" + cb)
    }
    if !use_cgroup && policy.memory_max_mb > 0 {
      let as_b = (policy.memory_max_mb.to_int64() * 1_048_576L).to_string()
      bwrap_args.push("--as=" + as_b + ":" + as_b)
    }
    bwrap_args.push("--")
  }
  let mut ci = 0
  while ci < inner_cmd.length() {
    bwrap_args.push(inner_cmd[ci])
    ci = ci + 1
  }
}

///|
fn trim_trailing_slash(s : String) -> String {
  let mut end = s.length()
  while end > 1 && s[end - 1].to_int() == 47 {
    end = end - 1
  }
  if end == s.length() {
    s
  } else {
    let buf = StringBuilder()
    let mut i = 0
    while i < end {
      buf.write_char(s[i].to_int().unsafe_to_char())
      i = i + 1
    }
    buf.to_string()
  }
}

///|
/// Build `systemd-run --user --scope` + `bwrap --unshare-all` + `prlimit` narrow hub mount command
/// (Sec 5 p.6, P0-09 / C04, Gap 25 hardened).
/// Mounts:
///   - hub.git 100% read-only (protects objects/, refs/, packed-refs, config, hooks, gc.pid.lock!)
///   - empty tmpfs over hub.git/worktrees (hides sibling cells' metadata)
///   - hub.git/worktrees/<cell_id> read-write (private detached HEAD + index + reflog only)
///   - cell_path read-write (only this cell + private .cell_objects; sibling cells never mounted)
///   - rootfs remounted read-only (`--remount-ro /`)
///   - GIT_OBJECT_DIRECTORY=<cell_path>/.cell_objects + RO GIT_ALTERNATE_OBJECT_DIRECTORIES=<hub>/objects
///   - private HOME and TMPDIR inside cell
///   - kernel rlimits enforced via `/usr/bin/prlimit` (`NOFILE`, `FSIZE`, `CORE=0`, plus `AS` fallback when `!use_cgroup`)
pub fn build_sandbox_exec_args(
  config : HubConfig,
  policy : SandboxPolicy,
  cell_id : String,
  cell_path : String,
  inner_cmd : Array[String],
  unit_namespace? : String = "",
  use_userns? : Bool = false,
  worker_uid? : Int = 65534,
  worker_gid? : Int = 65534,
  use_cgroup? : Bool = true,
) -> Array[String] {
  let bwrap_args : Array[String] = [
    "bwrap",
    "--die-with-parent",
    "--new-session",
  ]
  if policy.unshare_all {
    bwrap_args.push("--unshare-all")
  } else if policy.unshare_pid {
    bwrap_args.push("--unshare-pid")
  }
  if policy.unshare_net {
    bwrap_args.push("--unshare-net")
  }
  if use_userns {
    bwrap_args.push("--unshare-user")
    bwrap_args.push("--uid"); bwrap_args.push(worker_uid.to_string())
    bwrap_args.push("--gid"); bwrap_args.push(worker_gid.to_string())
  }
  if policy.unshare_all && policy.hostname.length() > 0 {
    bwrap_args.push("--hostname"); bwrap_args.push(policy.hostname)
  }
  bwrap_args.push("--clearenv")
  bwrap_args.push("--ro-bind"); bwrap_args.push("/usr"); bwrap_args.push("/usr")
  bwrap_args.push("--ro-bind"); bwrap_args.push("/lib"); bwrap_args.push("/lib")
  bwrap_args.push("--ro-bind-try"); bwrap_args.push("/lib64"); bwrap_args.push("/lib64")
  bwrap_args.push("--ro-bind"); bwrap_args.push("/bin"); bwrap_args.push("/bin")
  bwrap_args.push("--ro-bind"); bwrap_args.push("/etc"); bwrap_args.push("/etc")
  bwrap_args.push("--proc"); bwrap_args.push("/proc")
  bwrap_args.push("--dev"); bwrap_args.push("/dev")
  bwrap_args.push("--tmpfs"); bwrap_args.push("/tmp")

  // Narrow hub mount: ENTIRE hub.git (including objects/ & refs/) is READ-ONLY!
  // Only private worktrees/<cell_id>/ is RW; sibling worktrees are hidden by tmpfs.
  bwrap_args.push("--ro-bind"); bwrap_args.push(config.hub_path); bwrap_args.push(config.hub_path)
  if policy.hide_sibling_cells {
    bwrap_args.push("--tmpfs"); bwrap_args.push(config.hub_path + "/worktrees")
  }
  bwrap_args.push("--bind")
  bwrap_args.push(config.hub_path + "/worktrees/" + cell_id)
  bwrap_args.push(config.hub_path + "/worktrees/" + cell_id)

  // Mount ONLY this cell (never the cells volume root!)
  bwrap_args.push("--bind"); bwrap_args.push(cell_path); bwrap_args.push(cell_path)

  // Gap L5: Hide held_out_tests/ inside agent cell sandbox via empty tmpfs overlay
  // so agent processes cannot read held-out verification tests.
  if policy.hide_held_out_tests {
    bwrap_args.push("--tmpfs"); bwrap_args.push(cell_path + "/held_out_tests")
  }

  let mut path_env = "/usr/bin:/bin"
  match policy.moon_home {
    Some(mh) if mh.length() > 0 => {
      let clean_mh = trim_trailing_slash(mh)
      bwrap_args.push("--ro-bind"); bwrap_args.push(clean_mh); bwrap_args.push(clean_mh)
      bwrap_args.push("--setenv"); bwrap_args.push("MOON_HOME"); bwrap_args.push(clean_mh)
      path_env = clean_mh + "/bin:" + path_env
    }
    _ => ()
  }
  match policy.elan_home {
    Some(eh) if eh.length() > 0 => {
      let clean_eh = trim_trailing_slash(eh)
      bwrap_args.push("--ro-bind"); bwrap_args.push(clean_eh); bwrap_args.push(clean_eh)
      bwrap_args.push("--setenv"); bwrap_args.push("ELAN_HOME"); bwrap_args.push(clean_eh)
      path_env = clean_eh + "/bin:" + path_env
    }
    _ => ()
  }
  bwrap_args.push("--setenv"); bwrap_args.push("PATH"); bwrap_args.push(path_env)

  let mut bi = 0
  while bi < policy.extra_ro_binds.length() {
    let b = trim_trailing_slash(policy.extra_ro_binds[bi])
    if b.length() > 0 {
      bwrap_args.push("--ro-bind"); bwrap_args.push(b); bwrap_args.push(b)
    }
    bi = bi + 1
  }

  bwrap_args.push("--remount-ro"); bwrap_args.push("/")
  bwrap_args.push("--setenv"); bwrap_args.push("HOME"); bwrap_args.push(cell_path + "/.cell_home")
  bwrap_args.push("--setenv"); bwrap_args.push("TMPDIR"); bwrap_args.push(cell_path + "/.cell_tmp")
  bwrap_args.push("--setenv"); bwrap_args.push("GIT_OBJECT_DIRECTORY"); bwrap_args.push(cell_path + "/.cell_objects")
  bwrap_args.push("--setenv"); bwrap_args.push("GIT_ALTERNATE_OBJECT_DIRECTORIES"); bwrap_args.push(config.hub_path + "/objects")
  bwrap_args.push("--setenv"); bwrap_args.push("LC_ALL"); bwrap_args.push("C")
  bwrap_args.push("--setenv"); bwrap_args.push("TZ"); bwrap_args.push("UTC")
  bwrap_args.push("--setenv"); bwrap_args.push("GIT_NO_LAZY_FETCH"); bwrap_args.push("1")
  bwrap_args.push("--setenv"); bwrap_args.push("CELL_ID"); bwrap_args.push(cell_id)
  bwrap_args.push("--setenv"); bwrap_args.push("CELL_ROLE"); bwrap_args.push("agent")
  bwrap_args.push("--chdir"); bwrap_args.push(cell_path)

  append_prlimit_wrapped_cmd(bwrap_args, policy, use_cgroup, inner_cmd)
  if !use_cgroup {
    return bwrap_args
  }
  let unit = cell_cgroup_unit(cell_id, unit_namespace~)
  let args : Array[String] = [
    "systemd-run", "--user", "--scope", "--collect",
    "--unit=" + unit,
    "-p", "MemoryMax=" + policy.memory_max_mb.to_string() + "M",
    "-p", "MemorySwapMax=" + policy.memory_swap_max_mb.to_string() + "M",
    "-p", "TasksMax=" + policy.tasks_max.to_string(),
    "-p", "CPUQuota=" + policy.cpu_quota_pct.to_string() + "%",
    "--",
  ]
  let mut ai = 0
  while ai < bwrap_args.length() {
    args.push(bwrap_args[ai])
    ai = ai + 1
  }
  args
}

///|
/// Build hardened `systemd-run --user --scope` + `bwrap --unshare-all` + `prlimit` argv
/// for exclusive validation pool slot execution (P0-03 & Gap 25).
pub fn build_validation_sandbox_args(
  hub_path : String,
  slot_path : String,
  val_unit : String,
  validator_cmd : Array[String],
  policy? : SandboxPolicy = SandboxPolicy::default(),
  use_userns? : Bool = false,
  worker_uid? : Int = 65534,
  worker_gid? : Int = 65534,
  use_cgroup? : Bool = true,
) -> Array[String] {
  let eff_policy : SandboxPolicy = {
    ..policy,
    hostname: if policy.hostname == "cell-sandbox" || policy.hostname.length() == 0 {
      "cell-validator"
    } else {
      policy.hostname
    },
  }
  let bwrap_args : Array[String] = [
    "bwrap",
    "--die-with-parent",
    "--new-session",
  ]
  if eff_policy.unshare_all {
    bwrap_args.push("--unshare-all")
  } else if eff_policy.unshare_pid {
    bwrap_args.push("--unshare-pid")
  }
  if eff_policy.unshare_net {
    bwrap_args.push("--unshare-net")
  }
  if use_userns {
    bwrap_args.push("--unshare-user")
    bwrap_args.push("--uid"); bwrap_args.push(worker_uid.to_string())
    bwrap_args.push("--gid"); bwrap_args.push(worker_gid.to_string())
  }
  if eff_policy.unshare_all && eff_policy.hostname.length() > 0 {
    bwrap_args.push("--hostname"); bwrap_args.push(eff_policy.hostname)
  }
  bwrap_args.push("--clearenv")
  bwrap_args.push("--ro-bind"); bwrap_args.push("/usr"); bwrap_args.push("/usr")
  bwrap_args.push("--ro-bind"); bwrap_args.push("/lib"); bwrap_args.push("/lib")
  bwrap_args.push("--ro-bind-try"); bwrap_args.push("/lib64"); bwrap_args.push("/lib64")
  bwrap_args.push("--ro-bind"); bwrap_args.push("/bin"); bwrap_args.push("/bin")
  bwrap_args.push("--ro-bind"); bwrap_args.push("/etc"); bwrap_args.push("/etc")
  bwrap_args.push("--proc"); bwrap_args.push("/proc")
  bwrap_args.push("--dev"); bwrap_args.push("/dev")
  bwrap_args.push("--tmpfs"); bwrap_args.push("/tmp")
  bwrap_args.push("--ro-bind"); bwrap_args.push(hub_path); bwrap_args.push(hub_path)
  bwrap_args.push("--tmpfs"); bwrap_args.push(hub_path + "/worktrees")
  bwrap_args.push("--bind"); bwrap_args.push(slot_path); bwrap_args.push(slot_path)
  let mut path_env = "/usr/bin:/bin"
  match eff_policy.moon_home {
    Some(mh) if mh.length() > 0 => {
      let clean_mh = trim_trailing_slash(mh)
      bwrap_args.push("--ro-bind"); bwrap_args.push(clean_mh); bwrap_args.push(clean_mh)
      bwrap_args.push("--setenv"); bwrap_args.push("MOON_HOME"); bwrap_args.push(clean_mh)
      path_env = clean_mh + "/bin:" + path_env
    }
    _ => ()
  }
  match eff_policy.elan_home {
    Some(eh) if eh.length() > 0 => {
      let clean_eh = trim_trailing_slash(eh)
      bwrap_args.push("--ro-bind"); bwrap_args.push(clean_eh); bwrap_args.push(clean_eh)
      bwrap_args.push("--setenv"); bwrap_args.push("ELAN_HOME"); bwrap_args.push(clean_eh)
      path_env = clean_eh + "/bin:" + path_env
    }
    _ => ()
  }
  let mut bi = 0
  while bi < eff_policy.extra_ro_binds.length() {
    let b = trim_trailing_slash(eff_policy.extra_ro_binds[bi])
    if b.length() > 0 {
      bwrap_args.push("--ro-bind"); bwrap_args.push(b); bwrap_args.push(b)
    }
    bi = bi + 1
  }
  bwrap_args.push("--remount-ro"); bwrap_args.push("/")
  bwrap_args.push("--setenv"); bwrap_args.push("PATH"); bwrap_args.push(path_env)
  bwrap_args.push("--setenv"); bwrap_args.push("HOME"); bwrap_args.push("/tmp")
  bwrap_args.push("--setenv"); bwrap_args.push("TMPDIR"); bwrap_args.push("/tmp")
  bwrap_args.push("--setenv"); bwrap_args.push("LC_ALL"); bwrap_args.push("C")
  bwrap_args.push("--setenv"); bwrap_args.push("TZ"); bwrap_args.push("UTC")
  bwrap_args.push("--chdir"); bwrap_args.push(slot_path)

  append_prlimit_wrapped_cmd(bwrap_args, eff_policy, use_cgroup, validator_cmd)
  if !use_cgroup {
    return bwrap_args
  }
  let args : Array[String] = [
    "systemd-run", "--user", "--scope", "--collect",
    "--unit=" + val_unit,
    "-p", "MemoryMax=" + eff_policy.memory_max_mb.to_string() + "M",
    "-p", "MemorySwapMax=" + eff_policy.memory_swap_max_mb.to_string() + "M",
    "-p", "TasksMax=" + eff_policy.tasks_max.to_string(),
    "-p", "CPUQuota=" + eff_policy.cpu_quota_pct.to_string() + "%",
    "--",
  ]
  let mut ai = 0
  while ai < bwrap_args.length() {
    args.push(bwrap_args[ai])
    ai = ai + 1
  }
  args
}

///|
/// Build argv to delegate hermetic validation to the `libs/validate/cmd` native CLI (`job` subcommand).
pub fn build_validate_cli_job_args(
  validate_bin : String,
  candidate_dir : String,
  validator_cmd : Array[String],
  timeout_s? : Int = 120,
  memory_mb? : Int = 2048,
  moon_home? : String? = None,
  overlay_candidate? : Bool = true,
) -> Array[String] {
  let args : Array[String] = [
    validate_bin,
    "job",
    "--candidate-dir", candidate_dir,
    "--timeout-s", (if timeout_s < 1 { 1 } else { timeout_s }).to_string(),
    "--memory-mb", (if memory_mb < 64 { 64 } else { memory_mb }).to_string(),
  ]
  if overlay_candidate {
    args.push("--overlay-candidate")
  }
  match moon_home {
    Some(mh) if mh.length() > 0 => {
      args.push("--moon-home")
      args.push(mh)
    }
    _ => ()
  }
  args.push("--")
  let mut i = 0
  while i < validator_cmd.length() {
    args.push(validator_cmd[i])
    i = i + 1
  }
  args
}

///|
fn path_has_dot_segment(path : String) -> Bool {
  let n = path.length()
  let mut start = 0
  let mut i = 0
  while i <= n {
    if i == n || path[i].to_int() == 47 {
      let len = i - start
      if len == 1 && path[start].to_int() == 46 {
        return true
      }
      if len == 2 && path[start].to_int() == 46 && path[start + 1].to_int() == 46 {
        return true
      }
      start = i + 1
    }
    i = i + 1
  }
  false
}

///|
fn paths_overlap(a : String, b : String) -> Bool {
  let ca = trim_trailing_slash(a)
  let cb = trim_trailing_slash(b)
  if ca.length() == 0 || cb.length() == 0 {
    return false
  }
  ca == cb || ca.has_prefix(cb + "/") || cb.has_prefix(ca + "/")
}

///|
/// Validate an operator-requested read-only bind path for cell or validation sandboxes.
/// Rejects relative paths, root `/`, `.`/`..` segments (before normalising), credential paths,
/// `$HOME` itself and any ancestor of `$HOME` (e.g. `/home`, `/`), and any path overlapping
/// the cells `--root` (hub, cells dir, sibling cells), the active cell worktree, or hub directory.
pub fn validate_extra_ro_bind(
  path : String,
  root_dir? : String = "",
  cell_path? : String = "",
  hub_path? : String = "",
  home_dir? : String = "",
) -> Result[String, CellError] {
  if path.length() == 0 || !path.has_prefix("/") {
    return Err(InvalidPath("ro-bind path must be absolute: " + path))
  }
  if path_has_dot_segment(path) {
    return Err(InvalidPath("ro-bind path must not contain '.' or '..' segments: " + path))
  }
  let clean = trim_trailing_slash(path)
  if clean.length() == 0 || clean == "/" {
    return Err(InvalidPath("ro-bind forbids mounting root '/'"))
  }
  if is_forbidden_credential_mount(clean) {
    return Err(InvalidPath("ro-bind forbids credential mount: " + clean))
  }
  let clean_home = trim_trailing_slash(home_dir)
  if clean_home.length() > 0 &&
    (clean == clean_home || clean_home.has_prefix(clean + "/")) {
    return Err(InvalidPath("ro-bind forbids mounting HOME or an ancestor of HOME: " + clean))
  }
  if root_dir.length() > 0 && paths_overlap(clean, root_dir) {
    return Err(InvalidPath("ro-bind overlaps cells root: " + clean))
  }
  if cell_path.length() > 0 && paths_overlap(clean, cell_path) {
    return Err(InvalidPath("ro-bind overlaps cell worktree: " + clean))
  }
  if hub_path.length() > 0 && paths_overlap(clean, hub_path) {
    return Err(InvalidPath("ro-bind overlaps hub directory: " + clean))
  }
  Ok(clean)
}

///|
fn is_forbidden_credential_mount(path : String) -> Bool {
  let forbidden = [
    "/.ssh", "/.aws", "/.config", "/.claude.json", "/.codex", "/.gnupg",
    "/.netrc", "/.kube", "/etc/shadow", "/run/user/",
  ]
  let mut i = 0
  while i < forbidden.length() {
    if contains_substring(path, forbidden[i]) {
      return true
    }
    i = i + 1
  }
  false
}

///|
fn is_forbidden_secret_env_key(key : String) -> Bool {
  let buf = StringBuilder()
  let mut i = 0
  while i < key.length() {
    let c = key[i].to_int()
    if c >= 97 && c <= 122 {
      buf.write_char((c - 32).unsafe_to_char())
    } else {
      buf.write_char(c.unsafe_to_char())
    }
    i = i + 1
  }
  let upper = buf.to_string()
  let forbidden = [
    "SECRET", "TOKEN", "PASSWORD", "PASSWD", "CREDENTIAL", "API_KEY", "AWS_",
    "SSH_", "ANTHROPIC_", "OPENAI_", "GH_", "GITHUB_", "GOOGLE_",
    "SELUNE_ATTESTATION_KEY", "SELUNE_TRUSTED_WRITERS", "SELUNE_TRUST_CONFIG",
  ]
  let mut j = 0
  while j < forbidden.length() {
    if contains_substring(upper, forbidden[j]) {
      return true
    }
    j = j + 1
  }
  false
}

///|
/// Audit a cell or validation sandbox argv (either direct `bwrap` or `systemd-run ... -- bwrap ...`)
/// to enforce `--unshare-all`, `--unshare-net`, `--die-with-parent`, `--clearenv`, `--remount-ro /`,
/// `LC_ALL=C`, `TZ=UTC`, and zero credential mounts or secret env variables (aligned with `libs/validate`).
pub fn verify_sandbox_argv_hermetic(argv : Array[String]) -> Result[Unit, CellError] {
  let mut bwrap_idx = -1
  let mut i = 0
  while i < argv.length() {
    if argv[i] == "bwrap" {
      bwrap_idx = i
      break
    }
    i = i + 1
  }
  if bwrap_idx < 0 {
    return Err(InvalidPath("sandbox argv missing bwrap entrypoint"))
  }
  let mut has_unshare_all = false
  let mut has_unshare_net = false
  let mut has_die = false
  let mut has_clearenv = false
  let mut has_remount_ro = false
  let mut has_lc_all = false
  let mut has_tz = false
  let mut k = bwrap_idx + 1
  while k < argv.length() {
    let tok = argv[k]
    if tok == "--" {
      break
    }
    if tok == "--unshare-all" { has_unshare_all = true }
    if tok == "--unshare-net" { has_unshare_net = true }
    if tok == "--share-net" {
      return Err(InvalidPath("sandbox argv forbids --share-net"))
    }
    if tok == "--die-with-parent" { has_die = true }
    if tok == "--clearenv" { has_clearenv = true }
    if tok == "--remount-ro" && k + 1 < argv.length() && argv[k + 1] == "/" {
      has_remount_ro = true
    }
    if tok == "--setenv" && k + 2 < argv.length() {
      let ek = argv[k + 1]
      let ev = argv[k + 2]
      if is_forbidden_secret_env_key(ek) {
        return Err(InvalidPath("sandbox argv forbids secret env key: " + ek))
      }
      if ek == "LC_ALL" && ev == "C" { has_lc_all = true }
      if ek == "TZ" && ev == "UTC" { has_tz = true }
    }
    if (tok == "--bind" || tok == "--ro-bind" || tok == "--bind-try" || tok == "--ro-bind-try") && k + 1 < argv.length() {
      let mp = argv[k + 1]
      if mp == "/" || path_has_dot_segment(mp) {
        return Err(InvalidPath("sandbox argv forbids unsafe mount path: " + mp))
      }
      if is_forbidden_credential_mount(mp) {
        return Err(InvalidPath("sandbox argv forbids credential mount: " + mp))
      }
    }
    k = k + 1
  }
  if !has_unshare_all {
    return Err(InvalidPath("sandbox argv missing --unshare-all"))
  }
  if !has_unshare_net {
    return Err(InvalidPath("sandbox argv missing --unshare-net"))
  }
  if !has_die {
    return Err(InvalidPath("sandbox argv missing --die-with-parent"))
  }
  if !has_clearenv {
    return Err(InvalidPath("sandbox argv missing --clearenv"))
  }
  if !has_remount_ro {
    return Err(InvalidPath("sandbox argv missing --remount-ro /"))
  }
  if !has_lc_all {
    return Err(InvalidPath("sandbox argv missing LC_ALL=C"))
  }
  if !has_tz {
    return Err(InvalidPath("sandbox argv missing TZ=UTC"))
  }
  Ok(())
}

///|
/// Generate the operator-owned `hooks/reference-transaction` defense-in-depth hook script (Sec 5, p.6).
pub fn reference_transaction_hook_script() -> String {
  "#!/usr/bin/env bash\n" +
  "set -euo pipefail\n" +
  "STATE=\"${1:-}\"\n" +
  "if [ \"$STATE\" != \"prepared\" ]; then\n" +
  "  exit 0\n" +
  "fi\n" +
  "ROLE=\"${CELL_ROLE:-agent}\"\n" +
  "while read -r OLD NEW REF; do\n" +
  "  case \"$REF\" in\n" +
  "    HEAD|ORIG_HEAD|AUTO_MERGE|worktrees/*/HEAD|worktrees/*/ORIG_HEAD|worktrees/*/AUTO_MERGE)\n" +
  "      ;;\n" +
  "    refs/heads/main)\n" +
  "      if [ \"$ROLE\" != \"queue\" ]; then\n" +
  "        echo \"reference-transaction veto: role=$ROLE cannot modify $REF\" >&2\n" +
  "        exit 1\n" +
  "      fi\n" +
  "      ;;\n" +
  "    refs/candidates/*)\n" +
  "      if [ \"$ROLE\" != \"supervisor\" ] && [ \"$ROLE\" != \"queue\" ] && [ \"$ROLE\" != \"collector\" ]; then\n" +
  "        echo \"reference-transaction veto: role=$ROLE cannot modify $REF\" >&2\n" +
  "        exit 1\n" +
  "      fi\n" +
  "      ;;\n" +
  "    refs/salvage/*)\n" +
  "      if [ \"$ROLE\" != \"collector\" ]; then\n" +
  "        echo \"reference-transaction veto: role=$ROLE cannot modify $REF\" >&2\n" +
  "        exit 1\n" +
  "      fi\n" +
  "      ;;\n" +
  "    refs/heads/*|refs/tags/*)\n" +
  "      if [ \"$ROLE\" != \"queue\" ] && [ \"$ROLE\" != \"collector\" ]; then\n" +
  "        echo \"reference-transaction veto: role=$ROLE cannot modify $REF\" >&2\n" +
  "        exit 1\n" +
  "      fi\n" +
  "      ;;\n" +
  "    *)\n" +
  "      if [ \"$ROLE\" = \"agent\" ]; then\n" +
  "        echo \"reference-transaction veto: agent cannot modify $REF\" >&2\n" +
  "        exit 1\n" +
  "      fi\n" +
  "      ;;\n" +
  "  esac\n" +
  "done\n" +
  "exit 0\n"
}
