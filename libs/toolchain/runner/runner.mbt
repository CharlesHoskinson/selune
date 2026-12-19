///|
/// Verified toolchain runner entry points (`hoskinson/agentic_toolchain/runner`)
/// wiring `Q05-04`, `Q05-05`, `Q05-07`, `Q05-08`, `Q05-09`, and `Q14-30` lock
/// enforcement directly onto runner execution, doctor inspection, installation,
/// and machine-integer `moon prove` dispatch.

///|
/// Q05-04: Run doctor verification of installed tool binaries for the active
/// architecture against a resolved lock.
pub fn runner_doctor(
  lock : @tc.ResolvedLock,
  arch : @tc.LockArch,
  probes : Array[@tc.InstalledBinaryProbe],
) -> @tc.DoctorReport {
  @tc.doctor_verify_environment(lock, arch, probes)
}

///|
/// Q05-05 (W1-09 r3): Run a backend tool ONLY after mandatory active-architecture
/// binary SHA-256 verification against the single resolved `lock`. On mismatch,
/// missing pin, or `NEEDS-RUN`, aborts with `ToolError` and never invokes `exec_fn`.
pub fn runner_exec_tool(
  lock : @tc.ResolvedLock,
  arch : @tc.LockArch,
  tool : String,
  binary_path : String,
  args : Array[String],
  exec_fn : (@tc.CommandSpec) -> @tc.LockVerdict,
  cwd? : String,
  env~ : Array[(String, String)] = @tc.reproducible_env(),
) -> @tc.BackendPreExecResult {
  @tc.backend_invoke_mandatory_lock_file(
    Some(lock),
    true,
    arch,
    { tool, binary_path, args, cwd, env },
    exec_fn,
  )
}

///|
/// Q05-05 (W1-09 r3): Execute deterministic `moon check --output-json` (`m0_check` path)
/// ONLY after mandatory active-architecture `moon` binary SHA-256 verification against
/// the single resolved `lock`.
pub fn runner_m0_check(
  lock : @tc.ResolvedLock,
  arch : @tc.LockArch,
  moon_binary_path : String,
  target_dir : String,
  exec_fn : (@tc.CommandSpec) -> @tc.LockVerdict,
  frozen~ : Bool = false,
  deny_warn~ : Bool = true,
) -> @tc.BackendPreExecResult {
  let spec = @tc.cmd_check(
    cwd=target_dir,
    frozen~,
    deny_warn~,
    output_json=true,
  )
  @tc.backend_invoke_mandatory_lock_file(
    Some(lock),
    true,
    arch,
    {
      tool: "moon",
      binary_path: moon_binary_path,
      args: spec.args,
      cwd: spec.cwd,
      env: spec.env,
    },
    exec_fn,
  )
}

///|
/// Q05-07: Enforce CI installation compliance exclusively from the resolved lock.
pub fn runner_verify_ci_install(
  lock : @tc.ResolvedLock,
  arch : @tc.LockArch,
  steps : Array[@tc.InstallPlanStep],
) -> @tc.InstallComplianceReport {
  @tc.verify_ci_install_plan(lock, arch, steps)
}

///|
/// Q05-08: Enforce container build installation compliance exclusively from the resolved lock.
pub fn runner_verify_container_install(
  lock : @tc.ResolvedLock,
  arch : @tc.LockArch,
  steps : Array[@tc.InstallPlanStep],
) -> @tc.InstallComplianceReport {
  @tc.verify_container_install_plan(lock, arch, steps)
}

///|
/// Q05-09: Verify fetched artifact SHA-256 against the active-architecture lock
/// entry FIRST, and write `target_path` ONLY on exact checksum match.
pub fn runner_install_binary(
  lock : @tc.ResolvedLock,
  arch : @tc.LockArch,
  tool : String,
  target_path : String,
  artifact_bytes : Bytes,
) -> @tc.InstallerPrepResult {
  @tc.installer_prepare_binary_file(
    lock,
    arch,
    tool,
    target_path,
    artifact_bytes,
  )
}

