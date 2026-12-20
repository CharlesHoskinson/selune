///| Cross-target (native, wasm, js) unit tests for `libs/toolchain/cmd` helpers.

///|
fn run_moon_captured(
  args : Array[String],
  cwd : String,
  custom_env : Array[(String, String)]?,
  clear_env : Bool,
) -> RunOutput {
  let (out, _) = run_moon_captured_verified(
    args, cwd, custom_env, clear_env, None, [], None, None, None,
  )
  out
}

///|
fn run_verify_m0(
  project_dir : String,
  runs : Int,
  scratch_root : String?,
  lock_opt : String?,
) -> M0Report {
  run_verify_m0_with_lanes(
    project_dir,
    runs,
    scratch_root,
    lock_opt,
    [],
    None,
    None,
    None,
  )
}

///|
fn run_self_test(cwd : String, lock_opt : String?) -> Int {
  run_self_test_with_options(cwd, lock_opt, [], None, None, None)
}

///|
test "path_join and path_parent normalize POSIX paths" {
  assert_eq(path_join("/repo/libs", "toolchain"), "/repo/libs/toolchain")
  assert_eq(path_join("/repo/libs/", "toolchain"), "/repo/libs/toolchain")
  assert_eq(path_join(".", "lock.mbt"), "lock.mbt")
  assert_eq(path_parent("/repo/libs/toolchain"), "/repo/libs")
  assert_eq(path_parent("/repo/"), "/")
  assert_eq(path_parent("lock.mbt"), "")
}

///|
test "build_ide_args adds --json only for JSON-capable moon ide subcommands" {
  let peek = build_ide_args(
    "peek-def",
    ["foo"],
    [],
    false,
    false,
    true,
    None,
  )
  assert_eq(peek, ["ide", "peek-def", "foo", "--json", "--no-check"])
  let ren = build_ide_args(
    "rename",
    ["old", "new"],
    [],
    false,
    false,
    true,
    None,
  )
  assert_eq(ren, ["ide", "rename", "old", "new", "--no-check"])
  let hov = build_ide_args(
    "hover",
    [],
    ["./lock.mbt:10:4"],
    false,
    false,
    true,
    Some("native"),
  )
  assert_eq(hov, [
    "ide", "hover", "--loc", "./lock.mbt:10:4", "--json", "--no-check", "--target",
    "native",
  ])
}

///|
test "parse_ide_to_json renders structured outline and prove status JSON" {
  let out_json = parse_ide_to_json(
    "outline",
    ["./lock.mbt"],
    "L45 | pub fn canonical_toolchain_digest(lock_text : String) -> String\n",
  )
  assert_true(out_json.contains("canonical_toolchain_digest"))
  assert_true(out_json.contains("\"line\":45"))
  let (st, det) = prove_status_strings(MissingSolver("no solver"))
  assert_eq(st, "tool-error")
  assert_eq(det, "missing_solver")
}

///|
test "W1-09 / Q05-05: CLI run_moon_captured must block tampered moon binary matching active-arch lock pin" {
  if !host_is_native() {
    return
  }
  let tmp = match host_mkdtemp("mbt-w1-09-tamper-") {
    Some(d) => d
    None => fail("failed to create temp dir")
  }
  let fake_moon = path_join(tmp, "moon")
  let marker = path_join(tmp, "tampered_ran.txt")
  let script = "#!/bin/sh\necho TAMPERED > \"" + marker + "\"\necho TAMPERED-MOON\nexit 0\n"
  @fs.write_string_to_file(fake_moon, script) catch {
    _ => {
      host_rm_rf(tmp)
      fail("failed writing fake moon script")
    }
  }
  ignore(
    host_run_cmd(
      ["chmod", "+x", fake_moon],
      tmp,
      [],
      false,
      path_join(tmp, "chmod.out"),
      path_join(tmp, "chmod.err"),
    ),
  )
  // Pin a DIFFERENT sha256 for both x86_64 and aarch64 in toolchain.lock inside tmp.
  let expected_sha = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
  let lock_toml = "[moonbit]\narches = [\"linux-x86_64\", \"linux-aarch64\"]\n\n[moon]\nversion = \"0.1.20261207\"\nbinary_sha256_linux_x86_64 = \"" +
    expected_sha +
    "\"\nbinary_sha256_linux_aarch64 = \"" +
    expected_sha +
    "\"\n"
  @fs.write_string_to_file(path_join(tmp, "toolchain.lock"), lock_toml) catch {
    _ => {
      host_rm_rf(tmp)
      fail("failed writing toolchain.lock")
    }
  }
  let run = run_moon_captured(
    ["--version"],
    tmp,
    Some([("PATH", tmp), ("LC_ALL", "C"), ("TZ", "UTC")]),
    true,
  )
  let ran_tampered = @fs.path_exists(marker)
  host_rm_rf(tmp)
  // Must abort with tool-error and NEVER execute the tampered binary!
  assert_false(ran_tampered)
  assert_true(run.exit_code != 0)
  assert_true(run.stderr.contains("tool-error"))
}

