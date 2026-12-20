///|
/// Whitebox tests for T16 Formal QA Gate (`libs/mars/src/checker/q16_formal_qa.mbt`):
/// - Verifies exact 10-tool installed coverage (`moon-prove`, `quint`, `lean4`,
///   `mars`, `drwatt`, `openspec`, `z3`, `cvc5`, `bitwuzla`, `cbmc`) with BOTH
///   `GateVerifier`-verified positive AND negative `ReceiptV2` controls on the
///   exact live non-zero clean git tree (`dirty_count == 0`) with out-of-band
///   expected envelope SHA-256 digests (ZERO self-hash fallback).
/// - Integrates live `Q11-19` planted-fault matrix (`14/14`), `Q11-20`
///   forged-vs-honest verifier suite, `Q11-21` cached-vs-fresh oracle, and
///   `Q11-22` unguarded-fault rejection.
/// - Enforces fail-closed rejection (`Q16[uninstalled-tool-credit-rejected]`) if
///   any uninstalled `T-OWN-02` tool (`jasminc`, `jasmin-ct`, `jasmin2ec`,
///   `easycrypt`) claims `passed`/`proved` or `release_credit: true`, while
///   allowing honest `NEEDS-RUN` disclosure with `release_credit: false`.
/// - Negative controls start from a valid canonical 10-tool submission, mutate
///   ONLY the targeted field (recomputing `receipt_sha256` where applicable),
///   and assert the exact semantic diagnostic.

///|
fn q16_wb_tree40(ch : String) -> String {
  let sb = StringBuilder(capacity=40)
  for _ in 0..<40 {
    sb.write_string(ch)
  }
  sb.to_string()
}

///|
fn q16_wb_sha64(label : String) -> String {
  @ev.sha256_utf8_hex(label)
}

///|
fn q16_wb_make_verifier() -> (
  @ev.IssuerRegistry,
  @ev.GateVerifier,
  @ev.AttachmentStore,
) {
  let issuers = @ev.IssuerRegistry::new()
  issuers.register_backend_lane("q16-qa-runner")
  issuers.register_master_coordinator("q16-coord")
  let tc = @ev.TrustCatalog::new(
    catalog_name="q16-formal-qa",
    catalog_sha256=q16_wb_sha64("q16-formal-qa"),
  )
  let gv = @ev.GateVerifier::new(issuers~, trust_catalog=tc)
  let att = @ev.AttachmentStore::new()
  (issuers, gv, att)
}

///|
fn q16_wb_tool_command(tool_id : String, target : String) -> (String, Array[String]) {
  match tool_id {
    "moon-prove" => ("moon", ["moon", "prove", "--frozen", target])
    "quint" => ("quint", ["quint", "verify", "--invariant=inv_all", target])
    "lean4" => ("lean", ["lean", "-R", "qa/lean4", target])
    "mars" => ("mars1", ["mars1", "check", target])
    "drwatt" => ("drwatt", ["drwatt", "check", target])
    "openspec" => ("openspec", ["openspec", "validate", target])
    "z3" => ("z3", ["z3", "-smt2", target])
    "cvc5" => ("cvc5", ["cvc5", "--lang", "smt2", target])
    "bitwuzla" => ("bitwuzla", ["bitwuzla", "--smt2", target])
    "cbmc" => ("cbmc", ["cbmc", "--bounds-check", target])
    _ => (tool_id, [tool_id, "check", target])
  }
}

///|
fn q16_wb_expected_neg_diag(tool_id : String) -> String {
  match tool_id {
    "moon-prove" => "Failed goals: 2"
    "quint" => "[violation] Found an issue (29ms at 34 traces/second)."
    "lean4" => "qa/lean4/negative.lean:4:0: error: MARS NEG: forbidden sorryAx"
    "mars" =>
      "<input>:1:1: error[MARS-E091]: Q14-19: obligation ledger 'SilverfireV1' must import a versioned TrustCatalog by name and sha256 digest"
    "drwatt" =>
      "Reason: SEL-001: statement must match a supported EARS sentence"
    "openspec" =>
      "\u2717 [ERROR] auditor-interface/spec.md: ADDED \"Q04-01 Uniform Backend Interface Per Row\" must include at least one scenario"
    "z3" => "(error \"line 34 column 10: check annotation that says unsat\")"
    "cvc5" => "(error \"Expected result unsat but got sat\")"
    "bitwuzla" =>
      "[error] qa/bitwuzla/negative.smt2:34:11: 'sat' but status is 'unsat'"
    "cbmc" => "** 11 of 75 failed (3 iterations) | VERIFICATION FAILED"
    _ => "TOOL-NEG-DIAG"
  }
}

///|
fn q16_wb_observed_neg_diag(tool_id : String) -> String {
  match tool_id {
    "drwatt" =>
      "Reason: SEL-001: statement must match a supported EARS sentence"
    "openspec" =>
      "\u2717 [ERROR] auditor-interface/spec.md: ADDED \"Q04-01 Uniform Backend Interface Per Row\" must include at least one scenario"
    "cbmc" => "** 11 of 75 failed (3 iterations) | VERIFICATION FAILED"
    _ => q16_wb_expected_neg_diag(tool_id)
  }
}

///|
fn q16_wb_expected_neg_exit(tool_id : String) -> Int {
  if tool_id == "cbmc" { 10 } else { 1 }
}

