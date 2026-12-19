///|
/// Native MoonBit integration tests (`moon test --frozen --deny-warn --target native`)
/// executing LIVE:
/// 1. All golden example row hashes (12/12 + 10/10), `module_sha256`, statuses,
///    Draft 2020-12 schema checks, unaudited vs `--audit` status, `--exercise`,
///    and all M1-M11 + Lean/Veil/Quint/DrWatt/Markdown/Delta regressions.
/// 2. All 10 steps of the project-agnostic acceptance checklist including Step 10
///    renamed-project invariance with zero Python glue.

///|
fn mars_wb_require_tool(env_var : String) -> Bool {
  host_getenv(env_var) == "1" || host_getenv("SELUNE_REQUIRE_ALL_PROVERS") == "1"
}

///|
test "native live self-test: golden hashes, Draft 2020-12 schemas, and M1-M11 regressions" {
  if host_which("quint").length() == 0 {
    if mars_wb_require_tool("SELUNE_REQUIRE_QUINT") {
      fail("SELUNE_REQUIRE_QUINT=1 set, but quint executable not found on host")
    }
    println("[SKIP] native live self-test: quint binary not installed (set SELUNE_REQUIRE_QUINT=1 to fail closed)")
    return
  }
  match run_self_test(None, None, false, None, false) {
    Ok(_) => ()
    Err(e) => fail("self-test failed: " + e)
  }
}