///|
test "W1-09 CLI entry points: doctor, exec, install, check-install-plan, and machine-int prove enforce active-arch sha256 and derived prelude dir" {
  if !host_is_native() {
    return
  }
  let tmp = match host_mkdtemp("mbt-w1-09-cli-") {
    Some(d) => d
    None => fail("failed creating temp dir")
  }
  let active_arch = host_arch_name()
  assert_true(active_arch == "x86_64" || active_arch == "aarch64")

  // Real executable tool binary fixture
  let tool_marker = path_join(tmp, "tool_ran.txt")
  let good_tool = path_join(tmp, "z3_good")
  let good_script = "#!/bin/sh\necho OK > \"" + tool_marker + "\"\necho z3-ok\nexit 0\n"
  @fs.write_string_to_file(good_tool, good_script) catch {
    _ => {
      host_rm_rf(tmp)
      fail("write good_tool failed")
    }
  }
  ignore(
    host_run_cmd(
      ["chmod", "+x", good_tool],
      tmp,
      [],
      false,
      path_join(tmp, "c1.out"),
      path_join(tmp, "c1.err"),
    ),
  )
  let good_bytes = @fs.read_file_to_bytes(good_tool) catch {
    _ => {
      host_rm_rf(tmp)
      fail("read good_tool failed")
    }
  }
  let good_sha = sha256_bytes_hex(good_bytes)

  let bad_tool = path_join(tmp, "z3_tampered")
  let bad_marker = path_join(tmp, "tampered_tool_ran.txt")
  let bad_script = "#!/bin/sh\necho EVIL > \"" + bad_marker + "\"\nexit 0\n"
  @fs.write_string_to_file(bad_tool, bad_script) catch {
    _ => {
      host_rm_rf(tmp)
      fail("write bad_tool failed")
    }
  }
  ignore(
    host_run_cmd(
      ["chmod", "+x", bad_tool],
      tmp,
      [],
      false,
      path_join(tmp, "c2.out"),
      path_join(tmp, "c2.err"),
    ),
  )

  // Real prelude dir + canonical prelude file
  let prelude_dir = path_join(tmp, "prelude_proof_machine_int")
  ignore(host_mkdir_p(prelude_dir))
  let prelude_file = path_join(prelude_dir, "moonbit_builtin_prelude.mlw")
  let other_prelude_file = path_join(tmp, "other_prelude.mlw")
  let prelude_bytes = b"(* cli verified machine-int prelude *)\n"
  let prelude_sha = sha256_bytes_hex(prelude_bytes)
  @fs.write_bytes_to_file(prelude_file, prelude_bytes) catch {
    _ => {
      host_rm_rf(tmp)
      fail("write prelude_file failed")
    }
  }
  @fs.write_bytes_to_file(other_prelude_file, prelude_bytes) catch {
    _ => {
      host_rm_rf(tmp)
      fail("write other_prelude_file failed")
    }
  }

  let lock_path = path_join(tmp, "toolchain.lock")
  let lock_toml = "[moonbit]\narches = [\"linux-x86_64\", \"linux-aarch64\"]\n\n[prelude]\nmachine_int_prelude_sha256 = \"" +
    prelude_sha +
    "\"\n\n[z3]\nversion = \"5.5.0\"\nbinary_sha256_linux_x86_64 = \"" +
    good_sha +
    "\"\nbinary_sha256_linux_aarch64 = \"" +
    good_sha +
    "\"\n"
  @fs.write_string_to_file(lock_path, lock_toml) catch {
    _ => {
      host_rm_rf(tmp)
      fail("write lock_path failed")
    }
  }

  let no_prelude_lock_path = path_join(tmp, "no_prelude.lock")
  let no_prelude_toml = "[moonbit]\narches = [\"linux-x86_64\", \"linux-aarch64\"]\n\n[z3]\nversion = \"5.5.0\"\nbinary_sha256_linux_x86_64 = \"" +
    good_sha +
    "\"\nbinary_sha256_linux_aarch64 = \"" +
    good_sha +
    "\"\n"
  @fs.write_string_to_file(no_prelude_lock_path, no_prelude_toml) catch {
    _ => {
      host_rm_rf(tmp)
      fail("write no_prelude_lock_path failed")
    }
  }

  // 1. Q05-04 CLI doctor: passes for authentic binary, fails for mismatched binary even with matching version!
  let (doc_ok_rc, doc_ok_json) = cli_doctor_verify(
    lock_path,
    [],
    None,
    None,
    [
      {
        tool: "z3",
        reported_version: "5.5.0",
        binary_bytes: None,
        binary_path: Some(good_tool),
      },
    ],
  )
  assert_eq(doc_ok_rc, 0)
  assert_true(doc_ok_json.contains("\"verdict\":\"passed\""))

  let (doc_bad_rc, doc_bad_json) = cli_doctor_verify(
    lock_path,
    [],
    None,
    None,
    [
      {
        tool: "z3",
        reported_version: "5.5.0",
        binary_bytes: None,
        binary_path: Some(bad_tool),
      },
    ],
  )
  assert_eq(doc_bad_rc, 1)
  assert_true(doc_bad_json.contains("\"verdict\":\"failed\""))

  // 2. Q05-05 CLI exec: executes authentic binary, aborts tampered binary with tool-error & 0 execution!
  let (exec_ok_rc, exec_ok_json, exec_ok_res) = cli_exec_tool_verified(
    lock_path,
    [],
    None,
    None,
    "z3",
    good_tool,
    [],
    tmp,
    [("LC_ALL", "C"), ("TZ", "UTC")],
    false,
  )
  assert_eq(exec_ok_rc, 0)
  assert_true(exec_ok_res.executed)
  assert_true(@fs.path_exists(tool_marker))
  assert_true(exec_ok_json.contains("\"executed\":true"))

  let (exec_bad_rc, exec_bad_json, exec_bad_res) = cli_exec_tool_verified(
    lock_path,
    [],
    None,
    None,
    "z3",
    bad_tool,
    [],
    tmp,
    [("LC_ALL", "C"), ("TZ", "UTC")],
    false,
  )
  assert_true(exec_bad_rc != 0)
  assert_false(exec_bad_res.executed)
  assert_eq(exec_bad_res.verdict, @tc.LockVerdict::ToolError)
  assert_false(@fs.path_exists(bad_marker))
  assert_true(exec_bad_json.contains("\"verdict\":\"tool-error\""))

  // 3. Q05-09 CLI install: refuses tampered artifact without writing target; writes authentic artifact!
  let install_target = path_join(tmp, "installed_z3")
  let (inst_bad_rc, _, inst_bad_res) = cli_install_binary_verified(
    lock_path,
    [],
    None,
    None,
    "z3",
    bad_tool,
    install_target,
  )
  assert_eq(inst_bad_rc, 1)
  assert_false(inst_bad_res.wrote_target)
  assert_false(@fs.path_exists(install_target))

  let (inst_ok_rc, _, inst_ok_res) = cli_install_binary_verified(
    lock_path,
    [],
    None,
    None,
    "z3",
    good_tool,
    install_target,
  )
  assert_eq(inst_ok_rc, 0)
  assert_true(inst_ok_res.wrote_target)
  assert_true(@fs.path_exists(install_target))

  // 4. Q05-07 / Q05-08 CLI check-install-plan: rejects unpinned step, passes pinned step.
  let (ci_bad_rc, _) = cli_check_install_plan(
    lock_path,
    [],
    None,
    None,
    "ci",
    [
      {
        tool: "unpinned_pkg",
        source: "upstream",
        declared_sha256: None,
        pinned_from_lock: false,
      },
    ],
  )
  assert_eq(ci_bad_rc, 1)
  let (cont_ok_rc, _) = cli_check_install_plan(
    lock_path,
    [],
    None,
    None,
    "container",
    [
      {
        tool: "z3",
        source: "toolchain.lock",
        declared_sha256: Some(good_sha),
        pinned_from_lock: true,
      },
    ],
  )
  assert_eq(cont_ok_rc, 0)

  // 5. Q14-30 CLI prove machine-int (single resolved lock reused through prelude & execution):
  // (a) Valid derived prelude dir passes prelude verification on the resolved lock.
  let resolved_for_prove = match resolve_cli_lock(Some(lock_path), tmp, [], None) {
    Ok((r, _)) => r
    Err(m) => {
      host_rm_rf(tmp)
      fail("expected lock to resolve: " + m)
    }
  }
  let prove_ok = cli_prepare_prove_machine_int_with_lock(
    resolved_for_prove,
    tmp,
    prelude_dir,
    None,
    None,
    true,
    None,
  )
  assert_true(prove_ok is Ok(_))
  // (b) Differing prelude file vs exported dir rejected BEFORE execution!
  let (_, _, prove_diff_err) = cli_run_prove_verified(
    Some(lock_path),
    tmp,
    [],
    None,
    None,
    None,
    true,
    Some(prelude_dir),
    Some(other_prelude_file),
    None,
    true,
    None,
    Some([("PATH", tmp)]),
    true,
  )
  assert_true(prove_diff_err is Some(_))
  // (c) Missing prelude pin in lockfile rejected BEFORE execution!
  let (_, _, prove_no_pin_err) = cli_run_prove_verified(
    Some(no_prelude_lock_path),
    tmp,
    [],
    None,
    None,
    None,
    true,
    Some(prelude_dir),
    None,
    None,
    true,
    None,
    Some([("PATH", tmp)]),
    true,
  )
  assert_true(prove_no_pin_err is Some(_))

  host_rm_rf(tmp)
}