///|
fn q16_wb_make_control_receipt(
  tool_id : String,
  control_kind : String,
  result : @ev.EvidenceStatus,
  tree : String,
  tc_digest : String,
  read_store : @ev.ReadStore,
  dirty_count? : Int = 0,
  issuer_id? : String = "q16-qa-runner",
  backend_override? : String = "",
  polarity_override? : String = "",
  exit_code? : Int = 0,
  empty_reads? : Bool = false,
  command_override? : Array[String]? = None,
  prov_tool_override? : String = "",
  row_override? : String = "",
  method_override? : String = "",
  fault_id_override? : String? = None,
  expected_diag_override? : String? = None,
  observed_diag_override? : String? = None,
  expected_exit_override? : Int? = None,
) -> (Bytes, String) {
  let backend = if backend_override == "" { tool_id } else { backend_override }
  let polarity = if polarity_override == "" {
    control_kind
  } else {
    polarity_override
  }
  let target = if control_kind == "positive" {
    "qa/" + tool_id + "/positive_target.txt"
  } else {
    "qa/" + tool_id + "/negative_planted_bug.txt"
  }
  let reads : Array[@ev.ReadEntry] = if empty_reads {
    []
  } else {
    [
      read_store.store_utf8(
        path=target,
        "measured fixture for " + tool_id + " " + control_kind + "\n",
      ),
    ]
  }
  let (default_exe, default_cmd) = q16_wb_tool_command(tool_id, target)
  let prov_tool = if prov_tool_override == "" {
    default_exe
  } else {
    prov_tool_override
  }
  let cmd = match command_override {
    Some(xs) => xs
    None => default_cmd
  }
  let row = if row_override == "" {
    q16_expected_control_row(tool_id, control_kind)
  } else {
    row_override
  }
  let method_name = if method_override == "" {
    q16_expected_control_method(tool_id, control_kind)
  } else {
    method_override
  }
  let exts : Array[@ev.ExtensionSlot] = [
    { key: "x-qa.control_kind", value: @ev.ExtString(polarity) },
    { key: "x-qa.target_path", value: @ev.ExtString(target) },
  ]
  if control_kind == "positive" {
    exts.push({ key: "x-qa.expected-exit-code", value: @ev.ExtInt(0) })
    match fault_id_override {
      Some(fid) => exts.push({ key: "x-qa.fault-id", value: @ev.ExtString(fid) })
      None => ()
    }
  } else {
    let fid = match fault_id_override {
      Some(s) => s
      None => q16_expected_negative_fault_id(tool_id)
    }
    let exp_diag = match expected_diag_override {
      Some(s) => s
      None => q16_wb_expected_neg_diag(tool_id)
    }
    let obs_diag = match observed_diag_override {
      Some(s) => s
      None =>
        match expected_diag_override {
          Some(e) => e
          None => q16_wb_observed_neg_diag(tool_id)
        }
    }
    let exp_exit = match expected_exit_override {
      Some(n) => n
      None => q16_wb_expected_neg_exit(tool_id)
    }
    exts.push({ key: "x-qa.fault-id", value: @ev.ExtString(fid) })
    exts.push({ key: "x-qa.expected-exit-code", value: @ev.ExtInt(exp_exit) })
    exts.push({
      key: "x-qa.expected-diagnostic",
      value: @ev.ExtString(exp_diag),
    })
    exts.push({
      key: "x-qa.observed-diagnostic",
      value: @ev.ExtString(obs_diag),
    })
    exts.push({
      key: "x-qa.expected-verdict",
      value: @ev.ExtString(result.to_wire_string()),
    })
  }
  let r = match
    @ev.ReceiptV2::create(
      kind=@ev.Evidence,
      result~,
      evidence_level=if tool_id == "lean4" {
        @ev.L3
      } else if tool_id == "moon-prove" || tool_id == "cbmc" {
        @ev.L2
      } else {
        @ev.L1
      },
      tree~,
      dirty_count~,
      row~,
      method_name~,
      backend~,
      checker_digest=q16_wb_sha64("mars1-q16-checker"),
      toolchain_digest=tc_digest,
      limits={ timeout_s: 120, memory_mb: Some(8192), cpu_cores: Some(4) },
      reads~,
      attachments=[],
      per_goal_axioms=[],
      named_assumptions=[],
      issuer={ id: issuer_id, role: @ev.BackendLane },
      provenance={
        started_at: "2026-12-20T04:00:00Z",
        finished_at: "2026-12-20T04:00:02Z",
        exit_code,
        tool: prov_tool,
        command: cmd,
        host: "tyr",
      },
      extensions=exts,
    ) {
    Ok(v) => v
    Err(e) => abort("q16_wb_make_control_receipt failed: " + @debug.to_string(e))
  }
  let raw = r.to_canonical_bytes()
  (raw, @ev.sha256_bytes_hex(raw))
}

///|
fn q16_wb_build_full_10_tool_submissions(
  tree : String,
  tc_digest : String,
) -> (Array[Q16ReceiptSubmission], @ev.ReadStore) {
  let out : Array[Q16ReceiptSubmission] = []
  let rs = @ev.ReadStore::new()
  for tool in q16_required_installed_tools() {
    let pos_res = if tool == "moon-prove" ||
      tool == "lean4" ||
      tool == "z3" ||
      tool == "cvc5" ||
      tool == "bitwuzla" ||
      tool == "cbmc" {
      @ev.Proved
    } else {
      @ev.Passed
    }
    let neg_res = if tool == "quint" ||
      tool == "z3" ||
      tool == "cvc5" ||
      tool == "bitwuzla" ||
      tool == "cbmc" {
      @ev.Counterexample
    } else if tool == "moon-prove" {
      @ev.Disproved
    } else {
      @ev.Failed
    }
    let neg_exit = q16_wb_expected_neg_exit(tool)
    let (pos_bytes, pos_env) = q16_wb_make_control_receipt(
      tool,
      "positive",
      pos_res,
      tree,
      tc_digest,
      rs,
      exit_code=0,
    )
    let (neg_bytes, neg_env) = q16_wb_make_control_receipt(
      tool,
      "negative",
      neg_res,
      tree,
      tc_digest,
      rs,
      exit_code=neg_exit,
    )
    out.push({
      tool_id: tool,
      control_kind: "positive",
      receipt_bytes: pos_bytes,
      expected_envelope_sha256: pos_env,
    })
    out.push({
      tool_id: tool,
      control_kind: "negative",
      receipt_bytes: neg_bytes,
      expected_envelope_sha256: neg_env,
    })
  }
  (out, rs)
}

///|
fn q16_wb_honest_uninstalled_claims() -> Array[Q16UninstalledToolClaim] {
  let out : Array[Q16UninstalledToolClaim] = []
  for tool in q16_uninstalled_owner_gated_tools() {
    out.push({
      tool_id: tool,
      owner_gate: "T-OWN-02",
      claimed_status: "NEEDS-RUN",
      claimed_installed: false,
      claimed_release_credit: false,
      reason: "Owner-gated uninstalled tool under T-OWN-02; zero release credit",
    })
  }
  out
}

///|
test "T16 positive: full 10 installed tools pos+neg receipts + live Q11-19..22 + honest T-OWN-02 NEEDS-RUN passes" {
  let (_, gv, att) = q16_wb_make_verifier()
  let tree = q16_wb_tree40("a")
  let tc_digest = "tc:sha256:" + q16_wb_sha64("toolchain-lock-v1")
  let (subs, rs) = q16_wb_build_full_10_tool_submissions(tree, tc_digest)
  let claims = q16_wb_honest_uninstalled_claims()
  let rep = evaluate_q16_formal_qa_suite(
    subs,
    claims,
    gv,
    att,
    expected_tree_oid=tree,
    expected_dirty_count=0,
    expected_toolchain_digest=tc_digest,
    read_store=Some(rs),
    run_ci_oracle=true,
  )
  assert_true(rep.ok)
  assert_eq(rep.verdict_code, 0)
  assert_eq(rep.verdict, Passed)
  assert_eq(rep.installed_required_count, 10)
  assert_eq(rep.installed_verified_count, 10)
  assert_eq(rep.missing_tools.length(), 0)
  assert_eq(rep.failed_tools.length(), 0)
  assert_eq(rep.uninstalled_falsely_credited, 0)
  assert_true(rep.ci_oracle_ran)
  assert_true(rep.ci_matrix_ok)
  assert_true(rep.forged_vs_honest_ok)
  assert_true(rep.cached_vs_fresh_ok)
  match rep.ci_planted_faults {
    Some(pf) => {
      assert_true(pf.ok)
      assert_eq(pf.fault_count, 14)
      assert_eq(pf.unguarded_count, 0)
      assert_eq(pf.escaped_fault_count, 0)
    }
    None => fail("expected live Q11-19 planted fault report")
  }
  assert_eq(rep.uninstalled_disclosures.length(), 4)
  for d in rep.uninstalled_disclosures {
    assert_eq(d.status, "NEEDS-RUN")
    assert_false(d.release_credit)
    assert_true(d.policy_ok)
  }
}

