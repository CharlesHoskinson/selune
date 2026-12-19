///|
/// Blackbox public API tests for Silverfire v1.0.0 Q05 Lock Model & Q14-30 Prelude Pin.

///|
test "blackbox Q05-01..Q05-09 & Q14-30 end-to-end public API workflow" {
  let bin_bytes = b"\x7fELF-blackbox-z3-bin"
  let bin_sha = @agentic_toolchain.sha256_bytes_hex(bin_bytes)
  let lane_text = "[lane]\nname = \"proof\"\nreferenced_tools = [\"z3\"]\n"
  let lane = @agentic_toolchain.parse_lane_lock_toml(
    "lanes/proof.lock",
    lane_text,
  )
  let core : @agentic_toolchain.CoreLockRegistry = {
    lock_path: "toolchain.lock",
    lock_sha256: @agentic_toolchain.sha256_utf8_hex("blackbox-core"),
    supported_arches: [
      @agentic_toolchain.LockArch::LinuxX86_64,
      @agentic_toolchain.LockArch::LinuxAarch64,
    ],
    tools: [
      {
        tool: "z3",
        version: "5.5.0",
        pins: { x86_64: Some(bin_sha), aarch64: Some("NEEDS-RUN") },
        artifact_url: None,
      },
    ],
    lane_bindings: [
      { lane: "proof", path: "lanes/proof.lock", sha256: lane.sha256 },
    ],
    scoped_overrides: [],
    machine_int_prelude_sha256: Some(
      @agentic_toolchain.pinned_machine_int_prelude_sha256,
    ),
  }
  let resolved = @agentic_toolchain.resolve_core_and_lane_locks(
    core,
    [lane],
    target_lane="proof",
  )
  assert_true(
    @agentic_toolchain.is_valid_toolchain_digest(resolved.toolchain_digest),
  )

  // Q05-04 doctor pass & fail
  let doc_ok = @agentic_toolchain.doctor_verify_tool_bytes(
    resolved,
    @agentic_toolchain.LockArch::LinuxX86_64,
    "z3",
    "5.5.0",
    Some(bin_bytes),
  )
  assert_eq(doc_ok.verdict, @agentic_toolchain.LockVerdict::Passed)
  let doc_bad = @agentic_toolchain.doctor_verify_tool_bytes(
    resolved,
    @agentic_toolchain.LockArch::LinuxX86_64,
    "z3",
    "5.5.0",
    Some(b"wrong-bytes"),
  )
  assert_eq(doc_bad.verdict, @agentic_toolchain.LockVerdict::Failed)

  // Q05-05 backend pre-exec pass & tool-error
  let pre_bad = @agentic_toolchain.backend_preexec_verify_bytes(
    resolved,
    @agentic_toolchain.LockArch::LinuxX86_64,
    {
      tool: "z3",
      binary_path: "/bin/z3",
      args: [],
      cwd: None,
      env: [],
    },
    Some(b"wrong-bytes"),
  )
  assert_eq(pre_bad.verdict, @agentic_toolchain.LockVerdict::ToolError)

  // Q05-06 release gate NEEDS-RUN on aarch64 fails, x86_64 passes
  assert_eq(
    @agentic_toolchain.evaluate_release_gate_lock(
      resolved,
      @agentic_toolchain.LockArch::LinuxX86_64,
      ["z3"],
    ).verdict,
    @agentic_toolchain.LockVerdict::Passed,
  )
  assert_eq(
    @agentic_toolchain.evaluate_release_gate_lock(
      resolved,
      @agentic_toolchain.LockArch::LinuxAarch64,
      ["z3"],
    ).verdict,
    @agentic_toolchain.LockVerdict::Failed,
  )

  // Q05-09 pure installer checksum verification
  assert_eq(
    @agentic_toolchain.installer_verify_artifact_bytes(
      resolved,
      @agentic_toolchain.LockArch::LinuxX86_64,
      "z3",
      "/opt/bin/z3",
      bin_bytes,
    ).verdict,
    @agentic_toolchain.LockVerdict::Passed,
  )
  assert_eq(
    @agentic_toolchain.installer_verify_artifact_bytes(
      resolved,
      @agentic_toolchain.LockArch::LinuxX86_64,
      "z3",
      "/opt/bin/z3",
      b"corrupt",
    ).verdict,
    @agentic_toolchain.LockVerdict::Failed,
  )

  // Q14-30 prelude pin pure verification
  let prelude_sample = b"prelude-content"
  let prelude_sha = @agentic_toolchain.sha256_bytes_hex(prelude_sample)
  assert_true(
    @agentic_toolchain.verify_machine_int_prelude_bytes(
      Some(prelude_sha),
      "prelude.mlw",
      Some(prelude_sample),
    ).moon_prove_allowed,
  )
  assert_false(
    @agentic_toolchain.verify_machine_int_prelude_bytes(
      Some(prelude_sha),
      "prelude.mlw",
      Some(b"tampered"),
    ).moon_prove_allowed,
  )
}
