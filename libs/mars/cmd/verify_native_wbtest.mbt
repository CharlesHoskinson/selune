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
test "sol10_impl_proof_lane_audit_discharge_lattice_and_transitive_lean_imports" {
  let tmp = match host_mkdtemp("mars-sol10-audit-") {
    Some(d) => d
    None => fail("failed to create temp dir")
  }
  fn cleanup() -> Unit {
    host_rm_rf(tmp)
  }

  // Create target source file on disk and compute its exact SHA-256
  let src_dir = tmp + "/src"
  let rec_dir = tmp + "/receipts"
  ignore(host_mkdir_p(src_dir))
  ignore(host_mkdir_p(rec_dir))
  let target_file = src_dir + "/ct.mbt"
  ignore(
    write_text_checked(
      target_file,
      "pub fn ct_select(c : UInt64, a : UInt64, b : UInt64) -> UInt64 {\n  b ^ ((0UL - c) & (a ^ b))\n}\n",
    ),
  )
  let target_sha = match sha256_file_hex(target_file) {
    Ok(h) => h
    Err(e) => {
      cleanup()
      fail(e)
    }
  }
  let bad_target_sha = "0000000000000000000000000000000000000000000000000000000000000000"

  // Build valid implementation receipt bundle:
  // - BV-GOOD: lean_bv_decide, L3, matches target_file sha256, has refuted drop control
  // - BV-STALE: lean_bv_decide, L3, WRONG target_sha256
  // - CT-L2: llvm_ct_smt, L2 (honest cap), matches target_file sha256
  // - CT-BAD-L3: llvm_ct_smt, L3 (illegal lattice upgrade!)
  let receipt_json =
    "{\n" +
    "  \"positive_proofs\": [\n" +
    "    {\"evidence_level\":\"L3\",\"expected_outcome\":\"proved\",\"upgradable_to_l3\":false,\"receipt\":{\"backend\":\"lean_bv_decide\",\"obligation_id\":\"BV-GOOD\",\"status\":\"proved\",\"target_path\":\"src/ct.mbt\",\"target_sha256\":\"" + target_sha + "\"}},\n" +
    "    {\"evidence_level\":\"L3\",\"expected_outcome\":\"proved\",\"upgradable_to_l3\":false,\"receipt\":{\"backend\":\"lean_bv_decide\",\"obligation_id\":\"BV-STALE\",\"status\":\"proved\",\"target_path\":\"src/ct.mbt\",\"target_sha256\":\"" + bad_target_sha + "\"}},\n" +
    "    {\"evidence_level\":\"L2\",\"expected_outcome\":\"proved\",\"upgradable_to_l3\":false,\"receipt\":{\"backend\":\"llvm_ct_smt\",\"obligation_id\":\"CT-L2\",\"status\":\"proved\",\"target_path\":\"src/ct.mbt\",\"target_sha256\":\"" + target_sha + "\"}},\n" +
    "    {\"evidence_level\":\"L3\",\"expected_outcome\":\"proved\",\"upgradable_to_l3\":false,\"receipt\":{\"backend\":\"llvm_ct_smt\",\"obligation_id\":\"CT-BAD-L3\",\"status\":\"proved\",\"target_path\":\"src/ct.mbt\",\"target_sha256\":\"" + target_sha + "\"}}\n" +
    "  ],\n" +
    "  \"negative_controls\": [\n" +
    "    {\"evidence_level\":\"L2\",\"expected_outcome\":\"refuted\",\"upgradable_to_l3\":false,\"receipt\":{\"backend\":\"lean_bv_decide\",\"obligation_id\":\"NEG-BROKEN-MASK\",\"status\":\"refuted\"}},\n" +
    "    {\"evidence_level\":\"L2\",\"expected_outcome\":\"refuted\",\"upgradable_to_l3\":false,\"receipt\":{\"backend\":\"llvm_ct_smt\",\"obligation_id\":\"NEG-LEAKY-BRANCH\",\"status\":\"refuted\"}}\n" +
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

  // 1. Audit module with 4 stubbed impl rows:
  //    - R_BvGood discharges (`CHECKED-IMPL`, appears in `audited`)
  //    - R_BvStale stays owed (`OWED-IMPL`, target_sha256 mismatch, NOT in `audited`)
  //    - R_CtL2 verified at L2 (`VERIFIED-IMPL-L2`, capped at L2, NOT in `audited`)
  //    - R_CtBadL3 stays owed (`OWED-IMPL`, non-upgradable lattice violation, NOT in `audited`)
  let mars_stub =
    "mars 1.0\nmodule Sol10ImplAudit version 1.0.0\n\n" +
    "requirement R_BvGood:\n" +
    "  status stubbed\n  scope implementation\n  priority MUST\n" +
    "  subject c : `BitVec 64`\n  WHERE hc : `c = 0#64 ∨ c = 1#64`\n" +
    "  THE `ct_select` SHALL PROVE `ct_select c = c`\n" +
    "  proof lean_bv_decide `BV-GOOD` receipt \"receipts/impl.json\" sha256 \"" + rec_sha + "\"\n" +
    "  witness `BV-GOOD`\n  drop hc `NEG-BROKEN-MASK`\nend\n\n" +
    "requirement R_BvStale:\n" +
    "  status stubbed\n  scope implementation\n  priority MUST\n" +
    "  subject c : `BitVec 64`\n  WHERE hc : `c = 0#64 ∨ c = 1#64`\n" +
    "  THE `ct_select` SHALL PROVE `ct_select c = c`\n" +
    "  proof lean_bv_decide `BV-STALE` receipt \"receipts/impl.json\" sha256 \"" + rec_sha + "\"\n" +
    "  witness `BV-STALE`\n  drop hc `NEG-BROKEN-MASK`\nend\n\n" +
    "requirement R_CtL2:\n" +
    "  status stubbed\n  scope implementation\n  priority MUST\n" +
    "  subject s1 : `BitVec 64`\n  subject s2 : `BitVec 64`\n  WHERE ct : `secret_free s1 s2 = true`\n" +
    "  THE `ct_select` SHALL PROVE `obs s1 = obs s2`\n" +
    "  proof llvm_ct_smt `CT-L2` receipt \"receipts/impl.json\" sha256 \"" + rec_sha + "\"\n" +
    "  witness `CT-L2`\n  drop ct `NEG-LEAKY-BRANCH`\nend\n\n" +
    "requirement R_CtBadL3:\n" +
    "  status stubbed\n  scope implementation\n  priority MUST\n" +
    "  subject s1 : `BitVec 64`\n  subject s2 : `BitVec 64`\n  WHERE ct : `secret_free s1 s2 = true`\n" +
    "  THE `ct_select` SHALL PROVE `obs s1 = obs s2`\n" +
    "  proof llvm_ct_smt `CT-BAD-L3` receipt \"receipts/impl.json\" sha256 \"" + rec_sha + "\"\n" +
    "  witness `CT-BAD-L3`\n  drop ct `NEG-LEAKY-BRANCH`\nend\n"
  let stub_path = tmp + "/stub.mars"
  ignore(write_text_checked(stub_path, mars_stub))
  let (a_rc, a_out) = exec_mars_inproc([
    "mars1", "audit", stub_path, "--fresh", "--format", "json",
  ])
  if a_rc != 0 ||
    !a_out.contains("\"audited\":[\"R_BvGood\"]") ||
    !a_out.contains("CHECKED-IMPL R_BvGood") ||
    !a_out.contains("OWED-IMPL R_BvStale") ||
    !a_out.contains("target_sha256 mismatch") ||
    !a_out.contains("VERIFIED-IMPL-L2 R_CtL2") ||
    !a_out.contains("OWED-IMPL R_CtBadL3") ||
    !a_out.contains("capped at L2") {
    cleanup()
    fail("unexpected SOL-10 impl audit output: rc=" + a_rc.to_string() + " out=" + a_out)
  }

  // 2. Statement with `status proved` + stale target_sha256 MUST fail closed (exit 1)
  let mars_bad_proved =
    "mars 1.0\nmodule Sol10BadProved version 1.0.0\n\n" +
    "statement S_BadProved \"stale target hash must fail\":\n" +
    "  status proved\n" +
    "  lean `∀ (a b : Nat), a + b = b + a`\n" +
    "  proof lean_bv_decide `BV-STALE` receipt \"receipts/impl.json\" sha256 \"" + rec_sha + "\"\n" +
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
    "mars 1.0\nmodule Sol10SmtProved version 1.0.0\n\n" +
    "statement S_SmtProved \"SMT lane cannot claim status proved\":\n" +
    "  status proved\n" +
    "  lean `∀ (a b : Nat), a + b = b + a`\n" +
    "  proof llvm_ct_smt `CT-L2` receipt \"receipts/impl.json\" sha256 \"" + rec_sha + "\"\n" +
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
    "mars 1.0\nmodule Sol10TransitiveLean version 1.0.0\n" +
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