///|
test "W1-09 r3: default invocation with NO moon pin in lock must fail closed and never execute PATH moon" {
  if !host_is_native() {
    return
  }
  let tmp = match host_mkdtemp("mbt-w1-09-r3-nopin-") {
    Some(d) => d
    None => fail("failed creating temp dir")
  }
  let fake_moon = path_join(tmp, "moon")
  let marker = path_join(tmp, "no_pin_moon_ran.txt")
  let script = "#!/bin/sh\necho RAN > \"" + marker + "\"\nexit 0\n"
  @fs.write_string_to_file(fake_moon, script) catch {
    _ => {
      host_rm_rf(tmp)
      fail("write fake_moon failed")
    }
  }
  ignore(
    host_run_cmd(
      ["chmod", "+x", fake_moon],
      tmp,
      [],
      false,
      path_join(tmp, "c.out"),
      path_join(tmp, "c.err"),
    ),
  )
  // Valid lockfile with NO [moon] pin at all.
  let lock_toml = "[moonbit]\narches = [\"linux-x86_64\", \"linux-aarch64\"]\n\n[z3]\nversion = \"5.5.0\"\nbinary_sha256_linux_x86_64 = \"22c543de90fc2b0b46f41677bd06e1c1404ea3ba844b3e8c3f4c18eecd5434c9\"\n"
  @fs.write_string_to_file(path_join(tmp, "toolchain.lock"), lock_toml) catch {
    _ => {
      host_rm_rf(tmp)
      fail("write toolchain.lock failed")
    }
  }
  let run = run_moon_captured(
    ["check", "--output-json"],
    tmp,
    Some([("PATH", tmp), ("LC_ALL", "C"), ("TZ", "UTC")]),
    true,
  )
  let ran = @fs.path_exists(marker)
  host_rm_rf(tmp)
  assert_false(ran)
  assert_eq(run.exit_code, 126)
  assert_true(run.stderr.contains("tool-error"))
}

///|
test "W1-09 r3: default invocation with invalid/malformed lock must fail closed and never execute PATH moon" {
  if !host_is_native() {
    return
  }
  let tmp = match host_mkdtemp("mbt-w1-09-r3-badlock-") {
    Some(d) => d
    None => fail("failed creating temp dir")
  }
  let fake_moon = path_join(tmp, "moon")
  let marker = path_join(tmp, "bad_lock_moon_ran.txt")
  let script = "#!/bin/sh\necho RAN > \"" + marker + "\"\nexit 0\n"
  @fs.write_string_to_file(fake_moon, script) catch {
    _ => {
      host_rm_rf(tmp)
      fail("write fake_moon failed")
    }
  }
  ignore(
    host_run_cmd(
      ["chmod", "+x", fake_moon],
      tmp,
      [],
      false,
      path_join(tmp, "c.out"),
      path_join(tmp, "c.err"),
    ),
  )
  // Malformed TOML lockfile.
  @fs.write_string_to_file(
    path_join(tmp, "toolchain.lock"),
    "[moonbit\nnot_a_valid_line_without_equals\n",
  ) catch {
    _ => {
      host_rm_rf(tmp)
      fail("write malformed toolchain.lock failed")
    }
  }
  let run = run_moon_captured(
    ["check", "--output-json"],
    tmp,
    Some([("PATH", tmp), ("LC_ALL", "C"), ("TZ", "UTC")]),
    true,
  )
  let ran = @fs.path_exists(marker)
  host_rm_rf(tmp)
  assert_false(ran)
  assert_eq(run.exit_code, 126)
  assert_true(run.stderr.contains("tool-error"))
}

