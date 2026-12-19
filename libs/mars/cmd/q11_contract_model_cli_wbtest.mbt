///|
/// T12 End-to-End Native CLI Test Suite (`Q11-01`..`Q11-28`, Errata E4 & E5).
/// Exercises `link-release`, `check-soundness-record`, and `run-ci-fault-suite`
/// with live git workspace binding, zero-placeholder tree OID rejection, real
/// `silverfire-evidence/2` link & soundness receipts, append-only history tamper
/// detection, and CI fault/forged/cached-vs-fresh/module-isolation gates.

///|
test "T12 CLI: link-release E4 fixtures, real ReceiptV2 output & validation, and zero-tree rejection" {
  let tmp = match host_mkdtemp("mars-t12-link-") {
    Some(p) => p
    None => fail("host_mkdtemp failed")
  }
  let rec_out = tmp + "/link_receipt_28.json"
  let tampered_rec = tmp + "/link_receipt_tampered.json"

  // Q11-26: failed GIVEN premise precedes owed sibling -> failed (rc=1)
  let (rc26, out26) = exec_mars_inproc([
    "mars1", "link-release", "--fixture", "q11-26", "--repo-root", "../..",
    "--format", "json",
  ])
  assert_eq(rc26, 1)
  assert_true(out26.contains("\"verdict\":\"failed\""))

  // Q11-27: owed unlisted GIVEN premise with zero failures -> unknown (rc=3)
  let (rc27, out27) = exec_mars_inproc([
    "mars1", "link-release", "--fixture", "q11-27", "--repo-root", "../..",
    "--format", "json",
  ])
  assert_eq(rc27, 3)
  assert_true(out27.contains("\"verdict\":\"unknown\""))
  assert_true(out27.contains("G_owed_premise"))

  // Q11-28 scenario 1: authorized listed named assumption -> passed (rc=0) + emit ReceiptV2
  let (rc28p, out28p) = exec_mars_inproc([
    "mars1", "link-release", "--fixture", "q11-28-pass", "--repo-root",
    "../..", "--output", rec_out, "--format", "json",
  ])
  if rc28p != 0 {
    host_rm_rf(tmp)
    fail("Q11-28 pass fixture failed: " + out28p)
  }
  assert_true(out28p.contains("\"verdict\":\"passed\""))
  assert_true(out28p.contains("A_discrete_log_hardness"))

  // Verify emitted ReceiptV2 decodes via shared @ev.parse_receipt_v2_json and passes --verify-receipt
  let raw_rec = @fs.read_file_to_string(rec_out) catch {
    _ => {
      host_rm_rf(tmp)
      fail("cannot read emitted link receipt")
    }
  }
  assert_true(@ev.parse_receipt_v2_json(raw_rec) is Ok(_))
  let (rc_ver, out_ver) = exec_mars_inproc([
    "mars1", "link-release", "--fixture", "q11-28-pass", "--repo-root",
    "../..", "--verify-receipt", rec_out, "--format", "json",
  ])
  assert_eq(rc_ver, 0)
  assert_true(out_ver.contains("\"receipt_validation\":{\"ok\":true"))

  // Negative control: tampered link receipt omitting named assumption MUST fail --verify-receipt
  let bad_rec = raw_rec.replace(
    old="A_discrete_log_hardness",
    new="A_removed",
  )
  @fs.write_string_to_file(tampered_rec, bad_rec) catch {
    _ => fail("write tampered rec failed")
  }
  let (rc_bad_ver, out_bad_ver) = exec_mars_inproc([
    "mars1", "link-release", "--fixture", "q11-28-pass", "--repo-root",
    "../..", "--verify-receipt", tampered_rec, "--format", "json",
  ])
  assert_eq(rc_bad_ver, 1)
  assert_true(out_bad_ver.contains("\"receipt_validation\":{\"ok\":false"))

  // Q11-28 scenario 2 (mixed with owed obligation) & negative control (removed from authorized list) -> unknown (rc=3)
  let (rc28m, out28m) = exec_mars_inproc([
    "mars1", "link-release", "--fixture", "q11-28-mixed", "--repo-root",
    "../..", "--format", "json",
  ])
  assert_eq(rc28m, 3)
  assert_true(out28m.contains("\"verdict\":\"unknown\""))

  let (rc28u, out28u) = exec_mars_inproc([
    "mars1", "link-release", "--fixture", "q11-28-unlisted", "--repo-root",
    "../..", "--format", "json",
  ])
  assert_eq(rc28u, 3)
  assert_true(out28u.contains("\"verdict\":\"unknown\""))

  // Zero placeholder tree OID rejected
  let (rc_z, out_z) = exec_mars_inproc([
    "mars1", "link-release", "--fixture", "q11-28-pass", "--repo-root",
    "../..", "--tree", "0000000000000000000000000000000000000000",
  ])
  assert_eq(rc_z, 2)
  assert_true(out_z.contains("invalid-tree-oid"))
  host_rm_rf(tmp)
}