///|
test "T16 negative: missing installed tool, missing negative control, and uninstalled T-OWN-02 credit claim are rejected" {
  let (_, gv, att) = q16_wb_make_verifier()
  let tree = q16_wb_tree40("b")
  let tc_digest = "tc:sha256:" + q16_wb_sha64("toolchain-lock-v1")

  // 1. Drop cbmc negative control from valid 10-tool set -> rejected
  let (subs_full_drop, rs_drop) = q16_wb_build_full_10_tool_submissions(
    tree, tc_digest,
  )
  let subs_drop_neg = subs_full_drop.filter(fn(s) {
    !(s.tool_id == "cbmc" && s.control_kind == "negative")
  })
  let rep_drop_neg = evaluate_q16_formal_qa_suite(
    subs_drop_neg,
    q16_wb_honest_uninstalled_claims(),
    gv,
    att,
    expected_tree_oid=tree,
    expected_dirty_count=0,
    expected_toolchain_digest=tc_digest,
    read_store=Some(rs_drop),
    run_ci_oracle=true,
  )
  assert_false(rep_drop_neg.ok)
  assert_eq(rep_drop_neg.verdict_code, 1)
  assert_eq(rep_drop_neg.verdict, Failed)
  assert_eq(rep_drop_neg.installed_verified_count, 9)
  assert_true(
    rep_drop_neg.reasons.iter().any(fn(r) { r.contains("Q16[missing-negative-control]") }),
  )

  // 2. Uninstalled T-OWN-02 tool claiming passed/proved -> Q16[uninstalled-tool-credit-rejected]
  let claims_forged = q16_wb_honest_uninstalled_claims()
  claims_forged[0] = {
    tool_id: "jasminc",
    owner_gate: "T-OWN-02",
    claimed_status: "passed",
    claimed_installed: true,
    claimed_release_credit: true,
    reason: "forged credit",
  }
  let (subs_uninst, rs_uninst) = q16_wb_build_full_10_tool_submissions(
    tree, tc_digest,
  )
  let rep_uninst = evaluate_q16_formal_qa_suite(
    subs_uninst,
    claims_forged,
    gv,
    att,
    expected_tree_oid=tree,
    expected_dirty_count=0,
    expected_toolchain_digest=tc_digest,
    read_store=Some(rs_uninst),
    run_ci_oracle=true,
  )
  assert_false(rep_uninst.ok)
  assert_eq(rep_uninst.verdict_code, 1)
  assert_eq(rep_uninst.uninstalled_falsely_credited, 1)
  assert_true(
    rep_uninst.reasons.iter().any(fn(r) {
      r.contains("Q16[uninstalled-tool-credit-rejected]")
    }),
  )
}

///|
test "T16 negative: mutated envelope, stale tree, dirty receipt, untrusted issuer, negative inconclusive, polarity replay, and CI oracle faults all fail closed" {
  let (_, gv, att) = q16_wb_make_verifier()
  let tree = q16_wb_tree40("c")
  let stale_tree = q16_wb_tree40("d")
  let tc_digest = "tc:sha256:" + q16_wb_sha64("toolchain-lock-v1")

  // 1. Out-of-band envelope mismatch (ZERO self-hash fallback)
  let (subs_bad_env, rs_bad_env) = q16_wb_build_full_10_tool_submissions(
    tree, tc_digest,
  )
  subs_bad_env[0] = {
    ..subs_bad_env[0],
    expected_envelope_sha256: q16_wb_sha64("wrong-envelope"),
  }
  let rep_env = evaluate_q16_formal_qa_suite(
    subs_bad_env,
    q16_wb_honest_uninstalled_claims(),
    gv,
    att,
    expected_tree_oid=tree,
    expected_dirty_count=0,
    expected_toolchain_digest=tc_digest,
    read_store=Some(rs_bad_env),
    run_ci_oracle=true,
  )
  assert_false(rep_env.ok)
  assert_true(
    rep_env.reasons.iter().any(fn(r) { r.contains("Q16[receipt-verification-failed]") }),
  )

  // 2. Reissued receipt with stale tree OID
  let (subs_stale, rs_stale) = q16_wb_build_full_10_tool_submissions(
    tree, tc_digest,
  )
  let (stale_bytes, stale_env) = q16_wb_make_control_receipt(
    "moon-prove",
    "positive",
    @ev.Proved,
    stale_tree,
    tc_digest,
    rs_stale,
  )
  subs_stale[0] = {
    tool_id: "moon-prove",
    control_kind: "positive",
    receipt_bytes: stale_bytes,
    expected_envelope_sha256: stale_env,
  }
  let rep_stale = evaluate_q16_formal_qa_suite(
    subs_stale,
    q16_wb_honest_uninstalled_claims(),
    gv,
    att,
    expected_tree_oid=tree,
    expected_dirty_count=0,
    expected_toolchain_digest=tc_digest,
    read_store=Some(rs_stale),
    run_ci_oracle=true,
  )
  assert_false(rep_stale.ok)
  assert_true(
    rep_stale.reasons.iter().any(fn(r) { r.contains("Q16[tree-mismatch]") }),
  )

  // 3. Reissued receipt with dirty_count == 1
  let (subs_dirty, rs_dirty) = q16_wb_build_full_10_tool_submissions(
    tree, tc_digest,
  )
  let (dirty_bytes, dirty_env) = q16_wb_make_control_receipt(
    "moon-prove",
    "positive",
    @ev.Proved,
    tree,
    tc_digest,
    rs_dirty,
    dirty_count=1,
  )
  subs_dirty[0] = {
    tool_id: "moon-prove",
    control_kind: "positive",
    receipt_bytes: dirty_bytes,
    expected_envelope_sha256: dirty_env,
  }
  let rep_dirty = evaluate_q16_formal_qa_suite(
    subs_dirty,
    q16_wb_honest_uninstalled_claims(),
    gv,
    att,
    expected_tree_oid=tree,
    expected_dirty_count=0,
    expected_toolchain_digest=tc_digest,
    read_store=Some(rs_dirty),
    run_ci_oracle=true,
  )
  assert_false(rep_dirty.ok)
  assert_true(
    rep_dirty.reasons.iter().any(fn(r) { r.contains("Q16[dirty-tree-rejected]") }),
  )

  // 4. Negative control with ToolError (inconclusive crash must NOT count as catching planted bug)
  let (subs_toolerr, rs_toolerr) = q16_wb_build_full_10_tool_submissions(
    tree, tc_digest,
  )
  let (err_bytes, err_env) = q16_wb_make_control_receipt(
    "moon-prove",
    "negative",
    @ev.ToolError,
    tree,
    tc_digest,
    rs_toolerr,
    exit_code=1,
  )
  subs_toolerr[1] = {
    tool_id: "moon-prove",
    control_kind: "negative",
    receipt_bytes: err_bytes,
    expected_envelope_sha256: err_env,
  }
  let rep_toolerr = evaluate_q16_formal_qa_suite(
    subs_toolerr,
    q16_wb_honest_uninstalled_claims(),
    gv,
    att,
    expected_tree_oid=tree,
    expected_dirty_count=0,
    expected_toolchain_digest=tc_digest,
    read_store=Some(rs_toolerr),
    run_ci_oracle=true,
  )
  assert_false(rep_toolerr.ok)
  assert_true(
    rep_toolerr.reasons.iter().any(fn(r) {
      r.contains("Q16[negative-control-not-caught]")
    }),
  )

  // 5. Poisoned cache divergence in live Q11-21 oracle (whitebox-only test; zero production override flags)
  let cf_honest = run_cached_against_fresh_oracle(tree)
  assert_true(cf_honest.ok)
  assert_eq(cf_honest.divergence_count, 0)
  assert_eq(cf_honest.cache_hits, 1)
  assert_eq(cf_honest.cache_invalidations, 1)
  let cf_poison = run_cached_against_fresh_oracle(
    tree,
    inject_stale_cache_poisoning=true,
  )
  assert_false(cf_poison.ok)
  assert_eq(cf_poison.divergence_count, 1)

  // 6. Unguarded planted fault in Q11-22 (whitebox-only test; zero production override flags)
  let unguarded_entries = default_q11_planted_fault_matrix()
  unguarded_entries.push({
    fault_id: "PF-Q16-UNGUARDED",
    description: "Unlisted planted fault",
    kind: MissingAssumedPropWitness,
  })
  let pf_ung = run_planted_fault_matrix(
    unguarded_entries,
    default_q11_expected_tsv(),
    tree,
  )
  assert_false(pf_ung.ok)
  assert_eq(pf_ung.unguarded_count, 1)
}