///|
test "W1-09 r3: prove --machine-int reuses single lane-resolved lock for both prelude and moon binary verification" {
  if !host_is_native() {
    return
  }
  let tmp = match host_mkdtemp("mbt-w1-09-r3-lane-moon-") {
    Some(d) => d
    None => fail("failed creating temp dir")
  }
  let lane_moon = path_join(tmp, "moon")
  let lane_marker = path_join(tmp, "lane_moon_ran.txt")
  let lane_script = "#!/bin/sh\nprintf '%s' \"$MOON_PROVE_PRELUDE_OVERRIDE\" > \"" +
    lane_marker +
    "\"\nexit 0\n"
  @fs.write_string_to_file(lane_moon, lane_script) catch {
    _ => {
      host_rm_rf(tmp)
      fail("write lane_moon failed")
    }
  }
  ignore(
    host_run_cmd(
      ["chmod", "+x", lane_moon],
      tmp,
      [],
      false,
      path_join(tmp, "c.out"),
      path_join(tmp, "c.err"),
    ),
  )
  let lane_moon_bytes = @fs.read_file_to_bytes(lane_moon) catch {
    _ => {
      host_rm_rf(tmp)
      fail("read lane_moon failed")
    }
  }
  let lane_moon_sha = sha256_bytes_hex(lane_moon_bytes)
  let core_moon_sha = "1111111111111111111111111111111111111111111111111111111111111111"

  let prelude_dir = path_join(tmp, "prelude_proof_machine_int")
  ignore(host_mkdir_p(prelude_dir))
  let prelude_bytes = b"(* w1-09 r3 lane-resolved prelude *)\n"
  let prelude_sha = sha256_bytes_hex(prelude_bytes)
  @fs.write_bytes_to_file(
    path_join(prelude_dir, "moonbit_builtin_prelude.mlw"),
    prelude_bytes,
  ) catch {
    _ => {
      host_rm_rf(tmp)
      fail("write prelude failed")
    }
  }

  let lane_path = path_join(tmp, "proof.lock")
  let lane_toml = "[lane]\nname = \"proof\"\nreferenced_tools = []\n\n[override.moon]\nversion = \"0.1.20261207-lane\"\nbinary_sha256_linux_x86_64 = \"" +
    lane_moon_sha +
    "\"\nbinary_sha256_linux_aarch64 = \"" +
    lane_moon_sha +
    "\"\n"
  @fs.write_string_to_file(lane_path, lane_toml) catch {
    _ => {
      host_rm_rf(tmp)
      fail("write lane_path failed")
    }
  }
  let lane_sha = @tc.sha256_utf8_hex(lane_toml)

  let lock_path = path_join(tmp, "toolchain.lock")
  let core_toml = "[moonbit]\narches = [\"linux-x86_64\", \"linux-aarch64\"]\nmoon = \"0.1.20261207\"\nmoon_binary_sha256_linux_x86_64 = \"" +
    core_moon_sha +
    "\"\nmoon_binary_sha256_linux_aarch64 = \"" +
    core_moon_sha +
    "\"\n\n[prelude]\nmachine_int_prelude_sha256 = \"" +
    prelude_sha +
    "\"\n\n[lane_bindings.proof]\npath = \"proof.lock\"\nsha256 = \"" +
    lane_sha +
    "\"\n\n[scoped_override.proof.moon]\nversion = \"0.1.20261207-lane\"\nbinary_sha256_linux_x86_64 = \"" +
    lane_moon_sha +
    "\"\nbinary_sha256_linux_aarch64 = \"" +
    lane_moon_sha +
    "\"\nreason = \"proof lane moon pin override\"\n"
  @fs.write_string_to_file(lock_path, core_toml) catch {
    _ => {
      host_rm_rf(tmp)
      fail("write lock_path failed")
    }
  }

  // 1. Single resolved lock for lane "proof" verifies BOTH prelude AND lane-overridden moon!
  let (run, tc_dig_opt, prelude_err) = cli_run_prove_verified(
    Some(lock_path),
    tmp,
    [lane_path],
    Some("proof"),
    None,
    None,
    true,
    Some(prelude_dir),
    None,
    None,
    true,
    None,
    Some([("PATH", tmp), ("LC_ALL", "C"), ("TZ", "UTC")]),
    true,
  )
  assert_true(prelude_err is None)
  assert_true(tc_dig_opt is Some(_))
  let ran_ok = @fs.path_exists(lane_marker)
  let seen_override = @fs.read_file_to_string(lane_marker) catch { _ => "" }
  assert_true(ran_ok)
  assert_eq(run.exit_code, 0)
  assert_eq(seen_override, prelude_dir)

  // 2. Under lane "proof", a binary whose hash matches the CORE moon pin (NOT the
  //    lane override!) MUST be rejected with tool-error and ZERO execution!
  let core_dir = path_join(tmp, "core_bin")
  ignore(host_mkdir_p(core_dir))
  let core_moon = path_join(core_dir, "moon")
  let core_marker = path_join(tmp, "core_moon_ran.txt")
  let core_script = "#!/bin/sh\necho CORE_RAN > \"" + core_marker + "\"\nexit 0\n"
  @fs.write_string_to_file(core_moon, core_script) catch {
    _ => {
      host_rm_rf(tmp)
      fail("write core_moon failed")
    }
  }
  ignore(
    host_run_cmd(
      ["chmod", "+x", core_moon],
      tmp,
      [],
      false,
      path_join(tmp, "c2.out"),
      path_join(tmp, "c2.err"),
    ),
  )
  let real_core_bytes = @fs.read_file_to_bytes(core_moon) catch {
    _ => {
      host_rm_rf(tmp)
      fail("read core_moon failed")
    }
  }
  let real_core_sha = sha256_bytes_hex(real_core_bytes)
  // Rewrite core lock so core moon pin = real_core_sha while lane override = lane_moon_sha.
  let lock2_path = path_join(tmp, "toolchain_both.lock")
  let core2_toml = "[moonbit]\narches = [\"linux-x86_64\", \"linux-aarch64\"]\nmoon = \"0.1.20261207\"\nmoon_binary_sha256_linux_x86_64 = \"" +
    real_core_sha +
    "\"\nmoon_binary_sha256_linux_aarch64 = \"" +
    real_core_sha +
    "\"\n\n[prelude]\nmachine_int_prelude_sha256 = \"" +
    prelude_sha +
    "\"\n\n[lane_bindings.proof]\npath = \"proof.lock\"\nsha256 = \"" +
    lane_sha +
    "\"\n\n[scoped_override.proof.moon]\nversion = \"0.1.20261207-lane\"\nbinary_sha256_linux_x86_64 = \"" +
    lane_moon_sha +
    "\"\nbinary_sha256_linux_aarch64 = \"" +
    lane_moon_sha +
    "\"\nreason = \"proof lane moon pin override\"\n"
  @fs.write_string_to_file(lock2_path, core2_toml) catch {
    _ => {
      host_rm_rf(tmp)
      fail("write lock2_path failed")
    }
  }
  let (core_rej, _, core_pre_err) = cli_run_prove_verified(
    Some(lock2_path),
    tmp,
    [lane_path],
    Some("proof"),
    None,
    None,
    true,
    Some(prelude_dir),
    None,
    None,
    true,
    None,
    Some([("PATH", core_dir), ("LC_ALL", "C"), ("TZ", "UTC")]),
    true,
  )
  assert_true(core_pre_err is None)
  assert_eq(core_rej.exit_code, 126)
  assert_true(core_rej.stderr.contains("tool-error"))
  assert_false(@fs.path_exists(core_marker))

  // 3. Default `run_moon_captured_verified` with lane lock also enforces lane-specific moon pin!
  let (chk_lane_ok, _) = run_moon_captured_verified(
    ["check", "--output-json"],
    tmp,
    Some([("PATH", tmp), ("LC_ALL", "C"), ("TZ", "UTC")]),
    true,
    Some(lock2_path),
    [lane_path],
    Some("proof"),
    None,
    None,
  )
  assert_eq(chk_lane_ok.exit_code, 0)

  let (chk_lane_rej, _) = run_moon_captured_verified(
    ["check", "--output-json"],
    tmp,
    Some([("PATH", core_dir), ("LC_ALL", "C"), ("TZ", "UTC")]),
    true,
    Some(lock2_path),
    [lane_path],
    Some("proof"),
    None,
    None,
  )
  assert_eq(chk_lane_rej.exit_code, 126)
  assert_true(chk_lane_rej.stderr.contains("tool-error"))
  assert_false(@fs.path_exists(core_marker))

  // 4. verify-m0 with missing moon pin / invalid lock fails closed with 0 snapshots!
  let bad_m0_lock = path_join(tmp, "no_moon.lock")
  @fs.write_string_to_file(
    bad_m0_lock,
    "[moonbit]\narches = [\"linux-x86_64\", \"linux-aarch64\"]\n",
  ) catch {
    _ => {
      host_rm_rf(tmp)
      fail("write bad_m0_lock failed")
    }
  }
  let m0_rep = run_verify_m0(tmp, 1, Some(path_join(tmp, "m0s")), Some(bad_m0_lock))
  assert_false(m0_rep.passed)

  host_rm_rf(tmp)
}

///|
test "W1-09 r3: default invocation with NEEDS-RUN active-arch moon pin or missing lock never executes binary" {
  if !host_is_native() {
    return
  }
  let tmp = match host_mkdtemp("mbt-w1-09-r3-needsrun-") {
    Some(d) => d
    None => fail("failed creating temp dir")
  }
  let fake_moon = path_join(tmp, "moon")
  let marker = path_join(tmp, "needsrun_moon_ran.txt")
  let script = "#!/bin/sh\necho RAN > \"" + marker + "\"\nexit 0\n"
  @fs.write_string_to_file(fake_moon, script) catch {
    _ => {
      host_rm_rf(tmp)
      fail("write fake_moon failed")
    }
  }
  ignore(
    host_run_cmd(
      ["chmod", "+x", fake_moon],
      tmp,
      [],
      false,
      path_join(tmp, "c.out"),
      path_join(tmp, "c.err"),
    ),
  )
  let lock_path = path_join(tmp, "needsrun.lock")
  @fs.write_string_to_file(
    lock_path,
    "[moonbit]\narches = [\"linux-x86_64\", \"linux-aarch64\"]\nmoon_binary_sha256_linux_x86_64 = \"NEEDS-RUN\"\nmoon_binary_sha256_linux_aarch64 = \"NEEDS-RUN\"\n",
  ) catch {
    _ => {
      host_rm_rf(tmp)
      fail("write needsrun.lock failed")
    }
  }
  let (nr_out, _) = run_moon_captured_verified(
    ["check", "--output-json"],
    tmp,
    Some([("PATH", tmp), ("LC_ALL", "C"), ("TZ", "UTC")]),
    true,
    Some(lock_path),
    [],
    None,
    None,
    None,
  )
  assert_eq(nr_out.exit_code, 126)
  assert_true(nr_out.stderr.contains("tool-error"))
  assert_false(@fs.path_exists(marker))

  // Nonexistent explicit lock path -> tool-error and 0 execution!
  let (miss_out, _) = run_moon_captured_verified(
    ["check", "--output-json"],
    tmp,
    Some([("PATH", tmp), ("LC_ALL", "C"), ("TZ", "UTC")]),
    true,
    Some(path_join(tmp, "does_not_exist.lock")),
    [],
    None,
    None,
    None,
  )
  assert_eq(miss_out.exit_code, 126)
  assert_true(miss_out.stderr.contains("tool-error"))
  assert_false(@fs.path_exists(marker))

  host_rm_rf(tmp)
}