///|
test "T12 CLI: check-soundness-record append-only history, Q11-25 used vs unused Backend gate, and ReceiptV2 emission" {
  let tmp = match host_mkdtemp("mars-t12-sr-") {
    Some(p) => p
    None => fail("host_mkdtemp failed")
  }
  let p_prior = tmp + "/prior.json"
  let p_next = tmp + "/next.json"
  let p_forged = tmp + "/forged.json"
  let p_rec = tmp + "/sr_receipt.json"
  let valid_tree = "1111111122222222333333334444444455555555"

  let l0 = @ev.SoundnessRecordLedger::empty()
  let l1 = match
    l0.append(
      entry_id="SR-1",
      kind=@ev.Q,
      backend="cbmc",
      status=@ev.Open,
      reviewer_model_family="openai-gpt",
      summary="Open CBMC checker fault",
      tree_oid=valid_tree,
      created_at="2026-12-19T12:00:00Z",
    ) {
    Ok(l) => l
    Err(e) => fail(e.to_string())
  }
  let l2 = match
    l1.append(
      entry_id="SR-2",
      kind=@ev.S,
      backend="quint",
      status=@ev.Open,
      reviewer_model_family="anthropic-claude",
      summary="Open Quint spec defect",
      tree_oid=valid_tree,
      created_at="2026-12-19T12:10:00Z",
    ) {
    Ok(l) => l
    Err(e) => fail(e.to_string())
  }
  let l_forged = match
    l0.append(
      entry_id="SR-1",
      kind=@ev.Q,
      backend="cbmc",
      status=@ev.Open,
      reviewer_model_family="openai-gpt",
      summary="REWRITTEN HISTORICAL SUMMARY",
      tree_oid=valid_tree,
      created_at="2026-12-19T12:00:00Z",
    ) {
    Ok(l) => l
    Err(e) => fail(e.to_string())
  }
  @fs.write_string_to_file(p_prior, l1.to_canonical_json()) catch {
    _ => fail("write prior failed")
  }
  @fs.write_string_to_file(p_next, l2.to_canonical_json()) catch {
    _ => fail("write next failed")
  }
  @fs.write_string_to_file(p_forged, l_forged.to_canonical_json()) catch {
    _ => fail("write forged failed")
  }

  // Used backend "lean" has zero open faults while unused cbmc/quint have open faults -> PASS (rc=0)
  let (rc_allow, out_allow) = exec_mars_inproc([
    "mars1", "check-soundness-record", "--ledger", p_next, "--prior", p_prior,
    "--used-backend", "lean", "--receipt-out", p_rec, "--repo-root", "../..",
    "--format", "json",
  ])
  if rc_allow != 0 {
    host_rm_rf(tmp)
    fail("expected pass for unused backend faults: " + out_allow)
  }
  assert_true(out_allow.contains("\"ok\":true"))
  assert_true(out_allow.contains("\"history_append_only_ok\":true"))
  let sr_rec_json = @fs.read_file_to_string(p_rec) catch {
    _ => fail("cannot read sr receipt")
  }
  assert_true(@ev.parse_receipt_v2_json(sr_rec_json) is Ok(_))

  // Used backend "cbmc" has open fault -> BLOCKED (rc=1)
  let (rc_blk, out_blk) = exec_mars_inproc([
    "mars1", "check-soundness-record", "--ledger", p_next, "--prior", p_prior,
    "--used-backend", "lean", "--used-backend", "cbmc", "--repo-root", "../..",
    "--format", "json",
  ])
  assert_eq(rc_blk, 1)
  assert_true(out_blk.contains("\"verdict\":\"failed\""))
  assert_true(out_blk.contains("SR-1:cbmc:Q"))

  // Rewritten historical entry rejected by --prior append-only check (rc=1)
  let (rc_mut, out_mut) = exec_mars_inproc([
    "mars1", "check-soundness-record", "--ledger", p_forged, "--prior", p_prior,
    "--used-backend", "lean", "--repo-root", "../..", "--format", "json",
  ])
  assert_eq(rc_mut, 1)
  assert_true(out_mut.contains("\"history_append_only_ok\":false"))
  assert_true(out_mut.contains("soundness-history-mutated"))
  host_rm_rf(tmp)
}

