///|
/// Executable positive & negative tests covering Silverfire v1.0.0
/// `Q05-01`..`Q05-09` (Lock Model) and `Q14-30` (Prelude SHA-256 Pin).

///|
fn make_sample_core_and_lanes() -> (
  CoreLockRegistry,
  LaneLockFile,
  LaneLockFile,
  Bytes,
  Bytes,
  Bytes,
) {
  let z3_core_x86_bytes = b"\x7fELF-z3-5.5.0-x86_64-core-bin"
  let z3_core_arm_bytes = b"\x7fELF-z3-5.5.0-aarch64-core-bin"
  let z3_ec_x86_bytes = b"\x7fELF-z3-4.13.4-x86_64-easycrypt-override"
  let cvc5_x86_bytes = b"\x7fELF-cvc5-1.5.0-x86_64-core-bin"

  let z3_core_x86_sha = sha256_bytes_hex(z3_core_x86_bytes)
  let z3_core_arm_sha = sha256_bytes_hex(z3_core_arm_bytes)
  let z3_ec_x86_sha = sha256_bytes_hex(z3_ec_x86_bytes)
  let cvc5_x86_sha = sha256_bytes_hex(cvc5_x86_bytes)

  let lane_ec_prefix =
    #|[lane]
    #|name = "easycrypt"
    #|referenced_tools = ["cvc5"]
    #|
    #|[override.z3]
    #|version = "4.13.4"
    #|binary_sha256_linux_x86_64 = "
  let lane_ec_body = lane_ec_prefix + z3_ec_x86_sha + "\"\n"
  let lane_ec_sha = sha256_utf8_hex(lane_ec_body)

  let lane_lean_body =
    #|[lane]
    #|name = "lean"
    #|referenced_tools = ["z3", "cvc5"]
    #|
  let lane_lean_sha = sha256_utf8_hex(lane_lean_body)

  let core : CoreLockRegistry = {
    lock_path: "toolchain.lock",
    lock_sha256: sha256_utf8_hex("core-lock-fixture-v1"),
    supported_arches: [LinuxX86_64, LinuxAarch64],
    tools: [
      {
        tool: "z3",
        version: "5.5.0",
        pins: { x86_64: Some(z3_core_x86_sha), aarch64: Some(z3_core_arm_sha) },
        artifact_url: Some("https://example.invalid/z3-5.5.0"),
      },
      {
        tool: "cvc5",
        version: "1.5.0",
        pins: { x86_64: Some(cvc5_x86_sha), aarch64: Some("NEEDS-RUN") },
        artifact_url: Some("https://example.invalid/cvc5-1.5.0"),
      },
      {
        tool: "easycrypt",
        version: "2026.10",
        pins: { x86_64: Some("NEEDS-RUN"), aarch64: Some("NEEDS-RUN") },
        artifact_url: None,
      },
    ],
    lane_bindings: [
      {
        lane: "easycrypt",
        path: "lanes/easycrypt.lock",
        sha256: lane_ec_sha,
      },
      { lane: "lean", path: "lanes/lean.lock", sha256: lane_lean_sha },
    ],
    scoped_overrides: [
      {
        lane: "easycrypt",
        tool: "z3",
        version: "4.13.4",
        pins: { x86_64: Some(z3_ec_x86_sha), aarch64: None },
        reason: "EasyCrypt 2026.10 compatibility pin",
      },
    ],
    machine_int_prelude_sha256: Some(pinned_machine_int_prelude_sha256),
    declared_readers: [],
    reader_conformance: [],
  }

  let lane_ec : LaneLockFile = {
    lane: "easycrypt",
    path: "lanes/easycrypt.lock",
    sha256: lane_ec_sha,
    referenced_tools: ["cvc5"],
    overrides: [
      {
        tool: "z3",
        version: "4.13.4",
        pins: { x86_64: Some(z3_ec_x86_sha), aarch64: None },
      },
    ],
  }
  let lane_lean : LaneLockFile = {
    lane: "lean",
    path: "lanes/lean.lock",
    sha256: lane_lean_sha,
    referenced_tools: ["z3", "cvc5"],
    overrides: [],
  }
  (core, lane_ec, lane_lean, z3_core_x86_bytes, z3_ec_x86_bytes, cvc5_x86_bytes)
}

///|
test "Q05-01: sorted length-prefixed ToolchainDigest is permutation-invariant and mutation-sensitive" {
  let core_entry = lock_file_entry_from_text("toolchain.lock", "[core]\nv=1\n")
  let lane_a = lock_file_entry_from_text("lanes/aa.lock", "[lane]\nname=\"aa\"\n")
  let lane_b = lock_file_entry_from_text("lanes/b.lock", "[lane]\nname=\"b\"\n")

  // Verify UTF-8 lexicographic ordering (NOT shortlex): "lanes/aa.lock" < "lanes/b.lock".
  assert_true(compare_utf8_lex("lanes/aa.lock", "lanes/b.lock") < 0)
  assert_true(compare_utf8_lex("lanes/b.lock", "lanes/aa.lock") > 0)

  // Acceptance: order-independent across input permutations.
  let d_ab = compute_toolchain_digest(core_entry, [lane_a, lane_b])
  let d_ba = compute_toolchain_digest(core_entry, [lane_b, lane_a])
  assert_true(is_valid_toolchain_digest(d_ab))
  assert_eq(d_ab, d_ba)
  assert_true(verify_toolchain_digest(core_entry, [lane_b, lane_a], d_ab))

  // Negative control: mutating 1 byte inside a lane lock changes the digest.
  let lane_b_mutated = lock_file_entry_from_text(
    "lanes/b.lock",
    "[lane]\nname=\"B\"\n",
  )
  let d_mut = compute_toolchain_digest(core_entry, [lane_a, lane_b_mutated])
  assert_not_eq(d_mut, d_ab)
  assert_false(verify_toolchain_digest(core_entry, [lane_a, lane_b_mutated], d_ab))

  // Negative control: length-prefix framing prevents path/delimiter collision.
  let p1 = lock_file_entry_from_text("a:1,b", "payload1")
  let p2 = lock_file_entry_from_text("a", "payload1")
  let d1 = compute_toolchain_digest(core_entry, [p1])
  let d2 = compute_toolchain_digest(core_entry, [p2])
  assert_not_eq(d1, d2)

  // Negative control: duplicate path rejected fail-closed.
  let dup_rejected = try {
    ignore(compute_toolchain_digest(core_entry, [lane_a, lane_a]))
    false
  } catch {
    DuplicateLockPath(_) => true
    _ => false
  }
  assert_true(dup_rejected)
}

///|
test "Q05-02: core lock owns pin registry; unregistered lane tools rejected" {
  let (core, lane_ec, lane_lean, _, _, _) = make_sample_core_and_lanes()

  // Acceptance: un-overridden shared tools in `lean` resolve directly from core registry.
  let resolved_lean = resolve_core_and_lane_locks(
    core,
    [lane_ec, lane_lean],
    target_lane="lean",
  )
  let z3_pin = resolved_lean.find_tool("z3")
  assert_true(z3_pin is Some(_))
  match z3_pin {
    Some(p) => {
      assert_eq(p.version, "5.5.0")
      assert_false(p.overridden)
      assert_eq(p.source_lane, None)
    }
    None => fail("expected z3 pin")
  }
  assert_eq(resolved_lean.lock_entries.length(), 3)

  // Negative control: lane lock declaring an unregistered tool fails closed.
  let rogue_body = "[lane]\nname=\"lean\"\nreferenced_tools=[\"unregistered_solver\"]\n"
  let rogue_sha = sha256_utf8_hex(rogue_body)
  let core_with_rogue_binding : CoreLockRegistry = {
    lock_path: core.lock_path,
    lock_sha256: core.lock_sha256,
    supported_arches: core.supported_arches,
    tools: core.tools,
    lane_bindings: [
      { lane: "lean", path: "lanes/lean.lock", sha256: rogue_sha },
    ],
    scoped_overrides: core.scoped_overrides,
    machine_int_prelude_sha256: core.machine_int_prelude_sha256,
    declared_readers: core.declared_readers,
    reader_conformance: core.reader_conformance,
  }
  let rogue_lane : LaneLockFile = {
    lane: "lean",
    path: "lanes/lean.lock",
    sha256: rogue_sha,
    referenced_tools: ["unregistered_solver"],
    overrides: [],
  }
  let rejected = try {
    ignore(
      resolve_core_and_lane_locks(
        core_with_rogue_binding,
        [rogue_lane],
        target_lane="lean",
      ),
    )
    false
  } catch {
    UnregisteredTool(lane~, tool~) =>
      lane == "lean" && tool == "unregistered_solver"
    _ => false
  }
  assert_true(rejected)
}

