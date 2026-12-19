///|
/// Silverfire v1.0.0 Q05-04..Q05-09 & Q14-30 Verification Gates:
/// - Q05-04: Doctor per-architecture binary SHA-256 verification (rejects version-only match).
/// - Q05-05: Backend pre-execution binary SHA-256 verification (aborts with `tool-error`).
/// - Q05-06: Release gate `NEEDS-RUN` rejection for executed tools (permits on unused tools).
/// - Q05-07: CI workflow installation compliance from resolved lock only.
/// - Q05-08: Container build installation compliance from resolved lock only.
/// - Q05-09: Installer SHA-256 checksum verification before writing target prefix.
/// - Q14-30: `moon prove` machine-integer prelude (`prelude_proof_machine_int`) SHA-256 pin validator.
///
/// Directly calls proved dual-prelude kernels in `hoskinson/agentic_toolchain/proofs` (`@proofs`).

///|
/// Probe input for `doctor` inspecting one installed tool binary (Q05-04).
#derive(Debug, Eq)
pub(all) struct InstalledBinaryProbe {
  tool : String
  reported_version : String
  binary_bytes : Bytes?
  binary_path : String?
}

///|
/// Per-tool inspection outcome emitted by `doctor` (Q05-04).
#derive(Debug, Eq)
pub(all) struct DoctorToolCheck {
  tool : String
  arch : LockArch
  verdict : LockVerdict
  expected_sha256 : String?
  actual_sha256 : String?
  version_matched : Bool
  detail : String
}

///|
/// Aggregate environment inspection report emitted by `doctor` (Q05-04).
#derive(Debug, Eq)
pub(all) struct DoctorReport {
  arch : LockArch
  toolchain_digest : String
  verdict : LockVerdict
  checks : Array[DoctorToolCheck]
}

///|
/// Backend tool invocation request requiring pre-exec SHA-256 verification (Q05-05).
#derive(Debug, Eq)
pub(all) struct BackendExecRequest {
  tool : String
  binary_path : String
  args : Array[String]
  cwd : String?
  env : Array[(String, String)]
}

///|
/// Outcome of backend pre-execution binary SHA-256 verification and invocation (Q05-05).
#derive(Debug, Eq)
pub(all) struct BackendPreExecResult {
  tool : String
  arch : LockArch
  verdict : LockVerdict
  verified_sha256 : String?
  command : CommandSpec?
  executed : Bool
  detail : String
}

///|
/// Single finding emitted during release-gate `NEEDS-RUN` evaluation (Q05-06).
#derive(Debug, Eq)
pub(all) struct ReleaseGateFinding {
  tool : String
  arch : LockArch
  verdict : LockVerdict
  detail : String
}

///|
/// Aggregate release-gate lock evaluation report (Q05-06).
#derive(Debug, Eq)
pub(all) struct ReleaseGateReport {
  arch : LockArch
  toolchain_digest : String
  verdict : LockVerdict
  executed_tools : Array[String]
  findings : Array[ReleaseGateFinding]
}

///|
/// One installation step in a CI workflow or container build plan (Q05-07, Q05-08).
#derive(Debug, Eq)
pub(all) struct InstallPlanStep {
  tool : String
  source : String
  declared_sha256 : String?
  pinned_from_lock : Bool
}

///|
/// Finding from CI or container build lock compliance verification (Q05-07, Q05-08).
#derive(Debug, Eq)
pub(all) struct InstallComplianceFinding {
  tool : String
  verdict : LockVerdict
  detail : String
}

///|
/// Aggregate compliance report for CI workflow or container build installation.
#derive(Debug, Eq)
pub(all) struct InstallComplianceReport {
  context : String
  arch : LockArch
  toolchain_digest : String
  verdict : LockVerdict
  findings : Array[InstallComplianceFinding]
}

///|
/// Result of preparing a fetched tool binary for installation into a target prefix (Q05-09).
#derive(Debug, Eq)
pub(all) struct InstallerPrepResult {
  tool : String
  arch : LockArch
  target_path : String
  verdict : LockVerdict
  expected_sha256 : String?
  actual_sha256 : String
  wrote_target : Bool
  detail : String
}

///|
/// Outcome of `Q14-30` `moon prove` machine-integer prelude SHA-256 pin verification.
#derive(Debug, Eq)
pub(all) struct PreludePinCheckResult {
  prelude_path : String
  verdict : LockVerdict
  expected_sha256 : String?
  actual_sha256 : String?
  moon_prove_allowed : Bool
  detail : String
}

///|
fn read_bytes_fail_closed(path : String) -> Bytes? {
  try Some(@fs.read_file_to_bytes(path)) catch {
    _ => None
  }
}

///|
fn check_sha_matches(
  pin_state : PinDigestState,
  actual_sha : String?,
) -> Bool {
  match (pin_state, actual_sha) {
    (ConcreteSha256(expected), Some(actual)) =>
      constant_time_hex_eq(expected, actual)
    _ => false
  }
}