///|
test "T16 negative: untrusted issuer, cross-tool replay, polarity replay, empty envelope (zero self-hash fallback), toolchain mismatch, smuggled uninstalled manifest entry, and Q11-19/Q11-20 faults fail closed" {
  let (_, gv, att) = q16_wb_make_verifier()
  let tree = q16_wb_tree40("e")
  let tc_digest = "tc:sha256:" + q16_wb_sha64("toolchain-lock-v1")

  // 1. Untrusted issuer (valid self-digest + valid envelope, unregistered issuer)
  let (subs_issuer, rs_issuer) = q16_wb_build_full_10_tool_submissions(
    tree, tc_digest,
  )
  let (untrusted_b, untrusted_e) = q16_wb_make_control_receipt(
    "moon-prove",
    "positive",
    @ev.Proved,
    tree,
    tc_digest,
    rs_issuer,
    issuer_id="rogue-unregistered-lane",
  )
  subs_issuer[0] = {
    tool_id: "moon-prove",
    control_kind: "positive",
    receipt_bytes: untrusted_b,
    expected_envelope_sha256: untrusted_e,
  }
  let rep_issuer = evaluate_q16_formal_qa_suite(
    subs_issuer,
    q16_wb_honest_uninstalled_claims(),
    gv,
    att,
    expected_tree_oid=tree,
    expected_dirty_count=0,
    expected_toolchain_digest=tc_digest,
    read_store=Some(rs_issuer),
    run_ci_oracle=true,
  )
  assert_false(rep_issuer.ok)
  assert_true(
    rep_issuer.reasons.iter().any(fn(r) { r.contains("UnauthorizedIssuer") }),
  )

  // 2. Empty expected_envelope_sha256 -> Q16[missing-expected-envelope] (ZERO self-hash fallback)
  let (subs_noenv, rs_noenv) = q16_wb_build_full_10_tool_submissions(
    tree, tc_digest,
  )
  subs_noenv[0] = { ..subs_noenv[0], expected_envelope_sha256: "" }
  let rep_noenv = evaluate_q16_formal_qa_suite(
    subs_noenv,
    q16_wb_honest_uninstalled_claims(),
    gv,
    att,
    expected_tree_oid=tree,
    expected_dirty_count=0,
    expected_toolchain_digest=tc_digest,
    read_store=Some(rs_noenv),
    run_ci_oracle=true,
  )
  assert_false(rep_noenv.ok)
  assert_true(
    rep_noenv.reasons.iter().any(fn(r) {
      r.contains("Q16[missing-expected-envelope]")
    }),
  )

  // 3. Cross-tool replay (z3 receipt submitted under cvc5)
  let (subs_xtool, rs_xtool) = q16_wb_build_full_10_tool_submissions(
    tree, tc_digest,
  )
  let (z3_b, z3_e) = q16_wb_make_control_receipt(
    "z3",
    "positive",
    @ev.Proved,
    tree,
    tc_digest,
    rs_xtool,
  )
  for idx in 0..<subs_xtool.length() {
    if subs_xtool[idx].tool_id == "cvc5" &&
      subs_xtool[idx].control_kind == "positive" {
      subs_xtool[idx] = {
        tool_id: "cvc5",
        control_kind: "positive",
        receipt_bytes: z3_b,
        expected_envelope_sha256: z3_e,
      }
    }
  }
  let rep_xtool = evaluate_q16_formal_qa_suite(
    subs_xtool,
    q16_wb_honest_uninstalled_claims(),
    gv,
    att,
    expected_tree_oid=tree,
    expected_dirty_count=0,
    expected_toolchain_digest=tc_digest,
    read_store=Some(rs_xtool),
    run_ci_oracle=true,
  )
  assert_false(rep_xtool.ok)
  assert_true(
    rep_xtool.reasons.iter().any(fn(r) {
      r.contains("Q16[tool-backend-mismatch]")
    }),
  )

  // 4. Positive receipt replayed as negative control -> polarity + duplicate pos/neg rejected
  let (subs_pol, rs_pol) = q16_wb_build_full_10_tool_submissions(
    tree, tc_digest,
  )
  subs_pol[1] = {
    tool_id: subs_pol[0].tool_id,
    control_kind: "negative",
    receipt_bytes: subs_pol[0].receipt_bytes,
    expected_envelope_sha256: subs_pol[0].expected_envelope_sha256,
  }
  let rep_pol = evaluate_q16_formal_qa_suite(
    subs_pol,
    q16_wb_honest_uninstalled_claims(),
    gv,
    att,
    expected_tree_oid=tree,
    expected_dirty_count=0,
    expected_toolchain_digest=tc_digest,
    read_store=Some(rs_pol),
    run_ci_oracle=true,
  )
  assert_false(rep_pol.ok)
  assert_true(
    rep_pol.reasons.iter().any(fn(r) {
      r.contains("Q16[control-polarity-mismatch]")
    }),
  )
  assert_true(
    rep_pol.reasons.iter().any(fn(r) {
      r.contains("Q16[duplicate-pos-neg-receipt]")
    }),
  )

  // 5. Toolchain digest mismatch
  let (subs_tc, rs_tc) = q16_wb_build_full_10_tool_submissions(tree, tc_digest)
  let (bad_tc_b, bad_tc_e) = q16_wb_make_control_receipt(
    "moon-prove",
    "positive",
    @ev.Proved,
    tree,
    "tc:sha256:" + q16_wb_sha64("different-toolchain-lock"),
    rs_tc,
  )
  subs_tc[0] = {
    tool_id: "moon-prove",
    control_kind: "positive",
    receipt_bytes: bad_tc_b,
    expected_envelope_sha256: bad_tc_e,
  }
  let rep_tc = evaluate_q16_formal_qa_suite(
    subs_tc,
    q16_wb_honest_uninstalled_claims(),
    gv,
    att,
    expected_tree_oid=tree,
    expected_dirty_count=0,
    expected_toolchain_digest=tc_digest,
    read_store=Some(rs_tc),
    run_ci_oracle=true,
  )
  assert_false(rep_tc.ok)
  assert_true(
    rep_tc.reasons.iter().any(fn(r) {
      r.contains("Q16[toolchain-digest-mismatch]")
    }),
  )

  // 6. Smuggled uninstalled tool inside manifest installed_tool_controls
  let smuggled_manifest =
    "{\"schema\":\"silverfire-formal-qa-manifest/1\",\"installed_tool_controls\":[{\"tool_id\":\"easycrypt\",\"observed_verdict\":\"proved\"}],\"uninstalled_disclosures\":[]}"
  let smuggled_claims = match
    parse_q16_uninstalled_claims_from_manifest_json(smuggled_manifest) {
    Ok(xs) => xs
    Err(e) => fail("expected smuggled manifest parse, got: " + e)
  }
  let (subs_smug, rs_smug) = q16_wb_build_full_10_tool_submissions(
    tree, tc_digest,
  )
  let rep_smuggled = evaluate_q16_formal_qa_suite(
    subs_smug,
    smuggled_claims,
    gv,
    att,
    expected_tree_oid=tree,
    expected_dirty_count=0,
    expected_toolchain_digest=tc_digest,
    read_store=Some(rs_smug),
    run_ci_oracle=true,
  )
  assert_false(rep_smuggled.ok)
  assert_eq(rep_smuggled.uninstalled_falsely_credited, 1)
  assert_true(
    rep_smuggled.reasons.iter().any(fn(r) {
      r.contains("Q16[uninstalled-tool-credit-rejected]")
    }),
  )

  // 7. Direct receipt submission for uninstalled T-OWN-02 tool jasmin-ct
  let (subs_uninst_rec, rs_uninst_rec) = q16_wb_build_full_10_tool_submissions(
    tree, tc_digest,
  )
  let (jct_b, jct_e) = q16_wb_make_control_receipt(
    "jasmin-ct",
    "positive",
    @ev.Passed,
    tree,
    tc_digest,
    rs_uninst_rec,
  )
  subs_uninst_rec.push({
    tool_id: "jasmin-ct",
    control_kind: "positive",
    receipt_bytes: jct_b,
    expected_envelope_sha256: jct_e,
  })
  let rep_uninst_rec = evaluate_q16_formal_qa_suite(
    subs_uninst_rec,
    q16_wb_honest_uninstalled_claims(),
    gv,
    att,
    expected_tree_oid=tree,
    expected_dirty_count=0,
    expected_toolchain_digest=tc_digest,
    read_store=Some(rs_uninst_rec),
    run_ci_oracle=true,
  )
  assert_false(rep_uninst_rec.ok)
  assert_eq(rep_uninst_rec.uninstalled_falsely_credited, 1)

  // 8. Q11-20 simulated forged-pass boundary (whitebox-only test; zero production override flags)
  let fh_neg = run_forged_and_honest_verifier_suite(
    tree,
    simulate_forged_pass_boundary=Some("witness"),
  )
  assert_false(fh_neg.ok)
  assert_eq(fh_neg.forged_accepted_count, 1)

  // 9. Q11-19 simulated escaped fault (whitebox-only test; zero production override flags)
  let escaped_entries = default_q11_planted_fault_matrix()
  escaped_entries[0] = {
    fault_id: "PF-Q11-01",
    description: "Simulated escaped fault",
    kind: SimulatedEscapedFault,
  }
  let pf_esc = run_planted_fault_matrix(
    escaped_entries,
    default_q11_expected_tsv(),
    tree,
  )
  assert_false(pf_esc.ok)
  assert_eq(pf_esc.escaped_fault_count, 1)

  // 10. All-zero tree OID & dirty workspace rejected
  let (subs_zero, rs_zero) = q16_wb_build_full_10_tool_submissions(
    tree, tc_digest,
  )
  let rep_zero = evaluate_q16_formal_qa_suite(
    subs_zero,
    q16_wb_honest_uninstalled_claims(),
    gv,
    att,
    expected_tree_oid=q16_wb_tree40("0"),
    expected_dirty_count=0,
    expected_toolchain_digest=tc_digest,
    read_store=Some(rs_zero),
    run_ci_oracle=true,
  )
  assert_false(rep_zero.ok)
  assert_true(
    rep_zero.reasons.iter().any(fn(r) {
      r.contains("Q16[invalid-expected-tree]")
    }),
  )
}

