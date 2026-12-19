///|
/// T08 End-to-End Native CLI & Real-Tool Containment Test Suite
/// (`Q14-12`..`Q14-15`, `Q14-19`..`Q14-22`, `Q14-28`..`Q14-29`).

///|
test "T08 CLI (Q14-12..Q14-15, W2-10): pinned moon build --frozen on silverfire_mt & silverfire_mt_web, unpinned/spoofed/hybrid rejections" {
  let tmp = match host_mkdtemp("mars-t08-frozen-") {
    Some(d) => d
    None => fail("cannot create temp dir")
  }
  let base_lock_path = "../../toolchain.lock"
  let base_lock_toml = @fs.read_file_to_string(base_lock_path) catch {
    _ => {
      host_rm_rf(tmp)
      fail("cannot read base toolchain.lock")
    }
  }
  let moon_exe = host_realpath(find_moon_exe())
  let (h_ok, real_moon_sha) = hash_file_on_disk(moon_exe)
  if !h_ok || real_moon_sha.length() != 64 {
    host_rm_rf(tmp)
    fail("cannot hash moon executable")
  }
  let host_arch = t08_detect_host_arch()
  let pin_key = "moon_binary_sha256_" + host_arch
  let pinned_lock_path = tmp + "/pinned_toolchain.lock"
  let pinned_toml = base_lock_toml.replace(
    old="[moonbit]\n",
    new="[moonbit]\n" + pin_key + " = \"" + real_moon_sha + "\"\n",
  )
  @fs.write_string_to_file(pinned_lock_path, pinned_toml) catch {
    _ => {
      host_rm_rf(tmp)
      fail("write pinned_toolchain.lock failed")
    }
  }
  let bad_pin_lock_path = tmp + "/bad_pin_toolchain.lock"
  let bad_pin_toml = base_lock_toml.replace(
    old="[moonbit]\n",
    new="[moonbit]\n" +
    pin_key +
    " = \"0000000000000000000000000000000000000000000000000000000000000000\"\n",
  )
  @fs.write_string_to_file(bad_pin_lock_path, bad_pin_toml) catch {
    _ => {
      host_rm_rf(tmp)
      fail("write bad_pin_toolchain.lock failed")
    }
  }

  let tree_oid = match rm_resolve_git_tree_oid("../..") {
    Ok(t) => t
    Err(e) => {
      host_rm_rf(tmp)
      fail("cannot resolve git tree OID: " + e)
    }
  }

  // W2-10 Negative control A: unpinned toolchain.lock (missing moon binary pin) -> REJECTED before running moon!
  let (rc_unpin, out_unpin) = exec_mars_inproc([
    "mars1", "frozen-build", "--package", "../silverfire_mt", "--toolchain-lock",
    base_lock_path, "--format", "json",
  ])
  assert_true(rc_unpin != 0)
  assert_true(out_unpin.contains("W2-10"))

  // W2-10 Negative control B: mismatched moon binary SHA-256 -> REJECTED before running moon!
  let (rc_badpin, out_badpin) = exec_mars_inproc([
    "mars1", "frozen-build", "--package", "../silverfire_mt", "--toolchain-lock",
    bad_pin_lock_path, "--format", "json",
  ])
  assert_true(rc_badpin != 0)
  assert_true(out_badpin.contains("SHA-256 mismatch"))

  // W2-10 Negative control C: spoofed explicit --tree OID -> REJECTED!
  let (rc_spoof, out_spoof) = exec_mars_inproc([
    "mars1", "frozen-build", "--package", "../silverfire_mt", "--toolchain-lock",
    pinned_lock_path, "--tree", "ffffffffffffffffffffffffffffffffffffffff", "--format",
    "json",
  ])
  assert_true(rc_spoof != 0)
  assert_true(out_spoof.contains("does not match actual repository git tree OID"))

  let mt_rcpt = tmp + "/silverfire_mt.receipt.json"
  let web_rcpt = tmp + "/silverfire_mt_web.receipt.json"

  // 1. Live `mars1 frozen-build` executing REAL `moon build --frozen` on `libs/silverfire_mt` & `libs/silverfire_mt_web`
  let (rc_mt, out_mt) = exec_mars_inproc([
    "mars1",
    "frozen-build",
    "--package",
    "../silverfire_mt",
    "--toolchain-lock",
    pinned_lock_path,
    "--tree",
    tree_oid,
    "--target-dir",
    tmp + "/build-sfmt",
    "--output",
    mt_rcpt,
    "--format",
    "json",
  ])
  if rc_mt != 0 {
    host_rm_rf(tmp)
    fail("frozen-build failed for silverfire_mt: " + out_mt)
  }
  assert_true(out_mt.contains("\"verdict\":\"passed\""))
  assert_true(out_mt.contains("\"build\""))
  assert_true(out_mt.contains("\"--frozen\""))
  assert_true(out_mt.contains("\"package_dir\":\"libs/silverfire_mt\""))
  assert_true(out_mt.contains("\"moon_binary_sha256\":\"" + real_moon_sha + "\""))

  let (rc_web, out_web) = exec_mars_inproc([
    "mars1",
    "frozen-build",
    "--package",
    "../silverfire_mt_web",
    "--toolchain-lock",
    pinned_lock_path,
    "--tree",
    tree_oid,
    "--target-dir",
    tmp + "/build-sfmt-web",
    "--output",
    web_rcpt,
    "--format",
    "json",
  ])
  if rc_web != 0 {
    host_rm_rf(tmp)
    fail("frozen-build failed for silverfire_mt_web: " + out_web)
  }
  assert_true(out_web.contains("\"verdict\":\"passed\""))
  assert_true(out_web.contains("\"build\""))
  assert_true(out_web.contains("\"--frozen\""))
  assert_true(out_web.contains("\"package_dir\":\"libs/silverfire_mt_web\""))

  // 2. Live `mars1 verify-frozen-builds --freeze-gate` with BOTH distinct pinned receipts -> PASSES (Q14-12..15)
  let (v_ok_rc, v_ok_out) = exec_mars_inproc([
    "mars1",
    "verify-frozen-builds",
    "--toolchain-lock",
    pinned_lock_path,
    "--tree",
    tree_oid,
    "--receipt",
    mt_rcpt,
    "--receipt",
    web_rcpt,
    "--require-package",
    "silverfire_mt",
    "--require-package",
    "silverfire_mt_web",
    "--freeze-gate",
    "--format",
    "json",
  ])
  if v_ok_rc != 0 {
    host_rm_rf(tmp)
    fail("verify-frozen-builds --freeze-gate failed unexpectedly: " + v_ok_out)
  }
  assert_true(v_ok_out.contains("\"ok\":true"))
  assert_true(v_ok_out.contains("\"silverfire_mt_verdict\":\"passed\""))
  assert_true(v_ok_out.contains("\"silverfire_mt_web_verdict\":\"passed\""))

  // 3. Negative control Q14-15: omit silverfire_mt_web receipt -> freeze gate MUST FAIL
  let (v_no_web_rc, v_no_web_out) = exec_mars_inproc([
    "mars1",
    "verify-frozen-builds",
    "--toolchain-lock",
    pinned_lock_path,
    "--tree",
    tree_oid,
    "--receipt",
    mt_rcpt,
    "--freeze-gate",
    "--format",
    "json",
  ])
  assert_true(v_no_web_rc != 0)
  assert_true(v_no_web_out.contains("\"silverfire_mt_web_verdict\":\"failed\""))

  // 4. Negative control Q14-14: omit silverfire_mt receipt -> freeze gate MUST FAIL
  let (v_no_mt_rc, v_no_mt_out) = exec_mars_inproc([
    "mars1",
    "verify-frozen-builds",
    "--toolchain-lock",
    pinned_lock_path,
    "--tree",
    tree_oid,
    "--receipt",
    web_rcpt,
    "--freeze-gate",
    "--format",
    "json",
  ])
  assert_true(v_no_mt_rc != 0)
  assert_true(v_no_mt_out.contains("\"silverfire_mt_verdict\":\"failed\""))

  // 5. W2-10 Negative control: single hybrid receipt claiming hoskinson/silverfire_mt in libs/silverfire_mt_web -> MUST REJECT!
  let tc_dig = match t08_compute_toolchain_digest(pinned_lock_path) {
    Ok(d) => d
    Err(e) => {
      host_rm_rf(tmp)
      fail(e)
    }
  }
  let lock_h = "cccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccc"
  let hybrid_rec = @checker.make_frozen_build_receipt(
    "hoskinson/silverfire_mt",
    "libs/silverfire_mt_web",
    tree_oid,
    tc_dig,
    t08_read_moon_version(moon_exe, "../silverfire_mt"),
    [moon_exe, "build", "--frozen", "--deny-warn"],
    lock_h,
    lock_h,
    0,
    0,
    @checker.Passed,
    moon_binary_sha256=real_moon_sha,
  )
  let hybrid_p = tmp + "/hybrid.receipt.json"
  @fs.write_string_to_file(
    hybrid_p,
    @checker.encode_frozen_build_receipt_json(hybrid_rec),
  ) catch {
    _ => fail("write hybrid receipt failed")
  }
  let (v_hyb_rc, v_hyb_out) = exec_mars_inproc([
    "mars1", "verify-frozen-builds", "--toolchain-lock", pinned_lock_path, "--tree",
    tree_oid, "--receipt", hybrid_p, "--freeze-gate", "--format", "json",
  ])
  assert_true(v_hyb_rc != 0)
  assert_true(v_hyb_out.contains("\"ok\":false"))
  assert_true(v_hyb_out.contains("\"silverfire_mt_verdict\":\"failed\""))
  assert_true(v_hyb_out.contains("\"silverfire_mt_web_verdict\":\"failed\""))

  // 5b. W2-10 r3 Negative control: narrowing --build-path . omits cmd/selune_mcw (silverfire_mt) and wasm_export/js_export (silverfire_mt_web) -> MUST fail freeze gate!
  let mt_partial_rcpt = tmp + "/silverfire_mt_partial.receipt.json"
  let (rc_mt_p, _) = exec_mars_inproc([
    "mars1", "frozen-build", "--package", "../silverfire_mt", "--toolchain-lock",
    pinned_lock_path, "--tree", tree_oid, "--build-path", ".", "--target-dir",
    tmp + "/build-sfmt", "--output", mt_partial_rcpt, "--format", "json",
  ])
  assert_eq(rc_mt_p, 0)
  let (v_part_mt_rc, v_part_mt_out) = exec_mars_inproc([
    "mars1", "verify-frozen-builds", "--toolchain-lock", pinned_lock_path, "--tree",
    tree_oid, "--receipt", mt_partial_rcpt, "--receipt", web_rcpt, "--freeze-gate",
    "--format", "json",
  ])
  assert_true(v_part_mt_rc != 0)
  assert_true(v_part_mt_out.contains("missing-required-build-target"))
  assert_true(v_part_mt_out.contains("cmd/selune_mcw"))

  let web_partial_rcpt = tmp + "/silverfire_mt_web_partial.receipt.json"
  let (rc_web_p, _) = exec_mars_inproc([
    "mars1", "frozen-build", "--package", "../silverfire_mt_web", "--toolchain-lock",
    pinned_lock_path, "--tree", tree_oid, "--build-path", ".", "--target-dir",
    tmp + "/build-sfmt-web", "--output", web_partial_rcpt, "--format", "json",
  ])
  assert_eq(rc_web_p, 0)
  let (v_part_web_rc, v_part_web_out) = exec_mars_inproc([
    "mars1", "verify-frozen-builds", "--toolchain-lock", pinned_lock_path, "--tree",
    tree_oid, "--receipt", mt_rcpt, "--receipt", web_partial_rcpt, "--freeze-gate",
    "--format", "json",
  ])
  assert_true(v_part_web_rc != 0)
  assert_true(v_part_web_out.contains("missing-required-build-target"))
  assert_true(v_part_web_out.contains("wasm_export"))
  assert_true(v_part_web_out.contains("js_export"))

  // Also test silverfire_mt_web building ONLY wasm_export (omitting js_export) -> MUST fail!
  let web_wasm_only_rcpt = tmp + "/silverfire_mt_web_wasm_only.receipt.json"
  let (rc_web_wo, _) = exec_mars_inproc([
    "mars1", "frozen-build", "--package", "../silverfire_mt_web", "--toolchain-lock",
    pinned_lock_path, "--tree", tree_oid, "--target", "wasm-gc", "--target-dir",
    tmp + "/build-sfmt-web", "--output", web_wasm_only_rcpt, "--format", "json",
  ])
  assert_eq(rc_web_wo, 0)
  let (v_wo_rc, v_wo_out) = exec_mars_inproc([
    "mars1", "verify-frozen-builds", "--toolchain-lock", pinned_lock_path, "--tree",
    tree_oid, "--receipt", mt_rcpt, "--receipt", web_wasm_only_rcpt, "--freeze-gate",
    "--format", "json",
  ])
  assert_true(v_wo_rc != 0)
  assert_true(v_wo_out.contains("missing-required-build-target"))
  assert_true(v_wo_out.contains("js_export"))
  // Note: temporary pinned_lock_path positive above is FIXTURE evidence only; the frozen repo toolchain.lock
  // lacks moon_binary_sha256_<arch> and is rejected fail-closed in Negative control A above.

  // 6. Negative control Q14-12: tamper receipt JSON bytes -> MUST FAIL closed
  let raw_mt = @fs.read_file_to_string(mt_rcpt) catch { _ => "" }
  let bad_rcpt = tmp + "/tampered.json"
  @fs.write_string_to_file(
    bad_rcpt,
    raw_mt.replace(old="\"--frozen\"", new="\"--no-frozen\""),
  ) catch {
    _ => fail("write tampered receipt failed")
  }
  let (v_tamp_rc, v_tamp_out) = exec_mars_inproc([
    "mars1",
    "verify-frozen-builds",
    "--toolchain-lock",
    pinned_lock_path,
    "--tree",
    tree_oid,
    "--receipt",
    bad_rcpt,
    "--receipt",
    web_rcpt,
    "--freeze-gate",
    "--format",
    "json",
  ])
  assert_true(v_tamp_rc != 0)
  assert_true(v_tamp_out.contains("\"ok\":false"))

  host_rm_rf(tmp)
}