///|
test "Q05-03: scoped lane overrides bind recorded pin and reject unrecorded or cross-lane overrides" {
  let (core, lane_ec, lane_lean, _, z3_ec_bytes, _) = make_sample_core_and_lanes()

  // Acceptance: easycrypt lane receives its core-recorded scoped z3 override,
  // and both core + lane locks are included in ToolchainDigest.
  let resolved_ec = resolve_core_and_lane_locks(
    core,
    [lane_ec, lane_lean],
    target_lane="easycrypt",
  )
  match resolved_ec.find_tool("z3") {
    Some(p) => {
      assert_eq(p.version, "4.13.4")
      assert_true(p.overridden)
      assert_eq(p.source_lane, Some("easycrypt"))
      assert_eq(p.pins.x86_64, Some(sha256_bytes_hex(z3_ec_bytes)))
    }
    None => fail("expected z3 pin")
  }
  // Core digest matches permutation across lanes.
  let resolved_ec_rev = resolve_core_and_lane_locks(
    core,
    [lane_lean, lane_ec],
    target_lane="easycrypt",
  )
  assert_eq(resolved_ec.toolchain_digest, resolved_ec_rev.toolchain_digest)

  // Negative control 1: unrecorded custom override for cvc5 is rejected.
  let custom_sha = sha256_bytes_hex(b"rogue-cvc5-binary")
  let unrecorded_lane : LaneLockFile = {
    lane: "easycrypt",
    path: "lanes/easycrypt.lock",
    sha256: lane_ec.sha256,
    referenced_tools: [],
    overrides: [
      {
        tool: "cvc5",
        version: "9.9.9",
        pins: { x86_64: Some(custom_sha), aarch64: None },
      },
    ],
  }
  let unrecorded_rejected = try {
    ignore(
      resolve_core_and_lane_locks(
        core,
        [unrecorded_lane],
        target_lane="easycrypt",
      ),
    )
    false
  } catch {
    UnauthorizedOverride(lane~, tool~, ..) =>
      lane == "easycrypt" && tool == "cvc5"
    _ => false
  }
  assert_true(unrecorded_rejected)

  // Negative control 2: cross-lane leakage (`lean` trying to claim `easycrypt`'s z3 override) rejected.
  let cross_lane : LaneLockFile = {
    lane: "lean",
    path: "lanes/lean.lock",
    sha256: lane_lean.sha256,
    referenced_tools: ["cvc5"],
    overrides: [
      {
        tool: "z3",
        version: "4.13.4",
        pins: { x86_64: Some(sha256_bytes_hex(z3_ec_bytes)), aarch64: None },
      },
    ],
  }
  let cross_rejected = try {
    ignore(
      resolve_core_and_lane_locks(
        core,
        [lane_ec, cross_lane],
        target_lane="lean",
      ),
    )
    false
  } catch {
    CrossLaneLeakage(requested_lane~, recorded_lane~, tool~) =>
      requested_lane == "lean" && recorded_lane == "easycrypt" && tool == "z3"
    _ => false
  }
  assert_true(cross_rejected)

  // Negative control 3: tampered override hash mismatching core-recorded scoped entry rejected.
  let tampered_ov_lane : LaneLockFile = {
    lane: "easycrypt",
    path: "lanes/easycrypt.lock",
    sha256: lane_ec.sha256,
    referenced_tools: [],
    overrides: [
      {
        tool: "z3",
        version: "4.13.4",
        pins: { x86_64: Some(sha256_bytes_hex(b"tampered-z3")), aarch64: None },
      },
    ],
  }
  let tampered_rejected = try {
    ignore(
      resolve_core_and_lane_locks(
        core,
        [tampered_ov_lane],
        target_lane="easycrypt",
      ),
    )
    false
  } catch {
    UnauthorizedOverride(lane~, tool~, ..) =>
      lane == "easycrypt" && tool == "z3"
    _ => false
  }
  assert_true(tampered_rejected)

  // Negative control 4: lane file sha256 mismatch vs core binding rejected.
  let bad_binding_lane : LaneLockFile = {
    lane: "lean",
    path: "lanes/lean.lock",
    sha256: sha256_utf8_hex("tampered-lane-bytes"),
    referenced_tools: ["z3"],
    overrides: [],
  }
  let binding_rejected = try {
    ignore(resolve_core_and_lane_locks(core, [bad_binding_lane]))
    false
  } catch {
    LaneBindingMismatch(lane~, ..) => lane == "lean"
    _ => false
  }
  assert_true(binding_rejected)
}

///|
test "Q05-04: doctor verifies per-arch binary sha256 and rejects version-only match or missing arch pin" {
  let (core, lane_ec, lane_lean, z3_bytes, _, cvc5_bytes) = make_sample_core_and_lanes()
  let resolved = resolve_core_and_lane_locks(
    core,
    [lane_ec, lane_lean],
    target_lane="lean",
  )

  // Acceptance (x86_64): exact binary hash matches -> passed.
  let report_ok = doctor_verify_environment(resolved, LinuxX86_64, [
    {
      tool: "z3",
      reported_version: "5.5.0",
      binary_bytes: Some(z3_bytes),
      binary_path: None,
    },
    {
      tool: "cvc5",
      reported_version: "1.5.0",
      binary_bytes: Some(cvc5_bytes),
      binary_path: None,
    },
  ])
  assert_eq(report_ok.verdict, Passed)
  assert_eq(report_ok.checks.length(), 2)
  assert_eq(report_ok.checks[0].verdict, Passed)
  assert_eq(report_ok.checks[1].verdict, Passed)

  // Negative control: version label matches ("5.5.0") but binary sha256 differs -> failed!
  let spoofed_z3 = b"\x7fELF-z3-5.5.0-SPOOFED-BINARY"
  let check_spoof = doctor_verify_tool_bytes(
    resolved,
    LinuxX86_64,
    "z3",
    "5.5.0",
    Some(spoofed_z3),
  )
  assert_true(check_spoof.version_matched)
  assert_eq(check_spoof.verdict, Failed)
  assert_eq(check_spoof.verdict.as_word(), "failed")

  // Negative control: aarch64 pin for cvc5 is NEEDS-RUN -> doctor fails closed!
  let check_arm_needs_run = doctor_verify_tool_bytes(
    resolved,
    LinuxAarch64,
    "cvc5",
    "1.5.0",
    Some(cvc5_bytes),
  )
  assert_eq(check_arm_needs_run.verdict, Failed)

  // Negative control: missing aarch64 pin on easycrypt override -> doctor fails closed!
  let resolved_ec = resolve_core_and_lane_locks(
    core,
    [lane_ec, lane_lean],
    target_lane="easycrypt",
  )
  let check_missing_arch = doctor_verify_tool_bytes(
    resolved_ec,
    LinuxAarch64,
    "z3",
    "4.13.4",
    Some(z3_bytes),
  )
  assert_eq(check_missing_arch.verdict, Failed)
}

