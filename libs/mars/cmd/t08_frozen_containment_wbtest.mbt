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
  let source_lock = @fs.read_file_to_string(base_lock_path) catch {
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
  // Build the missing, valid and wrong pin cases from the same scratch input.
  let base_lock_toml = split_lines_lf(source_lock).filter(line =>
    !line.trim().to_owned().has_prefix(pin_key + " =")
  ).join("\n")
  let pinned_lock_path = tmp + "/pinned_toolchain.lock"
  let pinned_toml = "# T08 external fixture\n" + base_lock_toml.replace(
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

  let real_tree_oid = match rm_resolve_git_tree_oid("../..") {
    Ok(t) => t
    Err(e) => {
      host_rm_rf(tmp)
      fail("cannot resolve git tree OID: " + e)
    }
  }

  // SF90-07 r3 Negative control A2: external pinned --toolchain-lock against unmodified real repo -> MUST EXIT 1!
  let (rc_ext_fb, out_ext_fb) = exec_mars_inproc([
    "mars1", "frozen-build", "--package", "../silverfire_mt", "--toolchain-lock",
    pinned_lock_path, "--format", "json",
  ])
  assert_eq(rc_ext_fb, 1)
  assert_true(out_ext_fb.contains("T08[external-lock-mismatch]"))

  // SF90-07 r3 Negative control A3: external pinned --toolchain-lock + matching receipts against unmodified real repo -> verify-frozen-builds MUST EXIT 1!
  let ext_tc_dig = match t08_compute_toolchain_digest(pinned_lock_path) {
    Ok(d) => d
    Err(e) => {
      host_rm_rf(tmp)
      fail(e)
    }
  }
  let ext_lock_sha = @ev.sha256_utf8_hex(pinned_toml)
  let ext_mt_rec = @checker.make_frozen_build_receipt(
    @checker.CANONICAL_SILVERFIRE_MT_MOD,
    @checker.CANONICAL_SILVERFIRE_MT_DIR,
    real_tree_oid,
    ext_tc_dig,
    t08_read_moon_version(moon_exe, "../silverfire_mt"),
    ["moon", "build", "--frozen", ".", "cmd/selune_mcw", "cmd/sfmt_bench"],
    ext_lock_sha,
    ext_lock_sha,
    0,
    0,
    @checker.Passed,
    moon_binary_sha256=real_moon_sha,
    built_targets=[".", "cmd/selune_mcw", "cmd/sfmt_bench"],
  )
  let ext_web_rec = @checker.make_frozen_build_receipt(
    @checker.CANONICAL_SILVERFIRE_MT_WEB_MOD,
    @checker.CANONICAL_SILVERFIRE_MT_WEB_DIR,
    real_tree_oid,
    ext_tc_dig,
    t08_read_moon_version(moon_exe, "../silverfire_mt_web"),
    ["moon", "build", "--frozen", "--target", "js", ".", "js_export"],
    ext_lock_sha,
    ext_lock_sha,
    0,
    0,
    @checker.Passed,
    moon_binary_sha256=real_moon_sha,
    extra_command_argvs=[
      ["moon", "build", "--frozen", "--target", "wasm-gc", "wasm_export"],
    ],
    built_targets=[".", "js_export", "wasm_export"],
  )
  let ext_mt_p = tmp + "/ext_real_mt.receipt.json"
  let ext_web_p = tmp + "/ext_real_web.receipt.json"
  @fs.write_string_to_file(
    ext_mt_p,
    @checker.encode_frozen_build_receipt_json(ext_mt_rec),
  ) catch {
    _ => fail("write ext_real_mt.receipt.json failed")
  }
  @fs.write_string_to_file(
    ext_web_p,
    @checker.encode_frozen_build_receipt_json(ext_web_rec),
  ) catch {
    _ => fail("write ext_real_web.receipt.json failed")
  }
  // Both with explicit --repo-root ../.. AND default cwd (inside real repo) MUST fail closed!
  let (v_ext_rr_rc, v_ext_rr_out) = exec_mars_inproc([
    "mars1", "verify-frozen-builds", "--repo-root", "../..", "--toolchain-lock",
    pinned_lock_path, "--tree", real_tree_oid, "--receipt", ext_mt_p,
    "--receipt", ext_web_p, "--freeze-gate", "--format", "json",
  ])
  assert_eq(v_ext_rr_rc, 1)
  assert_true(v_ext_rr_out.contains("\"ok\":false"))
  assert_true(v_ext_rr_out.contains("\"silverfire_mt_verdict\":\"failed\""))
  assert_true(v_ext_rr_out.contains("\"silverfire_mt_web_verdict\":\"failed\""))
  assert_true(v_ext_rr_out.contains("T08[external-lock-mismatch]"))

  let (v_ext_cwd_rc, v_ext_cwd_out) = exec_mars_inproc([
    "mars1", "verify-frozen-builds", "--toolchain-lock", pinned_lock_path,
    "--tree", real_tree_oid, "--receipt", ext_mt_p, "--receipt", ext_web_p,
    "--freeze-gate", "--format", "json",
  ])
  assert_eq(v_ext_cwd_rc, 1)
  assert_true(v_ext_cwd_out.contains("\"ok\":false"))
  assert_true(v_ext_cwd_out.contains("\"silverfire_mt_verdict\":\"failed\""))
  assert_true(v_ext_cwd_out.contains("\"silverfire_mt_web_verdict\":\"failed\""))
  assert_true(v_ext_cwd_out.contains("T08[external-lock-mismatch]"))

  // Build isolated scratch Git fixture repo that tracks & commits its OWN pinned toolchain.lock in HEAD!
  let bad_pin_repo = tmp + "/bad_pin_repo"
  let pinned_repo = tmp + "/pinned_repo"
  let fixture_tar = tmp + "/silverfire_mt_fixture.tar"
  let _ = host_mkdir_p(bad_pin_repo)
  let _ = host_mkdir_p(pinned_repo)
  let (arc_rc, _, arc_err) = run_capture(
    [
      "git", "-C", "../..", "archive", "--format=tar", "-o", fixture_tar, "HEAD",
      "vendor/moonbitlang_x", "libs/silverfire_mt", "libs/silverfire_mt_web",
      "libs/crypto_types", "libs/crypto_core", "libs/crypto_proof_kernels",
      "libs/crypto_codec", "libs/crypto_field", "libs/crypto_curve",
      "libs/crypto_custody", "libs/protocol_vocab", "libs/crypto_ecdsa",
    ],
    "",
    [],
  )
  if arc_rc != 0 {
    host_rm_rf(tmp)
    fail("git archive fixture failed: " + arc_err)
  }
  let (tar_rc, _, tar_err) = run_capture(
    ["tar", "-xf", fixture_tar, "-C", pinned_repo],
    "",
    [],
  )
  if tar_rc != 0 {
    host_rm_rf(tmp)
    fail("tar extract fixture failed: " + tar_err)
  }
  let (tar_bad_rc, _, _) = run_capture(
    ["tar", "-xf", fixture_tar, "-C", bad_pin_repo, "libs/silverfire_mt/moon.mod"],
    "",
    [],
  )
  if tar_bad_rc != 0 {
    host_rm_rf(tmp)
    fail("tar extract bad_pin_repo failed")
  }
  ignore(run_capture(["git", "init", "-q"], bad_pin_repo, []))
  ignore(run_capture(["git", "config", "user.name", "Test"], bad_pin_repo, []))
  ignore(
    run_capture(
      ["git", "config", "user.email", "test@example.com"], bad_pin_repo, [],
    ),
  )
  // W2-10 requires a tracked lock with no pin for this host.
  let scratch_lock = bad_pin_repo + "/toolchain.lock"
  @fs.write_string_to_file(scratch_lock, base_lock_toml) catch {
    _ => fail("write missing-pin lock failed")
  }
  assert_eq(run_capture(["git", "add", "-A"], bad_pin_repo, []).0, 0)
  assert_eq(
    run_capture(["git", "commit", "-q", "-m", "missing pin"], bad_pin_repo, []).0,
    0,
  )
  let (rc_unpin, out_unpin) = exec_mars_inproc([
    "mars1", "frozen-build", "--package", bad_pin_repo + "/libs/silverfire_mt", "--toolchain-lock",
    scratch_lock, "--format", "json",
  ])
  assert_true(rc_unpin != 0)
  assert_true(out_unpin.contains("W2-10"))

  // Initialize bad_pin_repo with committed mismatched moon pin
  @fs.write_string_to_file(bad_pin_repo + "/toolchain.lock", bad_pin_toml) catch {
    _ => fail("write bad_pin_repo toolchain.lock failed")
  }
  ignore(run_capture(["git", "add", "-A"], bad_pin_repo, []))
  ignore(run_capture(["git", "commit", "-q", "-m", "bad pin"], bad_pin_repo, []))

  // W2-10 Negative control B: committed mismatched moon binary SHA-256 -> REJECTED before running moon!
  let (rc_badpin, out_badpin) = exec_mars_inproc([
    "mars1", "frozen-build", "--package", bad_pin_repo + "/libs/silverfire_mt",
    "--toolchain-lock", bad_pin_repo + "/toolchain.lock", "--format", "json",
  ])
  assert_true(rc_badpin != 0)
  assert_true(out_badpin.contains("SHA-256 mismatch"))

  // Initialize pinned_repo with committed valid moon pin
  let repo_pinned_lock = pinned_repo + "/toolchain.lock"
  @fs.write_string_to_file(repo_pinned_lock, pinned_toml) catch {
    _ => fail("write pinned_repo toolchain.lock failed")
  }
  ignore(run_capture(["git", "init", "-q"], pinned_repo, []))
  ignore(run_capture(["git", "config", "user.name", "Test"], pinned_repo, []))
  ignore(
    run_capture(
      ["git", "config", "user.email", "test@example.com"], pinned_repo, [],
    ),
  )
  ignore(run_capture(["git", "add", "-A"], pinned_repo, []))
  ignore(run_capture(["git", "commit", "-q", "-m", "pinned fixture"], pinned_repo, []))
  let tree_oid = match rm_resolve_git_tree_oid(pinned_repo) {
    Ok(t) => t
    Err(e) => {
      host_rm_rf(tmp)
      fail("cannot resolve pinned_repo git tree OID: " + e)
    }
  }
  let fx_mt_pkg = pinned_repo + "/libs/silverfire_mt"
  let fx_web_pkg = pinned_repo + "/libs/silverfire_mt_web"

  // W2-10 Negative control C: spoofed explicit --tree OID -> REJECTED!
  let (rc_spoof, out_spoof) = exec_mars_inproc([
    "mars1", "frozen-build", "--package", fx_mt_pkg, "--toolchain-lock",
    repo_pinned_lock, "--tree", "ffffffffffffffffffffffffffffffffffffffff",
    "--format", "json",
  ])
  assert_true(rc_spoof != 0)
  assert_true(out_spoof.contains("does not match actual repository git tree OID"))

  let mt_rcpt = tmp + "/silverfire_mt.receipt.json"
  let web_rcpt = tmp + "/silverfire_mt_web.receipt.json"

  // 1. Live `mars1 frozen-build` executing REAL `moon build --frozen` on pinned scratch repo's `libs/silverfire_mt` & `libs/silverfire_mt_web`
  let (rc_mt, out_mt) = exec_mars_inproc([
    "mars1",
    "frozen-build",
    "--package",
    fx_mt_pkg,
    "--toolchain-lock",
    repo_pinned_lock,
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
    fx_web_pkg,
    "--toolchain-lock",
    repo_pinned_lock,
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

  // 2. Live `mars1 verify-frozen-builds --repo-root <pinned_repo> --freeze-gate` with BOTH distinct pinned receipts -> PASSES (Q14-12..15)
  let (v_ok_rc, v_ok_out) = exec_mars_inproc([
    "mars1",
    "verify-frozen-builds",
    "--repo-root",
    pinned_repo,
    "--toolchain-lock",
    repo_pinned_lock,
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
    "--repo-root",
    pinned_repo,
    "--toolchain-lock",
    repo_pinned_lock,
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
    "--repo-root",
    pinned_repo,
    "--toolchain-lock",
    repo_pinned_lock,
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
  let tc_dig = match t08_compute_toolchain_digest(repo_pinned_lock) {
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
    t08_read_moon_version(moon_exe, fx_mt_pkg),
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
    "mars1", "verify-frozen-builds", "--repo-root", pinned_repo,
    "--toolchain-lock", repo_pinned_lock, "--tree", tree_oid, "--receipt",
    hybrid_p, "--freeze-gate", "--format", "json",
  ])
  assert_true(v_hyb_rc != 0)
  assert_true(v_hyb_out.contains("\"ok\":false"))
  assert_true(v_hyb_out.contains("\"silverfire_mt_verdict\":\"failed\""))
  assert_true(v_hyb_out.contains("\"silverfire_mt_web_verdict\":\"failed\""))

  // 5b. W2-10 r3 Negative control: narrowing --build-path . omits cmd/selune_mcw (silverfire_mt) and wasm_export/js_export (silverfire_mt_web) -> MUST fail freeze gate!
  let mt_partial_rcpt = tmp + "/silverfire_mt_partial.receipt.json"
  let (rc_mt_p, _) = exec_mars_inproc([
    "mars1", "frozen-build", "--package", fx_mt_pkg, "--toolchain-lock",
    repo_pinned_lock, "--tree", tree_oid, "--build-path", ".", "--target-dir",
    tmp + "/build-sfmt", "--output", mt_partial_rcpt, "--format", "json",
  ])
  assert_eq(rc_mt_p, 0)
  let (v_part_mt_rc, v_part_mt_out) = exec_mars_inproc([
    "mars1", "verify-frozen-builds", "--repo-root", pinned_repo,
    "--toolchain-lock", repo_pinned_lock, "--tree", tree_oid, "--receipt",
    mt_partial_rcpt, "--receipt", web_rcpt, "--freeze-gate", "--format", "json",
  ])
  assert_true(v_part_mt_rc != 0)
  assert_true(v_part_mt_out.contains("missing-required-build-target"))
  assert_true(v_part_mt_out.contains("cmd/selune_mcw"))

  let web_partial_rcpt = tmp + "/silverfire_mt_web_partial.receipt.json"
  let (rc_web_p, _) = exec_mars_inproc([
    "mars1", "frozen-build", "--package", fx_web_pkg, "--toolchain-lock",
    repo_pinned_lock, "--tree", tree_oid, "--build-path", ".", "--target-dir",
    tmp + "/build-sfmt-web", "--output", web_partial_rcpt, "--format", "json",
  ])
  assert_eq(rc_web_p, 0)
  let (v_part_web_rc, v_part_web_out) = exec_mars_inproc([
    "mars1", "verify-frozen-builds", "--repo-root", pinned_repo,
    "--toolchain-lock", repo_pinned_lock, "--tree", tree_oid, "--receipt",
    mt_rcpt, "--receipt", web_partial_rcpt, "--freeze-gate", "--format", "json",
  ])
  assert_true(v_part_web_rc != 0)
  assert_true(v_part_web_out.contains("missing-required-build-target"))
  assert_true(v_part_web_out.contains("wasm_export"))
  assert_true(v_part_web_out.contains("js_export"))

  // Also test silverfire_mt_web building ONLY wasm_export (omitting js_export) -> MUST fail!
  let web_wasm_only_rcpt = tmp + "/silverfire_mt_web_wasm_only.receipt.json"
  let (rc_web_wo, _) = exec_mars_inproc([
    "mars1", "frozen-build", "--package", fx_web_pkg, "--toolchain-lock",
    repo_pinned_lock, "--tree", tree_oid, "--target", "wasm-gc", "--target-dir",
    tmp + "/build-sfmt-web", "--output", web_wasm_only_rcpt, "--format", "json",
  ])
  assert_eq(rc_web_wo, 0)
  let (v_wo_rc, v_wo_out) = exec_mars_inproc([
    "mars1", "verify-frozen-builds", "--repo-root", pinned_repo,
    "--toolchain-lock", repo_pinned_lock, "--tree", tree_oid, "--receipt",
    mt_rcpt, "--receipt", web_wasm_only_rcpt, "--freeze-gate", "--format",
    "json",
  ])
  assert_true(v_wo_rc != 0)
  assert_true(v_wo_out.contains("missing-required-build-target"))
  assert_true(v_wo_out.contains("js_export"))
  // Note: pinned_repo positive above is FIXTURE evidence on an isolated scratch Git repo tracking its own pinned toolchain.lock in HEAD;
  // A uses a committed missing-pin fixture. A2 and A3 check external bytes against the real tree.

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
    "--repo-root",
    pinned_repo,
    "--toolchain-lock",
    repo_pinned_lock,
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
fn wb_t08_cmd_find_elan() -> String {
  let w = host_which("elan")
  if w != "" {
    return w
  }
  match @env.get_env_vars().get("HOME") {
    Some(home) => {
      let cand = home + "/.elan/bin/elan"
      if (@fs.is_file(cand) catch { _ => false }) {
        return cand
      }
    }
    None => ()
  }
  ""
}

///|
fn wb_t08_cmd_utc_now() -> String {
  let (rc, out_b, _) = run_capture(["date", "-u", "+%Y-%m-%dT%H:%M:%SZ"], "", [])
  if rc == 0 {
    let s = trim_str(@utf8.decode_lossy(out_b))
    if s.length() >= 20 {
      return s
    }
  }
  "2026-12-19T19:30:00Z"
}

///|
fn wb_t08_cmd_seal_evidence(
  row_id : String,
  proof_target : String,
  named_cases : Array[String],
  verdict : @checker.EvidenceVerdict,
  tree_sha : String,
  source_digest : String,
  proof_run_receipt_json : String,
) -> @checker.VerifiedCaseProofEvidence {
  let run_sha = match @ev.parse_receipt_v2_json(proof_run_receipt_json) {
    Ok(r) => r.receipt_sha256()
    Err(_) => ""
  }
  let env_sha = pr_sha256_utf8_hex(proof_run_receipt_json)
  let base : @checker.VerifiedCaseProofEvidence = {
    schema: @checker.Q04_EVIDENCE_SCHEMA_V2,
    row_id,
    proof_target,
    named_cases,
    verdict,
    tree_sha,
    source_digest,
    proof_run_receipt_sha256: run_sha,
    proof_run_envelope_sha256: env_sha,
    proof_run_receipt_json,
    evidence_sha256: "",
  }
  { ..base, evidence_sha256: @checker.compute_verified_case_evidence_sha256(base) }
}

///|
fn wb_t08_cmd_write_case_ev(
  path : String,
  row : String,
  target : String,
  cases : Array[String],
  tree_sha : String,
  ledger_rel : String,
  ledger_sha : String,
  proof_src_rel : String,
  proof_src_sha : String,
  toolchain_digest : String,
  issuer_id : String,
  started_at : String,
  finished_at : String,
  command : Array[String],
  per_goal_axioms? : Array[@ev.GoalAxioms] = [],
  trusted_receipt_out? : String = "",
) -> String {
  let reads : Array[@ev.ReadEntry] = [{ path: ledger_rel, sha256: ledger_sha }]
  if proof_src_rel != "" {
    reads.push({ path: proof_src_rel, sha256: proof_src_sha })
  }
  let exts : Array[@ev.ExtensionSlot] = [
    { key: "x-case-proof-target", value: @ev.ExtString(target) },
    { key: "x-case-source-digest", value: @ev.ExtString(ledger_sha) },
    { key: "x-case-verified-cases", value: @ev.ExtStringArray(cases) },
  ]
  if proof_src_rel != "" {
    exts.push({ key: "x-case-proof-source", value: @ev.ExtString(proof_src_rel) })
    exts.push({
      key: "x-case-proof-source-digest",
      value: @ev.ExtString(proof_src_sha),
    })
  }
  let run_json = match
    @ev.ReceiptV2::create(
      kind=@ev.ReceiptKind::Evidence,
      result=@ev.EvidenceStatus::Proved,
      evidence_level=@ev.EvidenceLevel::L3,
      tree=tree_sha,
      dirty_count=0,
      row~,
      method_name="lean4-case-proof-audit",
      backend="lean4",
      checker_digest=pr_sha256_utf8_hex("silverfire-mars-case-coverage-v2"),
      toolchain_digest~,
      limits={ timeout_s: 300, memory_mb: None, cpu_cores: None },
      reads~,
      attachments=[],
      per_goal_axioms~,
      named_assumptions=[],
      issuer={ id: issuer_id, role: @ev.IssuerRole::BackendLane },
      provenance={
        started_at,
        finished_at,
        exit_code: 0,
        tool: "lean",
        command,
        host: "tyr",
      },
      extensions=exts,
    ) {
    Ok(r) => r.to_canonical_json()
    Err(_) => abort("wb ReceiptV2::create failed")
  }
  if trusted_receipt_out != "" {
    @fs.write_string_to_file(trusted_receipt_out, run_json) catch {
      _ => abort("write trusted receipt failed")
    }
  }
  let ev = wb_t08_cmd_seal_evidence(
    row, target, cases, @checker.Proved, tree_sha, ledger_sha, run_json,
  )
  @fs.write_string_to_file(path, @checker.encode_verified_case_evidence_json(ev)) catch {
    _ => abort("write evidence failed")
  }
  pr_sha256_utf8_hex(run_json)
}

///|
test "T08 CLI (Q14-21 & Q14-22, W2-11): check-case-coverage enforces independent live Lean 4.36.0 audit, out-of-band envelope digest, exact qualified MarsCase binding, and rejects C2 forgery" {
  let elan_bin = wb_t08_cmd_find_elan()
  if elan_bin == "" {
    fail("W2-11 positive control requires real elan binary on host")
  }
  let real_lock_src = host_realpath("../../toolchain.lock")
  let real_lock_bytes = @fs.read_file_to_bytes(real_lock_src) catch {
    _ => fail("cannot read repo toolchain.lock at " + real_lock_src)
  }
  let tmp = match host_mkdtemp("mars-t08-casecov-") {
    Some(d) => d
    None => fail("cannot create temp dir")
  }
  // Create a REAL temporary git repo with real toolchain.lock and real Lean 4.36.0 proof files!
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
  let repo_lock = repo + "/toolchain.lock"
  @fs.write_bytes_to_file(repo_lock, real_lock_bytes) catch {
    _ => {
      host_rm_rf(tmp)
      fail("write repo toolchain.lock failed")
    }
  }
  let real_tc_digest = match t08_compute_toolchain_digest(repo_lock) {
    Ok(tc) => tc
    Err(e) => {
      host_rm_rf(tmp)
      fail("cannot hash repo toolchain.lock: " + e)
    }
  }
  let proof_lean = repo + "/CaseProofs.lean"
  let proof_lean_src =
    #|-- W2-11 real Lean 4.36.0 per-case proofs with kernel-verified MarsCase bindings
    #|def MarsCase (_row _case : String) (P : Prop) : Prop := P
    #|
    #|namespace CaseProofs
    #|theorem thm_a : MarsCase "RowThree" "case_a" ((1 : Nat) + 1 = 2) := rfl
    #|theorem thm_b : MarsCase "RowThree" "case_b" ((2 : Nat) + 2 = 4) := rfl
    #|theorem thm_c : MarsCase "RowThree" "case_c" ((3 : Nat) + 3 = 6) := rfl
    #|theorem proofA : MarsCase "R1" "C1" ((1 : Nat) + 1 = 2) := rfl
    #|theorem cheat_imp : MarsCase "R1" "C2" False → False := id
    #|theorem cheat_or : MarsCase "R1" "C1" ((1 : Nat) + 1 = 2) ∨ MarsCase "R1" "C2" (1 = 2) := Or.inl rfl
    #|axiom ax_fake : MarsCase "R1" "C1" True
    #|end CaseProofs
    #|
  @fs.write_string_to_file(proof_lean, proof_lean_src) catch {
    _ => {
      host_rm_rf(tmp)
      fail("write CaseProofs.lean failed")
    }
  }
  let sorry_lean = repo + "/SorryProofs.lean"
  let sorry_lean_src =
    #|def MarsCase (_row _case : String) (P : Prop) : Prop := P
    #|namespace SorryProofs
    #|theorem thm_sorry : MarsCase "R1" "C1" ((1 : Nat) = 2) := sorry
    #|end SorryProofs
    #|
  @fs.write_string_to_file(sorry_lean, sorry_lean_src) catch {
    _ => {
      host_rm_rf(tmp)
      fail("write SorryProofs.lean failed")
    }
  }
  let fakedef_lean = repo + "/FakeDefProofs.lean"
  let fakedef_lean_src =
    #|def MarsCase (_row _case : String) (_P : Prop) : Prop := True
    #|namespace FakeDefProofs
    #|theorem thm_fake : MarsCase "R1" "C1" ((1 : Nat) = 2) := trivial
    #|end FakeDefProofs
    #|
  @fs.write_string_to_file(fakedef_lean, fakedef_lean_src) catch {
    _ => {
      host_rm_rf(tmp)
      fail("write FakeDefProofs.lean failed")
    }
  }
  let f = repo + "/cases.mars"
  let f_src = "mars 1.0\nmodule CaseCovLedger version 1.0.0\nrequirement RowThree:\n  status open\n  scope model\n  priority MUST\n  x-case.name \"case_a\"\n  x-case.name \"case_b\"\n  x-case.name \"case_c\"\n  x-case.proof \"CaseProofs.thm_a:case_a\"\n  x-case.proof \"CaseProofs.thm_b:case_b\"\n  x-case.proof \"CaseProofs.thm_c:case_c\"\n  THE `multi` SHALL PROVE \"Three-case obligation.\"\nend\n"
  @fs.write_string_to_file(f, f_src) catch {
    _ => {
      host_rm_rf(tmp)
      fail("write cases.mars failed")
    }
  }
  let f_c2 = repo + "/c2_forgery.mars"
  let f_c2_src = "mars 1.0\nmodule C2ForgeryLedger version 1.0.0\nrequirement R1:\n  status open\n  scope model\n  priority MUST\n  x-case.name \"C1\"\n  x-case.name \"C2\"\n  x-case.proof \"CaseProofs.proofA:C1,C2\"\n  THE `r1` SHALL PROVE \"Two-case obligation where proofA only proves C1.\"\nend\n"
  @fs.write_string_to_file(f_c2, f_c2_src) catch {
    _ => {
      host_rm_rf(tmp)
      fail("write c2_forgery.mars failed")
    }
  }
  let f_neg = repo + "/neg_controls.mars"
  let f_neg_src = "mars 1.0\nmodule NegControlsLedger version 1.0.0\nrequirement R1:\n  status open\n  scope model\n  priority MUST\n  x-case.name \"C1\"\n  x-case.proof \"proofA:C1\"\n  x-case.proof \"WrongMod.proofA:C1\"\n  x-case.proof \"CaseProofs.ax_fake:C1\"\n  x-case.proof \"SorryProofs.thm_sorry:C1\"\n  x-case.proof \"FakeDefProofs.thm_fake:C1\"\n  x-case.proof \"CaseProofs.cheat_imp:C1\"\n  x-case.proof \"CaseProofs.cheat_or:C1\"\n  THE `r1` SHALL PROVE \"Single-case negative controls.\"\nend\n"
  @fs.write_string_to_file(f_neg, f_neg_src) catch {
    _ => {
      host_rm_rf(tmp)
      fail("write neg_controls.mars failed")
    }
  }
  let wf = repo + "/wildcard.mars"
  let wf_src = "mars 1.0\nmodule WildLedger version 1.0.0\nrequirement RowAB:\n  status open\n  scope model\n  priority MUST\n  x-case.name \"A\"\n  x-case.name \"B\"\n  x-case.proof \"CaseProofs.thm_a:*\"\n  THE `ab` SHALL PROVE \"Two-case obligation.\"\nend\n"
  @fs.write_string_to_file(wf, wf_src) catch {
    _ => {
      host_rm_rf(tmp)
      fail("write wildcard.mars failed")
    }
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
  let f_c2_sha = match sha256_file_hex(f_c2) {
    Ok(h) => h
    Err(e) => {
      host_rm_rf(tmp)
      fail("cannot hash c2_forgery.mars: " + e)
    }
  }
  let f_neg_sha = match sha256_file_hex(f_neg) {
    Ok(h) => h
    Err(e) => {
      host_rm_rf(tmp)
      fail("cannot hash neg_controls.mars: " + e)
    }
  }
  let wf_sha = match sha256_file_hex(wf) {
    Ok(h) => h
    Err(e) => {
      host_rm_rf(tmp)
      fail("cannot hash wildcard.mars: " + e)
    }
  }
  let proof_lean_sha = match sha256_file_hex(proof_lean) {
    Ok(h) => h
    Err(e) => {
      host_rm_rf(tmp)
      fail("cannot hash CaseProofs.lean: " + e)
    }
  }
  let sorry_lean_sha = match sha256_file_hex(sorry_lean) {
    Ok(h) => h
    Err(e) => {
      host_rm_rf(tmp)
      fail("cannot hash SorryProofs.lean: " + e)
    }
  }
  let fakedef_lean_sha = match sha256_file_hex(fakedef_lean) {
    Ok(h) => h
    Err(e) => {
      host_rm_rf(tmp)
      fail("cannot hash FakeDefProofs.lean: " + e)
    }
  }

  let started_at = wb_t08_cmd_utc_now()
  let prover_argv = [elan_bin, "run", "leanprover/lean4:v4.36.0", "lean", proof_lean]
  let finished_at = wb_t08_cmd_utc_now()
  let trusted_issuer = "selune-lean4-prover"

  // W2-11 Negative control 1: CLI MUST REJECT plain-text --verified-proof name assertions!
  let (rc_plain, out_plain) = exec_mars_inproc([
    "mars1", "check-case-coverage", f, "--verified-proof", "CaseProofs.thm_a",
    "--format", "json",
  ])
  assert_true(rc_plain != 0)
  assert_true(out_plain.contains("W2-11"))

  // W2-11 fu REAL NEGATIVE CONTROL: old constructed self-sealed positive (synthetic literal
  // toolchain digest, epoch 1970-01-01T00:00:00Z timestamps, backend-lane:lean4, ledger-only reads[])
  // MUST be REJECTED fail-closed EVEN WHEN ALL SEALS AND OUT-OF-BAND ENVELOPES AGREE!
  let legacy_tc = "tc:sha256:" +
    pr_sha256_utf8_hex("silverfire-mars-case-audit-toolchain-v1")
  let legacy_a = tmp + "/legacy_a.json"
  let legacy_b = tmp + "/legacy_b.json"
  let legacy_c = tmp + "/legacy_c.json"
  let env_leg_a = wb_t08_cmd_write_case_ev(
    legacy_a, "RowThree", "CaseProofs.thm_a", ["case_a"], tree_oid, "cases.mars",
    f_sha, "", "", legacy_tc, "backend-lane:lean4", "1970-01-01T00:00:00Z",
    "1970-01-01T00:00:00Z", ["lean4", "CaseProofs.thm_a"],
  )
  let env_leg_b = wb_t08_cmd_write_case_ev(
    legacy_b, "RowThree", "CaseProofs.thm_b", ["case_b"], tree_oid, "cases.mars",
    f_sha, "", "", legacy_tc, "backend-lane:lean4", "1970-01-01T00:00:00Z",
    "1970-01-01T00:00:00Z", ["lean4", "CaseProofs.thm_b"],
  )
  let env_leg_c = wb_t08_cmd_write_case_ev(
    legacy_c, "RowThree", "CaseProofs.thm_c", ["case_c"], tree_oid, "cases.mars",
    f_sha, "", "", legacy_tc, "backend-lane:lean4", "1970-01-01T00:00:00Z",
    "1970-01-01T00:00:00Z", ["lean4", "CaseProofs.thm_c"],
  )
  let (rc_leg1, out_leg1) = exec_mars_inproc([
    "mars1", "check-case-coverage", f, "--issuer", trusted_issuer,
    "--proof-source", proof_lean, "--expected-envelope", env_leg_a,
    "--expected-envelope", env_leg_b, "--expected-envelope", env_leg_c,
    "--evidence", legacy_a, "--evidence", legacy_b, "--evidence", legacy_c,
    "--format", "json",
  ])
  assert_true(rc_leg1 != 0)
  assert_true(out_leg1.contains("\"covered_cases\":0"))
  assert_true(out_leg1.contains("unauthorized-issuer"))

  // Even if caller supplies `--issuer backend-lane:lean4`, the old constructed positive MUST STILL FAIL
  // on toolchain-digest-mismatch!
  let (rc_leg2, out_leg2) = exec_mars_inproc([
    "mars1", "check-case-coverage", f, "--issuer", "backend-lane:lean4",
    "--proof-source", proof_lean, "--expected-envelope", env_leg_a,
    "--expected-envelope", env_leg_b, "--expected-envelope", env_leg_c,
    "--evidence", legacy_a, "--evidence", legacy_b, "--evidence", legacy_c,
    "--format", "json",
  ])
  assert_true(rc_leg2 != 0)
  assert_true(out_leg2.contains("\"covered_cases\":0"))
  assert_true(out_leg2.contains("toolchain-digest-mismatch"))

  // Negative control: synthetic epoch 1970-01-01T00:00:00Z timestamp rejected!
  let epoch_c_p = tmp + "/epoch_c.json"
  let env_epoch_c = wb_t08_cmd_write_case_ev(
    epoch_c_p, "RowThree", "CaseProofs.thm_c", ["case_c"], tree_oid,
    "cases.mars", f_sha, "CaseProofs.lean", proof_lean_sha, real_tc_digest,
    trusted_issuer, "1970-01-01T00:00:00Z", "1970-01-01T00:00:00Z", prover_argv,
  )
  let (rc_epoch, out_epoch) = exec_mars_inproc([
    "mars1", "check-case-coverage", f, "--issuer", trusted_issuer,
    "--proof-source", proof_lean, "--expected-envelope", env_epoch_c,
    "--evidence", epoch_c_p, "--format", "json",
  ])
  assert_true(rc_epoch != 0)
  assert_true(out_epoch.contains("\"covered_cases\":0"))
  assert_true(out_epoch.contains("synthetic-provenance"))

  // Negative control: exact old v2 JSON lacking proof_run_envelope_sha256 rejected on decode!
  let old_no_env_p = tmp + "/old_no_env.json"
  let old_no_env_raw = (@fs.read_file_to_string(legacy_a) catch { _ => "" }).replace(
    old="\"proof_run_envelope_sha256\":",
    new="\"legacy_ignored_field\":",
  )
  @fs.write_string_to_file(old_no_env_p, old_no_env_raw) catch {
    _ => {
      host_rm_rf(tmp)
      fail("write old_no_env.json failed")
    }
  }
  let (rc_noenv, out_noenv) = exec_mars_inproc([
    "mars1", "check-case-coverage", f, "--issuer", trusted_issuer,
    "--proof-source", proof_lean, "--expected-envelope", env_leg_a,
    "--evidence", old_no_env_p, "--format", "json",
  ])
  assert_true(rc_noenv != 0)
  assert_true(out_noenv.contains("envelope-digest-missing"))

  // Write REAL prover-backed ReceiptV2 case evidences + separate trusted receipts on disk!
  let ev_a_p = tmp + "/ev_a.json"
  let ev_b_p = tmp + "/ev_b.json"
  let ev_c_p = tmp + "/ev_c.json"
  let tr_a_p = tmp + "/tr_a.json"
  let tr_b_p = tmp + "/tr_b.json"
  let tr_c_p = tmp + "/tr_c.json"
  let env_a = wb_t08_cmd_write_case_ev(
    ev_a_p, "RowThree", "CaseProofs.thm_a", ["case_a"], tree_oid, "cases.mars",
    f_sha, "CaseProofs.lean", proof_lean_sha, real_tc_digest, trusted_issuer,
    started_at, finished_at, prover_argv, trusted_receipt_out=tr_a_p,
  )
  let env_b = wb_t08_cmd_write_case_ev(
    ev_b_p, "RowThree", "CaseProofs.thm_b", ["case_b"], tree_oid, "cases.mars",
    f_sha, "CaseProofs.lean", proof_lean_sha, real_tc_digest, trusted_issuer,
    started_at, finished_at, prover_argv, trusted_receipt_out=tr_b_p,
  )
  let env_c = wb_t08_cmd_write_case_ev(
    ev_c_p, "RowThree", "CaseProofs.thm_c", ["case_c"], tree_oid, "cases.mars",
    f_sha, "CaseProofs.lean", proof_lean_sha, real_tc_digest, trusted_issuer,
    started_at, finished_at, prover_argv, trusted_receipt_out=tr_c_p,
  )

  // W2-11 fu2 Negative control: omitting BOTH --expected-envelope and --trusted-receipt -> REJECTED!
  let (rc_miss_env, out_miss_env) = exec_mars_inproc([
    "mars1", "check-case-coverage", f, "--issuer", trusted_issuer,
    "--proof-source", proof_lean, "--evidence", ev_a_p, "--evidence", ev_b_p,
    "--evidence", ev_c_p, "--format", "json",
  ])
  assert_true(rc_miss_env != 0)
  assert_true(out_miss_env.contains("\"covered_cases\":0"))
  assert_true(out_miss_env.contains("W2-11[missing-expected-envelope]"))

  // W2-11 fu2 Negative control: wrong out-of-band --expected-envelope -> REJECTED with envelope-digest-mismatch!
  let wrong_env = pr_sha256_utf8_hex("wrong-out-of-band-envelope-digest")
  let (rc_bad_env, out_bad_env) = exec_mars_inproc([
    "mars1", "check-case-coverage", f, "--issuer", trusted_issuer,
    "--proof-source", proof_lean, "--expected-envelope", wrong_env,
    "--evidence", ev_a_p, "--format", "json",
  ])
  assert_true(rc_bad_env != 0)
  assert_true(out_bad_env.contains("\"covered_cases\":0"))
  assert_true(out_bad_env.contains("W2-11[envelope-digest-mismatch]"))

  // Negative control: omitting `--issuer` (empty independent IssuerRegistry) rejects real evidence fail-closed!
  let (rc_noiss, out_noiss) = exec_mars_inproc([
    "mars1", "check-case-coverage", f, "--proof-source", proof_lean,
    "--expected-envelope", env_a, "--expected-envelope", env_b,
    "--expected-envelope", env_c, "--evidence", ev_a_p, "--evidence", ev_b_p,
    "--evidence", ev_c_p, "--format", "json",
  ])
  assert_true(rc_noiss != 0)
  assert_true(out_noiss.contains("\"covered_cases\":0"))
  assert_true(out_noiss.contains("unauthorized-issuer"))

  // Negative control: omitting `--proof-source` (missing CaseProofs.lean from ReadStore) rejects fail-closed!
  let (rc_nops, out_nops) = exec_mars_inproc([
    "mars1", "check-case-coverage", f, "--issuer", trusted_issuer,
    "--expected-envelope", env_a, "--expected-envelope", env_b,
    "--expected-envelope", env_c, "--evidence", ev_a_p, "--evidence", ev_b_p,
    "--evidence", ev_c_p, "--format", "json",
  ])
  assert_true(rc_nops != 0)
  assert_true(out_nops.contains("\"covered_cases\":0"))
  assert_true(out_nops.contains("read-store-mismatch"))

  // Negative control: undeclared axiom `sorryAx` rejected by independent TrustCatalog inside GateVerifier!
  let ev_sorry_p = tmp + "/ev_sorry.json"
  let env_sorry = wb_t08_cmd_write_case_ev(
    ev_sorry_p, "RowThree", "CaseProofs.thm_c", ["case_c"], tree_oid,
    "cases.mars", f_sha, "CaseProofs.lean", proof_lean_sha, real_tc_digest,
    trusted_issuer, started_at, finished_at, prover_argv,
    per_goal_axioms=[{ goal: "CaseProofs.thm_c", axioms: ["sorryAx"] }],
  )
  let (rc_sorry, out_sorry) = exec_mars_inproc([
    "mars1", "check-case-coverage", f, "--issuer", trusted_issuer,
    "--proof-source", proof_lean, "--expected-envelope", env_a,
    "--expected-envelope", env_b, "--expected-envelope", env_sorry,
    "--evidence", ev_a_p, "--evidence", ev_b_p, "--evidence", ev_sorry_p,
    "--format", "json",
  ])
  assert_true(rc_sorry != 0)
  if !out_sorry.contains("\"covered_cases\":2") {
    host_rm_rf(tmp)
    fail("out_sorry=" + out_sorry)
  }
  assert_true(out_sorry.contains("trust-catalog-rejected"))

  // Only 2 of 3 verified evidences provided -> 2/3 covered, case_c remains open, rc=1
  let (rc_part, out_part) = exec_mars_inproc([
    "mars1", "check-case-coverage", f, "--issuer", trusted_issuer,
    "--proof-source", proof_lean, "--expected-envelope", env_a,
    "--expected-envelope", env_b, "--evidence", ev_a_p, "--evidence", ev_b_p,
    "--format", "json",
  ])
  assert_true(rc_part != 0)
  assert_true(out_part.contains("\"covered_cases\":2"))
  assert_true(out_part.contains("\"total_cases\":3"))
  assert_true(out_part.contains("\"case_name\":\"case_c\""))

  // REAL POSITIVE CONTROL 1 (--expected-envelope): mars1 check-case-coverage executes live Lean 4.36.0
  // on CaseProofs.lean, verifies ConstantInfo.thmInfo + 0 axioms + exact MarsCase kernel Expr bindings
  // for all 3 theorems -> 3/3 ok=true, rc=0!
  let (rc_full, out_full) = exec_mars_inproc([
    "mars1", "check-case-coverage", f, "--issuer", trusted_issuer,
    "--proof-source", proof_lean, "--expected-envelope", env_a,
    "--expected-envelope", env_b, "--expected-envelope", env_c,
    "--evidence", ev_a_p, "--evidence", ev_b_p, "--evidence", ev_c_p,
    "--format", "json",
  ])
  if rc_full != 0 {
    host_rm_rf(tmp)
    fail(
      "expected 3/3 real Lean 4.36.0 prover case coverage to pass, got: " +
      out_full,
    )
  }
  assert_true(out_full.contains("\"ok\":true"))
  assert_true(out_full.contains("\"covered_cases\":3"))

  // REAL POSITIVE CONTROL 2 (--trusted-receipt): raw ReceiptV2 files hashed on disk by t08_cli.mbt -> 3/3 ok=true, rc=0!
  let (rc_tr, out_tr) = exec_mars_inproc([
    "mars1", "check-case-coverage", f, "--issuer", trusted_issuer,
    "--proof-source", proof_lean, "--trusted-receipt", tr_a_p,
    "--trusted-receipt", tr_b_p, "--trusted-receipt", tr_c_p,
    "--evidence", ev_a_p, "--evidence", ev_b_p, "--evidence", ev_c_p,
    "--format", "json",
  ])
  if rc_tr != 0 {
    host_rm_rf(tmp)
    fail("expected 3/3 --trusted-receipt positive control to pass, got: " + out_tr)
  }
  assert_true(out_tr.contains("\"ok\":true"))
  assert_true(out_tr.contains("\"covered_cases\":3"))

  // W2-11 fu2 ASTRA EXACT C2 FORGERY ATTACK (live Lean 4.36.0 CLI!):
  // CaseProofs.proofA proves ONLY MarsCase "R1" "C1", NOT "C2"!
  // Submitted ev_forged_c2 claims named_cases=["C1", "C2"] AND x-case-verified-cases=["C1", "C2"]
  // with valid timestamps, valid GateVerifier receipt, valid --issuer, valid --toolchain-lock,
  // AND valid out-of-band --expected-envelope!
  // Independent live Lean 4.36.0 extracts ONLY ["C1"] -> REJECTS C2 with W2-11[unverified-case-claim],
  // leaving C2 uncovered (1/2, ok=false, rc=1)!
  let ev_forged_c2_p = tmp + "/ev_forged_c2.json"
  let env_forged_c2 = wb_t08_cmd_write_case_ev(
    ev_forged_c2_p, "R1", "CaseProofs.proofA", ["C1", "C2"], tree_oid,
    "c2_forgery.mars", f_c2_sha, "CaseProofs.lean", proof_lean_sha,
    real_tc_digest, trusted_issuer, started_at, finished_at, prover_argv,
  )
  let (rc_c2, out_c2) = exec_mars_inproc([
    "mars1", "check-case-coverage", f_c2, "--issuer", trusted_issuer,
    "--proof-source", proof_lean, "--expected-envelope", env_forged_c2,
    "--evidence", ev_forged_c2_p, "--format", "json",
  ])
  assert_eq(rc_c2, 1)
  assert_true(out_c2.contains("\"ok\":false"))
  assert_true(out_c2.contains("\"covered_cases\":1"))
  assert_true(out_c2.contains("\"total_cases\":2"))
  assert_true(out_c2.contains("\"case_name\":\"C2\""))
  assert_true(out_c2.contains("W2-11[unverified-case-claim]"))

  // W2-11 fu2 Live Lean negative controls: bare last-component, wrong namespace, axiom,
  // hidden sorryAx (with lying per_goal_axioms=[]), fake MarsCase:=True, implication & disjunction cheats!
  let ev_bare_p = tmp + "/ev_bare.json"
  let env_bare = wb_t08_cmd_write_case_ev(
    ev_bare_p, "R1", "proofA", ["C1"], tree_oid, "neg_controls.mars", f_neg_sha,
    "CaseProofs.lean", proof_lean_sha, real_tc_digest, trusted_issuer,
    started_at, finished_at, prover_argv,
  )
  let (rc_bare, out_bare) = exec_mars_inproc([
    "mars1", "check-case-coverage", f_neg, "--issuer", trusted_issuer,
    "--proof-source", proof_lean, "--expected-envelope", env_bare,
    "--evidence", ev_bare_p, "--format", "json",
  ])
  assert_true(rc_bare != 0)
  assert_true(out_bare.contains("\"covered_cases\":0"))
  assert_true(out_bare.contains("W2-11[proof-target-not-in-source]"))

  let ev_wrongns_p = tmp + "/ev_wrongns.json"
  let env_wrongns = wb_t08_cmd_write_case_ev(
    ev_wrongns_p, "R1", "WrongMod.proofA", ["C1"], tree_oid,
    "neg_controls.mars", f_neg_sha, "CaseProofs.lean", proof_lean_sha,
    real_tc_digest, trusted_issuer, started_at, finished_at, prover_argv,
  )
  let (rc_wrongns, out_wrongns) = exec_mars_inproc([
    "mars1", "check-case-coverage", f_neg, "--issuer", trusted_issuer,
    "--proof-source", proof_lean, "--expected-envelope", env_wrongns,
    "--evidence", ev_wrongns_p, "--format", "json",
  ])
  assert_true(rc_wrongns != 0)
  assert_true(out_wrongns.contains("\"covered_cases\":0"))
  assert_true(out_wrongns.contains("W2-11[proof-target-not-in-source]"))

  let ev_ax_p = tmp + "/ev_ax.json"
  let env_ax = wb_t08_cmd_write_case_ev(
    ev_ax_p, "R1", "CaseProofs.ax_fake", ["C1"], tree_oid, "neg_controls.mars",
    f_neg_sha, "CaseProofs.lean", proof_lean_sha, real_tc_digest,
    trusted_issuer, started_at, finished_at, prover_argv,
  )
  let (rc_ax, out_ax) = exec_mars_inproc([
    "mars1", "check-case-coverage", f_neg, "--issuer", trusted_issuer,
    "--proof-source", proof_lean, "--expected-envelope", env_ax,
    "--evidence", ev_ax_p, "--format", "json",
  ])
  assert_true(rc_ax != 0)
  assert_true(out_ax.contains("\"covered_cases\":0"))
  assert_true(out_ax.contains("W2-11[proof-target-not-in-source]"))

  let ev_hidden_sorry_p = tmp + "/ev_hidden_sorry.json"
  let env_hidden_sorry = wb_t08_cmd_write_case_ev(
    ev_hidden_sorry_p, "R1", "SorryProofs.thm_sorry", ["C1"], tree_oid,
    "neg_controls.mars", f_neg_sha, "SorryProofs.lean", sorry_lean_sha,
    real_tc_digest, trusted_issuer, started_at, finished_at, prover_argv,
  )
  let (rc_hsorry, out_hsorry) = exec_mars_inproc([
    "mars1", "check-case-coverage", f_neg, "--issuer", trusted_issuer,
    "--proof-source", sorry_lean, "--expected-envelope", env_hidden_sorry,
    "--evidence", ev_hidden_sorry_p, "--format", "json",
  ])
  assert_true(rc_hsorry != 0)
  assert_true(out_hsorry.contains("\"covered_cases\":0"))
  assert_true(out_hsorry.contains("trust-catalog-rejected"))

  let ev_fakedef_p = tmp + "/ev_fakedef.json"
  let env_fakedef = wb_t08_cmd_write_case_ev(
    ev_fakedef_p, "R1", "FakeDefProofs.thm_fake", ["C1"], tree_oid,
    "neg_controls.mars", f_neg_sha, "FakeDefProofs.lean", fakedef_lean_sha,
    real_tc_digest, trusted_issuer, started_at, finished_at, prover_argv,
  )
  let (rc_fakedef, out_fakedef) = exec_mars_inproc([
    "mars1", "check-case-coverage", f_neg, "--issuer", trusted_issuer,
    "--proof-source", fakedef_lean, "--expected-envelope", env_fakedef,
    "--evidence", ev_fakedef_p, "--format", "json",
  ])
  assert_true(rc_fakedef != 0)
  assert_true(out_fakedef.contains("\"covered_cases\":0"))
  assert_true(out_fakedef.contains("W2-11[unverified-case-claim]"))

  let ev_imp_p = tmp + "/ev_imp.json"
  let env_imp = wb_t08_cmd_write_case_ev(
    ev_imp_p, "R1", "CaseProofs.cheat_imp", ["C1"], tree_oid,
    "neg_controls.mars", f_neg_sha, "CaseProofs.lean", proof_lean_sha,
    real_tc_digest, trusted_issuer, started_at, finished_at, prover_argv,
  )
  let (rc_imp, out_imp) = exec_mars_inproc([
    "mars1", "check-case-coverage", f_neg, "--issuer", trusted_issuer,
    "--proof-source", proof_lean, "--expected-envelope", env_imp,
    "--evidence", ev_imp_p, "--format", "json",
  ])
  assert_true(rc_imp != 0)
  assert_true(out_imp.contains("\"covered_cases\":0"))
  assert_true(out_imp.contains("W2-11[unverified-case-claim]"))

  let ev_or_p = tmp + "/ev_or.json"
  let env_or = wb_t08_cmd_write_case_ev(
    ev_or_p, "R1", "CaseProofs.cheat_or", ["C1"], tree_oid,
    "neg_controls.mars", f_neg_sha, "CaseProofs.lean", proof_lean_sha,
    real_tc_digest, trusted_issuer, started_at, finished_at, prover_argv,
  )
  let (rc_or, out_or) = exec_mars_inproc([
    "mars1", "check-case-coverage", f_neg, "--issuer", trusted_issuer,
    "--proof-source", proof_lean, "--expected-envelope", env_or,
    "--evidence", ev_or_p, "--format", "json",
  ])
  assert_true(rc_or != 0)
  assert_true(out_or.contains("\"covered_cases\":0"))
  assert_true(out_or.contains("W2-11[unverified-case-claim]"))

  // Negative control: 1-byte mutation of CaseProofs.lean on disk -> GateVerifier ReadStore rejects!
  @fs.write_string_to_file(proof_lean, proof_lean_src + "\n-- 1-byte proof drift\n") catch {
    _ => {
      host_rm_rf(tmp)
      fail("write drifted CaseProofs.lean failed")
    }
  }
  let (rc_pdrift, out_pdrift) = exec_mars_inproc([
    "mars1", "check-case-coverage", f, "--issuer", trusted_issuer,
    "--proof-source", proof_lean, "--expected-envelope", env_a,
    "--expected-envelope", env_b, "--expected-envelope", env_c,
    "--evidence", ev_a_p, "--evidence", ev_b_p, "--evidence", ev_c_p,
    "--format", "json",
  ])
  assert_true(rc_pdrift != 0)
  assert_true(out_pdrift.contains("\"covered_cases\":0"))
  assert_true(out_pdrift.contains("read-store-mismatch"))
  @fs.write_string_to_file(proof_lean, proof_lean_src) catch {
    _ => {
      host_rm_rf(tmp)
      fail("restore CaseProofs.lean failed")
    }
  }

  // Cross-row borrowing negative control: evidence bound to RowOther cannot credit RowThree!
  let ev_other_p = tmp + "/ev_other.json"
  let env_other = wb_t08_cmd_write_case_ev(
    ev_other_p, "RowOther", "CaseProofs.thm_c", ["case_c"], tree_oid,
    "cases.mars", f_sha, "CaseProofs.lean", proof_lean_sha, real_tc_digest,
    trusted_issuer, started_at, finished_at, prover_argv,
  )
  let (rc_borrow, out_borrow) = exec_mars_inproc([
    "mars1", "check-case-coverage", f, "--issuer", trusted_issuer,
    "--proof-source", proof_lean, "--expected-envelope", env_a,
    "--expected-envelope", env_b, "--expected-envelope", env_other,
    "--evidence", ev_a_p, "--evidence", ev_b_p, "--evidence", ev_other_p,
    "--format", "json",
  ])
  assert_true(rc_borrow != 0)
  assert_true(out_borrow.contains("\"covered_cases\":2"))
  assert_true(out_borrow.contains("\"case_name\":\"case_c\""))

  // Negative control: raw self-attested JSON record lacking verified ReceiptV2 proof run -> REJECTED!
  let ev_raw_p = tmp + "/ev_raw_unverified.json"
  let raw_unver_ev = wb_t08_cmd_seal_evidence(
    "RowThree", "CaseProofs.thm_c", ["case_c"], @checker.Proved, tree_oid,
    f_sha, "{}",
  )
  @fs.write_string_to_file(
    ev_raw_p,
    @checker.encode_verified_case_evidence_json(raw_unver_ev),
  ) catch {
    _ => {
      host_rm_rf(tmp)
      fail("write ev_raw_p failed")
    }
  }
  let (rc_raw, out_raw) = exec_mars_inproc([
    "mars1", "check-case-coverage", f, "--issuer", trusted_issuer,
    "--proof-source", proof_lean, "--expected-envelope", env_a,
    "--expected-envelope", env_b, "--expected-envelope", env_c,
    "--evidence", ev_a_p, "--evidence", ev_b_p, "--evidence", ev_raw_p,
    "--format", "json",
  ])
  assert_true(rc_raw != 0)
  assert_true(out_raw.contains("unverified-proof-run"))

  // Negative control: Wildcard blanket proof claim -> rejected with 0 covered cases
  let ev_wild_p = tmp + "/ev_wild.json"
  let env_wild = wb_t08_cmd_write_case_ev(
    ev_wild_p, "RowAB", "CaseProofs.thm_a", ["*"], tree_oid, "wildcard.mars",
    wf_sha, "CaseProofs.lean", proof_lean_sha, real_tc_digest, trusted_issuer,
    started_at, finished_at, prover_argv,
  )
  let (rc_wild, out_wild) = exec_mars_inproc([
    "mars1", "check-case-coverage", wf, "--issuer", trusted_issuer,
    "--proof-source", proof_lean, "--expected-envelope", env_wild,
    "--evidence", ev_wild_p, "--format", "json",
  ])
  assert_true(rc_wild != 0)
  assert_true(out_wild.contains("\"covered_cases\":0"))

  // Negative control: Source-digest mismatch (edit 1 byte in cases.mars without re-proving!) -> REJECTED!
  @fs.write_string_to_file(f, f_src + "\n// 1-byte source drift\n") catch {
    _ => {
      host_rm_rf(tmp)
      fail("write drifted cases.mars failed")
    }
  }
  let (rc_src_drift, out_src_drift) = exec_mars_inproc([
    "mars1", "check-case-coverage", f, "--issuer", trusted_issuer,
    "--proof-source", proof_lean, "--expected-envelope", env_a,
    "--expected-envelope", env_b, "--expected-envelope", env_c,
    "--evidence", ev_a_p, "--evidence", ev_b_p, "--evidence", ev_c_p,
    "--format", "json",
  ])
  assert_true(rc_src_drift != 0)
  assert_true(out_src_drift.contains("\"covered_cases\":0"))
  assert_true(out_src_drift.contains("source-digest-mismatch"))

  // Restore cases.mars bytes, make a NEW commit changing HEAD^{tree} -> reusing old tree's evidence MUST FAIL!
  @fs.write_string_to_file(f, f_src) catch {
    _ => {
      host_rm_rf(tmp)
      fail("restore cases.mars failed")
    }
  }
  @fs.write_string_to_file(repo + "/unrelated.txt", "new commit\n") catch {
    _ => {
      host_rm_rf(tmp)
      fail("write unrelated.txt failed")
    }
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
    "mars1", "check-case-coverage", f, "--issuer", trusted_issuer,
    "--proof-source", proof_lean, "--expected-envelope", env_a,
    "--expected-envelope", env_b, "--expected-envelope", env_c,
    "--evidence", ev_a_p, "--evidence", ev_b_p, "--evidence", ev_c_p,
    "--format", "json",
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