///|
/// Q05-04: Doctor verification of a single tool binary (pure bytes).
/// Rejects version-only match when binary SHA-256 differs, missing arch pin,
/// `NEEDS-RUN`, unsupported architecture, or missing binary.
pub fn doctor_verify_tool_bytes(
  lock : ResolvedLock,
  arch : LockArch,
  tool : String,
  reported_version : String,
  binary_bytes : Bytes?,
) -> DoctorToolCheck {
  let actual_sha = match binary_bytes {
    Some(b) => Some(sha256_bytes_hex(b))
    None => None
  }
  match lock.find_tool(tool) {
    None => {
      let code = @proofs.q05_doctor_binary_gate(
        arch.to_code(),
        0,
        binary_bytes is Some(_),
        false,
        false,
      )
      {
        tool,
        arch,
        verdict: lock_verdict_from_code(code),
        expected_sha256: None,
        actual_sha256: actual_sha,
        version_matched: false,
        detail: "tool not found in resolved lock: " + tool,
      }
    }
    Some(pin_entry) => {
      let expected_opt = pin_entry.pins.pin_for_arch(arch)
      let pin_state = classify_pin_digest(expected_opt)
      let version_matched = !pin_entry.version.is_empty() &&
        reported_version == pin_entry.version
      let sha_matches = check_sha_matches(pin_state, actual_sha)
      let code = @proofs.q05_doctor_binary_gate(
        arch.to_code(),
        pin_state.to_code(),
        binary_bytes is Some(_),
        version_matched,
        sha_matches,
      )
      let verdict = lock_verdict_from_code(code)
      let detail = if verdict == Passed {
        "verified binary sha256 for " + arch.canonical_name()
      } else if arch.to_code() == 0 {
        "unsupported architecture: " + arch.canonical_name()
      } else if pin_state == Missing {
        "missing binary sha256 pin for arch " + arch.canonical_name()
      } else if pin_state == NeedsRun {
        "tool carries NEEDS-RUN pin for arch " + arch.canonical_name()
      } else if pin_state.to_code() == 2 {
        "malformed binary sha256 pin for arch " + arch.canonical_name()
      } else if binary_bytes is None {
        "installed tool binary missing or unreadable"
      } else if version_matched {
        "binary sha256 mismatch despite matching version label '" +
        reported_version +
        "'"
      } else {
        "binary sha256 mismatch for arch " + arch.canonical_name()
      }
      {
        tool,
        arch,
        verdict,
        expected_sha256: expected_opt,
        actual_sha256: actual_sha,
        version_matched,
        detail,
      }
    }
  }
}

///|
/// Q05-04: Doctor verification of a single tool binary on disk.
pub fn doctor_verify_tool_file(
  lock : ResolvedLock,
  arch : LockArch,
  tool : String,
  reported_version : String,
  binary_path : String,
) -> DoctorToolCheck {
  let bytes_opt = read_bytes_fail_closed(binary_path)
  doctor_verify_tool_bytes(lock, arch, tool, reported_version, bytes_opt)
}

///|
/// Q05-04: Inspect the full toolchain environment across all probed binaries.
pub fn doctor_verify_environment(
  lock : ResolvedLock,
  arch : LockArch,
  probes : Array[InstalledBinaryProbe],
) -> DoctorReport {
  let checks : Array[DoctorToolCheck] = []
  let mut all_passed = !probes.is_empty() && arch.to_code() != 0
  for probe in probes {
    let bytes_opt = match probe.binary_bytes {
      Some(b) => Some(b)
      None =>
        match probe.binary_path {
          Some(p) => read_bytes_fail_closed(p)
          None => None
        }
    }
    let check = doctor_verify_tool_bytes(
      lock,
      arch,
      probe.tool,
      probe.reported_version,
      bytes_opt,
    )
    if check.verdict != Passed {
      all_passed = false
    }
    checks.push(check)
  }
  {
    arch,
    toolchain_digest: lock.toolchain_digest,
    verdict: if all_passed { Passed } else { Failed },
    checks,
  }
}

///|
/// Q05-05 (W1-09 fu): Enforce checked-vs-executed path coherence using the
/// proved `@proofs.q05_exec_path_coherent` kernel: rejects empty paths, NUL
/// bytes, and relative `binary_path` values paired with a separate `cwd`.
fn check_exec_path_coherent(binary_path : String, cwd : String?) -> Bool {
  let cwd_differs = match cwd {
    None => false
    Some(c) => !c.is_empty() && c != "."
  }
  @proofs.q05_exec_path_coherent(
    !binary_path.is_empty(),
    !binary_path.contains("\u0000"),
    binary_path.has_prefix("/"),
    cwd_differs,
  )
}

///|
/// Q05-05: Backend pre-execution per-architecture binary SHA-256 verification (pure bytes).
/// Returns `Passed` + verified `CommandSpec` iff binary SHA-256 matches the resolved lock
/// for `arch`; otherwise returns `ToolError` and blocks execution (`command = None`).
pub fn backend_preexec_verify_bytes(
  lock : ResolvedLock,
  arch : LockArch,
  req : BackendExecRequest,
  binary_bytes : Bytes?,
  reported_version? : String,
) -> BackendPreExecResult {
  let path_coherent = check_exec_path_coherent(req.binary_path, req.cwd)
  let actual_sha = match binary_bytes {
    Some(b) => Some(sha256_bytes_hex(b))
    None => None
  }
  match lock.find_tool(req.tool) {
    None => {
      let code = @proofs.q05_backend_preexec_gate(
        arch.to_code(),
        0,
        path_coherent && (binary_bytes is Some(_)),
        false,
        false,
      )
      {
        tool: req.tool,
        arch,
        verdict: lock_verdict_from_code(code),
        verified_sha256: None,
        command: None,
        executed: false,
        detail: "backend aborted: tool not present in resolved lock: " +
        req.tool,
      }
    }
    Some(pin_entry) => {
      let expected_opt = pin_entry.pins.pin_for_arch(arch)
      let pin_state = classify_pin_digest(expected_opt)
      let ver_matches = match reported_version {
        Some(v) => !pin_entry.version.is_empty() && v == pin_entry.version
        None => false
      }
      let sha_matches = check_sha_matches(pin_state, actual_sha)
      let code = @proofs.q05_backend_preexec_gate(
        arch.to_code(),
        pin_state.to_code(),
        path_coherent && (binary_bytes is Some(_)),
        ver_matches,
        sha_matches,
      )
      let verdict = lock_verdict_from_code(code)
      if verdict == Passed {
        let cmd : CommandSpec = {
          program: req.binary_path,
          args: req.args,
          cwd: req.cwd,
          env: req.env,
        }
        {
          tool: req.tool,
          arch,
          verdict: Passed,
          verified_sha256: actual_sha,
          command: Some(cmd),
          executed: false,
          detail: "pre-exec binary sha256 verified for " + arch.canonical_name(),
        }
      } else {
        let detail = if !path_coherent {
          "backend aborted: binary path must be canonical absolute when executing with separate cwd: " +
          req.binary_path
        } else if arch.to_code() == 0 {
          "backend aborted: unsupported architecture " + arch.canonical_name()
        } else if pin_state == Missing {
          "backend aborted: missing binary sha256 pin for " +
          arch.canonical_name()
        } else if pin_state == NeedsRun {
          "backend aborted: tool carries NEEDS-RUN pin for " +
          arch.canonical_name()
        } else if binary_bytes is None {
          "backend aborted: binary missing or unreadable at " + req.binary_path
        } else {
          "backend aborted: binary sha256 mismatch for " +
          req.tool +
          " (" +
          arch.canonical_name() +
          ")"
        }
        {
          tool: req.tool,
          arch,
          verdict,
          verified_sha256: None,
          command: None,
          executed: false,
          detail,
        }
      }
    }
  }
}

