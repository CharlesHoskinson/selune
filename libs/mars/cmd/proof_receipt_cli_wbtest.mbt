///|
/// Live CLI tests for `mars1 prove-receipt` and `mars1 verify-proof-receipt`
/// (`RB-30` & `SOL-V030-02`).

///|
fn locate_proofs_crypto_dir() -> String? {
  let candidates : Array[String] = [
    "../../proofs/crypto",
    "proofs/crypto",
    "../proofs/crypto",
  ]
  for c in candidates {
    let is_d = @fs.is_dir(c) catch { _ => false }
    if is_d {
      return Some(host_realpath(c))
    }
  }
  None
}

///|
test "rb30_live_prove_receipt_proofs_crypto_both_preludes_and_rejections" {
  let pkg_dir = match locate_proofs_crypto_dir() {
    Some(d) => d
    None => fail("could not locate proofs/crypto package directory")
  }
  let tmp = match host_mkdtemp("mars-rb30-") {
    Some(d) => d
    None => fail("failed to create temp dir")
  }
  fn cleanup() -> Unit {
    host_rm_rf(tmp)
  }

  let def_rec_path = tmp + "/default.receipt.json"
  let def_pol_path = tmp + "/default.policy.json"
  let mi_rec_path = tmp + "/machine_int.receipt.json"
  let mi_pol_path = tmp + "/machine_int.policy.json"

  // 1. Live `prove-receipt` under default-unbounded prelude
  let (def_rc, def_out) = exec_mars_inproc([
    "mars1", "prove-receipt", "--package", pkg_dir, "--prelude", "default",
    "--output", def_rec_path, "--policy-out", def_pol_path,
  ])
  if def_rc != 0 {
    cleanup()
    fail("expected default prove-receipt rc=0, got " + def_rc.to_string() + ": " + def_out)
  }
  let def_rec = match pr_parse_receipt_json(def_out) {
    Ok(r) => r
    Err(e) => {
      cleanup()
      fail(e)
    }
  }
  assert_eq(def_rec.prelude, @receipts.DefaultUnbounded)
  assert_eq(def_rec.goals.length(), 15)
  assert_true(def_rec.whyml_digest.length() == 64)
  assert_true(def_rec.prelude_digest.length() == 64)
  assert_true(def_rec.candidate_digest.length() == 64)
  assert_true(def_rec.package_config_digest.length() == 64)
  for g in def_rec.goals {
    assert_eq(g.verdict, @receipts.Proved)
    assert_true(g.contract_digest.length() == 64)
    assert_true(g.source_span.contains("crypto_kernels.mbt:"))
    assert_true(g.assumptions.is_empty())
  }

  // Validate real default-unbounded receipt against default-unbounded policy
  let (vdef_rc, vdef_out) = exec_mars_inproc([
    "mars1", "verify-proof-receipt", "--receipt", def_rec_path, "--policy",
    def_pol_path,
  ])
  if vdef_rc != 0 || !vdef_out.contains("\"ok\":true") {
    cleanup()
    fail("expected default receipt verification pass, got rc=" + vdef_rc.to_string() + " out=" + vdef_out)
  }

  // 2. Live `prove-receipt` under machine-int prelude
  let (mi_rc, mi_out) = exec_mars_inproc([
    "mars1", "prove-receipt", "--package", pkg_dir, "--prelude", "machine-int",
    "--output", mi_rec_path, "--policy-out", mi_pol_path,
  ])
  if mi_rc != 0 {
    cleanup()
    fail("expected machine-int prove-receipt rc=0, got " + mi_rc.to_string() + ": " + mi_out)
  }
  let mi_rec = match pr_parse_receipt_json(mi_out) {
    Ok(r) => r
    Err(e) => {
      cleanup()
      fail(e)
    }
  }
  assert_eq(mi_rec.prelude, @receipts.MachineInt)
  assert_eq(mi_rec.goals.length(), 15)
  assert_true(mi_rec.prelude_digest != def_rec.prelude_digest)
  assert_eq(mi_rec.whyml_digest, def_rec.whyml_digest)

  // Validate real machine-int receipt against machine-int policy
  let (vmi_rc, vmi_out) = exec_mars_inproc([
    "mars1", "verify-proof-receipt", "--receipt", mi_rec_path, "--policy",
    mi_pol_path,
  ])
  if vmi_rc != 0 || !vmi_out.contains("\"ok\":true") || !vmi_out.contains("\"proved_goal_count\":15") {
    cleanup()
    fail("expected machine-int receipt verification pass, got rc=" + vmi_rc.to_string() + " out=" + vmi_out)
  }

  // 3. Negative control: presenting real default-unbounded receipt to machine-int policy -> REJECTED
  let (cross_rc, cross_out) = exec_mars_inproc([
    "mars1", "verify-proof-receipt", "--receipt", def_rec_path, "--policy",
    mi_pol_path,
  ])
  if cross_rc == 0 ||
    !cross_out.contains("\"PreludePolicyMismatch\"") ||
    !cross_out.contains("\"PreludeDigestMismatch\"") {
    cleanup()
    fail("expected default receipt rejected by machine-int policy, got rc=" + cross_rc.to_string() + " out=" + cross_out)
  }

  // 4. Negative control: policy expecting one additional goal ID missing from receipt -> REJECTED
  let mi_pol_txt = @fs.read_file_to_string(mi_pol_path) catch { _ => "" }
  let (pol_pkg, mi_pol_struct) = match pr_parse_policy_json(mi_pol_txt) {
    Ok(x) => x
    Err(e) => {
      cleanup()
      fail(e)
    }
  }
  let extra_gids = mi_pol_struct.expected_goal_ids.copy()
  extra_gids.push("missing_expected_kernel'vc")
  let stricter_pol : @receipts.ProofGatePolicy = {
    ..mi_pol_struct,
    expected_goal_ids: extra_gids,
  }
  let stricter_pol_path = tmp + "/stricter.policy.json"
  ignore(write_text_checked(stricter_pol_path, pr_policy_to_json(pol_pkg, stricter_pol)))
  let (miss_rc, miss_out) = exec_mars_inproc([
    "mars1", "verify-proof-receipt", "--receipt", mi_rec_path, "--policy",
    stricter_pol_path,
  ])
  if miss_rc == 0 || !miss_out.contains("\"MissingExpectedGoalId\"") {
    cleanup()
    fail("expected missing goal ID rejection, got rc=" + miss_rc.to_string() + " out=" + miss_out)
  }

  // 5. SOL-V030-02 CLI check: caller importing real `widening_adc_limb26` contract digest
  //    from `mi_rec` passes with independent `--dep-policy`, fails with mismatched
  //    contract digest, and fails when `--dep-policy` is omitted.
  let real_adc_cd = mi_rec.goals[0].contract_digest
  let caller_good : @receipts.ProofReceipt = {
    ..mi_rec,
    package_name: "acme/consumer",
    dependencies: [mi_rec.package_name],
    imported_contracts: [
      {
        package_name: mi_rec.package_name,
        symbol: mi_rec.goals[0].symbol,
        contract_digest: real_adc_cd,
        receipt_digest: mi_rec.canonical_digest(),
        expected_goal_ids: [mi_rec.goals[0].goal_id],
      },
    ],
  }
  let caller_good_path = tmp + "/caller_good.receipt.json"
  let caller_pol_path = tmp + "/caller.policy.json"
  let caller_out : LiveProofReceiptOutput = {
    receipt: caller_good,
    prove_exit_code: 0,
    summary_valid: 15,
    summary_failed: 0,
    known_unbounded_prelude_digest: def_rec.prelude_digest,
    raw_log: "",
  }
  ignore(write_text_checked(caller_good_path, pr_receipt_to_json(caller_out)))
  ignore(write_text_checked(caller_pol_path, pr_policy_to_json(caller_good.package_name, mi_pol_struct)))

  // 5a. Passes with independently pinned `--dep-policy`
  let (dep_ok_rc, dep_ok_out) = exec_mars_inproc([
    "mars1", "verify-proof-receipt", "--receipt", caller_good_path, "--policy",
    caller_pol_path, "--dep-receipt", mi_rec_path, "--dep-policy", mi_pol_path,
  ])
  if dep_ok_rc != 0 || !dep_ok_out.contains("\"ok\":true") {
    cleanup()
    fail("expected consumer with independent dep-policy to pass, got rc=" + dep_ok_rc.to_string() + " out=" + dep_ok_out)
  }

  // 5b. Missing `--dep-policy` -> REJECTED (`MissingDependencyPolicy`)
  let (nodep_rc, nodep_out) = exec_mars_inproc([
    "mars1", "verify-proof-receipt", "--receipt", caller_good_path, "--policy",
    caller_pol_path, "--dep-receipt", mi_rec_path,
  ])
  if nodep_rc == 0 || !nodep_out.contains("\"MissingDependencyPolicy\"") {
    cleanup()
    fail("expected missing dep-policy rejection, got rc=" + nodep_rc.to_string() + " out=" + nodep_out)
  }

  // 5c. Proved same-name symbol with DIFFERENT contract_digest -> REJECTED (`ContractDigestMismatch`)
  let caller_bad_cd : @receipts.ProofReceipt = {
    ..caller_good,
    imported_contracts: [
      {
        package_name: mi_rec.package_name,
        symbol: mi_rec.goals[0].symbol,
        contract_digest: "0000000000000000000000000000000000000000000000000000000000000000",
        receipt_digest: mi_rec.canonical_digest(),
        expected_goal_ids: [mi_rec.goals[0].goal_id],
      },
    ],
  }
  let caller_bad_path = tmp + "/caller_bad_cd.receipt.json"
  ignore(
    write_text_checked(
      caller_bad_path,
      pr_receipt_to_json({ ..caller_out, receipt: caller_bad_cd }),
    ),
  )
  let (badcd_rc, badcd_out) = exec_mars_inproc([
    "mars1", "verify-proof-receipt", "--receipt", caller_bad_path, "--policy",
    caller_pol_path, "--dep-receipt", mi_rec_path, "--dep-policy", mi_pol_path,
  ])
  if badcd_rc == 0 || !badcd_out.contains("\"ContractDigestMismatch\"") {
    cleanup()
    fail("expected ContractDigestMismatch rejection, got rc=" + badcd_rc.to_string() + " out=" + badcd_out)
  }

  cleanup()
}

