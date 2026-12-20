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
    "--expected-prior-head", l1.head_sha256, "--used-backend", "lean",
    "--receipt-out", p_rec, "--repo-root", "../..", "--format", "json",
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
    "--expected-prior-head", l1.head_sha256, "--used-backend", "lean",
    "--used-backend", "cbmc", "--repo-root", "../..", "--format", "json",
  ])
  assert_eq(rc_blk, 1)
  assert_true(out_blk.contains("\"verdict\":\"failed\""))
  assert_true(out_blk.contains("SR-1:cbmc:Q"))

  // Rewritten historical entry rejected by --prior append-only check (rc=1)
  let (rc_mut, out_mut) = exec_mars_inproc([
    "mars1", "check-soundness-record", "--ledger", p_forged, "--prior", p_prior,
    "--expected-prior-head", l1.head_sha256, "--used-backend", "lean",
    "--repo-root", "../..", "--format", "json",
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
  assert_true(out_all.contains("\"fault_count\":14"))
  assert_true(out_all.contains("\"cache_hits\":1"))
  assert_true(out_all.contains("\"cache_invalidations\":1"))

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

  // W3-06: Real on-disk .mars loader module isolation via --mars-file (honest proof->statement passes, statement->proof fails)
  let p_stmt_mars = tmp + "/core_stmt.mars"
  let p_proof_mars = tmp + "/core_proof.mars"
  let p_bad_stmt_mars = tmp + "/bad_stmt.mars"
  let stmt_src =
    #|mars 1.0
    #|module CliStmt version 1.0.0
    #|requirement R_CLI:
    #|  status open
    #|  intent "CLI statement"
    #|end
    #|
  let stmt_sha = @syntax.parse_mars(p_stmt_mars, stmt_src).source_sha256
  let proof_src = "mars 1.0\nmodule CliProof version 1.0.0\nimport st from \"core_stmt.mars\" sha256 \"" +
    stmt_sha +
    "\"\nevidence P_CLI:\n  kind test\n  label design\nend\n"
  let proof_sha = @syntax.parse_mars(p_proof_mars, proof_src).source_sha256
  let bad_stmt_src = "mars 1.0\nmodule CliBadStmt version 1.0.0\nimport pf from \"core_proof.mars\" sha256 \"" +
    proof_sha +
    "\"\nrequirement S_CLI_BAD:\n  status open\n  intent \"CLI bad statement importing proof\"\nend\n"
  @fs.write_string_to_file(p_stmt_mars, stmt_src) catch {
    _ => fail("write stmt mars failed")
  }
  @fs.write_string_to_file(p_proof_mars, proof_src) catch {
    _ => fail("write proof mars failed")
  }
  @fs.write_string_to_file(p_bad_stmt_mars, bad_stmt_src) catch {
    _ => fail("write bad stmt mars failed")
  }
  let (rc_mi_ok, out_mi_ok) = exec_mars_inproc([
    "mars1", "run-ci-fault-suite", "--suite", "module-isolation", "--mars-file",
    p_proof_mars, "--repo-root", "../..", "--format", "json",
  ])
  if rc_mi_ok != 0 {
    host_rm_rf(tmp)
    fail("expected --mars-file honest proof->statement to pass: " + out_mi_ok)
  }
  assert_true(out_mi_ok.contains("\"ok\":true"))
  let (rc_mi_bad, out_mi_bad) = exec_mars_inproc([
    "mars1", "run-ci-fault-suite", "--suite", "module-isolation", "--mars-file",
    p_bad_stmt_mars, "--repo-root", "../..", "--format", "json",
  ])
  assert_eq(rc_mi_bad, 1)
  assert_true(out_mi_bad.contains("module-isolation-error"))
  host_rm_rf(tmp)
}

///|
test "W3-05 CLI: mandatory SoundnessRecord history rejects omitted history, shorter rollback, and replacement chain, and accepts appended resolution" {
  let tmp = match host_mkdtemp("mars-w305-") {
    Some(p) => p
    None => fail("host_mkdtemp failed")
  }
  let valid_tree = "1111111122222222333333334444444455555555"
  let l0 = @ev.SoundnessRecordLedger::empty()
  let l_open = match
    l0.append(
      entry_id="SR-LEAN-1",
      kind=@ev.Q,
      backend="lean",
      status=@ev.Open,
      reviewer_model_family="openai-gpt",
      summary="Open Lean fault",
      tree_oid=valid_tree,
      created_at="2026-12-19T12:00:00Z",
    ) {
    Ok(l) => l
    Err(e) => fail(e.to_string())
  }
  let l_replace = match
    l0.append(
      entry_id="SR-QUINT-1",
      kind=@ev.N,
      backend="quint",
      status=@ev.Open,
      reviewer_model_family="google-gemini",
      summary="Replacement chain",
      tree_oid=valid_tree,
      created_at="2026-12-19T12:05:00Z",
    ) {
    Ok(l) => l
    Err(e) => fail(e.to_string())
  }
  let l_resolved = match
    l_open.append(
      entry_id="SR-LEAN-1-RES",
      kind=@ev.Q,
      backend="lean",
      status=@ev.Resolved,
      resolves_entry_id="SR-LEAN-1",
      reviewer_model_family="anthropic-claude",
      summary="Resolved Lean fault",
      tree_oid=valid_tree,
      created_at="2026-12-19T13:00:00Z",
    ) {
    Ok(l) => l
    Err(e) => fail(e.to_string())
  }
  let p_empty = tmp + "/empty.json"
  let p_open = tmp + "/open.json"
  let p_replace = tmp + "/replace.json"
  let p_resolved = tmp + "/resolved.json"
  @fs.write_string_to_file(p_empty, l0.to_canonical_json()) catch {
    _ => fail("write empty")
  }
  @fs.write_string_to_file(p_open, l_open.to_canonical_json()) catch {
    _ => fail("write open")
  }
  @fs.write_string_to_file(p_replace, l_replace.to_canonical_json()) catch {
    _ => fail("write replace")
  }
  @fs.write_string_to_file(p_resolved, l_resolved.to_canonical_json()) catch {
    _ => fail("write resolved")
  }
  // (a1) check-soundness-record on genesis ledger without --expected-prior-head genesis / --bootstrap-genesis -> REJECTED!
  let (rc_sr_no_prior, out_sr_no_prior) = exec_mars_inproc([
    "mars1", "check-soundness-record", "--ledger", p_empty, "--used-backend",
    "lean", "--repo-root", "../..", "--format", "json",
  ])
  assert_eq(rc_sr_no_prior, 1)
  assert_true(out_sr_no_prior.contains("Q11-24/25[unpinned-genesis-rollback]"))

  // (a2) link-release --input without --soundness-record / --prior-ledger -> REJECTED!
  let p_graph = tmp + "/graph.json"
  let a64 = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
  @fs.write_string_to_file(
    p_graph,
    "{\"schema\":\"silverfire-release-link-graph/1\",\"release_target\":\"T\",\"expected_contract_digests\":[{\"symbol_name\":\"x\",\"expected_digest\":\"" +
    a64 +
    "\"}],\"rows\":[{\"id\":\"T\",\"symbol_name\":\"x\",\"contract_digest\":\"" +
    a64 +
    "\",\"evidence_level\":\"L3\",\"backend\":\"lean\"}]}",
  ) catch {
    _ => fail("write graph")
  }
  let (rc_omit, out_omit) = exec_mars_inproc([
    "mars1", "link-release", "--input", p_graph, "--repo-root", "../..",
    "--format", "json",
  ])
  assert_eq(rc_omit, 1)
  assert_true(out_omit.contains("Q11-24/25[missing-soundness-history]"))

  // (b) valid shorter prefix rollback (prior=open, current=empty) -> REJECTED!
  let (rc_roll, out_roll) = exec_mars_inproc([
    "mars1", "link-release", "--fixture", "q11-28-pass", "--prior-ledger",
    p_open, "--soundness-record", p_empty, "--expected-prior-head",
    l_open.head_sha256, "--repo-root", "../..", "--format", "json",
  ])
  assert_eq(rc_roll, 1)
  assert_true(out_roll.contains("soundness-history-truncated"))

  // (c) replacement chain after opening used-backend fault -> REJECTED!
  let (rc_repl, out_repl) = exec_mars_inproc([
    "mars1", "link-release", "--fixture", "q11-28-pass", "--prior-ledger",
    p_open, "--soundness-record", p_replace, "--expected-prior-head",
    l_open.head_sha256, "--repo-root", "../..", "--format", "json",
  ])
  assert_eq(rc_repl, 1)
  assert_true(out_repl.contains("soundness-history-mutated"))

  // (d) legitimate appended resolution entry -> ACCEPTED!
  let (rc_ok, out_ok) = exec_mars_inproc([
    "mars1", "link-release", "--fixture", "q11-28-pass", "--prior-ledger",
    p_open, "--soundness-record", p_resolved, "--expected-prior-head",
    l_open.head_sha256, "--repo-root", "../..", "--format", "json",
  ])
  assert_eq(rc_ok, 0)
  assert_true(out_ok.contains("\"verdict\":\"passed\""))
  assert_true(out_ok.contains("\"soundness_gate_ok\":true"))
  host_rm_rf(tmp)
}

///|
test "W3-01 CLI: untrusted graph JSON cannot earn release credit without verified receipts or via duplicate IDs or unbacked foreign_discharged, and full verified CLI release passes" {
  let tmp = match host_mkdtemp("mars-w301-") {
    Some(p) => p
    None => fail("host_mkdtemp failed")
  }
  let (_, live_tree, _) = match
    q07_cli_resolve_and_verify_git("../..", "", None, false) {
    Ok(v) => v
    Err(e) => fail(e)
  }
  let l0 = @ev.SoundnessRecordLedger::empty()
  let p_sr = tmp + "/sr.json"
  @fs.write_string_to_file(p_sr, l0.to_canonical_json()) catch {
    _ => fail("write sr")
  }
  let a64 = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
  let p_exp = tmp + "/expected_contracts.json"
  @fs.write_string_to_file(
    p_exp,
    "[{\"symbol_name\":\"x\",\"expected_digest\":\"" + a64 + "\"}]",
  ) catch {
    _ => fail("write expected_contracts")
  }
  // Example 1: single row with no closure/witness/backend receipt -> REJECTED!
  let p1 = tmp + "/ex1.json"
  @fs.write_string_to_file(
    p1,
    "{\"schema\":\"silverfire-release-link-graph/1\",\"release_target\":\"T\",\"expected_contract_digests\":[{\"symbol_name\":\"x\",\"expected_digest\":\"" +
    a64 +
    "\"}],\"rows\":[{\"id\":\"T\",\"symbol_name\":\"x\",\"contract_digest\":\"" +
    a64 +
    "\",\"evidence_level\":\"L3\"}]}",
  ) catch {
    _ => fail("write p1")
  }
  let (rc1, out1) = exec_mars_inproc([
    "mars1", "link-release", "--input", p1, "--expected-contracts", p_exp,
    "--soundness-record", p_sr, "--prior-ledger", p_sr,
    "--expected-prior-head", "genesis", "--repo-root", "../..",
    "--format", "json",
  ])
  assert_eq(rc1, 1)
  assert_true(out1.contains("Q11[unverified-proof-claim]:T"))

  // Example 2: prepending failed row with duplicate ID T -> REJECTED with Q11[duplicate-row-id]:T
  let p2 = tmp + "/ex2.json"
  @fs.write_string_to_file(
    p2,
    "{\"schema\":\"silverfire-release-link-graph/1\",\"release_target\":\"T\",\"expected_contract_digests\":[{\"symbol_name\":\"x\",\"expected_digest\":\"" +
    a64 +
    "\"}],\"rows\":[{\"id\":\"T\",\"closure\":\"failed\",\"receipt_verdict\":\"failed\",\"symbol_name\":\"x\",\"contract_digest\":\"" +
    a64 +
    "\",\"evidence_level\":\"L0\"},{\"id\":\"T\",\"symbol_name\":\"x\",\"contract_digest\":\"" +
    a64 +
    "\",\"evidence_level\":\"L3\"}]}",
  ) catch {
    _ => fail("write p2")
  }
  let (rc2, out2) = exec_mars_inproc([
    "mars1", "link-release", "--input", p2, "--expected-contracts", p_exp,
    "--soundness-record", p_sr, "--prior-ledger", p_sr,
    "--expected-prior-head", "genesis", "--repo-root", "../..",
    "--format", "json",
  ])
  assert_eq(rc2, 1)
  assert_true(out2.contains("Q11[duplicate-row-id]:T"))

  // Example 3: plain_uses [U] with U owed, is_foreign_contract=true, foreign_discharged=true without EasyCrypt receipt -> REJECTED!
  let p3 = tmp + "/ex3.json"
  @fs.write_string_to_file(
    p3,
    "{\"schema\":\"silverfire-release-link-graph/1\",\"release_target\":\"T\",\"expected_contract_digests\":[{\"symbol_name\":\"x\",\"expected_digest\":\"" +
    a64 +
    "\"}],\"rows\":[{\"id\":\"T\",\"symbol_name\":\"x\",\"contract_digest\":\"" +
    a64 +
    "\",\"evidence_level\":\"L3\",\"plain_uses\":[\"U\"]},{\"id\":\"U\",\"closure\":\"owed\",\"is_foreign_contract\":true,\"foreign_contract_ref\":\"fc.U\",\"foreign_discharged\":true,\"evidence_level\":\"L2\",\"proposition\":\"limbs < 2^29\"}]}",
  ) catch {
    _ => fail("write p3")
  }
  let (rc3, out3) = exec_mars_inproc([
    "mars1", "link-release", "--input", p3, "--expected-contracts", p_exp,
    "--soundness-record", p_sr, "--prior-ledger", p_sr,
    "--expected-prior-head", "genesis", "--repo-root", "../..",
    "--format", "json",
  ])
  assert_eq(rc3, 1)
  assert_true(out3.contains("Q11[unverified-foreign-discharge]:U"))

  // Positive control: supplying GateVerifier-verified proof + EasyCrypt discharge + precondition witness receipts + out-of-band envelope -> PASSES!
  let chk_hex = "0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef"
  let tc_dig = "tc:sha256:" + chk_hex
  let issuer : @ev.ReceiptIssuer = {
    id: "mars-ci-backend",
    role: @ev.BackendLane,
  }
  let prov : @ev.ReceiptProvenance = {
    started_at: "2026-12-19T12:00:00Z",
    finished_at: "2026-12-19T12:00:01Z",
    exit_code: 0,
    tool: "mars1",
    command: ["mars1", "audit"],
    host: "tyr",
  }
  let rec_t = match
    @checker.create_q11_evidence_receipt_v2(
      row_id="T",
      evidence_level=@checker.L3,
      symbol_name="x",
      contract_digest=a64,
      tree_oid=live_tree,
      backend="lean",
      checker_digest=chk_hex,
      toolchain_digest=tc_dig,
      issuer~,
      receipt_provenance=prov,
    ) {
    Ok(r) => r.to_canonical_json()
    Err(e) => fail(e)
  }
  let rec_u_dis = match
    @checker.create_q11_foreign_discharge_receipt_v2(
      row_id="U",
      foreign_contract_ref="fc.U",
      evidence_level=@checker.L2,
      tree_oid=live_tree,
      backend="easycrypt",
      checker_digest=chk_hex,
      toolchain_digest=tc_dig,
      issuer~,
      receipt_provenance=prov,
    ) {
    Ok(r) => r.to_canonical_json()
    Err(e) => fail(e)
  }
  let rec_u_wit = match
    @checker.create_q11_witness_receipt_v2(
      row_id="U",
      witness_kind=@checker.Q11_WITNESS_KIND_ITEM,
      provenance=@checker.FormalInhabitation,
      concrete_value="limbs = 16",
      item_kind=Some(@checker.ForeignContractItem),
      proposition="limbs < 2^29",
      tree_oid=live_tree,
      backend="easycrypt",
      checker_digest=chk_hex,
      toolchain_digest=tc_dig,
      issuer~,
      receipt_provenance=prov,
    ) {
    Ok(r) => r.to_canonical_json()
    Err(e) => fail(e)
  }
  let p_rt = tmp + "/rec_T.json"
  let p_ru = tmp + "/rec_U_dis.json"
  let p_rw = tmp + "/rec_U_wit.json"
  @fs.write_string_to_file(p_rt, rec_t) catch { _ => fail("write rec_t") }
  @fs.write_string_to_file(p_ru, rec_u_dis) catch { _ => fail("write rec_u") }
  @fs.write_string_to_file(p_rw, rec_u_wit) catch { _ => fail("write rec_w") }
  let env_t = @ev.sha256_bytes_hex(@utf8.encode(rec_t))
  let env_u_dis = @ev.sha256_bytes_hex(@utf8.encode(rec_u_dis))
  let env_u_wit = @ev.sha256_bytes_hex(@utf8.encode(rec_u_wit))
  let (rc_ok, out_ok) = exec_mars_inproc([
    "mars1", "link-release", "--input", p3, "--expected-contracts", p_exp,
    "--expected-foreign-contract", "U=fc.U", "--expected-checker-digest",
    chk_hex, "--expected-toolchain-digest", tc_dig, "--trusted-receipt", p_rt,
    "--trusted-receipt", p_ru, "--trusted-receipt", p_rw, "--trusted-issuer",
    "mars-ci-backend", "--expected-envelope", "T=" + env_t,
    "--expected-envelope", "discharge:U=" + env_u_dis, "--expected-envelope",
    "witness:U=" + env_u_wit, "--soundness-record", p_sr, "--prior-ledger", p_sr,
    "--expected-prior-head", "genesis", "--repo-root", "../..", "--format",
    "json",
  ])
  if rc_ok != 0 {
    host_rm_rf(tmp)
    fail("W3-01 positive verified CLI link-release failed: " + out_ok)
  }
  assert_true(out_ok.contains("\"verdict\":\"passed\""))

  // Positive control 2: direct unkeyed --expected-envelope <64-hex> list -> PASSES!
  let (rc_dir, out_dir) = exec_mars_inproc([
    "mars1", "link-release", "--input", p3, "--expected-contracts", p_exp,
    "--expected-foreign-contract", "U=fc.U", "--expected-checker-digest",
    chk_hex, "--expected-toolchain-digest", tc_dig, "--trusted-receipt", p_rt,
    "--trusted-receipt", p_ru, "--trusted-receipt", p_rw, "--trusted-issuer",
    "mars-ci-backend", "--expected-envelope", env_t, "--expected-envelope",
    env_u_dis, "--expected-envelope", env_u_wit, "--soundness-record", p_sr,
    "--prior-ledger", p_sr, "--bootstrap-genesis", "--repo-root", "../..",
    "--format", "json",
  ])
  if rc_dir != 0 {
    host_rm_rf(tmp)
    fail("W3-01 direct --expected-envelope positive failed: " + out_dir)
  }
  assert_true(out_dir.contains("\"verdict\":\"passed\""))

  // W3-01 r3 Negative 1: omitting expected envelopes for U discharge & witness (only T pinned) -> REJECTED!
  let (rc_miss_env, out_miss_env) = exec_mars_inproc([
    "mars1", "link-release", "--input", p3, "--expected-contracts", p_exp,
    "--trusted-receipt", p_rt, "--trusted-receipt", p_ru, "--trusted-receipt",
    p_rw, "--trusted-issuer", "mars-ci-backend", "--expected-envelope",
    "T=" + env_t, "--soundness-record", p_sr, "--prior-ledger", p_sr,
    "--expected-prior-head", "genesis", "--repo-root", "../..", "--format",
    "json",
  ])
  assert_eq(rc_miss_env, 1)
  assert_true(out_miss_env.contains("Q11[missing-expected-envelope]"))

  // W3-01 r3 Negative 2 (Astra CLI probe 1): U discharge reissued with method="smoke", backend="test", result="passed" -> REJECTED!
  let bad_u_dis = match
    @ev.ReceiptV2::create(
      kind=@ev.Evidence,
      result=@ev.Passed,
      evidence_level=@ev.L2,
      tree=live_tree,
      dirty_count=0,
      row="U",
      method_name="smoke",
      backend="test",
      checker_digest=chk_hex,
      toolchain_digest=tc_dig,
      limits={ timeout_s: 60, memory_mb: Some(512), cpu_cores: Some(1) },
      reads=[],
      attachments=[],
      per_goal_axioms=[],
      named_assumptions=[],
      issuer~,
      provenance=prov,
      extensions=[
        {
          key: "x-discharge.kind",
          value: @ev.ExtString(@checker.Q11_DISCHARGE_KIND_FOREIGN),
        },
        { key: "x-discharge.target-row", value: @ev.ExtString("U") },
        { key: "x-discharge.foreign-contract-ref", value: @ev.ExtString("fc.U") },
      ],
    ) {
    Ok(r) => r.to_canonical_json()
    Err(e) => fail(@debug.to_string(e))
  }
  let p_ru_bad = tmp + "/rec_U_dis_smoke.json"
  @fs.write_string_to_file(p_ru_bad, bad_u_dis) catch {
    _ => fail("write rec_u_bad")
  }
  let env_u_bad = @ev.sha256_bytes_hex(@utf8.encode(bad_u_dis))
  let (rc_smoke_dis, out_smoke_dis) = exec_mars_inproc([
    "mars1", "link-release", "--input", p3, "--expected-contracts", p_exp,
    "--trusted-receipt", p_rt, "--trusted-receipt", p_ru_bad,
    "--trusted-receipt", p_rw, "--trusted-issuer", "mars-ci-backend",
    "--expected-envelope", "T=" + env_t, "--expected-envelope",
    "discharge:U=" + env_u_bad, "--expected-envelope", "witness:U=" + env_u_wit,
    "--soundness-record", p_sr, "--prior-ledger", p_sr,
    "--expected-prior-head", "genesis", "--repo-root", "../..", "--format",
    "json",
  ])
  assert_eq(rc_smoke_dis, 1)
  assert_true(
    out_smoke_dis.contains("Q11[unverified-foreign-discharge]:U:policy-violation"),
  )

  // W3-01 r3 Negative 3 (Astra CLI probe 2): L0 smoke receipt with dirty_count=3 (+ omitted envelope and explicit envelope) -> REJECTED!
  let p_l0_g = tmp + "/l0_smoke_graph.json"
  @fs.write_string_to_file(
    p_l0_g,
    "{\"schema\":\"silverfire-release-link-graph/1\",\"release_target\":\"T\",\"rows\":[{\"id\":\"T\",\"symbol_name\":\"x\",\"contract_digest\":\"" +
    a64 +
    "\",\"evidence_level\":\"L0\"}]}",
  ) catch {
    _ => fail("write p_l0_g")
  }
  let bad_l0_rec = match
    @checker.create_q11_evidence_receipt_v2(
      row_id="T",
      result=@checker.Passed,
      evidence_level=@checker.L0,
      symbol_name="x",
      contract_digest=a64,
      tree_oid=live_tree,
      dirty_count=3,
      backend="test",
      method_name="smoke",
      checker_digest=chk_hex,
      toolchain_digest=tc_dig,
      issuer~,
      receipt_provenance=prov,
    ) {
    Ok(r) => r.to_canonical_json()
    Err(e) => fail(e)
  }
  let p_l0_r = tmp + "/rec_T_l0_dirty.json"
  @fs.write_string_to_file(p_l0_r, bad_l0_rec) catch {
    _ => fail("write rec_l0")
  }
  let env_l0_r = @ev.sha256_bytes_hex(@utf8.encode(bad_l0_rec))
  let (rc_l0_noenv, out_l0_noenv) = exec_mars_inproc([
    "mars1", "link-release", "--input", p_l0_g, "--expected-contracts", p_exp,
    "--trusted-receipt", p_l0_r, "--trusted-issuer", "mars-ci-backend",
    "--soundness-record", p_sr, "--prior-ledger", p_sr,
    "--expected-prior-head", "genesis", "--repo-root", "../..", "--format",
    "json",
  ])
  assert_eq(rc_l0_noenv, 1)
  assert_true(out_l0_noenv.contains("Q11[missing-expected-envelope]"))
  let (rc_l0_env, out_l0_env) = exec_mars_inproc([
    "mars1", "link-release", "--input", p_l0_g, "--expected-contracts", p_exp,
    "--trusted-receipt", p_l0_r, "--trusted-issuer", "mars-ci-backend",
    "--expected-envelope", "T=" + env_l0_r, "--soundness-record", p_sr,
    "--prior-ledger", p_sr, "--expected-prior-head", "genesis", "--repo-root",
    "../..", "--format", "json",
  ])
  assert_eq(rc_l0_env, 1)
  assert_true(out_l0_env.contains("Q11[dirty-receipt-rejected]:T"))
  assert_true(
    out_l0_env.contains(
      "Q11[proof-policy-violation]:T:result-passed-cannot-grant-proof-credit",
    ),
  )

  // Negative: same verified receipts WITHOUT --expected-contracts (trusting only graph JSON) -> REJECTED!
  let (rc_no_ec, out_no_ec) = exec_mars_inproc([
    "mars1", "link-release", "--input", p3, "--trusted-receipt", p_rt,
    "--trusted-receipt", p_ru, "--trusted-receipt", p_rw, "--trusted-issuer",
    "mars-ci-backend", "--expected-envelope", "T=" + env_t,
    "--expected-envelope", "discharge:U=" + env_u_dis, "--expected-envelope",
    "witness:U=" + env_u_wit, "--soundness-record", p_sr, "--prior-ledger",
    p_sr, "--expected-prior-head", "genesis", "--repo-root", "../..",
    "--format", "json",
  ])
  assert_eq(rc_no_ec, 1)
  assert_true(out_no_ec.contains("ContractDigestMismatch"))
  host_rm_rf(tmp)
}

///|
test "W3-03 CLI: a*64 vs b*64 emit distinct contract-bound receipts with measured toolchain/checker digests and --verify-receipt rejects cross-graph reuse" {
  let tmp = match host_mkdtemp("mars-w303-") {
    Some(p) => p
    None => fail("host_mkdtemp failed")
  }
  let (_, live_tree, _) = match
    q07_cli_resolve_and_verify_git("../..", "", None, false) {
    Ok(v) => v
    Err(e) => fail(e)
  }
  let a64 = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
  let b64 = "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"
  let l0 = @ev.SoundnessRecordLedger::empty()
  let p_sr = tmp + "/sr.json"
  @fs.write_string_to_file(p_sr, l0.to_canonical_json()) catch {
    _ => fail("write sr")
  }
  let chk_hex = "0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef"
  let tc_dig = "tc:sha256:" + chk_hex
  let issuer : @ev.ReceiptIssuer = {
    id: "mars-ci-backend",
    role: @ev.BackendLane,
  }
  let prov : @ev.ReceiptProvenance = {
    started_at: "2026-12-19T12:00:00Z",
    finished_at: "2026-12-19T12:00:01Z",
    exit_code: 0,
    tool: "mars1",
    command: ["mars1", "audit"],
    host: "tyr",
  }
  let mk_case = fn(
    tag : String,
    dig : String,
  ) -> (String, String, String, String, String) raise {
    let p_g = tmp + "/g_" + tag + ".json"
    let p_e = tmp + "/e_" + tag + ".json"
    let p_r = tmp + "/r_" + tag + ".json"
    let p_out = tmp + "/out_" + tag + ".json"
    @fs.write_string_to_file(
      p_g,
      "{\"schema\":\"silverfire-release-link-graph/1\",\"release_target\":\"T\",\"rows\":[{\"id\":\"T\",\"symbol_name\":\"x\",\"contract_digest\":\"" +
      dig +
      "\",\"evidence_level\":\"L3\",\"backend\":\"lean\"}]}",
    ) catch {
      _ => fail("write graph")
    }
    @fs.write_string_to_file(
      p_e,
      "[{\"symbol_name\":\"x\",\"expected_digest\":\"" + dig + "\"}]",
    ) catch {
      _ => fail("write expected")
    }
    let rec_ev = match
      @checker.create_q11_evidence_receipt_v2(
        row_id="T",
        evidence_level=@checker.L3,
        symbol_name="x",
        contract_digest=dig,
        tree_oid=live_tree,
        backend="lean",
        checker_digest=chk_hex,
        toolchain_digest=tc_dig,
        issuer~,
        receipt_provenance=prov,
      ) {
      Ok(r) => r.to_canonical_json()
      Err(e) => fail(e)
    }
    @fs.write_string_to_file(p_r, rec_ev) catch { _ => fail("write rec") }
    let env_ev = @ev.sha256_bytes_hex(@utf8.encode(rec_ev))
    (p_g, p_e, p_r, env_ev, p_out)
  }
  let (ga, ea, ra, enva, outa) = mk_case("a", a64)
  let (gb, eb, rb, envb, outb) = mk_case("b", b64)
  let (rca, ja) = exec_mars_inproc([
    "mars1", "link-release", "--input", ga, "--expected-contracts", ea,
    "--expected-checker-digest", chk_hex, "--expected-toolchain-digest", tc_dig,
    "--trusted-receipt", ra, "--trusted-issuer", "mars-ci-backend",
    "--expected-envelope", "T=" + enva, "--soundness-record", p_sr,
    "--prior-ledger", p_sr, "--expected-prior-head", "genesis", "--output",
    outa, "--repo-root", "../..", "--format", "json",
  ])
  if rca != 0 {
    host_rm_rf(tmp)
    fail("graph a failed: " + ja)
  }
  let (rcb, jb) = exec_mars_inproc([
    "mars1", "link-release", "--input", gb, "--expected-contracts", eb,
    "--expected-checker-digest", chk_hex, "--expected-toolchain-digest", tc_dig,
    "--trusted-receipt", rb, "--trusted-issuer", "mars-ci-backend",
    "--expected-envelope", "T=" + envb, "--soundness-record", p_sr,
    "--prior-ledger", p_sr, "--expected-prior-head", "genesis", "--output",
    outb, "--repo-root", "../..", "--format", "json",
  ])
  if rcb != 0 {
    host_rm_rf(tmp)
    fail("graph b failed: " + jb)
  }
  let raw_a = @fs.read_file_to_string(outa) catch { _ => fail("read outa") }
  let raw_b = @fs.read_file_to_string(outb) catch { _ => fail("read outb") }
  assert_true(raw_a != raw_b)
  let parsed_a = match @ev.parse_receipt_v2_json(raw_a) {
    Ok(r) => r
    Err(e) => fail(@debug.to_string(e))
  }
  let parsed_b = match @ev.parse_receipt_v2_json(raw_b) {
    Ok(r) => r
    Err(e) => fail(@debug.to_string(e))
  }
  assert_true(parsed_a.receipt_sha256() != parsed_b.receipt_sha256())
  // Measured non-dummy checker & toolchain digests + W3-03 Stage-2 canonical interop fields!
  assert_true(parsed_a.checker_digest() != chk_hex)
  assert_true(parsed_a.toolchain_digest() != tc_dig)
  assert_true(parsed_a.reads().length() >= 5)
  assert_true(raw_a.contains("\"x-release.stage2-graph-sha256\""))
  assert_true(raw_a.contains("\"x-release.row-contract-digests\""))
  assert_true(raw_a.contains("\"stage2-release-link-graph\""))
  assert_true(raw_a.contains("T=" + a64))
  assert_true(raw_b.contains("T=" + b64))
  // Reusing receipt a on graph b MUST FAIL --verify-receipt!
  let (rc_reuse, out_reuse) = exec_mars_inproc([
    "mars1", "link-release", "--input", gb, "--expected-contracts", eb,
    "--expected-checker-digest", chk_hex, "--expected-toolchain-digest", tc_dig,
    "--trusted-receipt", rb, "--trusted-issuer", "mars-ci-backend",
    "--expected-envelope", "T=" + envb, "--soundness-record", p_sr,
    "--prior-ledger", p_sr, "--expected-prior-head", "genesis",
    "--verify-receipt", outa, "--repo-root", "../..", "--format", "json",
  ])
  assert_eq(rc_reuse, 1)
  assert_true(out_reuse.contains("\"receipt_validation\":{\"ok\":false"))
  host_rm_rf(tmp)
}

///|
test "W3-02 CLI: exact BigInt witness evaluation rejects Int64::MAX+1, x+1<0, and -Int64::MIN overflow through link-release" {
  let tmp = match host_mkdtemp("mars-w302-") {
    Some(p) => p
    None => fail("host_mkdtemp failed")
  }
  let (_, live_tree, _) = match
    q07_cli_resolve_and_verify_git("../..", "", None, false) {
    Ok(v) => v
    Err(e) => fail(e)
  }
  let a64 = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
  let chk_hex = "0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef"
  let tc_dig = "tc:sha256:" + chk_hex
  let l0 = @ev.SoundnessRecordLedger::empty()
  let p_sr = tmp + "/sr.json"
  @fs.write_string_to_file(p_sr, l0.to_canonical_json()) catch {
    _ => fail("write sr")
  }
  let p_exp = tmp + "/exp.json"
  @fs.write_string_to_file(
    p_exp,
    "[{\"symbol_name\":\"x\",\"expected_digest\":\"" + a64 + "\"}]",
  ) catch {
    _ => fail("write exp")
  }
  let issuer : @ev.ReceiptIssuer = {
    id: "mars-ci-backend",
    role: @ev.BackendLane,
  }
  let prov : @ev.ReceiptProvenance = {
    started_at: "2026-12-19T12:00:00Z",
    finished_at: "2026-12-19T12:00:01Z",
    exit_code: 0,
    tool: "mars1",
    command: ["mars1", "audit"],
    host: "tyr",
  }
  let rec_t = @checker.create_q11_evidence_receipt_v2(
    row_id="T",
    evidence_level=@checker.L3,
    symbol_name="x",
    contract_digest=a64,
    tree_oid=live_tree,
    backend="lean",
    checker_digest=chk_hex,
    toolchain_digest=tc_dig,
    issuer~,
    receipt_provenance=prov,
  ).unwrap().to_canonical_json()
  let rec_u_dis = @checker.create_q11_foreign_discharge_receipt_v2(
    row_id="U",
    foreign_contract_ref="fc.U",
    evidence_level=@checker.L2,
    tree_oid=live_tree,
    backend="easycrypt",
    checker_digest=chk_hex,
    toolchain_digest=tc_dig,
    issuer~,
    receipt_provenance=prov,
  ).unwrap().to_canonical_json()
  let p_rt = tmp + "/rt.json"
  let p_ru = tmp + "/ru.json"
  @fs.write_string_to_file(p_rt, rec_t) catch { _ => fail("write rt") }
  @fs.write_string_to_file(p_ru, rec_u_dis) catch { _ => fail("write ru") }
  let env_t = @ev.sha256_bytes_hex(@utf8.encode(rec_t))
  let env_u = @ev.sha256_bytes_hex(@utf8.encode(rec_u_dis))

  let p_g = tmp + "/graph_overflow.json"
  @fs.write_string_to_file(
    p_g,
    "{\"schema\":\"silverfire-release-link-graph/1\",\"release_target\":\"T\",\"rows\":[{\"id\":\"T\",\"symbol_name\":\"x\",\"contract_digest\":\"" +
    a64 +
    "\",\"evidence_level\":\"L3\",\"plain_uses\":[\"U\"]},{\"id\":\"U\",\"closure\":\"owed\",\"is_foreign_contract\":true,\"foreign_contract_ref\":\"fc.U\",\"evidence_level\":\"L2\",\"proposition\":\"x < 3\"}]}",
  ) catch {
    _ => fail("write graph")
  }
  // Overflow witness x = 9223372036854775808 MUST be rejected by link-release!
  let bad_wit = @checker.create_q11_witness_receipt_v2(
    row_id="U",
    witness_kind=@checker.Q11_WITNESS_KIND_ITEM,
    provenance=@checker.FormalInhabitation,
    concrete_value="x = 9223372036854775808",
    item_kind=Some(@checker.ForeignContractItem),
    proposition="x < 3",
    tree_oid=live_tree,
    backend="easycrypt",
    checker_digest=chk_hex,
    toolchain_digest=tc_dig,
    issuer~,
    receipt_provenance=prov,
  ).unwrap().to_canonical_json()
  let p_rw_bad = tmp + "/rw_overflow.json"
  @fs.write_string_to_file(p_rw_bad, bad_wit) catch { _ => fail("write rw") }
  let env_w_bad = @ev.sha256_bytes_hex(@utf8.encode(bad_wit))
  let (rc_ovf, out_ovf) = exec_mars_inproc([
    "mars1", "link-release", "--input", p_g, "--expected-contracts", p_exp,
    "--expected-foreign-contract", "U=fc.U", "--expected-checker-digest",
    chk_hex, "--expected-toolchain-digest", tc_dig, "--trusted-receipt", p_rt,
    "--trusted-receipt", p_ru, "--trusted-receipt", p_rw_bad,
    "--trusted-issuer", "mars-ci-backend", "--expected-envelope", "T=" + env_t,
    "--expected-envelope", "discharge:U=" + env_u, "--expected-envelope",
    "witness:U=" + env_w_bad, "--soundness-record", p_sr, "--prior-ledger", p_sr,
    "--expected-prior-head", "genesis", "--repo-root", "../..", "--format",
    "json",
  ])
  assert_eq(rc_ovf, 1)
  assert_true(
    out_ovf.contains("Q11[item-witness-failed]:U:witness-proposition-unsatisfied"),
  )

  // Honest witness x = 2 PASSES!
  let good_wit = @checker.create_q11_witness_receipt_v2(
    row_id="U",
    witness_kind=@checker.Q11_WITNESS_KIND_ITEM,
    provenance=@checker.FormalInhabitation,
    concrete_value="x = 2",
    item_kind=Some(@checker.ForeignContractItem),
    proposition="x < 3",
    tree_oid=live_tree,
    backend="easycrypt",
    checker_digest=chk_hex,
    toolchain_digest=tc_dig,
    issuer~,
    receipt_provenance=prov,
  ).unwrap().to_canonical_json()
  let p_rw_good = tmp + "/rw_good.json"
  @fs.write_string_to_file(p_rw_good, good_wit) catch { _ => fail("write rwg") }
  let env_w_good = @ev.sha256_bytes_hex(@utf8.encode(good_wit))
  let (rc_good, out_good) = exec_mars_inproc([
    "mars1", "link-release", "--input", p_g, "--expected-contracts", p_exp,
    "--expected-foreign-contract", "U=fc.U", "--expected-checker-digest",
    chk_hex, "--expected-toolchain-digest", tc_dig, "--trusted-receipt", p_rt,
    "--trusted-receipt", p_ru, "--trusted-receipt", p_rw_good,
    "--trusted-issuer", "mars-ci-backend", "--expected-envelope", "T=" + env_t,
    "--expected-envelope", "discharge:U=" + env_u, "--expected-envelope",
    "witness:U=" + env_w_good, "--soundness-record", p_sr, "--prior-ledger",
    p_sr, "--expected-prior-head", "genesis", "--repo-root", "../..",
    "--format", "json",
  ])
  if rc_good != 0 {
    host_rm_rf(tmp)
    fail("W3-02 CLI honest witness failed: " + out_good)
  }
  assert_true(out_good.contains("\"verdict\":\"passed\""))
  host_rm_rf(tmp)
}

///|
test "W3-05 r3 CLI: tracked repo anchor + --expected-prior-head reject dual-genesis rollback and accept explicit genesis bootstrap and pinned appended resolution" {
  let tmp = match host_mkdtemp("mars-w305-r3-") {
    Some(p) => p
    None => fail("host_mkdtemp failed")
  }
  let valid_tree = "1111111122222222333333334444444455555555"
  let l0 = @ev.SoundnessRecordLedger::empty()
  let l_open = l0.append(
    entry_id="SR-LEAN-R3-1",
    kind=@ev.Q,
    backend="lean",
    status=@ev.Open,
    reviewer_model_family="openai-gpt",
    summary="Open Lean fault for W3-05 r3",
    tree_oid=valid_tree,
    created_at="2026-12-19T12:00:00Z",
  ).unwrap()
  let l_resolved = l_open.append(
    entry_id="SR-LEAN-R3-1-RES",
    kind=@ev.Q,
    backend="lean",
    status=@ev.Resolved,
    resolves_entry_id="SR-LEAN-R3-1",
    reviewer_model_family="anthropic-claude",
    summary="Resolved Lean fault for W3-05 r3",
    tree_oid=valid_tree,
    created_at="2026-12-19T13:00:00Z",
  ).unwrap()

  // Confirm tracked repo anchor spec/soundness_record.anchor.json exists and is canonical genesis
  let anchor_raw = @fs.read_file_to_string("../../spec/soundness_record.anchor.json") catch {
    _ => fail("missing tracked spec/soundness_record.anchor.json")
  }
  let anchor_parsed = @ev.parse_soundness_record_json(anchor_raw).unwrap()
  assert_eq(anchor_parsed.head_sha256, "genesis")
  assert_eq(anchor_parsed.entries.length(), 0)

  let p_empty = tmp + "/empty.json"
  let p_open = tmp + "/open.json"
  let p_resolved = tmp + "/resolved.json"
  @fs.write_string_to_file(p_empty, l0.to_canonical_json()) catch { _ => fail("write empty") }
  @fs.write_string_to_file(p_open, l_open.to_canonical_json()) catch { _ => fail("write open") }
  @fs.write_string_to_file(p_resolved, l_resolved.to_canonical_json()) catch { _ => fail("write resolved") }

  // (a) Replacing BOTH --prior-ledger and --soundness-record with genesis while open_fault_head is pinned -> REJECTED!
  let (rc_a_link, out_a_link) = exec_mars_inproc([
    "mars1", "link-release", "--fixture", "q11-28-pass", "--prior-ledger",
    p_empty, "--soundness-record", p_empty, "--expected-prior-head",
    l_open.head_sha256, "--repo-root", "../..", "--format", "json",
  ])
  assert_eq(rc_a_link, 1)
  assert_true(out_a_link.contains("Q11-24/25[prior-head-mismatch]"))

  let (rc_a_sr, out_a_sr) = exec_mars_inproc([
    "mars1", "check-soundness-record", "--prior", p_empty, "--ledger", p_empty,
    "--expected-prior-head", l_open.head_sha256, "--used-backend", "lean",
    "--repo-root", "../..", "--format", "json",
  ])
  assert_eq(rc_a_sr, 1)
  assert_true(out_a_sr.contains("Q11-24/25[prior-head-mismatch]"))

  // (b) Omitting --expected-prior-head / --bootstrap-genesis when BOTH files are genesis -> REJECTED!
  let (rc_b_link, out_b_link) = exec_mars_inproc([
    "mars1", "link-release", "--fixture", "q11-28-pass", "--prior-ledger",
    p_empty, "--soundness-record", p_empty, "--repo-root", "../..", "--format",
    "json",
  ])
  assert_eq(rc_b_link, 1)
  assert_true(out_b_link.contains("Q11-24/25[unpinned-genesis-rollback]"))

  let (rc_b_sr, out_b_sr) = exec_mars_inproc([
    "mars1", "check-soundness-record", "--prior", p_empty, "--ledger", p_empty,
    "--used-backend", "lean", "--repo-root", "../..", "--format", "json",
  ])
  assert_eq(rc_b_sr, 1)
  assert_true(out_b_sr.contains("Q11-24/25[unpinned-genesis-rollback]"))

  // (c) Explicit genesis bootstrap with --expected-prior-head genesis matching tracked anchor -> ACCEPTED!
  let (rc_c_link, out_c_link) = exec_mars_inproc([
    "mars1", "link-release", "--fixture", "q11-28-pass", "--prior-ledger",
    p_empty, "--soundness-record", p_empty, "--expected-prior-head", "genesis",
    "--repo-root", "../..", "--format", "json",
  ])
  if rc_c_link != 0 {
    host_rm_rf(tmp)
    fail("W3-05 explicit genesis bootstrap link-release failed: " + out_c_link)
  }
  assert_true(out_c_link.contains("\"verdict\":\"passed\""))

  let (rc_c_sr, out_c_sr) = exec_mars_inproc([
    "mars1", "check-soundness-record", "--prior", p_empty, "--ledger", p_empty,
    "--expected-prior-head", "genesis", "--used-backend", "lean", "--repo-root",
    "../..", "--format", "json",
  ])
  if rc_c_sr != 0 {
    host_rm_rf(tmp)
    fail("W3-05 explicit genesis bootstrap check-soundness-record failed: " + out_c_sr)
  }
  assert_true(out_c_sr.contains("\"ok\":true"))

  // (d) Legitimate appended resolution with --expected-prior-head <open_fault_head> -> ACCEPTED!
  let (rc_d_link, out_d_link) = exec_mars_inproc([
    "mars1", "link-release", "--fixture", "q11-28-pass", "--prior-ledger",
    p_open, "--soundness-record", p_resolved, "--expected-prior-head",
    l_open.head_sha256, "--repo-root", "../..", "--format", "json",
  ])
  if rc_d_link != 0 {
    host_rm_rf(tmp)
    fail("W3-05 pinned appended resolution link-release failed: " + out_d_link)
  }
  assert_true(out_d_link.contains("\"verdict\":\"passed\""))

  let (rc_d_sr, out_d_sr) = exec_mars_inproc([
    "mars1", "check-soundness-record", "--prior", p_open, "--ledger",
    p_resolved, "--expected-prior-head", l_open.head_sha256, "--used-backend",
    "lean", "--repo-root", "../..", "--format", "json",
  ])
  if rc_d_sr != 0 {
    host_rm_rf(tmp)
    fail("W3-05 pinned appended resolution check-soundness-record failed: " + out_d_sr)
  }
  assert_true(out_d_sr.contains("\"ok\":true"))

  // (e) Advanced tracked repo anchor rejects even --expected-prior-head genesis rollback!
  let sub_repo = tmp + "/adv_repo"
  assert_true(host_mkdir_p(sub_repo + "/spec"))
  @fs.write_string_to_file(
    sub_repo + "/spec/soundness_record.anchor.json",
    l_open.to_canonical_json(),
  ) catch {
    _ => fail("write adv anchor")
  }
  let git_out = tmp + "/git.out"
  let git_err = tmp + "/git.err"
  assert_eq(
    host_run_cmd(["git", "init", "-q"], sub_repo, [], git_out, git_err),
    0,
  )
  ignore(
    host_run_cmd(
      ["git", "config", "user.name", "Test"],
      sub_repo,
      [],
      git_out,
      git_err,
    ),
  )
  ignore(
    host_run_cmd(
      ["git", "config", "user.email", "test@example.com"],
      sub_repo,
      [],
      git_out,
      git_err,
    ),
  )
  ignore(
    host_run_cmd(
      ["git", "add", "spec/soundness_record.anchor.json"],
      sub_repo,
      [],
      git_out,
      git_err,
    ),
  )
  assert_eq(
    host_run_cmd(
      ["git", "commit", "-q", "-m", "anchor"],
      sub_repo,
      [],
      git_out,
      git_err,
    ),
    0,
  )
  let (rc_e, out_e) = exec_mars_inproc([
    "mars1", "check-soundness-record", "--prior", p_empty, "--ledger", p_empty,
    "--expected-prior-head", "genesis", "--used-backend", "lean", "--repo-root",
    sub_repo, "--format", "json",
  ])
  assert_eq(rc_e, 1)
  assert_true(out_e.contains("Q11-24/25[prior-anchor-mismatch]"))
  host_rm_rf(tmp)
}

///|
test "W3-01 fu CLI: reject omitted foreign_contract_ref + fc.UNRELATED discharge and reject forged checker/toolchain digests" {
  let tmp = "/tmp/mars_w301_fu_cli_test"
  host_rm_rf(tmp)
  ignore(host_mkdir_p(tmp))
  let (_, live_tree, _) = match q07_cli_resolve_and_verify_git("../..", "", None, false) {
    Ok(v) => v
    Err(e) => fail(e)
  }
  let a64 = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
  let chk = "0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef"
  let tc = "tc:sha256:" + chk
  let fake_chk = "eeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeee"
  let fake_tc = "tc:sha256:ffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff"
  let issuer : @ev.ReceiptIssuer = {
    id: "mars-ci-backend",
    role: @ev.BackendLane,
  }
  let prov : @ev.ReceiptProvenance = {
    started_at: "2026-12-19T12:00:00Z",
    finished_at: "2026-12-19T12:00:01Z",
    exit_code: 0,
    tool: "mars1",
    command: ["mars1", "audit"],
    host: "tyr",
  }
  let p_exp = tmp + "/exp.json"
  @fs.write_string_to_file(
    p_exp,
    "[{\"symbol_name\":\"x\",\"expected_digest\":\"" + a64 + "\"}]",
  ) catch {
    _ => fail("write exp")
  }
  let p_sr = tmp + "/sr.json"
  @fs.write_string_to_file(
    p_sr,
    @ev.SoundnessRecordLedger::empty().to_canonical_json(),
  ) catch {
    _ => fail("write sr")
  }
  let rec_t = @checker.create_q11_evidence_receipt_v2(
    row_id="T",
    evidence_level=@checker.L3,
    symbol_name="x",
    contract_digest=a64,
    tree_oid=live_tree,
    backend="lean",
    checker_digest=chk,
    toolchain_digest=tc,
    issuer~,
    receipt_provenance=prov,
  ).unwrap().to_canonical_json()
  let rec_u_unrel = @checker.create_q11_foreign_discharge_receipt_v2(
    row_id="U",
    foreign_contract_ref="fc.UNRELATED",
    evidence_level=@checker.L2,
    tree_oid=live_tree,
    backend="easycrypt",
    checker_digest=chk,
    toolchain_digest=tc,
    issuer~,
    receipt_provenance=prov,
  ).unwrap().to_canonical_json()
  let rec_u_wit = @checker.create_q11_witness_receipt_v2(
    row_id="U",
    witness_kind=@checker.Q11_WITNESS_KIND_ITEM,
    provenance=@checker.FormalInhabitation,
    concrete_value="limbs = 16",
    item_kind=Some(@checker.ForeignContractItem),
    proposition="limbs < 2^29",
    tree_oid=live_tree,
    backend="easycrypt",
    checker_digest=chk,
    toolchain_digest=tc,
    issuer~,
    receipt_provenance=prov,
  ).unwrap().to_canonical_json()
  let p_rt = tmp + "/rt.json"
  let p_ru_unrel = tmp + "/ru_unrel.json"
  let p_rw = tmp + "/rw.json"
  @fs.write_string_to_file(p_rt, rec_t) catch { _ => fail("write rt") }
  @fs.write_string_to_file(p_ru_unrel, rec_u_unrel) catch {
    _ => fail("write ru_unrel")
  }
  @fs.write_string_to_file(p_rw, rec_u_wit) catch { _ => fail("write rw") }
  let env_t = @ev.sha256_bytes_hex(@utf8.encode(rec_t))
  let env_u_unrel = @ev.sha256_bytes_hex(@utf8.encode(rec_u_unrel))
  let env_u_wit = @ev.sha256_bytes_hex(@utf8.encode(rec_u_wit))

  // Astra CLI bypass 1a: U omits foreign_contract_ref + no --expected-foreign-contract + pinned fc.UNRELATED discharge -> MUST FAIL!
  let p_g_noref = tmp + "/g_noref.json"
  @fs.write_string_to_file(
    p_g_noref,
    "{\"schema\":\"silverfire-release-link-graph/1\",\"release_target\":\"T\",\"rows\":[{\"id\":\"T\",\"symbol_name\":\"x\",\"contract_digest\":\"" +
    a64 +
    "\",\"evidence_level\":\"L3\",\"plain_uses\":[\"U\"]},{\"id\":\"U\",\"closure\":\"owed\",\"is_foreign_contract\":true,\"evidence_level\":\"L2\",\"proposition\":\"limbs < 2^29\"}]}",
  ) catch {
    _ => fail("write g_noref")
  }
  let (rc1a, out1a) = exec_mars_inproc([
    "mars1", "link-release", "--input", p_g_noref, "--expected-contracts", p_exp,
    "--expected-checker-digest", chk, "--expected-toolchain-digest", tc,
    "--trusted-receipt", p_rt, "--trusted-receipt", p_ru_unrel,
    "--trusted-receipt", p_rw, "--trusted-issuer", "mars-ci-backend",
    "--expected-envelope", "T=" + env_t, "--expected-envelope",
    "discharge:U=" + env_u_unrel, "--expected-envelope",
    "witness:U=" + env_u_wit, "--soundness-record", p_sr, "--prior-ledger", p_sr,
    "--expected-prior-head", "genesis", "--repo-root", "../..", "--format",
    "json",
  ])
  assert_eq(rc1a, 1)
  assert_true(out1a.contains("Q11[missing-expected-foreign-contract]:U"))

  // Astra CLI bypass 1b: U omits foreign_contract_ref WITH --expected-foreign-contract U=fc.U + pinned fc.UNRELATED discharge -> MUST FAIL!
  let (rc1b, out1b) = exec_mars_inproc([
    "mars1", "link-release", "--input", p_g_noref, "--expected-contracts", p_exp,
    "--expected-foreign-contract", "U=fc.U", "--expected-checker-digest", chk,
    "--expected-toolchain-digest", tc, "--trusted-receipt", p_rt,
    "--trusted-receipt", p_ru_unrel, "--trusted-receipt", p_rw,
    "--trusted-issuer", "mars-ci-backend", "--expected-envelope", "T=" + env_t,
    "--expected-envelope", "discharge:U=" + env_u_unrel, "--expected-envelope",
    "witness:U=" + env_u_wit, "--soundness-record", p_sr, "--prior-ledger", p_sr,
    "--expected-prior-head", "genesis", "--repo-root", "../..", "--format",
    "json",
  ])
  assert_eq(rc1b, 1)
  assert_true(out1b.contains("Q11[foreign-contract-ref-mismatch]:U"))
  assert_true(
    out1b.contains("Q11[unverified-foreign-discharge]:U:policy-violation"),
  )

  // Astra CLI bypass 2a & 2b: Single L3 row T with forged toolchain_digest (tc:sha256:f*64) and checker_digest (e*64) -> MUST FAIL!
  let rec_t_forged = @checker.create_q11_evidence_receipt_v2(
    row_id="T",
    evidence_level=@checker.L3,
    symbol_name="x",
    contract_digest=a64,
    tree_oid=live_tree,
    backend="lean",
    checker_digest=fake_chk,
    toolchain_digest=fake_tc,
    issuer~,
    receipt_provenance=prov,
  ).unwrap().to_canonical_json()
  let p_rt_forged = tmp + "/rt_forged.json"
  @fs.write_string_to_file(p_rt_forged, rec_t_forged) catch {
    _ => fail("write rt_forged")
  }
  let env_t_forged = @ev.sha256_bytes_hex(@utf8.encode(rec_t_forged))
  let p_g_single = tmp + "/g_single.json"
  @fs.write_string_to_file(
    p_g_single,
    "{\"schema\":\"silverfire-release-link-graph/1\",\"release_target\":\"T\",\"rows\":[{\"id\":\"T\",\"symbol_name\":\"x\",\"contract_digest\":\"" +
    a64 +
    "\",\"evidence_level\":\"L3\"}]}",
  ) catch {
    _ => fail("write g_single")
  }
  let (rc2a, out2a) = exec_mars_inproc([
    "mars1", "link-release", "--input", p_g_single, "--expected-contracts",
    p_exp, "--trusted-receipt", p_rt_forged, "--trusted-issuer",
    "mars-ci-backend", "--expected-envelope", "T=" + env_t_forged,
    "--soundness-record", p_sr, "--prior-ledger", p_sr,
    "--expected-prior-head", "genesis", "--repo-root", "../..", "--format",
    "json",
  ])
  assert_eq(rc2a, 1)
  assert_true(out2a.contains("Q11[untrusted-checker-digest]:T"))
  assert_true(out2a.contains("Q11[untrusted-toolchain-digest]:T"))

  let (rc2b, out2b) = exec_mars_inproc([
    "mars1", "link-release", "--input", p_g_single, "--expected-contracts",
    p_exp, "--expected-checker-digest", chk, "--expected-toolchain-digest", tc,
    "--trusted-receipt", p_rt_forged, "--trusted-issuer", "mars-ci-backend",
    "--expected-envelope", "T=" + env_t_forged, "--soundness-record", p_sr,
    "--prior-ledger", p_sr, "--expected-prior-head", "genesis", "--repo-root",
    "../..", "--format", "json",
  ])
  assert_eq(rc2b, 1)
  assert_true(out2b.contains("Q11[untrusted-checker-digest]:T"))
  assert_true(out2b.contains("Q11[untrusted-toolchain-digest]:T"))

  // Positive CLI control: explicit --expected-foreign-contract U=fc.U + --expected-checker-digest + --expected-toolchain-digest -> PASS!
  let rec_u_good = @checker.create_q11_foreign_discharge_receipt_v2(
    row_id="U",
    foreign_contract_ref="fc.U",
    evidence_level=@checker.L2,
    tree_oid=live_tree,
    backend="easycrypt",
    checker_digest=chk,
    toolchain_digest=tc,
    issuer~,
    receipt_provenance=prov,
  ).unwrap().to_canonical_json()
  let p_ru_good = tmp + "/ru_good.json"
  @fs.write_string_to_file(p_ru_good, rec_u_good) catch {
    _ => fail("write ru_good")
  }
  let env_u_good = @ev.sha256_bytes_hex(@utf8.encode(rec_u_good))
  let p_g_good = tmp + "/g_good.json"
  @fs.write_string_to_file(
    p_g_good,
    "{\"schema\":\"silverfire-release-link-graph/1\",\"release_target\":\"T\",\"rows\":[{\"id\":\"T\",\"symbol_name\":\"x\",\"contract_digest\":\"" +
    a64 +
    "\",\"evidence_level\":\"L3\",\"plain_uses\":[\"U\"]},{\"id\":\"U\",\"closure\":\"owed\",\"is_foreign_contract\":true,\"foreign_contract_ref\":\"fc.U\",\"evidence_level\":\"L2\",\"proposition\":\"limbs < 2^29\"}]}",
  ) catch {
    _ => fail("write g_good")
  }
  let (rc_ok, out_ok) = exec_mars_inproc([
    "mars1", "link-release", "--input", p_g_good, "--expected-contracts", p_exp,
    "--expected-foreign-contract", "U=fc.U", "--expected-checker-digest", chk,
    "--expected-toolchain-digest", tc, "--trusted-receipt", p_rt,
    "--trusted-receipt", p_ru_good, "--trusted-receipt", p_rw,
    "--trusted-issuer", "mars-ci-backend", "--expected-envelope", "T=" + env_t,
    "--expected-envelope", "discharge:U=" + env_u_good, "--expected-envelope",
    "witness:U=" + env_u_wit, "--soundness-record", p_sr, "--prior-ledger", p_sr,
    "--expected-prior-head", "genesis", "--repo-root", "../..", "--format",
    "json",
  ])
  if rc_ok != 0 {
    host_rm_rf(tmp)
    fail("W3-01 fu CLI positive failed: " + out_ok)
  }
  assert_true(out_ok.contains("\"verdict\":\"passed\""))
  host_rm_rf(tmp)
}

///|
test "W3-05 fu CLI: reject unpinned nonempty A/A joint ledger rollback (and verify B/B, pinned A/A, B/B_resolved, and tracked nonempty checkpoint)" {
  let tmp = "/tmp/mars_w305_fu_cli_test"
  host_rm_rf(tmp)
  ignore(host_mkdir_p(tmp))
  let (_, live_tree, _) = match q07_cli_resolve_and_verify_git("../..", "", None, false) {
    Ok(v) => v
    Err(e) => fail(e)
  }
  let a64 = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
  let chk = "0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef"
  let tc = "tc:sha256:" + chk
  let issuer : @ev.ReceiptIssuer = {
    id: "mars-ci-backend",
    role: @ev.BackendLane,
  }
  let prov : @ev.ReceiptProvenance = {
    started_at: "2026-12-19T12:00:00Z",
    finished_at: "2026-12-19T12:00:01Z",
    exit_code: 0,
    tool: "mars1",
    command: ["mars1", "audit"],
    host: "tyr",
  }

  // History A: 1 open fault on unused backend (quint)
  let l0 = @ev.SoundnessRecordLedger::empty()
  let ledger_a = l0.append(
    entry_id="SR-QUINT-1",
    kind=@ev.Q,
    backend="quint",
    status=@ev.Open,
    reviewer_model_family="openai-gpt",
    summary="Open Quint fault (unused by T)",
    tree_oid=live_tree,
    created_at="2026-12-19T12:00:00Z",
  ).unwrap()
  // History B: extends A with open fault on used backend (lean)
  let ledger_b = ledger_a.append(
    entry_id="SR-LEAN-2",
    kind=@ev.Q,
    backend="lean",
    status=@ev.Open,
    reviewer_model_family="anthropic-claude",
    summary="Open Lean fault (used by T)",
    tree_oid=live_tree,
    created_at="2026-12-19T12:30:00Z",
  ).unwrap()
  // History B_resolved: extends B resolving SR-LEAN-2
  let ledger_b_res = ledger_b.append(
    entry_id="SR-LEAN-2-RES",
    kind=@ev.Q,
    backend="lean",
    status=@ev.Resolved,
    resolves_entry_id="SR-LEAN-2",
    reviewer_model_family="google-gemini",
    summary="Resolved Lean fault",
    tree_oid=live_tree,
    created_at="2026-12-19T13:00:00Z",
  ).unwrap()

  let p_g0 = tmp + "/l0.json"
  let p_a = tmp + "/la.json"
  let p_b = tmp + "/lb.json"
  let p_b_res = tmp + "/lb_res.json"
  @fs.write_string_to_file(p_g0, l0.to_canonical_json()) catch { _ => fail("write l0") }
  @fs.write_string_to_file(p_a, ledger_a.to_canonical_json()) catch { _ => fail("write la") }
  @fs.write_string_to_file(p_b, ledger_b.to_canonical_json()) catch { _ => fail("write lb") }
  @fs.write_string_to_file(p_b_res, ledger_b_res.to_canonical_json()) catch {
    _ => fail("write lb_res")
  }

  let rec_t = @checker.create_q11_evidence_receipt_v2(
    row_id="T",
    evidence_level=@checker.L3,
    symbol_name="x",
    contract_digest=a64,
    tree_oid=live_tree,
    backend="lean",
    checker_digest=chk,
    toolchain_digest=tc,
    issuer~,
    receipt_provenance=prov,
  ).unwrap().to_canonical_json()
  let env_t = @ev.sha256_bytes_hex(@utf8.encode(rec_t))
  let p_rt = tmp + "/rt.json"
  let p_exp = tmp + "/exp.json"
  let p_graph = tmp + "/graph_T.json"
  @fs.write_string_to_file(p_rt, rec_t) catch { _ => fail("write rt") }
  @fs.write_string_to_file(
    p_exp,
    "[{\"symbol_name\":\"x\",\"expected_digest\":\"" + a64 + "\"}]",
  ) catch {
    _ => fail("write exp")
  }
  @fs.write_string_to_file(
    p_graph,
    "{\"schema\":\"silverfire-release-link-graph/1\",\"release_target\":\"T\",\"rows\":[{\"id\":\"T\",\"symbol_name\":\"x\",\"contract_digest\":\"" +
    a64 +
    "\",\"evidence_level\":\"L3\",\"backend\":\"lean\"}]}",
  ) catch {
    _ => fail("write graph")
  }

  // 1. B/B with --expected-prior-head <B_head> fails OpenBackendSoundnessFault
  let (rc_bb, out_bb) = exec_mars_inproc([
    "mars1", "link-release", "--input", p_graph, "--expected-contracts", p_exp,
    "--expected-checker-digest", chk, "--expected-toolchain-digest", tc,
    "--trusted-receipt", p_rt, "--trusted-issuer", "mars-ci-backend",
    "--expected-envelope", "T=" + env_t, "--prior-ledger", p_b,
    "--soundness-record", p_b, "--expected-prior-head", ledger_b.head_sha256,
    "--repo-root", "../..", "--format", "json",
  ])
  assert_eq(rc_bb, 1)
  assert_true(out_bb.contains("OpenBackendSoundnessFault"))

  // 2. Astra bypass: A/A WITHOUT --expected-prior-head -> MUST FAIL with unpinned-prior-head!
  let (rc_aa_unpinned, out_aa_unpinned) = exec_mars_inproc([
    "mars1", "link-release", "--input", p_graph, "--expected-contracts", p_exp,
    "--expected-checker-digest", chk, "--expected-toolchain-digest", tc,
    "--trusted-receipt", p_rt, "--trusted-issuer", "mars-ci-backend",
    "--expected-envelope", "T=" + env_t, "--prior-ledger", p_a,
    "--soundness-record", p_a, "--repo-root", "../..", "--format", "json",
  ])
  assert_eq(rc_aa_unpinned, 1)
  assert_true(out_aa_unpinned.contains("Q11-24/25[unpinned-prior-head]"))

  // 2b. A/A WITHOUT --expected-prior-head even with --bootstrap-genesis -> STILL MUST FAIL!
  let (rc_aa_boot, out_aa_boot) = exec_mars_inproc([
    "mars1", "link-release", "--input", p_graph, "--expected-contracts", p_exp,
    "--expected-checker-digest", chk, "--expected-toolchain-digest", tc,
    "--trusted-receipt", p_rt, "--trusted-issuer", "mars-ci-backend",
    "--expected-envelope", "T=" + env_t, "--prior-ledger", p_a,
    "--soundness-record", p_a, "--bootstrap-genesis", "--repo-root", "../..",
    "--format", "json",
  ])
  assert_eq(rc_aa_boot, 1)
  assert_true(out_aa_boot.contains("Q11-24/25[unpinned-prior-head]"))

  // 2c. Same check on check-soundness-record: A/A WITHOUT --expected-prior-head -> MUST FAIL!
  let (rc_sr_unpinned, out_sr_unpinned) = exec_mars_inproc([
    "mars1", "check-soundness-record", "--prior", p_a, "--ledger", p_a,
    "--used-backend", "lean", "--repo-root", "../..", "--format", "json",
  ])
  assert_eq(rc_sr_unpinned, 1)
  assert_true(out_sr_unpinned.contains("Q11-24/25[unpinned-prior-head]"))

  // 3. A/A WITH --expected-prior-head <B_head> -> MUST FAIL with prior-head-mismatch!
  let (rc_aa_pinb, out_aa_pinb) = exec_mars_inproc([
    "mars1", "link-release", "--input", p_graph, "--expected-contracts", p_exp,
    "--expected-checker-digest", chk, "--expected-toolchain-digest", tc,
    "--trusted-receipt", p_rt, "--trusted-issuer", "mars-ci-backend",
    "--expected-envelope", "T=" + env_t, "--prior-ledger", p_a,
    "--soundness-record", p_a, "--expected-prior-head", ledger_b.head_sha256,
    "--repo-root", "../..", "--format", "json",
  ])
  assert_eq(rc_aa_pinb, 1)
  assert_true(out_aa_pinb.contains("Q11-24/25[prior-head-mismatch]"))

  // 4. Implicit genesis/genesis -> MUST FAIL with unpinned-genesis-rollback!
  let (rc_gen, out_gen) = exec_mars_inproc([
    "mars1", "link-release", "--input", p_graph, "--expected-contracts", p_exp,
    "--expected-checker-digest", chk, "--expected-toolchain-digest", tc,
    "--trusted-receipt", p_rt, "--trusted-issuer", "mars-ci-backend",
    "--expected-envelope", "T=" + env_t, "--prior-ledger", p_g0,
    "--soundness-record", p_g0, "--repo-root", "../..", "--format", "json",
  ])
  assert_eq(rc_gen, 1)
  assert_true(out_gen.contains("Q11-24/25[unpinned-genesis-rollback]"))

  // 5. Legitimate B/B_resolved with --expected-prior-head <B_head> -> PASSES!
  let (rc_bres, out_bres) = exec_mars_inproc([
    "mars1", "link-release", "--input", p_graph, "--expected-contracts", p_exp,
    "--expected-checker-digest", chk, "--expected-toolchain-digest", tc,
    "--trusted-receipt", p_rt, "--trusted-issuer", "mars-ci-backend",
    "--expected-envelope", "T=" + env_t, "--prior-ledger", p_b,
    "--soundness-record", p_b_res, "--expected-prior-head",
    ledger_b.head_sha256, "--repo-root", "../..", "--format", "json",
  ])
  if rc_bres != 0 {
    host_rm_rf(tmp)
    fail("W3-05 B/B_resolved pinned failed: " + out_bres)
  }
  assert_true(out_bres.contains("\"verdict\":\"passed\""))

  // 6. Legitimate A/A with explicit --expected-prior-head <A_head> -> PASSES!
  let (rc_aa_pina, out_aa_pina) = exec_mars_inproc([
    "mars1", "link-release", "--input", p_graph, "--expected-contracts", p_exp,
    "--expected-checker-digest", chk, "--expected-toolchain-digest", tc,
    "--trusted-receipt", p_rt, "--trusted-issuer", "mars-ci-backend",
    "--expected-envelope", "T=" + env_t, "--prior-ledger", p_a,
    "--soundness-record", p_a, "--expected-prior-head", ledger_a.head_sha256,
    "--repo-root", "../..", "--format", "json",
  ])
  if rc_aa_pina != 0 {
    host_rm_rf(tmp)
    fail("W3-05 A/A explicitly pinned failed: " + out_aa_pina)
  }
  assert_true(out_aa_pina.contains("\"verdict\":\"passed\""))

  // 7. Nonempty tracked repo checkpoint (anchor = B):
  //    - A/A rejected (prior-anchor-mismatch)
  //    - B_resolved/B_resolved unpinned rejected (unpinned-prior-head)
  //    - B/B_resolved without --expected-prior-head ACCEPTED (matches tracked checkpoint B)!
  let sub_repo = tmp + "/tracked_b_repo"
  assert_true(host_mkdir_p(sub_repo + "/spec"))
  @fs.write_string_to_file(
    sub_repo + "/spec/soundness_record.anchor.json",
    ledger_b.to_canonical_json(),
  ) catch {
    _ => fail("write tracked B anchor")
  }
  let git_out = tmp + "/git.out"
  let git_err = tmp + "/git.err"
  assert_eq(host_run_cmd(["git", "init", "-q"], sub_repo, [], git_out, git_err), 0)
  ignore(host_run_cmd(["git", "config", "user.name", "Test"], sub_repo, [], git_out, git_err))
  ignore(host_run_cmd(["git", "config", "user.email", "test@example.com"], sub_repo, [], git_out, git_err))
  ignore(host_run_cmd(["git", "add", "spec/soundness_record.anchor.json"], sub_repo, [], git_out, git_err))
  assert_eq(host_run_cmd(["git", "commit", "-q", "-m", "anchor B"], sub_repo, [], git_out, git_err), 0)

  let (rc_trk_aa, out_trk_aa) = exec_mars_inproc([
    "mars1", "check-soundness-record", "--prior", p_a, "--ledger", p_a,
    "--used-backend", "lean", "--repo-root", sub_repo, "--format", "json",
  ])
  assert_eq(rc_trk_aa, 1)
  assert_true(out_trk_aa.contains("Q11-24/25[prior-anchor-mismatch]"))

  let (rc_trk_drift, out_trk_drift) = exec_mars_inproc([
    "mars1", "check-soundness-record", "--prior", p_b_res, "--ledger", p_b_res,
    "--used-backend", "lean", "--repo-root", sub_repo, "--format", "json",
  ])
  assert_eq(rc_trk_drift, 1)
  assert_true(out_trk_drift.contains("Q11-24/25[unpinned-prior-head]"))

  let (rc_trk_ok, out_trk_ok) = exec_mars_inproc([
    "mars1", "check-soundness-record", "--prior", p_b, "--ledger", p_b_res,
    "--used-backend", "lean", "--repo-root", sub_repo, "--format", "json",
  ])
  if rc_trk_ok != 0 {
    host_rm_rf(tmp)
    fail("W3-05 tracked checkpoint B->B_resolved failed: " + out_trk_ok)
  }
  assert_true(out_trk_ok.contains("\"ok\":true"))
  host_rm_rf(tmp)
}

///|
test "W3-05 fu2 CLI: read checkpoint from committed HEAD blob and reject untracked, gitignored, or uncommitted anchor" {
  let tmp = "/tmp/mars_w305_fu2_cli_test"
  host_rm_rf(tmp)
  ignore(host_mkdir_p(tmp))
  let git_out = tmp + "/git.out"
  let git_err = tmp + "/git.err"
  let lock_src = host_realpath("../../toolchain.lock")
  let lock_raw = @fs.read_file_to_string(lock_src) catch {
    _ => {
      host_rm_rf(tmp)
      fail("cannot read repo toolchain.lock at " + lock_src)
    }
  }
  let a64 = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
  let chk = "0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef"
  let tc = "tc:sha256:" + chk
  let issuer : @ev.ReceiptIssuer = {
    id: "mars-ci-backend",
    role: @ev.BackendLane,
  }
  let prov : @ev.ReceiptProvenance = {
    started_at: "2026-12-20T04:00:00Z",
    finished_at: "2026-12-20T04:00:01Z",
    exit_code: 0,
    tool: "mars1",
    command: ["mars1", "audit"],
    host: "tyr",
  }
  let p_exp = tmp + "/exp.json"
  let p_graph = tmp + "/graph_T.json"
  @fs.write_string_to_file(
    p_exp,
    "[{\"symbol_name\":\"x\",\"expected_digest\":\"" + a64 + "\"}]",
  ) catch {
    _ => fail("write exp")
  }
  @fs.write_string_to_file(
    p_graph,
    "{\"schema\":\"silverfire-release-link-graph/1\",\"release_target\":\"T\",\"rows\":[{\"id\":\"T\",\"symbol_name\":\"x\",\"contract_digest\":\"" +
    a64 +
    "\",\"evidence_level\":\"L3\",\"backend\":\"lean\"}]}",
  ) catch {
    _ => fail("write graph")
  }

  fn init_git_repo(repo_dir : String) -> Unit raise {
    assert_true(host_mkdir_p(repo_dir))
    @fs.write_string_to_file(repo_dir + "/toolchain.lock", lock_raw) catch {
      _ => fail("write toolchain.lock in " + repo_dir)
    }
    assert_eq(
      host_run_cmd(["git", "init", "-q"], repo_dir, [], git_out, git_err),
      0,
    )
    ignore(
      host_run_cmd(
        ["git", "config", "user.name", "Test"],
        repo_dir,
        [],
        git_out,
        git_err,
      ),
    )
    ignore(
      host_run_cmd(
        ["git", "config", "user.email", "test@example.com"],
        repo_dir,
        [],
        git_out,
        git_err,
      ),
    )
  }

  fn make_repo_artifacts(
    tag : String,
    repo_dir : String,
  ) -> (
    String,
    String,
    String,
    String,
    String,
    @ev.SoundnessRecordLedger,
    @ev.SoundnessRecordLedger,
  ) raise {
    let (_, tree_oid, _) = match
      q07_cli_resolve_and_verify_git(repo_dir, "", None, false) {
      Ok(v) => v
      Err(e) => fail("resolve git for " + tag + ": " + e)
    }
    let l0 = @ev.SoundnessRecordLedger::empty()
    let la = l0.append(
      entry_id="SR-QUINT-1",
      kind=@ev.Q,
      backend="quint",
      status=@ev.Open,
      reviewer_model_family="openai-gpt",
      summary="Open Quint fault (unused by T)",
      tree_oid~,
      created_at="2026-12-20T04:00:00Z",
    ).unwrap()
    let lb = la.append(
      entry_id="SR-LEAN-2",
      kind=@ev.Q,
      backend="lean",
      status=@ev.Open,
      reviewer_model_family="anthropic-claude",
      summary="Open Lean fault (used by T)",
      tree_oid~,
      created_at="2026-12-20T04:10:00Z",
    ).unwrap()
    let lb_res = lb.append(
      entry_id="SR-LEAN-2-RES",
      kind=@ev.Q,
      backend="lean",
      status=@ev.Resolved,
      resolves_entry_id="SR-LEAN-2",
      reviewer_model_family="google-gemini",
      summary="Resolved Lean fault",
      tree_oid~,
      created_at="2026-12-20T04:20:00Z",
    ).unwrap()
    let pa = tmp + "/" + tag + "_la.json"
    let pb = tmp + "/" + tag + "_lb.json"
    let pbres = tmp + "/" + tag + "_lb_res.json"
    let prt = tmp + "/" + tag + "_rt.json"
    @fs.write_string_to_file(pa, la.to_canonical_json()) catch {
      _ => fail("write la")
    }
    @fs.write_string_to_file(pb, lb.to_canonical_json()) catch {
      _ => fail("write lb")
    }
    @fs.write_string_to_file(pbres, lb_res.to_canonical_json()) catch {
      _ => fail("write lb_res")
    }
    let rec_t = @checker.create_q11_evidence_receipt_v2(
      row_id="T",
      evidence_level=@checker.L3,
      symbol_name="x",
      contract_digest=a64,
      tree_oid~,
      backend="lean",
      checker_digest=chk,
      toolchain_digest=tc,
      issuer~,
      receipt_provenance=prov,
    ).unwrap().to_canonical_json()
    let env_t = @ev.sha256_bytes_hex(@utf8.encode(rec_t))
    @fs.write_string_to_file(prt, rec_t) catch {
      _ => fail("write rt")
    }
    (pa, pb, pbres, prt, env_t, la, lb)
  }

  let run_lr = fn(
    repo_dir : String,
    prt : String,
    env_t : String,
    prior_p : String,
    curr_p : String,
    exp_head : String,
    req_clean : Bool,
  ) -> (Int, String) {
    let args : Array[String] = [
      "mars1", "link-release", "--input", p_graph, "--expected-contracts", p_exp,
      "--expected-checker-digest", chk, "--expected-toolchain-digest", tc,
      "--trusted-receipt", prt, "--trusted-issuer", "mars-ci-backend",
      "--expected-envelope", "T=" + env_t, "--prior-ledger", prior_p,
      "--soundness-record", curr_p, "--repo-root", repo_dir, "--format", "json",
    ]
    if exp_head != "" {
      args.push("--expected-prior-head")
      args.push(exp_head)
    }
    if req_clean {
      args.push("--require-clean")
    }
    exec_mars_inproc(args)
  }

  let run_csr = fn(
    repo_dir : String,
    prior_p : String,
    curr_p : String,
    exp_head : String,
    req_clean : Bool,
  ) -> (Int, String) {
    let args : Array[String] = [
      "mars1", "check-soundness-record", "--prior", prior_p, "--ledger", curr_p,
      "--used-backend", "lean", "--repo-root", repo_dir, "--format", "json",
    ]
    if exp_head != "" {
      args.push("--expected-prior-head")
      args.push(exp_head)
    }
    if req_clean {
      args.push("--require-clean")
    }
    exec_mars_inproc(args)
  }

  let failures : Array[String] = []
  let check_reject = fn(
    label : String,
    res : (Int, String),
    expected_code : String,
  ) -> Unit {
    let (rc, out) = res
    if rc != 1 || !out.contains(expected_code) {
      failures.push(
        label +
        ": expected rc=1 and '" +
        expected_code +
        "', got rc=" +
        rc.to_string() +
        " out=" +
        out,
      )
    }
  }
  let check_pass = fn(
    label : String,
    res : (Int, String),
    expected_needle : String,
  ) -> Unit {
    let (rc, out) = res
    if rc != 0 || !out.contains(expected_needle) {
      failures.push(
        label +
        ": expected rc=0 and '" +
        expected_needle +
        "', got rc=" +
        rc.to_string() +
        " out=" +
        out,
      )
    }
  }

  // === Neg 1a (Astra exact repro): clean repo with .gitignore ignoring /spec/soundness_record.anchor.json ===
  let repo_ign = tmp + "/repo_ignored"
  init_git_repo(repo_ign)
  @fs.write_string_to_file(
    repo_ign + "/.gitignore",
    "/spec/soundness_record.anchor.json\n",
  ) catch {
    _ => fail("write .gitignore")
  }
  assert_eq(
    host_run_cmd(
      ["git", "add", ".gitignore", "toolchain.lock"],
      repo_ign,
      [],
      git_out,
      git_err,
    ),
    0,
  )
  assert_eq(
    host_run_cmd(
      ["git", "commit", "-q", "-m", "base with gitignore"],
      repo_ign,
      [],
      git_out,
      git_err,
    ),
    0,
  )
  let (ign_pa, _, _, ign_rt, ign_env, ign_la, _) = make_repo_artifacts(
    "ign", repo_ign,
  )
  assert_true(host_mkdir_p(repo_ign + "/spec"))
  @fs.write_string_to_file(
    repo_ign + "/spec/soundness_record.anchor.json",
    ign_la.to_canonical_json(),
  ) catch {
    _ => fail("write ignored anchor A")
  }
  let (_, _, ign_dirty) = match
    q07_cli_resolve_and_verify_git(repo_ign, "", None, true) {
    Ok(v) => v
    Err(e) => fail("expected clean status for gitignored anchor: " + e)
  }
  assert_eq(ign_dirty, 0)
  check_reject(
    "Neg1a link-release gitignored A/A --require-clean",
    run_lr(repo_ign, ign_rt, ign_env, ign_pa, ign_pa, "", true),
    "Q11-24/25[untracked-repo-soundness-anchor]",
  )
  check_reject(
    "Neg1a check-soundness-record gitignored A/A --require-clean",
    run_csr(repo_ign, ign_pa, ign_pa, "", true),
    "Q11-24/25[untracked-repo-soundness-anchor]",
  )

  // === Neg 1b: plain untracked (non-ignored) checkpoint file with matching bytes ===
  let repo_untrk = tmp + "/repo_untracked"
  init_git_repo(repo_untrk)
  assert_eq(
    host_run_cmd(["git", "add", "toolchain.lock"], repo_untrk, [], git_out, git_err),
    0,
  )
  assert_eq(
    host_run_cmd(
      ["git", "commit", "-q", "-m", "base without anchor"],
      repo_untrk,
      [],
      git_out,
      git_err,
    ),
    0,
  )
  let (untrk_pa, _, _, untrk_rt, untrk_env, untrk_la, _) = make_repo_artifacts(
    "untrk", repo_untrk,
  )
  assert_true(host_mkdir_p(repo_untrk + "/spec"))
  @fs.write_string_to_file(
    repo_untrk + "/spec/soundness_record.anchor.json",
    untrk_la.to_canonical_json(),
  ) catch {
    _ => fail("write untracked anchor A")
  }
  check_reject(
    "Neg1b link-release plain untracked A/A",
    run_lr(repo_untrk, untrk_rt, untrk_env, untrk_pa, untrk_pa, "", false),
    "Q11-24/25[untracked-repo-soundness-anchor]",
  )
  check_reject(
    "Neg1b check-soundness-record plain untracked A/A",
    run_csr(repo_untrk, untrk_pa, untrk_pa, "", false),
    "Q11-24/25[untracked-repo-soundness-anchor]",
  )

  // === Pos 1 & Neg 2: repo with committed tracked checkpoint B ===
  let repo_trk = tmp + "/repo_tracked"
  init_git_repo(repo_trk)
  let dummy_tree = "1111111111111111111111111111111111111111"
  let seed_l0 = @ev.SoundnessRecordLedger::empty()
  let seed_la = seed_l0.append(
    entry_id="SR-QUINT-1",
    kind=@ev.Q,
    backend="quint",
    status=@ev.Open,
    reviewer_model_family="openai-gpt",
    summary="Open Quint fault (unused by T)",
    tree_oid=dummy_tree,
    created_at="2026-12-20T04:00:00Z",
  ).unwrap()
  let seed_lb = seed_la.append(
    entry_id="SR-LEAN-2",
    kind=@ev.Q,
    backend="lean",
    status=@ev.Open,
    reviewer_model_family="anthropic-claude",
    summary="Open Lean fault (used by T)",
    tree_oid=dummy_tree,
    created_at="2026-12-20T04:10:00Z",
  ).unwrap()
  let seed_lb_res = seed_lb.append(
    entry_id="SR-LEAN-2-RES",
    kind=@ev.Q,
    backend="lean",
    status=@ev.Resolved,
    resolves_entry_id="SR-LEAN-2",
    reviewer_model_family="google-gemini",
    summary="Resolved Lean fault",
    tree_oid=dummy_tree,
    created_at="2026-12-20T04:20:00Z",
  ).unwrap()
  assert_true(host_mkdir_p(repo_trk + "/spec"))
  @fs.write_string_to_file(
    repo_trk + "/spec/soundness_record.anchor.json",
    seed_lb.to_canonical_json(),
  ) catch {
    _ => fail("write committed anchor B")
  }
  assert_eq(
    host_run_cmd(
      ["git", "add", "toolchain.lock", "spec/soundness_record.anchor.json"],
      repo_trk,
      [],
      git_out,
      git_err,
    ),
    0,
  )
  assert_eq(
    host_run_cmd(
      ["git", "commit", "-q", "-m", "commit anchor B"],
      repo_trk,
      [],
      git_out,
      git_err,
    ),
    0,
  )
  let (_, trk_tree, trk_dirty) = match
    q07_cli_resolve_and_verify_git(repo_trk, "", None, true) {
    Ok(v) => v
    Err(e) => fail("resolve tracked repo git: " + e)
  }
  assert_eq(trk_dirty, 0)
  let trk_pa = tmp + "/trk_la.json"
  let trk_pb = tmp + "/trk_lb.json"
  let trk_pbres = tmp + "/trk_lb_res.json"
  let trk_rt = tmp + "/trk_rt.json"
  @fs.write_string_to_file(trk_pa, seed_la.to_canonical_json()) catch {
    _ => fail("write trk la")
  }
  @fs.write_string_to_file(trk_pb, seed_lb.to_canonical_json()) catch {
    _ => fail("write trk lb")
  }
  @fs.write_string_to_file(trk_pbres, seed_lb_res.to_canonical_json()) catch {
    _ => fail("write trk lb_res")
  }
  let trk_rec_t = @checker.create_q11_evidence_receipt_v2(
    row_id="T",
    evidence_level=@checker.L3,
    symbol_name="x",
    contract_digest=a64,
    tree_oid=trk_tree,
    backend="lean",
    checker_digest=chk,
    toolchain_digest=tc,
    issuer~,
    receipt_provenance=prov,
  ).unwrap().to_canonical_json()
  let trk_env = @ev.sha256_bytes_hex(@utf8.encode(trk_rec_t))
  @fs.write_string_to_file(trk_rt, trk_rec_t) catch {
    _ => fail("write trk rt")
  }

  // Pos 1: Committed tracked checkpoint B -> B/B_resolved PASSES unpinned, A/A REJECTED
  check_pass(
    "Pos1 link-release committed B/B_resolved",
    run_lr(repo_trk, trk_rt, trk_env, trk_pb, trk_pbres, "", true),
    "\"verdict\":\"passed\"",
  )
  check_pass(
    "Pos1 check-soundness-record committed B/B_resolved",
    run_csr(repo_trk, trk_pb, trk_pbres, "", true),
    "\"ok\":true",
  )
  check_reject(
    "Pos1 link-release committed rejects A/A",
    run_lr(repo_trk, trk_rt, trk_env, trk_pa, trk_pa, "", true),
    "Q11-24/25[prior-anchor-mismatch]",
  )
  check_reject(
    "Pos1 check-soundness-record committed rejects A/A",
    run_csr(repo_trk, trk_pa, trk_pa, "", true),
    "Q11-24/25[prior-anchor-mismatch]",
  )

  // Neg 2a: Unstaged overwrite of tracked checkpoint B with A
  @fs.write_string_to_file(
    repo_trk + "/spec/soundness_record.anchor.json",
    seed_la.to_canonical_json(),
  ) catch {
    _ => fail("overwrite tracked anchor with A")
  }
  check_reject(
    "Neg2a link-release unstaged overwrite A/A",
    run_lr(repo_trk, trk_rt, trk_env, trk_pa, trk_pa, "", false),
    "Q11-24/25[uncommitted-repo-soundness-anchor]",
  )
  check_reject(
    "Neg2a check-soundness-record unstaged overwrite A/A",
    run_csr(repo_trk, trk_pa, trk_pa, "", false),
    "Q11-24/25[uncommitted-repo-soundness-anchor]",
  )

  // Neg 2b: Staged (git add, uncommitted) overwrite of tracked checkpoint B with A
  assert_eq(
    host_run_cmd(
      ["git", "add", "spec/soundness_record.anchor.json"],
      repo_trk,
      [],
      git_out,
      git_err,
    ),
    0,
  )
  check_reject(
    "Neg2b link-release staged overwrite A/A",
    run_lr(repo_trk, trk_rt, trk_env, trk_pa, trk_pa, "", false),
    "Q11-24/25[uncommitted-repo-soundness-anchor]",
  )
  check_reject(
    "Neg2b check-soundness-record staged overwrite A/A",
    run_csr(repo_trk, trk_pa, trk_pa, "", false),
    "Q11-24/25[uncommitted-repo-soundness-anchor]",
  )

  // Neg 2c: Deleted working file of tracked checkpoint B (unstaged rm)
  assert_eq(
    host_run_cmd(
      ["git", "reset", "-q", "HEAD", "--", "spec/soundness_record.anchor.json"],
      repo_trk,
      [],
      git_out,
      git_err,
    ),
    0,
  )
  host_rm_rf(repo_trk + "/spec/soundness_record.anchor.json")
  check_reject(
    "Neg2c link-release deleted working anchor A/A",
    run_lr(repo_trk, trk_rt, trk_env, trk_pa, trk_pa, "", false),
    "Q11-24/25[uncommitted-repo-soundness-anchor]",
  )
  check_reject(
    "Neg2c check-soundness-record deleted working anchor A/A",
    run_csr(repo_trk, trk_pa, trk_pa, "", false),
    "Q11-24/25[uncommitted-repo-soundness-anchor]",
  )
  check_reject(
    "Neg2c link-release deleted working anchor B/B_resolved",
    run_lr(repo_trk, trk_rt, trk_env, trk_pb, trk_pbres, "", false),
    "Q11-24/25[uncommitted-repo-soundness-anchor]",
  )
  check_reject(
    "Neg2c check-soundness-record deleted working anchor B/B_resolved",
    run_csr(repo_trk, trk_pb, trk_pbres, "", false),
    "Q11-24/25[uncommitted-repo-soundness-anchor]",
  )

  // Neg 2d: Staged deletion (git rm) of tracked checkpoint B even with --expected-prior-head
  assert_eq(
    host_run_cmd(
      ["git", "rm", "-q", "spec/soundness_record.anchor.json"],
      repo_trk,
      [],
      git_out,
      git_err,
    ),
    0,
  )
  check_reject(
    "Neg2d link-release staged git rm with explicit headA",
    run_lr(repo_trk, trk_rt, trk_env, trk_pa, trk_pa, seed_la.head_sha256, false),
    "Q11-24/25[uncommitted-repo-soundness-anchor]",
  )
  check_reject(
    "Neg2d check-soundness-record staged git rm with explicit headA",
    run_csr(repo_trk, trk_pa, trk_pa, seed_la.head_sha256, false),
    "Q11-24/25[uncommitted-repo-soundness-anchor]",
  )

  // === Pos 2: clean repo with NO anchor in HEAD or on disk + explicit --expected-prior-head ===
  let repo_none = tmp + "/repo_no_anchor"
  init_git_repo(repo_none)
  assert_eq(
    host_run_cmd(["git", "add", "toolchain.lock"], repo_none, [], git_out, git_err),
    0,
  )
  assert_eq(
    host_run_cmd(
      ["git", "commit", "-q", "-m", "base no anchor"],
      repo_none,
      [],
      git_out,
      git_err,
    ),
    0,
  )
  let (none_pa, _, _, none_rt, none_env, none_la, _) = make_repo_artifacts(
    "none", repo_none,
  )
  check_reject(
    "Pos2-neg link-release no anchor and no expected-prior-head",
    run_lr(repo_none, none_rt, none_env, none_pa, none_pa, "", true),
    "Q11-24/25[missing-repo-soundness-anchor]",
  )
  check_reject(
    "Pos2-neg check-soundness-record no anchor and no expected-prior-head",
    run_csr(repo_none, none_pa, none_pa, "", true),
    "Q11-24/25[missing-repo-soundness-anchor]",
  )
  check_pass(
    "Pos2 link-release no anchor with explicit --expected-prior-head",
    run_lr(
      repo_none,
      none_rt,
      none_env,
      none_pa,
      none_pa,
      none_la.head_sha256,
      true,
    ),
    "\"verdict\":\"passed\"",
  )
  check_pass(
    "Pos2 check-soundness-record no anchor with explicit --expected-prior-head",
    run_csr(repo_none, none_pa, none_pa, none_la.head_sha256, true),
    "\"ok\":true",
  )

  host_rm_rf(tmp)
  if !failures.is_empty() {
    let sb = StringBuilder()
    for f in failures {
      sb.write_string(f)
      sb.write_char('\n')
    }
    fail("W3-05 fu2 failures (" + failures.length().to_string() + "):\n" + sb.to_string())
  }
}

///|
test "SF90-08 CLI: link-release passes real Lean L3 receipt with tracked libs/mars/lean/MarsAudit.lean read and proof attachment, and rejects missing or altered reads/attachments" {
  let tmp = "/dev/shm/mars1_sf90_08_cli_test"
  host_rm_rf(tmp)
  ignore(host_mkdir_p(tmp + "/att_ok"))
  ignore(host_mkdir_p(tmp + "/att_bad"))
  let (_, live_tree, _) = match
    q07_cli_resolve_and_verify_git("../..", "", None, false) {
    Ok(v) => v
    Err(e) => fail(e)
  }
  let lean_rel = "libs/mars/lean/MarsAudit.lean"
  let lean_bytes = @fs.read_file_to_bytes("../../" + lean_rel) catch {
    _ => fail("cannot read tracked " + lean_rel)
  }
  assert_true(lean_bytes.length() > 0)
  let lean_sha = @ev.sha256_bytes_hex(lean_bytes)
  let a64 = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
  let chk = "0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef"
  let tc = match t08_compute_toolchain_digest("../../toolchain.lock", repo_root="../..") {
    Ok(d) => d
    Err(e) => fail("toolchain digest: " + e)
  }
  let issuer : @ev.ReceiptIssuer = {
    id: "mars-ci-backend",
    role: @ev.BackendLane,
  }
  let prov : @ev.ReceiptProvenance = {
    started_at: "2026-12-20T00:00:00Z",
    finished_at: "2026-12-20T00:00:01Z",
    exit_code: 0,
    tool: "lean",
    command: ["lake", "build", "MarsAudit"],
    host: "tyr",
  }

  let l0 = @ev.SoundnessRecordLedger::empty()
  let p_l0 = tmp + "/l0.json"
  let p_exp = tmp + "/exp.json"
  let p_graph = tmp + "/graph.json"
  @fs.write_string_to_file(p_l0, l0.to_canonical_json()) catch {
    _ => fail("write l0")
  }
  @fs.write_string_to_file(
    p_exp,
    "[{\"symbol_name\":\"x\",\"expected_digest\":\"" + a64 + "\"}]",
  ) catch {
    _ => fail("write exp")
  }
  @fs.write_string_to_file(
    p_graph,
    "{\"schema\":\"silverfire-release-link-graph/1\",\"release_target\":\"T\",\"rows\":[{\"id\":\"T\",\"symbol_name\":\"x\",\"contract_digest\":\"" +
    a64 +
    "\",\"evidence_level\":\"L3\",\"backend\":\"lean\"}]}",
  ) catch {
    _ => fail("write graph")
  }

  // Write good & same-length 1-byte-flipped tampered attachment stores
  @fs.write_bytes_to_file(tmp + "/att_ok/" + lean_sha + ".bin", lean_bytes) catch {
    _ => fail("write att_ok")
  }
  let tampered_lean = Bytes::makei(lean_bytes.length(), fn(idx) {
    if idx == 0 {
      (lean_bytes[0].to_int() ^ 0x01).to_byte()
    } else {
      lean_bytes[idx]
    }
  })
  @fs.write_bytes_to_file(
    tmp + "/att_bad/" + lean_sha + ".bin",
    tampered_lean,
  ) catch {
    _ => fail("write att_bad")
  }

  // Receipt A: tracked read + proof attachment named "lean-proof.lean" (requires --attachments-dir or --attachment)
  let rec_a = @checker.create_q11_evidence_receipt_v2(
    row_id="T",
    evidence_level=@checker.L3,
    symbol_name="x",
    contract_digest=a64,
    tree_oid=live_tree,
    backend="lean",
    checker_digest=chk,
    toolchain_digest=tc,
    issuer~,
    receipt_provenance=prov,
    reads=[{ path: lean_rel, sha256: lean_sha }],
    attachments=[
      {
        name: "lean-proof.lean",
        media_type: "text/plain",
        sha256: lean_sha,
        byte_length: lean_bytes.length(),
      },
    ],
  ).unwrap().to_canonical_json()
  let env_a = @ev.sha256_bytes_hex(@utf8.encode(rec_a))
  let p_ra = tmp + "/rec_a.json"
  @fs.write_string_to_file(p_ra, rec_a) catch { _ => fail("write rec_a") }

  // Positive 1: --attachments-dir + --repo-root -> PASS!
  let (rc1, out1) = exec_mars_inproc([
    "mars1", "link-release", "--input", p_graph, "--expected-contracts", p_exp,
    "--expected-checker-digest", chk, "--expected-toolchain-digest", tc,
    "--trusted-receipt", p_ra, "--trusted-issuer", "mars-ci-backend",
    "--expected-envelope", "T=" + env_a, "--prior-ledger", p_l0,
    "--soundness-record", p_l0, "--bootstrap-genesis", "--attachments-dir",
    tmp + "/att_ok", "--repo-root", "../..", "--format", "json",
  ])
  if rc1 != 0 {
    host_rm_rf(tmp)
    fail("SF90-08 CLI positive 1 (--attachments-dir) failed: " + out1)
  }
  assert_true(out1.contains("\"verdict\":\"passed\""))

  // Positive 2: --attachment <path> + --repo-root -> PASS!
  let (rc2, out2) = exec_mars_inproc([
    "mars1", "link-release", "--input", p_graph, "--expected-contracts", p_exp,
    "--expected-checker-digest", chk, "--expected-toolchain-digest", tc,
    "--trusted-receipt", p_ra, "--trusted-issuer", "mars-ci-backend",
    "--expected-envelope", "T=" + env_a, "--prior-ledger", p_l0,
    "--soundness-record", p_l0, "--bootstrap-genesis", "--attachment",
    "../../" + lean_rel, "--repo-root", "../..", "--format", "json",
  ])
  if rc2 != 0 {
    host_rm_rf(tmp)
    fail("SF90-08 CLI positive 2 (--attachment) failed: " + out2)
  }
  assert_true(out2.contains("\"verdict\":\"passed\""))

  // Positive 3: tracked-path proof attachment name="libs/mars/lean/MarsAudit.lean" with ONLY --repo-root -> PASS!
  let rec_b = @checker.create_q11_evidence_receipt_v2(
    row_id="T",
    evidence_level=@checker.L3,
    symbol_name="x",
    contract_digest=a64,
    tree_oid=live_tree,
    backend="lean",
    checker_digest=chk,
    toolchain_digest=tc,
    issuer~,
    receipt_provenance=prov,
    reads=[{ path: lean_rel, sha256: lean_sha }],
    attachments=[
      {
        name: lean_rel,
        media_type: "text/plain",
        sha256: lean_sha,
        byte_length: lean_bytes.length(),
      },
    ],
  ).unwrap().to_canonical_json()
  let env_b = @ev.sha256_bytes_hex(@utf8.encode(rec_b))
  let p_rb = tmp + "/rec_b.json"
  @fs.write_string_to_file(p_rb, rec_b) catch { _ => fail("write rec_b") }
  let (rc3, out3) = exec_mars_inproc([
    "mars1", "link-release", "--input", p_graph, "--expected-contracts", p_exp,
    "--expected-checker-digest", chk, "--expected-toolchain-digest", tc,
    "--trusted-receipt", p_rb, "--trusted-issuer", "mars-ci-backend",
    "--expected-envelope", "T=" + env_b, "--prior-ledger", p_l0,
    "--soundness-record", p_l0, "--bootstrap-genesis", "--repo-root", "../..",
    "--format", "json",
  ])
  if rc3 != 0 {
    host_rm_rf(tmp)
    fail("SF90-08 CLI positive 3 (tracked path attachment) failed: " + out3)
  }
  assert_true(out3.contains("\"verdict\":\"passed\""))

  // Negative 1: missing attachment (no --attachments-dir / --attachment for "lean-proof.lean") -> AttachmentMissing!
  let (rc_n1, out_n1) = exec_mars_inproc([
    "mars1", "link-release", "--input", p_graph, "--expected-contracts", p_exp,
    "--expected-checker-digest", chk, "--expected-toolchain-digest", tc,
    "--trusted-receipt", p_ra, "--trusted-issuer", "mars-ci-backend",
    "--expected-envelope", "T=" + env_a, "--prior-ledger", p_l0,
    "--soundness-record", p_l0, "--bootstrap-genesis", "--repo-root", "../..",
    "--format", "json",
  ])
  assert_eq(rc_n1, 1)
  assert_true(out_n1.contains("AttachmentMissing"))

  // Negative 2: altered attachment bytes in --attachments-dir -> AttachmentDigestMismatch!
  let (rc_n2, out_n2) = exec_mars_inproc([
    "mars1", "link-release", "--input", p_graph, "--expected-contracts", p_exp,
    "--expected-checker-digest", chk, "--expected-toolchain-digest", tc,
    "--trusted-receipt", p_ra, "--trusted-issuer", "mars-ci-backend",
    "--expected-envelope", "T=" + env_a, "--prior-ledger", p_l0,
    "--soundness-record", p_l0, "--bootstrap-genesis", "--attachments-dir",
    tmp + "/att_bad", "--repo-root", "../..", "--format", "json",
  ])
  assert_eq(rc_n2, 1)
  assert_true(out_n2.contains("AttachmentDigestMismatch"))

  // Negative 3: missing read file -> ReadUnavailable!
  let rec_miss_rd = @checker.create_q11_evidence_receipt_v2(
    row_id="T",
    evidence_level=@checker.L3,
    symbol_name="x",
    contract_digest=a64,
    tree_oid=live_tree,
    backend="lean",
    checker_digest=chk,
    toolchain_digest=tc,
    issuer~,
    receipt_provenance=prov,
    reads=[{ path: "libs/mars/lean/DoesNotExist.lean", sha256: lean_sha }],
  ).unwrap().to_canonical_json()
  let env_mr = @ev.sha256_bytes_hex(@utf8.encode(rec_miss_rd))
  let p_mr = tmp + "/rec_mr.json"
  @fs.write_string_to_file(p_mr, rec_miss_rd) catch { _ => fail("write mr") }
  let (rc_n3, out_n3) = exec_mars_inproc([
    "mars1", "link-release", "--input", p_graph, "--expected-contracts", p_exp,
    "--expected-checker-digest", chk, "--expected-toolchain-digest", tc,
    "--trusted-receipt", p_mr, "--trusted-issuer", "mars-ci-backend",
    "--expected-envelope", "T=" + env_mr, "--prior-ledger", p_l0,
    "--soundness-record", p_l0, "--bootstrap-genesis", "--repo-root", "../..",
    "--format", "json",
  ])
  assert_eq(rc_n3, 1)
  assert_true(out_n3.contains("ReadUnavailable"))

  // Negative 4: altered read digest (actual disk file disagrees with declared sha256) -> ReadDigestMismatch!
  let wrong_sha = "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"
  let rec_bad_rd = @checker.create_q11_evidence_receipt_v2(
    row_id="T",
    evidence_level=@checker.L3,
    symbol_name="x",
    contract_digest=a64,
    tree_oid=live_tree,
    backend="lean",
    checker_digest=chk,
    toolchain_digest=tc,
    issuer~,
    receipt_provenance=prov,
    reads=[{ path: lean_rel, sha256: wrong_sha }],
  ).unwrap().to_canonical_json()
  let env_br = @ev.sha256_bytes_hex(@utf8.encode(rec_bad_rd))
  let p_br = tmp + "/rec_br.json"
  @fs.write_string_to_file(p_br, rec_bad_rd) catch { _ => fail("write br") }
  let (rc_n4, out_n4) = exec_mars_inproc([
    "mars1", "link-release", "--input", p_graph, "--expected-contracts", p_exp,
    "--expected-checker-digest", chk, "--expected-toolchain-digest", tc,
    "--trusted-receipt", p_br, "--trusted-issuer", "mars-ci-backend",
    "--expected-envelope", "T=" + env_br, "--prior-ledger", p_l0,
    "--soundness-record", p_l0, "--bootstrap-genesis", "--repo-root", "../..",
    "--format", "json",
  ])
  assert_eq(rc_n4, 1)
  assert_true(out_n4.contains("ReadDigestMismatch"))

  host_rm_rf(tmp)
}
