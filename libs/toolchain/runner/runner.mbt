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
/// Q05-05: Run a backend tool ONLY after verifying its active-architecture
/// binary SHA-256 on disk against `lock`. On mismatch, missing pin, or `NEEDS-RUN`,
/// aborts with `ToolError` and never invokes `exec_fn`.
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
  @tc.backend_invoke_verified_file(
    lock,
    arch,
    { tool, binary_path, args, cwd, env },
    exec_fn,
  )
}

///|
/// Q05-05: Execute deterministic `moon check --output-json` (`m0_check` path)
/// ONLY after verifying the active-architecture `moon` binary SHA-256 against `lock`.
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
  @tc.run_command_spec_verified(
    lock,
    arch,
    "moon",
    moon_binary_path,
    spec,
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
    @tc.backend_invoke_verified_file(
      lock,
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