///|
test "W4-08 negative: empty reads, nominal --qa command, incidental negative failure, and swapped tool case fail closed" {
  let (_, gv, att) = q16_wb_make_verifier()
  let tree = q16_wb_tree40("f")
  let tc_digest = "tc:sha256:" + q16_wb_sha64("toolchain-lock-v1")

  // 1. Empty reads on a negative control receipt -> Q16[empty-control-reads]
  let (subs_empty, rs_empty) = q16_wb_build_full_10_tool_submissions(
    tree, tc_digest,
  )
  let (emp_b, emp_e) = q16_wb_make_control_receipt(
    "moon-prove",
    "negative",
    @ev.Disproved,
    tree,
    tc_digest,
    rs_empty,
    exit_code=1,
    empty_reads=true,
  )
  subs_empty[1] = {
    tool_id: "moon-prove",
    control_kind: "negative",
    receipt_bytes: emp_b,
    expected_envelope_sha256: emp_e,
  }
  let rep_empty = evaluate_q16_formal_qa_suite(
    subs_empty,
    q16_wb_honest_uninstalled_claims(),
    gv,
    att,
    expected_tree_oid=tree,
    expected_dirty_count=0,
    expected_toolchain_digest=tc_digest,
    read_store=Some(rs_empty),
    run_ci_oracle=true,
  )
  assert_false(rep_empty.ok)
  assert_true(
    rep_empty.reasons.iter().any(fn(r) {
      r.contains("Q16[empty-control-reads]")
    }),
  )

  // 2. Nominal `--qa` placeholder command -> Q16[nominal-or-missing-command]
  let (subs_qa, rs_qa) = q16_wb_build_full_10_tool_submissions(tree, tc_digest)
  let (qa_b, qa_e) = q16_wb_make_control_receipt(
    "quint",
    "negative",
    @ev.Counterexample,
    tree,
    tc_digest,
    rs_qa,
    exit_code=1,
    command_override=Some(["quint", "--qa", "negative"]),
  )
  subs_qa[3] = {
    tool_id: "quint",
    control_kind: "negative",
    receipt_bytes: qa_b,
    expected_envelope_sha256: qa_e,
  }
  let rep_qa = evaluate_q16_formal_qa_suite(
    subs_qa,
    q16_wb_honest_uninstalled_claims(),
    gv,
    att,
    expected_tree_oid=tree,
    expected_dirty_count=0,
    expected_toolchain_digest=tc_digest,
    read_store=Some(rs_qa),
    run_ci_oracle=true,
  )
  assert_false(rep_qa.ok)
  assert_true(
    rep_qa.reasons.iter().any(fn(r) {
      r.contains("Q16[nominal-or-missing-command]")
    }),
  )

  // 3. Incidental tool failure (wrong exit code 127 + command not found) -> Q16[negative-control-diagnostic-mismatch]
  let (subs_inc, rs_inc) = q16_wb_build_full_10_tool_submissions(tree, tc_digest)
  let (inc_b, inc_e) = q16_wb_make_control_receipt(
    "lean4",
    "negative",
    @ev.Failed,
    tree,
    tc_digest,
    rs_inc,
    exit_code=127,
    observed_diag_override=Some("sh: 1: lean: command not found"),
  )
  subs_inc[5] = {
    tool_id: "lean4",
    control_kind: "negative",
    receipt_bytes: inc_b,
    expected_envelope_sha256: inc_e,
  }
  let rep_inc = evaluate_q16_formal_qa_suite(
    subs_inc,
    q16_wb_honest_uninstalled_claims(),
    gv,
    att,
    expected_tree_oid=tree,
    expected_dirty_count=0,
    expected_toolchain_digest=tc_digest,
    read_store=Some(rs_inc),
    run_ci_oracle=true,
  )
  assert_false(rep_inc.ok)
  assert_true(
    rep_inc.reasons.iter().any(fn(r) {
      r.contains("Q16[negative-control-diagnostic-mismatch]")
    }),
  )

  // 4. Generic `"planted-fault-caught"` expected diagnostic -> rejected
  let (subs_gen, rs_gen) = q16_wb_build_full_10_tool_submissions(tree, tc_digest)
  let (gen_b, gen_e) = q16_wb_make_control_receipt(
    "mars",
    "negative",
    @ev.Failed,
    tree,
    tc_digest,
    rs_gen,
    exit_code=1,
    expected_diag_override=Some("planted-fault-caught"),
    observed_diag_override=Some("planted-fault-caught"),
  )
  subs_gen[7] = {
    tool_id: "mars",
    control_kind: "negative",
    receipt_bytes: gen_b,
    expected_envelope_sha256: gen_e,
  }
  let rep_gen = evaluate_q16_formal_qa_suite(
    subs_gen,
    q16_wb_honest_uninstalled_claims(),
    gv,
    att,
    expected_tree_oid=tree,
    expected_dirty_count=0,
    expected_toolchain_digest=tc_digest,
    read_store=Some(rs_gen),
    run_ci_oracle=true,
  )
  assert_false(rep_gen.ok)
  assert_true(
    rep_gen.reasons.iter().any(fn(r) {
      r.contains("Q16[negative-control-diagnostic-mismatch]")
    }),
  )

  // 5. Swapped case across tools: cbmc fault-id + wrong method on z3 -> Q16[swapped-control-case]
  let (subs_swap, rs_swap) = q16_wb_build_full_10_tool_submissions(
    tree, tc_digest,
  )
  let (swap_b, swap_e) = q16_wb_make_control_receipt(
    "z3",
    "negative",
    @ev.Counterexample,
    tree,
    tc_digest,
    rs_swap,
    exit_code=1,
    fault_id_override=Some("Q16-NEG-CBMC"),
    method_override="formal-qa-cbmc-negative",
  )
  for idx in 0..<subs_swap.length() {
    if subs_swap[idx].tool_id == "z3" &&
      subs_swap[idx].control_kind == "negative" {
      subs_swap[idx] = {
        tool_id: "z3",
        control_kind: "negative",
        receipt_bytes: swap_b,
        expected_envelope_sha256: swap_e,
      }
    }
  }
  let rep_swap = evaluate_q16_formal_qa_suite(
    subs_swap,
    q16_wb_honest_uninstalled_claims(),
    gv,
    att,
    expected_tree_oid=tree,
    expected_dirty_count=0,
    expected_toolchain_digest=tc_digest,
    read_store=Some(rs_swap),
    run_ci_oracle=true,
  )
  assert_false(rep_swap.ok)
  assert_true(
    rep_swap.reasons.iter().any(fn(r) {
      r.contains("Q16[swapped-control-case]")
    }),
  )
}