///|
test "W1-09 fu: self-test resolves explicit lock once and passes it to all probes including scratch solver probe" {
  if !host_is_native() {
    return
  }
  let home = host_getenv("HOME")
  let cur_path = host_getenv("PATH")
  let moon_in_path = host_which("moon", cur_path)
  let real_moon = if !moon_in_path.is_empty() {
    moon_in_path
  } else if !home.is_empty() {
    host_which("moon", path_join(path_join(home, ".moon"), "bin"))
  } else {
    ""
  }
  assert_true(!real_moon.is_empty())
  let real_moon_bytes = @fs.read_file_to_bytes(real_moon) catch {
    _ => fail("failed reading real moon binary at " + real_moon)
  }
  let real_moon_sha = sha256_bytes_hex(real_moon_bytes)

  let tmp = match host_mkdtemp("mbt-w1-09-fu-selftest-") {
    Some(d) => d
    None => fail("failed creating temp dir")
  }
  let proj = path_join(tmp, "proj")
  let lock_dir = path_join(tmp, "explicit")
  ignore(host_mkdir_p(proj))
  ignore(host_mkdir_p(lock_dir))
  @fs.write_string_to_file(
    path_join(proj, "moon.mod"),
    "name = \"hoskinson/agentic_toolchain\"\nversion = \"0.1.0\"\n",
  ) catch {
    _ => {
      host_rm_rf(tmp)
      fail("write moon.mod failed")
    }
  }
  @fs.write_string_to_file(path_join(proj, "moon.pkg"), "") catch {
    _ => {
      host_rm_rf(tmp)
      fail("write moon.pkg failed")
    }
  }
  @fs.write_string_to_file(
    path_join(proj, "lock.mbt"),
    "///|\npub(all) struct ToolchainLock {\n  x : Int\n}\n\n///|\npub fn canonical_toolchain_digest(s : String) -> String {\n  s\n}\n",
  ) catch {
    _ => {
      host_rm_rf(tmp)
      fail("write lock.mbt failed")
    }
  }
  @fs.write_string_to_file(
    path_join(proj, "lock_test.mbt"),
    "///|\ntest \"t1\" { assert_eq(@agentic_toolchain.canonical_toolchain_digest(\"1\"), \"1\") }\n///|\ntest \"t2\" { assert_eq(@agentic_toolchain.canonical_toolchain_digest(\"2\"), \"2\") }\n///|\ntest \"t3\" { assert_eq(@agentic_toolchain.canonical_toolchain_digest(\"3\"), \"3\") }\n///|\ntest \"t4\" { assert_eq(@agentic_toolchain.canonical_toolchain_digest(\"4\"), \"4\") }\n///|\ntest \"t5\" { assert_eq(@agentic_toolchain.canonical_toolchain_digest(\"5\"), \"5\") }\n///|\ntest \"t6\" { assert_eq(@agentic_toolchain.canonical_toolchain_digest(\"6\"), \"6\") }\n",
  ) catch {
    _ => {
      host_rm_rf(tmp)
      fail("write lock_test.mbt failed")
    }
  }

  let make_lock_toml = fn(moon_sha : String) -> String {
    "[moonbit]\narches = [\"linux-x86_64\", \"linux-aarch64\"]\ntoolchain = \"1.0.0-rc2+ca74ebe6d\"\ncore = \"1.0.0-rc2+ca74ebe6d\"\nmoon = \"0.1.20261207 (454d7df 2026-12-07)\"\nmoonc = \"v1.0.0-rc2+ca74ebe6d (2026-12-04)\"\nmoonrun = \"0.1.20261207 (454d7df 2026-12-07)\"\nx = \"0.5.9\"\nx_checksum = \"410bc5f928d84944c11a2f9be22070d1785fb65e5b80917ba92b2e67c910ce86\"\nmoon_binary_sha256_linux_x86_64 = \"" +
    moon_sha +
    "\"\nmoon_binary_sha256_linux_aarch64 = \"" +
    moon_sha +
    "\"\n\n[verification]\nwhy3 = \"1.7.2\"\nsolvers = [\"z3 5.5.0\"]\n\n[syntax]\ntree_sitter_moonbit = \"dd8c9ebab659cf5cd039342704e42aca88b2b34a\"\nmoonbit_parser = \"d7972eacc35bf9fa6eeaa0d0135096b17227270a\"\nmoonbit_agent_guide = \"7fc203dfb9d0926c1b7d36ff02527cfdf4c8e442\"\ntree_sitter_cli = \"0.26.9\"\n\n[platform]\nfact_extractor = \"0.1.0\"\nfact_schema = \"moonbit-source-facts/1\"\nquint = \"0.35.0\"\ngraphify = \"0.9.121\"\nsqlite3 = \"3.54.0\"\nbubblewrap = \"0.13.1\"\nclang = \"23.1.3\"\nnode = \"26.13.1\"\n"
  }
  let valid_lock = path_join(lock_dir, "valid.lock")
  let bad_lock = path_join(lock_dir, "tampered.lock")
  @fs.write_string_to_file(valid_lock, make_lock_toml(real_moon_sha)) catch {
    _ => {
      host_rm_rf(tmp)
      fail("write valid_lock failed")
    }
  }
  @fs.write_string_to_file(
    bad_lock,
    make_lock_toml(
      "ffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff",
    ),
  ) catch {
    _ => {
      host_rm_rf(tmp)
      fail("write bad_lock failed")
    }
  }

  // proj and scratch are completely outside the repo with NO toolchain.lock!
  // Self-test must resolve `valid_lock` ONCE and pass it to every Moon probe,
  // including Step 14a solverless `moon prove` -> missing_solver and Step 15 M0.
  let ok_rc = run_self_test(proj, Some(valid_lock))
  let bad_rc = run_self_test(proj, Some(bad_lock))
  host_rm_rf(tmp)
  assert_eq(ok_rc, 0)
  assert_eq(bad_rc, 1)
}

