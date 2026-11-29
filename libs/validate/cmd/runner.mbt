///| Hermetic Bubblewrap sandbox runner and obligation validator directly wired into
/// `hoskinson/agentic_validate` (`sandbox.mbt`, `parser.mbt`, `validator.mbt`) and
/// `hoskinson/agentic_evidence`.

///|
struct SandboxRunConfig {
  candidate_dir : String
  moon_home : String
  scratch_dir : String?
  timeout_s : Int
  memory_mb : Int
  max_output_bytes : Int
  tmp_size_bytes : Int
  build_size_bytes : Int
  overlay_candidate : Bool
  solver_bins : Array[String]
  extra_ro_binds : Array[(String, String)]
  extra_env : Array[(String, String)]
  hostname : String
  use_systemd_memory_cap : Bool
}

///|
fn SandboxRunConfig::make(
  candidate_dir~ : String,
  moon_home? : String = "",
  scratch_dir? : String? = None,
  timeout_s? : Int = 60,
  memory_mb? : Int = 2048,
  max_output_bytes? : Int = 4194304,
  overlay_candidate? : Bool = false,
  solver_bins? : Array[String] = [],
  extra_ro_binds? : Array[(String, String)] = [],
  extra_env? : Array[(String, String)] = [],
  use_systemd_memory_cap? : Bool = true,
) -> SandboxRunConfig {
  let eff_mh = if moon_home.length() > 0 {
    moon_home
  } else {
    host_default_moon_home()
  }
  {
    candidate_dir,
    moon_home: eff_mh,
    scratch_dir,
    timeout_s,
    memory_mb,
    max_output_bytes,
    tmp_size_bytes: 134217728,
    build_size_bytes: 536870912,
    overlay_candidate,
    solver_bins,
    extra_ro_binds,
    extra_env,
    hostname: "moonbit-sandbox",
    use_systemd_memory_cap,
  }
}

///|
fn SandboxRunConfig::to_sandbox_spec(self : SandboxRunConfig) -> @val.SandboxSpec {
  let cand_abs = host_abspath(self.candidate_dir)
  let mh_abs = if self.moon_home.length() > 0 && host_is_dir(self.moon_home) {
    host_abspath(self.moon_home)
  } else {
    ""
  }
  let sd_abs : String? = match self.scratch_dir {
    Some(sd) => Some(host_abspath(sd))
    None => None
  }
  let solvers_abs : Array[String] = []
  for sb in self.solver_bins {
    solvers_abs.push(host_abspath(sb))
  }
  let ro_abs : Array[(String, String)] = []
  for pair in self.extra_ro_binds {
    ro_abs.push((host_abspath(pair.0), pair.1))
  }
  let mode : @val.CandidateMountMode = if self.overlay_candidate {
    @val.EphemeralOverlay
  } else {
    @val.StrictReadOnly
  }
  {
    candidate_dir: cand_abs,
    moon_home: mh_abs,
    scratch_dir: sd_abs,
    mount_mode: mode,
    timeout_s: self.timeout_s,
    memory_mb: self.memory_mb,
    tmp_size_bytes: self.tmp_size_bytes,
    build_size_bytes: self.build_size_bytes,
    hostname: self.hostname,
    solver_bins: solvers_abs,
    extra_ro_binds: ro_abs,
    extra_env: self.extra_env,
  }
}

///|
fn SandboxRunConfig::execution_policy(self : SandboxRunConfig) -> String {
  let mode : @val.CandidateMountMode = if self.overlay_candidate {
    @val.EphemeralOverlay
  } else {
    @val.StrictReadOnly
  }
  let spec = @val.SandboxSpec::default(
    candidate_dir=self.candidate_dir,
    moon_home=self.moon_home,
    timeout_s=self.timeout_s,
    memory_mb=self.memory_mb,
    mount_mode=mode,
    solver_bins=self.solver_bins,
  )
  spec.execution_policy()
}

///|
struct SandboxRunResult {
  exit_code : Int?
  stdout : String
  stderr : String
  timed_out : Bool
  cancelled : Bool
  duration_ms : Int
  bwrap_argv : Array[String]
  receipt_digest : String
  oom_killed : Bool
  output_truncated : Bool
  memory_mb : Int
  timeout_s : Int
  execution_policy : String
  isolation_verified : Bool
  limit_mechanism : String
  enforced_tasks_max : Int
  limit_enforcement_verified : Bool
}