///|
test "Q05-05: backend pre-exec verifies binary sha256 before running and aborts with tool-error on tamper" {
  let (core, lane_ec, lane_lean, z3_bytes, _, _) = make_sample_core_and_lanes()
  let resolved = resolve_core_and_lane_locks(
    core,
    [lane_ec, lane_lean],
    target_lane="lean",
  )
  let req : BackendExecRequest = {
    tool: "z3",
    binary_path: "/usr/local/bin/z3",
    args: ["-smt2", "goal.smt2"],
    cwd: Some("/work"),
    env: reproducible_env(),
  }

  // Acceptance: matching binary hash -> executes runner exactly once.
  let mut run_count = 0
  let mut ran_program = ""
  let ok_res = backend_invoke_verified(
    resolved,
    LinuxX86_64,
    req,
    Some(z3_bytes),
    fn(cmd) {
      run_count = run_count + 1
      ran_program = cmd.program
      Proved
    },
  )
  assert_eq(run_count, 1)
  assert_eq(ran_program, "/usr/local/bin/z3")
  assert_true(ok_res.executed)
  assert_eq(ok_res.verdict, Proved)
  assert_eq(ok_res.verified_sha256, Some(sha256_bytes_hex(z3_bytes)))

  // Negative control: modified binary whose sha256 differs -> aborts WITHOUT executing and reports tool-error!
  let mut bad_run_count = 0
  let tampered_bytes = b"\x7fELF-z3-5.5.0-x86_64-TAMPERED"
  let bad_res = backend_invoke_verified(
    resolved,
    LinuxX86_64,
    req,
    Some(tampered_bytes),
    fn(_) {
      bad_run_count = bad_run_count + 1
      Passed
    },
  )
  assert_eq(bad_run_count, 0)
  assert_false(bad_res.executed)
  assert_eq(bad_res.verdict, ToolError)
  assert_eq(bad_res.verdict.as_word(), "tool-error")
  assert_eq(bad_res.command, None)
}

///|
test "Q05-06: release gate rejects NEEDS-RUN on executed tool and accepts NEEDS-RUN on unused tool" {
  let (core, lane_ec, lane_lean, _, _, _) = make_sample_core_and_lanes()
  let resolved = resolve_core_and_lane_locks(
    core,
    [lane_ec, lane_lean],
    target_lane="lean",
  )

  // Acceptance (rejects NEEDS-RUN): easycrypt carries NEEDS-RUN on x86_64 -> fails when executed by release gate.
  let gate_fail = evaluate_release_gate_lock(resolved, LinuxX86_64, [
    "z3", "easycrypt",
  ])
  assert_eq(gate_fail.verdict, Failed)
  assert_eq(gate_fail.verdict.as_word(), "failed")
  assert_eq(gate_fail.findings.length(), 1)
  assert_eq(gate_fail.findings[0].tool, "easycrypt")

  // Negative control (permits NEEDS-RUN on unused tool): z3 + cvc5 both have concrete sha256 on x86_64
  // while unused tool easycrypt carries NEEDS-RUN -> gate reports passed!
  let gate_pass = evaluate_release_gate_lock(resolved, LinuxX86_64, [
    "z3", "cvc5",
  ])
  assert_eq(gate_pass.verdict, Passed)
  assert_eq(gate_pass.verdict.as_word(), "passed")
  assert_eq(gate_pass.findings.length(), 0)

  // Cross-arch check: on aarch64, cvc5 is NEEDS-RUN -> fails when release gate runs cvc5.
  let gate_arm_fail = evaluate_release_gate_lock(resolved, LinuxAarch64, [
    "z3", "cvc5",
  ])
  assert_eq(gate_arm_fail.verdict, Failed)
  assert_eq(gate_arm_fail.findings[0].tool, "cvc5")
}

///|
test "Q05-07 & Q05-08: CI workflow and container build install compliance reject unpinned fetches" {
  let (core, lane_ec, lane_lean, z3_bytes, _, cvc5_bytes) = make_sample_core_and_lanes()
  let resolved = resolve_core_and_lane_locks(
    core,
    [lane_ec, lane_lean],
    target_lane="lean",
  )
  let z3_sha = sha256_bytes_hex(z3_bytes)
  let cvc5_sha = sha256_bytes_hex(cvc5_bytes)

  // Q05-07 Acceptance: CI installs exclusively pinned tools from resolved lock.
  let ci_ok = verify_ci_install_plan(resolved, LinuxX86_64, [
    {
      tool: "z3",
      source: "resolved-lock:z3",
      declared_sha256: Some(z3_sha),
      pinned_from_lock: true,
    },
    {
      tool: "cvc5",
      source: "resolved-lock:cvc5",
      declared_sha256: Some(cvc5_sha),
      pinned_from_lock: true,
    },
  ])
  assert_eq(ci_ok.verdict, Passed)
  assert_eq(ci_ok.findings.length(), 0)

  // Q05-07 Negative control: CI step fetching unpinned upstream tool rejected.
  let ci_bad = verify_ci_install_plan(resolved, LinuxX86_64, [
    {
      tool: "z3",
      source: "apt-get install z3",
      declared_sha256: Some(z3_sha),
      pinned_from_lock: false,
    },
  ])
  assert_eq(ci_bad.verdict, Failed)
  assert_eq(ci_bad.findings.length(), 1)

  // Q05-08 Acceptance: container build installs only pinned resolved-lock tools.
  let ctr_ok = verify_container_install_plan(resolved, LinuxX86_64, [
    {
      tool: "z3",
      source: "lock-artifact:z3",
      declared_sha256: Some(z3_sha),
      pinned_from_lock: true,
    },
  ])
  assert_eq(ctr_ok.verdict, Passed)

  // Q05-08 Negative control: container build fetching unpinned tool absent from lock rejected.
  let ctr_bad = verify_container_install_plan(resolved, LinuxX86_64, [
    {
      tool: "mystery-tool",
      source: "curl https://upstream.invalid/tool",
      declared_sha256: None,
      pinned_from_lock: true,
    },
  ])
  assert_eq(ctr_bad.verdict, Failed)
  assert_eq(ctr_bad.findings[0].tool, "mystery-tool")
}

///|
test "Q05-09: installer verifies sha256 before writing target prefix and leaves target unchanged on mismatch" {
  let (core, lane_ec, lane_lean, z3_bytes, _, _) = make_sample_core_and_lanes()
  let resolved = resolve_core_and_lane_locks(
    core,
    [lane_ec, lane_lean],
    target_lane="lean",
  )

  let ok_path = "_q05_installer_ok_z3.bin"
  let bad_path = "_q05_installer_bad_z3.bin"
  // Ensure clean start
  try @fs.remove_file(ok_path) catch { _ => () }
  try @fs.remove_file(bad_path) catch { _ => () }

  // Acceptance: matching artifact sha256 -> writes binary into target prefix.
  let prep_ok = installer_prepare_binary_file(
    resolved,
    LinuxX86_64,
    "z3",
    ok_path,
    z3_bytes,
  )
  assert_eq(prep_ok.verdict, Passed)
  assert_true(prep_ok.wrote_target)
  assert_true(@fs.path_exists(ok_path))
  let written = @fs.read_file_to_bytes(ok_path)
  assert_eq(written, z3_bytes)
  // Also exercise disk-backed Q05-04 doctor and Q05-05 backend against written binary!
  let doc_disk = doctor_verify_tool_file(
    resolved,
    LinuxX86_64,
    "z3",
    "5.5.0",
    ok_path,
  )
  assert_eq(doc_disk.verdict, Passed)
  let exec_disk = backend_preexec_verify_file(resolved, LinuxX86_64, {
    tool: "z3",
    binary_path: ok_path,
    args: ["--version"],
    cwd: None,
    env: [],
  })
  assert_eq(exec_disk.verdict, Passed)
  try @fs.remove_file(ok_path) catch { _ => () }

  // Negative control: corrupted artifact -> detects mismatch, leaves target prefix unchanged!
  let sentinel_existing = b"PRIOR-UNTOUCHED-PREFIX-CONTENT"
  @fs.write_bytes_to_file(bad_path, sentinel_existing)
  let corrupted = b"\x7fELF-z3-5.5.0-CORRUPTED"
  let prep_bad = installer_prepare_binary_file(
    resolved,
    LinuxX86_64,
    "z3",
    bad_path,
    corrupted,
  )
  assert_eq(prep_bad.verdict, Failed)
  assert_false(prep_bad.wrote_target)
  assert_eq(@fs.read_file_to_bytes(bad_path), sentinel_existing)
  try @fs.remove_file(bad_path) catch { _ => () }
}