///|
test "T08 CLI (Q14-19 & Q14-20): mars1 check --strict-trust-catalog accepts pinned import and rejects inline/missing" {
  let tmp = match host_mkdtemp("mars-t08-trustcat-") {
    Some(d) => d
    None => fail("cannot create temp dir")
  }
  let real_cat = host_realpath("../../mars-next/lib/LeanRuntime-v4.35.0.mars")
  let (ok_sha, cat_sha) = hash_file_on_disk(real_cat)
  if !ok_sha || cat_sha.length() != 64 {
    host_rm_rf(tmp)
    fail("cannot hash real LeanRuntime-v4.35.0.mars")
  }

  // 1. Positive (Q14-19) & negative control (Q14-20): external versioned TrustCatalog import by name+digest
  let good_f = tmp + "/good_ledger.mars"
  @fs.write_string_to_file(
    good_f,
    "mars 1.0\nmodule GoodLedger version 1.0.0\nimport LeanRuntimeCatalog from \"" +
    real_cat +
    "\" sha256 \"" +
    cat_sha +
    "\"\nrequirement R1:\n  status open\n  scope model\n  priority MUST\n  THE `f` SHALL PROVE \"Valid obligation.\"\nend\n",
  ) catch {
    _ => fail("write good_ledger.mars failed")
  }
  let (rc_good, out_good) = exec_mars_inproc([
    "mars1", "check", "--fresh", "--strict-trust-catalog", good_f, "--format", "json",
  ])
  if rc_good != 0 {
    host_rm_rf(tmp)
    fail("strict-trust-catalog rejected valid ledger: " + out_good)
  }

  // 2. Negative control Q14-20: inline TrustCatalog block -> rejected with MARS-E092
  let inline_f = tmp + "/inline_ledger.mars"
  @fs.write_string_to_file(
    inline_f,
    "mars 1.0\nmodule InlineLedger version 1.0.0\nimport LeanRuntimeCatalog from \"" +
    real_cat +
    "\" sha256 \"" +
    cat_sha +
    "\"\ntrust InlineCopy:\n  flag extern `Nat.add`\nend\nrequirement R1:\n  status open\n  scope model\n  priority MUST\n  THE `f` SHALL PROVE \"Inline copy.\"\nend\n",
  ) catch {
    _ => fail("write inline_ledger.mars failed")
  }
  let (rc_inline, out_inline) = exec_mars_inproc([
    "mars1", "check", "--strict-trust-catalog", inline_f, "--format", "json",
  ])
  assert_true(rc_inline != 0)
  assert_true(out_inline.contains("MARS-E092"))

  // 3. Negative control Q14-19: ledger omits TrustCatalog import -> rejected with MARS-E091
  let missing_f = tmp + "/missing_import.mars"
  @fs.write_string_to_file(
    missing_f,
    "mars 1.0\nmodule NoCatLedger version 1.0.0\nrequirement R1:\n  status open\n  scope model\n  priority MUST\n  THE `f` SHALL PROVE \"Missing catalog.\"\nend\n",
  ) catch {
    _ => fail("write missing_import.mars failed")
  }
  let (rc_miss, out_miss) = exec_mars_inproc([
    "mars1", "check", "--strict-trust-catalog", missing_f, "--format", "json",
  ])
  assert_true(rc_miss != 0)
  assert_true(out_miss.contains("MARS-E091"))

  host_rm_rf(tmp)
}

