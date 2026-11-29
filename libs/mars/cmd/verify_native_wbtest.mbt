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

///|
test "quint simulation driver uses --backend rust with typescript fallback" {
  let tmp = match host_mkdtemp("mars-driver-backend-") {
    Some(d) => d
    None => fail("failed to create temp dir")
  }
  let fake_qnt = tmp + "/model.qnt"
  match
    build_quint_driver(
      tmp,
      fake_qnt,
      "model",
      ["inv_safe"],
      "wit_ok",
      [],
      "simulation",
      [("max-steps", 20), ("max-samples", 100), ("seed", 7)],
    ) {
    Ok((args, _)) => {
      assert_eq(args[0], "run")
      assert_eq(args[4], "--backend")
      assert_eq(args[5], "rust")
      match quint_args_fallback_to_typescript(args) {
        Some(fb) => {
          assert_eq(fb[0], "run")
          assert_eq(fb[4], "--backend")
          assert_eq(fb[5], "typescript")
        }
        None => {
          host_rm_rf(tmp)
          fail("expected typescript fallback args for --backend rust")
        }
      }
    }
    Err(e) => {
      host_rm_rf(tmp)
      fail("build_quint_driver simulation failed: " + e)
    }
  }
  match
    build_quint_driver(
      tmp,
      fake_qnt,
      "model",
      ["inv_safe"],
      "wit_ok",
      [],
      "exhaustive",
      [],
    ) {
    Ok((args, _)) => {
      assert_eq(args[0], "verify")
      assert_eq(args[4], "--backend")
      assert_eq(args[5], "veil")
      assert_true(quint_args_fallback_to_typescript(args) is None)
    }
    Err(e) => {
      host_rm_rf(tmp)
      fail("build_quint_driver exhaustive failed: " + e)
    }
  }
  host_rm_rf(tmp)
}

///|
test "audit and check --exercise typecheck declared Quint mutants and reject broken specs" {
  let repo_root = match find_mars_repo_root(None) {
    Ok(r) => r
    Err(e) => fail("repo root lookup failed: " + e)
  }
  let tmp = match host_mkdtemp("mars-mutant-tc-") {
    Some(d) => d
    None => fail("failed to create temp dir")
  }
  fn cleanup() -> Unit {
    host_rm_rf(tmp)
  }
  let src_dir = resolve_rel_path(repo_root, "mars-next/examples/token_escrow")
  let copy_dir = tmp + "/token_escrow"
  match copy_dir_recursive(src_dir, copy_dir) {
    Ok(_) => ()
    Err(e) => {
      cleanup()
      fail("copy_dir_recursive failed: " + e)
    }
  }
  let m_file = copy_dir + "/obligations.mars"
  let mut_file = copy_dir + "/mutants/duplicated.qnt"
  let orig_mut = @fs.read_file_to_string(mut_file) catch {
    _ => {
      cleanup()
      fail("cannot read mutant file")
    }
  }
  let orig_sha = sha256_bytes_hex(@utf8.encode(orig_mut))
  // Inject a Quint type error inside the module and refresh the SHA-256 pin
  // so hash verification passes and only live `quint typecheck` catches it!
  let broken_mut = match
    replace_once_str(
      orig_mut,
      "module token_escrow {",
      "module token_escrow {\n  val broken_mutant_type_err: int = \"not_an_int\"",
      "mutant_tc",
    ) {
    Ok(s) => s
    Err(e) => {
      cleanup()
      fail(e)
    }
  }
  match write_text_checked(mut_file, broken_mut) {
    Ok(_) => ()
    Err(e) => {
      cleanup()
      fail(e)
    }
  }
  let broken_sha = sha256_bytes_hex(@utf8.encode(broken_mut))
  match replace_once_file(m_file, orig_sha, broken_sha) {
    Ok(_) => ()
    Err(e) => {
      cleanup()
      fail(e)
    }
  }
  // QG5: check --fresh validates pinned hashes without invoking Quint;
  // audit and check --exercise run live `quint typecheck` and reject the broken mutant.
  let (chk_rc, chk_out) = exec_mars_inproc([
    "mars1", "check", m_file, "--fresh", "--format", "json",
  ])
  if chk_rc != 0 {
    cleanup()
    fail(
      "expected check --fresh to run without Quint (hash matches), got rc=" +
      chk_rc.to_string() +
      " out=" +
      chk_out,
    )
  }
  let (bad_rc, bad_out) = exec_mars_inproc([
    "mars1", "audit", m_file, "--format", "json",
  ])
  if bad_rc == 0 || !bad_out.contains("failed quint typecheck") {
    cleanup()
    fail(
      "expected audit to reject broken mutant via quint typecheck, got rc=" +
      bad_rc.to_string() +
      " out=" +
      bad_out,
    )
  }
  let schema_errs = @emit.validate_diagnostic_schema(bad_out)
  if !schema_errs.is_empty() {
    cleanup()
    fail("broken mutant diagnostic schema failed: " + join_sep(schema_errs, "; "))
  }
  let (ex_rc, ex_out) = exec_mars_inproc([
    "mars1", "check", m_file, "--exercise", "--format", "json",
  ])
  if ex_rc == 0 || !ex_out.contains("failed quint typecheck") {
    cleanup()
    fail(
      "expected check --exercise to reject broken mutant via quint typecheck, got rc=" +
      ex_rc.to_string() +
      " out=" +
      ex_out,
    )
  }

  // Restore valid mutant and pin; audit must pass again
  match write_text_checked(mut_file, orig_mut) {
    Ok(_) => ()
    Err(e) => {
      cleanup()
      fail(e)
    }
  }
  match replace_once_file(m_file, broken_sha, orig_sha) {
    Ok(_) => ()
    Err(e) => {
      cleanup()
      fail(e)
    }
  }
  let (ok_rc, ok_out) = exec_mars_inproc([
    "mars1", "audit", m_file, "--format", "json",
  ])
  if ok_rc != 0 {
    cleanup()
    fail(
      "expected audit to pass after restoring valid mutant, got rc=" +
      ok_rc.to_string() +
      " out=" +
      ok_out,
    )
  }
  cleanup()
}