///|
test "W4-08 r3: reject joint expected+observed unrelated diagnostic relabeling, unauthorized exit code (2 on z3), unauthorized verdict on quint, and version-only command" {
  let (_, gv, att) = q16_wb_make_verifier()
  let tree = q16_wb_tree40("d")
  let tc_digest = "tc:sha256:" + q16_wb_sha64("toolchain-w408-r3")

  // 1. Astra reproducer: BOTH expected-diagnostic and observed-diagnostic set to "unrelated configuration mismatch" on z3 -> REJECT!
  let (subs_relabel, rs_relabel) = q16_wb_build_full_10_tool_submissions(
    tree, tc_digest,
  )
  let (rel_b, rel_e) = q16_wb_make_control_receipt(
    "z3",
    "negative",
    @ev.Counterexample,
    tree,
    tc_digest,
    rs_relabel,
    exit_code=1,
    expected_diag_override=Some("unrelated configuration mismatch"),
    observed_diag_override=Some("unrelated configuration mismatch"),
  )
  for idx in 0..<subs_relabel.length() {
    if subs_relabel[idx].tool_id == "z3" &&
      subs_relabel[idx].control_kind == "negative" {
      subs_relabel[idx] = {
        tool_id: "z3",
        control_kind: "negative",
        receipt_bytes: rel_b,
        expected_envelope_sha256: rel_e,
      }
    }
  }
  let rep_rel = evaluate_q16_formal_qa_suite(
    subs_relabel,
    q16_wb_honest_uninstalled_claims(),
    gv,
    att,
    expected_tree_oid=tree,
    expected_dirty_count=0,
    expected_toolchain_digest=tc_digest,
    read_store=Some(rs_relabel),
    run_ci_oracle=true,
  )
  assert_false(rep_rel.ok)
  assert_eq(rep_rel.installed_verified_count, 9)
  assert_true(
    rep_rel.reasons.iter().any(fn(r) {
      r.contains("Q16[negative-control-diagnostic-mismatch]")
    }),
  )

  // 2. Unauthorized exit code: BOTH expected-exit-code and exit_code set to 2 on z3 (checker allows only [1]) -> REJECT with Q16[negative-control-exit-mismatch]!
  let (subs_ex2, rs_ex2) = q16_wb_build_full_10_tool_submissions(tree, tc_digest)
  let (ex2_b, ex2_e) = q16_wb_make_control_receipt(
    "z3",
    "negative",
    @ev.Counterexample,
    tree,
    tc_digest,
    rs_ex2,
    exit_code=2,
    expected_exit_override=Some(2),
  )
  for idx in 0..<subs_ex2.length() {
    if subs_ex2[idx].tool_id == "z3" && subs_ex2[idx].control_kind == "negative" {
      subs_ex2[idx] = {
        tool_id: "z3",
        control_kind: "negative",
        receipt_bytes: ex2_b,
        expected_envelope_sha256: ex2_e,
      }
    }
  }
  let rep_ex2 = evaluate_q16_formal_qa_suite(
    subs_ex2,
    q16_wb_honest_uninstalled_claims(),
    gv,
    att,
    expected_tree_oid=tree,
    expected_dirty_count=0,
    expected_toolchain_digest=tc_digest,
    read_store=Some(rs_ex2),
    run_ci_oracle=true,
  )
  assert_false(rep_ex2.ok)
  assert_eq(rep_ex2.installed_verified_count, 9)
  assert_true(
    rep_ex2.reasons.iter().any(fn(r) {
      r.contains("Q16[negative-control-exit-mismatch]")
    }),
  )

  // 3. Unauthorized negative verdict: quint with result=Failed (must be counterexample or disproved) -> REJECT!
  let (subs_qv, rs_qv) = q16_wb_build_full_10_tool_submissions(tree, tc_digest)
  let (qv_b, qv_e) = q16_wb_make_control_receipt(
    "quint",
    "negative",
    @ev.Failed,
    tree,
    tc_digest,
    rs_qv,
    exit_code=1,
  )
  for idx in 0..<subs_qv.length() {
    if subs_qv[idx].tool_id == "quint" &&
      subs_qv[idx].control_kind == "negative" {
      subs_qv[idx] = {
        tool_id: "quint",
        control_kind: "negative",
        receipt_bytes: qv_b,
        expected_envelope_sha256: qv_e,
      }
    }
  }
  let rep_qv = evaluate_q16_formal_qa_suite(
    subs_qv,
    q16_wb_honest_uninstalled_claims(),
    gv,
    att,
    expected_tree_oid=tree,
    expected_dirty_count=0,
    expected_toolchain_digest=tc_digest,
    read_store=Some(rs_qv),
    run_ci_oracle=true,
  )
  assert_false(rep_qv.ok)
  assert_eq(rep_qv.installed_verified_count, 9)

  // 4. Version-only command on positive control: ["z3", "--version", "qa/z3/positive_target.txt"] -> REJECT with Q16[nominal-or-missing-command]!
  let (subs_ver, rs_ver) = q16_wb_build_full_10_tool_submissions(tree, tc_digest)
  let (ver_b, ver_e) = q16_wb_make_control_receipt(
    "z3",
    "positive",
    @ev.Proved,
    tree,
    tc_digest,
    rs_ver,
    exit_code=0,
    command_override=Some(["z3", "--version", "qa/z3/positive_target.txt"]),
  )
  for idx in 0..<subs_ver.length() {
    if subs_ver[idx].tool_id == "z3" && subs_ver[idx].control_kind == "positive" {
      subs_ver[idx] = {
        tool_id: "z3",
        control_kind: "positive",
        receipt_bytes: ver_b,
        expected_envelope_sha256: ver_e,
      }
    }
  }
  let rep_ver = evaluate_q16_formal_qa_suite(
    subs_ver,
    q16_wb_honest_uninstalled_claims(),
    gv,
    att,
    expected_tree_oid=tree,
    expected_dirty_count=0,
    expected_toolchain_digest=tc_digest,
    read_store=Some(rs_ver),
    run_ci_oracle=true,
  )
  assert_false(rep_ver.ok)
  assert_true(
    rep_ver.reasons.iter().any(fn(r) {
      r.contains("Q16[nominal-or-missing-command]")
    }),
  )
}