///|
/// Q14-30 + Q05-05: Execute `moon prove` with `MOON_PROVE_PRELUDE_OVERRIDE`
/// ONLY after:
/// 1. Deriving `<clean_dir>/moonbit_builtin_prelude.mlw` strictly from `prelude_dir`
///    (and verifying `prelude_file_path` matches if supplied) and verifying its
///    live SHA-256 against `lock.machine_int_prelude_sha256`, AND
/// 2. Verifying the active-architecture `moon` binary SHA-256 on disk via
///    `@tc.backend_invoke_verified_file` before invoking `exec_fn`.
pub fn runner_prove_machine_int(
  lock : @tc.ResolvedLock,
  arch : @tc.LockArch,
  moon_binary_path : String,
  prelude_dir : String,
  exec_fn : (@tc.CommandSpec) -> @tc.LockVerdict,
  prelude_file_path? : String,
  cwd? : String,
  target_dir? : String,
  frozen~ : Bool = false,
  why3_config? : String,
  path? : String,
) -> Result[@tc.BackendPreExecResult, @tc.PreludePinCheckResult] {
  let verified_spec = match prelude_file_path {
    Some(pf) =>
      match
        @tc.cmd_prove_machine_int_verified(
          lock,
          prelude_dir,
          pf,
          cwd?,
          target_dir?,
          frozen~,
          output_json=true,
          why3_config?,
          path?,
        ) {
        Ok(s) => s
        Err(check) => return Err(check)
      }
    None =>
      match
        @tc.cmd_prove_machine_int_for_dir(
          lock,
          prelude_dir,
          cwd?,
          target_dir?,
          frozen~,
          output_json=true,
          why3_config?,
          path?,
        ) {
        Ok(s) => s
        Err(check) => return Err(check)
      }
  }
  Ok(
    @tc.backend_invoke_mandatory_lock_file(
      Some(lock),
      true,
      arch,
      {
        tool: "moon",
        binary_path: moon_binary_path,
        args: verified_spec.args,
        cwd: verified_spec.cwd,
        env: verified_spec.env,
      },
      exec_fn,
    ),
  )
}

///|
/// Q05-05 (W1-09 r3): Resolve core + active lane locks ONCE and run `m0_check`
/// using that single resolved lock. Fails closed (`ToolError`, `executed = false`)
/// on invalid/malformed lock, missing `moon` pin, `NEEDS-RUN`, or hash mismatch.
pub fn runner_resolve_and_m0_check(
  core_path : String,
  core_toml : String,
  lane_files : Array[(String, String)],
  target_lane : String?,
  arch : @tc.LockArch,
  moon_binary_path : String,
  target_dir : String,
  exec_fn : (@tc.CommandSpec) -> @tc.LockVerdict,
  frozen~ : Bool = false,
  deny_warn~ : Bool = true,
) -> @tc.BackendPreExecResult {
  let resolved_opt : @tc.ResolvedLock? = try {
    let core = @tc.parse_core_lock_toml(core_path, core_toml)
    let lanes : Array[@tc.LaneLockFile] = []
    for lf in lane_files {
      lanes.push(@tc.parse_lane_lock_toml(lf.0, lf.1))
    }
    Some(@tc.resolve_core_and_lane_locks(core, lanes, target_lane?))
  } catch {
    _ => None
  }
  match resolved_opt {
    None =>
      @tc.backend_invoke_mandatory_lock_file(
        None,
        false,
        arch,
        {
          tool: "moon",
          binary_path: moon_binary_path,
          args: ["check", "--output-json"],
          cwd: Some(target_dir),
          env: @tc.reproducible_env(),
        },
        exec_fn,
        lock_error_detail="invalid or unresolvable toolchain lock",
      )
    Some(resolved) =>
      runner_m0_check(
        resolved,
        arch,
        moon_binary_path,
        target_dir,
        exec_fn,
        frozen~,
        deny_warn~,
      )
  }
}

///|
/// Q14-30 + Q05-05 (W1-09 r3): Resolve core + active lane locks ONCE and reuse
/// that exact single `ResolvedLock` for BOTH machine-integer prelude verification
/// AND mandatory active-architecture `moon` binary SHA-256 verification.
pub fn runner_resolve_and_prove_machine_int(
  core_path : String,
  core_toml : String,
  lane_files : Array[(String, String)],
  target_lane : String?,
  arch : @tc.LockArch,
  moon_binary_path : String,
  prelude_dir : String,
  exec_fn : (@tc.CommandSpec) -> @tc.LockVerdict,
  prelude_file_path? : String,
  cwd? : String,
  target_dir? : String,
  frozen~ : Bool = false,
  why3_config? : String,
  path? : String,
) -> Result[@tc.BackendPreExecResult, @tc.PreludePinCheckResult] {
  let resolved_opt : @tc.ResolvedLock? = try {
    let core = @tc.parse_core_lock_toml(core_path, core_toml)
    let lanes : Array[@tc.LaneLockFile] = []
    for lf in lane_files {
      lanes.push(@tc.parse_lane_lock_toml(lf.0, lf.1))
    }
    Some(@tc.resolve_core_and_lane_locks(core, lanes, target_lane?))
  } catch {
    _ => None
  }
  match resolved_opt {
    None =>
      Ok(
        @tc.backend_invoke_mandatory_lock_file(
          None,
          false,
          arch,
          {
            tool: "moon",
            binary_path: moon_binary_path,
            args: ["prove", "--output-json"],
            cwd,
            env: @tc.reproducible_env(),
          },
          exec_fn,
          lock_error_detail="invalid or unresolvable toolchain lock",
        ),
      )
    Some(resolved) =>
      runner_prove_machine_int(
        resolved,
        arch,
        moon_binary_path,
        prelude_dir,
        exec_fn,
        prelude_file_path?,
        cwd?,
        target_dir?,
        frozen~,
        why3_config?,
        path?,
      )
  }
}
