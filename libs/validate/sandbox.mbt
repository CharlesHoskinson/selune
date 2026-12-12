///|
/// Supported MoonBit validation methods executed inside the hermetic sandbox.
#derive(Eq, Debug)
pub(all) enum ValidationMethod {
  MoonCheck
  MoonTest
  MoonProve
}

///|
pub fn ValidationMethod::as_str(self : ValidationMethod) -> String {
  match self {
    MoonCheck => "moon-check"
    MoonTest => "moon-test"
    MoonProve => "moon-prove"
  }
}

///|
pub fn ValidationMethod::moon_subcommand(self : ValidationMethod) -> String {
  match self {
    MoonCheck => "check"
    MoonTest => "test"
    MoonProve => "prove"
  }
}

///|
/// How the candidate worktree is exposed inside Bubblewrap.
/// Both modes guarantee the host candidate worktree is NEVER mutated.
#derive(Eq, Debug)
pub(all) enum CandidateMountMode {
  /// Strict `--ro-bind <candidate> /work/src` + `--tmpfs /work/build` + `--target-dir /work/build`.
  StrictReadOnly
  /// `--overlay-src <candidate> --tmp-overlay /work/src` (writes go to invisible ephemeral tmpfs).
  EphemeralOverlay
}

///|
/// Security policy errors when building or auditing a Bubblewrap sandbox invocation.
#derive(Eq, Debug)
pub(all) enum SandboxPolicyError {
  InvalidTimeout(Int)
  InvalidMemoryLimit(Int)
  EmptyCandidateDir
  UnsafeMountPath(String)
  ForbiddenEnvVar(String)
  MissingSandboxFlag(String)
}

///|
/// Hermetic Bubblewrap sandbox specification (Architecture Sec 8, M3 Gate, P0-03).
#derive(Eq, Debug)
pub(all) struct SandboxSpec {
  candidate_dir : String
  moon_home : String
  scratch_dir : String?
  mount_mode : CandidateMountMode
  timeout_s : Int
  memory_mb : Int
  tmp_size_bytes : Int
  build_size_bytes : Int
  hostname : String
  solver_bins : Array[String]
  extra_ro_binds : Array[(String, String)]
  extra_env : Array[(String, String)]
}

///|
pub fn SandboxSpec::default(
  candidate_dir~ : String,
  moon_home? : String = "",
  timeout_s? : Int = 60,
  memory_mb? : Int = 2048,
  mount_mode? : CandidateMountMode = StrictReadOnly,
  solver_bins? : Array[String] = [],
) -> SandboxSpec {
  {
    candidate_dir,
    moon_home,
    scratch_dir: None,
    mount_mode,
    timeout_s,
    memory_mb,
    tmp_size_bytes: 134217728, // 128 MiB
    build_size_bytes: 536870912, // 512 MiB
    hostname: "moonbit-sandbox",
    solver_bins,
    extra_ro_binds: [],
    extra_env: [],
  }
}

///|
/// Canonical execution policy identifier included in content-addressed CacheKeys (P0-04).
pub fn SandboxSpec::execution_policy(self : SandboxSpec) -> String {
  let mode_str = match self.mount_mode {
    StrictReadOnly => "ro-src"
    EphemeralOverlay => "overlay-src"
  }
  let solvers_tag = if self.solver_bins.length() > 0 {
    "solvers=" + self.solver_bins.length().to_string()
  } else {
    "solvers=none"
  }
  "bwrap-unshare-net:" + mode_str + ":" + solvers_tag + ":C:UTC"
}

///|
fn is_forbidden_credential_path(path : String) -> Bool {
  let forbidden = [
    "/.ssh", "/.aws", "/.config", "/.claude.json", "/.codex", "/.gnupg",
    "/.netrc", "/.kube", "/etc/shadow", "/run/user/",
  ]
  for pat in forbidden {
    if path.contains(pat) {
      return true
    }
  }
  false
}