///|
test "Gap 64: MarsAudit.lean resolves self-contained inside libs/mars/lean" {
  let repo_root = match find_mars_repo_root(None) {
    Ok(r) => r
    Err(e) => fail("repo root lookup failed: " + e)
  }
  let escrow_mars = resolve_rel_path(
    repo_root, "mars-next/examples/token_escrow/obligations.mars",
  )
  match find_mars_audit_lean(escrow_mars) {
    Some(p) =>
      assert_true(
        p.has_suffix("/libs/mars/lean/MarsAudit.lean"),
      )
    None => fail("expected find_mars_audit_lean to resolve libs/mars/lean/MarsAudit.lean")
  }
  // Even for a file outside the repo (e.g., /tmp), binary resolves libs/mars/lean/MarsAudit.lean
  match find_mars_audit_lean("/tmp/standalone.mars") {
    Some(p) => assert_true(p.has_suffix("/libs/mars/lean/MarsAudit.lean"))
    None => fail("expected standalone find_mars_audit_lean resolution")
  }
}

///|
test "Gap 26: live code_pin enforcement passes matching pin and rejects drift or missing symbol" {
  let tmp = match host_mkdtemp("mars-code-pin-") {
    Some(d) => d
    None => fail("failed to create temp dir")
  }
  fn cleanup() -> Unit {
    host_rm_rf(tmp)
  }
  let impl_path = tmp + "/debit.mbt"
  let impl_src = "pub fn debit_safe(bal : Int) -> Int { bal - 1 }\n"
  match write_text_checked(impl_path, impl_src) {
    Ok(_) => ()
    Err(e) => {
      cleanup()
      fail(e)
    }
  }
  let impl_sha = sha256_bytes_hex(@utf8.encode(impl_src))
  let mars_path = tmp + "/pin.mars"
  let mars_src = "mars 1.0\nmodule PinNative version 1.0.0\n\nrequirement DebitPin:\n  status open\n  scope implementation\n  priority MUST\n  code_pin \"debit.mbt\" sha256 \"" +
    impl_sha +
    "\" symbol \"debit_safe\"\n  THE `debit_safe` SHALL PROVE \"Pinned debit implementation exists.\"\nend\n"
  match write_text_checked(mars_path, mars_src) {
    Ok(_) => ()
    Err(e) => {
      cleanup()
      fail(e)
    }
  }
  let (ok_rc, ok_out) = exec_mars_inproc([
    "mars1", "check", mars_path, "--fresh", "--format", "json",
  ])
  if ok_rc != 0 {
    cleanup()
    fail("expected matching code_pin to pass, got rc=" + ok_rc.to_string() + " out=" + ok_out)
  }

  // Drift the source file without updating sha256 -> must fail with MARS-E052
  let drifted_src = "pub fn debit_safe(bal : Int) -> Int { bal - 2 }\n"
  match write_text_checked(impl_path, drifted_src) {
    Ok(_) => ()
    Err(e) => {
      cleanup()
      fail(e)
    }
  }
  let (drift_rc, drift_out) = exec_mars_inproc([
    "mars1", "check", mars_path, "--fresh", "--format", "json",
  ])
  if drift_rc == 0 || !drift_out.contains("MARS-E052") {
    cleanup()
    fail("expected drifted code_pin hash to fail with MARS-E052, got: " + drift_out)
  }

  // Update hash after renaming symbol away -> must fail with MARS-E056
  let renamed_src = "pub fn debit_other(bal : Int) -> Int { bal - 1 }\n"
  match write_text_checked(impl_path, renamed_src) {
    Ok(_) => ()
    Err(e) => {
      cleanup()
      fail(e)
    }
  }
  let renamed_sha = sha256_bytes_hex(@utf8.encode(renamed_src))
  let mars_nosym = "mars 1.0\nmodule PinNative version 1.0.0\n\nrequirement DebitPin:\n  status open\n  scope implementation\n  priority MUST\n  code_pin \"debit.mbt\" sha256 \"" +
    renamed_sha +
    "\" symbol \"debit_safe\"\n  THE `debit_safe` SHALL PROVE \"Pinned debit implementation exists.\"\nend\n"
  match write_text_checked(mars_path, mars_nosym) {
    Ok(_) => ()
    Err(e) => {
      cleanup()
      fail(e)
    }
  }
  let (sym_rc, sym_out) = exec_mars_inproc([
    "mars1", "audit", mars_path, "--format", "json",
  ])
  if sym_rc == 0 || !sym_out.contains("MARS-E056") {
    cleanup()
    fail("expected missing code_pin symbol to fail with MARS-E056, got: " + sym_out)
  }
  cleanup()
}