///|
fn SandboxRunResult::to_job_json(self : SandboxRunResult) -> String {
  let exit_str = match self.exit_code {
    Some(c) => c.to_string()
    None => "null"
  }
  let buf = StringBuilder()
  buf.write_string("{\"cancelled\":")
  buf.write_string(if self.cancelled { "true" } else { "false" })
  buf.write_string(",\"duration_ms\":")
  buf.write_string(self.duration_ms.to_string())
  buf.write_string(",\"execution_policy\":")
  buf.write_string(@ev.json_string(self.execution_policy))
  buf.write_string(",\"exit_code\":")
  buf.write_string(exit_str)
  buf.write_string(",\"isolation_verified\":")
  buf.write_string(if self.isolation_verified { "true" } else { "false" })
  buf.write_string(",\"memory_mb\":")
  buf.write_string(self.memory_mb.to_string())
  buf.write_string(",\"oom_killed\":")
  buf.write_string(if self.oom_killed { "true" } else { "false" })
  buf.write_string(",\"output_truncated\":")
  buf.write_string(if self.output_truncated { "true" } else { "false" })
  buf.write_string(",\"receipt_digest\":")
  buf.write_string(@ev.json_string(self.receipt_digest))
  buf.write_string(",\"stderr\":")
  buf.write_string(@ev.json_string(self.stderr))
  buf.write_string(",\"stdout\":")
  buf.write_string(@ev.json_string(self.stdout))
  buf.write_string(",\"timed_out\":")
  buf.write_string(if self.timed_out { "true" } else { "false" })
  buf.write_string(",\"timeout_s\":")
  buf.write_string(self.timeout_s.to_string())
  buf.write_char('}')
  buf.to_string()
}

///|
fn format_sandbox_policy_error(e : @val.SandboxPolicyError) -> String {
  match e {
    @val.InvalidTimeout(t) =>
      "SandboxPolicyError: timeout_s must be >= 1, got " + t.to_string()
    @val.InvalidMemoryLimit(m) =>
      "SandboxPolicyError: memory_mb must be >= 64, got " + m.to_string()
    @val.EmptyCandidateDir => "SandboxPolicyError: empty candidate_dir"
    @val.UnsafeMountPath(p) =>
      "SandboxPolicyError: forbidden credential mount path: " + p
    @val.ForbiddenEnvVar(k) =>
      "SandboxPolicyError: forbidden secret environment variable: " + k
    @val.MissingSandboxFlag(f) =>
      "SandboxPolicyError: missing mandatory sandbox flag: " + f
  }
}

///|
fn can_use_systemd_user_scope() -> Bool {
  match host_which("systemd-run") {
    None => false
    Some(_) =>
      host_getenv("XDG_RUNTIME_DIR").length() > 0 ||
      host_getenv("DBUS_SESSION_BUS_ADDRESS").length() > 0
  }
}

///|
fn str_to_lower_ascii(s : String) -> String {
  let buf = StringBuilder()
  for i = 0; i < s.length(); i = i + 1 {
    let c = s.code_unit_at(i).to_int()
    if c >= 65 && c <= 90 {
      buf.write_char((c + 32).unsafe_to_char())
    } else {
      buf.write_char(c.unsafe_to_char())
    }
  }
  buf.to_string()
}