///|
fn is_forbidden_env_key(key : String) -> Bool {
  let upper = ascii_to_upper(key)
  let forbidden_tokens = [
    "SECRET", "TOKEN", "PASSWORD", "PASSWD", "CREDENTIAL", "API_KEY", "AWS_",
    "SSH_", "ANTHROPIC_", "OPENAI_", "GH_", "GITHUB_", "GOOGLE_",
    "SELUNE_ATTESTATION_KEY", "SELUNE_TRUSTED_WRITERS", "SELUNE_TRUST_CONFIG",
  ]
  for tok in forbidden_tokens {
    if upper.contains(tok) {
      return true
    }
  }
  false
}

///|
fn ascii_to_upper(s : String) -> String {
  let buf = StringBuilder()
  for i = 0; i < s.length(); i = i + 1 {
    let c = s.code_unit_at(i).to_int()
    if c >= 97 && c <= 122 {
      buf.write_char((c - 32).unsafe_to_char())
    } else {
      buf.write_char(c.unsafe_to_char())
    }
  }
  buf.to_string()
}

///|
fn basename_ascii(path : String) -> String {
  let mut last_slash = -1
  for i = 0; i < path.length(); i = i + 1 {
    if path.code_unit_at(i).to_int() == 47 {
      last_slash = i
    }
  }
  let buf = StringBuilder()
  for i = last_slash + 1; i < path.length(); i = i + 1 {
    buf.write_char(path.code_unit_at(i).to_int().unsafe_to_char())
  }
  buf.to_string()
}

///|
/// Enforce security policy on SandboxSpec before generating bwrap argv.
pub fn SandboxSpec::validate_security(
  self : SandboxSpec,
) -> Result[Unit, SandboxPolicyError] {
  if self.timeout_s < 1 {
    return Err(InvalidTimeout(self.timeout_s))
  }
  if self.memory_mb < 64 {
    return Err(InvalidMemoryLimit(self.memory_mb))
  }
  if self.candidate_dir.length() == 0 {
    return Err(EmptyCandidateDir)
  }
  if is_forbidden_credential_path(self.candidate_dir) {
    return Err(UnsafeMountPath(self.candidate_dir))
  }
  match self.scratch_dir {
    Some(sd) =>
      if is_forbidden_credential_path(sd) {
        return Err(UnsafeMountPath(sd))
      }
    None => ()
  }
  for sb in self.solver_bins {
    if is_forbidden_credential_path(sb) {
      return Err(UnsafeMountPath(sb))
    }
  }
  for bind in self.extra_ro_binds {
    let (src, dst) = bind
    if is_forbidden_credential_path(src) || is_forbidden_credential_path(dst) {
      return Err(UnsafeMountPath(src))
    }
  }
  for kv in self.extra_env {
    let (k, _v) = kv
    if is_forbidden_env_key(k) {
      return Err(ForbiddenEnvVar(k))
    }
  }
  Ok(())
}

