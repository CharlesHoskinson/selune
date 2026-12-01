///| Whitebox tests for CLI argument and path helpers in hoskinson/agentic_adapter/cmd.

///|
test "join_path joins directories cleanly without duplicate slashes" {
  assert_eq(join_path("plugins", "moonbit.adapter.json"), "plugins/moonbit.adapter.json")
  assert_eq(join_path("plugins/", "rust.adapter.json"), "plugins/rust.adapter.json")
  assert_eq(join_path(".", "go.adapter.json"), "go.adapter.json")
}

///|
test "is_adapter_json_filename matches only *.adapter.json" {
  assert_true(is_adapter_json_filename("moonbit.adapter.json"))
  assert_true(is_adapter_json_filename("threejs-r170.adapter.json"))
  assert_false(is_adapter_json_filename("README.md"))
  assert_false(is_adapter_json_filename("package.json"))
}

///|
test "positional_args and has_flag parse CLI flags cleanly" {
  let argv = ["adapter", "resolve-ext", "plugins", ".rs", "--json"]
  assert_true(has_flag(argv, "--json"))
  assert_false(has_flag(argv, "--quiet"))
  let pos = positional_args(argv, 2)
  assert_eq(pos.length(), 2)
  assert_eq(pos[0], "plugins")
  assert_eq(pos[1], ".rs")
}

///|
fn make_test_adapter_manifest_json(
  check_cmd_json : String,
  test_cmd_json : String,
) -> String {
  "{\"schema\":\"selune-language-adapter/1\"," +
  "\"adapter_id\":\"lang:testsh\"," +
  "\"language\":\"testsh\"," +
  "\"display_name\":\"Test Shell Adapter\"," +
  "\"version\":\"1.0.0\"," +
  "\"extensions\":[\".sh\"]," +
  "\"manifest_files\":[\"marker.txt\"]," +
  "\"trust_tier\":\"tier_b_lsp_scip\"," +
  "\"default_provenance\":\"compiler_resolved\"," +
  "\"identity_mapping\":{" +
  "\"logical_def_id\":{\"scheme\":\"def:<mod>/<fn>\",\"example\":\"def:a/f\",\"deterministic\":true}," +
  "\"interface_digest\":{\"prefix\":\"if:sha256:\",\"source\":\"ast\",\"canonicalization\":\"utf8\"}," +
  "\"body_digest\":{\"prefix\":\"body:sha256:\",\"source\":\"ast\",\"ignores_whitespace_comments\":true,\"preserves_nominal_types\":true}" +
  "}," +
  "\"tooling\":{" +
  "\"lsp\":{\"command\":\"true\",\"args\":[],\"optional\":true}," +
  "\"fact_extractor\":{\"kind\":\"scip_bridge\",\"command\":\"true\",\"args\":[]}," +
  "\"validator\":{\"check_cmd\":" + check_cmd_json + ",\"test_cmd\":" + test_cmd_json + "}" +
  "}," +
  "\"edit_capabilities\":{\"supported_ops\":[\"ReplaceBody\"],\"read_set_supported\":true,\"structural_ast_edits\":true}," +
  "\"evidence_mapping\":{\"pass_status\":\"passed\",\"fail_status\":\"failed\",\"timeout_status\":\"timeout\",\"missing_tool_status\":\"tool-error\",\"no_silent_upgrades\":true}," +
  "\"wit_interface\":\"moonbit:agentic/language-adapter@1.0.0\"}"
}