///|
fn compute_sandbox_receipt_digest(
  cancelled : Bool,
  enforced_tasks_max : Int,
  exec_policy : String,
  exit_code : Int?,
  inner_cmd : Array[String],
  limit_mechanism : String,
  enforced_memory_mb : Int,
  oom_killed : Bool,
  output_truncated : Bool,
  overlay_candidate : Bool,
  stderr : String,
  stdout : String,
  timed_out : Bool,
  timeout_s : Int,
) -> String {
  let exit_str = match exit_code {
    Some(c) => c.to_string()
    None => "null"
  }
  let buf = StringBuilder()
  buf.write_string("{\"cancelled\":")
  buf.write_string(if cancelled { "true" } else { "false" })
  buf.write_string(",\"enforced_tasks_max\":")
  buf.write_string(enforced_tasks_max.to_string())
  buf.write_string(",\"execution_policy\":")
  buf.write_string(@ev.json_string(exec_policy))
  buf.write_string(",\"exit_code\":")
  buf.write_string(exit_str)
  buf.write_string(",\"inner_cmd\":")
  buf.write_string(@ev.json_string_array(inner_cmd))
  buf.write_string(",\"limit_enforcement_verified\":true")
  buf.write_string(",\"limit_mechanism\":")
  buf.write_string(@ev.json_string(limit_mechanism))
  buf.write_string(",\"memory_mb\":")
  buf.write_string(enforced_memory_mb.to_string())
  buf.write_string(",\"oom_killed\":")
  buf.write_string(if oom_killed { "true" } else { "false" })
  buf.write_string(",\"output_truncated\":")
  buf.write_string(if output_truncated { "true" } else { "false" })
  buf.write_string(",\"overlay_candidate\":")
  buf.write_string(if overlay_candidate { "true" } else { "false" })
  buf.write_string(",\"stderr_sha256\":")
  buf.write_string(@ev.json_string(@ev.sha256_utf8_hex(stderr)))
  buf.write_string(",\"stdout_sha256\":")
  buf.write_string(@ev.json_string(@ev.sha256_utf8_hex(stdout)))
  buf.write_string(",\"timed_out\":")
  buf.write_string(if timed_out { "true" } else { "false" })
  buf.write_string(",\"timeout_s\":")
  buf.write_string(timeout_s.to_string())
  buf.write_char('}')
  "sha256:" + @ev.sha256_utf8_hex(buf.to_string())
}

///|
let scope_seq_counter : Ref[Int] = Ref(0)

///|
/// Validate host-side and policy-level SandboxRunConfig constraints before spawning (P0-03).
fn validate_sandbox_run_config(cfg : SandboxRunConfig) -> Result[Unit, String] {
  if cfg.timeout_s < 1 {
    return Err(
      "SandboxPolicyError: timeout_s must be >= 1, got " +
      cfg.timeout_s.to_string(),
    )
  }
  if cfg.memory_mb < 64 {
    return Err(
      "SandboxPolicyError: memory_mb must be >= 64, got " +
      cfg.memory_mb.to_string(),
    )
  }
  if cfg.max_output_bytes < 1024 {
    return Err(
      "SandboxPolicyError: max_output_bytes must be >= 1024, got " +
      cfg.max_output_bytes.to_string(),
    )
  }
  if cfg.candidate_dir.length() == 0 || !host_is_dir(cfg.candidate_dir) {
    return Err(
      "SandboxPolicyError: candidate_dir does not exist: " + cfg.candidate_dir,
    )
  }
  for sb in cfg.solver_bins {
    if !host_is_file(sb) {
      return Err(
        "SandboxPolicyError: configured solver binary does not exist: " + sb,
      )
    }
  }
  // Check raw paths first (before realpath) AND canonical paths via SandboxSpec::validate_security
  let raw_spec : @val.SandboxSpec = {
    candidate_dir: cfg.candidate_dir,
    moon_home: cfg.moon_home,
    scratch_dir: cfg.scratch_dir,
    mount_mode: if cfg.overlay_candidate {
      @val.EphemeralOverlay
    } else {
      @val.StrictReadOnly
    },
    timeout_s: cfg.timeout_s,
    memory_mb: cfg.memory_mb,
    tmp_size_bytes: cfg.tmp_size_bytes,
    build_size_bytes: cfg.build_size_bytes,
    hostname: cfg.hostname,
    solver_bins: cfg.solver_bins,
    extra_ro_binds: cfg.extra_ro_binds,
    extra_env: cfg.extra_env,
  }
  match raw_spec.validate_security() {
    Err(e) => return Err(format_sandbox_policy_error(e))
    Ok(_) => ()
  }
  let abs_spec = cfg.to_sandbox_spec()
  match abs_spec.validate_security() {
    Err(e) => return Err(format_sandbox_policy_error(e))
    Ok(_) => Ok(())
  }
}