///|
test "T08 CLI (Q14-21 & Q14-22, W2-11): check-case-coverage requires exact cases, live current git tree, source digest, and verified ReceiptV2 proof run" {
  let tmp = match host_mkdtemp("mars-t08-casecov-") {
    Some(d) => d
    None => fail("cannot create temp dir")
  }
  // Create a REAL temporary git repo so live git HEAD^{tree} resolution & old-tree reuse are tested end-to-end!
  let repo = tmp + "/repo"
  let _ = host_mkdir_p(repo)
  assert_eq(run_capture(["git", "init", "-q", repo], "", []).0, 0)
  ignore(
    run_capture(
      ["git", "-C", repo, "config", "user.name", "Charles Hoskinson"],
      "",
      [],
    ),
  )
  ignore(
    run_capture(
      [
        "git", "-C", repo, "config", "user.email", "charles.hoskinson@gmail.com",
      ],
      "",
      [],
    ),
  )
  let f = repo + "/cases.mars"
  let f_src = "mars 1.0\nmodule CaseCovLedger version 1.0.0\nrequirement RowThree:\n  status open\n  scope model\n  priority MUST\n  x-case.name \"case_a\"\n  x-case.name \"case_b\"\n  x-case.name \"case_c\"\n  x-case.proof \"thm_a:case_a\"\n  x-case.proof \"thm_b:case_b\"\n  x-case.proof \"thm_c:case_c\"\n  THE `multi` SHALL PROVE \"Three-case obligation.\"\nend\n"
  @fs.write_string_to_file(f, f_src) catch {
    _ => fail("write cases.mars failed")
  }
  let wf = repo + "/wildcard.mars"
  let wf_src = "mars 1.0\nmodule WildLedger version 1.0.0\nrequirement RowAB:\n  status open\n  scope model\n  priority MUST\n  x-case.name \"A\"\n  x-case.name \"B\"\n  x-case.proof \"thm_wild:*\"\n  THE `ab` SHALL PROVE \"Two-case obligation.\"\nend\n"
  @fs.write_string_to_file(wf, wf_src) catch {
    _ => fail("write wildcard.mars failed")
  }
  assert_eq(run_capture(["git", "-C", repo, "add", "."], "", []).0, 0)
  assert_eq(
    run_capture(["git", "-C", repo, "commit", "-q", "-m", "commit 1"], "", []).0,
    0,
  )
  let tree_oid = match rm_resolve_git_tree_oid(repo) {
    Ok(t) => t
    Err(e) => {
      host_rm_rf(tmp)
      fail("cannot resolve temp git tree OID: " + e)
    }
  }
  let f_sha = match sha256_file_hex(f) {
    Ok(h) => h
    Err(e) => {
      host_rm_rf(tmp)
      fail("cannot hash cases.mars: " + e)
    }
  }
  let wf_sha = match sha256_file_hex(wf) {
    Ok(h) => h
    Err(e) => {
      host_rm_rf(tmp)
      fail("cannot hash wildcard.mars: " + e)
    }
  }

  let write_verified_ev = fn(
    path : String,
    row : String,
    target : String,
    cases : Array[String],
    tr : String,
    src_path : String,
    src_sha : String,
  ) {
    let run_json = match
      @checker.make_verified_case_proof_run_receipt_v2(
        row, target, cases, @checker.Proved, tr, src_path, src_sha,
      ) {
      Ok(j) => j
      Err(e) => abort("make_verified_case_proof_run_receipt_v2 failed: " + e)
    }
    let ev = @checker.make_verified_case_evidence(
      row,
      target,
      cases,
      @checker.Proved,
      tr,
      source_digest=src_sha,
      proof_run_receipt_json=run_json,
    )
    @fs.write_string_to_file(
      path,
      @checker.encode_verified_case_evidence_json(ev),
    ) catch {
      _ => abort("write evidence failed")
    }
  }

  // W2-11 Negative control 1: CLI MUST REJECT plain-text --verified-proof name assertions!
  let (rc_plain, out_plain) = exec_mars_inproc([
    "mars1", "check-case-coverage", f, "--verified-proof", "thm_a", "--format",
    "json",
  ])
  assert_true(rc_plain != 0)
  assert_true(out_plain.contains("W2-11"))

  // Write verified ReceiptV2-backed case evidence bound to exact current live git tree + exact source SHA-256
  let ev_a_p = tmp + "/ev_a.json"
  let ev_b_p = tmp + "/ev_b.json"
  let ev_c_p = tmp + "/ev_c.json"
  write_verified_ev(ev_a_p, "RowThree", "thm_a", ["case_a"], tree_oid, "cases.mars", f_sha)
  write_verified_ev(ev_b_p, "RowThree", "thm_b", ["case_b"], tree_oid, "cases.mars", f_sha)
  write_verified_ev(ev_c_p, "RowThree", "thm_c", ["case_c"], tree_oid, "cases.mars", f_sha)

  // Only 2 of 3 verified evidences provided -> 2/3 covered, case_c remains open, rc=1
  let (rc_part, out_part) = exec_mars_inproc([
    "mars1", "check-case-coverage", f, "--evidence", ev_a_p, "--evidence", ev_b_p,
    "--format", "json",
  ])
  assert_true(rc_part != 0)
  assert_true(out_part.contains("\"covered_cases\":2"))
  assert_true(out_part.contains("\"total_cases\":3"))
  assert_true(out_part.contains("\"case_name\":\"case_c\""))

  // Positive control: all 3 verified evidences matching live git tree + source digest + ReceiptV2 proof run -> 3/3 covered, ok=true, rc=0
  let (rc_full, out_full) = exec_mars_inproc([
    "mars1", "check-case-coverage", f, "--evidence", ev_a_p, "--evidence", ev_b_p,
    "--evidence", ev_c_p, "--format", "json",
  ])
  if rc_full != 0 {
    host_rm_rf(tmp)
    fail("expected 3/3 case coverage to pass, got: " + out_full)
  }
  assert_true(out_full.contains("\"ok\":true"))
  assert_true(out_full.contains("\"covered_cases\":3"))

  // Cross-row borrowing negative control: evidence bound to RowOther cannot credit RowThree!
  let ev_other_p = tmp + "/ev_other.json"
  write_verified_ev(ev_other_p, "RowOther", "thm_c", ["case_c"], tree_oid, "cases.mars", f_sha)
  let (rc_borrow, out_borrow) = exec_mars_inproc([
    "mars1", "check-case-coverage", f, "--evidence", ev_a_p, "--evidence", ev_b_p,
    "--evidence", ev_other_p, "--format", "json",
  ])
  assert_true(rc_borrow != 0)
  assert_true(out_borrow.contains("\"covered_cases\":2"))
  assert_true(out_borrow.contains("\"case_name\":\"case_c\""))

  // Negative control (W2-11 r3): raw self-attested JSON record lacking verified ReceiptV2 proof run -> REJECTED!
  let ev_raw_p = tmp + "/ev_raw_unverified.json"
  let raw_unver_ev = @checker.make_verified_case_evidence(
    "RowThree",
    "thm_c",
    ["case_c"],
    @checker.Proved,
    tree_oid,
    source_digest=f_sha,
    proof_run_receipt_json="{}",
  )
  @fs.write_string_to_file(
    ev_raw_p,
    @checker.encode_verified_case_evidence_json(raw_unver_ev),
  ) catch {
    _ => fail("write ev_raw_p failed")
  }
  let (rc_raw, out_raw) = exec_mars_inproc([
    "mars1", "check-case-coverage", f, "--evidence", ev_a_p, "--evidence", ev_b_p,
    "--evidence", ev_raw_p, "--format", "json",
  ])
  assert_true(rc_raw != 0)
  assert_true(out_raw.contains("unverified-proof-run"))

  // Negative control (W2-11 r3): Wildcard blanket proof claim -> rejected with 0 covered cases
  let ev_wild_p = tmp + "/ev_wild.json"
  write_verified_ev(ev_wild_p, "RowAB", "thm_wild", ["*"], tree_oid, "wildcard.mars", wf_sha)
  let (rc_wild, out_wild) = exec_mars_inproc([
    "mars1", "check-case-coverage", wf, "--evidence", ev_wild_p, "--format", "json",
  ])
  assert_true(rc_wild != 0)
  assert_true(out_wild.contains("\"covered_cases\":0"))
  assert_true(out_wild.contains("wildcard"))

  // Negative control (W2-11 r3): Source-digest mismatch (edit 1 byte in cases.mars without re-proving!) -> REJECTED!
  @fs.write_string_to_file(f, f_src + "\n// 1-byte source drift\n") catch {
    _ => fail("write drifted cases.mars failed")
  }
  let (rc_src_drift, out_src_drift) = exec_mars_inproc([
    "mars1", "check-case-coverage", f, "--evidence", ev_a_p, "--evidence", ev_b_p,
    "--evidence", ev_c_p, "--format", "json",
  ])
  assert_true(rc_src_drift != 0)
  assert_true(out_src_drift.contains("\"covered_cases\":0"))
  assert_true(out_src_drift.contains("source-digest-mismatch"))

  // Restore cases.mars bytes, make a NEW commit changing HEAD^{tree} -> reusing old tree's evidence MUST FAIL!
  @fs.write_string_to_file(f, f_src) catch {
    _ => fail("restore cases.mars failed")
  }
  @fs.write_string_to_file(repo + "/unrelated.txt", "new commit\n") catch {
    _ => fail("write unrelated.txt failed")
  }
  assert_eq(run_capture(["git", "-C", repo, "add", "."], "", []).0, 0)
  assert_eq(
    run_capture(["git", "-C", repo, "commit", "-q", "-m", "commit 2"], "", []).0,
    0,
  )
  let new_tree_oid = match rm_resolve_git_tree_oid(repo) {
    Ok(t) => t
    Err(e) => {
      host_rm_rf(tmp)
      fail("cannot resolve new git tree OID: " + e)
    }
  }
  assert_true(new_tree_oid != tree_oid)
  let (rc_old_tree, out_old_tree) = exec_mars_inproc([
    "mars1", "check-case-coverage", f, "--evidence", ev_a_p, "--evidence", ev_b_p,
    "--evidence", ev_c_p, "--format", "json",
  ])
  assert_true(rc_old_tree != 0)
  assert_true(out_old_tree.contains("\"covered_cases\":0"))
  assert_true(out_old_tree.contains("tree-oid-mismatch"))

  host_rm_rf(tmp)
}