///|
/// Q05-05: Backend pre-execution binary SHA-256 verification against a real file on disk.
pub fn backend_preexec_verify_file(
  lock : ResolvedLock,
  arch : LockArch,
  req : BackendExecRequest,
) -> BackendPreExecResult {
  let bytes_opt = if check_exec_path_coherent(req.binary_path, req.cwd) {
    read_bytes_fail_closed(req.binary_path)
  } else {
    None
  }
  backend_preexec_verify_bytes(lock, arch, req, bytes_opt)
}

///|
/// Q05-05: Verify tool binary SHA-256 FIRST, then execute `runner(cmd)` ONLY if verified.
/// On hash mismatch or missing pin, aborts WITHOUT calling `runner` and reports `ToolError`.
pub fn backend_invoke_verified(
  lock : ResolvedLock,
  arch : LockArch,
  req : BackendExecRequest,
  binary_bytes : Bytes?,
  runner : (CommandSpec) -> LockVerdict,
) -> BackendPreExecResult {
  let pre = backend_preexec_verify_bytes(lock, arch, req, binary_bytes)
  match (pre.verdict, pre.command) {
    (Passed, Some(cmd)) => {
      let run_verdict = runner(cmd)
      {
        tool: pre.tool,
        arch: pre.arch,
        verdict: run_verdict,
        verified_sha256: pre.verified_sha256,
        command: Some(cmd),
        executed: true,
        detail: pre.detail,
      }
    }
    _ => pre
  }
}

///|
/// Q05-05: Disk-backed verified backend invocation (hashes `req.binary_path` before launching `runner`).
pub fn backend_invoke_verified_file(
  lock : ResolvedLock,
  arch : LockArch,
  req : BackendExecRequest,
  runner : (CommandSpec) -> LockVerdict,
) -> BackendPreExecResult {
  let bytes_opt = if check_exec_path_coherent(req.binary_path, req.cwd) {
    read_bytes_fail_closed(req.binary_path)
  } else {
    None
  }
  backend_invoke_verified(lock, arch, req, bytes_opt, runner)
}

///|
/// Q05-05 (W1-09 r3): Mandatory default active-architecture binary SHA-256
/// verification backed by the proved `@proofs.q05_mandatory_exec_single_lock_gate`
/// kernel. Rejects missing/invalid lock (`lock_opt = None`), non-reused lock
/// (`single_lock_reused = false`), missing tool pin, `NEEDS-RUN`, unsupported
/// architecture, non-coherent relative binary path with separate `cwd`,
/// missing binary, or hash mismatch with `ToolError` (`command = None`).
pub fn backend_preexec_verify_mandatory_lock(
  lock_opt : ResolvedLock?,
  single_lock_reused : Bool,
  arch : LockArch,
  req : BackendExecRequest,
  binary_bytes : Bytes?,
  lock_error_detail? : String,
) -> BackendPreExecResult {
  let path_coherent = check_exec_path_coherent(req.binary_path, req.cwd)
  match lock_opt {
    None => {
      let code = @proofs.q05_mandatory_exec_single_lock_gate(
        false,
        false,
        arch.to_code(),
        0,
        path_coherent && (binary_bytes is Some(_)),
        false,
      )
      let detail = match lock_error_detail {
        Some(m) => "backend aborted: " + m
        None => "backend aborted: missing or invalid toolchain lock"
      }
      {
        tool: req.tool,
        arch,
        verdict: lock_verdict_from_code(code),
        verified_sha256: None,
        command: None,
        executed: false,
        detail,
      }
    }
    Some(lock) => {
      let actual_sha = match binary_bytes {
        Some(b) => Some(sha256_bytes_hex(b))
        None => None
      }
      match lock.find_tool(req.tool) {
        None => {
          let code = @proofs.q05_mandatory_exec_single_lock_gate(
            true,
            single_lock_reused,
            arch.to_code(),
            0,
            path_coherent && (binary_bytes is Some(_)),
            false,
          )
          {
            tool: req.tool,
            arch,
            verdict: lock_verdict_from_code(code),
            verified_sha256: None,
            command: None,
            executed: false,
            detail: "backend aborted: required active-arch pin missing in resolved lock for tool '" +
            req.tool +
            "'",
          }
        }
        Some(pin_entry) => {
          let expected_opt = pin_entry.pins.pin_for_arch(arch)
          let pin_state = classify_pin_digest(expected_opt)
          let sha_matches = check_sha_matches(pin_state, actual_sha)
          let code = @proofs.q05_mandatory_exec_single_lock_gate(
            true,
            single_lock_reused,
            arch.to_code(),
            pin_state.to_code(),
            path_coherent && (binary_bytes is Some(_)),
            sha_matches,
          )
          let verdict = lock_verdict_from_code(code)
          if verdict == Passed {
            let cmd : CommandSpec = {
              program: req.binary_path,
              args: req.args,
              cwd: req.cwd,
              env: req.env,
            }
            {
              tool: req.tool,
              arch,
              verdict: Passed,
              verified_sha256: actual_sha,
              command: Some(cmd),
              executed: false,
              detail: "pre-exec binary sha256 verified via single resolved lock for " +
              arch.canonical_name(),
            }
          } else {
            let detail = if !single_lock_reused {
              "backend aborted: execution must reuse the single resolved lock"
            } else if !path_coherent {
              match lock_error_detail {
                Some(m) => "backend aborted: " + m
                None =>
                  "backend aborted: binary path must be canonical absolute when executing with separate cwd: " +
                  req.binary_path
              }
            } else if arch.to_code() == 0 {
              "backend aborted: unsupported architecture " +
              arch.canonical_name()
            } else if pin_state == Missing {
              "backend aborted: missing binary sha256 pin for " +
              req.tool +
              " (" +
              arch.canonical_name() +
              ")"
            } else if pin_state == NeedsRun {
              "backend aborted: tool carries NEEDS-RUN pin for " +
              req.tool +
              " (" +
              arch.canonical_name() +
              ")"
            } else if binary_bytes is None {
              "backend aborted: binary missing or unreadable at " +
              req.binary_path
            } else {
              "backend aborted: binary sha256 mismatch for " +
              req.tool +
              " (" +
              arch.canonical_name() +
              ")"
            }
            {
              tool: req.tool,
              arch,
              verdict,
              verified_sha256: None,
              command: None,
              executed: false,
              detail,
            }
          }
        }
      }
    }
  }
}