///|
test "rb30_live_overflow_probe_retains_timeout_under_machine_int_and_fails_verify" {
  let tmp = match host_mkdtemp("mars-rb30-ov-") {
    Some(d) => d
    None => fail("failed to create temp dir")
  }
  fn cleanup() -> Unit {
    host_rm_rf(tmp)
  }
  ignore(write_text_checked(tmp + "/moon.mod", "name = \"probe/ov_cli\"\nversion = \"0.1.0\"\n"))
  ignore(write_text_checked(tmp + "/moon.pkg", "proof_enabled = true\n"))
  ignore(
    write_text_checked(
      tmp + "/ov.mbt",
      "pub fn unchecked_inc(x : Int64) -> Int64 where {\n  proof_require: x >= 0L,\n  proof_ensure: res => res > x,\n} {\n  x + 1L\n}\n",
    ),
  )
  let mi_rec_path = tmp + "/ov_mi.receipt.json"
  let mi_pol_path = tmp + "/ov_mi.policy.json"
  let (mi_rc, mi_out) = exec_mars_inproc([
    "mars1", "prove-receipt", "--package", tmp, "--prelude", "machine-int",
    "--output", mi_rec_path, "--policy-out", mi_pol_path,
  ])
  if mi_rc == 0 {
    cleanup()
    fail("expected machine-int overflow probe to fail prove-receipt, got rc=0: " + mi_out)
  }
  let rec = match pr_parse_receipt_json(mi_out) {
    Ok(r) => r
    Err(e) => {
      cleanup()
      fail(e)
    }
  }
  assert_eq(rec.goals.length(), 1)
  assert_eq(rec.goals[0].symbol, "unchecked_inc")
  assert_eq(rec.goals[0].goal_id, "unchecked_inc'vc")
  assert_eq(rec.goals[0].verdict, @receipts.Timeout)

  let (v_rc, v_out) = exec_mars_inproc([
    "mars1", "verify-proof-receipt", "--receipt", mi_rec_path, "--policy",
    mi_pol_path,
  ])
  if v_rc == 0 || !v_out.contains("\"NonProvedVerdict\"") || !v_out.contains("\"timeout\"") {
    cleanup()
    fail("expected verify-proof-receipt to reject and retain timeout, got rc=" + v_rc.to_string() + " out=" + v_out)
  }
  cleanup()
}