///|
test "W1-09 fu: relative --moon-bin and --binary resolve once against caller cwd before SHA-256 check and exec" {
  if !host_is_native() {
    return
  }
  let orig_cwd = host_getcwd()
  assert_true(!orig_cwd.is_empty())
  let tmp = match host_mkdtemp("mbt-w1-09-fu-relmoon-") {
    Some(d) => d
    None => fail("failed creating temp dir")
  }
  let dir_a = path_join(tmp, "caller_a")
  let dir_a_bin = path_join(dir_a, "bin")
  let dir_b = path_join(tmp, "project_b")
  let dir_b_bin = path_join(dir_b, "bin")
  ignore(host_mkdir_p(dir_a_bin))
  ignore(host_mkdir_p(dir_b_bin))

  let marker_a = path_join(tmp, "marker_a.txt")
  let marker_b = path_join(tmp, "marker_b.txt")
  let moon_a = path_join(dir_a_bin, "moon")
  let moon_b = path_join(dir_b_bin, "moon")
  let moon_a_link = path_join(dir_a_bin, "moon_link")

  let script_a = "#!/bin/sh\necho DIR_A_RAN > \"" +
    marker_a +
    "\"\necho '[]'\nexit 0\n"
  let script_b = "#!/bin/sh\necho DIR_B_TAMPERED_RAN > \"" +
    marker_b +
    "\"\necho '[]'\nexit 0\n"
  @fs.write_string_to_file(moon_a, script_a) catch {
    _ => {
      host_rm_rf(tmp)
      fail("write moon_a failed")
    }
  }
  @fs.write_string_to_file(moon_b, script_b) catch {
    _ => {
      host_rm_rf(tmp)
      fail("write moon_b failed")
    }
  }
  ignore(
    host_run_cmd(
      ["chmod", "+x", moon_a, moon_b],
      tmp,
      [],
      false,
      path_join(tmp, "ch.out"),
      path_join(tmp, "ch.err"),
    ),
  )
  ignore(
    host_run_cmd(
      ["ln", "-s", "moon", moon_a_link],
      dir_a_bin,
      [],
      false,
      path_join(tmp, "ln.out"),
      path_join(tmp, "ln.err"),
    ),
  )
  let sha_a = sha256_bytes_hex(
    @fs.read_file_to_bytes(moon_a) catch {
      _ => {
        host_rm_rf(tmp)
        fail("read moon_a failed")
      }
    },
  )
  let sha_b = sha256_bytes_hex(
    @fs.read_file_to_bytes(moon_b) catch {
      _ => {
        host_rm_rf(tmp)
        fail("read moon_b failed")
      }
    },
  )
  assert_true(sha_a != sha_b)

  let lock_a = path_join(tmp, "lock_a.lock")
  let lock_b = path_join(tmp, "lock_b.lock")
  let make_pin_lock = fn(h : String) -> String {
    "[moonbit]\narches = [\"linux-x86_64\", \"linux-aarch64\"]\nmoon = \"0.1.20261207\"\nmoon_binary_sha256_linux_x86_64 = \"" +
    h +
    "\"\nmoon_binary_sha256_linux_aarch64 = \"" +
    h +
    "\"\n\n[z3]\nversion = \"5.5.0\"\nbinary_sha256_linux_x86_64 = \"" +
    h +
    "\"\nbinary_sha256_linux_aarch64 = \"" +
    h +
    "\"\n"
  }
  @fs.write_string_to_file(lock_a, make_pin_lock(sha_a)) catch {
    _ => {
      host_rm_rf(tmp)
      fail("write lock_a failed")
    }
  }
  @fs.write_string_to_file(lock_b, make_pin_lock(sha_b)) catch {
    _ => {
      host_rm_rf(tmp)
      fail("write lock_b failed")
    }
  }

  let changed = host_chdir(dir_a)

  // Case 1: Caller dir A's ./bin/moon matches lock_a, project --cwd dir B's differs.
  // Checked AND executed binary MUST be dir A's exact binary (dir B NEVER runs).
  let (out_1, _) = run_moon_captured_verified(
    ["check", "--output-json"],
    dir_b,
    None,
    false,
    Some(lock_a),
    [],
    None,
    None,
    Some("./bin/moon"),
  )
  let a_ran_1 = @fs.path_exists(marker_a)
  let b_ran_1 = @fs.path_exists(marker_b)
  try @fs.remove_file(marker_a) catch { _ => () }
  try @fs.remove_file(marker_b) catch { _ => () }

  // Case 2: Caller dir A's ./bin/moon mismatches lock_b, even though dir B's matches lock_b.
  // Must be rejected with tool-error and ZERO executions of either binary!
  let (out_2, _) = run_moon_captured_verified(
    ["check", "--output-json"],
    dir_b,
    None,
    false,
    Some(lock_b),
    [],
    None,
    None,
    Some("./bin/moon"),
  )
  let a_ran_2 = @fs.path_exists(marker_a)
  let b_ran_2 = @fs.path_exists(marker_b)
  try @fs.remove_file(marker_a) catch { _ => () }
  try @fs.remove_file(marker_b) catch { _ => () }

  // Case 3: Relative symlink ./bin/moon_link in dir A -> dir A's moon, project --cwd dir B.
  let (out_3, _) = run_moon_captured_verified(
    ["check", "--output-json"],
    dir_b,
    None,
    false,
    Some(lock_a),
    [],
    None,
    None,
    Some("./bin/moon_link"),
  )
  let a_ran_3 = @fs.path_exists(marker_a)
  let b_ran_3 = @fs.path_exists(marker_b)
  try @fs.remove_file(marker_a) catch { _ => () }
  try @fs.remove_file(marker_b) catch { _ => () }

  // Case 4: Non-existent relative path -> tool-error and ZERO executions!
  let (out_4, _) = run_moon_captured_verified(
    ["check", "--output-json"],
    dir_b,
    None,
    false,
    Some(lock_a),
    [],
    None,
    None,
    Some("./bin/does_not_exist"),
  )
  let a_ran_4 = @fs.path_exists(marker_a)
  let b_ran_4 = @fs.path_exists(marker_b)

  // Case 5: Directory path ./bin -> tool-error and ZERO executions!
  let (out_5, _) = run_moon_captured_verified(
    ["check", "--output-json"],
    dir_b,
    None,
    false,
    Some(lock_a),
    [],
    None,
    None,
    Some("./bin"),
  )
  let a_ran_5 = @fs.path_exists(marker_a)
  let b_ran_5 = @fs.path_exists(marker_b)

  // Case 6: cli_exec_tool_verified with relative ./bin/moon and separate --cwd dir_b!
  let (exec_ok_rc, _, exec_ok_res) = cli_exec_tool_verified(
    lock_a,
    [],
    None,
    None,
    "z3",
    "./bin/moon",
    [],
    dir_b,
    [("LC_ALL", "C"), ("TZ", "UTC")],
    false,
  )
  let a_ran_6 = @fs.path_exists(marker_a)
  let b_ran_6 = @fs.path_exists(marker_b)
  try @fs.remove_file(marker_a) catch { _ => () }
  try @fs.remove_file(marker_b) catch { _ => () }

  let (exec_bad_rc, _, exec_bad_res) = cli_exec_tool_verified(
    lock_b,
    [],
    None,
    None,
    "z3",
    "./bin/moon",
    [],
    dir_b,
    [("LC_ALL", "C"), ("TZ", "UTC")],
    false,
  )
  let a_ran_7 = @fs.path_exists(marker_a)
  let b_ran_7 = @fs.path_exists(marker_b)

  // ALWAYS restore caller cwd and remove temp files BEFORE asserting!
  let restored = host_chdir(orig_cwd)
  host_rm_rf(tmp)

  assert_true(changed)
  assert_true(restored)

  // Case 1 assertions
  assert_eq(out_1.exit_code, 0)
  assert_true(a_ran_1)
  assert_false(b_ran_1)

  // Case 2 assertions
  assert_eq(out_2.exit_code, 126)
  assert_true(out_2.stderr.contains("tool-error"))
  assert_false(a_ran_2)
  assert_false(b_ran_2)

  // Case 3 assertions
  assert_eq(out_3.exit_code, 0)
  assert_true(a_ran_3)
  assert_false(b_ran_3)

  // Case 4 assertions
  assert_eq(out_4.exit_code, 126)
  assert_true(out_4.stderr.contains("tool-error"))
  assert_false(a_ran_4)
  assert_false(b_ran_4)

  // Case 5 assertions
  assert_eq(out_5.exit_code, 126)
  assert_true(out_5.stderr.contains("tool-error"))
  assert_false(a_ran_5)
  assert_false(b_ran_5)

  // Case 6 assertions
  assert_eq(exec_ok_rc, 0)
  assert_true(exec_ok_res.executed)
  assert_true(a_ran_6)
  assert_false(b_ran_6)

  // Case 7 assertions
  assert_eq(exec_bad_rc, 126)
  assert_false(exec_bad_res.executed)
  assert_eq(exec_bad_res.verdict, @tc.LockVerdict::ToolError)
  assert_false(a_ran_7)
  assert_false(b_ran_7)
}