///|
/// Q05-05 (W1-09 r3): Mandatory disk-backed verified execution enforcing single
/// resolved lock reuse and active-architecture binary SHA-256 verification.
/// Never invokes `runner` when lock resolution failed, binary path is relative
/// with a separate `cwd`, tool pin is missing, or binary SHA-256 differs.
pub fn backend_invoke_mandatory_lock_file(
  lock_opt : ResolvedLock?,
  single_lock_reused : Bool,
  arch : LockArch,
  req : BackendExecRequest,
  runner : (CommandSpec) -> LockVerdict,
  lock_error_detail? : String,
) -> BackendPreExecResult {
  let path_coherent = check_exec_path_coherent(req.binary_path, req.cwd)
  let bytes_opt = match lock_opt {
    Some(_) =>
      if path_coherent {
        read_bytes_fail_closed(req.binary_path)
      } else {
        None
      }
    None => None
  }
  let pre = backend_preexec_verify_mandatory_lock(
    lock_opt,
    single_lock_reused,
    arch,
    req,
    bytes_opt,
    lock_error_detail?,
  )
  match (pre.verdict, pre.command) {
    (Passed, Some(cmd)) => {
      let run_verdict = runner(cmd)
      {
        tool: pre.tool,
        arch: pre.arch,
        verdict: run_verdict,
        verified_sha256: pre.verified_sha256,
        command: Some(cmd),
        executed: true,
        detail: pre.detail,
      }
    }
    _ => pre
  }
}

///|
fn array_contains_str(items : Array[String], target : String) -> Bool {
  for x in items {
    if x == target {
      return true
    }
  }
  false
}

///|
/// Q05-06: Evaluate a resolved lock for a release gate.
/// Strictly rejects `NEEDS-RUN` (or missing/malformed pin) for any tool executed
/// by the active release gate, while permitting `NEEDS-RUN` on unused tools.
pub fn evaluate_release_gate_lock(
  lock : ResolvedLock,
  arch : LockArch,
  executed_tools : Array[String],
) -> ReleaseGateReport {
  let findings : Array[ReleaseGateFinding] = []
  let mut all_ok = arch.to_code() != 0 && !executed_tools.is_empty()
  if arch.to_code() == 0 {
    findings.push({
      tool: "<arch>",
      arch,
      verdict: Failed,
      detail: "unsupported release gate architecture: " + arch.canonical_name(),
    })
  }
  if executed_tools.is_empty() {
    findings.push({
      tool: "<gate>",
      arch,
      verdict: Failed,
      detail: "release gate executed tool list cannot be empty",
    })
  }

  // 1. Every tool executed by the active release gate MUST have a concrete SHA-256 pin.
  for tool in executed_tools {
    match lock.find_tool(tool) {
      None => {
        let code = @proofs.q05_release_gate_pin_admissible(
          true,
          arch.to_code(),
          0,
        )
        all_ok = false
        findings.push({
          tool,
          arch,
          verdict: lock_verdict_from_code(code),
          detail: "executed release-gate tool missing from resolved lock",
        })
      }
      Some(entry) => {
        let pin_state = classify_pin_digest(entry.pins.pin_for_arch(arch))
        let code = @proofs.q05_release_gate_pin_admissible(
          true,
          arch.to_code(),
          pin_state.to_code(),
        )
        let v = lock_verdict_from_code(code)
        if v != Passed {
          all_ok = false
          let reason = match pin_state {
            NeedsRun =>
              "release gate rejected NEEDS-RUN pin for executed tool on " +
              arch.canonical_name()
            Missing =>
              "release gate rejected missing pin for executed tool on " +
              arch.canonical_name()
            InvalidFormat(raw) =>
              "release gate rejected malformed pin '" +
              raw +
              "' for executed tool"
            ConcreteSha256(_) => "release gate rejected unsupported arch"
          }
          findings.push({ tool, arch, verdict: v, detail: reason })
        }
      }
    }
  }

  // 2. Unused tools may carry NEEDS-RUN, but malformed syntax still fails closed.
  for entry in lock.tools {
    if array_contains_str(executed_tools, entry.tool) {
      continue
    }
    let pin_state = classify_pin_digest(entry.pins.pin_for_arch(arch))
    let code = @proofs.q05_release_gate_pin_admissible(
      false,
      arch.to_code(),
      pin_state.to_code(),
    )
    let v = lock_verdict_from_code(code)
    if v != Passed {
      all_ok = false
      findings.push({
        tool: entry.tool,
        arch,
        verdict: v,
        detail: "unused tool carries malformed pin syntax for " +
        arch.canonical_name(),
      })
    }
  }

  {
    arch,
    toolchain_digest: lock.toolchain_digest,
    verdict: if all_ok { Passed } else { Failed },
    executed_tools,
    findings,
  }
}