///|
test "Q14-30: moon prove machine-integer prelude sha256 pin validator accepts exact prelude and blocks tampered bytes" {
  let (core, lane_ec, lane_lean, _, _, _) = make_sample_core_and_lanes()
  let prelude_bytes = b"(* mock moonbit_builtin_prelude.mlw machine-int *)\n"
  let prelude_sha = sha256_bytes_hex(prelude_bytes)

  let core_pinned : CoreLockRegistry = {
    lock_path: core.lock_path,
    lock_sha256: core.lock_sha256,
    supported_arches: core.supported_arches,
    tools: core.tools,
    lane_bindings: core.lane_bindings,
    scoped_overrides: core.scoped_overrides,
    machine_int_prelude_sha256: Some(prelude_sha),
    declared_readers: core.declared_readers,
    reader_conformance: core.reader_conformance,
  }
  let resolved = resolve_core_and_lane_locks(
    core_pinned,
    [lane_ec, lane_lean],
    target_lane="lean",
  )

  let prelude_dir = "_q14_30_prelude_dir"
  let prelude_file = prelude_dir + "/moonbit_builtin_prelude.mlw"
  try @fs.remove_file(prelude_file) catch { _ => () }
  try @fs.create_dir(prelude_dir) catch { _ => () }
  @fs.write_bytes_to_file(prelude_file, prelude_bytes)

  // Acceptance: real prelude file derived from `prelude_dir` matches lock pin -> passes and allows moon prove.
  let ok_chk = verify_resolved_lock_prelude_dir(resolved, prelude_dir)
  assert_eq(ok_chk.verdict, Passed)
  assert_true(ok_chk.moon_prove_allowed)
  assert_eq(ok_chk.actual_sha256, Some(prelude_sha))
  let ok_file_chk = verify_resolved_lock_prelude_file(resolved, prelude_file)
  assert_eq(ok_file_chk.verdict, Passed)
  assert_true(ok_file_chk.moon_prove_allowed)
  let cmd_ok = cmd_prove_machine_int_verified(
    resolved,
    prelude_dir,
    prelude_file,
    frozen=true,
  )
  match cmd_ok {
    Ok(spec) => {
      let mut found_override = ""
      for kv in spec.env {
        if kv.0 == "MOON_PROVE_PRELUDE_OVERRIDE" {
          found_override = kv.1
        }
      }
      assert_eq(found_override, prelude_dir)
    }
    Err(_) => fail("expected valid derived prelude dir to pass")
  }
  let cmd_dir_ok = cmd_prove_machine_int_for_dir(
    resolved,
    prelude_dir + "/",
    frozen=true,
  )
  assert_true(cmd_dir_ok is Ok(_))

  // Negative control: tampered prelude file on disk -> fails and blocks moon prove execution!
  @fs.write_bytes_to_file(
    prelude_file,
    b"(* TAMPERED moonbit_builtin_prelude.mlw *)\n",
  )
  let bad_chk = verify_resolved_lock_prelude_dir(resolved, prelude_dir)
  assert_eq(bad_chk.verdict, Failed)
  assert_false(bad_chk.moon_prove_allowed)
  let cmd_bad = cmd_prove_machine_int_verified(
    resolved,
    prelude_dir,
    prelude_file,
    frozen=true,
  )
  assert_true(cmd_bad is Err(_))

  // Negative control: NEEDS-RUN or missing pin -> blocks moon prove!
  let needs_run_chk = verify_machine_int_prelude_bytes(
    Some("NEEDS-RUN"),
    prelude_file,
    Some(prelude_bytes),
  )
  assert_eq(needs_run_chk.verdict, Failed)
  assert_false(needs_run_chk.moon_prove_allowed)

  let missing_pin_chk = verify_machine_int_prelude_bytes(
    None,
    prelude_file,
    Some(prelude_bytes),
  )
  assert_eq(missing_pin_chk.verdict, Failed)
  assert_false(missing_pin_chk.moon_prove_allowed)

  try @fs.remove_file(prelude_file) catch { _ => () }
  try @fs.remove_dir(prelude_dir) catch { _ => () }
}

///|
test "Q05 + Q14-30 TOML parser handles multi-arch core lock, scoped lane locks, and prelude pin" {
  let z3_x86 = "22c543de90fc2b0b46f41677bd06e1c1404ea3ba844b3e8c3f4c18eecd5434c9"
  let z3_ec_x86 = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
  let lane_toml =
    #|[lane]
    #|name = "easycrypt"
    #|referenced_tools = ["z3"]
    #|
    #|[override.z3]
    #|version = "4.13.4"
    #|binary_sha256_linux_x86_64 = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
    #|
  let lane_parsed = parse_lane_lock_toml("lanes/easycrypt.lock", lane_toml)

  let core_toml_prefix =
    #|[moonbit]
    #|arches = ["linux-x86_64", "linux-aarch64"]
    #|core = "1.0.0-rc2+ca74ebe6d"
    #|moon = "0.1.20261207 (454d7df 2026-12-07)"
    #|moonc = "v1.0.0-rc2+ca74ebe6d (2026-12-04)"
    #|moonrun = "0.1.20261207 (454d7df 2026-12-07)"
    #|toolchain = "1.0.0-rc2+ca74ebe6d"
    #|x = "0.5.9"
    #|x_checksum = "410bc5f928d84944c11a2f9be22070d1785fb65e5b80917ba92b2e67c910ce86"
    #|prelude_proof_machine_int_sha256 = "98d786c01f87a8eb14333f6a08128520a25a7c0b877d74490ee923e616177bea"
    #|
    #|[verification]
    #|solvers = ["z3 5.5.0"]
    #|why3 = "1.7.2"
    #|
    #|[syntax]
    #|moonbit_agent_guide = "7fc203dfb9d0926c1b7d36ff02527cfdf4c8e442"
    #|moonbit_parser = "d7972eacc35bf9fa6eeaa0d0135096b17227270a"
    #|tree_sitter_cli = "0.26.9"
    #|tree_sitter_moonbit = "dd8c9ebab659cf5cd039342704e42aca88b2b34a"
    #|
    #|[platform]
    #|bubblewrap = "0.13.1"
    #|clang = "23.1.3"
    #|fact_extractor = "0.1.0"
    #|fact_schema = "moonbit-source-facts/1"
    #|graphify = "0.9.121"
    #|node = "26.13.1"
    #|quint = "0.35.0"
    #|sqlite3 = "3.54.0"
    #|
    #|[z3]
    #|version = "5.5.0"
    #|binary_sha256_linux_x86_64 = "22c543de90fc2b0b46f41677bd06e1c1404ea3ba844b3e8c3f4c18eecd5434c9"
    #|binary_sha256_linux_aarch64 = "NEEDS-RUN"
    #|
    #|[lane_bindings.easycrypt]
    #|path = "lanes/easycrypt.lock"
    #|sha256 = "
  let core_toml = core_toml_prefix +
    lane_parsed.sha256 +
    "\"\n\n[scoped_override.easycrypt.z3]\nversion = \"4.13.4\"\nbinary_sha256_linux_x86_64 = \"" +
    z3_ec_x86 +
    "\"\nreason = \"EasyCrypt solver override\"\n"

  // Legacy parser now also parses modern `arches = [...]` cleanly!
  let legacy = parse_toolchain_lock(core_toml)
  assert_eq(legacy.arch, "linux-x86_64,linux-aarch64")

  // Full Q05 core lock parser + resolver.
  let core_parsed = parse_core_lock_toml("toolchain.lock", core_toml)
  assert_eq(
    core_parsed.machine_int_prelude_sha256,
    Some(pinned_machine_int_prelude_sha256),
  )
  let resolved_core = resolve_core_and_lane_locks(core_parsed, [lane_parsed])
  match resolved_core.find_tool("z3") {
    Some(p) => assert_eq(p.pins.x86_64, Some(z3_x86))
    None => fail("expected core z3 pin")
  }
  let resolved_ec = resolve_core_and_lane_locks(
    core_parsed,
    [lane_parsed],
    target_lane="easycrypt",
  )
  match resolved_ec.find_tool("z3") {
    Some(p) => {
      assert_eq(p.pins.x86_64, Some(z3_ec_x86))
      assert_true(p.overridden)
    }
    None => fail("expected easycrypt z3 override")
  }
  assert_eq(resolved_core.toolchain_digest, resolved_ec.toolchain_digest)
}

