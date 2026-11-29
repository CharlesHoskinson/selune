///|
/// Native MoonBit integration tests (`moon test --frozen --deny-warn --target native`)
/// executing LIVE:
/// 1. All golden example row hashes (12/12 + 10/10), `module_sha256`, statuses,
///    Draft 2020-12 schema checks, unaudited vs `--audit` status, `--exercise`,
///    and all M1-M11 + Lean/Veil/Quint/DrWatt/Markdown/Delta regressions.
/// 2. All 10 steps of the project-agnostic acceptance checklist including Step 10
///    renamed-project invariance with zero Python glue.

///|
test "native live self-test: golden hashes, Draft 2020-12 schemas, and M1-M11 regressions" {
  match run_self_test(None, None, false, None, false) {
    Ok(_) => ()
    Err(e) => fail("self-test failed: " + e)
  }
}

///|
test "native live verify-checklist: all 10 project-agnostic acceptance steps" {
  let repo_root = match find_mars_repo_root(None) {
    Ok(r) => r
    Err(e) => fail("repo root lookup failed: " + e)
  }
  let raw = @fs.read_file_to_string(
    repo_root + "/libs/mars/cmd/self_test_fixtures.json",
  ) catch {
    _ => fail("cannot read self_test_fixtures.json")
  }
  let chk_rel = match parse_json_or_null(raw) {
    Object(o) => json_str_field(o, "checklist_path")
    _ => ""
  }
  assert_true(chk_rel.length() > 0)
  let chk_abs = resolve_rel_path(repo_root, chk_rel)
  match run_verify_checklist(chk_abs, None, None, None, false) {
    Ok((n, _)) => assert_eq(n, 10)
    Err(e) => fail("verify-checklist failed: " + e)
  }
}