///|
fn verify_install_plan_with_context(
  context : String,
  lock : ResolvedLock,
  arch : LockArch,
  steps : Array[InstallPlanStep],
) -> InstallComplianceReport {
  let findings : Array[InstallComplianceFinding] = []
  let mut all_ok = arch.to_code() != 0 && !steps.is_empty()
  if arch.to_code() == 0 {
    findings.push({
      tool: "<arch>",
      verdict: Failed,
      detail: context + ": unsupported architecture " + arch.canonical_name(),
    })
  }
  if steps.is_empty() {
    findings.push({
      tool: "<plan>",
      verdict: Failed,
      detail: context + ": install plan must contain at least one pinned step",
    })
  }
  for step in steps {
    match lock.find_tool(step.tool) {
      None => {
        let code = @proofs.q05_install_checksum_gate(
          false,
          arch.to_code(),
          0,
          false,
        )
        all_ok = false
        findings.push({
          tool: step.tool,
          verdict: lock_verdict_from_code(code),
          detail: context +
          ": unpinned tool absent from resolved lock (source=" +
          step.source +
          ")",
        })
      }
      Some(entry) => {
        let pin_state = classify_pin_digest(entry.pins.pin_for_arch(arch))
        let sha_matches = check_sha_matches(pin_state, step.declared_sha256)
        let code = @proofs.q05_install_checksum_gate(
          step.pinned_from_lock,
          arch.to_code(),
          pin_state.to_code(),
          sha_matches,
        )
        let v = lock_verdict_from_code(code)
        if v != Passed {
          all_ok = false
          let detail = if !step.pinned_from_lock {
            context +
            ": rejected unpinned upstream install outside resolved lock (source=" +
            step.source +
            ")"
          } else if pin_state == NeedsRun {
            context + ": rejected NEEDS-RUN pin for " + arch.canonical_name()
          } else if pin_state == Missing {
            context + ": missing lock pin for " + arch.canonical_name()
          } else if !sha_matches {
            context +
            ": declared artifact sha256 does not match resolved lock pin"
          } else {
            context + ": install step failed lock compliance gate"
          }
          findings.push({ tool: step.tool, verdict: v, detail })
        }
      }
    }
  }
  {
    context,
    arch,
    toolchain_digest: lock.toolchain_digest,
    verdict: if all_ok { Passed } else { Failed },
    findings,
  }
}

///|
/// Q05-07: Verify that a CI workflow provisions tools exclusively from the
/// resolved lock with exact matching SHA-256 digests and zero unpinned fetches.
pub fn verify_ci_install_plan(
  lock : ResolvedLock,
  arch : LockArch,
  steps : Array[InstallPlanStep],
) -> InstallComplianceReport {
  verify_install_plan_with_context("ci-workflow", lock, arch, steps)
}

///|
/// Q05-08: Verify that a container image build installs verification tools
/// exclusively from the resolved lock with exact matching SHA-256 digests.
pub fn verify_container_install_plan(
  lock : ResolvedLock,
  arch : LockArch,
  steps : Array[InstallPlanStep],
) -> InstallComplianceReport {
  verify_install_plan_with_context("container-build", lock, arch, steps)
}

///|
/// Q05-09: Verify a fetched tool artifact's SHA-256 against the resolved lock
/// entry before installing (pure verification, does not touch disk).
pub fn installer_verify_artifact_bytes(
  lock : ResolvedLock,
  arch : LockArch,
  tool : String,
  target_path : String,
  artifact_bytes : Bytes,
) -> InstallerPrepResult {
  let actual_sha = sha256_bytes_hex(artifact_bytes)
  match lock.find_tool(tool) {
    None => {
      let code = @proofs.q05_install_checksum_gate(
        false,
        arch.to_code(),
        0,
        false,
      )
      {
        tool,
        arch,
        target_path,
        verdict: lock_verdict_from_code(code),
        expected_sha256: None,
        actual_sha256: actual_sha,
        wrote_target: false,
        detail: "installer refused: tool not present in resolved lock: " + tool,
      }
    }
    Some(entry) => {
      let expected_opt = entry.pins.pin_for_arch(arch)
      let pin_state = classify_pin_digest(expected_opt)
      let sha_matches = check_sha_matches(pin_state, Some(actual_sha))
      let code = @proofs.q05_install_checksum_gate(
        true,
        arch.to_code(),
        pin_state.to_code(),
        sha_matches,
      )
      let verdict = lock_verdict_from_code(code)
      let detail = if verdict == Passed {
        "installer verified sha256 checksum for " + arch.canonical_name()
      } else if pin_state == NeedsRun {
        "installer refused: NEEDS-RUN pin for " + arch.canonical_name()
      } else if pin_state == Missing {
        "installer refused: missing pin for " + arch.canonical_name()
      } else if !sha_matches {
        "installer refused: corrupted artifact sha256 mismatch (target prefix left unchanged)"
      } else {
        "installer refused: invalid arch or malformed pin"
      }
      {
        tool,
        arch,
        target_path,
        verdict,
        expected_sha256: expected_opt,
        actual_sha256: actual_sha,
        wrote_target: false,
        detail,
      }
    }
  }
}

