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

  // 5. Q14-30 CLI prove machine-int:
  // (a) Valid derived prelude dir passes and exports exact dir.
  let prove_ok = cli_prepare_prove_machine_int(
    Some(lock_path),
    tmp,
    [],
    None,
    prelude_dir,
    None,
    None,
    true,
    None,
  )
  assert_true(prove_ok is Ok(_))
  // (b) Differing prelude file vs exported dir rejected!
  let prove_diff = cli_prepare_prove_machine_int(
    Some(lock_path),
    tmp,
    [],
    None,
    prelude_dir,
    Some(other_prelude_file),
    None,
    true,
    None,
  )
  assert_true(prove_diff is Err(_))
  // (c) Missing prelude pin in lockfile rejected!
  let prove_no_pin = cli_prepare_prove_machine_int(
    Some(no_prelude_lock_path),
    tmp,
    [],
    None,
    prelude_dir,
    None,
    None,
    true,
    None,
  )
  assert_true(prove_no_pin is Err(_))

  host_rm_rf(tmp)
}