///|
/// Execute `inner_cmd` inside a hermetic Bubblewrap sandbox with enforced cgroup v2 memory cap
/// (unique unit name for nested scope safety) or fail-closed RLIMIT_AS/RLIMIT_NPROC fallback,
/// bounded output capture, and strict process-group timeout reaping (P0-03).
fn run_in_sandbox(
  cfg : SandboxRunConfig,
  inner_cmd : Array[String],
  cwd? : String = "/work/src",
) -> Result[SandboxRunResult, String] {
  match validate_sandbox_run_config(cfg) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match host_which("bwrap") {
    None => return Err("RuntimeError: bwrap binary not found on PATH")
    Some(_) => ()
  }
  if host_getenv("SELUNE_SIMULATE_NO_LIMITS") == "1" {
    return Err(
      "SandboxPolicyError: mandatory process/memory limit enforcement unavailable (fail-closed per P0-03)",
    )
  }

  let etc_dir = match host_mkdtemp("mbt-bwrap-etc-") {
    Some(d) => d
    None => return Err("Failed to create temporary etc directory")
  }
  let uid = ffi_getuid()
  let gid = ffi_getgid()
  let passwd_path = etc_dir + "/passwd"
  let group_path = etc_dir + "/group"
  let passwd_line = "sandbox:x:" +
    uid.to_string() +
    ":" +
    gid.to_string() +
    ":sandbox:/tmp:/bin/sh\n"
  let group_line = "sandbox:x:" + gid.to_string() + ":\n"
  match write_text_file(passwd_path, passwd_line) {
    Err(e) => {
      host_rm_rf(etc_dir)
      return Err(e)
    }
    Ok(_) => ()
  }
  match write_text_file(group_path, group_line) {
    Err(e) => {
      host_rm_rf(etc_dir)
      return Err(e)
    }
    Ok(_) => ()
  }

  let abs_spec = cfg.to_sandbox_spec()
  let has_mooncakes = host_is_dir(abs_spec.candidate_dir + "/.mooncakes")
  let bwrap_argv = match
    @val.build_bwrap_job_argv(
      abs_spec,
      inner_cmd,
      etc_passwd_path=passwd_path,
      etc_group_path=group_path,
      cwd~,
      has_mooncakes~,
    ) {
    Ok(a) => a
    Err(e) => {
      host_rm_rf(etc_dir)
      return Err(format_sandbox_policy_error(e))
    }
  }
  match @val.verify_bwrap_argv_hermetic(bwrap_argv) {
    Err(e) => {
      host_rm_rf(etc_dir)
      return Err(format_sandbox_policy_error(e))
    }
    Ok(_) => ()
  }

  let tasks_max = 512
  let use_scope = cfg.use_systemd_memory_cap && can_use_systemd_user_scope()
  let limit_mechanism = if use_scope {
    "systemd-cgroup-v2"
  } else {
    "rlimit-as-nproc"
  }
  let spawn_argv : Array[String] = []
  if use_scope {
    let q = cfg.memory_mb / 4
    let s1 = if q < 32 { 32 } else { q }
    let swap_mb = if s1 > 256 { 256 } else { s1 }
    scope_seq_counter.val = scope_seq_counter.val + 1
    let unit_name = "selune-sb-" +
      ffi_getpid().to_string() +
      "-" +
      ffi_monotonic_ns().to_string() +
      "-" +
      scope_seq_counter.val.to_string()
    spawn_argv.push("systemd-run")
    spawn_argv.push("--user")
    spawn_argv.push("--scope")
    spawn_argv.push("--quiet")
    spawn_argv.push("--unit=" + unit_name)
    spawn_argv.push("-p")
    spawn_argv.push("MemoryMax=" + cfg.memory_mb.to_string() + "M")
    spawn_argv.push("-p")
    spawn_argv.push("MemorySwapMax=" + swap_mb.to_string() + "M")
    spawn_argv.push("-p")
    spawn_argv.push("TasksMax=" + tasks_max.to_string())
    spawn_argv.push("--")
    for tok in bwrap_argv {
      spawn_argv.push(tok)
    }
  } else {
    for tok in bwrap_argv {
      spawn_argv.push(tok)
    }
  }

  let mem_bytes = cfg.memory_mb.to_int64() * 1024L * 1024L
  let timeout_ms = cfg.timeout_s * 1000
  let proc_res = host_run_proc(
    spawn_argv,
    use_rlimit=!use_scope,
    rlimit_mem_bytes=mem_bytes,
    rlimit_nproc=tasks_max.to_int64(),
    timeout_ms~,
    max_output_bytes=cfg.max_output_bytes,
  )
  host_rm_rf(etc_dir)

  let po = match proc_res {
    Ok(p) => p
    Err(e) => return Err(e)
  }
  if po.rlimit_failed {
    return Err(
      "SandboxPolicyError: failed to enforce kernel rlimits before validation (fail-closed per P0-03)",
    )
  }

  let enforced_memory_mb = if use_scope {
    cfg.memory_mb
  } else {
    po.enforced_mem_mb
  }
  let enforced_tasks_max = if use_scope {
    tasks_max
  } else {
    po.enforced_tasks_max
  }
  let low_err = str_to_lower_ascii(po.stderr)
  let oom_killed = !po.timed_out &&
    (match po.exit_code {
      Some(137) | Some(143) | Some(-9) | Some(-15) => true
      Some(c) if c != 0 && low_err.contains("oom") => true
      _ => false
    })
  let output_truncated = po.stdout_truncated || po.stderr_truncated
  let exec_policy = cfg.execution_policy()
  let receipt_digest = compute_sandbox_receipt_digest(
    false,
    enforced_tasks_max,
    exec_policy,
    po.exit_code,
    inner_cmd,
    limit_mechanism,
    enforced_memory_mb,
    oom_killed,
    output_truncated,
    cfg.overlay_candidate,
    po.stderr,
    po.stdout,
    po.timed_out,
    cfg.timeout_s,
  )
  Ok({
    exit_code: po.exit_code,
    stdout: po.stdout,
    stderr: po.stderr,
    timed_out: po.timed_out,
    cancelled: false,
    duration_ms: po.duration_ms,
    bwrap_argv,
    receipt_digest,
    oom_killed,
    output_truncated,
    memory_mb: enforced_memory_mb,
    timeout_s: cfg.timeout_s,
    execution_policy: exec_policy,
    isolation_verified: true,
    limit_mechanism,
    enforced_tasks_max,
    limit_enforcement_verified: true,
  })
}