///|
/// Q05-09: Verify fetched artifact SHA-256 FIRST; write into `target_path` ONLY
/// when checksum matches the resolved lock entry. On mismatch, leaves `target_path`
/// completely unchanged and returns `Failed` (`wrote_target = false`).
pub fn installer_prepare_binary_file(
  lock : ResolvedLock,
  arch : LockArch,
  tool : String,
  target_path : String,
  artifact_bytes : Bytes,
) -> InstallerPrepResult {
  let check = installer_verify_artifact_bytes(
    lock,
    arch,
    tool,
    target_path,
    artifact_bytes,
  )
  if check.verdict != Passed {
    return check
  }
  try {
    @fs.write_bytes_to_file(target_path, artifact_bytes)
    {
      tool: check.tool,
      arch: check.arch,
      target_path: check.target_path,
      verdict: Passed,
      expected_sha256: check.expected_sha256,
      actual_sha256: check.actual_sha256,
      wrote_target: true,
      detail: check.detail,
    }
  } catch {
    @fs.IOError(msg) =>
      {
        tool: check.tool,
        arch: check.arch,
        target_path: check.target_path,
        verdict: Failed,
        expected_sha256: check.expected_sha256,
        actual_sha256: check.actual_sha256,
        wrote_target: false,
        detail: "installer write failed: " + msg,
      }
  }
}

///|
/// Strictly normalize a POSIX path for prelude directory/file verification (`Q14-30`).
/// Rejects empty paths, NUL bytes, backslashes, and any `..` traversal segment.
fn normalize_clean_posix_path(raw : String) -> String? {
  let trimmed = raw.trim().to_owned()
  if trimmed.is_empty() {
    return None
  }
  for ch in trimmed {
    let cp = ch.to_int()
    if cp == 0 || cp == 92 {
      // Reject NUL byte and backslash.
      return None
    }
  }
  let is_abs = trimmed.has_prefix("/")
  let parts : Array[String] = []
  for seg_v in trimmed.split("/") {
    let seg = seg_v.to_owned()
    if seg.is_empty() || seg == "." {
      continue
    }
    if seg == ".." {
      return None
    }
    parts.push(seg)
  }
  if is_abs {
    if parts.is_empty() {
      Some("/")
    } else {
      Some("/" + parts.join("/"))
    }
  } else if parts.is_empty() {
    None
  } else {
    Some(parts.join("/"))
  }
}

///|
/// Q14-30: Normalize a `MOON_PROVE_PRELUDE_OVERRIDE` directory path, rejecting
/// empty paths, NUL bytes, backslashes, and `..` path traversal.
pub fn normalize_clean_prelude_dir(prelude_dir : String) -> String? {
  normalize_clean_posix_path(prelude_dir)
}

///|
/// Q14-30: Derive the canonical machine-integer prelude file path strictly
/// from the exact normalized `prelude_dir` exported to `MOON_PROVE_PRELUDE_OVERRIDE`:
/// `<clean_dir>/moonbit_builtin_prelude.mlw`.
pub fn derive_machine_int_prelude_file(prelude_dir : String) -> String? {
  match normalize_clean_prelude_dir(prelude_dir) {
    None => None
    Some(clean_dir) =>
      if clean_dir == "/" {
        Some("/" + machine_int_prelude_filename)
      } else {
        Some(clean_dir + "/" + machine_int_prelude_filename)
      }
  }
}

///|
fn prelude_path_has_canonical_filename(clean_file : String) -> Bool {
  clean_file == machine_int_prelude_filename ||
  clean_file.has_suffix("/" + machine_int_prelude_filename)
}

///|
/// Q14-30: Verify the `moon prove` machine-integer prelude (`prelude_proof_machine_int`)
/// bytes against the SHA-256 pin recorded in the toolchain lock.
/// Rejects tampered bytes, missing prelude, missing pin, or `NEEDS-RUN` and
/// sets `moon_prove_allowed = false`.
pub fn verify_machine_int_prelude_bytes(
  pinned_sha256 : String?,
  prelude_path : String,
  prelude_bytes : Bytes?,
) -> PreludePinCheckResult {
  let pin_state = classify_pin_digest(pinned_sha256)
  let actual_sha = match prelude_bytes {
    Some(b) => Some(sha256_bytes_hex(b))
    None => None
  }
  let sha_matches = check_sha_matches(pin_state, actual_sha)
  let code = @proofs.q14_prelude_pin_gate(
    pin_state.to_code(),
    prelude_bytes is Some(_),
    sha_matches,
  )
  let verdict = lock_verdict_from_code(code)
  let allowed = verdict == Passed
  let detail = if allowed {
    "verified prelude_proof_machine_int sha256 pin"
  } else if pin_state == Missing {
    "blocked moon prove: toolchain lock missing prelude_proof_machine_int sha256 pin"
  } else if pin_state == NeedsRun {
    "blocked moon prove: prelude_proof_machine_int pin is NEEDS-RUN"
  } else if pin_state.to_code() == 2 {
    "blocked moon prove: malformed prelude_proof_machine_int sha256 pin"
  } else if prelude_bytes is None {
    "blocked moon prove: prelude file missing or unreadable at " + prelude_path
  } else {
    "blocked moon prove: prelude_proof_machine_int sha256 mismatch (tampered prelude bytes)"
  }
  {
    prelude_path,
    verdict,
    expected_sha256: pinned_sha256,
    actual_sha256: actual_sha,
    moon_prove_allowed: allowed,
    detail,
  }
}

///|
/// Q14-30: Verify the real machine-integer prelude file on disk against `pinned_sha256`.
pub fn verify_machine_int_prelude_file(
  pinned_sha256 : String?,
  prelude_path : String,
) -> PreludePinCheckResult {
  match normalize_clean_posix_path(prelude_path) {
    None => {
      let pin_state = classify_pin_digest(pinned_sha256)
      let dir_ok = @proofs.prelude_dir_matches_verified_file(
        false, false, false, false,
      )
      let code = @proofs.q14_prelude_verified_dir_gate(
        pin_state.to_code(),
        dir_ok,
        false,
        false,
      )
      {
        prelude_path,
        verdict: lock_verdict_from_code(code),
        expected_sha256: pinned_sha256,
        actual_sha256: None,
        moon_prove_allowed: false,
        detail: "blocked moon prove: rejected invalid or traversal prelude path '" +
        prelude_path +
        "'",
      }
    }
    Some(clean_path) => {
      let bytes_opt = read_bytes_fail_closed(clean_path)
      verify_machine_int_prelude_bytes(pinned_sha256, clean_path, bytes_opt)
    }
  }
}

