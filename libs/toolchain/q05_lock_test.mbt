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
    declared_readers: [],
    reader_conformance: [],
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

///|
test "blackbox W1-07 / Q03-03: reader conformance gate enforces verified published corpus digest on core and scoped overrides" {
  let (corpus_bytes, corpus_sha, corpus_count) = @agentic_toolchain.load_published_ears_vectors_corpus_file(
    "../identity/corpus/ears_digest_vectors.json",
  )
  assert_eq(corpus_sha, @agentic_toolchain.published_ears_vectors_sha256)
  assert_eq(corpus_count, 21)

  let drwatt_core_sha = "7b88abcc17e7befe2ed2629a72104d4102a30d2091d0b1514f89d457c16d2dce"
  let drwatt_ov_sha = "9999999999999999999999999999999999999999999999999999999999999999"
  let lane_toml =
    #|[lane]
    #|name = "spec"
    #|referenced_tools = []
    #|
    #|[override.drwatt]
    #|version = "0.3.1"
    #|binary_sha256_linux_x86_64 = "9999999999999999999999999999999999999999999999999999999999999999"
    #|
  let lane = @agentic_toolchain.parse_lane_lock_toml("lanes/spec.lock", lane_toml)
  let core : @agentic_toolchain.CoreLockRegistry = {
    lock_path: "toolchain.lock",
    lock_sha256: @agentic_toolchain.sha256_utf8_hex("w1-07-blackbox-core"),
    supported_arches: [@agentic_toolchain.LockArch::LinuxX86_64],
    tools: [
      {
        tool: "drwatt",
        version: "0.3.0",
        pins: { x86_64: Some(drwatt_core_sha), aarch64: Some("NEEDS-RUN") },
        artifact_url: None,
      },
    ],
    lane_bindings: [{ lane: "spec", path: "lanes/spec.lock", sha256: lane.sha256 }],
    scoped_overrides: [
      {
        lane: "spec",
        tool: "drwatt",
        version: "0.3.1",
        pins: { x86_64: Some(drwatt_ov_sha), aarch64: None },
        reason: "Spec lane reader override",
      },
    ],
    machine_int_prelude_sha256: None,
    declared_readers: [],
    reader_conformance: [],
  }
  let core_rec : @agentic_toolchain.ReaderConformanceRecord = {
    reader_name: "drwatt",
    reader_binary_sha256: drwatt_core_sha,
    vectors_sha256: corpus_sha,
    verdict: @agentic_toolchain.LockVerdict::Passed,
    passed_count: 21,
    total_count: 21,
    failures: [],
    corpus_bytes: Some(corpus_bytes),
  }
  let ov_rec : @agentic_toolchain.ReaderConformanceRecord = {
    ..core_rec,
    reader_binary_sha256: drwatt_ov_sha,
  }
  // Core record alone rejects because scoped override drwatt binary lacks conformance!
  let ov_rejected = try {
    ignore(
      @agentic_toolchain.resolve_core_and_lane_locks(
        core,
        [lane],
        target_lane="spec",
        reader_conformance=[core_rec],
        published_corpus_bytes=corpus_bytes,
      ),
    )
    false
  } catch {
    @agentic_toolchain.LockModelError::ReaderConformanceRejected(tool~, ..) =>
      tool == "drwatt"
    _ => false
  }
  assert_true(ov_rejected)

  // Both core and override binaries verified -> resolves cleanly!
  let resolved = @agentic_toolchain.resolve_core_and_lane_locks(
    core,
    [lane],
    target_lane="spec",
    reader_conformance=[core_rec, ov_rec],
    published_corpus_bytes=corpus_bytes,
  )
  match resolved.find_tool("drwatt") {
    Some(p) => assert_eq(p.pins.x86_64, Some(drwatt_ov_sha))
    None => fail("expected resolved drwatt override pin")
  }
}

///|
test "blackbox W1-09: directory-derived machine-int prelude pin and verified command entry points" {
  let moon_bytes = b"\x7fELF-blackbox-moon-bin"
  let moon_sha = @agentic_toolchain.sha256_bytes_hex(moon_bytes)
  let prelude_bytes = b"(* blackbox machine-int prelude *)\n"
  let prelude_sha = @agentic_toolchain.sha256_bytes_hex(prelude_bytes)
  let toml = "[moonbit]\narches = [\"linux-x86_64\", \"linux-aarch64\"]\nmoon = \"0.1.20261207\"\nmoon_binary_sha256_linux_x86_64 = \"" +
    moon_sha +
    "\"\nmoon_binary_sha256_linux_aarch64 = \"NEEDS-RUN\"\n\n[prelude]\nmachine_int_prelude_sha256 = \"" +
    prelude_sha +
    "\"\n"
  let core = @agentic_toolchain.parse_core_lock_toml("toolchain.lock", toml)
  assert_eq(core.machine_int_prelude_sha256, Some(prelude_sha))
  let resolved = @agentic_toolchain.resolve_core_and_lane_locks(core, [])
  assert_eq(
    @agentic_toolchain.derive_machine_int_prelude_file("/opt/prelude/"),
    Some("/opt/prelude/moonbit_builtin_prelude.mlw"),
  )
  assert_eq(@agentic_toolchain.derive_machine_int_prelude_file("../bad"), None)
  // Missing prelude file on disk fails closed
  assert_true(
    @agentic_toolchain.cmd_prove_machine_int_for_dir(
      resolved,
      "_nonexistent_prelude_dir_w1_09",
      frozen=true,
    ) is Err(_),
  )
}