///|
test "Gap V2-2 / O3: canonical 10-verdict mapping and live run-checks runner (pass, fail, missing tool, timeout)" {
  assert_eq(@src.map_command_outcome_to_verdict(0, false, false, false, false), "passed")
  assert_eq(@src.map_command_outcome_to_verdict(1, false, false, false, false), "failed")
  assert_eq(@src.map_command_outcome_to_verdict(0, true, false, false, false), "timeout")
  assert_eq(@src.map_command_outcome_to_verdict(127, false, true, false, false), "tool-error")
  assert_eq(@src.map_command_outcome_to_verdict(0, false, false, true, false), "cancelled")
  assert_eq(@src.map_command_outcome_to_verdict(0, false, false, false, true), "unsupported")
  assert_eq(@src.aggregate_adapter_verdict(["passed", "passed"]), "passed")
  assert_eq(@src.aggregate_adapter_verdict(["passed", "failed"]), "failed")
  assert_eq(@src.aggregate_adapter_verdict(["passed", "timeout"]), "timeout")
  assert_eq(@src.aggregate_adapter_verdict(["passed", "tool-error"]), "tool-error")

  // Native-only live bwrap execution tests (on wasm target, host_is_native() == false)
  if !host_is_native() {
    return
  }
  let td = match host_mkdtemp("/tmp/selune-adapter-v22-") {
    Some(d) => d
    None => fail("host_mkdtemp failed")
  }
  defer host_rm_rf(td)
  let marker = join_path(td, "marker.txt")
  @fs.write_string_to_file(marker, "ok\n") catch {
    _ => fail("write marker failed")
  }

  // 1. Passing manifest -> both check and test run inside bwrap and return "passed"!
  let pass_manifest = join_path(td, "pass.adapter.json")
  @fs.write_string_to_file(
    pass_manifest,
    make_test_adapter_manifest_json(
      "[\"sh\",\"-c\",\"test -f marker.txt && echo check_ok\"]",
      "[\"sh\",\"-c\",\"grep -q ok marker.txt && echo test_ok\"]",
    ),
  ) catch {
    _ => fail("write pass manifest failed")
  }
  match run_adapter_checks_internal(pass_manifest, td, 15, true) {
    Ok(rep) => {
      assert_eq(rep.overall_status, "passed")
      assert_eq(rep.checks.length(), 2)
      assert_eq(rep.checks[0].status, "passed")
      assert_eq(rep.checks[1].status, "passed")
      if host_which("bwrap") is Some(_) {
        if !rep.sandbox_policy.has_prefix("bwrap-unshare-all") {
          fail(
            "expected bwrap-unshare-all sandbox policy, got '\{rep.sandbox_policy}' (check0.stderr=\{rep.checks[0].stderr})",
          )
        }
      }
      assert_true(rep.checks[0].stdout.contains("check_ok"))
      assert_true(rep.checks[1].stdout.contains("test_ok"))
      let ev_json = adapter_run_report_to_json(rep)
      assert_true(ev_json.contains("\"schema\":\"moonbit-evidence/1\""))
      assert_true(ev_json.contains("\"result\":\"passed\""))
    }
    Err(e) => fail("passing manifest failed: " + e)
  }

  // 2. Failing manifest -> check passes, test fails -> overall_status == "failed"
  let fail_manifest = join_path(td, "fail.adapter.json")
  @fs.write_string_to_file(
    fail_manifest,
    make_test_adapter_manifest_json(
      "[\"sh\",\"-c\",\"test -f marker.txt\"]",
      "[\"sh\",\"-c\",\"echo boom >&2; exit 1\"]",
    ),
  ) catch {
    _ => fail("write fail manifest failed")
  }
  match run_adapter_checks_internal(fail_manifest, td, 15, true) {
    Ok(rep) => {
      assert_eq(rep.overall_status, "failed")
      assert_eq(rep.checks[0].status, "passed")
      assert_eq(rep.checks[1].status, "failed")
      assert_eq(rep.checks[1].exit_code, 1)
    }
    Err(e) => fail("failing manifest errored: " + e)
  }

  // 3. Missing binary -> tool-error (never upgraded!)
  let missing_manifest = join_path(td, "missing.adapter.json")
  @fs.write_string_to_file(
    missing_manifest,
    make_test_adapter_manifest_json(
      "[\"__selune_no_such_binary_v22__\",\"--check\"]",
      "[\"true\"]",
    ),
  ) catch {
    _ => fail("write missing manifest failed")
  }
  match run_adapter_checks_internal(missing_manifest, td, 15, true) {
    Ok(rep) => {
      assert_eq(rep.overall_status, "tool-error")
      assert_eq(rep.checks[0].status, "tool-error")
    }
    Err(e) => fail("missing binary errored: " + e)
  }

  // 4. Timeout -> timeout (never upgraded!)
  let timeout_manifest = join_path(td, "timeout.adapter.json")
  @fs.write_string_to_file(
    timeout_manifest,
    make_test_adapter_manifest_json("[\"sleep\",\"5\"]", "[\"true\"]"),
  ) catch {
    _ => fail("write timeout manifest failed")
  }
  match run_adapter_checks_internal(timeout_manifest, td, 1, true) {
    Ok(rep) => {
      assert_eq(rep.overall_status, "timeout")
      assert_eq(rep.checks[0].status, "timeout")
      assert_true(rep.checks[0].timed_out)
    }
    Err(e) => fail("timeout manifest errored: " + e)
  }
}

///|
test "Gap AD4: validate-dir discovers */adapter.json and rejects invalid agent manifest" {
  if !host_is_native() {
    return
  }
  // Validate the real committed adapters/ directory (5 agent adapters)
  assert_eq(cmd_validate_dir("../../adapters", true), 0)

  // Negative control: invalid agent adapter manifest in temp dir fails validate-dir
  let td = match host_mkdtemp("/tmp/selune-adapter-ad4-") {
    Some(d) => d
    None => fail("host_mkdtemp failed")
  }
  defer host_rm_rf(td)
  let bad_sub = join_path(td, "broken")
  @fs.create_dir(bad_sub) catch { _ => fail("create_dir failed") }
  @fs.write_string_to_file(
    join_path(bad_sub, "adapter.json"),
    "{\"schema\":\"selune-agent-adapter/1\",\"id\":\"bad\",\"cli\":\"nope\"}",
  ) catch {
    _ => fail("write bad adapter failed")
  }
  assert_eq(cmd_validate_dir(td, true), 1)
}