///|
test "W4-08 fu: reject MARS-E001, MARS-E0910 digit-boundary bypass, DRWATT-E001, OPENSPEC-E001, and non-sorryAx lean4" {
  let (_, gv, att) = q16_wb_make_verifier()
  let tree = q16_wb_tree40("e")
  let tc_digest = "tc:sha256:" + q16_wb_sha64("toolchain-w408-fu")

  let run_neg_diag_probe = fn(
    tool_id : String,
    diag : String,
    verdict : @ev.EvidenceStatus,
  ) -> Q16FormalQaReport {
    let (subs, rs) = q16_wb_build_full_10_tool_submissions(tree, tc_digest)
    let ec = if tool_id == "drwatt" { 2 } else { 1 }
    let (rb, re) = q16_wb_make_control_receipt(
      tool_id,
      "negative",
      verdict,
      tree,
      tc_digest,
      rs,
      exit_code=ec,
      expected_exit_override=Some(ec),
      expected_diag_override=Some(diag),
      observed_diag_override=Some(diag),
    )
    for idx in 0..<subs.length() {
      if subs[idx].tool_id == tool_id && subs[idx].control_kind == "negative" {
        subs[idx] = {
          tool_id,
          control_kind: "negative",
          receipt_bytes: rb,
          expected_envelope_sha256: re,
        }
      }
    }
    evaluate_q16_formal_qa_suite(
      subs,
      q16_wb_honest_uninstalled_claims(),
      gv,
      att,
      expected_tree_oid=tree,
      expected_dirty_count=0,
      expected_toolchain_digest=tc_digest,
      read_store=Some(rs),
      run_ci_oracle=true,
    )
  }

  // Astra exact probe: BOTH expected and observed on mars set to "MARS-E001: unrelated parse error"
  let rep_e001 = run_neg_diag_probe(
    "mars",
    "MARS-E001: unrelated parse error",
    @ev.Failed,
  )
  assert_false(rep_e001.ok)
  assert_eq(rep_e001.installed_verified_count, 9)
  assert_true(
    rep_e001.reasons
    .iter()
    .any(fn(r) { r.contains("Q16[negative-control-diagnostic-mismatch]") }),
  )

  // Digit boundary probe: "MARS-E0910: wrong code" must NOT match "MARS-E091"
  let rep_e0910 = run_neg_diag_probe(
    "mars",
    "MARS-E0910: wrong code",
    @ev.Failed,
  )
  assert_false(rep_e0910.ok)
  assert_eq(rep_e0910.installed_verified_count, 9)
  assert_true(
    rep_e0910.reasons
    .iter()
    .any(fn(r) { r.contains("Q16[negative-control-diagnostic-mismatch]") }),
  )

  // Generic prefix removal: DRWATT-E001, OPENSPEC-E001, lean4 type mismatch
  let rep_dw = run_neg_diag_probe(
    "drwatt",
    "DRWATT-E001: unrelated failure",
    @ev.Failed,
  )
  assert_false(rep_dw.ok)
  assert_eq(rep_dw.installed_verified_count, 9)
  assert_true(
    rep_dw.reasons
    .iter()
    .any(fn(r) { r.contains("Q16[negative-control-diagnostic-mismatch]") }),
  )

  let rep_os = run_neg_diag_probe(
    "openspec",
    "OPENSPEC-E001: unrelated failure",
    @ev.Failed,
  )
  assert_false(rep_os.ok)
  assert_eq(rep_os.installed_verified_count, 9)
  assert_true(
    rep_os.reasons
    .iter()
    .any(fn(r) { r.contains("Q16[negative-control-diagnostic-mismatch]") }),
  )

  let rep_lean = run_neg_diag_probe(
    "lean4",
    "type mismatch",
    @ev.Failed,
  )
  assert_false(rep_lean.ok)
  assert_eq(rep_lean.installed_verified_count, 9)
  assert_true(
    rep_lean.reasons
    .iter()
    .any(fn(r) { r.contains("Q16[negative-control-diagnostic-mismatch]") }),
  )
}