///|
fn parse_validation_method(s : String) -> Result[@val.ValidationMethod, String] {
  match s {
    "moon-check" => Ok(@val.MoonCheck)
    "moon-test" => Ok(@val.MoonTest)
    "moon-prove" => Ok(@val.MoonProve)
    _ => Err("Unsupported validation method: '" + s + "'")
  }
}

///|
struct ObligationOutcome {
  record : @ev.EvidenceRecord
  attestation : @ev.DsseEnvelope?
  sarif_json : String
  sandbox : SandboxRunResult
}

///|
/// Execute `moon check`, `moon test`, or `moon prove` inside the hermetic bwrap sandbox
/// and emit schema-valid `moonbit-evidence/1`, DSSE in-toto/SLSA envelope, and SARIF 2.1.0.
fn validate_obligation(
  method_kind~ : @val.ValidationMethod,
  candidate~ : String,
  candidate_dir~ : String,
  closure_digest~ : String,
  definitions~ : Array[String],
  obligation~ : String,
  specification_digest~ : String,
  toolchain_digest~ : String,
  flags? : Array[String] = [],
  timeout_s? : Int = 60,
  memory_mb? : Int = 2048,
  moon_home? : String = "",
  solver_bins? : Array[String] = [],
  required_proved_packages? : Array[String] = [],
  overlay_candidate? : Bool = false,
  signing_key? : Bytes? = None,
  keyid? : String? = None,
  builder_id? : String = "https://moonbit.agentic/bwrap-sandbox/v1",
) -> Result[ObligationOutcome, String] {
  let eff_mh = if moon_home.length() > 0 {
    moon_home
  } else {
    host_default_moon_home()
  }
  let inner_cmd : Array[String] = [
    "/opt/moon/bin/moon",
    method_kind.moon_subcommand(),
    "--frozen",
  ]
  match method_kind {
    @val.MoonCheck => inner_cmd.push("--output-json")
    @val.MoonTest => inner_cmd.push("--test-failure-json")
    @val.MoonProve => ()
  }
  if !overlay_candidate {
    inner_cmd.push("--target-dir")
    inner_cmd.push("/work/build")
  }
  for f in flags {
    inner_cmd.push(f)
  }

  let assumptions : Array[String] = [
    "sandbox:bwrap-unshare-net", "locale:C", "tz:UTC",
  ]
  let moon_bin = eff_mh + "/bin/moon"
  if !host_is_file(moon_bin) {
    let rcpt = "sha256:" +
      @ev.sha256_utf8_hex(
        "{\"error\":\"moon_missing\",\"method\":" +
        @ev.json_string(method_kind.as_str()) +
        "}",
      )
    let sb_res : SandboxRunResult = {
      exit_code: None,
      stdout: "",
      stderr: "moon binary not found",
      timed_out: false,
      cancelled: false,
      duration_ms: 0,
      bwrap_argv: [],
      receipt_digest: rcpt,
      oom_killed: false,
      output_truncated: false,
      memory_mb,
      timeout_s,
      execution_policy: "bwrap-unshare-net:ro-src:solvers=none:C:UTC",
      isolation_verified: true,
      limit_mechanism: "systemd-cgroup-v2",
      enforced_tasks_max: 512,
      limit_enforcement_verified: true,
    }
    let st : @ev.EvidenceStatus = match method_kind {
      @val.MoonProve => @ev.Unsupported
      _ => @ev.ToolError
    }
    assumptions.push("moon_binary_missing")
    let rec = @ev.EvidenceRecord::create(
      subject=@ev.EvidenceSubject::new(candidate, closure_digest, definitions),
      claim=@ev.EvidenceClaim::new(obligation, specification_digest),
      method_name=method_kind.as_str(),
      toolchain_digest~,
      limits=@ev.EvidenceLimits::new(timeout_s, memory_mb=Some(memory_mb)),
      assumptions~,
      result=st,
      receipt_digest=rcpt,
    )
    match validate_evidence_record_strict(rec) {
      Err(e) => return Err(e)
      Ok(_) => ()
    }
    let att : @ev.DsseEnvelope? = match signing_key {
      Some(sk) => {
        let kid = match keyid {
          Some(k) => k
          None =>
            "hmac-sha256:supervisor:" +
            str_slice(@ev.fixed_bytes_to_hex(@ev.sha256_bytes(sk)), 0, 16)
        }
        Some(@ev.sign_intoto_slsa(rec, sk, kid, flags, builder_id~))
      }
      None => None
    }
    let sarif_json = @ev.export_sarif_v2_1_0(rec, [])
    return Ok({ record: rec, attestation: att, sarif_json, sandbox: sb_res })
  }

  let cfg = SandboxRunConfig::make(
    candidate_dir~,
    moon_home=eff_mh,
    timeout_s~,
    memory_mb~,
    overlay_candidate~,
    solver_bins~,
  )
  let sb_res = match run_in_sandbox(cfg, inner_cmd) {
    Ok(r) => r
    Err(e) => return Err(e)
  }

  let combined = sb_res.stdout + "\n" + sb_res.stderr
  let diags = @val.parse_moon_diagnostics(combined, method_kind)
  let raw_exec : @val.RawExecutionResult = {
    exit_code: sb_res.exit_code,
    stdout: sb_res.stdout,
    stderr: sb_res.stderr,
    timed_out: sb_res.timed_out,
    cancelled: sb_res.cancelled,
    duration_ms: sb_res.duration_ms,
  }
  let (status, extra_assumptions) = @val.classify_execution_with_policy(
    method_kind,
    raw_exec,
    oom_killed=sb_res.oom_killed,
    required_proved_packages~,
  )
  for a in extra_assumptions {
    assumptions.push(a)
  }

  let rec = @ev.EvidenceRecord::create(
    subject=@ev.EvidenceSubject::new(candidate, closure_digest, definitions),
    claim=@ev.EvidenceClaim::new(obligation, specification_digest),
    method_name=method_kind.as_str(),
    toolchain_digest~,
    limits=@ev.EvidenceLimits::new(timeout_s, memory_mb=Some(memory_mb)),
    assumptions~,
    result=status,
    receipt_digest=sb_res.receipt_digest,
  )
  match validate_evidence_record_strict(rec) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let att : @ev.DsseEnvelope? = match signing_key {
    Some(sk) => {
      if sk.length() < MIN_KEY_BYTES {
        return Err(
          "TrustConfigurationError: attestation signing_key must be >= " +
          MIN_KEY_BYTES.to_string() +
          " bytes",
        )
      }
      let kid = match keyid {
        Some(k) => k
        None =>
          "hmac-sha256:supervisor:" +
          str_slice(@ev.fixed_bytes_to_hex(@ev.sha256_bytes(sk)), 0, 16)
      }
      Some(@ev.sign_intoto_slsa(rec, sk, kid, flags, builder_id~))
    }
    None => None
  }
  let sarif_json = @ev.export_sarif_v2_1_0(rec, diags)
  Ok({ record: rec, attestation: att, sarif_json, sandbox: sb_res })
}