///|
test "Q05-05 & Q05-09 disk-backed backend tamper abort and installer nonexistent-target protection" {
  let (core, lane_ec, lane_lean, z3_bytes, _, _) = make_sample_core_and_lanes()
  let resolved = resolve_core_and_lane_locks(
    core,
    [lane_ec, lane_lean],
    target_lane="lean",
  )

  let bin_path = "_q05_backend_disk_z3.bin"
  let nonexistent_target = "_q05_installer_never_created.bin"
  try @fs.remove_file(bin_path) catch { _ => () }
  try @fs.remove_file(nonexistent_target) catch { _ => () }

  // Write authentic binary -> backend_invoke_verified_file runs once.
  @fs.write_bytes_to_file(bin_path, z3_bytes)
  let mut exec_ok = 0
  let ok_run = backend_invoke_verified_file(
    resolved,
    LinuxX86_64,
    { tool: "z3", binary_path: bin_path, args: ["-v"], cwd: None, env: [] },
    fn(_) {
      exec_ok = exec_ok + 1
      Passed
    },
  )
  assert_eq(exec_ok, 1)
  assert_true(ok_run.executed)
  assert_eq(ok_run.verdict, Passed)

  // Replace binary on disk with tampered bytes -> backend aborts with ToolError and 0 runs.
  @fs.write_bytes_to_file(bin_path, b"\x7fELF-z3-REPLACED-ON-DISK")
  let mut exec_tampered = 0
  let bad_run = backend_invoke_verified_file(
    resolved,
    LinuxX86_64,
    { tool: "z3", binary_path: bin_path, args: ["-v"], cwd: None, env: [] },
    fn(_) {
      exec_tampered = exec_tampered + 1
      Passed
    },
  )
  assert_eq(exec_tampered, 0)
  assert_false(bad_run.executed)
  assert_eq(bad_run.verdict, ToolError)

  // Missing binary on disk -> aborts with ToolError and 0 runs.
  try @fs.remove_file(bin_path) catch { _ => () }
  let missing_run = backend_invoke_verified_file(
    resolved,
    LinuxX86_64,
    { tool: "z3", binary_path: bin_path, args: ["-v"], cwd: None, env: [] },
    fn(_) {
      exec_tampered = exec_tampered + 1
      Passed
    },
  )
  assert_eq(exec_tampered, 0)
  assert_eq(missing_run.verdict, ToolError)

  // Q05-09: corrupted artifact into a nonexistent target prefix does NOT create the file.
  let no_create = installer_prepare_binary_file(
    resolved,
    LinuxX86_64,
    "z3",
    nonexistent_target,
    b"corrupted-download",
  )
  assert_eq(no_create.verdict, Failed)
  assert_false(no_create.wrote_target)
  assert_false(@fs.path_exists(nonexistent_target))
}

///|
test "Q05-06 real root toolchain.lock shape: jasmin/cbmc/binsec multi-arch + easycrypt NEEDS-RUN" {
  let root_like =
    #|[moonbit]
    #|arches = ["linux-x86_64", "linux-aarch64"]
    #|prelude_proof_machine_int_sha256 = "98d786c01f87a8eb14333f6a08128520a25a7c0b877d74490ee923e616177bea"
    #|
    #|[cbmc]
    #|version = "6.11.0"
    #|binary_sha256_linux_x86_64 = "a62af25d27425610608221d79c202f993efe1d5a85cece186119bec196382995"
    #|binary_sha256_linux_aarch64 = "497c8a37237b90efd05f09f8729159de11280a28bba1c3486677fe875de7f00f"
    #|
    #|[jasmin]
    #|version = "2026.09.0"
    #|jasminc_binary_sha256_linux_x86_64 = "4f4fadf709e2c6dbdd40cac149406cce6b2e5c6e6bb9f8eccd0b16f9db5c92b4"
    #|jasminc_binary_sha256_linux_aarch64 = "b4ad46491ef006e5916fb2d40070f4c189fa38cc9fcc6e0ab8d41bc78a923b96"
    #|jasmin_ct_binary_sha256_linux_x86_64 = "46bfa92b185db53e4fa62dcc6bd42546b23e87c1c3daf61e6d4afd9455edec3d"
    #|jasmin_ct_binary_sha256_linux_aarch64 = "19f0358db3a36437b3c6ad0e9b5d2e1b9165b0594b0f5aa115bfdf7641a5905d"
    #|
    #|[easycrypt]
    #|version = "2026.10"
    #|binary_sha256_linux_x86_64 = "NEEDS-RUN"
    #|binary_sha256_linux_aarch64 = "NEEDS-RUN"
    #|
  let reg = parse_core_lock_toml("toolchain.lock", root_like)
  let resolved = resolve_core_and_lane_locks(reg, [])
  assert_true(resolved.find_tool("jasminc") is Some(_))
  assert_true(resolved.find_tool("jasmin-ct") is Some(_))
  // Release gate executing cbmc + jasminc + jasmin-ct passes on BOTH x86_64 and aarch64
  // even though unused easycrypt carries NEEDS-RUN.
  assert_eq(
    evaluate_release_gate_lock(resolved, LinuxX86_64, [
      "cbmc", "jasminc", "jasmin-ct",
    ]).verdict,
    Passed,
  )
  assert_eq(
    evaluate_release_gate_lock(resolved, LinuxAarch64, [
      "cbmc", "jasminc", "jasmin-ct",
    ]).verdict,
    Passed,
  )
  // Release gate executing easycrypt rejects NEEDS-RUN on BOTH architectures!
  assert_eq(
    evaluate_release_gate_lock(resolved, LinuxX86_64, ["cbmc", "easycrypt"]).verdict,
    Failed,
  )
  assert_eq(
    evaluate_release_gate_lock(resolved, LinuxAarch64, ["cbmc", "easycrypt"]).verdict,
    Failed,
  )
}