///|
test "T12 CLI: run-ci-fault-suite all suites pass and negative controls reject unguarded fault, poisoned cache, and statement->proof import" {
  let tmp = match host_mkdtemp("mars-t12-ci-") {
    Some(p) => p
    None => fail("host_mkdtemp failed")
  }
  let p_bad_mods = tmp + "/bad_modules.json"
  @fs.write_string_to_file(
    p_bad_mods,
    "[{\"module_name\":\"StmtMod\",\"role\":\"statement\",\"imports\":[\"ProofMod\"]},{\"module_name\":\"ProofMod\",\"role\":\"proof\",\"imports\":[]}]",
  ) catch {
    _ => fail("write bad_modules failed")
  }

  // Positive: full CI suite passes (rc=0)
  let (rc_all, out_all) = exec_mars_inproc([
    "mars1", "run-ci-fault-suite", "--suite", "all", "--repo-root", "../..",
    "--format", "json",
  ])
  if rc_all != 0 {
    host_rm_rf(tmp)
    fail("run-ci-fault-suite --suite all failed: " + out_all)
  }
  assert_true(out_all.contains("\"ok\":true"))
  assert_true(out_all.contains("\"verdict\":\"passed\""))
  assert_true(out_all.contains("\"fault_count\":13"))

  // Q11-22 negative: injected unguarded fault rejected (rc=1)
  let (rc_ung, out_ung) = exec_mars_inproc([
    "mars1", "run-ci-fault-suite", "--suite", "planted-faults",
    "--inject-unguarded", "PF-UNLISTED-CLI", "--repo-root", "../..", "--format",
    "json",
  ])
  assert_eq(rc_ung, 1)
  assert_true(out_ung.contains("unguarded-planted-fault"))

  // Q11-21 negative: poisoned cache divergence rejected (rc=1)
  let (rc_pois, out_pois) = exec_mars_inproc([
    "mars1", "run-ci-fault-suite", "--suite", "cached-vs-fresh",
    "--inject-poisoned-cache", "--repo-root", "../..", "--format", "json",
  ])
  assert_eq(rc_pois, 1)
  assert_true(out_pois.contains("cache-fresh-divergence"))

  // Q11-23 negative: statement module importing proof module rejected (rc=1)
  let (rc_iso, out_iso) = exec_mars_inproc([
    "mars1", "run-ci-fault-suite", "--suite", "module-isolation", "--modules",
    p_bad_mods, "--repo-root", "../..", "--format", "json",
  ])
  assert_eq(rc_iso, 1)
  assert_true(out_iso.contains("module-isolation-error"))
  host_rm_rf(tmp)
}