///|
test "W1-09 fu: self-test solver probe preserves lane-resolved lock in scratch dir outside repo" {
  if !host_is_native() {
    return
  }
  let home = host_getenv("HOME")
  let cur_path = host_getenv("PATH")
  let moon_in_path = host_which("moon", cur_path)
  let real_moon = if !moon_in_path.is_empty() {
    moon_in_path
  } else if !home.is_empty() {
    host_which("moon", path_join(path_join(home, ".moon"), "bin"))
  } else {
    ""
  }
  assert_true(!real_moon.is_empty())
  let real_moon_sha = sha256_bytes_hex(
    @fs.read_file_to_bytes(real_moon) catch {
      _ => fail("read real moon failed")
    },
  )

  let tmp = match host_mkdtemp("mbt-w1-09-fu-lane-probe-") {
    Some(d) => d
    None => fail("failed creating temp dir")
  }
  let pdir = path_join(tmp, "valid_prove")
  let empty_bin = path_join(tmp, "empty_bin")
  let locks_dir = path_join(tmp, "locks")
  ignore(host_mkdir_p(pdir))
  ignore(host_mkdir_p(empty_bin))
  ignore(host_mkdir_p(locks_dir))

  @fs.write_string_to_file(
    path_join(pdir, "moon.mod"),
    "name = \"hoskinson/prove_lane_probe\"\nversion = \"0.1.0\"\n",
  ) catch {
    _ => {
      host_rm_rf(tmp)
      fail("write moon.mod failed")
    }
  }
  @fs.write_string_to_file(
    path_join(pdir, "moon.pkg"),
    "proof_enabled = true\n",
  ) catch {
    _ => {
      host_rm_rf(tmp)
      fail("write moon.pkg failed")
    }
  }
  @fs.write_string_to_file(
    path_join(pdir, "lib.mbt"),
    "///|\npub fn inc(x : Int) -> Int where {\n  proof_require: x < 100,\n  proof_ensure: r => r == x + 1,\n} {\n  x + 1\n}\n",
  ) catch {
    _ => {
      host_rm_rf(tmp)
      fail("write lib.mbt failed")
    }
  }

  let lane_path = path_join(locks_dir, "proof.lock")
  let lane_toml = "[lane]\nname = \"proof\"\nreferenced_tools = []\n\n[override.moon]\nversion = \"0.1.20261207-lane\"\nbinary_sha256_linux_x86_64 = \"" +
    real_moon_sha +
    "\"\nbinary_sha256_linux_aarch64 = \"" +
    real_moon_sha +
    "\"\n"
  @fs.write_string_to_file(lane_path, lane_toml) catch {
    _ => {
      host_rm_rf(tmp)
      fail("write lane_path failed")
    }
  }
  let lane_sha = @tc.sha256_utf8_hex(lane_toml)
  let dummy_core_sha = "2222222222222222222222222222222222222222222222222222222222222222"
  let core_path = path_join(locks_dir, "core.lock")
  let core_toml = "[moonbit]\narches = [\"linux-x86_64\", \"linux-aarch64\"]\nmoon = \"0.1.20261207\"\nmoon_binary_sha256_linux_x86_64 = \"" +
    dummy_core_sha +
    "\"\nmoon_binary_sha256_linux_aarch64 = \"" +
    dummy_core_sha +
    "\"\n\n[lane_bindings.proof]\npath = \"proof.lock\"\nsha256 = \"" +
    lane_sha +
    "\"\n\n[scoped_override.proof.moon]\nversion = \"0.1.20261207-lane\"\nbinary_sha256_linux_x86_64 = \"" +
    real_moon_sha +
    "\"\nbinary_sha256_linux_aarch64 = \"" +
    real_moon_sha +
    "\"\nreason = \"proof lane moon pin\"\n"
  @fs.write_string_to_file(core_path, core_toml) catch {
    _ => {
      host_rm_rf(tmp)
      fail("write core_path failed")
    }
  }

  let (resolved_lane, _) = match
    resolve_cli_lock(Some(core_path), locks_dir, [lane_path], Some("proof")) {
    Ok(pair) => pair
    Err(m) => {
      host_rm_rf(tmp)
      fail("resolve lane lock failed: " + m)
    }
  }
  let (resolved_core_only, _) = match
    resolve_cli_lock(Some(core_path), locks_dir, [], None) {
    Ok(pair) => pair
    Err(m) => {
      host_rm_rf(tmp)
      fail("resolve core lock failed: " + m)
    }
  }

  // Lane-resolved lock verifies real moon and establishes missing_solver in lockless scratch pdir.
  let lane_probe = run_selftest_solverless_prove_probe(
    resolved_lane, pdir, empty_bin, None, None,
  )
  // Core-only lock (dummy moon sha) MUST abort before invoking moon and NOT establish missing_solver!
  let core_probe = run_selftest_solverless_prove_probe(
    resolved_core_only, pdir, empty_bin, None, None,
  )

  host_rm_rf(tmp)
  match lane_probe {
    Ok((st, det)) => {
      assert_eq(st, "tool-error")
      assert_eq(det, "missing_solver")
    }
    Err(msg) => fail("expected lane-resolved missing_solver probe to pass: " + msg)
  }
  assert_true(core_probe is Err(_))
}

