///|
/// Executable positive and negative tests for `libs/toolchain/runner` verifying
/// active-architecture binary SHA-256 enforcement (`Q05-04/05/07/08/09`) and
/// directory-derived machine-integer prelude verification (`Q14-30`).

///|
fn make_runner_fixture_lock(
  moon_bytes : Bytes,
  prelude_sha : String?,
) -> @tc.ResolvedLock {
  let moon_sha = @tc.sha256_bytes_hex(moon_bytes)
  let prelude_section = match prelude_sha {
    Some(h) => "\n[prelude]\nmachine_int_prelude_sha256 = \"" + h + "\"\n"
    None => ""
  }
  let toml = "[moonbit]\narches = [\"linux-x86_64\", \"linux-aarch64\"]\nmoon = \"0.1.20261207\"\nmoon_binary_sha256_linux_x86_64 = \"" +
    moon_sha +
    "\"\nmoon_binary_sha256_linux_aarch64 = \"NEEDS-RUN\"\n" +
    prelude_section
  let core = try! @tc.parse_core_lock_toml("toolchain.lock", toml)
  try! @tc.resolve_core_and_lane_locks(core, [])
}

///|
test "W1-09 runner: doctor, m0_check, tool exec, install, and machine-int prove enforce active-arch sha256 and prelude dir" {
  let moon_bytes = b"\x7fELF-runner-pinned-moon-binary"
  let prelude_bytes = b"(* runner verified machine-int prelude *)\n"
  let prelude_sha = @tc.sha256_bytes_hex(prelude_bytes)
  let lock = make_runner_fixture_lock(moon_bytes, Some(prelude_sha))
  let lock_no_prelude = make_runner_fixture_lock(moon_bytes, None)

  let bin_path = "_w1_09_runner_moon.bin"
  let install_target = "_w1_09_runner_installed_moon.bin"
  let prelude_dir = "_w1_09_runner_prelude_dir"
  let prelude_file = prelude_dir + "/moonbit_builtin_prelude.mlw"
  let other_file = "_w1_09_runner_other_prelude.mlw"
  try @fs.remove_file(bin_path) catch { _ => () }
  try @fs.remove_file(install_target) catch { _ => () }
  try @fs.remove_file(prelude_file) catch { _ => () }
  try @fs.remove_file(other_file) catch { _ => () }
  try @fs.create_dir(prelude_dir) catch { _ => () }

  @fs.write_bytes_to_file(bin_path, moon_bytes)
  @fs.write_bytes_to_file(prelude_file, prelude_bytes)
  @fs.write_bytes_to_file(other_file, prelude_bytes)

  // 1. Q05-04 runner_doctor: passes for authentic binary on x86_64, fails on aarch64 NEEDS-RUN & tampered binary.
  let doc_ok = runner_doctor(lock, @tc.LockArch::LinuxX86_64, [
    {
      tool: "moon",
      reported_version: "0.1.20261207",
      binary_bytes: None,
      binary_path: Some(bin_path),
    },
  ])
  assert_eq(doc_ok.verdict, @tc.LockVerdict::Passed)
  let doc_arm_bad = runner_doctor(lock, @tc.LockArch::LinuxAarch64, [
    {
      tool: "moon",
      reported_version: "0.1.20261207",
      binary_bytes: None,
      binary_path: Some(bin_path),
    },
  ])
  assert_eq(doc_arm_bad.verdict, @tc.LockVerdict::Failed)

  // 2. Q05-05 runner_m0_check: executes valid binary once, aborts with ToolError on tampered binary.
  let mut exec_count = 0
  let mut seen_prog = ""
  let ok_m0 = runner_m0_check(
    lock,
    @tc.LockArch::LinuxX86_64,
    bin_path,
    ".",
    fn(cmd) {
      exec_count = exec_count + 1
      seen_prog = cmd.program
      @tc.LockVerdict::Passed
    },
  )
  assert_eq(exec_count, 1)
  assert_eq(seen_prog, bin_path)
  assert_true(ok_m0.executed)
  assert_eq(ok_m0.verdict, @tc.LockVerdict::Passed)

  // 3. Q14-30 + Q05-05 runner_prove_machine_int:
  // (a) Valid derived prelude dir + valid binary -> executes once with exact clean override dir.
  let mut prove_runs = 0
  let mut exported_override = ""
  let prove_ok = runner_prove_machine_int(
    lock,
    @tc.LockArch::LinuxX86_64,
    bin_path,
    prelude_dir,
    fn(cmd) {
      prove_runs = prove_runs + 1
      for kv in cmd.env {
        if kv.0 == "MOON_PROVE_PRELUDE_OVERRIDE" {
          exported_override = kv.1
        }
      }
      @tc.LockVerdict::Proved
    },
  )
  assert_eq(prove_runs, 1)
  assert_eq(exported_override, prelude_dir)
  assert_true(prove_ok is Ok(_))

  // (b) Differing prelude file vs exported prelude_dir -> rejected before execution!
  let prove_diff_dir = runner_prove_machine_int(
    lock,
    @tc.LockArch::LinuxX86_64,
    bin_path,
    prelude_dir,
    fn(_) {
      prove_runs = prove_runs + 1
      @tc.LockVerdict::Proved
    },
    prelude_file_path=other_file,
  )
  assert_eq(prove_runs, 1)
  assert_true(prove_diff_dir is Err(_))

  // (c) Missing prelude pin in lock -> rejected before execution!
  let prove_missing_pin = runner_prove_machine_int(
    lock_no_prelude,
    @tc.LockArch::LinuxX86_64,
    bin_path,
    prelude_dir,
    fn(_) {
      prove_runs = prove_runs + 1
      @tc.LockVerdict::Proved
    },
  )
  assert_eq(prove_runs, 1)
  assert_true(prove_missing_pin is Err(_))

  // (d) Tampered moon binary on disk -> runner_prove_machine_int and runner_m0_check abort with ToolError and 0 runs!
  @fs.write_bytes_to_file(bin_path, b"\x7fELF-TAMPERED-MOON")
  let prove_tampered_bin = runner_prove_machine_int(
    lock,
    @tc.LockArch::LinuxX86_64,
    bin_path,
    prelude_dir,
    fn(_) {
      prove_runs = prove_runs + 1
      @tc.LockVerdict::Proved
    },
  )
  assert_eq(prove_runs, 1)
  match prove_tampered_bin {
    Ok(pre) => {
      assert_false(pre.executed)
      assert_eq(pre.verdict, @tc.LockVerdict::ToolError)
    }
    Err(_) => fail("expected binary ToolError after valid prelude check")
  }
  let bad_m0 = runner_m0_check(
    lock,
    @tc.LockArch::LinuxX86_64,
    bin_path,
    ".",
    fn(_) {
      exec_count = exec_count + 1
      @tc.LockVerdict::Passed
    },
  )
  assert_eq(exec_count, 1)
  assert_false(bad_m0.executed)
  assert_eq(bad_m0.verdict, @tc.LockVerdict::ToolError)

  // 4. Q05-07 / Q05-08 / Q05-09 runner install compliance & verified installer:
  let ci_bad = runner_verify_ci_install(lock, @tc.LockArch::LinuxX86_64, [
    {
      tool: "rogue-tool",
      source: "curl-upstream",
      declared_sha256: None,
      pinned_from_lock: false,
    },
  ])
  assert_eq(ci_bad.verdict, @tc.LockVerdict::Failed)
  let cont_ok = runner_verify_container_install(
    lock,
    @tc.LockArch::LinuxX86_64,
    [
      {
        tool: "moon",
        source: "toolchain.lock",
        declared_sha256: Some(@tc.sha256_bytes_hex(moon_bytes)),
        pinned_from_lock: true,
      },
    ],
  )
  assert_eq(cont_ok.verdict, @tc.LockVerdict::Passed)
  let inst_bad = runner_install_binary(
    lock,
    @tc.LockArch::LinuxX86_64,
    "moon",
    install_target,
    b"corrupt-moon-bytes",
  )
  assert_eq(inst_bad.verdict, @tc.LockVerdict::Failed)
  assert_false(inst_bad.wrote_target)
  assert_false(@fs.path_exists(install_target))
  let inst_ok = runner_install_binary(
    lock,
    @tc.LockArch::LinuxX86_64,
    "moon",
    install_target,
    moon_bytes,
  )
  assert_eq(inst_ok.verdict, @tc.LockVerdict::Passed)
  assert_true(inst_ok.wrote_target)

  // Cleanup fixtures
  try @fs.remove_file(bin_path) catch { _ => () }
  try @fs.remove_file(install_target) catch { _ => () }
  try @fs.remove_file(prelude_file) catch { _ => () }
  try @fs.remove_file(other_file) catch { _ => () }
  try @fs.remove_dir(prelude_dir) catch { _ => () }
}