///|
test "T08 CLI (Q14-28 & Q14-29): live moon prove Bool-lowering containment fixture reports tool-error under both preludes" {
  // 1. Live containment fixture on default prelude
  let (rc_def, out_def) = exec_mars_inproc([
    "mars1",
    "check-bool-lowering-containment",
    "--prelude",
    "default",
    "--format",
    "json",
  ])
  if rc_def != 0 {
    fail("default prelude Bool-lowering containment fixture failed: " + out_def)
  }
  assert_true(out_def.contains("\"ok\":true"))
  assert_true(out_def.contains("\"runner_verdict\":\"tool-error\""))
  assert_true(out_def.contains("\"reason_code\":\"moon-prove-bool-lowering\""))
  assert_false(out_def.contains("\"runner_verdict\":\"proved\""))
  assert_false(out_def.contains("\"runner_verdict\":\"passed\""))

  // 2. Live containment fixture on machine-int prelude
  let (rc_mach, out_mach) = exec_mars_inproc([
    "mars1",
    "check-bool-lowering-containment",
    "--prelude",
    "machine-int",
    "--format",
    "json",
  ])
  if rc_mach != 0 {
    fail("machine-int prelude Bool-lowering containment fixture failed: " + out_mach)
  }
  assert_true(out_mach.contains("\"ok\":true"))
  assert_true(out_mach.contains("\"runner_verdict\":\"tool-error\""))
  assert_true(out_mach.contains("\"reason_code\":\"moon-prove-bool-lowering\""))

  // 3. Live `mars1 prove --format json` on a ledger declaring `x-moonprove.status "tool-error"`
  //    against a real Bool-lowering MoonBit package -> MUST observe live="tool-error" & reason_code="moon-prove-bool-lowering"
  let tmp = match host_mkdtemp("mars-t08-live-prove-") {
    Some(d) => d
    None => fail("cannot create temp dir")
  }
  let pkg = tmp + "/pkg"
  let _ = host_mkdir_p(pkg)
  @fs.write_string_to_file(
    pkg + "/moon.mod",
    "name = \"probe/bool_lowering\"\nversion = \"0.1.0\"\n",
  ) catch {
    _ => fail("write moon.mod failed")
  }
  @fs.write_string_to_file(
    pkg + "/moon.pkg",
    "options(\n  proof_enabled: true,\n)\n",
  ) catch {
    _ => fail("write moon.pkg failed")
  }
  @fs.write_string_to_file(
    pkg + "/probe.mbt",
    "///|\npub fn eq_bool(a : Bool, b : Bool) -> Bool where {\n  proof_ensure: res => res == (a == b),\n} {\n  a == b\n}\n",
  ) catch {
    _ => fail("write probe.mbt failed")
  }
  let mars_f = tmp + "/bool_containment.mars"
  @fs.write_string_to_file(
    mars_f,
    "mars 1.0\nmodule BoolContainment version 1.0.0\nrequirement BoolDefect:\n  status open\n  scope implementation\n  priority MUST\n  x-moonprove.target \"" +
    pkg +
    "/probe.mbt::eq_bool\"\n  x-moonprove.status \"tool-error\"\n  THE `eq_bool` SHALL PROVE \"Containment fixture.\"\nend\n",
  ) catch {
    _ => fail("write bool_containment.mars failed")
  }
  let (rc_p, out_p) = exec_mars_inproc([
    "mars1", "prove", mars_f, "--format", "json",
  ])
  if rc_p != 0 {
    host_rm_rf(tmp)
    fail("mars1 prove failed on Bool-lowering containment ledger: " + out_p)
  }
  assert_true(out_p.contains("\"live\":\"tool-error\""))
  assert_true(out_p.contains("\"reason_code\":\"moon-prove-bool-lowering\""))
  assert_false(out_p.contains("\"live\":\"proved\""))
  assert_false(out_p.contains("\"live\":\"passed\""))

  // 4. Negative control: ledger claiming `x-moonprove.status "proved"` against Bool-lowering defect MUST FAIL
  let bad_mars_f = tmp + "/bool_claim_proved.mars"
  @fs.write_string_to_file(
    bad_mars_f,
    "mars 1.0\nmodule BoolBadClaim version 1.0.0\nrequirement BoolDefect:\n  status open\n  scope implementation\n  priority MUST\n  x-moonprove.target \"" +
    pkg +
    "/probe.mbt::eq_bool\"\n  x-moonprove.status \"proved\"\n  THE `eq_bool` SHALL PROVE \"Illegal proved claim.\"\nend\n",
  ) catch {
    _ => fail("write bool_claim_proved.mars failed")
  }
  let (rc_bad, out_bad) = exec_mars_inproc([
    "mars1", "prove", bad_mars_f, "--format", "json",
  ])
  assert_true(rc_bad != 0)
  assert_true(out_bad.contains("tool-error"))

  host_rm_rf(tmp)
}

