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
fn q16_wb_make_control_receipt(
  tool_id : String,
  control_kind : String,
  result : @ev.EvidenceStatus,
  tree : String,
  tc_digest : String,
  dirty_count? : Int = 0,
  issuer_id? : String = "q16-qa-runner",
  backend_override? : String = "",
  polarity_override? : String = "",
  exit_code? : Int = 0,
) -> (Bytes, String) {
  let backend = if backend_override == "" { tool_id } else { backend_override }
  let polarity = if polarity_override == "" {
    control_kind
  } else {
    polarity_override
  }
  let target = if control_kind == "positive" {
    "qa/" + tool_id + "/positive_target"
  } else {
    "qa/" + tool_id + "/negative_planted_bug"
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
      row="QA-" + tool_id + "-" + control_kind,
      method_name="formal-qa-" + control_kind,
      backend~,
      checker_digest=q16_wb_sha64("mars1-q16-checker"),
      toolchain_digest=tc_digest,
      limits={ timeout_s: 120, memory_mb: Some(8192), cpu_cores: Some(4) },
      reads=[],
      attachments=[],
      per_goal_axioms=[],
      named_assumptions=[],
      issuer={ id: issuer_id, role: @ev.BackendLane },
      provenance={
        started_at: "2026-12-20T04:00:00Z",
        finished_at: "2026-12-20T04:00:02Z",
        exit_code,
        tool: backend,
        command: [backend, "--qa", control_kind],
        host: "tyr",
      },
      extensions=[
        { key: "x-qa.control_kind", value: @ev.ExtString(polarity) },
        { key: "x-qa.target_path", value: @ev.ExtString(target) },
        {
          key: "x-qa.diagnostic_excerpt",
          value: @ev.ExtString(
            if control_kind == "positive" {
              "ok"
            } else {
              "planted-fault-caught"
            },
          ),
        },
      ],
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
) -> Array[Q16ReceiptSubmission] {
  let out : Array[Q16ReceiptSubmission] = []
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
    let neg_exit = if tool == "z3" || tool == "cvc5" || tool == "bitwuzla" {
      0
    } else {
      1
    }
    let (pos_bytes, pos_env) = q16_wb_make_control_receipt(
      tool,
      "positive",
      pos_res,
      tree,
      tc_digest,
      exit_code=0,
    )
    let (neg_bytes, neg_env) = q16_wb_make_control_receipt(
      tool,
      "negative",
      neg_res,
      tree,
      tc_digest,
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
  out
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
  let subs = q16_wb_build_full_10_tool_submissions(tree, tc_digest)
  let claims = q16_wb_honest_uninstalled_claims()
  let rep = evaluate_q16_formal_qa_suite(
    subs,
    claims,
    gv,
    att,
    expected_tree_oid=tree,
    expected_dirty_count=0,
    expected_toolchain_digest=tc_digest,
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
  let subs_drop_neg = q16_wb_build_full_10_tool_submissions(tree, tc_digest).filter(fn(
    s,
  ) {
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
  let rep_uninst = evaluate_q16_formal_qa_suite(
    q16_wb_build_full_10_tool_submissions(tree, tc_digest),
    claims_forged,
    gv,
    att,
    expected_tree_oid=tree,
    expected_dirty_count=0,
    expected_toolchain_digest=tc_digest,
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
  let subs_bad_env = q16_wb_build_full_10_tool_submissions(tree, tc_digest)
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
    run_ci_oracle=true,
  )
  assert_false(rep_env.ok)
  assert_true(
    rep_env.reasons.iter().any(fn(r) { r.contains("Q16[receipt-verification-failed]") }),
  )

  // 2. Reissued receipt with stale tree OID
  let subs_stale = q16_wb_build_full_10_tool_submissions(tree, tc_digest)
  let (stale_bytes, stale_env) = q16_wb_make_control_receipt(
    "moon-prove",
    "positive",
    @ev.Proved,
    stale_tree,
    tc_digest,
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
    run_ci_oracle=true,
  )
  assert_false(rep_stale.ok)
  assert_true(
    rep_stale.reasons.iter().any(fn(r) { r.contains("Q16[tree-mismatch]") }),
  )

  // 3. Reissued receipt with dirty_count == 1
  let subs_dirty = q16_wb_build_full_10_tool_submissions(tree, tc_digest)
  let (dirty_bytes, dirty_env) = q16_wb_make_control_receipt(
    "moon-prove",
    "positive",
    @ev.Proved,
    tree,
    tc_digest,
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
    run_ci_oracle=true,
  )
  assert_false(rep_dirty.ok)
  assert_true(
    rep_dirty.reasons.iter().any(fn(r) { r.contains("Q16[dirty-tree-rejected]") }),
  )

  // 4. Negative control with ToolError (inconclusive crash must NOT count as catching planted bug)
  let subs_toolerr = q16_wb_build_full_10_tool_submissions(tree, tc_digest)
  let (err_bytes, err_env) = q16_wb_make_control_receipt(
    "moon-prove",
    "negative",
    @ev.ToolError,
    tree,
    tc_digest,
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
    run_ci_oracle=true,
  )
  assert_false(rep_toolerr.ok)
  assert_true(
    rep_toolerr.reasons.iter().any(fn(r) {
      r.contains("Q16[negative-control-not-caught]")
    }),
  )

  // 5. Poisoned cache divergence in live Q11-21 oracle fails the suite
  let rep_poison = evaluate_q16_formal_qa_suite(
    q16_wb_build_full_10_tool_submissions(tree, tc_digest),
    q16_wb_honest_uninstalled_claims(),
    gv,
    att,
    expected_tree_oid=tree,
    expected_dirty_count=0,
    expected_toolchain_digest=tc_digest,
    run_ci_oracle=true,
    ci_inject_stale_cache_poisoning=true,
  )
  assert_false(rep_poison.ok)
  assert_false(rep_poison.cached_vs_fresh_ok)

  // 6. Unguarded planted fault in Q11-22 fails the suite
  let unguarded_entries = default_q11_planted_fault_matrix()
  unguarded_entries.push({
    fault_id: "PF-Q16-UNGUARDED",
    description: "Unlisted planted fault",
    kind: MissingAssumedPropWitness,
  })
  let rep_ung = evaluate_q16_formal_qa_suite(
    q16_wb_build_full_10_tool_submissions(tree, tc_digest),
    q16_wb_honest_uninstalled_claims(),
    gv,
    att,
    expected_tree_oid=tree,
    expected_dirty_count=0,
    expected_toolchain_digest=tc_digest,
    run_ci_oracle=true,
    ci_planted_fault_entries=Some(unguarded_entries),
  )
  assert_false(rep_ung.ok)
  assert_false(rep_ung.ci_matrix_ok)
}

///|
test "T16 negative: untrusted issuer, cross-tool replay, polarity replay, empty envelope (zero self-hash fallback), toolchain mismatch, smuggled uninstalled manifest entry, and Q11-19/Q11-20 faults fail closed" {
  let (_, gv, att) = q16_wb_make_verifier()
  let tree = q16_wb_tree40("e")
  let tc_digest = "tc:sha256:" + q16_wb_sha64("toolchain-lock-v1")

  // 1. Untrusted issuer (valid self-digest + valid envelope, unregistered issuer)
  let subs_issuer = q16_wb_build_full_10_tool_submissions(tree, tc_digest)
  let (untrusted_b, untrusted_e) = q16_wb_make_control_receipt(
    "moon-prove",
    "positive",
    @ev.Proved,
    tree,
    tc_digest,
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
    run_ci_oracle=true,
  )
  assert_false(rep_issuer.ok)
  assert_true(
    rep_issuer.reasons.iter().any(fn(r) { r.contains("UnauthorizedIssuer") }),
  )

  // 2. Empty expected_envelope_sha256 -> Q16[missing-expected-envelope] (ZERO self-hash fallback)
  let subs_noenv = q16_wb_build_full_10_tool_submissions(tree, tc_digest)
  subs_noenv[0] = { ..subs_noenv[0], expected_envelope_sha256: "" }
  let rep_noenv = evaluate_q16_formal_qa_suite(
    subs_noenv,
    q16_wb_honest_uninstalled_claims(),
    gv,
    att,
    expected_tree_oid=tree,
    expected_dirty_count=0,
    expected_toolchain_digest=tc_digest,
    run_ci_oracle=true,
  )
  assert_false(rep_noenv.ok)
  assert_true(
    rep_noenv.reasons.iter().any(fn(r) {
      r.contains("Q16[missing-expected-envelope]")
    }),
  )

  // 3. Cross-tool replay (z3 receipt submitted under cvc5)
  let subs_xtool = q16_wb_build_full_10_tool_submissions(tree, tc_digest)
  let (z3_b, z3_e) = q16_wb_make_control_receipt(
    "z3",
    "positive",
    @ev.Proved,
    tree,
    tc_digest,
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
    run_ci_oracle=true,
  )
  assert_false(rep_xtool.ok)
  assert_true(
    rep_xtool.reasons.iter().any(fn(r) {
      r.contains("Q16[tool-backend-mismatch]")
    }),
  )

  // 4. Positive receipt replayed as negative control -> polarity + duplicate pos/neg rejected
  let subs_pol = q16_wb_build_full_10_tool_submissions(tree, tc_digest)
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
  let subs_tc = q16_wb_build_full_10_tool_submissions(tree, tc_digest)
  let (bad_tc_b, bad_tc_e) = q16_wb_make_control_receipt(
    "moon-prove",
    "positive",
    @ev.Proved,
    tree,
    "tc:sha256:" + q16_wb_sha64("different-toolchain-lock"),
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
  let rep_smuggled = evaluate_q16_formal_qa_suite(
    q16_wb_build_full_10_tool_submissions(tree, tc_digest),
    smuggled_claims,
    gv,
    att,
    expected_tree_oid=tree,
    expected_dirty_count=0,
    expected_toolchain_digest=tc_digest,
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
  let subs_uninst_rec = q16_wb_build_full_10_tool_submissions(tree, tc_digest)
  let (jct_b, jct_e) = q16_wb_make_control_receipt(
    "jasmin-ct",
    "positive",
    @ev.Passed,
    tree,
    tc_digest,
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
    run_ci_oracle=true,
  )
  assert_false(rep_uninst_rec.ok)
  assert_eq(rep_uninst_rec.uninstalled_falsely_credited, 1)

  // 8. Q11-20 simulated forged-pass boundary fails suite
  let rep_fh = evaluate_q16_formal_qa_suite(
    q16_wb_build_full_10_tool_submissions(tree, tc_digest),
    q16_wb_honest_uninstalled_claims(),
    gv,
    att,
    expected_tree_oid=tree,
    expected_dirty_count=0,
    expected_toolchain_digest=tc_digest,
    run_ci_oracle=true,
    ci_simulate_forged_pass_boundary=Some("witness"),
  )
  assert_false(rep_fh.ok)
  assert_false(rep_fh.forged_vs_honest_ok)

  // 9. Q11-19 simulated escaped fault fails suite
  let escaped_entries = default_q11_planted_fault_matrix()
  escaped_entries[0] = {
    fault_id: "PF-Q11-01",
    description: "Simulated escaped fault",
    kind: SimulatedEscapedFault,
  }
  let rep_esc = evaluate_q16_formal_qa_suite(
    q16_wb_build_full_10_tool_submissions(tree, tc_digest),
    q16_wb_honest_uninstalled_claims(),
    gv,
    att,
    expected_tree_oid=tree,
    expected_dirty_count=0,
    expected_toolchain_digest=tc_digest,
    run_ci_oracle=true,
    ci_planted_fault_entries=Some(escaped_entries),
  )
  assert_false(rep_esc.ok)
  assert_false(rep_esc.ci_matrix_ok)

  // 10. All-zero tree OID & dirty workspace rejected
  let rep_zero = evaluate_q16_formal_qa_suite(
    q16_wb_build_full_10_tool_submissions(tree, tc_digest),
    q16_wb_honest_uninstalled_claims(),
    gv,
    att,
    expected_tree_oid=q16_wb_tree40("0"),
    expected_dirty_count=0,
    expected_toolchain_digest=tc_digest,
    run_ci_oracle=true,
  )
  assert_false(rep_zero.ok)
  assert_true(
    rep_zero.reasons.iter().any(fn(r) {
      r.contains("Q16[invalid-expected-tree]")
    }),
  )
}
