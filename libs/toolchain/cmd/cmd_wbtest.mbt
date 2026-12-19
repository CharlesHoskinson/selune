///| Cross-target (native, wasm, js) unit tests for `libs/toolchain/cmd` helpers.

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
    "\"\n\n[lane_bindings.proof]\npath = \"" +
    lane_path +
    "\"\nsha256 = \"" +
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
    "\"\n\n[lane_bindings.proof]\npath = \"" +
    lane_path +
    "\"\nsha256 = \"" +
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