///|
test "W2-12 CLI (Q14-19 & Q14-20): ordinary mars1 check enforces TrustCatalog BY DEFAULT on Silverfire change-root ledgers without extra flags" {
  let tmp = match host_mkdtemp("mars-w212-cli-") {
    Some(d) => d
    None => fail("cannot create temp dir")
  }
  let real_cat = host_realpath("../../mars-next/lib/LeanRuntime-v4.35.0.mars")
  let (ok_sha, cat_sha) = hash_file_on_disk(real_cat)
  if !ok_sha || cat_sha.length() != 64 {
    host_rm_rf(tmp)
    fail("cannot hash real LeanRuntime-v4.35.0.mars")
  }
  let chg_dir = tmp + "/openspec/changes/demo-sf-change"
  @fs.create_dir(tmp + "/openspec") catch { _ => () }
  @fs.create_dir(tmp + "/openspec/changes") catch { _ => () }
  @fs.create_dir(chg_dir) catch { _ => () }

  // 1. Negative control 1: change-root ledger omitting TrustCatalog import -> REJECTED by ordinary `mars1 check` (NO --strict-trust-catalog!)
  let missing_f = chg_dir + "/obligations.mars"
  @fs.write_string_to_file(
    missing_f,
    "mars 1.1\nmodule SilverfireDemoChange version 1.0.0\nrequirement Q14_19:\n  status open\n  scope model\n  priority MUST\n  x-council.id \"Q14-19\"\n  THE `f` SHALL PROVE \"Missing catalog import.\"\nend\n",
  ) catch {
    _ => fail("write missing obligations.mars failed")
  }
  let (rc_miss, out_miss) = exec_mars_inproc([
    "mars1", "check", missing_f, "--format", "json",
  ])
  assert_true(rc_miss != 0)
  assert_true(out_miss.contains("MARS-E091"))

  // 2. Negative control 1b: --legacy-trust-catalog MUST BE REFUSED on Silverfire obligation ledgers!
  let (rc_leg_sf, out_leg_sf) = exec_mars_inproc([
    "mars1", "check", "--legacy-trust-catalog", missing_f, "--format", "json",
  ])
  assert_true(rc_leg_sf != 0)
  assert_true(out_leg_sf.contains("--legacy-trust-catalog"))

  // 3. Negative control 2: inline TrustCatalog copy -> REJECTED by ordinary `mars1 check` (NO --strict-trust-catalog!)
  @fs.write_string_to_file(
    missing_f,
    "mars 1.1\nmodule SilverfireDemoChange version 1.0.0\nimport LeanRuntimeCatalog from \"" +
    real_cat +
    "\" sha256 \"" +
    cat_sha +
    "\"\ntrust InlineCopy:\n  flag extern `Nat.add`\nend\nrequirement Q14_20:\n  status open\n  scope model\n  priority MUST\n  x-council.id \"Q14-20\"\n  THE `f` SHALL PROVE \"Inline copy.\"\nend\n",
  ) catch {
    _ => fail("write inline obligations.mars failed")
  }
  let (rc_inline, out_inline) = exec_mars_inproc([
    "mars1", "check", missing_f, "--format", "json",
  ])
  assert_true(rc_inline != 0)
  assert_true(out_inline.contains("MARS-E092"))

  // 4. Negative control 3: wrong TrustCatalog sha256 digest -> REJECTED by ordinary `mars1 check` (NO --strict-trust-catalog!)
  let wrong_sha = "ffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff"
  @fs.write_string_to_file(
    missing_f,
    "mars 1.1\nmodule SilverfireDemoChange version 1.0.0\nimport LeanRuntimeCatalog from \"" +
    real_cat +
    "\" sha256 \"" +
    wrong_sha +
    "\"\nrequirement Q14_19:\n  status open\n  scope model\n  priority MUST\n  x-council.id \"Q14-19\"\n  THE `f` SHALL PROVE \"Bad digest.\"\nend\n",
  ) catch {
    _ => fail("write bad-digest obligations.mars failed")
  }
  let (rc_bad_sha, out_bad_sha) = exec_mars_inproc([
    "mars1", "check", missing_f, "--format", "json",
  ])
  assert_true(rc_bad_sha != 0)
  assert_true(
    out_bad_sha.contains("MARS-E091") && out_bad_sha.contains("digest mismatch"),
  )

  // 5. Positive control: valid Silverfire change-root ledger with pinned versioned TrustCatalog -> PASSES ordinary `mars1 check`!
  @fs.write_string_to_file(
    missing_f,
    "mars 1.1\nmodule SilverfireDemoChange version 1.0.0\nimport LeanRuntimeCatalog from \"" +
    real_cat +
    "\" sha256 \"" +
    cat_sha +
    "\"\nrequirement Q14_19:\n  status open\n  scope model\n  priority MUST\n  x-council.id \"Q14-19\"\n  THE `f` SHALL PROVE \"Valid pinned import.\"\nend\n",
  ) catch {
    _ => fail("write valid obligations.mars failed")
  }
  let (rc_good, out_good) = exec_mars_inproc([
    "mars1", "check", missing_f, "--format", "json",
  ])
  if rc_good != 0 {
    host_rm_rf(tmp)
    fail("ordinary mars1 check rejected valid Silverfire ledger: " + out_good)
  }

  // 6. Legacy non-Silverfire compatibility control: explicit --legacy-trust-catalog allows legacy v1.0 ledger without TrustCatalog import
  let leg_f = tmp + "/legacy_selune.mars"
  @fs.write_string_to_file(
    leg_f,
    "mars 1.0\nmodule LegacySelune version 1.0.0\nrequirement R1:\n  status open\n  scope model\n  priority MUST\n  THE `f` SHALL PROVE \"Legacy fixture.\"\nend\n",
  ) catch {
    _ => fail("write legacy_selune.mars failed")
  }
  let (rc_leg, out_leg) = exec_mars_inproc([
    "mars1", "check", "--legacy-trust-catalog", leg_f, "--format", "json",
  ])
  if rc_leg != 0 {
    host_rm_rf(tmp)
    fail("--legacy-trust-catalog failed on legacy ledger: " + out_leg)
  }

  host_rm_rf(tmp)
}