///|
/// Construct hardened Bubblewrap argv for executing an arbitrary `inner_cmd`
/// with `--unshare-all --unshare-net`, RO moon_home, RO or overlay candidate worktree,
/// optional ephemeral `.mooncakes` overlay (for RO candidate lock safety),
/// tmpfs workdir, stripped env, fixed `LC_ALL=C TZ=UTC`, and zero host credentials.
pub fn build_bwrap_job_argv(
  spec : SandboxSpec,
  inner_cmd : Array[String],
  etc_passwd_path? : String = "/tmp/mbt-sandbox-passwd",
  etc_group_path? : String = "/tmp/mbt-sandbox-group",
  cwd? : String = "/work/src",
  has_mooncakes? : Bool = false,
) -> Result[Array[String], SandboxPolicyError] {
  match spec.validate_security() {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let argv : Array[String] = [
    "bwrap",
    "--unshare-all",
    "--unshare-net",
    "--die-with-parent",
    "--new-session",
    "--hostname",
    spec.hostname,
    "--ro-bind",
    "/usr",
    "/usr",
    "--symlink",
    "usr/bin",
    "/bin",
    "--symlink",
    "usr/sbin",
    "/sbin",
    "--symlink",
    "usr/lib",
    "/lib",
    "--ro-bind-try",
    "/lib64",
    "/lib64",
    "--dir",
    "/etc",
    "--ro-bind",
    "/etc/ld.so.cache",
    "/etc/ld.so.cache",
    "--ro-bind",
    etc_passwd_path,
    "/etc/passwd",
    "--ro-bind",
    etc_group_path,
    "/etc/group",
    "--proc",
    "/proc",
    "--dev",
    "/dev",
    "--size",
    spec.tmp_size_bytes.to_string(),
    "--tmpfs",
    "/tmp",
    "--perms",
    "0555",
    "--tmpfs",
    "/home",
    "--perms",
    "0555",
    "--tmpfs",
    "/var",
    "--perms",
    "0555",
    "--tmpfs",
    "/run",
    "--dir",
    "/opt",
    "--dir",
    "/work",
  ]

  if spec.moon_home.length() > 0 {
    argv.push("--ro-bind")
    argv.push(spec.moon_home)
    argv.push("/opt/moon")
  }

  if spec.solver_bins.length() > 0 {
    argv.push("--dir")
    argv.push("/opt/solvers")
    for sb in spec.solver_bins {
      let base = basename_ascii(sb)
      if base.length() > 0 {
        argv.push("--ro-bind")
        argv.push(sb)
        argv.push("/opt/solvers/" + base)
      }
    }
  }

  match spec.mount_mode {
    StrictReadOnly => {
      argv.push("--ro-bind")
      argv.push(spec.candidate_dir)
      argv.push("/work/src")
      if has_mooncakes {
        let mc = if spec.candidate_dir.has_suffix("/") {
          spec.candidate_dir + ".mooncakes"
        } else {
          spec.candidate_dir + "/.mooncakes"
        }
        argv.push("--overlay-src")
        argv.push(mc)
        argv.push("--tmp-overlay")
        argv.push("/work/src/.mooncakes")
      }
    }
    EphemeralOverlay => {
      argv.push("--overlay-src")
      argv.push(spec.candidate_dir)
      argv.push("--tmp-overlay")
      argv.push("/work/src")
    }
  }

  argv.push("--size")
  argv.push(spec.build_size_bytes.to_string())
  argv.push("--tmpfs")
  argv.push("/work/build")

  match spec.scratch_dir {
    Some(sd) => {
      argv.push("--bind")
      argv.push(sd)
      argv.push("/work/scratch")
    }
    None => ()
  }

  for bind in spec.extra_ro_binds {
    let (src, dst) = bind
    argv.push("--ro-bind")
    argv.push(src)
    argv.push(dst)
  }

  argv.push("--remount-ro")
  argv.push("/")
  argv.push("--chdir")
  argv.push(cwd)

  let path_val = if spec.solver_bins.length() > 0 {
    "/opt/moon/bin:/opt/solvers:/usr/bin:/bin"
  } else {
    "/opt/moon/bin:/usr/bin:/bin"
  }

  // Strip host env completely and set deterministic minimal environment
  argv.push("--clearenv")
  let env_map : Map[String, String] = Map([
    ("HOME", "/tmp"),
    ("LC_ALL", "C"),
    ("MOON_HOME", "/opt/moon"),
    ("PATH", path_val),
    ("TMPDIR", "/tmp"),
    ("TZ", "UTC"),
  ])
  for kv in spec.extra_env {
    let (k, v) = kv
    env_map[k] = v
  }
  let keys : Array[String] = []
  env_map.each(fn(k, _v) { keys.push(k) })
  keys.sort()
  for k in keys {
    match env_map.get(k) {
      Some(v) => {
        argv.push("--setenv")
        argv.push(k)
        argv.push(v)
      }
      None => ()
    }
  }

  argv.push("--")
  for tok in inner_cmd {
    argv.push(tok)
  }
  match verify_bwrap_argv_hermetic(argv) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  Ok(argv)
}

///|
/// Construct hardened Bubblewrap argv for executing `moon check`, `moon test`, or `moon prove`
/// with `--unshare-all --unshare-net`, RO moon_home, RO candidate worktree, tmpfs workdir,
/// stripped env, fixed `LC_ALL=C TZ=UTC`, and zero host credentials.
pub fn build_bwrap_argv(
  spec : SandboxSpec,
  method_kind : ValidationMethod,
  flags : Array[String],
  etc_passwd_path? : String = "/tmp/mbt-sandbox-passwd",
  etc_group_path? : String = "/tmp/mbt-sandbox-group",
  has_mooncakes? : Bool = false,
) -> Result[Array[String], SandboxPolicyError] {
  // The in-sandbox `/opt/moon` mount point only exists when the caller binds a
  // real host toolchain root to it. An empty `moon_home` would emit an argv
  // whose `/opt/moon/bin/moon` can never exec, so fail closed here instead.
  if spec.moon_home.length() == 0 {
    return Err(MissingSandboxFlag("moon_home"))
  }
  let inner_cmd : Array[String] = [
    "/opt/moon/bin/moon",
    method_kind.moon_subcommand(),
    "--frozen",
  ]
  match method_kind {
    MoonCheck => inner_cmd.push("--output-json")
    MoonTest => inner_cmd.push("--test-failure-json")
    // P1-08: moon prove --output-json suppresses the goal count summary on success;
    // omit --output-json so stdout always includes named packages & `N goals proved`.
    MoonProve => ()
  }
  if spec.mount_mode == StrictReadOnly {
    inner_cmd.push("--target-dir")
    inner_cmd.push("/work/build")
  }
  for fl in flags {
    inner_cmd.push(fl)
  }
  build_bwrap_job_argv(
    spec,
    inner_cmd,
    etc_passwd_path~,
    etc_group_path~,
    cwd="/work/src",
    has_mooncakes~,
  )
}

///|
fn argv_contains(argv : Array[String], tok : String) -> Bool {
  for a in argv {
    if a == tok {
      return true
    }
  }
  false
}

///|
fn argv_has_pair(argv : Array[String], k : String, v : String) -> Bool {
  for i = 0; i + 1 < argv.length(); i = i + 1 {
    if argv[i] == k && argv[i + 1] == v {
      return true
    }
  }
  false
}

///|
fn argv_has_triple(
  argv : Array[String],
  a : String,
  b : String,
  c : String,
) -> Bool {
  for i = 0; i + 2 < argv.length(); i = i + 1 {
    if argv[i] == a && argv[i + 1] == b && argv[i + 2] == c {
      return true
    }
  }
  false
}

///|
/// Security auditor verifying that any bwrap command enforces network isolation,
/// stripped env, LC_ALL=C, TZ=UTC, read-only root, and zero credential binds.
pub fn verify_bwrap_argv_hermetic(
  argv : Array[String],
) -> Result[Unit, SandboxPolicyError] {
  if argv.length() == 0 || argv[0] != "bwrap" {
    return Err(MissingSandboxFlag("bwrap"))
  }
  if !argv_contains(argv, "--unshare-net") {
    return Err(MissingSandboxFlag("--unshare-net"))
  }
  if argv_contains(argv, "--share-net") {
    return Err(MissingSandboxFlag("forbid:--share-net"))
  }
  if !argv_contains(argv, "--clearenv") {
    return Err(MissingSandboxFlag("--clearenv"))
  }
  if !argv_has_pair(argv, "--remount-ro", "/") {
    return Err(MissingSandboxFlag("--remount-ro /"))
  }
  if !argv_has_pair(argv, "--tmpfs", "/home") {
    return Err(MissingSandboxFlag("--tmpfs /home"))
  }
  if !argv_has_triple(argv, "--setenv", "LC_ALL", "C") {
    return Err(MissingSandboxFlag("LC_ALL=C"))
  }
  if !argv_has_triple(argv, "--setenv", "TZ", "UTC") {
    return Err(MissingSandboxFlag("TZ=UTC"))
  }
  for i = 0; i < argv.length(); i = i + 1 {
    let a = argv[i]
    if a == "--" {
      break
    }
    if (
        a == "--bind" ||
        a == "--ro-bind" ||
        a == "--bind-try" ||
        a == "--ro-bind-try"
      ) &&
      i + 1 < argv.length() {
      if is_forbidden_credential_path(argv[i + 1]) {
        return Err(UnsafeMountPath(argv[i + 1]))
      }
    }
    if a == "--setenv" && i + 1 < argv.length() {
      if is_forbidden_env_key(argv[i + 1]) {
        return Err(ForbiddenEnvVar(argv[i + 1]))
      }
    }
  }
  Ok(())
}