///|
test "W1-09 r3 runner: mandatory active-arch moon pin and single lane-resolved lock reuse" {
  let core_moon_bytes = b"\x7fELF-runner-core-moon"
  let lane_moon_bytes = b"\x7fELF-runner-lane-moon"
  let core_moon_sha = @tc.sha256_bytes_hex(core_moon_bytes)
  let lane_moon_sha = @tc.sha256_bytes_hex(lane_moon_bytes)
  let prelude_bytes = b"(* runner r3 single-lock prelude *)\n"
  let prelude_sha = @tc.sha256_bytes_hex(prelude_bytes)

  let core_bin = "_w1_09_r3_runner_core_moon.bin"
  let lane_bin = "_w1_09_r3_runner_lane_moon.bin"
  let pdir = "_w1_09_r3_runner_pdir"
  let pfile = pdir + "/moonbit_builtin_prelude.mlw"
  try @fs.remove_file(core_bin) catch { _ => () }
  try @fs.remove_file(lane_bin) catch { _ => () }
  try @fs.remove_file(pfile) catch { _ => () }
  try @fs.create_dir(pdir) catch { _ => () }
  @fs.write_bytes_to_file(core_bin, core_moon_bytes)
  @fs.write_bytes_to_file(lane_bin, lane_moon_bytes)
  @fs.write_bytes_to_file(pfile, prelude_bytes)

  let lane_toml = "[lane]\nname = \"proof\"\nreferenced_tools = []\n\n[override.moon]\nversion = \"0.1.20261207-lane\"\nbinary_sha256_linux_x86_64 = \"" +
    lane_moon_sha +
    "\"\n"
  let lane_sha = @tc.sha256_utf8_hex(lane_toml)
  let core_toml = "[moonbit]\narches = [\"linux-x86_64\", \"linux-aarch64\"]\nmoon = \"0.1.20261207\"\nmoon_binary_sha256_linux_x86_64 = \"" +
    core_moon_sha +
    "\"\n\n[prelude]\nmachine_int_prelude_sha256 = \"" +
    prelude_sha +
    "\"\n\n[lane_bindings.proof]\npath = \"lanes/proof.lock\"\nsha256 = \"" +
    lane_sha +
    "\"\n\n[scoped_override.proof.moon]\nversion = \"0.1.20261207-lane\"\nbinary_sha256_linux_x86_64 = \"" +
    lane_moon_sha +
    "\"\nreason = \"proof lane moon pin\"\n"

  // 1. Invalid/malformed lock -> ToolError with 0 executions!
  let mut runs = 0
  let bad_lock_res = runner_resolve_and_m0_check(
    "toolchain.lock",
    "[moonbit\nbroken_toml\n",
    [],
    None,
    @tc.LockArch::LinuxX86_64,
    lane_bin,
    ".",
    fn(_) {
      runs = runs + 1
      @tc.LockVerdict::Passed
    },
  )
  assert_eq(runs, 0)
  assert_false(bad_lock_res.executed)
  assert_eq(bad_lock_res.verdict, @tc.LockVerdict::ToolError)

  // 2. Valid lock with NO moon pin -> ToolError with 0 executions!
  let no_moon_res = runner_resolve_and_m0_check(
    "toolchain.lock",
    "[moonbit]\narches = [\"linux-x86_64\"]\n",
    [],
    None,
    @tc.LockArch::LinuxX86_64,
    lane_bin,
    ".",
    fn(_) {
      runs = runs + 1
      @tc.LockVerdict::Passed
    },
  )
  assert_eq(runs, 0)
  assert_false(no_moon_res.executed)
  assert_eq(no_moon_res.verdict, @tc.LockVerdict::ToolError)

  // 3. Single lane-resolved lock for prove --machine-int:
  //    (a) Core binary rejected under lane "proof" (0 executions)!
  let core_under_lane = runner_resolve_and_prove_machine_int(
    "toolchain.lock",
    core_toml,
    [("lanes/proof.lock", lane_toml)],
    Some("proof"),
    @tc.LockArch::LinuxX86_64,
    core_bin,
    pdir,
    fn(_) {
      runs = runs + 1
      @tc.LockVerdict::Proved
    },
  )
  assert_eq(runs, 0)
  match core_under_lane {
    Ok(pre) => {
      assert_false(pre.executed)
      assert_eq(pre.verdict, @tc.LockVerdict::ToolError)
    }
    Err(_) => fail("expected binary ToolError for core_bin under proof lane")
  }

  //    (b) Lane-overridden moon binary accepted with exact derived prelude override!
  let mut got_override = ""
  let lane_ok = runner_resolve_and_prove_machine_int(
    "toolchain.lock",
    core_toml,
    [("lanes/proof.lock", lane_toml)],
    Some("proof"),
    @tc.LockArch::LinuxX86_64,
    lane_bin,
    pdir,
    fn(cmd) {
      runs = runs + 1
      for kv in cmd.env {
        if kv.0 == "MOON_PROVE_PRELUDE_OVERRIDE" {
          got_override = kv.1
        }
      }
      @tc.LockVerdict::Proved
    },
  )
  assert_eq(runs, 1)
  assert_eq(got_override, pdir)
  match lane_ok {
    Ok(pre) => {
      assert_true(pre.executed)
      assert_eq(pre.verdict, @tc.LockVerdict::Proved)
    }
    Err(_) => fail("expected lane-resolved prove --machine-int to succeed")
  }

  try @fs.remove_file(core_bin) catch { _ => () }
  try @fs.remove_file(lane_bin) catch { _ => () }
  try @fs.remove_file(pfile) catch { _ => () }
  try @fs.remove_dir(pdir) catch { _ => () }
}