///|
test "W1-07 / Q03-03: pinning reader tools (drwatt, mars) without verified conformance record must fail closed" {
  let drwatt_sha = "7b88abcc17e7befe2ed2629a72104d4102a30d2091d0b1514f89d457c16d2dce"
  let drwatt_arm_sha = "8888888888888888888888888888888888888888888888888888888888888888"
  let mars_sha = "1111111111111111111111111111111111111111111111111111111111111111"
  let custom_sha = "2222222222222222222222222222222222222222222222222222222222222222"

  // Load and recompute the real published ears_digest_vectors.json corpus from disk.
  let (corpus_bytes, corpus_sha, corpus_count) = load_published_ears_vectors_corpus_file(
    "../identity/corpus/ears_digest_vectors.json",
  )
  assert_eq(corpus_sha, published_ears_vectors_sha256)
  assert_eq(corpus_count, 21)

  // 1. Negative: built-in reader `drwatt` without conformance record fails closed.
  let drwatt_toml =
    #|[moonbit]
    #|arches = ["linux-x86_64", "linux-aarch64"]
    #|
    #|[drwatt]
    #|version_string = "0.3.0"
    #|binary_sha256_linux_x86_64 = "7b88abcc17e7befe2ed2629a72104d4102a30d2091d0b1514f89d457c16d2dce"
    #|binary_sha256_linux_aarch64 = "NEEDS-RUN"
    #|
  let drwatt_core = parse_core_lock_toml("toolchain.lock", drwatt_toml)
  let drwatt_rejected = try {
    ignore(resolve_core_and_lane_locks(drwatt_core, []))
    false
  } catch {
    ReaderConformanceRejected(tool~, ..) => tool == "drwatt"
    _ => false
  }
  assert_true(drwatt_rejected)

  // 2. Negative: built-in reader `mars` without conformance record fails closed.
  let mars_toml =
    #|[moonbit]
    #|arches = ["linux-x86_64", "linux-aarch64"]
    #|
    #|[mars]
    #|version = "1.0.0"
    #|binary_sha256_linux_x86_64 = "1111111111111111111111111111111111111111111111111111111111111111"
    #|binary_sha256_linux_aarch64 = "NEEDS-RUN"
    #|
  let mars_core = parse_core_lock_toml("toolchain.lock", mars_toml)
  let mars_rejected = try {
    ignore(resolve_core_and_lane_locks(mars_core, []))
    false
  } catch {
    ReaderConformanceRejected(tool~, ..) => tool == "mars"
    _ => false
  }
  assert_true(mars_rejected)

  // 3. Negative: custom declared reader (`requirement_reader = true`) without record fails closed.
  let custom_toml =
    #|[moonbit]
    #|arches = ["linux-x86_64"]
    #|
    #|[spec_reader_ext]
    #|version = "0.1.0"
    #|requirement_reader = true
    #|binary_sha256_linux_x86_64 = "2222222222222222222222222222222222222222222222222222222222222222"
    #|
  let custom_core = parse_core_lock_toml("toolchain.lock", custom_toml)
  let custom_rejected = try {
    ignore(resolve_core_and_lane_locks(custom_core, []))
    false
  } catch {
    ReaderConformanceRejected(tool~, ..) => tool == "spec_reader_ext"
    _ => false
  }
  assert_true(custom_rejected)

  // 4. Positive: verified passing conformance record bound to recomputed corpus bytes accepts & pins reader!
  let good_drwatt_rec : ReaderConformanceRecord = {
    reader_name: "drwatt",
    reader_binary_sha256: drwatt_sha,
    vectors_sha256: corpus_sha,
    verdict: Passed,
    passed_count: 21,
    total_count: 21,
    failures: [],
    corpus_bytes: Some(corpus_bytes),
  }
  let resolved_ok = resolve_core_and_lane_locks(
    drwatt_core,
    [],
    reader_conformance=[good_drwatt_rec],
    published_corpus_bytes=corpus_bytes,
  )
  assert_true(resolved_ok.find_tool("drwatt") is Some(_))

  // Also works when declared inline in TOML `[reader_conformance.drwatt]` + live corpus bytes.
  let drwatt_toml_with_rec = drwatt_toml +
    "\n[reader_conformance.drwatt]\n" +
    "reader_name = \"drwatt\"\n" +
    "reader_binary_sha256 = \"" +
    drwatt_sha +
    "\"\n" +
    "vectors_sha256 = \"" +
    corpus_sha +
    "\"\n" +
    "verdict = \"passed\"\n" +
    "passed_count = 21\n" +
    "total_count = 21\n"
  let parsed_with_rec = parse_core_lock_toml("toolchain.lock", drwatt_toml_with_rec)
  let resolved_toml_ok = resolve_core_and_lane_locks(
    parsed_with_rec,
    [],
    published_corpus_bytes=corpus_bytes,
  )
  assert_true(resolved_toml_ok.find_tool("drwatt") is Some(_))

  // 5. Negative: failing / inconclusive verdict rejected.
  let failing_rec : ReaderConformanceRecord = {
    ..good_drwatt_rec,
    verdict: Failed,
  }
  let fail_verdict_rejected = try {
    ignore(
      resolve_core_and_lane_locks(
        drwatt_core,
        [],
        reader_conformance=[failing_rec],
        published_corpus_bytes=corpus_bytes,
      ),
    )
    false
  } catch {
    ReaderConformanceRejected(tool~, ..) => tool == "drwatt"
    _ => false
  }
  assert_true(fail_verdict_rejected)

  let unknown_verdict_rejected = try {
    ignore(
      resolve_core_and_lane_locks(
        drwatt_core,
        [],
        reader_conformance=[{ ..good_drwatt_rec, verdict: Unknown }],
      ),
    )
    false
  } catch {
    ReaderConformanceRejected(tool~, ..) => tool == "drwatt"
    _ => false
  }
  assert_true(unknown_verdict_rejected)

  // 6. Negative: stale corpus digest rejected.
  let stale_sha = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
  let stale_rejected = try {
    ignore(
      resolve_core_and_lane_locks(
        drwatt_core,
        [],
        reader_conformance=[{ ..good_drwatt_rec, vectors_sha256: stale_sha }],
      ),
    )
    false
  } catch {
    ReaderConformanceRejected(tool~, ..) => tool == "drwatt"
    _ => false
  }
  assert_true(stale_rejected)

  // 7. Negative: tampered corpus bytes rejected (even if vectors_sha256 matches tampered bytes!).
  let tampered_corpus = b"{\"schema\":\"silverfire-ears-identity-vectors/1\",\"vectors\":[]}"
  let tampered_sha = sha256_bytes_hex(tampered_corpus)
  let tampered_corpus_rejected = try {
    ignore(
      resolve_core_and_lane_locks(
        drwatt_core,
        [],
        reader_conformance=[
          {
            ..good_drwatt_rec,
            vectors_sha256: tampered_sha,
            corpus_bytes: Some(tampered_corpus),
          },
        ],
      ),
    )
    false
  } catch {
    ReaderConformanceRejected(..) => true
    _ => false
  }
  assert_true(tampered_corpus_rejected)

  let tampered_param_rejected = try {
    ignore(
      resolve_core_and_lane_locks(
        drwatt_core,
        [],
        reader_conformance=[good_drwatt_rec],
        published_corpus_bytes=tampered_corpus,
      ),
    )
    false
  } catch {
    ReaderConformanceRejected(..) => true
    _ => false
  }
  assert_true(tampered_param_rejected)

  // 8. Negative: mismatched reader binary sha256 rejected.
  let wrong_bin_rejected = try {
    ignore(
      resolve_core_and_lane_locks(
        drwatt_core,
        [],
        reader_conformance=[{ ..good_drwatt_rec, reader_binary_sha256: mars_sha }],
      ),
    )
    false
  } catch {
    ReaderConformanceRejected(tool~, ..) => tool == "drwatt"
    _ => false
  }
  assert_true(wrong_bin_rejected)

  // 9. Negative: incomplete vector count (20/21) or non-empty failures rejected.
  let partial_count_rejected = try {
    ignore(
      resolve_core_and_lane_locks(
        drwatt_core,
        [],
        reader_conformance=[{ ..good_drwatt_rec, passed_count: 20 }],
      ),
    )
    false
  } catch {
    ReaderConformanceRejected(tool~, ..) => tool == "drwatt"
    _ => false
  }
  assert_true(partial_count_rejected)

  let non_empty_failures_rejected = try {
    ignore(
      resolve_core_and_lane_locks(
        drwatt_core,
        [],
        reader_conformance=[{ ..good_drwatt_rec, failures: ["vector-01 mismatch"] }],
      ),
    )
    false
  } catch {
    ReaderConformanceRejected(tool~, ..) => tool == "drwatt"
    _ => false
  }
  assert_true(non_empty_failures_rejected)

  // 10. Multi-arch concrete reader pins require conformance for EVERY concrete arch binary!
  let dual_arch_toml =
    #|[moonbit]
    #|arches = ["linux-x86_64", "linux-aarch64"]
    #|
    #|[drwatt]
    #|version_string = "0.3.0"
    #|binary_sha256_linux_x86_64 = "7b88abcc17e7befe2ed2629a72104d4102a30d2091d0b1514f89d457c16d2dce"
    #|binary_sha256_linux_aarch64 = "8888888888888888888888888888888888888888888888888888888888888888"
    #|
  let dual_arch_core = parse_core_lock_toml("toolchain.lock", dual_arch_toml)
  // Only x86_64 conformance provided -> aarch64 concrete pin fails closed!
  let missing_arm_rec_rejected = try {
    ignore(
      resolve_core_and_lane_locks(
        dual_arch_core,
        [],
        reader_conformance=[good_drwatt_rec],
      ),
    )
    false
  } catch {
    ReaderConformanceRejected(tool~, ..) => tool == "drwatt"
    _ => false
  }
  assert_true(missing_arm_rec_rejected)
  // Both x86_64 and aarch64 verified -> succeeds!
  let good_drwatt_arm_rec : ReaderConformanceRecord = {
    ..good_drwatt_rec,
    reader_binary_sha256: drwatt_arm_sha,
  }
  let dual_arch_ok = resolve_core_and_lane_locks(
    dual_arch_core,
    [],
    reader_conformance=[good_drwatt_rec, good_drwatt_arm_rec],
    published_corpus_bytes=corpus_bytes,
  )
  assert_true(dual_arch_ok.find_tool("drwatt") is Some(_))

  // 11. Explicit pin update helper `pin_reader_tool_in_registry`: rejects unverified, accepts verified.
  let (base_core, _, _, _, _, _) = make_sample_core_and_lanes()
  let custom_entry : ToolPinEntry = {
    tool: "spec_reader_ext",
    version: "0.1.0",
    pins: { x86_64: Some(custom_sha), aarch64: None },
    artifact_url: None,
  }
  let pin_unverified_rejected = try {
    ignore(pin_reader_tool_in_registry(base_core, custom_entry, []))
    false
  } catch {
    ReaderConformanceRejected(tool~, ..) => tool == "spec_reader_ext"
    _ => false
  }
  assert_true(pin_unverified_rejected)

  let good_custom_rec : ReaderConformanceRecord = {
    reader_name: "spec_reader_ext",
    reader_binary_sha256: custom_sha,
    vectors_sha256: corpus_sha,
    verdict: Passed,
    passed_count: 21,
    total_count: 21,
    failures: [],
    corpus_bytes: Some(corpus_bytes),
  }
  let updated_core = pin_reader_tool_in_registry(
    base_core,
    custom_entry,
    [good_custom_rec],
    published_corpus_bytes=corpus_bytes,
  )
  let resolved_pinned = resolve_core_and_lane_locks(
    updated_core,
    [],
    published_corpus_bytes=corpus_bytes,
  )
  assert_true(resolved_pinned.find_tool("spec_reader_ext") is Some(_))
}