///|
test "SF90-06: doctor and lock-digest emit identical Q05 ToolchainDigest across scratch dirs and multi-lock sets" {
  let tmp_a = match host_mkdtemp("sf90-06-a-") {
    Some(d) => d
    None => fail("mkdtemp a failed")
  }
  let tmp_b = match host_mkdtemp("sf90-06-b-") {
    Some(d) => d
    None => {
      host_rm_rf(tmp_a)
      fail("mkdtemp b failed")
    }
  }
  let fake_bin = path_join(tmp_a, "fake-z3")
  let fake_bytes = @utf8.encode("fake-z3-sf90-06-binary\n")
  @fs.write_bytes_to_file(fake_bin, fake_bytes) catch {
    _ => {
      host_rm_rf(tmp_a)
      host_rm_rf(tmp_b)
      fail("write fake_bin")
    }
  }
  let z3_sha = sha256_bytes_hex(fake_bytes)
  let z3_lock_toml = "[z3]\nversion = \"5.5.0\"\nbinary_sha256_linux_x86_64 = \"" +
    z3_sha +
    "\"\nbinary_sha256_linux_aarch64 = \"" +
    z3_sha +
    "\"\n"
  let lock_a = path_join(tmp_a, "toolchain.lock")
  let lock_b = path_join(tmp_b, "toolchain.lock")
  @fs.write_string_to_file(lock_a, z3_lock_toml) catch {
    _ => fail("write lock_a")
  }
  @fs.write_string_to_file(lock_b, z3_lock_toml) catch {
    _ => fail("write lock_b")
  }
  let z3_probe : @tc.InstalledBinaryProbe = {
    tool: "z3",
    reported_version: "5.5.0",
    binary_path: Some(fake_bin),
    binary_bytes: None,
  }
  // 1. Core-only: doctor and lock-digest --raw agree AND are independent of scratch dir prefix!
  let (doc_a_rc, doc_a_json) = cli_doctor_verify(lock_a, [], None, None, [
    z3_probe,
  ])
  let (doc_b_rc, doc_b_json) = cli_doctor_verify(lock_b, [], None, None, [
    z3_probe,
  ])
  let (ld_a_rc, ld_a_dig) = cli_lock_digest(Some(lock_a), tmp_a, [], None, true)
  let (ld_b_rc, ld_b_dig) = cli_lock_digest(Some(lock_b), tmp_b, [], None, true)
  assert_eq(doc_a_rc, 0)
  assert_eq(doc_b_rc, 0)
  assert_eq(ld_a_rc, 0)
  assert_eq(ld_b_rc, 0)
  assert_eq(ld_a_dig, ld_b_dig)
  assert_true(doc_a_json.contains("\"toolchain_digest\":\"" + ld_a_dig + "\""))
  assert_true(doc_b_json.contains("\"toolchain_digest\":\"" + ld_b_dig + "\""))
  // Verify it matches the canonical Q05 framing for "toolchain.lock" (NOT raw file sha256!)
  let raw_file_dig = "tc:sha256:" + @tc.sha256_utf8_hex(z3_lock_toml)
  assert_true(ld_a_dig != raw_file_dig)
  let expected_q05 = try! @tc.compute_toolchain_digest(
    @tc.lock_file_entry_from_text("toolchain.lock", z3_lock_toml),
    [],
  )
  assert_eq(ld_a_dig, expected_q05)

  // 2. Multi-lock (core + lanes/ec.lock): doctor and lock-digest agree across scratch dirs,
  //    and mutating one byte in the lane lock fails closed AND changes digest when re-bound!
  let lanes_a = path_join(tmp_a, "lanes")
  let lanes_b = path_join(tmp_b, "lanes")
  @fs.create_dir(lanes_a) catch { _ => () }
  @fs.create_dir(lanes_b) catch { _ => () }
  let lane_toml =
    #|[lane]
    #|name = "ec"
    #|referenced_tools = ["z3"]
    #|
  let lane_sha = @tc.sha256_utf8_hex(lane_toml)
  let lane_a = path_join(lanes_a, "ec.lock")
  let lane_b = path_join(lanes_b, "ec.lock")
  @fs.write_string_to_file(lane_a, lane_toml) catch { _ => fail("write lane_a") }
  @fs.write_string_to_file(lane_b, lane_toml) catch { _ => fail("write lane_b") }
  let multi_core_toml = z3_lock_toml +
    "\n[lane_bindings.ec]\npath = \"lanes/ec.lock\"\nsha256 = \"" +
    lane_sha +
    "\"\n"
  let mlock_a = path_join(tmp_a, "toolchain.lock")
  let mlock_b = path_join(tmp_b, "toolchain.lock")
  @fs.write_string_to_file(mlock_a, multi_core_toml) catch {
    _ => fail("write mlock_a")
  }
  @fs.write_string_to_file(mlock_b, multi_core_toml) catch {
    _ => fail("write mlock_b")
  }
  let (mdoc_a_rc, mdoc_a_json) = cli_doctor_verify(
    mlock_a,
    [lane_a],
    Some("ec"),
    None,
    [z3_probe],
  )
  let (mld_a_rc, mld_a_dig) = cli_lock_digest(
    Some(mlock_a),
    tmp_a,
    [lane_a],
    Some("ec"),
    true,
  )
  let (mld_b_rc, mld_b_dig) = cli_lock_digest(
    Some(mlock_b),
    tmp_b,
    [lane_b],
    Some("ec"),
    true,
  )
  assert_eq(mdoc_a_rc, 0)
  assert_eq(mld_a_rc, 0)
  assert_eq(mld_b_rc, 0)
  assert_eq(mld_a_dig, mld_b_dig)
  assert_true(mld_a_dig != ld_a_dig)
  assert_true(mdoc_a_json.contains("\"toolchain_digest\":\"" + mld_a_dig + "\""))

  // Mutate one byte in lane_a without updating core binding -> both doctor and lock-digest reject!
  let lane_mut = lane_toml + " "
  @fs.write_string_to_file(lane_a, lane_mut) catch { _ => fail("mutate lane_a") }
  let (bad_ld_rc, _) = cli_lock_digest(
    Some(mlock_a),
    tmp_a,
    [lane_a],
    Some("ec"),
    true,
  )
  let (bad_doc_rc, _) = cli_doctor_verify(
    mlock_a,
    [lane_a],
    Some("ec"),
    None,
    [z3_probe],
  )
  assert_true(bad_ld_rc != 0)
  assert_true(bad_doc_rc != 0)

  // Re-bind core to mutated lane -> succeeds with a DIFFERENT ToolchainDigest!
  let lane_mut_sha = @tc.sha256_utf8_hex(lane_mut)
  let mlock_mut_toml = z3_lock_toml +
    "\n[lane_bindings.ec]\npath = \"lanes/ec.lock\"\nsha256 = \"" +
    lane_mut_sha +
    "\"\n"
  @fs.write_string_to_file(mlock_a, mlock_mut_toml) catch {
    _ => fail("write mlock_mut")
  }
  let (mld_mut_rc, mld_mut_dig) = cli_lock_digest(
    Some(mlock_a),
    tmp_a,
    [lane_a],
    Some("ec"),
    true,
  )
  assert_eq(mld_mut_rc, 0)
  assert_true(mld_mut_dig != mld_a_dig)

  // 3. Frozen repository toolchain.lock computes deterministic Q05 digest via lock-digest!
  let (repo_ld_rc, repo_ld_dig) = cli_lock_digest(
    Some("../../toolchain.lock"),
    ".",
    [],
    None,
    true,
  )
  assert_eq(repo_ld_rc, 0)
  assert_true(repo_ld_dig.has_prefix("tc:sha256:"))

  host_rm_rf(tmp_a)
  host_rm_rf(tmp_b)
}