///|
test "native live verify-checklist: all 10 project-agnostic acceptance steps" {
  if host_which("quint").length() == 0 {
    if mars_wb_require_tool("SELUNE_REQUIRE_QUINT") {
      fail("SELUNE_REQUIRE_QUINT=1 set, but quint executable not found on host")
    }
    println("[SKIP] native live verify-checklist: quint binary not installed (set SELUNE_REQUIRE_QUINT=1 to fail closed)")
    return
  }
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
  if host_which("quint").length() == 0 {
    if mars_wb_require_tool("SELUNE_REQUIRE_QUINT") {
      cleanup()
      fail("SELUNE_REQUIRE_QUINT=1 set, but quint executable not found on host")
    }
    println("[SKIP] mutant quint typecheck audit: quint binary not installed (set SELUNE_REQUIRE_QUINT=1 to fail closed)")
    cleanup()
    return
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
  // Q06-07 (W2-13a): mars-next/lean/MarsAudit.lean MUST NOT exist, and repo MUST have strictly one MarsAudit.lean
  let dup_path = resolve_rel_path(repo_root, "mars-next/lean/MarsAudit.lean")
  assert_false(@fs.is_file(dup_path) catch { _ => false })
  let found_auditors : Array[(String, String)] = []
  find_mars_audit_lean_rec(repo_root, "", found_auditors, 0)
  let rep = @checker.audit_single_mars_audit_lean(found_auditors)
  assert_true(rep.ok)
  assert_eq(rep.count, 1)
  assert_eq(rep.paths, ["libs/mars/lean/MarsAudit.lean"])
  // Negative control: verify_ctoridx_controls rejects any repo containing mars-next/lean/MarsAudit.lean
  let tmp = match host_mkdtemp("mars-q06-07-neg-") {
    Some(d) => d
    None => fail("failed to create temp dir")
  }
  ignore(host_mkdir_p(tmp + "/libs/mars/lean"))
  ignore(host_mkdir_p(tmp + "/mars-next/lean"))
  @fs.write_string_to_file(tmp + "/libs/mars/lean/MarsAudit.lean", "-- a\n") catch {
    _ => fail("write tmp auditor a failed")
  }
  @fs.write_string_to_file(tmp + "/mars-next/lean/MarsAudit.lean", "-- a\n") catch {
    _ => fail("write tmp auditor b failed")
  }
  let dup_err = match verify_ctoridx_controls(tmp, false) {
    Ok(_) => ""
    Err(e) => e
  }
  host_rm_rf(tmp)
  assert_true(dup_err.contains("Q06-07"))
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

///|
test "impl proof lanes CLI: check --fresh hashes pinned artifacts for all 6 lanes and rejects stale/missing pins" {
  let tmp = match host_mkdtemp("mars-impl-lanes-") {
    Some(d) => d
    None => fail("failed to create temp dir")
  }
  fn cleanup() -> Unit {
    host_rm_rf(tmp)
  }
  let rdir = tmp + "/receipts"
  ignore(host_mkdir_p(rdir))
  let lanes : Array[(String, String, String)] = [
    ("lean_bv_decide", "bv.json", "{\"lane\":\"lean_bv_decide\",\"ok\":true}\n"),
    ("llvm_ct_smt", "llvm_ct.json", "{\"lane\":\"llvm_ct_smt\",\"ok\":true}\n"),
    ("cbmc", "cbmc.json", "{\"lane\":\"cbmc\",\"ok\":true}\n"),
    ("binsec_rel", "binsec.json", "{\"lane\":\"binsec_rel\",\"ok\":true}\n"),
    ("cryptoline", "cryptoline.json", "{\"lane\":\"cryptoline\",\"ok\":true}\n"),
    ("saw", "saw.json", "{\"lane\":\"saw\",\"ok\":true}\n"),
  ]
  let buf = StringBuilder()
  buf.write_string("mars 1.0\nmodule ImplLanesCli version 1.0.0\n\n")
  let mut idx = 0
  for item in lanes {
    let lane = item.0
    let fname = item.1
    let body = item.2
    let fpath = rdir + "/" + fname
    match write_text_checked(fpath, body) {
      Ok(_) => ()
      Err(e) => {
        cleanup()
        fail(e)
      }
    }
    let sha = match sha256_file_hex(fpath) {
      Ok(h) => h
      Err(e) => {
        cleanup()
        fail(e)
      }
    }
    let rid = "R_" + idx.to_string()
    buf.write_string("requirement " + rid + ":\n")
    buf.write_string("  status stubbed\n")
    buf.write_string("  scope implementation\n")
    buf.write_string("  priority MUST\n")
    buf.write_string("  subject x : `Nat`\n")
    buf.write_string("  THE `op_" + idx.to_string() + "` SHALL PROVE `op_" + idx.to_string() + " x = true`\n")
    buf.write_string(
      "  proof " +
      lane +
      " `sym_" +
      idx.to_string() +
      "` receipt \"receipts/" +
      fname +
      "\" sha256 \"" +
      sha +
      "\"\n",
    )
    buf.write_string("  witness `W.w_" + idx.to_string() + "`\n")
    buf.write_string("end\n\n")
    idx = idx + 1
  }
  let mars_path = tmp + "/obligations.mars"
  match write_text_checked(mars_path, buf.to_string()) {
    Ok(_) => ()
    Err(e) => {
      cleanup()
      fail(e)
    }
  }

  // 1. Fresh check passes with 0 diagnostics for all 6 pinned lanes
  let (ok_rc, ok_out) = exec_mars_inproc([
    "mars1", "check", mars_path, "--fresh", "--format", "json",
  ])
  if ok_rc != 0 || !ok_out.contains("\"ok\":true") {
    cleanup()
    fail("expected check --fresh PASS on all 6 impl lanes, got rc=" + ok_rc.to_string() + " out=" + ok_out)
  }

  // 2. emit-lean handles all 6 impl lanes cleanly
  let (lean_rc, lean_out) = exec_mars_inproc([
    "mars1", "emit-lean", mars_path, "--fresh",
  ])
  if lean_rc != 0 ||
    !lean_out.contains("lane=lean_bv_decide") ||
    !lean_out.contains("lane=llvm_ct_smt") ||
    !lean_out.contains("lane=cbmc") ||
    !lean_out.contains("lane=binsec_rel") ||
    !lean_out.contains("lane=cryptoline") ||
    !lean_out.contains("lane=saw") {
    cleanup()
    fail("expected emit-lean to emit all 6 MARS-IMPL-PROOF bindings, got rc=" + lean_rc.to_string() + " out=" + lean_out)
  }

  // 3. Tamper with cbmc receipt -> check --fresh rejects stale SHA-256 (MARS-E052)
  match write_text_checked(rdir + "/cbmc.json", "{\"lane\":\"cbmc\",\"tampered\":true}\n") {
    Ok(_) => ()
    Err(e) => {
      cleanup()
      fail(e)
    }
  }
  let (stale_rc, stale_out) = exec_mars_inproc([
    "mars1", "check", mars_path, "--fresh", "--format", "json",
  ])
  if stale_rc == 0 || !stale_out.contains("MARS-E052") {
    cleanup()
    fail("expected stale cbmc receipt to fail with MARS-E052, got rc=" + stale_rc.to_string() + " out=" + stale_out)
  }

  // 4. Delete saw receipt -> check --fresh rejects missing artifact (MARS-E051)
  host_rm_rf(rdir + "/saw.json")
  let (miss_rc, miss_out) = exec_mars_inproc([
    "mars1", "check", mars_path, "--fresh", "--format", "json",
  ])
  if miss_rc == 0 || !miss_out.contains("MARS-E051") {
    cleanup()
    fail("expected missing saw receipt to fail with MARS-E051, got rc=" + miss_rc.to_string() + " out=" + miss_out)
  }
  cleanup()
}

///|
test "impl_proof_lane_audit_discharge_lattice_and_transitive_lean_imports" {
  let tmp = match host_mkdtemp("mars-impl-audit-") {
    Some(d) => d
    None => fail("failed to create temp dir")
  }
  fn cleanup() -> Unit {
    host_rm_rf(tmp)
  }

  // Create target & negative-control files on disk and compute exact SHA-256 digests
  let src_dir = tmp + "/src"
  let rec_dir = tmp + "/receipts"
  ignore(host_mkdir_p(src_dir))
  ignore(host_mkdir_p(rec_dir))
  let target_file = src_dir + "/ct.mbt"
  let neg_mask_file = src_dir + "/neg_broken_mask.lean"
  let neg_leaky_file = src_dir + "/neg_leaky_branch.c"
  ignore(
    write_text_checked(
      target_file,
      "pub fn ct_select(c : UInt64, a : UInt64, b : UInt64) -> UInt64 {\n  b ^ ((0UL - c) & (a ^ b))\n}\n",
    ),
  )
  ignore(
    write_text_checked(
      neg_mask_file,
      "theorem neg_broken_mask : (1 : Nat) = 2 := by decide\n",
    ),
  )
  ignore(
    write_text_checked(
      neg_leaky_file,
      "/* Negative control fixture: secret-dependent branch refuted */\n",
    ),
  )
  let target_sha = match sha256_file_hex(target_file) {
    Ok(h) => h
    Err(e) => {
      cleanup()
      fail(e)
    }
  }
  let neg_mask_sha = match sha256_file_hex(neg_mask_file) {
    Ok(h) => h
    Err(e) => {
      cleanup()
      fail(e)
    }
  }
  let neg_leaky_sha = match sha256_file_hex(neg_leaky_file) {
    Ok(h) => h
    Err(e) => {
      cleanup()
      fail(e)
    }
  }
  let bad_target_sha = "0000000000000000000000000000000000000000000000000000000000000000"

  // Build valid implementation receipt bundle:
  // - BV-GOOD: lean_bv_decide, L3, matches target_file sha256, has refuted drop control with disk hash
  // - BV-STALE: lean_bv_decide, L3, WRONG target_sha256
  // - CT-L2: llvm_ct_smt, L2 (honest cap), matches target_file sha256
  // - CT-BAD-L3: llvm_ct_smt, L3 (illegal lattice upgrade!)
  let receipt_json =
    "{\n" +
    "  \"positive_proofs\": [\n" +
    "    {\"evidence_level\":\"L3\",\"expected_outcome\":\"proved\",\"ir_only\":false,\"upgradable_to_l3\":false,\"receipt\":{\"backend\":\"lean_bv_decide\",\"obligation_id\":\"BV-GOOD\",\"status\":\"proved\",\"target_path\":\"src/ct.mbt\",\"target_sha256\":\"" + target_sha + "\"}},\n" +
    "    {\"evidence_level\":\"L3\",\"expected_outcome\":\"proved\",\"ir_only\":false,\"upgradable_to_l3\":false,\"receipt\":{\"backend\":\"lean_bv_decide\",\"obligation_id\":\"BV-STALE\",\"status\":\"proved\",\"target_path\":\"src/ct.mbt\",\"target_sha256\":\"" + bad_target_sha + "\"}},\n" +
    "    {\"evidence_level\":\"L2\",\"expected_outcome\":\"proved\",\"ir_only\":true,\"upgradable_to_l3\":false,\"receipt\":{\"backend\":\"llvm_ct_smt\",\"obligation_id\":\"CT-L2\",\"status\":\"proved\",\"target_path\":\"src/ct.mbt\",\"target_sha256\":\"" + target_sha + "\"}},\n" +
    "    {\"evidence_level\":\"L3\",\"expected_outcome\":\"proved\",\"ir_only\":true,\"upgradable_to_l3\":false,\"receipt\":{\"backend\":\"llvm_ct_smt\",\"obligation_id\":\"CT-BAD-L3\",\"status\":\"proved\",\"target_path\":\"src/ct.mbt\",\"target_sha256\":\"" + target_sha + "\"}}\n" +
    "  ],\n" +
    "  \"negative_controls\": [\n" +
    "    {\"evidence_level\":\"L2\",\"expected_outcome\":\"refuted\",\"upgradable_to_l3\":false,\"receipt\":{\"backend\":\"lean_bv_decide\",\"obligation_id\":\"NEG-BROKEN-MASK\",\"status\":\"refuted\",\"target_path\":\"src/neg_broken_mask.lean\",\"target_sha256\":\"" + neg_mask_sha + "\"}},\n" +
    "    {\"evidence_level\":\"L2\",\"expected_outcome\":\"refuted\",\"upgradable_to_l3\":false,\"receipt\":{\"backend\":\"llvm_ct_smt\",\"obligation_id\":\"NEG-LEAKY-BRANCH\",\"status\":\"refuted\",\"target_path\":\"src/neg_leaky_branch.c\",\"target_sha256\":\"" + neg_leaky_sha + "\"}}\n" +
    "  ]\n" +
    "}\n"
  let rec_path = rec_dir + "/impl.json"
  ignore(write_text_checked(rec_path, receipt_json))
  let rec_sha = match sha256_file_hex(rec_path) {
    Ok(h) => h
    Err(e) => {
      cleanup()
      fail(e)
    }
  }

  // 1a. Audit module with valid L3 + valid L2 stubbed impl rows:
  //     - R_BvGood discharges (`CHECKED-IMPL`, appears in `audited`)
  //     - R_CtL2 verified at L2 (`VERIFIED-IMPL-L2`, capped at L2, NOT in `audited`)
  let mars_stub_ok =
    "mars 1.0\nmodule ImplLaneAuditOk version 1.0.0\n\n" +
    "requirement R_BvGood:\n" +
    "  status stubbed\n  scope implementation\n  priority MUST\n" +
    "  subject c : `BitVec 64`\n  WHERE hc : `c = 0#64 ∨ c = 1#64`\n" +
    "  THE `ct_select` SHALL PROVE `ct_select c = c`\n" +
    "  proof lean_bv_decide `BV-GOOD` receipt \"receipts/impl.json\" sha256 \"" + rec_sha + "\"\n" +
    "  witness `BV-GOOD`\n  drop hc `NEG-BROKEN-MASK`\nend\n\n" +
    "requirement R_CtL2:\n" +
    "  status stubbed\n  scope implementation\n  priority MUST\n" +
    "  subject s1 : `BitVec 64`\n  subject s2 : `BitVec 64`\n  WHERE ct : `secret_free s1 s2 = true`\n" +
    "  THE `ct_select` SHALL PROVE `obs s1 = obs s2`\n" +
    "  proof llvm_ct_smt `CT-L2` receipt \"receipts/impl.json\" sha256 \"" + rec_sha + "\"\n" +
    "  witness `CT-L2`\n  drop ct `NEG-LEAKY-BRANCH`\nend\n"
  let stub_ok_path = tmp + "/stub_ok.mars"
  ignore(write_text_checked(stub_ok_path, mars_stub_ok))
  let (a_rc, a_out) = exec_mars_inproc([
    "mars1", "audit", stub_ok_path, "--fresh", "--format", "json",
  ])
  if a_rc != 0 ||
    !a_out.contains("\"audited\":[\"R_BvGood\"]") ||
    !a_out.contains("CHECKED-IMPL R_BvGood") ||
    !a_out.contains("VERIFIED-IMPL-L2 R_CtL2") {
    cleanup()
    fail("unexpected impl audit output: rc=" + a_rc.to_string() + " out=" + a_out)
  }

  // 1b. Bound stubbed impl row with stale target_sha256 MUST fail closed (exit 1, ok=false)
  let stub_stale_path = tmp + "/stub_stale.mars"
  ignore(
    write_text_checked(
      stub_stale_path,
      "mars 1.0\nmodule ImplLaneAuditStale version 1.0.0\n\n" +
      "requirement R_BvStale:\n" +
      "  status stubbed\n  scope implementation\n  priority MUST\n" +
      "  subject c : `BitVec 64`\n  WHERE hc : `c = 0#64 ∨ c = 1#64`\n" +
      "  THE `ct_select` SHALL PROVE `ct_select c = c`\n" +
      "  proof lean_bv_decide `BV-STALE` receipt \"receipts/impl.json\" sha256 \"" + rec_sha + "\"\n" +
      "  witness `BV-STALE`\n  drop hc `NEG-BROKEN-MASK`\nend\n",
    ),
  )
  let (as_rc, as_out) = exec_mars_inproc([
    "mars1", "audit", stub_stale_path, "--fresh", "--format", "json",
  ])
  if as_rc == 0 || !as_out.contains("target_sha256 mismatch") {
    cleanup()
    fail("expected stubbed impl row with stale target_sha256 to fail closed, got rc=" + as_rc.to_string() + " out=" + as_out)
  }

  // 1c. Bound stubbed SMT row illegally claiming L3 MUST fail closed (exit 1, ok=false)
  let stub_bad_l3_path = tmp + "/stub_bad_l3.mars"
  ignore(
    write_text_checked(
      stub_bad_l3_path,
      "mars 1.0\nmodule ImplLaneAuditBadL3 version 1.0.0\n\n" +
      "requirement R_CtBadL3:\n" +
      "  status stubbed\n  scope implementation\n  priority MUST\n" +
      "  subject s1 : `BitVec 64`\n  subject s2 : `BitVec 64`\n  WHERE ct : `secret_free s1 s2 = true`\n" +
      "  THE `ct_select` SHALL PROVE `obs s1 = obs s2`\n" +
      "  proof llvm_ct_smt `CT-BAD-L3` receipt \"receipts/impl.json\" sha256 \"" + rec_sha + "\"\n" +
      "  witness `CT-BAD-L3`\n  drop ct `NEG-LEAKY-BRANCH`\nend\n",
    ),
  )
  let (al_rc, al_out) = exec_mars_inproc([
    "mars1", "audit", stub_bad_l3_path, "--fresh", "--format", "json",
  ])
  if al_rc == 0 || !al_out.contains("capped at L2") {
    cleanup()
    fail("expected stubbed SMT row claiming L3 to fail closed, got rc=" + al_rc.to_string() + " out=" + al_out)
  }

  // 2. Statement with `status proved` + stale target_sha256 MUST fail closed (exit 1)
  let mars_bad_proved =
    "mars 1.0\nmodule ImplBadProved version 1.0.0\n\n" +
    "statement S_BadProved \"stale target hash must fail\":\n" +
    "  status proved\n" +
    "  lean `∀ (a b : Nat), a + b = b + a`\n" +
    "  proof lean_bv_decide `BV-STALE` receipt \"receipts/impl.json\" sha256 \"" + rec_sha + "\"\n" +
    "  witness `BV-GOOD`\n" +
    "  drop hc `NEG-BROKEN-MASK`\n" +
    "end\n"
  let bad_proved_path = tmp + "/bad_proved.mars"
  ignore(write_text_checked(bad_proved_path, mars_bad_proved))
  let (bp_rc, bp_out) = exec_mars_inproc([
    "mars1", "audit", bad_proved_path, "--fresh", "--format", "json",
  ])
  if bp_rc == 0 || !bp_out.contains("target_sha256 mismatch") {
    cleanup()
    fail("expected status proved with stale target_sha256 to fail closed, got rc=" + bp_rc.to_string() + " out=" + bp_out)
  }

  // 3. Statement with `status proved` + SMT-capped lane `llvm_ct_smt` MUST fail with MARS-E060
  let mars_smt_proved =
    "mars 1.0\nmodule ImplSmtProved version 1.0.0\n\n" +
    "statement S_SmtProved \"SMT lane cannot claim status proved\":\n" +
    "  status proved\n" +
    "  lean `∀ (a b : Nat), a + b = b + a`\n" +
    "  proof llvm_ct_smt `CT-L2` receipt \"receipts/impl.json\" sha256 \"" + rec_sha + "\"\n" +
    "  witness `CT-L2`\n" +
    "  drop ct `NEG-LEAKY-BRANCH`\n" +
    "end\n"
  let smt_proved_path = tmp + "/smt_proved.mars"
  ignore(write_text_checked(smt_proved_path, mars_smt_proved))
  let (sp_rc, sp_out) = exec_mars_inproc([
    "mars1", "check", smt_proved_path, "--fresh", "--format", "json",
  ])
  if sp_rc == 0 || !sp_out.contains("MARS-E060") {
    cleanup()
    fail("expected SMT lane with status proved to fail with MARS-E060, got rc=" + sp_rc.to_string() + " out=" + sp_out)
  }

  // 4. Transitive sibling `.lean` import staging: TopMod imports SiblingMod (unpinned sibling in same dir)
  if host_which("lean").length() == 0 {
    if mars_wb_require_tool("SELUNE_REQUIRE_LEAN") {
      cleanup()
      fail("SELUNE_REQUIRE_LEAN=1 set, but lean executable not found on host")
    }
    println("[SKIP] transitive sibling Lean import audit: lean binary not installed (set SELUNE_REQUIRE_LEAN=1 to fail closed)")
    cleanup()
    return
  }
  let lean_dir = tmp + "/lean_ws"
  ignore(host_mkdir_p(lean_dir))
  ignore(
    write_text_checked(
      lean_dir + "/SiblingHelper.lean",
      "namespace SiblingHelper\ntheorem helper_swap (P Q : Prop) (h : P ∧ Q) : Q ∧ P := ⟨h.2, h.1⟩\nend SiblingHelper\n",
    ),
  )
  let top_lean = lean_dir + "/TopMod.lean"
  ignore(
    write_text_checked(
      top_lean,
      "import SiblingHelper\nnamespace TopMod\ntheorem top_ok (P Q : Prop) (h : P ∧ Q) : Q ∧ P := SiblingHelper.helper_swap P Q h\nend TopMod\n",
    ),
  )
  let top_sha = match sha256_file_hex(top_lean) {
    Ok(h) => h
    Err(e) => {
      cleanup()
      fail(e)
    }
  }
  let mars_trans =
    "mars 1.0\nmodule ImplTransitiveLean version 1.0.0\n" +
    "lean-import TopMod from \"lean_ws/TopMod.lean\" sha256 \"" + top_sha + "\"\n\n" +
    "statement S_TopOk \"transitive sibling lean import compiles and audits\":\n" +
    "  status proved\n" +
    "  lean `∀ (P Q : Prop), P ∧ Q → Q ∧ P`\n" +
    "  proof lean `TopMod.top_ok`\n" +
    "end\n"
  let trans_path = tmp + "/trans.mars"
  ignore(write_text_checked(trans_path, mars_trans))
  let (tr_rc, tr_out) = exec_mars_inproc([
    "mars1", "audit", trans_path, "--fresh", "--format", "json",
  ])
  if tr_rc != 0 || !tr_out.contains("\"audited\":[\"S_TopOk\"]") {
    cleanup()
    fail("expected transitive sibling Lean import to audit cleanly, got rc=" + tr_rc.to_string() + " out=" + tr_out)
  }

  cleanup()
}

///|
test "impl_proof_lane_strict_controls_receipt_hardening_and_lean_semantic_audit" {
  let tmp = match host_mkdtemp("mars-impl-strict-") {
    Some(d) => d
    None => fail("failed to create temp dir")
  }
  fn cleanup() -> Unit {
    host_rm_rf(tmp)
  }

  let src_dir = tmp + "/src"
  let rec_dir = tmp + "/receipts"
  let lean_dir = tmp + "/lean_impl"
  ignore(host_mkdir_p(src_dir))
  ignore(host_mkdir_p(rec_dir))
  ignore(host_mkdir_p(lean_dir))

  let target_file = src_dir + "/kernel.mbt"
  let neg_file = src_dir + "/neg_control.lean"
  ignore(write_text_checked(target_file, "pub fn mask(c : UInt64) -> UInt64 { 0UL - c }\n"))
  ignore(write_text_checked(neg_file, "theorem neg_ctrl : (1 : Nat) = 2 := by decide\n"))
  let target_sha = match sha256_file_hex(target_file) {
    Ok(h) => h
    Err(e) => {
      cleanup()
      fail(e)
    }
  }
  let neg_sha = match sha256_file_hex(neg_file) {
    Ok(h) => h
    Err(e) => {
      cleanup()
      fail(e)
    }
  }
  let bad_sha = "ffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff"

  // Receipt A: valid L3 + valid refuted drop with disk hash, PLUS:
  // - BV-NO-LEVEL: missing explicit evidence_level (MUST NOT default to L3!)
  // - NEG-FAKE: negative control with status="proved" instead of "refuted"
  // - NEG-BAD-HASH: negative control with wrong target_sha256
  let rec_a_json =
    "{\n" +
    "  \"positive_proofs\": [\n" +
    "    {\"evidence_level\":\"L3\",\"expected_outcome\":\"proved\",\"ir_only\":false,\"upgradable_to_l3\":false,\"receipt\":{\"backend\":\"lean_bv_decide\",\"obligation_id\":\"BV-OK\",\"status\":\"proved\",\"target_path\":\"src/kernel.mbt\",\"target_sha256\":\"" + target_sha + "\"}},\n" +
    "    {\"expected_outcome\":\"proved\",\"ir_only\":false,\"upgradable_to_l3\":false,\"receipt\":{\"backend\":\"lean_bv_decide\",\"obligation_id\":\"BV-NO-LEVEL\",\"status\":\"proved\",\"target_path\":\"src/kernel.mbt\",\"target_sha256\":\"" + target_sha + "\"}}\n" +
    "  ],\n" +
    "  \"negative_controls\": [\n" +
    "    {\"evidence_level\":\"L2\",\"expected_outcome\":\"refuted\",\"upgradable_to_l3\":false,\"receipt\":{\"backend\":\"lean_bv_decide\",\"obligation_id\":\"NEG-OK\",\"status\":\"refuted\",\"target_path\":\"src/neg_control.lean\",\"target_sha256\":\"" + neg_sha + "\"}},\n" +
    "    {\"evidence_level\":\"L2\",\"expected_outcome\":\"refuted\",\"upgradable_to_l3\":false,\"receipt\":{\"backend\":\"lean_bv_decide\",\"obligation_id\":\"NEG-FAKE\",\"status\":\"proved\",\"target_path\":\"src/neg_control.lean\",\"target_sha256\":\"" + neg_sha + "\"}},\n" +
    "    {\"evidence_level\":\"L2\",\"expected_outcome\":\"refuted\",\"upgradable_to_l3\":false,\"receipt\":{\"backend\":\"lean_bv_decide\",\"obligation_id\":\"NEG-BAD-HASH\",\"status\":\"refuted\",\"target_path\":\"src/neg_control.lean\",\"target_sha256\":\"" + bad_sha + "\"}}\n" +
    "  ]\n" +
    "}\n"
  let rec_a_path = rec_dir + "/rec_a.json"
  ignore(write_text_checked(rec_a_path, rec_a_json))
  let rec_a_sha = match sha256_file_hex(rec_a_path) {
    Ok(h) => h
    Err(e) => {
      cleanup()
      fail(e)
    }
  }

  // Receipt B: completely omits negative_controls array (MUST fail closed!)
  let rec_no_neg_json =
    "{\n" +
    "  \"positive_proofs\": [\n" +
    "    {\"evidence_level\":\"L3\",\"expected_outcome\":\"proved\",\"ir_only\":false,\"upgradable_to_l3\":false,\"receipt\":{\"backend\":\"lean_bv_decide\",\"obligation_id\":\"BV-OK\",\"status\":\"proved\",\"target_path\":\"src/kernel.mbt\",\"target_sha256\":\"" + target_sha + "\"}}\n" +
    "  ]\n" +
    "}\n"
  let rec_no_neg_path = rec_dir + "/rec_no_neg.json"
  ignore(write_text_checked(rec_no_neg_path, rec_no_neg_json))
  let rec_no_neg_sha = match sha256_file_hex(rec_no_neg_path) {
    Ok(h) => h
    Err(e) => {
      cleanup()
      fail(e)
    }
  }

  // 1a. Missing `witness` on impl-lane `status proved` statement MUST fail audit
  let p_no_wit = tmp + "/no_wit.mars"
  ignore(
    write_text_checked(
      p_no_wit,
      "mars 1.0\nmodule NoWit version 1.0.0\n" +
      "statement S_NoWit \"missing witness fails\":\n" +
      "  status proved\n" +
      "  lean `∀ (a : Nat), a = a`\n" +
      "  proof lean_bv_decide `BV-OK` receipt \"receipts/rec_a.json\" sha256 \"" + rec_a_sha + "\"\n" +
      "  drop hc `NEG-OK`\n" +
      "end\n",
    ),
  )
  let (nw_rc, nw_out) = exec_mars_inproc([
    "mars1", "audit", p_no_wit, "--fresh", "--format", "json",
  ])
  if nw_rc == 0 || !nw_out.contains("MARS-E014") {
    cleanup()
    fail("expected missing witness on impl-lane proved statement to fail with MARS-E014, got rc=" + nw_rc.to_string() + " out=" + nw_out)
  }

  // 1b. Missing `drop` on impl-lane `status proved` statement MUST fail audit
  let p_no_drop = tmp + "/no_drop.mars"
  ignore(
    write_text_checked(
      p_no_drop,
      "mars 1.0\nmodule NoDrop version 1.0.0\n" +
      "statement S_NoDrop \"missing drop fails\":\n" +
      "  status proved\n" +
      "  lean `∀ (a : Nat), a = a`\n" +
      "  proof lean_bv_decide `BV-OK` receipt \"receipts/rec_a.json\" sha256 \"" + rec_a_sha + "\"\n" +
      "  witness `BV-OK`\n" +
      "end\n",
    ),
  )
  let (nd_rc, nd_out) = exec_mars_inproc([
    "mars1", "audit", p_no_drop, "--fresh", "--format", "json",
  ])
  if nd_rc == 0 || !nd_out.contains("MARS-E015") {
    cleanup()
    fail("expected missing drop on impl-lane proved statement to fail with MARS-E015, got rc=" + nd_rc.to_string() + " out=" + nd_out)
  }

  // 2. Missing `evidence_level` on non-SMT JSON receipt MUST fail audit (never defaults to L3!)
  let p_no_lvl = tmp + "/no_level.mars"
  ignore(
    write_text_checked(
      p_no_lvl,
      "mars 1.0\nmodule NoLevel version 1.0.0\n" +
      "statement S_NoLevel \"missing evidence_level never defaults to L3\":\n" +
      "  status proved\n" +
      "  lean `∀ (a : Nat), a = a`\n" +
      "  proof lean_bv_decide `BV-NO-LEVEL` receipt \"receipts/rec_a.json\" sha256 \"" + rec_a_sha + "\"\n" +
      "  witness `BV-OK`\n" +
      "  drop hc `NEG-OK`\n" +
      "end\n",
    ),
  )
  let (nl_rc, nl_out) = exec_mars_inproc([
    "mars1", "audit", p_no_lvl, "--fresh", "--format", "json",
  ])
  if nl_rc == 0 || !nl_out.contains("explicit evidence_level") {
    cleanup()
    fail("expected missing evidence_level to fail closed, got rc=" + nl_rc.to_string() + " out=" + nl_out)
  }

  // 3a. Fake drop label with status != "refuted" MUST fail audit
  let p_fake_drop = tmp + "/fake_drop.mars"
  ignore(
    write_text_checked(
      p_fake_drop,
      "mars 1.0\nmodule FakeDrop version 1.0.0\n" +
      "statement S_FakeDrop \"unrefuted drop must fail\":\n" +
      "  status proved\n" +
      "  lean `∀ (a : Nat), a = a`\n" +
      "  proof lean_bv_decide `BV-OK` receipt \"receipts/rec_a.json\" sha256 \"" + rec_a_sha + "\"\n" +
      "  witness `BV-OK`\n" +
      "  drop hc `NEG-FAKE`\n" +
      "end\n",
    ),
  )
  let (fd_rc, fd_out) = exec_mars_inproc([
    "mars1", "audit", p_fake_drop, "--fresh", "--format", "json",
  ])
  if fd_rc == 0 || !fd_out.contains("is not refuted") {
    cleanup()
    fail("expected drop with status!=refuted to fail closed, got rc=" + fd_rc.to_string() + " out=" + fd_out)
  }

  // 3b. Drop negative control with tampered target_sha256 MUST fail audit
  let p_bad_drop_sha = tmp + "/bad_drop_sha.mars"
  ignore(
    write_text_checked(
      p_bad_drop_sha,
      "mars 1.0\nmodule BadDropSha version 1.0.0\n" +
      "statement S_BadDropSha \"tampered drop disk hash must fail\":\n" +
      "  status proved\n" +
      "  lean `∀ (a : Nat), a = a`\n" +
      "  proof lean_bv_decide `BV-OK` receipt \"receipts/rec_a.json\" sha256 \"" + rec_a_sha + "\"\n" +
      "  witness `BV-OK`\n" +
      "  drop hc `NEG-BAD-HASH`\n" +
      "end\n",
    ),
  )
  let (bds_rc, bds_out) = exec_mars_inproc([
    "mars1", "audit", p_bad_drop_sha, "--fresh", "--format", "json",
  ])
  if bds_rc == 0 || !bds_out.contains("drop negative control target_sha256 mismatch") {
    cleanup()
    fail("expected tampered drop target_sha256 to fail closed, got rc=" + bds_rc.to_string() + " out=" + bds_out)
  }

  // 3c. Receipt missing negative_controls array entirely MUST fail audit (cannot bypass drop check)
  let p_no_neg_arr = tmp + "/no_neg_arr.mars"
  ignore(
    write_text_checked(
      p_no_neg_arr,
      "mars 1.0\nmodule NoNegArr version 1.0.0\n" +
      "statement S_NoNegArr \"missing negative_controls must fail\":\n" +
      "  status proved\n" +
      "  lean `∀ (a : Nat), a = a`\n" +
      "  proof lean_bv_decide `BV-OK` receipt \"receipts/rec_no_neg.json\" sha256 \"" + rec_no_neg_sha + "\"\n" +
      "  witness `BV-OK`\n" +
      "  drop hc `NEG-OK`\n" +
      "end\n",
    ),
  )
  let (nna_rc, nna_out) = exec_mars_inproc([
    "mars1", "audit", p_no_neg_arr, "--fresh", "--format", "json",
  ])
  if nna_rc == 0 || !nna_out.contains("missing non-empty negative_controls") {
    cleanup()
    fail("expected missing negative_controls array to fail closed, got rc=" + nna_rc.to_string() + " out=" + nna_out)
  }

  // 4. Lean-file branch POSITIVE control: pure-kernel Lean 4.36.0 proof with exact type,
  //    exact existential witness, and exact premise-removal drop counterexample PASSES audit!
  let good_lean_path = lean_dir + "/good_mask.lean"
  let good_lean_src =
    "theorem ct_mask_ok (c : BitVec 8) (hc : c = 0#8 ∨ c = 1#8) :\n" +
    "    (0#8 - c) = 0#8 ∨ (0#8 - c) = 0xFF#8 := by\n" +
    "  rcases hc with rfl | rfl <;> decide\n\n" +
    "theorem ct_mask_wit : ∃ (c : BitVec 8), c = 0#8 ∨ c = 1#8 :=\n" +
    "  ⟨0#8, Or.inl rfl⟩\n\n" +
    "theorem ct_mask_drop_hc :\n" +
    "    ∃ (c : BitVec 8), ¬ (c = 0#8 ∨ c = 1#8) ∧ ¬ ((0#8 - c) = 0#8 ∨ (0#8 - c) = 0xFF#8) := by\n" +
    "  refine ⟨2#8, ?_, ?_⟩ <;> decide\n"
  ignore(write_text_checked(good_lean_path, good_lean_src))
  let good_lean_sha = match sha256_file_hex(good_lean_path) {
    Ok(h) => h
    Err(e) => {
      cleanup()
      fail(e)
    }
  }
  let p_lean_ok = tmp + "/lean_ok.mars"
  ignore(
    write_text_checked(
      p_lean_ok,
      "mars 1.0\nmodule LeanImplOk version 1.0.0\n\n" +
      "requirement R_LeanMaskOk:\n" +
      "  status stubbed\n  scope implementation\n  priority MUST\n" +
      "  subject c : `BitVec 8`\n" +
      "  WHERE hc : `c = 0#8 ∨ c = 1#8`\n" +
      "  THE `ct_mask` SHALL PROVE `(0#8 - c) = 0#8 ∨ (0#8 - c) = 0xFF#8`\n" +
      "  proof lean_bv_decide `ct_mask_ok` from \"lean_impl/good_mask.lean\" sha256 \"" + good_lean_sha + "\"\n" +
      "  witness `ct_mask_wit`\n" +
      "  drop hc `ct_mask_drop_hc`\n" +
      "end\n\n" +
      "statement S_LeanMaskOk \"pure kernel mask theorem matches exact type\":\n" +
      "  status proved\n" +
      "  lean `∀ (c : BitVec 8), (c = 0#8 ∨ c = 1#8) → ((0#8 - c) = 0#8 ∨ (0#8 - c) = 0xFF#8)`\n" +
      "  proof lean_bv_decide `ct_mask_ok` from \"lean_impl/good_mask.lean\" sha256 \"" + good_lean_sha + "\"\n" +
      "  witness `ct_mask_wit`\n" +
      "  drop hc `ct_mask_drop_hc`\n" +
      "end\n",
    ),
  )
  let (lo_rc, lo_out) = exec_mars_inproc([
    "mars1", "audit", p_lean_ok, "--fresh", "--format", "json",
  ])
  if host_which("lean").length() == 0 {
    if mars_wb_require_tool("SELUNE_REQUIRE_LEAN") {
      cleanup()
      fail("SELUNE_REQUIRE_LEAN=1 set, but lean executable not found on host")
    }
    // Fail-closed check: even without Lean installed, `audit` MUST reject (never pass!).
    if lo_rc == 0 {
      cleanup()
      fail("expected audit without lean binary to fail closed, got rc=0")
    }
    println("[SKIP] live Lean semantic audit assertions: lean binary not installed (set SELUNE_REQUIRE_LEAN=1 to fail closed)")
    cleanup()
    return
  }
  if lo_rc != 0 ||
    !lo_out.contains("\"R_LeanMaskOk\"") ||
    !lo_out.contains("\"S_LeanMaskOk\"") ||
    !lo_out.contains("CHECKED-IMPL R_LeanMaskOk") ||
    !lo_out.contains("CHECKED-IMPL S_LeanMaskOk") {
    cleanup()
    fail("expected pure-kernel Lean impl artifact to audit cleanly, got rc=" + lo_rc.to_string() + " out=" + lo_out)
  }

  // 5a. Lean-file branch NEGATIVE control: WRONG theorem type MUST fail audit!
  let p_wrong_type = tmp + "/lean_wrong_type.mars"
  ignore(
    write_text_checked(
      p_wrong_type,
      "mars 1.0\nmodule LeanWrongType version 1.0.0\n" +
      "statement S_WrongType \"mismatched lean type must fail\":\n" +
      "  status proved\n" +
      "  lean `∀ (c : BitVec 8), (c = 0#8 ∨ c = 1#8) → (0#8 - c) = 0#8`\n" +
      "  proof lean_bv_decide `ct_mask_ok` from \"lean_impl/good_mask.lean\" sha256 \"" + good_lean_sha + "\"\n" +
      "  witness `ct_mask_wit`\n" +
      "  drop hc `ct_mask_drop_hc`\n" +
      "end\n",
    ),
  )
  let (wt_rc, wt_out) = exec_mars_inproc([
    "mars1", "audit", p_wrong_type, "--fresh", "--format", "json",
  ])
  if wt_rc == 0 || !wt_out.contains("type mismatch") {
    cleanup()
    fail("expected Lean-file impl row with wrong theorem type to fail closed, got rc=" + wt_rc.to_string() + " out=" + wt_out)
  }

  // 5b. Lean-file branch NEGATIVE control: live `by bv_decide` generating `_native.bv_decide.ax_*` MUST fail audit!
  let bv_ax_lean_path = lean_dir + "/bv_native_axiom.lean"
  let bv_ax_lean_src =
    "import Std.Tactic.BVDecide\n\n" +
    "theorem ct_select_bv_native (c a b : BitVec 64) (hc : c = 0#64 ∨ c = 1#64) :\n" +
    "    b ^^^ ((0#64 - c) &&& (a ^^^ b)) = (if c = 1#64 then a else b) := by\n" +
    "  bv_decide\n\n" +
    "theorem ct_select_wit : ∃ (c : BitVec 64), c = 0#64 ∨ c = 1#64 :=\n" +
    "  ⟨0#64, Or.inl rfl⟩\n\n" +
    "theorem ct_select_drop :\n" +
    "    ∃ (c a b : BitVec 64), ¬ (c = 0#64 ∨ c = 1#64) ∧ ¬ (b ^^^ ((0#64 - c) &&& (a ^^^ b)) = (if c = 1#64 then a else b)) := by\n" +
    "  refine ⟨2#64, 2#64, 0#64, ?_, ?_⟩ <;> decide\n"
  ignore(write_text_checked(bv_ax_lean_path, bv_ax_lean_src))
  let bv_ax_sha = match sha256_file_hex(bv_ax_lean_path) {
    Ok(h) => h
    Err(e) => {
      cleanup()
      fail(e)
    }
  }
  let p_bv_ax = tmp + "/lean_bv_axiom.mars"
  ignore(
    write_text_checked(
      p_bv_ax,
      "mars 1.0\nmodule LeanBvNativeAxiom version 1.0.0\n" +
      "statement S_BvNativeAxiom \"native bv_decide axiom must fail strict allow-list\":\n" +
      "  status proved\n" +
      "  lean `∀ (c a b : BitVec 64), (c = 0#64 ∨ c = 1#64) → b ^^^ ((0#64 - c) &&& (a ^^^ b)) = (if c = 1#64 then a else b)`\n" +
      "  proof lean_bv_decide `ct_select_bv_native` from \"lean_impl/bv_native_axiom.lean\" sha256 \"" + bv_ax_sha + "\"\n" +
      "  witness `ct_select_wit`\n" +
      "  drop hc `ct_select_drop`\n" +
      "end\n",
    ),
  )
  let (ba_rc, ba_out) = exec_mars_inproc([
    "mars1", "audit", p_bv_ax, "--fresh", "--format", "json",
  ])
  if ba_rc == 0 || !ba_out.contains("_native.bv_decide") {
    cleanup()
    fail("expected Lean-file impl row with _native.bv_decide axiom to fail closed, got rc=" + ba_rc.to_string() + " out=" + ba_out)
  }

  // 5c. Lean-file branch NEGATIVE control: broken premise-removal `drop` type MUST fail closed (exit 1, ok=false)!
  let p_bad_drop_lean = tmp + "/lean_bad_drop.mars"
  ignore(
    write_text_checked(
      p_bad_drop_lean,
      "mars 1.0\nmodule LeanBadDrop version 1.0.0\n" +
      "requirement R_BadDrop:\n" +
      "  status stubbed\n  scope implementation\n  priority MUST\n" +
      "  subject c : `BitVec 8`\n" +
      "  WHERE hc : `c = 0#8 ∨ c = 1#8`\n" +
      "  THE `ct_mask` SHALL PROVE `(0#8 - c) = 0#8 ∨ (0#8 - c) = 0xFF#8`\n" +
      "  proof lean_bv_decide `ct_mask_ok` from \"lean_impl/good_mask.lean\" sha256 \"" + good_lean_sha + "\"\n" +
      "  witness `ct_mask_wit`\n" +
      "  drop hc `ct_mask_wit`\n" +
      "end\n",
    ),
  )
  let (bdl_rc, bdl_out) = exec_mars_inproc([
    "mars1", "audit", p_bad_drop_lean, "--fresh", "--format", "json",
  ])
  if bdl_rc == 0 || !bdl_out.contains("type mismatch") {
    cleanup()
    fail("expected broken premise-removal drop type to fail closed with exit 1 + type mismatch, got rc=" + bdl_rc.to_string() + " out=" + bdl_out)
  }

  cleanup()
}

///|
test "impl_proof_lane_f04_receipt_lean_exact_type_trivial_true_and_premise_drop" {
  if host_which("lean").length() == 0 {
    if mars_wb_require_tool("SELUNE_REQUIRE_LEAN") {
      fail("SELUNE_REQUIRE_LEAN=1 set, but lean executable not found on host")
    }
    println("[SKIP] impl_proof_lane_f04 Lean exact-type audit: lean binary not installed (set SELUNE_REQUIRE_LEAN=1 to fail closed)")
    return
  }
  let tmp = match host_mkdtemp("mars-impl-f04-") {
    Some(d) => d
    None => fail("failed to create temp dir")
  }
  fn cleanup() -> Unit {
    host_rm_rf(tmp)
  }

  let lean_dir = tmp + "/lean"
  let neg_dir = tmp + "/neg"
  let rec_dir = tmp + "/receipts"
  ignore(host_mkdir_p(lean_dir))
  ignore(host_mkdir_p(neg_dir))
  ignore(host_mkdir_p(rec_dir))

  // Real HEAD fixtures: copy silverfire_ct_select_u64.lean and ct_select_broken_mask.lean
  let repo_pos = host_realpath("../../libs/formal_bridge/fixtures/lean/silverfire_ct_select_u64.lean")
  let repo_neg = host_realpath("../../libs/formal_bridge/fixtures/negative_controls/ct_select_broken_mask.lean")
  let pos_bytes = @fs.read_file_to_bytes(repo_pos) catch {
    _ => {
      cleanup()
      fail("cannot read HEAD fixture silverfire_ct_select_u64.lean")
    }
  }
  let neg_bytes = @fs.read_file_to_bytes(repo_neg) catch {
    _ => {
      cleanup()
      fail("cannot read HEAD fixture ct_select_broken_mask.lean")
    }
  }
  let real_pos_path = lean_dir + "/silverfire_ct_select_u64.lean"
  let real_neg_path = neg_dir + "/ct_select_broken_mask.lean"
  @fs.write_bytes_to_file(real_pos_path, pos_bytes) catch {
    _ => {
      cleanup()
      fail("failed writing staged real_pos_path")
    }
  }
  @fs.write_bytes_to_file(real_neg_path, neg_bytes) catch {
    _ => {
      cleanup()
      fail("failed writing staged real_neg_path")
    }
  }
  let real_pos_sha = match sha256_file_hex(real_pos_path) {
    Ok(h) => h
    Err(e) => {
      cleanup()
      fail(e)
    }
  }
  let real_neg_sha = match sha256_file_hex(real_neg_path) {
    Ok(h) => h
    Err(e) => {
      cleanup()
      fail(e)
    }
  }

  // Test A (Reproducer fd9293bd): weakened trivial `True := trivial` L3 target with
  // matching receipt hash and ledger pin MUST FAIL CLOSED (`ok: false`, exit non-zero)!
  let trivial_pos_path = lean_dir + "/trivial_true.lean"
  ignore(
    write_text_checked(
      trivial_pos_path,
      "theorem silverfire_ct_select_u64_sound : True := trivial\n#print axioms silverfire_ct_select_u64_sound\n",
    ),
  )
  let trivial_pos_sha = match sha256_file_hex(trivial_pos_path) {
    Ok(h) => h
    Err(e) => {
      cleanup()
      fail(e)
    }
  }
  let rec_trivial_path = rec_dir + "/trivial.json"
  ignore(
    write_text_checked(
      rec_trivial_path,
      "{\n" +
      "  \"positive_proofs\": [\n" +
      "    {\"axioms_audit\":\"kernel-only: []\",\"evidence_level\":\"L3\",\"expected_outcome\":\"proved\",\"ir_only\":false,\"target_symbol\":\"silverfire_ct_select_u64_sound\",\"upgradable_to_l3\":false,\"receipt\":{\"backend\":\"lean_bv_decide\",\"obligation_id\":\"SF-BV-CT-SELECT-U64\",\"property_kind\":\"bv_functional_soundness\",\"status\":\"proved\",\"target_path\":\"lean/trivial_true.lean\",\"target_sha256\":\"" + trivial_pos_sha + "\"}}\n" +
      "  ],\n" +
      "  \"negative_controls\": [\n" +
      "    {\"evidence_level\":\"L2\",\"expected_outcome\":\"refuted\",\"ir_only\":false,\"target_symbol\":\"silverfire_ct_select_broken_mask_neg\",\"upgradable_to_l3\":false,\"receipt\":{\"backend\":\"lean_bv_decide\",\"obligation_id\":\"SF-BV-NEG-CT-SELECT-BROKEN-MASK\",\"property_kind\":\"bv_negative_control\",\"status\":\"refuted\",\"target_path\":\"neg/ct_select_broken_mask.lean\",\"target_sha256\":\"" + real_neg_sha + "\"}}\n" +
      "  ]\n" +
      "}\n",
    ),
  )
  let rec_trivial_sha = match sha256_file_hex(rec_trivial_path) {
    Ok(h) => h
    Err(e) => {
      cleanup()
      fail(e)
    }
  }
  let mars_repro_path = tmp + "/repro_fd9293bd.mars"
  ignore(
    write_text_checked(
      mars_repro_path,
      "mars 1.0\nmodule ReproFd9293bd version 1.0.0\n\n" +
      "requirement Mt008CtSelectMaskBvProof:\n" +
      "  status stubbed\n  scope implementation\n  priority MUST\n" +
      "  subject c : `BitVec 64`\n  subject if_true : `BitVec 64`\n  subject if_false : `BitVec 64`\n" +
      "  WHERE hc : `c = 0#64 ∨ c = 1#64`\n" +
      "  THE `silverfire_ct_select_u64_sound` SHALL PROVE `(if_false ^^^ ((0#64 - c) &&& (if_true ^^^ if_false))) = (if c = 1#64 then if_true else if_false)`\n" +
      "  proof lean_bv_decide `SF-BV-CT-SELECT-U64` receipt \"receipts/trivial.json\" sha256 \"" + rec_trivial_sha + "\"\n" +
      "  witness `SF-BV-CT-SELECT-U64`\n  drop hc `SF-BV-NEG-CT-SELECT-BROKEN-MASK`\nend\n",
    ),
  )
  let (ta_rc, ta_out) = exec_mars_inproc([
    "mars1", "audit", mars_repro_path, "--fresh", "--format", "json",
  ])
  if ta_rc == 0 || !ta_out.contains("\"ok\":false") || !ta_out.contains("type mismatch") {
    cleanup()
    fail("Test A (fd9293bd) expected non-zero failure on trivial True L3 target, got rc=" + ta_rc.to_string() + " out=" + ta_out)
  }

  // Test A2: double-cheat (both Lean theorem AND ledger SHALL PROVE weakened to True) MUST also fail!
  let mars_triv_both = tmp + "/repro_true_both.mars"
  ignore(
    write_text_checked(
      mars_triv_both,
      "mars 1.0\nmodule ReproTrueBoth version 1.0.0\n\n" +
      "statement S_TrivBoth \"cannot discharge True\":\n" +
      "  status proved\n" +
      "  lean `∀ (_x : BitVec 64), True`\n" +
      "  proof lean_bv_decide `SF-BV-CT-SELECT-U64` receipt \"receipts/trivial.json\" sha256 \"" + rec_trivial_sha + "\"\n" +
      "  witness `SF-BV-CT-SELECT-U64`\n  drop hc `SF-BV-NEG-CT-SELECT-BROKEN-MASK`\nend\n",
    ),
  )
  let (ta2_rc, ta2_out) = exec_mars_inproc([
    "mars1", "audit", mars_triv_both, "--fresh", "--format", "json",
  ])
  if ta2_rc == 0 || !ta2_out.contains("\"ok\":false") {
    cleanup()
    fail("Test A2 expected non-zero failure on ∀ _, True L3 target, got rc=" + ta2_rc.to_string() + " out=" + ta2_out)
  }

  // Test B1: weakened / different Lean theorem (proves reflexive `c = c` or drops conclusion) MUST FAIL CLOSED!
  let weak_pos_path = lean_dir + "/weakened.lean"
  ignore(
    write_text_checked(
      weak_pos_path,
      "theorem silverfire_ct_select_u64_sound (c if_true if_false : BitVec 64) (hc : c = 0#64 ∨ c = 1#64) : (if_false ^^^ ((0#64 - c) &&& (if_true ^^^ if_false))) = (if_false ^^^ ((0#64 - c) &&& (if_true ^^^ if_false))) := by cases hc <;> rfl\n",
    ),
  )
  let weak_pos_sha = match sha256_file_hex(weak_pos_path) {
    Ok(h) => h
    Err(e) => {
      cleanup()
      fail(e)
    }
  }
  let rec_weak_path = rec_dir + "/weak.json"
  ignore(
    write_text_checked(
      rec_weak_path,
      "{\n" +
      "  \"positive_proofs\": [\n" +
      "    {\"axioms_audit\":\"kernel-only: []\",\"evidence_level\":\"L3\",\"expected_outcome\":\"proved\",\"ir_only\":false,\"target_symbol\":\"silverfire_ct_select_u64_sound\",\"upgradable_to_l3\":false,\"receipt\":{\"backend\":\"lean_bv_decide\",\"obligation_id\":\"SF-BV-CT-SELECT-U64\",\"property_kind\":\"bv_functional_soundness\",\"status\":\"proved\",\"target_path\":\"lean/weakened.lean\",\"target_sha256\":\"" + weak_pos_sha + "\"}}\n" +
      "  ],\n" +
      "  \"negative_controls\": [\n" +
      "    {\"evidence_level\":\"L2\",\"expected_outcome\":\"refuted\",\"ir_only\":false,\"target_symbol\":\"silverfire_ct_select_broken_mask_neg\",\"upgradable_to_l3\":false,\"receipt\":{\"backend\":\"lean_bv_decide\",\"obligation_id\":\"SF-BV-NEG-CT-SELECT-BROKEN-MASK\",\"property_kind\":\"bv_negative_control\",\"status\":\"refuted\",\"target_path\":\"neg/ct_select_broken_mask.lean\",\"target_sha256\":\"" + real_neg_sha + "\"}}\n" +
      "  ]\n" +
      "}\n",
    ),
  )
  let rec_weak_sha = match sha256_file_hex(rec_weak_path) {
    Ok(h) => h
    Err(e) => {
      cleanup()
      fail(e)
    }
  }
  let mars_weak_path = tmp + "/weak_theorem.mars"
  ignore(
    write_text_checked(
      mars_weak_path,
      "mars 1.0\nmodule WeakTheorem version 1.0.0\n\n" +
      "requirement R_WeakBv:\n" +
      "  status stubbed\n  scope implementation\n  priority MUST\n" +
      "  subject c : `BitVec 64`\n  subject if_true : `BitVec 64`\n  subject if_false : `BitVec 64`\n" +
      "  WHERE hc : `c = 0#64 ∨ c = 1#64`\n" +
      "  THE `silverfire_ct_select_u64_sound` SHALL PROVE `(if_false ^^^ ((0#64 - c) &&& (if_true ^^^ if_false))) = (if c = 1#64 then if_true else if_false)`\n" +
      "  proof lean_bv_decide `SF-BV-CT-SELECT-U64` receipt \"receipts/weak.json\" sha256 \"" + rec_weak_sha + "\"\n" +
      "  witness `SF-BV-CT-SELECT-U64`\n  drop hc `SF-BV-NEG-CT-SELECT-BROKEN-MASK`\nend\n",
    ),
  )
  let (tb1_rc, tb1_out) = exec_mars_inproc([
    "mars1", "audit", mars_weak_path, "--fresh", "--format", "json",
  ])
  if tb1_rc == 0 || !tb1_out.contains("\"ok\":false") || !tb1_out.contains("type mismatch") {
    cleanup()
    fail("Test B1 expected non-zero failure on weakened Lean theorem, got rc=" + tb1_rc.to_string() + " out=" + tb1_out)
  }

  // Build real HEAD receipt JSON pointing to real silverfire_ct_select_u64.lean & ct_select_broken_mask.lean
  let rec_real_path = rec_dir + "/real_head.json"
  ignore(
    write_text_checked(
      rec_real_path,
      "{\n" +
      "  \"positive_proofs\": [\n" +
      "    {\"axioms_audit\":\"kernel-only: [propext, Classical.choice, Quot.sound]\",\"evidence_level\":\"L3\",\"expected_outcome\":\"proved\",\"ir_only\":false,\"target_symbol\":\"silverfire_ct_select_u64_sound\",\"upgradable_to_l3\":false,\"receipt\":{\"backend\":\"lean_bv_decide\",\"obligation_id\":\"SF-BV-CT-SELECT-U64\",\"property_kind\":\"bv_functional_soundness\",\"status\":\"proved\",\"target_path\":\"lean/silverfire_ct_select_u64.lean\",\"target_sha256\":\"" + real_pos_sha + "\"}}\n" +
      "  ],\n" +
      "  \"negative_controls\": [\n" +
      "    {\"evidence_level\":\"L2\",\"expected_outcome\":\"refuted\",\"ir_only\":false,\"target_symbol\":\"silverfire_ct_select_broken_mask_neg\",\"upgradable_to_l3\":false,\"receipt\":{\"backend\":\"lean_bv_decide\",\"obligation_id\":\"SF-BV-NEG-CT-SELECT-BROKEN-MASK\",\"property_kind\":\"bv_negative_control\",\"status\":\"refuted\",\"target_path\":\"neg/ct_select_broken_mask.lean\",\"target_sha256\":\"" + real_neg_sha + "\"}}\n" +
      "  ]\n" +
      "}\n",
    ),
  )
  let rec_real_sha = match sha256_file_hex(rec_real_path) {
    Ok(h) => h
    Err(e) => {
      cleanup()
      fail(e)
    }
  }

  // Test B2: premise-dropping row (ledger strengthens WHERE hc to c = 0#64 or drops premise) MUST FAIL CLOSED!
  let mars_drop_prem = tmp + "/premise_drop.mars"
  ignore(
    write_text_checked(
      mars_drop_prem,
      "mars 1.0\nmodule PremiseDropRow version 1.0.0\n\n" +
      "requirement R_PremiseDrop:\n" +
      "  status stubbed\n  scope implementation\n  priority MUST\n" +
      "  subject c : `BitVec 64`\n  subject if_true : `BitVec 64`\n  subject if_false : `BitVec 64`\n" +
      "  WHERE hc : `c = 0#64`\n" +
      "  THE `silverfire_ct_select_u64_sound` SHALL PROVE `(if_false ^^^ ((0#64 - c) &&& (if_true ^^^ if_false))) = (if c = 1#64 then if_true else if_false)`\n" +
      "  proof lean_bv_decide `SF-BV-CT-SELECT-U64` receipt \"receipts/real_head.json\" sha256 \"" + rec_real_sha + "\"\n" +
      "  witness `SF-BV-CT-SELECT-U64`\n  drop hc `SF-BV-NEG-CT-SELECT-BROKEN-MASK`\nend\n",
    ),
  )
  let (tb2_rc, tb2_out) = exec_mars_inproc([
    "mars1", "audit", mars_drop_prem, "--fresh", "--format", "json",
  ])
  if tb2_rc == 0 || !tb2_out.contains("\"ok\":false") || !tb2_out.contains("type mismatch") {
    cleanup()
    fail("Test B2 expected non-zero failure on premise-mismatched row, got rc=" + tb2_rc.to_string() + " out=" + tb2_out)
  }

  // Test B3: fake negative-control `.lean` that actually proves `True := trivial` (lying status="refuted") MUST FAIL CLOSED!
  let fake_neg_path = neg_dir + "/fake_neg.lean"
  ignore(write_text_checked(fake_neg_path, "theorem silverfire_ct_select_broken_mask_neg : True := trivial\n"))
  let fake_neg_sha = match sha256_file_hex(fake_neg_path) {
    Ok(h) => h
    Err(e) => {
      cleanup()
      fail(e)
    }
  }
  let rec_fakeneg_path = rec_dir + "/fakeneg.json"
  ignore(
    write_text_checked(
      rec_fakeneg_path,
      "{\n" +
      "  \"positive_proofs\": [\n" +
      "    {\"axioms_audit\":\"kernel-only: [propext, Classical.choice, Quot.sound]\",\"evidence_level\":\"L3\",\"expected_outcome\":\"proved\",\"ir_only\":false,\"target_symbol\":\"silverfire_ct_select_u64_sound\",\"upgradable_to_l3\":false,\"receipt\":{\"backend\":\"lean_bv_decide\",\"obligation_id\":\"SF-BV-CT-SELECT-U64\",\"property_kind\":\"bv_functional_soundness\",\"status\":\"proved\",\"target_path\":\"lean/silverfire_ct_select_u64.lean\",\"target_sha256\":\"" + real_pos_sha + "\"}}\n" +
      "  ],\n" +
      "  \"negative_controls\": [\n" +
      "    {\"evidence_level\":\"L2\",\"expected_outcome\":\"refuted\",\"ir_only\":false,\"target_symbol\":\"silverfire_ct_select_broken_mask_neg\",\"upgradable_to_l3\":false,\"receipt\":{\"backend\":\"lean_bv_decide\",\"obligation_id\":\"SF-BV-NEG-CT-SELECT-BROKEN-MASK\",\"property_kind\":\"bv_negative_control\",\"status\":\"refuted\",\"target_path\":\"neg/fake_neg.lean\",\"target_sha256\":\"" + fake_neg_sha + "\"}}\n" +
      "  ]\n" +
      "}\n",
    ),
  )
  let rec_fakeneg_sha = match sha256_file_hex(rec_fakeneg_path) {
    Ok(h) => h
    Err(e) => {
      cleanup()
      fail(e)
    }
  }
  let mars_fakeneg = tmp + "/fake_neg_ctrl.mars"
  ignore(
    write_text_checked(
      mars_fakeneg,
      "mars 1.0\nmodule FakeNegCtrl version 1.0.0\n\n" +
      "requirement R_FakeNeg:\n" +
      "  status stubbed\n  scope implementation\n  priority MUST\n" +
      "  subject c : `BitVec 64`\n  subject if_true : `BitVec 64`\n  subject if_false : `BitVec 64`\n" +
      "  WHERE hc : `c = 0#64 ∨ c = 1#64`\n" +
      "  THE `silverfire_ct_select_u64_sound` SHALL PROVE `(if_false ^^^ ((0#64 - c) &&& (if_true ^^^ if_false))) = (if c = 1#64 then if_true else if_false)`\n" +
      "  proof lean_bv_decide `SF-BV-CT-SELECT-U64` receipt \"receipts/fakeneg.json\" sha256 \"" + rec_fakeneg_sha + "\"\n" +
      "  witness `SF-BV-CT-SELECT-U64`\n  drop hc `SF-BV-NEG-CT-SELECT-BROKEN-MASK`\nend\n",
    ),
  )
  let (tb3_rc, tb3_out) = exec_mars_inproc([
    "mars1", "audit", mars_fakeneg, "--fresh", "--format", "json",
  ])
  if tb3_rc == 0 || !tb3_out.contains("\"ok\":false") || !tb3_out.contains("unexpectedly proved") {
    cleanup()
    fail("Test B3 expected non-zero failure when negative control unexpectedly proves, got rc=" + tb3_rc.to_string() + " out=" + tb3_out)
  }

  // Test C: Real `silverfire_ct_select_u64.lean` + real `ct_select_broken_mask.lean` at HEAD MUST PASS (`ok: true`, exit 0)!
  let mars_real_ok = tmp + "/real_head_ok.mars"
  ignore(
    write_text_checked(
      mars_real_ok,
      "mars 1.0\nmodule RealHeadOk version 1.0.0\n\n" +
      "requirement Mt008CtSelectMaskBvProof:\n" +
      "  status stubbed\n  scope implementation\n  priority MUST\n" +
      "  subject c : `BitVec 64`\n  subject if_true : `BitVec 64`\n  subject if_false : `BitVec 64`\n" +
      "  WHERE hc : `c = 0#64 ∨ c = 1#64`\n" +
      "  THE `silverfire_ct_select_u64_sound` SHALL PROVE `(if_false ^^^ ((0#64 - c) &&& (if_true ^^^ if_false))) = (if c = 1#64 then if_true else if_false)`\n" +
      "  proof lean_bv_decide `SF-BV-CT-SELECT-U64` receipt \"receipts/real_head.json\" sha256 \"" + rec_real_sha + "\"\n" +
      "  witness `SF-BV-CT-SELECT-U64`\n  drop hc `SF-BV-NEG-CT-SELECT-BROKEN-MASK`\nend\n",
    ),
  )
  let (tc_rc, tc_out) = exec_mars_inproc([
    "mars1", "audit", mars_real_ok, "--fresh", "--format", "json",
  ])
  if tc_rc != 0 ||
    !tc_out.contains("\"ok\":true") ||
    !tc_out.contains("\"audited\":[\"Mt008CtSelectMaskBvProof\"]") ||
    !tc_out.contains("CHECKED-IMPL Mt008CtSelectMaskBvProof") {
    cleanup()
    fail("Test C expected real HEAD silverfire_ct_select_u64.lean to audit cleanly, got rc=" + tc_rc.to_string() + " out=" + tc_out)
  }

  cleanup()
}

///|
test "F2: Lake root is found by ancestor walk, bounded at the repo root" {
  let tmp = match host_mkdtemp("mars-lake-root-") {
    Some(d) => host_realpath(d)
    None => fail("mkdtemp failed")
  }
  let proj = tmp + "/proj"
  let deep = proj + "/Sub/Deep"
  assert_true(host_mkdir_p(deep))
  assert_true(host_mkdir_p(proj + "/.lake"))
  @fs.write_string_to_file(proj + "/lakefile.toml", "name = \"p\"\n") catch {
    _ => fail("write lakefile")
  }
  // Nearest built root above the import's own directory is found.
  let (hit, searched) = find_lake_root(deep, tmp)
  assert_eq(hit, Some(proj))
  assert_eq(searched, [deep, proj + "/Sub", proj])
  // A root above the bound is never used.
  let (hit2, searched2) = find_lake_root(deep, proj + "/Sub")
  assert_eq(hit2, None)
  assert_eq(searched2, [deep, proj + "/Sub"])
  // A directory outside the bound is never probed, even if it is a built root.
  let (hit3, searched3) = find_lake_root(proj, tmp + "/elsewhere")
  assert_eq(hit3, None)
  assert_eq(searched3, [])
  // lakefile without .lake/ is not a built root.
  let bare = tmp + "/bare/Inner"
  assert_true(host_mkdir_p(bare))
  @fs.write_string_to_file(tmp + "/bare/lakefile.lean", "-- x\n") catch {
    _ => fail("write lakefile.lean")
  }
  let (hit4, _) = find_lake_root(bare, tmp)
  assert_eq(hit4, None)
  // Receipt line records the root and digests (absent when files are missing).
  let line = lake_root_receipt_line(proj)
  assert_true(line.has_prefix("LAKE-ROOT " + proj + " "))
  assert_true(line.contains("lake-manifest.json sha256=absent"))
  @fs.write_string_to_file(proj + "/lean-toolchain", "leanprover/lean4:v4.36.0\n") catch {
    _ => fail("write lean-toolchain")
  }
  assert_true(
    lake_root_receipt_line(proj).contains(
      "lean-toolchain sha256=" +
      sha256_bytes_hex(@utf8.encode("leanprover/lean4:v4.36.0\n")),
    ),
  )
  host_rm_rf(tmp)
}

///|
test "F2: Lake discovery clears inherited LEAN_PATH and bound is the git toplevel" {
  let argv = lake_env_lean_path_argv()
  assert_eq(argv[0:3].to_owned(), ["env", "-u", "LEAN_PATH"])
  assert_eq(argv[3:].to_owned(), ["lake", "env", "printenv", "LEAN_PATH"])
  let repo_root = match find_mars_repo_root(None) {
    Ok(r) => r
    Err(e) => fail("repo root lookup failed: " + e)
  }
  if host_which("git").length() > 0 {
    assert_eq(lake_search_bound(repo_root + "/libs/mars/cmd"), repo_root)
  }
}

///|
test "F2: missing Lean directory error names the searched roots" {
  let disc : LakeDiscovery = { root: "", lean_path: "", searched: ["/a/b", "/a"] }
  let out = lean_missing_dir_hint("error: No directory 'Veil' or file 'Veil.olean'", disc)
  assert_true(out.contains("searched: /a/b, /a"))
  assert_true(out.contains("no built Lake root found"))
  assert_true(out.contains("lakefile.toml or lakefile.lean plus .lake/"))
  // Unrelated errors are passed through unchanged.
  assert_eq(lean_missing_dir_hint("type mismatch", disc), "type mismatch")
}

///|
test "F2: every pinned import is resolved and conflicting Lake roots fail" {
  let tmp = match host_mkdtemp("mars-lake-conflict-") {
    Some(d) => host_realpath(d)
    None => fail("mkdtemp failed")
  }
  for p in ["A", "B"] {
    assert_true(host_mkdir_p(tmp + "/" + p + "/.lake"))
    @fs.write_string_to_file(tmp + "/" + p + "/lakefile.toml", "name = \"x\"\n") catch {
      _ => fail("write lakefile")
    }
  }
  assert_true(host_mkdir_p(tmp + "/plain"))
  // First import has no Lake root; the second one's root must still be found.
  let later : Map[String, String] = Map([
    ("Plain", tmp + "/plain/Plain.lean"),
    ("InB", tmp + "/B/InB.lean"),
  ])
  match select_lake_root(later, tmp) {
    Ok((root, _)) => assert_eq(root, tmp + "/B")
    Err(e) => fail("unexpected error: " + e)
  }
  // Two imports under the same root agree.
  let same : Map[String, String] = Map([
    ("A1", tmp + "/A/A1.lean"),
    ("A2", tmp + "/A/A2.lean"),
  ])
  match select_lake_root(same, tmp) {
    Ok((root, _)) => assert_eq(root, tmp + "/A")
    Err(e) => fail("unexpected error: " + e)
  }
  // Imports under different roots fail and name both roots.
  let split : Map[String, String] = Map([
    ("InA", tmp + "/A/InA.lean"),
    ("InB", tmp + "/B/InB.lean"),
  ])
  match select_lake_root(split, tmp) {
    Ok((root, _)) => fail("conflict accepted with root " + root)
    Err(e) => {
      assert_true(e.contains("conflicting Lake roots"))
      assert_true(e.contains(tmp + "/A"))
      assert_true(e.contains(tmp + "/B"))
    }
  }
  // An import outside the bound contributes no root.
  match select_lake_root(split, tmp + "/A") {
    Ok((root, _)) => assert_eq(root, tmp + "/A")
    Err(e) => fail("out-of-bound root leaked: " + e)
  }
  host_rm_rf(tmp)
}

///|
test "paired comparisons reject pre-control divergence and accept a delayed effect" {
  guard host_mkdtemp("mars-control-test-") is Some(tmp) else { fail("temporary directory unavailable") }
  defer host_rm_rf(tmp)
  let adapter = tmp + "/adapter.sh"
  let states = ["init", "change", "observe"].map(fn(action) {
    Json::object({"mbt::actionTaken": Json::string(action), "mbt::nondetPicks": Json::object({}), "result": 0})
  })
  let trace = { "states": Json::array(states) }
  let inventory = { "observation": Json::string("result"), "control_action": Json::string("change"),
    "actions": Json::object({"init": Json::object({}), "change": Json::object({}), "observe": Json::object({})}) }
  for (reply, first) in [("[0,0,1]", 2), ("[0,1,1]", 1), ("[0,0,0]", -1), ("[1,0,0]", -2)] {
    @fs.write_string_to_file(adapter, "#!/bin/sh\nif [ \"$2\" = baseline ]; then echo '[0,0,0]'; else echo '" + reply + "'; fi\n")
    assert_eq(run_capture(["chmod", "+x", adapter], tmp, []).0, 0)
    let outcome = compare_trace(trace, inventory, adapter, tmp)
    if first == -2 {
      assert_true(outcome is Err(_))
    } else {
      guard outcome is Ok((3, killed, Object(r))) else { fail("missing comparison") }
      assert_eq(killed, first >= 0)
      assert_eq(json_int_field(r, "first_control_divergence").unwrap_or(-1), first)
    }
  }
}

///|
test "bound Diffo counterexamples retain the report on check and status failure" {
  guard find_mars_repo_root(None) is Ok(root) && host_mkdtemp("mars-bound-diffo-") is Some(tmp) else { fail("fixtures unavailable") }
  defer host_rm_rf(tmp)
  let dir = root + "/mars-next/examples/diffo-import/"
  let campaign = @fs.read_file_to_string(dir + "obligations.mars")
  let summary = @fs.read_file_to_bytes(dir + "fixture.summary.json")
  @fs.write_bytes_to_file(tmp + "/fixture.summary.json", summary)
  let file = tmp + "/obligations.mars"
  let text = campaign.replace(old="  label derived", new="  label derived\n  backs Positive") +
    "\nrequirement Positive:\n  status open\n  role gap\n  owner \"maintainers\"\n  THE `fixture` SHALL PROVE \"All inputs agree.\"\nend\n"
  @fs.write_string_to_file(file, text)
  for cmd in ["check", "status"] {
    let (rc, output) = exec_mars_inproc(["mars", cmd, file, "--json"])
    assert_eq(rc, 1)
    guard parse_json_or_null(output) is Object(r) && r.get("ok") is Some(False) &&
      r.get("diffo") is Some(Object(entries)) && entries.get("ImportFixture") is Some(Object(e)) else { fail(output) }
    assert_eq(json_str_field(e, "status"), "counterexample")
    assert_eq(json_int_field(e, "discrepancies"), Some(2))
    assert_true(@emit.validate_diagnostic_json(Json::object(r)).is_empty())
  }
  @fs.write_string_to_file(file, text.replace(old="mars 1.1", new="mars 1.0"))
  let (rc, output) = exec_mars_inproc(["mars", "check", file, "--json"])
  assert_eq(rc, 1)
  assert_true(output.contains("requires mars 1.1"))
}

///|
test "scheduler prefix diagnosis requires a completed Veil reachability check" {
  let marker = "[not observed] No reachable state satisfies waveAt4 (23ms)."
  let log = marker + "\nerror: Observation not reached"
  assert_true(exhausted_trace_observation(1, log, false, "waveAt4"))
  assert_false(exhausted_trace_observation(1, marker, false, "waveAt4"))
  assert_false(exhausted_trace_observation(1, log, false, "waveAt"))
  assert_false(exhausted_trace_observation(1, log, true, "waveAt4"))
  assert_false(exhausted_trace_observation(124, log, false, "waveAt4"))
}

///|
test "trace directories apply only to explicitly exercised conformance rows" {
  let (_, no_exercise) = exec_mars_inproc(["mars","check","unused","--trace-dir","Capture=."])
  assert_true(no_exercise.contains("requires --exercise"))
  let (rc, repeat) = exec_mars_inproc(["mars","check","unused","--exercise",
    "--trace-dir","Capture=first","--trace-dir","Capture=second"])
  assert_eq(rc, 2)
  assert_true(repeat.contains("unique ROW=DIR"))
}