///|
/// Q14-30: Verify the machine-integer prelude file strictly derived from `prelude_dir`
/// (`<clean_dir>/moonbit_builtin_prelude.mlw`) against `lock.machine_int_prelude_sha256`.
/// Rejects path traversal, missing pin, `NEEDS-RUN`, missing file, or tampered bytes.
pub fn verify_resolved_lock_prelude_dir(
  lock : ResolvedLock,
  prelude_dir : String,
) -> PreludePinCheckResult {
  let pin_state = classify_pin_digest(lock.machine_int_prelude_sha256)
  match derive_machine_int_prelude_file(prelude_dir) {
    None => {
      let dir_ok = @proofs.prelude_dir_matches_verified_file(
        false, false, false, false,
      )
      let code = @proofs.q14_prelude_verified_dir_gate(
        pin_state.to_code(),
        dir_ok,
        false,
        false,
      )
      {
        prelude_path: prelude_dir,
        verdict: lock_verdict_from_code(code),
        expected_sha256: lock.machine_int_prelude_sha256,
        actual_sha256: None,
        moon_prove_allowed: false,
        detail: "blocked moon prove: invalid or traversal prelude directory '" +
        prelude_dir +
        "'",
      }
    }
    Some(derived_file) => {
      let dir_ok = @proofs.prelude_dir_matches_verified_file(
        true, true, true, true,
      )
      let bytes_opt = read_bytes_fail_closed(derived_file)
      let actual_sha = match bytes_opt {
        Some(b) => Some(sha256_bytes_hex(b))
        None => None
      }
      let sha_matches = check_sha_matches(pin_state, actual_sha)
      let code = @proofs.q14_prelude_verified_dir_gate(
        pin_state.to_code(),
        dir_ok,
        bytes_opt is Some(_),
        sha_matches,
      )
      let verdict = lock_verdict_from_code(code)
      let allowed = verdict == Passed
      let detail = if allowed {
        "verified prelude_proof_machine_int sha256 pin derived from " +
        derived_file
      } else if pin_state == Missing {
        "blocked moon prove: toolchain lock missing machine_int_prelude_sha256 pin"
      } else if pin_state == NeedsRun {
        "blocked moon prove: machine_int_prelude_sha256 pin is NEEDS-RUN"
      } else if pin_state.to_code() == 2 {
        "blocked moon prove: malformed machine_int_prelude_sha256 pin"
      } else if bytes_opt is None {
        "blocked moon prove: derived prelude file missing or unreadable at " +
        derived_file
      } else {
        "blocked moon prove: prelude_proof_machine_int sha256 mismatch at " +
        derived_file
      }
      {
        prelude_path: derived_file,
        verdict,
        expected_sha256: lock.machine_int_prelude_sha256,
        actual_sha256: actual_sha,
        moon_prove_allowed: allowed,
        detail,
      }
    }
  }
}

///|
/// Q14-30: Verify the real machine-integer prelude file on disk against
/// `lock.machine_int_prelude_sha256`, enforcing clean path and canonical
/// filename `moonbit_builtin_prelude.mlw`.
pub fn verify_resolved_lock_prelude_file(
  lock : ResolvedLock,
  prelude_path : String,
) -> PreludePinCheckResult {
  let pin_state = classify_pin_digest(lock.machine_int_prelude_sha256)
  match normalize_clean_posix_path(prelude_path) {
    None => {
      let dir_ok = @proofs.prelude_dir_matches_verified_file(
        false, false, false, false,
      )
      let code = @proofs.q14_prelude_verified_dir_gate(
        pin_state.to_code(),
        dir_ok,
        false,
        false,
      )
      {
        prelude_path,
        verdict: lock_verdict_from_code(code),
        expected_sha256: lock.machine_int_prelude_sha256,
        actual_sha256: None,
        moon_prove_allowed: false,
        detail: "blocked moon prove: rejected invalid or traversal prelude path '" +
        prelude_path +
        "'",
      }
    }
    Some(clean_path) =>
      if !prelude_path_has_canonical_filename(clean_path) {
        let dir_ok = @proofs.prelude_dir_matches_verified_file(
          true, true, false, false,
        )
        let code = @proofs.q14_prelude_verified_dir_gate(
          pin_state.to_code(),
          dir_ok,
          false,
          false,
        )
        {
          prelude_path: clean_path,
          verdict: lock_verdict_from_code(code),
          expected_sha256: lock.machine_int_prelude_sha256,
          actual_sha256: None,
          moon_prove_allowed: false,
          detail: "blocked moon prove: prelude file must be named '" +
          machine_int_prelude_filename +
          "', got '" +
          clean_path +
          "'",
        }
      } else {
        let dir_ok = @proofs.prelude_dir_matches_verified_file(
          true, true, true, true,
        )
        let bytes_opt = read_bytes_fail_closed(clean_path)
        let actual_sha = match bytes_opt {
          Some(b) => Some(sha256_bytes_hex(b))
          None => None
        }
        let sha_matches = check_sha_matches(pin_state, actual_sha)
        let code = @proofs.q14_prelude_verified_dir_gate(
          pin_state.to_code(),
          dir_ok,
          bytes_opt is Some(_),
          sha_matches,
        )
        let verdict = lock_verdict_from_code(code)
        let allowed = verdict == Passed
        let detail = if allowed {
          "verified prelude_proof_machine_int sha256 pin at " + clean_path
        } else if pin_state == Missing {
          "blocked moon prove: toolchain lock missing machine_int_prelude_sha256 pin"
        } else if pin_state == NeedsRun {
          "blocked moon prove: machine_int_prelude_sha256 pin is NEEDS-RUN"
        } else if pin_state.to_code() == 2 {
          "blocked moon prove: malformed machine_int_prelude_sha256 pin"
        } else if bytes_opt is None {
          "blocked moon prove: prelude file missing or unreadable at " +
          clean_path
        } else {
          "blocked moon prove: prelude_proof_machine_int sha256 mismatch at " +
          clean_path
        }
        {
          prelude_path: clean_path,
          verdict,
          expected_sha256: lock.machine_int_prelude_sha256,
          actual_sha256: actual_sha,
          moon_prove_allowed: allowed,
          detail,
        }
      }
  }
}