///|
test "Gap 27: mars prove and check --fresh run live moon prove and reject false proved claims" {
  let tmp = match host_mkdtemp("mars-moonprove-") {
    Some(d) => d
    None => fail("failed to create temp dir")
  }
  fn cleanup() -> Unit {
    host_rm_rf(tmp)
  }
  let pkg_dir = tmp + "/kernel"
  ignore(host_mkdir_p(pkg_dir))
  match write_text_checked(tmp + "/moon.mod", "name = \"test/mars_mp\"\nversion = \"0.1.0\"\n") {
    Ok(_) => ()
    Err(e) => {
      cleanup()
      fail(e)
    }
  }
  match write_text_checked(pkg_dir + "/moon.pkg", "proof_enabled = true\n") {
    Ok(_) => ()
    Err(e) => {
      cleanup()
      fail(e)
    }
  }
  let good_mbt = "pub fn clamp_nonneg(x : Int) -> Int where {\n  proof_ensure: res => res >= 0,\n} {\n  if x < 0 { 0 } else { x }\n}\n"
  match write_text_checked(pkg_dir + "/kernel.mbt", good_mbt) {
    Ok(_) => ()
    Err(e) => {
      cleanup()
      fail(e)
    }
  }
  let mars_path = tmp + "/obligations.mars"
  let mars_src = "mars 1.0\nmodule MpTest version 1.0.0\n\nrequirement ClampNonneg:\n  status open\n  scope implementation\n  priority MUST\n  x-moonprove.status \"proved\"\n  x-moonprove.target \"kernel/kernel.mbt::clamp_nonneg\"\n  THE `clamp_nonneg` SHALL PROVE \"clamp_nonneg always returns a nonnegative integer.\"\nend\n"
  match write_text_checked(mars_path, mars_src) {
    Ok(_) => ()
    Err(e) => {
      cleanup()
      fail(e)
    }
  }
  let (prove_ok_rc, prove_ok_out) = exec_mars_inproc([
    "mars1", "prove", mars_path, "--format", "json",
  ])
  if prove_ok_rc != 0 || !prove_ok_out.contains("\"live\":\"proved\"") {
    cleanup()
    fail("expected mars prove to pass on valid kernel, got rc=" + prove_ok_rc.to_string() + " out=" + prove_ok_out)
  }
  let (fresh_ok_rc, fresh_ok_out) = exec_mars_inproc([
    "mars1", "check", mars_path, "--fresh", "--format", "json",
  ])
  if fresh_ok_rc != 0 {
    cleanup()
    fail("expected check --fresh to pass on valid moonprove kernel, got rc=" + fresh_ok_rc.to_string() + " out=" + fresh_ok_out)
  }

  // Break the proof so moon prove fails while x-moonprove.status still claims "proved"
  let bad_mbt = "pub fn clamp_nonneg(x : Int) -> Int where {\n  proof_ensure: res => res >= 0,\n} {\n  x - 1\n}\n"
  match write_text_checked(pkg_dir + "/kernel.mbt", bad_mbt) {
    Ok(_) => ()
    Err(e) => {
      cleanup()
      fail(e)
    }
  }
  let (prove_bad_rc, prove_bad_out) = exec_mars_inproc([
    "mars1", "prove", mars_path, "--format", "json",
  ])
  if prove_bad_rc == 0 || !prove_bad_out.contains("MARS-E057") {
    cleanup()
    fail("expected mars prove to fail with MARS-E057 on broken proof, got rc=" + prove_bad_rc.to_string() + " out=" + prove_bad_out)
  }
  let (fresh_bad_rc, fresh_bad_out) = exec_mars_inproc([
    "mars1", "check", mars_path, "--fresh", "--format", "json",
  ])
  if fresh_bad_rc == 0 || !fresh_bad_out.contains("MARS-E057") {
    cleanup()
    fail("expected check --fresh to fail with MARS-E057 on broken proof, got rc=" + fresh_bad_rc.to_string() + " out=" + fresh_bad_out)
  }
  cleanup()
}