///|
test "W1-09 / Q14-30: cmd_prove_machine_int_verified rejects differing prelude_dir substitution and parses [prelude] pin" {
  let prelude_bytes = b"(* w1-09 real machine-int prelude bytes *)\n"
  let prelude_sha = sha256_bytes_hex(prelude_bytes)
  let lock_toml =
    #|[moonbit]
    #|arches = ["linux-x86_64", "linux-aarch64"]
    #|
    #|[prelude]
    #|machine_int_prelude_sha256 = "
  let core = parse_core_lock_toml(
    "toolchain.lock",
    lock_toml + prelude_sha + "\"\n",
  )
  // Must parse [prelude].machine_int_prelude_sha256 directly from lock TOML.
  assert_eq(core.machine_int_prelude_sha256, Some(prelude_sha))

  let resolved = resolve_core_and_lane_locks(core, [])
  let good_file = "_w1_09_independent_prelude.mlw"
  try @fs.remove_file(good_file) catch { _ => () }
  @fs.write_bytes_to_file(good_file, prelude_bytes)

  // Attempting to verify `good_file` while exporting a DIFFERENT `prelude_dir`
  // into `MOON_PROVE_PRELUDE_OVERRIDE` MUST be rejected fail-closed!
  let substituted = cmd_prove_machine_int_verified(
    resolved,
    "/tmp/substituted_unverified_prelude_dir",
    good_file,
    frozen=true,
  )
  try @fs.remove_file(good_file) catch { _ => () }
  assert_true(substituted is Err(_))
}

///|
test "W1-09 / Q14-30: cmd_prove_machine_int_verified rejects independent file path vs exported prelude_dir" {
  let prelude_bytes = b"(* w1-09 independent file vs dir substitution *)\n"
  let prelude_sha = sha256_bytes_hex(prelude_bytes)
  let lock_toml = "[moonbit]\narches = [\"linux-x86_64\"]\nprelude_proof_machine_int_sha256 = \"" +
    prelude_sha +
    "\"\n"
  let core = parse_core_lock_toml("toolchain.lock", lock_toml)
  let resolved = resolve_core_and_lane_locks(core, [])
  let good_file = "_w1_09_dir_sub_prelude.mlw"
  try @fs.remove_file(good_file) catch { _ => () }
  @fs.write_bytes_to_file(good_file, prelude_bytes)
  let substituted = cmd_prove_machine_int_verified(
    resolved,
    "/tmp/unverified_substituted_dir",
    good_file,
    frozen=true,
  )
  try @fs.remove_file(good_file) catch { _ => () }
  assert_true(substituted is Err(_))

  // Path traversal (`..`) in prelude_dir or prelude_file_path MUST be rejected!
  assert_true(
    cmd_prove_machine_int_for_dir(resolved, "../escape_dir", frozen=true) is Err(_),
  )
  assert_true(
    cmd_prove_machine_int_verified(
      resolved,
      "ok_dir/../escape",
      "ok_dir/../escape/moonbit_builtin_prelude.mlw",
      frozen=true,
    ) is Err(_),
  )

  // Missing prelude pin in lock TOML rejects machine-int prove!
  let no_pin_core = parse_core_lock_toml(
    "toolchain.lock",
    "[moonbit]\narches = [\"linux-x86_64\"]\n",
  )
  assert_eq(no_pin_core.machine_int_prelude_sha256, None)
  let no_pin_resolved = resolve_core_and_lane_locks(no_pin_core, [])
  assert_true(
    cmd_prove_machine_int_for_dir(no_pin_resolved, "_any_dir", frozen=true) is Err(_),
  )

  // Conflicting prelude pins across [moonbit] and [prelude] rejected fail-closed!
  let conflict_rejected = try {
    ignore(
      parse_core_lock_toml(
        "toolchain.lock",
        "[moonbit]\nmachine_int_prelude_sha256 = \"" +
        prelude_sha +
        "\"\n[prelude]\nmachine_int_prelude_sha256 = \"bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb\"\n",
      ),
    )
    false
  } catch {
    PreludePinMismatch(..) => true
    _ => false
  }
  assert_true(conflict_rejected)
}