///|
/// Q14-30: Build a `moon prove` command with `MOON_PROVE_PRELUDE_OVERRIDE` ONLY
/// after deriving `<clean_dir>/moonbit_builtin_prelude.mlw` strictly from the
/// exact normalized `prelude_dir` exported into the environment and verifying
/// that `prelude_file_path` matches that exact derived path and SHA-256 lock pin.
/// Blocks execution (`Err(check)`) on traversal, differing directories, wrong
/// filename, missing lock pin, `NEEDS-RUN`, missing file, or tampered bytes.
pub fn cmd_prove_machine_int_verified(
  lock : ResolvedLock,
  prelude_dir : String,
  prelude_file_path : String,
  cwd? : String,
  target_dir? : String,
  frozen~ : Bool = false,
  output_json~ : Bool = true,
  why3_config? : String,
  path? : String,
) -> Result[CommandSpec, PreludePinCheckResult] {
  let pin_state = classify_pin_digest(lock.machine_int_prelude_sha256)
  let clean_dir = match normalize_clean_prelude_dir(prelude_dir) {
    Some(d) => d
    None => {
      let dir_ok = @proofs.prelude_dir_matches_verified_file(
        false, false, false, false,
      )
      let code = @proofs.q14_prelude_verified_dir_gate(
        pin_state.to_code(),
        dir_ok,
        false,
        false,
      )
      return Err({
        prelude_path: prelude_dir,
        verdict: lock_verdict_from_code(code),
        expected_sha256: lock.machine_int_prelude_sha256,
        actual_sha256: None,
        moon_prove_allowed: false,
        detail: "blocked moon prove: invalid or traversal prelude_dir '" +
        prelude_dir +
        "'",
      })
    }
  }
  let derived_file = match derive_machine_int_prelude_file(clean_dir) {
    Some(f) => f
    None =>
      return Err({
        prelude_path: clean_dir,
        verdict: Failed,
        expected_sha256: lock.machine_int_prelude_sha256,
        actual_sha256: None,
        moon_prove_allowed: false,
        detail: "blocked moon prove: failed deriving prelude file from '" +
        clean_dir +
        "'",
      })
  }
  let clean_file = match normalize_clean_posix_path(prelude_file_path) {
    Some(f) => f
    None => {
      let dir_ok = @proofs.prelude_dir_matches_verified_file(
        true, false, false, false,
      )
      let code = @proofs.q14_prelude_verified_dir_gate(
        pin_state.to_code(),
        dir_ok,
        false,
        false,
      )
      return Err({
        prelude_path: prelude_file_path,
        verdict: lock_verdict_from_code(code),
        expected_sha256: lock.machine_int_prelude_sha256,
        actual_sha256: None,
        moon_prove_allowed: false,
        detail: "blocked moon prove: invalid or traversal prelude_file_path '" +
        prelude_file_path +
        "'",
      })
    }
  }
  let same_derived = clean_file == derived_file
  let dir_binding_ok = @proofs.prelude_dir_matches_verified_file(
    true, true, same_derived, same_derived,
  )
  if !dir_binding_ok {
    let code = @proofs.q14_prelude_verified_dir_gate(
      pin_state.to_code(),
      false,
      false,
      false,
    )
    return Err({
      prelude_path: clean_file,
      verdict: lock_verdict_from_code(code),
      expected_sha256: lock.machine_int_prelude_sha256,
      actual_sha256: None,
      moon_prove_allowed: false,
      detail: "blocked moon prove: prelude_file_path '" +
      clean_file +
      "' differs from derived file '" +
      derived_file +
      "' inside exported prelude_dir '" +
      clean_dir +
      "'",
    })
  }
  // Always hash the file strictly derived from `clean_dir`.
  let check = verify_resolved_lock_prelude_dir(lock, clean_dir)
  if !check.moon_prove_allowed {
    return Err(check)
  }
  let base = cmd_prove(
    cwd?,
    target_dir?,
    frozen~,
    output_json~,
    why3_config?,
    path?,
  )
  let env : Array[(String, String)] = []
  for pair in base.env {
    env.push(pair)
  }
  env.push(("MOON_PROVE_PRELUDE_OVERRIDE", clean_dir))
  Ok({ program: base.program, args: base.args, cwd: base.cwd, env })
}

///|
/// Q14-30: Single-argument directory-derived variant of `cmd_prove_machine_int_verified`.
/// Derives `<clean_dir>/moonbit_builtin_prelude.mlw` directly from `prelude_dir`,
/// verifies its live SHA-256 against `lock.machine_int_prelude_sha256`, and exports
/// the exact verified `clean_dir` as `MOON_PROVE_PRELUDE_OVERRIDE`.
pub fn cmd_prove_machine_int_for_dir(
  lock : ResolvedLock,
  prelude_dir : String,
  cwd? : String,
  target_dir? : String,
  frozen~ : Bool = false,
  output_json~ : Bool = true,
  why3_config? : String,
  path? : String,
) -> Result[CommandSpec, PreludePinCheckResult] {
  let derived_file = match derive_machine_int_prelude_file(prelude_dir) {
    Some(f) => f
    None =>
      return Err(verify_resolved_lock_prelude_dir(lock, prelude_dir))
  }
  cmd_prove_machine_int_verified(
    lock,
    prelude_dir,
    derived_file,
    cwd?,
    target_dir?,
    frozen~,
    output_json~,
    why3_config?,
    path?,
  )
}