///|
test "W4-08 fu2: reject Astra OpenSpec ScenarioUnrelated, Moon Failed goals: 0, CBMC VERIFICATION FAILED_OTHER, and all substring/zero-count spoofs" {
  let (_, gv, att) = q16_wb_make_verifier()
  let tree = q16_wb_tree40("f")
  let tc_digest = "tc:sha256:" + q16_wb_sha64("toolchain-w408-fu2")

  let probe = fn(
    tool_id : String,
    diag : String,
    verdict : @ev.EvidenceStatus,
  ) -> Q16FormalQaReport {
    let (subs, rs) = q16_wb_build_full_10_tool_submissions(tree, tc_digest)
    let ec = if tool_id == "cbmc" {
      10
    } else if tool_id == "drwatt" {
      2
    } else {
      1
    }
    let (rb, re) = q16_wb_make_control_receipt(
      tool_id,
      "negative",
      verdict,
      tree,
      tc_digest,
      rs,
      exit_code=ec,
      expected_exit_override=Some(ec),
      expected_diag_override=Some(diag),
      observed_diag_override=Some(diag),
    )
    for idx in 0..<subs.length() {
      if subs[idx].tool_id == tool_id && subs[idx].control_kind == "negative" {
        subs[idx] = {
          tool_id,
          control_kind: "negative",
          receipt_bytes: rb,
          expected_envelope_sha256: re,
        }
      }
    }
    evaluate_q16_formal_qa_suite(
      subs,
      q16_wb_honest_uninstalled_claims(),
      gv,
      att,
      expected_tree_oid=tree,
      expected_dirty_count=0,
      expected_toolchain_digest=tc_digest,
      read_store=Some(rs),
      run_ci_oracle=true,
    )
  }

  let bad_cases : Array[(String, String, @ev.EvidenceStatus)] = [
    // Astra's 3 exact W4-08 probes:
    ("openspec", "ScenarioUnrelated", @ev.Failed),
    ("moon-prove", "Failed goals: 0", @ev.Disproved),
    ("cbmc", "VERIFICATION FAILED_OTHER", @ev.Counterexample),
    // Additional strict structural & zero-count & boundary probes:
    ("openspec", "Scenario", @ev.Failed),
    (
      "openspec",
      "[ERROR] auditor-interface/spec.md: ADDED \"Q04-01\" must include at least one scenario_OTHER",
      @ev.Failed,
    ),
    ("moon-prove", "Failed goals: 00", @ev.Disproved),
    ("moon-prove", "Failed goals: 01", @ev.Disproved),
    ("moon-prove", "Failed goals: 1_OTHER", @ev.Disproved),
    ("moon-prove", "Failed goals: 2/1", @ev.Disproved),
    ("cbmc", "VERIFICATION FAILED: unrelated", @ev.Counterexample),
    (
      "cbmc",
      "** 0 of 10 failed | VERIFICATION FAILED",
      @ev.Counterexample,
    ),
    (
      "cbmc",
      "** 11 of 10 failed | VERIFICATION FAILED",
      @ev.Counterexample,
    ),
    ("quint", "[violation]_OTHER", @ev.Counterexample),
    ("quint", "[violation] unrelated", @ev.Counterexample),
    ("lean4", "sorryAx", @ev.Failed),
    ("lean4", "sorryAx_other", @ev.Failed),
    (
      "lean4",
      "qa/lean4/negative.lean:4:0: error: MARS NEG: forbidden sorryAx_other",
      @ev.Failed,
    ),
    ("mars", "MARS-E001: unrelated parse error", @ev.Failed),
    ("mars", "MARS-E0910: wrong code", @ev.Failed),
    ("mars", "MARS-E091: unrelated", @ev.Failed),
    ("mars", "error[MARS-E091]: unrelated", @ev.Failed),
    (
      "drwatt",
      "SEL-001: statement must match a supported EARS sentence_OTHER",
      @ev.Failed,
    ),
    ("drwatt", ": statement must match a supported EARS sentence", @ev.Failed),
    ("z3", "check annotation that says unsat", @ev.Counterexample),
    (
      "z3",
      "(error \"line 34 column 10: check annotation that says unsat\") trailing",
      @ev.Counterexample,
    ),
    ("cvc5", "Expected result unsat but got sat", @ev.Counterexample),
    (
      "cvc5",
      "(error \"Expected result unsat but got sat\")_OTHER",
      @ev.Counterexample,
    ),
    ("bitwuzla", "'sat' but status is 'unsat'", @ev.Counterexample),
    (
      "bitwuzla",
      "[error] qa/bitwuzla/negative.smt2:34:11: 'sat' but status is 'unsat'_OTHER",
      @ev.Counterexample,
    ),
  ]

  for item in bad_cases {
    let (tool_id, diag, verdict) = item
    let rep = probe(tool_id, diag, verdict)
    assert_false(rep.ok)
    assert_eq(rep.installed_verified_count, 9)
    assert_true(
      rep.reasons
      .iter()
      .any(fn(r) { r.contains("Q16[negative-control-diagnostic-mismatch]") }),
    )
  }
}

///|
test "W4-08 fu3 pure: require complete normalized diagnostic equality with zero substring matching" {
  let (_, gv, att) = q16_wb_make_verifier()
  let tree = q16_wb_tree40("9")
  let tc_digest = "tc:sha256:" + q16_wb_sha64("toolchain-w408-fu3")

  let probe_pair = fn(
    tool_id : String,
    exp_diag : String,
    obs_diag : String,
    verdict : @ev.EvidenceStatus,
  ) -> Q16FormalQaReport {
    let (subs, rs) = q16_wb_build_full_10_tool_submissions(tree, tc_digest)
    let ec = if tool_id == "cbmc" { 10 } else { 1 }
    let (rb, re) = q16_wb_make_control_receipt(
      tool_id,
      "negative",
      verdict,
      tree,
      tc_digest,
      rs,
      exit_code=ec,
      expected_exit_override=Some(ec),
      expected_diag_override=Some(exp_diag),
      observed_diag_override=Some(obs_diag),
    )
    for idx in 0..<subs.length() {
      if subs[idx].tool_id == tool_id && subs[idx].control_kind == "negative" {
        subs[idx] = {
          tool_id,
          control_kind: "negative",
          receipt_bytes: rb,
          expected_envelope_sha256: re,
        }
      }
    }
    evaluate_q16_formal_qa_suite(
      subs,
      q16_wb_honest_uninstalled_claims(),
      gv,
      att,
      expected_tree_oid=tree,
      expected_dirty_count=0,
      expected_toolchain_digest=tc_digest,
      read_store=Some(rs),
      run_ci_oracle=true,
    )
  }

  let mismatch_pairs : Array[(String, String, String, @ev.EvidenceStatus)] = [
    // Astra's exact W4-08 fu2 reproducer: "Failed goals: 1" vs "Failed goals: 10"
    ("moon-prove", "Failed goals: 1", "Failed goals: 10", @ev.Disproved),
    ("moon-prove", "Failed goals: 2", "Failed goals: 20", @ev.Disproved),
    // Prefix/suffix substring mismatch on CBMC:
    (
      "cbmc",
      "VERIFICATION FAILED",
      "** 11 of 75 failed (3 iterations) | VERIFICATION FAILED",
      @ev.Counterexample,
    ),
    // Prefix substring mismatch on Quint:
    (
      "quint",
      "[violation] Found an issue",
      "[violation] Found an issue (29ms at 34 traces/second).",
      @ev.Counterexample,
    ),
  ]

  for item in mismatch_pairs {
    let (tool_id, exp_diag, obs_diag, verdict) = item
    let rep = probe_pair(tool_id, exp_diag, obs_diag, verdict)
    assert_false(rep.ok)
    assert_eq(rep.installed_verified_count, 9)
    assert_true(
      rep.reasons
      .iter()
      .any(fn(r) { r.contains("Q16[negative-control-diagnostic-mismatch]") }),
    )
  }

  // Positive: complete normalized equality passes (whitespace-normalized)
  let rep_ok = probe_pair(
    "quint",
    "[violation] Found an issue (29ms at 34 traces/second).",
    "  [violation]  Found   an issue (29ms at 34 traces/second).  ",
    @ev.Counterexample,
  )
  assert_true(rep_ok.ok)
  assert_eq(rep_ok.installed_verified_count, 10)
}