///|
test "W1-09 commands.mbt: verified command and installer entry points enforce active-arch sha256 and prelude dir" {
  let moon_bytes = b"\x7fELF-commands-pinned-moon-x86_64"
  let moon_sha = sha256_bytes_hex(moon_bytes)
  let prelude_bytes = b"(* commands verified prelude *)\n"
  let prelude_sha = sha256_bytes_hex(prelude_bytes)
  let toml = "[moonbit]\narches = [\"linux-x86_64\", \"linux-aarch64\"]\nmoon = \"0.1.20261207\"\nmoon_binary_sha256_linux_x86_64 = \"" +
    moon_sha +
    "\"\nmoon_binary_sha256_linux_aarch64 = \"NEEDS-RUN\"\nmachine_int_prelude_sha256 = \"" +
    prelude_sha +
    "\"\n"
  let core = parse_core_lock_toml("toolchain.lock", toml)
  let resolved = resolve_core_and_lane_locks(core, [])

  let bin_path = "_w1_09_cmd_moon.bin"
  let install_path = "_w1_09_cmd_install_moon.bin"
  let pdir = "_w1_09_cmd_prelude_dir"
  let pfile = pdir + "/moonbit_builtin_prelude.mlw"
  try @fs.remove_file(bin_path) catch { _ => () }
  try @fs.remove_file(install_path) catch { _ => () }
  try @fs.remove_file(pfile) catch { _ => () }
  try @fs.create_dir(pdir) catch { _ => () }
  @fs.write_bytes_to_file(bin_path, moon_bytes)
  @fs.write_bytes_to_file(pfile, prelude_bytes)

  // Valid pinned binary + valid derived prelude dir pass!
  assert_eq(
    cmd_check_verified(resolved, LinuxX86_64, bin_path, frozen=true).verdict,
    Passed,
  )
  assert_eq(
    cmd_test_verified(resolved, LinuxX86_64, bin_path, frozen=true).verdict,
    Passed,
  )
  assert_eq(
    cmd_info_verified(resolved, LinuxX86_64, bin_path, frozen=true).verdict,
    Passed,
  )
  match
    cmd_prove_verified(
      resolved,
      LinuxX86_64,
      bin_path,
      machine_int_prelude_dir=pdir,
      frozen=true,
    ) {
    Ok(pre) => assert_eq(pre.verdict, Passed)
    Err(_) => fail("expected cmd_prove_verified to pass on valid binary + prelude")
  }

  // Wrong architecture (aarch64 NEEDS-RUN) fails closed with ToolError!
  assert_eq(
    cmd_check_verified(resolved, LinuxAarch64, bin_path, frozen=true).verdict,
    ToolError,
  )

  // Tampered binary aborts cmd_tool_exec_verified with 0 executions!
  @fs.write_bytes_to_file(bin_path, b"\x7fELF-TAMPERED-MOON")
  let mut execs = 0
  let bad_exec = cmd_tool_exec_verified(
    resolved,
    LinuxX86_64,
    "moon",
    bin_path,
    ["check"],
    fn(_) {
      execs = execs + 1
      Passed
    },
  )
  assert_eq(execs, 0)
  assert_false(bad_exec.executed)
  assert_eq(bad_exec.verdict, ToolError)

  // Installer path rejects corrupted bytes and writes authentic bytes!
  let bad_inst = cmd_install_verified(
    resolved,
    LinuxX86_64,
    "moon",
    install_path,
    b"corrupt",
  )
  assert_eq(bad_inst.verdict, Failed)
  assert_false(bad_inst.wrote_target)
  assert_false(@fs.path_exists(install_path))

  let ok_inst = cmd_install_verified(
    resolved,
    LinuxX86_64,
    "moon",
    install_path,
    moon_bytes,
  )
  assert_eq(ok_inst.verdict, Passed)
  assert_true(ok_inst.wrote_target)

  try @fs.remove_file(bin_path) catch { _ => () }
  try @fs.remove_file(install_path) catch { _ => () }
  try @fs.remove_file(pfile) catch { _ => () }
  try @fs.remove_dir(pdir) catch { _ => () }
}

///|
test "W1-09 fu: q05_verify rejects relative binary_path paired with separate cwd fail-closed" {
  let moon_bytes = b"\x7fELF-w1-09-fu-coherence-moon"
  let moon_sha = sha256_bytes_hex(moon_bytes)
  let toml = "[moonbit]\narches = [\"linux-x86_64\", \"linux-aarch64\"]\nmoon = \"0.1.20261207\"\nmoon_binary_sha256_linux_x86_64 = \"" +
    moon_sha +
    "\"\nmoon_binary_sha256_linux_aarch64 = \"" +
    moon_sha +
    "\"\n"
  let core = parse_core_lock_toml("toolchain.lock", toml)
  let resolved = resolve_core_and_lane_locks(core, [])

  // Relative binary_path with separate cwd MUST abort with ToolError and 0 executions,
  // even when matching bytes are supplied!
  let rel_bytes_res = backend_preexec_verify_mandatory_lock(
    Some(resolved),
    true,
    LinuxX86_64,
    {
      tool: "moon",
      binary_path: "./bin/moon",
      args: ["check"],
      cwd: Some("/tmp/separate-project-dir"),
      env: [],
    },
    Some(moon_bytes),
  )
  assert_eq(rel_bytes_res.verdict, ToolError)
  assert_true(rel_bytes_res.command is None)
  assert_false(rel_bytes_res.executed)

  // Also test disk-backed backend_invoke_mandatory_lock_file with an actual file at relative path.
  let rel_file = "_w1_09_fu_rel_moon.bin"
  @fs.write_bytes_to_file(rel_file, moon_bytes)
  let mut rel_runs = 0
  let rel_disk_res = backend_invoke_mandatory_lock_file(
    Some(resolved),
    true,
    LinuxX86_64,
    {
      tool: "moon",
      binary_path: rel_file,
      args: ["check"],
      cwd: Some("/tmp/separate-project-dir"),
      env: [],
    },
    fn(_) {
      rel_runs = rel_runs + 1
      Passed
    },
  )
  try @fs.remove_file(rel_file) catch { _ => () }
  assert_eq(rel_runs, 0)
  assert_eq(rel_disk_res.verdict, ToolError)
  assert_false(rel_disk_res.executed)

  // Canonical absolute path with separate cwd passes and executes once with exact same path.
  let abs_res = backend_preexec_verify_mandatory_lock(
    Some(resolved),
    true,
    LinuxX86_64,
    {
      tool: "moon",
      binary_path: "/opt/pinned/bin/moon",
      args: ["check"],
      cwd: Some("/tmp/separate-project-dir"),
      env: [],
    },
    Some(moon_bytes),
  )
  assert_eq(abs_res.verdict, Passed)
  match abs_res.command {
    Some(cmd) => assert_eq(cmd.program, "/opt/pinned/bin/moon")
    None => fail("expected verified CommandSpec for canonical absolute path")
  }
}
