///|
/// Comprehensive positive + negative executable test suite covering ALL 48
/// Silverfire Q13 requirements (`Q13-01`..`Q13-48`, Errata E2 & E3) in
/// `hoskinson/selune_coordinator`.

///|
fn q13_wb_sha(ch : String) -> String {
  let sb = StringBuilder()
  for _ in 0..<64 {
    sb.write_string(ch)
  }
  sb.to_string()
}

///|
fn q13_wb_tree() -> String {
  "2222222222222222222222222222222222222222"
}

///|
fn q13_wb_limits() -> @ev.ReceiptLimits {
  { timeout_s: 300, memory_mb: Some(8192), cpu_cores: Some(4) }
}

///|
fn q13_wb_prov() -> @ev.ReceiptProvenance {
  {
    started_at: "2026-12-19T13:00:00Z",
    finished_at: "2026-12-19T13:00:02Z",
    exit_code: 0,
    tool: "coordinator",
    command: ["coordinator", "pipeline-run"],
    host: "tyr",
  }
}

///|
fn q13_wb_node(
  row_id : String,
  cap : @ev.EvidenceLevel,
  floor : @ev.EvidenceLevel,
  plain_uses? : Array[String] = [],
  uses_any_groups? : Array[Array[String]] = [],
  is_named_assumption? : Bool = false,
  is_provisional_stage5_foreign? : Bool = false,
  verdict? : @ev.EvidenceStatus = @ev.Proved,
  obs_level? : @ev.EvidenceLevel = @ev.L3,
  polarity_matches? : Bool = true,
  symbol_name? : String = "",
) -> PipelineObligationNode {
  {
    row_id,
    symbol_name,
    backend: "lean",
    backend_cap: cap,
    pack_floor: floor,
    plain_uses,
    uses_any_groups,
    is_named_assumption,
    is_provisional_stage5_foreign,
    requires_proved: true,
    observed_verdict: verdict,
    observed_level: obs_level,
    polarity_matches,
    contract_digest: "sha256:" + q13_wb_sha("a"),
  }
}

///|
fn q13_wb_bench_cfg(
  n? : Int32 = 21,
  w? : Int32 = 3,
  c? : Int32 = 5,
  min_ms? : Int32 = 10,
  host? : String = "tyr-pinned-0",
) -> BenchmarkConfig {
  {
    host_id: host,
    cpu_model: "AMD Ryzen AI MAX+ 395",
    freq_policy: "performance-fixed",
    core_affinity: "0-3",
    compiler_flags: "-O2 -fno-strict-aliasing",
    clock_source: "CLOCK_MONOTONIC",
    warmup_pairs_w: w,
    sample_count_n: n,
    calls_per_run_c: c,
    min_run_ms: min_ms,
  }
}

///|
test "Q13-01..Q13-06: six-stage order, gate receipts, replay, audit, run-open parent, evidence binding" {
  // Q13-01 positive: exact stage order 0->1->2->3->4a->4b->5->6->Complete
  let order : Array[PipelineStage] = [
    RunOpen, Stage1, Stage2, Stage3, Stage4a, Stage4b, Stage5, Stage6, Complete,
  ]
  for i in 0..<(order.length() - 1) {
    assert_true(validate_stage_order_transition(order[i], order[i + 1]) is Ok(_))
  }
  // Q13-01 negative: skipping 3 -> 4b or 3 -> 5 rejected
  assert_true(validate_stage_order_transition(Stage3, Stage4b) is Err(_))
  assert_true(validate_stage_order_transition(Stage3, Stage5) is Err(_))
  assert_true(validate_stage_order_transition(Stage4b, Stage4a) is Err(_))

  let tree = q13_wb_tree()
  let tc = "tc:sha256:" + q13_wb_sha("c")
  let chk = "sha256:" + q13_wb_sha("d")
  let reg = @ev.IssuerRegistry::new()
  reg.register_master_coordinator("mc-1")
  reg.register_backend_lane("worker-1")
  let cat = @ev.TrustCatalog::new(
    catalog_name="q13-cat",
    catalog_sha256="sha256:" + q13_wb_sha("7"),
  )
  let gv = @ev.GateVerifier::new(issuers=reg, trust_catalog=cat)
  let store = @ev.AttachmentStore::new()
  let master : @ev.ReceiptIssuer = { id: "mc-1", role: @ev.MasterCoordinator }
  let worker : @ev.ReceiptIssuer = { id: "worker-1", role: @ev.BackendLane }

  // Q13-05 negative: zero placeholder tree OID and dirty_count > 0 rejected
  assert_true(
    open_pipeline_run(
      run_id="bad-zero",
      issuer=master,
      registry=reg,
      tree="0000000000000000000000000000000000000000",
      dirty_count=0,
      toolchain_digest=tc,
      checker_digest=chk,
      target="sf",
      claim="Q13",
      budget="4h",
      min_requirements_sha256=q13_wb_sha("9"),
      limits=q13_wb_limits(),
      provenance=q13_wb_prov(),
    )
    is Err(_),
  )
  assert_true(
    open_pipeline_run(
      run_id="bad-dirty",
      issuer=master,
      registry=reg,
      tree~,
      dirty_count=1,
      toolchain_digest=tc,
      checker_digest=chk,
      target="sf",
      claim="Q13",
      budget="4h",
      min_requirements_sha256=q13_wb_sha("9"),
      limits=q13_wb_limits(),
      provenance=q13_wb_prov(),
    )
    is Err(_),
  )
  // Q13-05 positive: valid RunOpen
  let (st0, run_open) = open_pipeline_run(
    run_id="r1",
    issuer=master,
    registry=reg,
    tree~,
    dirty_count=0,
    toolchain_digest=tc,
    checker_digest=chk,
    target="sf",
    claim="Q13",
    budget="4h",
    min_requirements_sha256=q13_wb_sha("9"),
    limits=q13_wb_limits(),
    provenance=q13_wb_prov(),
  ).unwrap()
  let ro_raw = run_open.to_canonical_bytes()
  let v_ro = gv
    .ingest_receipt_bytes(
      ro_raw,
      attachment_store=store,
      expected_envelope_sha256=@ev.sha256_bytes_hex(ro_raw),
    )
    .unwrap()
  let st1 = advance_pipeline_stage(
    st0,
    Stage1,
    ro_raw,
    gv,
    store,
    expected_envelope_sha256=st0.run_open_envelope_sha256,
  ).unwrap()
  assert_eq(st1.current_stage, Stage1)

  // Produce 3 stage-1 evidence receipts (`Q13-06`)
  let ev_verified : Array[@ev.VerifiedReceipt] = []
  let ev_digests : Array[String] = []
  for k in 1..<=3 {
    let ev_r = @ev.ReceiptV2::create(
      kind=@ev.Evidence,
      result=@ev.Passed,
      evidence_level=@ev.L0,
      tree~,
      dirty_count=0,
      row="Q13-06-ev-" + k.to_string(),
      method_name="proto-check-" + k.to_string(),
      backend="proto-runner",
      checker_digest=chk,
      toolchain_digest=tc,
      limits=q13_wb_limits(),
      reads=[],
      attachments=[],
      per_goal_axioms=[],
      named_assumptions=[],
      issuer=worker,
      provenance=q13_wb_prov(),
    ).unwrap()
    let raw = ev_r.to_canonical_bytes()
    ev_digests.push(ev_r.receipt_sha256())
    ev_verified.push(
      gv
      .ingest_receipt_bytes(
        raw,
        attachment_store=store,
        expected_envelope_sha256=@ev.sha256_bytes_hex(raw),
      )
      .unwrap(),
    )
  }

  // Q13-02 negative: worker cell evidence Receipt cannot advance Stage 1 -> Stage 2
  let worker_raw = ev_verified[0].receipt().to_canonical_bytes()
  assert_true(
    advance_pipeline_stage(
      st1,
      Stage2,
      worker_raw,
      gv,
      store,
      expected_envelope_sha256=@ev.sha256_bytes_hex(worker_raw),
    )
    is Err(_),
  )

  // Store APPROVED and ChangesRequested audit approvals (`Q13-04`)
  let appr_ok = store
    .store_audit_approval({
      approval_id: "appr-ok",
      subject: "Q13-stage-1",
      tree_oid: tree,
      decision: @ev.Approved,
      auditor_id: "astra",
      round: 1,
      report_sha256: q13_wb_sha("b"),
    })
    .unwrap()
    .sha256
  let appr_pending = store
    .store_audit_approval({
      approval_id: "appr-chg",
      subject: "Q13-stage-1",
      tree_oid: tree,
      decision: @ev.ChangesRequested,
      auditor_id: "astra",
      round: 1,
      report_sha256: q13_wb_sha("b"),
    })
    .unwrap()
    .sha256
  let ok_replay : PipelineFixtureReplayVerifier = {
    override_tree: None,
    override_toolchain: None,
  }
  let bad_tree_replay : PipelineFixtureReplayVerifier = {
    override_tree: Some("3333333333333333333333333333333333333333"),
    override_toolchain: None,
  }
  let bad_tc_replay : PipelineFixtureReplayVerifier = {
    override_tree: None,
    override_toolchain: Some("tc:sha256:" + q13_wb_sha("f")),
  }

  // Q13-03 negative: mismatched replay tree or ToolchainDigest refused
  assert_true(
    issue_pipeline_stage_gate_receipt(
      verifier=bad_tree_replay,
      stage=Stage1,
      issuer=master,
      registry=reg,
      evidence_receipts=ev_verified,
      parent_receipt=v_ro,
      audit_approval_sha256=appr_ok,
      row="Q13-stage-1",
      checker_digest=chk,
      limits=q13_wb_limits(),
      provenance=q13_wb_prov(),
      attachment_store=store,
    )
    is Err(_),
  )
  assert_true(
    issue_pipeline_stage_gate_receipt(
      verifier=bad_tc_replay,
      stage=Stage1,
      issuer=master,
      registry=reg,
      evidence_receipts=ev_verified,
      parent_receipt=v_ro,
      audit_approval_sha256=appr_ok,
      row="Q13-stage-1",
      checker_digest=chk,
      limits=q13_wb_limits(),
      provenance=q13_wb_prov(),
      attachment_store=store,
    )
    is Err(_),
  )
  // Q13-04 negative: non-APPROVED audit line refused
  assert_true(
    issue_pipeline_stage_gate_receipt(
      verifier=ok_replay,
      stage=Stage1,
      issuer=master,
      registry=reg,
      evidence_receipts=ev_verified,
      parent_receipt=v_ro,
      audit_approval_sha256=appr_pending,
      row="Q13-stage-1",
      checker_digest=chk,
      limits=q13_wb_limits(),
      provenance=q13_wb_prov(),
      attachment_store=store,
    )
    is Err(_),
  )
  // Q13-02/03/04/05/06 positive: valid master coordinator gate binds all 3 evidence digests + RunOpen parent
  let g1 = issue_pipeline_stage_gate_receipt(
    verifier=ok_replay,
    stage=Stage1,
    issuer=master,
    registry=reg,
    evidence_receipts=ev_verified,
    parent_receipt=v_ro,
    audit_approval_sha256=appr_ok,
    row="Q13-stage-1",
    checker_digest=chk,
    limits=q13_wb_limits(),
    provenance=q13_wb_prov(),
    attachment_store=store,
  ).unwrap()
  let g1_raw = g1.to_canonical_bytes()
  assert_true(verify_stage_gate_evidence_binding(g1_raw, ev_digests) is Ok(_))
  // Q13-06 negative: omitting an expected evidence digest fails verification
  let with_missing = [ev_digests[0], ev_digests[1], ev_digests[2], q13_wb_sha("5")]
  assert_true(verify_stage_gate_evidence_binding(g1_raw, with_missing) is Err(_))
  // Q13-05 positive & negative chain checks
  assert_true(verify_pipeline_gate_chain_bytes([ro_raw, g1_raw]) is Ok(_))
  assert_true(verify_pipeline_gate_chain_bytes([g1_raw]) is Err(_))
  let st2 = advance_pipeline_stage(
    st1,
    Stage2,
    g1_raw,
    gv,
    store,
    expected_envelope_sha256=@ev.sha256_bytes_hex(g1_raw),
  ).unwrap()
  assert_eq(st2.current_stage, Stage2)
}

///|
test "Q13-07..Q13-11: Stage 2 attainable targets, USES ANY, named assumption exclusion, L0 & floor rejections" {
  // Q13-07 positive: standalone row -> L3, plain USES L1 -> L1, USES ANY (L1, L2) -> L2
  let graph : Array[PipelineObligationNode] = [
    q13_wb_node("LEAF-L1", @ev.L1, @ev.L1),
    q13_wb_node("LEAF-L2", @ev.L2, @ev.L1),
    q13_wb_node("STAND-L3", @ev.L3, @ev.L2),
    q13_wb_node("PLAIN-DEP", @ev.L3, @ev.L1, plain_uses=["LEAF-L1"]),
    q13_wb_node(
      "ANY-DEP",
      @ev.L3,
      @ev.L2,
      uses_any_groups=[["LEAF-L1", "LEAF-L2"]],
    ),
  ]
  let rep = evaluate_stage2_gate(graph, None).unwrap()
  assert_true(rep.passed)
  let tmap : Map[String, @ev.EvidenceLevel] = Map([])
  for rt in rep.row_targets {
    tmap[rt.row_id] = rt.attainable_target
  }
  assert_eq(tmap.get("STAND-L3"), Some(@ev.L3))
  // Q13-07 negative control: PLAIN-DEP does NOT report L3, gets L1
  assert_eq(tmap.get("PLAIN-DEP"), Some(@ev.L1))
  assert_eq(tmap.get("ANY-DEP"), Some(@ev.L2))

  // Q13-10 positive (rejects L0 target) & negative control (all >= L1 passes)
  let l0_graph : Array[PipelineObligationNode] = [
    q13_wb_node("CAP-L0", @ev.L0, @ev.L0),
    q13_wb_node("CALLER", @ev.L3, @ev.L1, plain_uses=["CAP-L0"]),
  ]
  let rep_l0 = evaluate_stage2_gate(l0_graph, None).unwrap()
  assert_false(rep_l0.passed)
  assert_eq(rep_l0.verdict, @ev.Failed)
  assert_true(rep_l0.l0_failed_rows.contains("CAP-L0"))
  assert_true(rep_l0.l0_failed_rows.contains("CALLER"))

  // Q13-11 positive (floor L2 > attainable L1 rejected) & negative control (L2 == L2 passes)
  let floor_bad : Array[PipelineObligationNode] = [
    q13_wb_node("ROW-INFEASIBLE", @ev.L1, @ev.L2),
  ]
  let rep_fb = evaluate_stage2_gate(floor_bad, None).unwrap()
  assert_false(rep_fb.passed)
  assert_true(rep_fb.floor_exceeded_rows.contains("ROW-INFEASIBLE"))
  let floor_ok : Array[PipelineObligationNode] = [
    q13_wb_node("ROW-FEASIBLE", @ev.L2, @ev.L2),
  ]
  assert_true(evaluate_stage2_gate(floor_ok, None).unwrap().passed)

  // Q13-08 & Q13-09: listed named assumption excluded; unlisted remains in u
  let fix09 = run_fixture_q13_09_assumed_given_premise(tree_oid=Some(q13_wb_tree()))
  assert_true(fix09.passed)
  assert_eq(fix09.applied_stop_reason, "done")
}

///|
test "Q13-12..Q13-20 & Q13-41..Q13-42: Stage 4a/4b split, Stage 5 foreign discharge, monotonicity, contract digest return" {
  let tree = q13_wb_tree()
  let tc = "tc:sha256:" + q13_wb_sha("c")
  let chk = "sha256:" + q13_wb_sha("d")
  let master : @ev.ReceiptIssuer = { id: "mc", role: @ev.MasterCoordinator }

  // Q13-12: wrong polarity or failed verdict stays unsatisfied even at L3; provisional foreign ignored in 4a
  let n_ok = q13_wb_node("R1", @ev.L3, @ev.L2, verdict=@ev.Proved, obs_level=@ev.L3)
  let n_prov = q13_wb_node(
    "F1",
    @ev.L2,
    @ev.L2,
    is_provisional_stage5_foreign=true,
    verdict=@ev.Unknown,
    obs_level=@ev.L0,
  )
  let n_bad_pol = q13_wb_node(
    "R2",
    @ev.L3,
    @ev.L2,
    verdict=@ev.Proved,
    obs_level=@ev.L3,
    polarity_matches=false,
  )
  let tmap : Map[String, @ev.EvidenceLevel] = Map([
    ("R1", @ev.L3),
    ("F1", @ev.L2),
    ("R2", @ev.L3),
  ])
  let (u_ok, _) = compute_stage4a_unsatisfied([n_ok, n_prov], [], tmap)
  assert_eq(u_ok, 0)
  assert_true(stage4a_can_exit_done(u_ok, @ev.SoundnessRecordLedger::empty(), ["lean"]))
  let (u_bad, bad_ids) = compute_stage4a_unsatisfied([n_ok, n_bad_pol], [], tmap)
  assert_eq(u_bad, 1)
  assert_eq(bad_ids, ["R2"])
  assert_false(stage4a_can_exit_done(u_bad, @ev.SoundnessRecordLedger::empty(), ["lean"]))

  // Q13-13: Stage 4a accepts slower candidate reducing u, rejects faster candidate leaving u unchanged
  let sealed_digests = [("C1", "sha256:" + q13_wb_sha("a"))]
  let inc : HillClimbCandidate = {
    candidate_id: "inc",
    tree_oid: tree,
    obligations: [
      q13_wb_node("R1", @ev.L3, @ev.L2, verdict=@ev.Proved, obs_level=@ev.L3),
      q13_wb_node("R2", @ev.L3, @ev.L2, verdict=@ev.Unknown, obs_level=@ev.L0),
    ],
    axioms: ["propext"],
    security_gate_results: [("ct-gate", @ev.Passed)],
    contract_digests: sealed_digests,
    latency_ns: 1000L,
  }
  let slower_better : HillClimbCandidate = {
    ..inc,
    candidate_id: "cand-slower-better",
    obligations: [
      q13_wb_node("R1", @ev.L3, @ev.L2, verdict=@ev.Proved, obs_level=@ev.L3),
      q13_wb_node("R2", @ev.L3, @ev.L2, verdict=@ev.Proved, obs_level=@ev.L3),
    ],
    latency_ns: 5000L,
  }
  let faster_same_u : HillClimbCandidate = {
    ..inc,
    candidate_id: "cand-faster-same",
    latency_ns: 100L,
  }
  let (acc_sb, _, u_i, u_c) = evaluate_stage4a_candidate(inc, slower_better, [], tmap, sealed_digests)
  assert_true(acc_sb)
  assert_eq(u_i, 1)
  assert_eq(u_c, 0)
  let (acc_fs, _, _, _) = evaluate_stage4a_candidate(inc, faster_same_u, [], tmap, sealed_digests)
  assert_false(acc_fs)

  // Q13-18: verdict or level regression rejected
  let reg_lvl : HillClimbCandidate = {
    ..slower_better,
    obligations: [
      q13_wb_node("R1", @ev.L3, @ev.L2, verdict=@ev.Proved, obs_level=@ev.L1),
      q13_wb_node("R2", @ev.L3, @ev.L2, verdict=@ev.Proved, obs_level=@ev.L3),
    ],
  }
  let adm_lvl = evaluate_hill_climb_candidate(Stage4b, slower_better, reg_lvl, sealed_digests)
  assert_false(adm_lvl.admissible)
  assert_true(adm_lvl.level_regressed)

  // Q13-19: added axiom rejected; subset passes
  let bad_ax : HillClimbCandidate = {
    ..slower_better,
    axioms: ["propext", "custom_unsound_ax"],
  }
  let adm_ax = evaluate_hill_climb_candidate(Stage4b, slower_better, bad_ax, sealed_digests)
  assert_false(adm_ax.admissible)
  assert_true(adm_ax.added_axiom)
  let ok_ax : HillClimbCandidate = { ..slower_better, axioms: [] }
  assert_true(
    evaluate_hill_climb_candidate(Stage4b, slower_better, ok_ax, sealed_digests).admissible,
  )

  // Q13-20: failed security gate rejected; passed accepted
  let bad_sec : HillClimbCandidate = {
    ..slower_better,
    security_gate_results: [("ct-gate", @ev.Failed)],
  }
  let adm_sec = evaluate_hill_climb_candidate(Stage6, slower_better, bad_sec, sealed_digests)
  assert_false(adm_sec.admissible)
  assert_true(adm_sec.security_gate_failed)

  // Q13-42: contract digest change rejects candidate AND returns run to Stage 2
  let bad_dig : HillClimbCandidate = {
    ..slower_better,
    contract_digests: [("C1", "sha256:" + q13_wb_sha("f"))],
  }
  let adm_dig = evaluate_hill_climb_candidate(Stage4b, slower_better, bad_dig, sealed_digests)
  assert_false(adm_dig.admissible)
  assert_true(adm_dig.contract_digest_changed)
  assert_eq(adm_dig.route_stage, Stage2)
  // Negative control: unchanged digest stays in Stage 4b
  let adm_same = evaluate_hill_climb_candidate(Stage4b, slower_better, slower_better, sealed_digests)
  assert_true(adm_same.admissible)
  assert_eq(adm_same.route_stage, Stage4b)

  // Q13-14 & Q13-41: non-done 4a blocks 4b, routes to Stage 3 (no edit) or Stage 2 (edit), emits failed Receipt listing unsatisfied rows
  assert_eq(route_stage4a_exit(StopDone, false), Stage4b)
  assert_eq(route_stage4a_exit(StopPlateau, false), Stage3)
  assert_eq(route_stage4a_exit(StopPlateau, true), Stage2)
  assert_eq(route_stage4a_exit(StopBudget, false), Stage3)
  let ev_budget = resolve_pipeline_stop_triggers(Stage4a, false, false, false, true, false)
  let rcpt_4a_fail = create_stage_stop_receipt(
    eval=ev_budget,
    tree~,
    dirty_count=0,
    toolchain_digest=tc,
    checker_digest=chk,
    issuer=master,
    limits=q13_wb_limits(),
    provenance=q13_wb_prov(),
    unsatisfied_rows=["R2"],
  ).unwrap()
  assert_eq(rcpt_4a_fail.result(), @ev.Failed)
  assert_true(
    verify_stage_stop_receipt_bytes(
      rcpt_4a_fail.to_canonical_bytes(),
      [StopBudget],
      expected_unsatisfied_rows=["R2"],
    )
    is Ok(_),
  )
  assert_true(verify_stage4b_entry_gate(rcpt_4a_fail.to_canonical_bytes()) is Err(_))

  // Q13-15, Q13-16, Q13-17, Q13-48: advancing 4b fallback vs soundness block; Stage 5 rejects wrong jasminc / missing 4b gate / undischarged foreign
  let reg = @ev.IssuerRegistry::new()
  reg.register_master_coordinator("mc")
  reg.register_backend_lane("wk")
  let store = @ev.AttachmentStore::new()
  let gv = @ev.GateVerifier::new(
    issuers=reg,
    trust_catalog=@ev.TrustCatalog::new(
      catalog_name="c",
      catalog_sha256="sha256:" + q13_wb_sha("7"),
    ),
  )
  let (st_q13_15, ro) = open_pipeline_run(
    run_id="r-q13-15",
    issuer=master,
    registry=reg,
    tree~,
    dirty_count=0,
    toolchain_digest=tc,
    checker_digest=chk,
    target="sf",
    claim="Q13",
    budget="4h",
    min_requirements_sha256=q13_wb_sha("9"),
    limits=q13_wb_limits(),
    provenance=q13_wb_prov(),
  ).unwrap()
  let ro_b = ro.to_canonical_bytes()
  let v_ro = gv
    .ingest_receipt_bytes(
      ro_b,
      attachment_store=store,
      expected_envelope_sha256=@ev.sha256_bytes_hex(ro_b),
    )
    .unwrap()
  let ev_4a = @ev.ReceiptV2::create(
    kind=@ev.Evidence,
    result=@ev.Proved,
    evidence_level=@ev.L2,
    tree~,
    dirty_count=0,
    row="Q13-4a",
    method_name="m",
    backend="lean",
    checker_digest=chk,
    toolchain_digest=tc,
    limits=q13_wb_limits(),
    reads=[],
    attachments=[],
    per_goal_axioms=[],
    named_assumptions=[],
    issuer={ id: "wk", role: @ev.BackendLane },
    provenance=q13_wb_prov(),
  ).unwrap()
  let ev_4a_b = ev_4a.to_canonical_bytes()
  let v_ev4a = gv
    .ingest_receipt_bytes(
      ev_4a_b,
      attachment_store=store,
      expected_envelope_sha256=@ev.sha256_bytes_hex(ev_4a_b),
    )
    .unwrap()
  let appr1 = store
    .store_audit_approval({
      approval_id: "a1",
      subject: "Q13-4a",
      tree_oid: tree,
      decision: @ev.Approved,
      auditor_id: "astra",
      round: 1,
      report_sha256: q13_wb_sha("b"),
    })
    .unwrap()
    .sha256
  let replay : PipelineFixtureReplayVerifier = {
    override_tree: None,
    override_toolchain: None,
  }
  let g1_parent = issue_pipeline_stage_gate_receipt(
    verifier=replay,
    stage=Stage1,
    issuer=master,
    registry=reg,
    evidence_receipts=[v_ev4a],
    parent_receipt=v_ro,
    audit_approval_sha256=appr1,
    row="Q13-4a",
    checker_digest=chk,
    limits=q13_wb_limits(),
    provenance=q13_wb_prov(),
    attachment_store=store,
  ).unwrap()
  let v_g1_parent = gv
    .ingest_receipt_bytes(
      g1_parent.to_canonical_bytes(),
      attachment_store=store,
      expected_envelope_sha256=@ev.sha256_bytes_hex(g1_parent.to_canonical_bytes()),
    )
    .unwrap()
  let g2_parent = issue_pipeline_stage_gate_receipt(
    verifier=replay,
    stage=Stage2,
    issuer=master,
    registry=reg,
    evidence_receipts=[v_ev4a],
    parent_receipt=v_g1_parent,
    audit_approval_sha256=appr1,
    row="Q13-4a",
    checker_digest=chk,
    limits=q13_wb_limits(),
    provenance=q13_wb_prov(),
    attachment_store=store,
  ).unwrap()
  let v_g2_parent = gv
    .ingest_receipt_bytes(
      g2_parent.to_canonical_bytes(),
      attachment_store=store,
      expected_envelope_sha256=@ev.sha256_bytes_hex(g2_parent.to_canonical_bytes()),
    )
    .unwrap()
  let g3_parent = issue_pipeline_stage_gate_receipt(
    verifier=replay,
    stage=Stage3,
    issuer=master,
    registry=reg,
    evidence_receipts=[v_ev4a],
    parent_receipt=v_g2_parent,
    audit_approval_sha256=appr1,
    row="Q13-4a",
    checker_digest=chk,
    limits=q13_wb_limits(),
    provenance=q13_wb_prov(),
    attachment_store=store,
  ).unwrap()
  let v_g3_parent = gv
    .ingest_receipt_bytes(
      g3_parent.to_canonical_bytes(),
      attachment_store=store,
      expected_envelope_sha256=@ev.sha256_bytes_hex(g3_parent.to_canonical_bytes()),
    )
    .unwrap()
  let g4a = issue_pipeline_stage_gate_receipt(
    verifier=replay,
    stage=Stage4a,
    issuer=master,
    registry=reg,
    evidence_receipts=[v_ev4a],
    parent_receipt=v_g3_parent,
    audit_approval_sha256=appr1,
    row="Q13-4a",
    checker_digest=chk,
    limits=q13_wb_limits(),
    provenance=q13_wb_prov(),
    attachment_store=store,
    advancing=true,
    applied_stop_reason="done",
    holding_triggers=["done"],
  ).unwrap()
  // Q13-14 positive: done gate receipt enters Stage 4b
  assert_true(verify_stage4b_entry_gate(g4a.to_canonical_bytes()) is Ok(_))
  // Q13-15 negative: Stage 4a gate receipt CANNOT enter Stage 5 directly
  assert_true(
    evaluate_stage5_gate(
      st_q13_15,
      {
        stage4b_gate_receipt_bytes: g4a.to_canonical_bytes(),
        jazz_sources: ["a.jazz"],
        jasminc_version: PIPELINE_JASMINC_PIN,
        safe_x86_reference_sha256: "sha256:" + q13_wb_sha("5"),
        q12_observations_sha256: "sha256:" + q13_wb_sha("6"),
        linked_artifact_manifest_sha256: "sha256:" + q13_wb_sha("8"),
        required_foreign_contracts: [],
        discharges: [],
      },
      verifier=gv,
      attachment_store=store,
      expected_discharge_envelopes=[],
    )
    is Err(_),
  )
  let v_g4a = gv
    .ingest_receipt_bytes(
      g4a.to_canonical_bytes(),
      attachment_store=store,
      expected_envelope_sha256=@ev.sha256_bytes_hex(g4a.to_canonical_bytes()),
    )
    .unwrap()
  let appr4b = store
    .store_audit_approval({
      approval_id: "a4b",
      subject: "Q13-4b",
      tree_oid: tree,
      decision: @ev.Approved,
      auditor_id: "astra",
      round: 1,
      report_sha256: q13_wb_sha("b"),
    })
    .unwrap()
    .sha256
  let g4b = issue_pipeline_stage_gate_receipt(
    verifier=replay,
    stage=Stage4b,
    issuer=master,
    registry=reg,
    evidence_receipts=[v_ev4a],
    parent_receipt=v_g4a,
    audit_approval_sha256=appr4b,
    row="Q13-4b",
    checker_digest=chk,
    limits=q13_wb_limits(),
    provenance=q13_wb_prov(),
    attachment_store=store,
    advancing=true,
    applied_stop_reason="plateau",
    holding_triggers=["plateau"],
  ).unwrap()
  // Q13-16 positive: 0 accepted + advancing 4b gate advances Stage 4a tree
  let fb_adv = resolve_stage4b_fallback(
    stage4a_tree_oid=tree,
    incumbent_tree_oid=tree,
    accepted_count=0,
    applied_stop=StopPlateau,
    stage4b_gate_bytes=Some(g4b.to_canonical_bytes()),
  )
  assert_true(fb_adv.advance_to_stage5)
  assert_true(fb_adv.used_stage4a_fallback)
  assert_eq(fb_adv.selected_tree_oid, tree)
  // Q13-16 / Q13-48 negative: soundness block keeps 4a tree and blocks Stage 5
  assert_true(run_fixture_q13_48_stage4b_soundness_block(tree_oid=Some(tree)).passed)
}

///|
test "Q13-21..Q13-31: benchmark config receipt, N>=21 odd, ABBA protocol, per-call output check, A/A nf, incumbent baseline, selector & reference gain G" {
  let tree = q13_wb_tree()
  let tc = "tc:sha256:" + q13_wb_sha("c")
  let chk = "sha256:" + q13_wb_sha("d")
  let worker : @ev.ReceiptIssuer = { id: "bench-lane", role: @ev.BackendLane }

  // Q13-22 negative: even N=20, below-21 N=19, and min_run_ms=9 rejected
  assert_true(
    create_benchmark_config_receipt(
      cfg=q13_wb_bench_cfg(n=20),
      tree~,
      dirty_count=0,
      toolchain_digest=tc,
      checker_digest=chk,
      issuer=worker,
      limits=q13_wb_limits(),
      provenance=q13_wb_prov(),
    )
    is Err(_),
  )
  assert_true(
    create_benchmark_config_receipt(
      cfg=q13_wb_bench_cfg(n=19),
      tree~,
      dirty_count=0,
      toolchain_digest=tc,
      checker_digest=chk,
      issuer=worker,
      limits=q13_wb_limits(),
      provenance=q13_wb_prov(),
    )
    is Err(_),
  )
  assert_true(
    create_benchmark_config_receipt(
      cfg=q13_wb_bench_cfg(n=21, min_ms=9),
      tree~,
      dirty_count=0,
      toolchain_digest=tc,
      checker_digest=chk,
      issuer=worker,
      limits=q13_wb_limits(),
      provenance=q13_wb_prov(),
    )
    is Err(_),
  )
  // Q13-21 negative: missing pre-run sealed config receipt rejected
  assert_true(verify_benchmark_config_receipt_bytes(Bytes::make(0, b'\x00')) is Err(_))

  // Q13-21 & Q13-22 positive: valid N=21, W=3, C=5 config sealed
  let cfg = q13_wb_bench_cfg(n=21, w=3, c=5, min_ms=10)
  let cfg_rcpt = create_benchmark_config_receipt(
    cfg~,
    tree~,
    dirty_count=0,
    toolchain_digest=tc,
    checker_digest=chk,
    issuer=worker,
    limits=q13_wb_limits(),
    provenance=q13_wb_prov(),
  ).unwrap()
  let cfg_raw = cfg_rcpt.to_canonical_bytes()
  assert_true(verify_benchmark_config_receipt_bytes(cfg_raw) is Ok(_))

  // Q13-23 & Q13-24 positive: ABBA interleaving with W=3 warmups discarded & every call checked
  let aa_session = execute_abba_benchmark_session(
    config_receipt_bytes=cfg_raw,
    baseline_id="inc-0",
    candidate_id="inc-0",
    run_baseline_call=fn(i) { @utf8.encode("out-" + i.to_string()) },
    run_candidate_call=fn(i) { @utf8.encode("out-" + i.to_string()) },
    expected_output_for_call=fn(i) { @utf8.encode("out-" + i.to_string()) },
    measure_baseline_run_ns=fn(idx, _w) { 500000L + idx.to_int64() * 500L },
    measure_candidate_run_ns=fn(idx, _w) { 505000L + idx.to_int64() * 500L },
  ).unwrap()
  assert_true(verify_abba_benchmark_session(aa_session) is Ok(_))
  assert_eq(aa_session.timed_baseline_samples.length(), 21)
  assert_eq(aa_session.entries.length(), 48) // (3 + 21) * 2
  // Q13-23 negative: consecutive block A,A violates ABBA verifier
  let broken_entries : Array[AbbaRunEntry] = []
  for e in aa_session.entries {
    broken_entries.push(e)
  }
  broken_entries[1] = { ..broken_entries[1], slot_label: "A" }
  assert_true(
    verify_abba_benchmark_session({ ..aa_session, entries: broken_entries })
    is Err(_),
  )

  // Q13-24 negative: mismatch on FINAL call (call 4 of 5) caught!
  assert_true(
    execute_abba_benchmark_session(
      config_receipt_bytes=cfg_raw,
      baseline_id="inc-0",
      candidate_id="cand-bad-last-call",
      run_baseline_call=fn(i) { @utf8.encode("out-" + i.to_string()) },
      run_candidate_call=fn(i) {
        if i == 4 { @utf8.encode("CORRUPT") } else { @utf8.encode("out-" + i.to_string()) }
      },
      expected_output_for_call=fn(i) { @utf8.encode("out-" + i.to_string()) },
      measure_baseline_run_ns=fn(_idx, _w) { 500000L },
      measure_candidate_run_ns=fn(_idx, _w) { 450000L },
    )
    is Err(_),
  )

  // Q13-25 positive: A/A noise floor computed and bound to config digest
  let nf = compute_aa_noise_floor(
    aa_session~,
    tree~,
    dirty_count=0,
    toolchain_digest=tc,
    checker_digest=chk,
    issuer=worker,
    limits=q13_wb_limits(),
    provenance=q13_wb_prov(),
  ).unwrap()
  assert_true(verify_aa_noise_floor_binding(nf, cfg.canonical_digest()) is Ok(_))
  // Q13-25 negative: hardcoded nf (no A/A receipt) and stale config digest rejected
  assert_true(
    verify_aa_noise_floor_binding(
      { ..nf, aa_receipt_bytes: Bytes::make(0, b'\x00') },
      cfg.canonical_digest(),
    )
    is Err(_),
  )
  assert_true(
    verify_aa_noise_floor_binding(nf, "sha256:" + q13_wb_sha("0")) is Err(_),
  )

  // Q13-26, Q13-27, Q13-28: incumbent baseline pairing & direct stage-start reference gain G
  let state0 : PipelineRunState = {
    run_id: "r-bench",
    tree_oid: tree,
    toolchain_digest: tc,
    current_stage: Stage4b,
    run_open_receipt_sha256: q13_wb_sha("b"),
    run_open_envelope_sha256: q13_wb_sha("b"),
    last_gate_digest: q13_wb_sha("b"),
    stage_gate_receipt_bytes: [],
    stage4a_tree_oid: tree,
    stage5_reference_sha256: "",
    incumbent_id: "inc-1",
    incumbent_tree_oid: tree,
    stage_start_reference_id: "inc-0",
    reference_gain_g_ppm: 50000L,
    consecutive_checker_tool_errors: 0,
    recorded_checker_outcomes: [],
    checker_error_streak_candidates: [],
    soundness_ledger: @ev.SoundnessRecordLedger::empty(),
    used_backends: ["lean"],
    sealed_obligations: [],
    verified_obligation_ids: [],
    sealed_obligation_requirements: [],
    sealed_contract_digests: [],
    sealed_foreign_contracts: [],
    stage2_sealed: false,
    contract_epoch: 0,
    invalidated_gate_digests: [],
    benchmark_config_digest: "",
    benchmark_host_id: "",
    accepted_in_current_stage: 1,
  }
  // Q13-26 negative: pairing candidate against stage-start ref ("inc-0") instead of current incumbent ("inc-1") rejected
  let wrong_base_sess = execute_abba_benchmark_session(
    config_receipt_bytes=cfg_raw,
    baseline_id="inc-0",
    candidate_id="cand-2",
    run_baseline_call=fn(i) { @utf8.encode("v" + i.to_string()) },
    run_candidate_call=fn(i) { @utf8.encode("v" + i.to_string()) },
    expected_output_for_call=fn(i) { @utf8.encode("v" + i.to_string()) },
    measure_baseline_run_ns=fn(_i, _w) { 500000L },
    measure_candidate_run_ns=fn(_i, _w) { 450000L },
  ).unwrap()
  assert_true(select_abba_candidate(state0, wrong_base_sess, nf) is Err(_))
  // Q13-26 positive: pairing against current incumbent ("inc-1") with incumbent-bound A/A noise floor accepted
  let aa_inc1 = execute_abba_benchmark_session(
    config_receipt_bytes=cfg_raw,
    baseline_id="inc-1",
    candidate_id="inc-1",
    run_baseline_call=fn(i) { @utf8.encode("v" + i.to_string()) },
    run_candidate_call=fn(i) { @utf8.encode("v" + i.to_string()) },
    expected_output_for_call=fn(i) { @utf8.encode("v" + i.to_string()) },
    measure_baseline_run_ns=fn(idx, _w) { 500000L + idx.to_int64() * 500L },
    measure_candidate_run_ns=fn(idx, _w) { 505000L + idx.to_int64() * 500L },
  ).unwrap()
  let nf_inc1 = compute_aa_noise_floor(
    aa_session=aa_inc1,
    tree~,
    dirty_count=0,
    toolchain_digest=tc,
    checker_digest=chk,
    issuer=worker,
    limits=q13_wb_limits(),
    provenance=q13_wb_prov(),
  ).unwrap()
  let good_sess = execute_abba_benchmark_session(
    config_receipt_bytes=cfg_raw,
    baseline_id="inc-1",
    candidate_id="cand-2",
    run_baseline_call=fn(i) { @utf8.encode("v" + i.to_string()) },
    run_candidate_call=fn(i) { @utf8.encode("v" + i.to_string()) },
    expected_output_for_call=fn(i) { @utf8.encode("v" + i.to_string()) },
    measure_baseline_run_ns=fn(_i, _w) { 500000L },
    measure_candidate_run_ns=fn(_i, _w) { 420000L },
  ).unwrap()
  // Using "inc-0" A/A noise floor for incumbent "inc-1" MUST be rejected (`W3-11`)
  assert_true(select_abba_candidate(state0, good_sess, nf) is Err(_))
  let sel_good = select_abba_candidate(state0, good_sess, nf_inc1).unwrap()
  assert_true(sel_good.accepted)
  // Q13-28 positive: direct paired stage-start reference run seals G
  let direct_ref_sess = execute_abba_benchmark_session(
    config_receipt_bytes=cfg_raw,
    baseline_id="inc-0",
    candidate_id="cand-2",
    run_baseline_call=fn(i) { @utf8.encode("v" + i.to_string()) },
    run_candidate_call=fn(i) { @utf8.encode("v" + i.to_string()) },
    expected_output_for_call=fn(i) { @utf8.encode("v" + i.to_string()) },
    measure_baseline_run_ns=fn(_i, _w) { 550000L },
    measure_candidate_run_ns=fn(_i, _w) { 420000L },
  ).unwrap()
  let (state1, upd_rcpt) = promote_incumbent_with_reference_gain(
    state=state0,
    new_incumbent_id="cand-2",
    new_incumbent_tree_oid=tree,
    direct_reference_session=direct_ref_sess,
    tree~,
    dirty_count=0,
    toolchain_digest=tc,
    checker_digest=chk,
    issuer=worker,
    limits=q13_wb_limits(),
    provenance=q13_wb_prov(),
  ).unwrap()
  assert_eq(state1.incumbent_id, "cand-2")
  assert_true(state1.reference_gain_g_ppm > 200000L)
  assert_true(
    verify_incumbent_update_receipt_bytes(upd_rcpt.to_canonical_bytes()) is Ok(_),
  )
  // Q13-28 negative: receipt without direct stage-start paired run rejected
  assert_true(
    verify_incumbent_update_receipt_bytes(cfg_raw) is Err(_),
  )

  // Q13-29, Q13-30, Q13-31 exact selector fixtures
  assert_true(run_fixture_q13_29_selector_accepts_valid_gain().passed)
  assert_true(run_fixture_q13_30_selector_rejects_tie().passed)
  assert_true(run_fixture_q13_31_selector_rejects_p95().passed)
}

///|
test "Q13-32..Q13-40, Q13-43..Q13-48: retry cap, E2 3-candidate fault & reset, stop triggers & receipts, E3 Stage 6 fallback, E2E 6-stage fixture" {
  let tree = q13_wb_tree()
  let tc = "tc:sha256:" + q13_wb_sha("c")
  let chk = "sha256:" + q13_wb_sha("d")
  let master : @ev.ReceiptIssuer = { id: "mc", role: @ev.MasterCoordinator }

  // Q13-32 & Q13-33: retry cap 2 (max 3 attempts) on tool-error/timeout; 0 retries on failed/disproved/counterexample
  let r_def = evaluate_candidate_with_retry_cap("c-fail", [
    @ev.Failed, @ev.Passed,
  ])
  assert_eq(r_def.attempts_run, 1)
  assert_eq(r_def.retries_used, 0)
  assert_false(r_def.rejected_retry_exhausted)
  let r_ce = evaluate_candidate_with_retry_cap("c-ce", [
    @ev.Counterexample, @ev.Passed,
  ])
  assert_eq(r_ce.attempts_run, 1)
  let r_recov = evaluate_candidate_with_retry_cap("c-recov", [
    @ev.ToolError, @ev.Passed,
  ])
  assert_eq(r_recov.attempts_run, 2)
  assert_eq(r_recov.retries_used, 1)
  assert_false(r_recov.rejected_retry_exhausted)
  let r_exh = evaluate_candidate_with_retry_cap("c-exh", [
    @ev.Timeout, @ev.ToolError, @ev.ToolError, @ev.Passed,
  ])
  assert_eq(r_exh.attempts_run, 3)
  assert_eq(r_exh.retries_used, 2)
  assert_true(r_exh.rejected_retry_exhausted)

  // Q13-34 & Q13-45: 2 tool-error candidates -> 1 passed (resets streak to 0!) -> 1 tool-error => streak 1, NO fault
  let mut st : PipelineRunState = {
    run_id: "r-e2",
    tree_oid: tree,
    toolchain_digest: tc,
    current_stage: Stage4a,
    run_open_receipt_sha256: q13_wb_sha("b"),
    run_open_envelope_sha256: q13_wb_sha("b"),
    last_gate_digest: q13_wb_sha("b"),
    stage_gate_receipt_bytes: [],
    stage4a_tree_oid: tree,
    stage5_reference_sha256: "",
    incumbent_id: "inc-0",
    incumbent_tree_oid: tree,
    stage_start_reference_id: "inc-0",
    reference_gain_g_ppm: 0L,
    consecutive_checker_tool_errors: 0,
    recorded_checker_outcomes: [],
    checker_error_streak_candidates: [],
    soundness_ledger: @ev.SoundnessRecordLedger::empty(),
    used_backends: ["lean"],
    sealed_obligations: [],
    verified_obligation_ids: [],
    sealed_obligation_requirements: [],
    sealed_contract_digests: [],
    sealed_foreign_contracts: [],
    stage2_sealed: false,
    contract_epoch: 0,
    invalidated_gate_digests: [],
    benchmark_config_digest: "",
    benchmark_host_id: "",
    accepted_in_current_stage: 0,
  }
  for cid in ["c1", "c2"] {
    let r = evaluate_candidate_with_retry_cap(cid, [
      @ev.ToolError, @ev.ToolError, @ev.ToolError,
    ])
    let (ns, opened) = record_candidate_checker_outcome(st, r, backend="lean").unwrap()
    assert_false(opened)
    st = ns
  }
  assert_eq(st.consecutive_checker_tool_errors, 2)
  // Reset event (`Q13-45`)
  let r_ok = evaluate_candidate_with_retry_cap("c3-ok", [@ev.Passed])
  let (st_reset, opened_reset) = record_candidate_checker_outcome(
    st, r_ok, backend="lean",
  ).unwrap()
  assert_false(opened_reset)
  assert_eq(st_reset.consecutive_checker_tool_errors, 0)
  // Next tool-error -> streak 1, still NO fault
  let r_te4 = evaluate_candidate_with_retry_cap("c4-te", [
    @ev.ToolError, @ev.ToolError, @ev.ToolError,
  ])
  let (st_after4, opened4) = record_candidate_checker_outcome(
    st_reset, r_te4, backend="lean",
  ).unwrap()
  assert_false(opened4)
  assert_eq(st_after4.consecutive_checker_tool_errors, 1)

  // Q13-35 & Q13-36: plateau K=3 gating, Stage 4a ignores target met, Stage 4b/6 ignores done
  assert_false(evaluate_stage_plateau(Stage4a, 2, 2))
  assert_true(evaluate_stage_plateau(Stage4a, 3, 3))
  assert_false(evaluate_stage_plateau(Stage4b, 2, 2, perf_g_rise_ppm=10000L, nf_ppm=20000L))
  assert_true(evaluate_stage_plateau(Stage4b, 3, 3, perf_g_rise_ppm=20000L, nf_ppm=20000L))
  assert_false(evaluate_stage_plateau(Stage4b, 3, 3, perf_g_rise_ppm=45000L, nf_ppm=20000L))

  let s4a_ign_tgt = resolve_pipeline_stop_triggers(Stage4a, false, false, true, false, false)
  assert_eq(s4a_ign_tgt.applied, None)
  let s4b_tgt = resolve_pipeline_stop_triggers(Stage4b, false, true, true, false, false)
  assert_eq(s4b_tgt.applied, Some(StopTargetMet))
  assert_false(s4b_tgt.holding_triggers.contains(StopDone))

  // Q13-37: exact precedence soundness block > done > target met > budget > plateau
  assert_eq(
    resolve_pipeline_stop_triggers(Stage4a, true, true, false, true, true).applied,
    Some(StopSoundnessBlock),
  )
  assert_eq(
    resolve_pipeline_stop_triggers(Stage4a, false, true, false, true, true).applied,
    Some(StopDone),
  )
  assert_eq(
    resolve_pipeline_stop_triggers(Stage4b, false, false, true, true, true).applied,
    Some(StopTargetMet),
  )
  let both_bp = resolve_pipeline_stop_triggers(Stage4b, false, false, false, true, true)
  assert_eq(both_bp.applied, Some(StopBudget))
  assert_eq(both_bp.holding_triggers, [StopBudget, StopPlateau])

  // Q13-38 & Q13-39: final stage Receipt records ALL holding triggers & exact applied reason
  let stop_rcpt = create_stage_stop_receipt(
    eval=both_bp,
    tree~,
    dirty_count=0,
    toolchain_digest=tc,
    checker_digest=chk,
    issuer=master,
    limits=q13_wb_limits(),
    provenance=q13_wb_prov(),
  ).unwrap()
  assert_true(
    verify_stage_stop_receipt_bytes(
      stop_rcpt.to_canonical_bytes(),
      [StopBudget, StopPlateau],
    )
    is Ok(_),
  )
  // Q13-38 negative: dropping a holding trigger fails verification
  let bad_omit = @ev.ReceiptV2::create(
    kind=@ev.Evidence,
    result=@ev.Passed,
    evidence_level=@ev.L1,
    tree~,
    dirty_count=0,
    row="Q13-38",
    method_name="pipeline-stage-stop",
    backend="pipeline-controller",
    checker_digest=chk,
    toolchain_digest=tc,
    limits=q13_wb_limits(),
    reads=[],
    attachments=[],
    per_goal_axioms=[],
    named_assumptions=[],
    issuer=master,
    provenance=q13_wb_prov(),
    extensions=[
      { key: "x-pipeline.stage", value: @ev.ExtString("stage-4b") },
      { key: "x-pipeline.holding-triggers", value: @ev.ExtStringArray(["budget"]) },
      { key: "x-pipeline.applied-stop-reason", value: @ev.ExtString("budget") },
    ],
  ).unwrap()
  assert_true(
    verify_stage_stop_receipt_bytes(
      bad_omit.to_canonical_bytes(),
      [StopBudget, StopPlateau],
    )
    is Err(_),
  )
  // Q13-39 negative: mismatched applied stop reason (plateau instead of budget) fails verification
  let bad_applied = @ev.ReceiptV2::create(
    kind=@ev.Evidence,
    result=@ev.Passed,
    evidence_level=@ev.L1,
    tree~,
    dirty_count=0,
    row="Q13-39",
    method_name="pipeline-stage-stop",
    backend="pipeline-controller",
    checker_digest=chk,
    toolchain_digest=tc,
    limits=q13_wb_limits(),
    reads=[],
    attachments=[],
    per_goal_axioms=[],
    named_assumptions=[],
    issuer=master,
    provenance=q13_wb_prov(),
    extensions=[
      { key: "x-pipeline.stage", value: @ev.ExtString("stage-4b") },
      {
        key: "x-pipeline.holding-triggers",
        value: @ev.ExtStringArray(["budget", "plateau"]),
      },
      { key: "x-pipeline.applied-stop-reason", value: @ev.ExtString("plateau") },
    ],
  ).unwrap()
  assert_true(
    verify_stage_stop_receipt_bytes(
      bad_applied.to_canonical_bytes(),
      [StopBudget, StopPlateau],
    )
    is Err(_),
  )

  // Q13-43: Stage 6 unaccepted search keeps frozen Stage 5 reference; Stage 4b cannot invoke Stage 6 fallback
  let s6_keep = finalize_stage6_search(
    stage=Stage6,
    stage5_reference_sha256="sha256:" + q13_wb_sha("5"),
    accepted_rewrite_sha256="",
    accepted_count=0,
    stopped=true,
    stage4a_tree_oid=tree,
    search_log_nonempty=true,
  )
  assert_true(s6_keep.applicable)
  assert_true(s6_keep.kept_stage5_reference)
  assert_eq(s6_keep.selected_artifact_sha256, "sha256:" + q13_wb_sha("5"))
  assert_true(s6_keep.stage4a_tree_preserved)
  let s6_wrong_stage = finalize_stage6_search(
    stage=Stage4b,
    stage5_reference_sha256="sha256:" + q13_wb_sha("5"),
    accepted_rewrite_sha256="",
    accepted_count=0,
    stopped=true,
    stage4a_tree_oid=tree,
    search_log_nonempty=true,
  )
  assert_false(s6_wrong_stage.applicable)
  assert_false(s6_wrong_stage.kept_stage5_reference)
  assert_true(s6_wrong_stage.stage4a_tree_preserved)

  // Q13-40, Q13-44, Q13-46, Q13-47, Q13-48 executable fixtures
  assert_true(run_fixture_q13_40_done_with_retry_exhausted(tree_oid=Some(tree)).passed)
  assert_true(run_fixture_q13_44_six_stages_foreign_and_uses(tree_oid=Some(tree)).passed)
  assert_true(run_fixture_q13_46_three_attempts_one_candidate(tree_oid=Some(tree)).passed)
  assert_true(run_fixture_q13_47_three_consecutive_candidates(tree_oid=Some(tree)).passed)
  assert_true(run_fixture_q13_48_stage4b_soundness_block(tree_oid=Some(tree)).passed)
  assert_eq(proved_q13_kernels.length(), 20)
}

///|
test "W3-03: Stage 2 link receipt requires exact target, provenance, level, assumptions, paths, contract & graph digests" {
  let tree = q13_wb_tree()
  let tc = "tc:sha256:" + q13_wb_sha("c")
  let chk = "sha256:" + q13_wb_sha("d")
  let d1 = "sha256:" + q13_wb_sha("1")
  let d2 = "sha256:" + q13_wb_sha("2")
  let nodes : Array[PipelineObligationNode] = [
    {
      ..q13_wb_node(
        "GIVEN-ASSUMED-1",
        @ev.L0,
        @ev.L1,
        is_named_assumption=true,
        verdict=@ev.Unknown,
        obs_level=@ev.L0,
        symbol_name="given::assumed",
      ),
      contract_digest: d1,
    },
    {
      ..q13_wb_node(
        "OBL-CORE-1",
        @ev.L3,
        @ev.L2,
        plain_uses=["GIVEN-ASSUMED-1"],
        symbol_name="core::obl",
      ),
      contract_digest: d2,
    },
  ]
  let cdigs : Array[(String, String)] = [
    ("GIVEN-ASSUMED-1", d1),
    ("OBL-CORE-1", d2),
  ]
  let sym_cdigs : Array[(String, String)] = [
    ("given::assumed", d1),
    ("core::obl", d2),
  ]
  let exp : Stage2LinkExpectation = {
    release_target: "REL-TARGET-1",
    tree_oid: tree,
    toolchain_digest: tc,
    expected_evidence_level: @ev.L3,
    expected_named_assumptions: ["GIVEN-ASSUMED-1"],
    expected_unsatisfied_paths: [],
    expected_leftover_premises: [],
    expected_contract_digests: cdigs,
    expected_symbol_contracts: sym_cdigs,
    expected_method_name: "release-path-link",
    expected_backend: "mars-release-linker",
    expected_tool: "mars1",
  }
  let gdig = compute_stage2_contract_graph_digest(nodes, "REL-TARGET-1")
  let make_link_rcpt = fn(
    target : String,
    level : @ev.EvidenceLevel,
    assumps : Array[String],
    unsat : Array[String],
    leftover : Array[String],
    digs : Array[(String, String)],
    sym_digs : Array[(String, String)],
    graph_dig : String,
    tool : String,
  ) -> Bytes {
    let sym_enc = encode_stage2_symbol_contracts(sym_digs).unwrap()
    @ev.ReceiptV2::create(
      kind=@ev.Evidence,
      result=@ev.Passed,
      evidence_level=level,
      tree~,
      dirty_count=0,
      row=target,
      method_name="release-path-link",
      backend="mars-release-linker",
      checker_digest=chk,
      toolchain_digest=tc,
      limits=q13_wb_limits(),
      reads=[
        { path: "release-link-graph", sha256: q13_wb_sha("9") },
        { path: "stage2-release-link-graph", sha256: graph_dig },
      ],
      attachments=[],
      per_goal_axioms=[],
      named_assumptions=assumps,
      issuer={ id: "mars-release-linker", role: @ev.BackendLane },
      provenance={
        started_at: "2026-12-19T13:00:00Z",
        finished_at: "2026-12-19T13:00:02Z",
        exit_code: 0,
        tool,
        command: [tool, "link-release", target],
        host: "tyr",
      },
      extensions=[
        { key: "x-link.target", value: @ev.ExtString(target) },
        { key: "x-link.verdict", value: @ev.ExtString("passed") },
        { key: "x-link.unsatisfied-paths", value: @ev.ExtStringArray(unsat) },
        { key: "x-link.leftover-premises", value: @ev.ExtStringArray(leftover) },
        { key: "x-link.contract-digest-ok", value: @ev.ExtBool(true) },
        { key: "x-link.soundness-gate-ok", value: @ev.ExtBool(true) },
        { key: "x-release.target", value: @ev.ExtString(target) },
        { key: "x-release.evidence-level", value: @ev.ExtString(level.as_str()) },
        { key: "x-release.graph-sha256", value: @ev.ExtString(q13_wb_sha("9")) },
        { key: "x-release.stage2-graph-sha256", value: @ev.ExtString(graph_dig) },
        {
          key: "x-release.row-contract-digests",
          value: @ev.ExtStringArray(encode_stage2_contract_digests(digs)),
        },
        {
          key: "x-release.expected-contracts",
          value: @ev.ExtStringArray(sym_enc),
        },
        {
          key: "x-release.observed-contracts",
          value: @ev.ExtStringArray(sym_enc),
        },
        { key: "x-release.assumptions", value: @ev.ExtStringArray(assumps) },
      ],
    )
    .unwrap()
    .to_canonical_bytes()
  }

  // 1. Positive FIRST: genuine MARS-format link receipt excludes GIVEN-ASSUMED-1 and passes Stage 2
  let valid_raw = make_link_rcpt(
    "REL-TARGET-1",
    @ev.L3,
    ["GIVEN-ASSUMED-1"],
    [],
    [],
    cdigs,
    sym_cdigs,
    gdig,
    "mars1",
  )
  let ok_rep = evaluate_stage2_gate(
    nodes,
    Some(valid_raw),
    link_expectation=Some(exp),
  ).unwrap()
  assert_true(ok_rep.passed)
  assert_eq(ok_rep.excluded_assumptions, ["GIVEN-ASSUMED-1"])

  // 2. Negative: arbitrary nonzero-tree receipt without expectation rejected
  let bogus = @ev.ReceiptV2::create(
    kind=@ev.Evidence,
    result=@ev.Passed,
    evidence_level=@ev.L0,
    tree~,
    dirty_count=0,
    row="WRONG-TARGET",
    method_name="unrelated-tool",
    backend="fake-backend",
    checker_digest=chk,
    toolchain_digest=tc,
    limits=q13_wb_limits(),
    reads=[],
    attachments=[],
    per_goal_axioms=[],
    named_assumptions=["GIVEN-ASSUMED-1", "EXTRA-ASSUMP"],
    issuer={ id: "attacker", role: @ev.BackendLane },
    provenance=q13_wb_prov(),
  ).unwrap()
  assert_true(
    evaluate_stage2_gate(nodes, Some(bogus.to_canonical_bytes())) is Err(_),
  )

  // 3. Negative: mismatched target rejected
  let bad_target = make_link_rcpt(
    "OTHER-TARGET",
    @ev.L3,
    ["GIVEN-ASSUMED-1"],
    [],
    [],
    cdigs,
    sym_cdigs,
    gdig,
    "mars1",
  )
  assert_true(
    evaluate_stage2_gate(nodes, Some(bad_target), link_expectation=Some(exp))
    is Err(_),
  )

  // 4. Negative: extra assumption rejected
  let extra_assump = make_link_rcpt(
    "REL-TARGET-1",
    @ev.L3,
    ["GIVEN-ASSUMED-1", "EXTRA-ASSUMP"],
    [],
    [],
    cdigs,
    sym_cdigs,
    gdig,
    "mars1",
  )
  assert_true(
    evaluate_stage2_gate(nodes, Some(extra_assump), link_expectation=Some(exp))
    is Err(_),
  )

  // 5. Negative: mismatched evidence level rejected
  let bad_level = make_link_rcpt(
    "REL-TARGET-1",
    @ev.L2,
    ["GIVEN-ASSUMED-1"],
    [],
    [],
    cdigs,
    sym_cdigs,
    gdig,
    "mars1",
  )
  assert_true(
    evaluate_stage2_gate(nodes, Some(bad_level), link_expectation=Some(exp))
    is Err(_),
  )

  // 6. Negative: mismatched provenance tool rejected
  let bad_prov = make_link_rcpt(
    "REL-TARGET-1",
    @ev.L3,
    ["GIVEN-ASSUMED-1"],
    [],
    [],
    cdigs,
    sym_cdigs,
    gdig,
    "forged-tool",
  )
  assert_true(
    evaluate_stage2_gate(nodes, Some(bad_prov), link_expectation=Some(exp))
    is Err(_),
  )

  // 7. Negative: extra unsatisfied path / leftover premise rejected
  let extra_path = make_link_rcpt(
    "REL-TARGET-1",
    @ev.L3,
    ["GIVEN-ASSUMED-1"],
    ["OBL-CORE-1->UNSAT"],
    [],
    cdigs,
    sym_cdigs,
    gdig,
    "mars1",
  )
  assert_true(
    evaluate_stage2_gate(nodes, Some(extra_path), link_expectation=Some(exp))
    is Err(_),
  )

  // 8. Negative: mismatched contract digest rejected
  let bad_cdigs = make_link_rcpt(
    "REL-TARGET-1",
    @ev.L3,
    ["GIVEN-ASSUMED-1"],
    [],
    [],
    [("GIVEN-ASSUMED-1", d1), ("OBL-CORE-1", "sha256:" + q13_wb_sha("f"))],
    [("given::assumed", d1), ("core::obl", "sha256:" + q13_wb_sha("f"))],
    gdig,
    "mars1",
  )
  assert_true(
    evaluate_stage2_gate(nodes, Some(bad_cdigs), link_expectation=Some(exp))
    is Err(_),
  )

  // 9. Negative: receipt reuse across a modified graph (different dependency structure) rejected
  let alt_nodes : Array[PipelineObligationNode] = [
    nodes[0],
    { ..nodes[1], plain_uses: [] },
  ]
  assert_true(
    evaluate_stage2_gate(alt_nodes, Some(valid_raw), link_expectation=Some(exp))
    is Err(_),
  )
}

///|
test "W3-09: stage advancement enforces envelope hash, exact tip, tree/toolchain/run-id, advancing at all stages, Stage-5 sealed foreign discharges, and E3 contradictory soundness stops" {
  let tree_a = q13_wb_tree()
  let tree_b = "3333333333333333333333333333333333333333"
  let tc = "tc:sha256:" + q13_wb_sha("c")
  let tc_b = "tc:sha256:" + q13_wb_sha("e")
  let chk = "sha256:" + q13_wb_sha("d")
  let foreign_dig = "sha256:" + q13_wb_sha("f")
  let master : @ev.ReceiptIssuer = { id: "mc", role: @ev.MasterCoordinator }
  let worker : @ev.ReceiptIssuer = { id: "wk", role: @ev.BackendLane }
  let reg = @ev.IssuerRegistry::new()
  reg.register_master_coordinator("mc")
  reg.register_backend_lane("wk")
  let cat = @ev.TrustCatalog::new(
    catalog_name="q13-w3-09-cat",
    catalog_sha256="sha256:" + q13_wb_sha("7"),
  )
  let gv = @ev.GateVerifier::new(issuers=reg, trust_catalog=cat)
  let store = @ev.AttachmentStore::new()
  let replay : PipelineFixtureReplayVerifier = {
    override_tree: None,
    override_toolchain: None,
  }
  let (st0_a, ro_a) = open_pipeline_run(
    run_id="run-A",
    issuer=master,
    registry=reg,
    tree=tree_a,
    dirty_count=0,
    toolchain_digest=tc,
    checker_digest=chk,
    target="sf",
    claim="Q13",
    budget="4h",
    min_requirements_sha256=q13_wb_sha("9"),
    limits=q13_wb_limits(),
    provenance=q13_wb_prov(),
  ).unwrap()
  let ro_a_raw = ro_a.to_canonical_bytes()
  let v_ro_a = gv.ingest_receipt_bytes(
    ro_a_raw,
    attachment_store=store,
    expected_envelope_sha256=st0_a.run_open_envelope_sha256,
  ).unwrap()

  // 1. Wrong expected_envelope_sha256 MUST be rejected (never hashed from supplied bytes)
  assert_true(
    advance_pipeline_stage(
      st0_a,
      Stage1,
      ro_a_raw,
      gv,
      store,
      expected_envelope_sha256=q13_wb_sha("0"),
    )
    is Err(_),
  )
  let st1_a = advance_pipeline_stage(
    st0_a,
    Stage1,
    ro_a_raw,
    gv,
    store,
    expected_envelope_sha256=st0_a.run_open_envelope_sha256,
  ).unwrap()

  // 2. Cross-run substitution (different tree_b & run-B, AND same tree_a & run-C)
  let (_st0_b, ro_b) = open_pipeline_run(
    run_id="run-B",
    issuer=master,
    registry=reg,
    tree=tree_b,
    dirty_count=0,
    toolchain_digest=tc,
    checker_digest=chk,
    target="sf",
    claim="Q13",
    budget="4h",
    min_requirements_sha256=q13_wb_sha("9"),
    limits=q13_wb_limits(),
    provenance=q13_wb_prov(),
  ).unwrap()
  let ro_b_raw = ro_b.to_canonical_bytes()
  let v_ro_b = gv.ingest_receipt_bytes(
    ro_b_raw,
    attachment_store=store,
    expected_envelope_sha256=@ev.sha256_bytes_hex(ro_b_raw),
  ).unwrap()
  let ev_b = @ev.ReceiptV2::create(
    kind=@ev.Evidence,
    result=@ev.Passed,
    evidence_level=@ev.L0,
    tree=tree_b,
    dirty_count=0,
    row="S1-B",
    method_name="m",
    backend="proto",
    checker_digest=chk,
    toolchain_digest=tc,
    limits=q13_wb_limits(),
    reads=[],
    attachments=[],
    per_goal_axioms=[],
    named_assumptions=[],
    issuer=worker,
    provenance=q13_wb_prov(),
  ).unwrap()
  let ev_b_raw = ev_b.to_canonical_bytes()
  let v_ev_b = gv.ingest_receipt_bytes(
    ev_b_raw,
    attachment_store=store,
    expected_envelope_sha256=@ev.sha256_bytes_hex(ev_b_raw),
  ).unwrap()
  let appr_b = store.store_audit_approval({
    approval_id: "appr-b",
    subject: "S1-B",
    tree_oid: tree_b,
    decision: @ev.Approved,
    auditor_id: "astra",
    round: 1,
    report_sha256: q13_wb_sha("b"),
  }).unwrap().sha256
  let g1_b = issue_pipeline_stage_gate_receipt(
    verifier=replay,
    stage=Stage1,
    issuer=master,
    registry=reg,
    evidence_receipts=[v_ev_b],
    parent_receipt=v_ro_b,
    audit_approval_sha256=appr_b,
    row="S1-B",
    checker_digest=chk,
    limits=q13_wb_limits(),
    provenance=q13_wb_prov(),
    attachment_store=store,
    advancing=true,
  ).unwrap()
  let g1_b_raw = g1_b.to_canonical_bytes()
  assert_true(
    advance_pipeline_stage(
      st1_a,
      Stage2,
      g1_b_raw,
      gv,
      store,
      expected_envelope_sha256=@ev.sha256_bytes_hex(g1_b_raw),
    )
    is Err(_),
  )

  // Same tree_a + same toolchain, but different run-C -> STILL REJECTED!
  let (_st0_c, ro_c) = open_pipeline_run(
    run_id="run-C",
    issuer=master,
    registry=reg,
    tree=tree_a,
    dirty_count=0,
    toolchain_digest=tc,
    checker_digest=chk,
    target="sf",
    claim="Q13",
    budget="4h",
    min_requirements_sha256=q13_wb_sha("9"),
    limits=q13_wb_limits(),
    provenance=q13_wb_prov(),
  ).unwrap()
  let ro_c_raw = ro_c.to_canonical_bytes()
  let v_ro_c = gv.ingest_receipt_bytes(
    ro_c_raw,
    attachment_store=store,
    expected_envelope_sha256=@ev.sha256_bytes_hex(ro_c_raw),
  ).unwrap()
  let ev_a = @ev.ReceiptV2::create(
    kind=@ev.Evidence,
    result=@ev.Proved,
    evidence_level=@ev.L2,
    tree=tree_a,
    dirty_count=0,
    row="STAGE-ROW",
    method_name="m",
    backend="lean",
    checker_digest=chk,
    toolchain_digest=tc,
    limits=q13_wb_limits(),
    reads=[],
    attachments=[],
    per_goal_axioms=[],
    named_assumptions=[],
    issuer=worker,
    provenance=q13_wb_prov(),
  ).unwrap()
  let ev_a_raw = ev_a.to_canonical_bytes()
  let v_ev_a = gv.ingest_receipt_bytes(
    ev_a_raw,
    attachment_store=store,
    expected_envelope_sha256=@ev.sha256_bytes_hex(ev_a_raw),
  ).unwrap()
  let appr_a = store.store_audit_approval({
    approval_id: "appr-a",
    subject: "STAGE-ROW",
    tree_oid: tree_a,
    decision: @ev.Approved,
    auditor_id: "astra",
    round: 1,
    report_sha256: q13_wb_sha("b"),
  }).unwrap().sha256
  let g1_c = issue_pipeline_stage_gate_receipt(
    verifier=replay,
    stage=Stage1,
    issuer=master,
    registry=reg,
    evidence_receipts=[v_ev_a],
    parent_receipt=v_ro_c,
    audit_approval_sha256=appr_a,
    row="STAGE-ROW",
    checker_digest=chk,
    limits=q13_wb_limits(),
    provenance=q13_wb_prov(),
    attachment_store=store,
    advancing=true,
  ).unwrap()
  let g1_c_raw = g1_c.to_canonical_bytes()
  assert_true(
    advance_pipeline_stage(
      st1_a,
      Stage2,
      g1_c_raw,
      gv,
      store,
      expected_envelope_sha256=@ev.sha256_bytes_hex(g1_c_raw),
    )
    is Err(_),
  )

  // 3. Valid Stage 1 -> Stage 2 on run-A; non-advancing Stage 2 gate MUST NOT advance!
  let g1_a = issue_pipeline_stage_gate_receipt(
    verifier=replay,
    stage=Stage1,
    issuer=master,
    registry=reg,
    evidence_receipts=[v_ev_a],
    parent_receipt=v_ro_a,
    audit_approval_sha256=appr_a,
    row="STAGE-ROW",
    checker_digest=chk,
    limits=q13_wb_limits(),
    provenance=q13_wb_prov(),
    attachment_store=store,
    advancing=true,
  ).unwrap()
  let g1_a_raw = g1_a.to_canonical_bytes()
  let v_g1_a = gv.ingest_receipt_bytes(
    g1_a_raw,
    attachment_store=store,
    expected_envelope_sha256=@ev.sha256_bytes_hex(g1_a_raw),
  ).unwrap()
  // Wrong envelope hash on Stage 1 gate rejected
  assert_true(
    advance_pipeline_stage(
      st1_a,
      Stage2,
      g1_a_raw,
      gv,
      store,
      expected_envelope_sha256=q13_wb_sha("1"),
    )
    is Err(_),
  )
  let st2_a_unsealed = advance_pipeline_stage(
    st1_a,
    Stage2,
    g1_a_raw,
    gv,
    store,
    expected_envelope_sha256=@ev.sha256_bytes_hex(g1_a_raw),
  ).unwrap()

  // Seal Stage 2 contracts including 1 provisional Stage 5 foreign contract
  let s2_nodes : Array[PipelineObligationNode] = [
    {
      ..q13_wb_node("FOREIGN-1", @ev.L2, @ev.L2, is_provisional_stage5_foreign=true),
      backend: "easycrypt",
      contract_digest: foreign_dig,
    },
    q13_wb_node("CORE-1", @ev.L3, @ev.L2, plain_uses=["FOREIGN-1"]),
  ]
  let (st2_a, s2_rep) = evaluate_and_seal_stage2(st2_a_unsealed, s2_nodes, None).unwrap()
  assert_true(s2_rep.passed)
  assert_eq(st2_a.sealed_foreign_contracts, [("FOREIGN-1", foreign_dig)])

  // Non-advancing Stage 2 gate MUST NOT advance Stage2 -> Stage3
  let g2_non_adv = issue_pipeline_stage_gate_receipt(
    verifier=replay,
    stage=Stage2,
    issuer=master,
    registry=reg,
    evidence_receipts=[v_ev_a],
    parent_receipt=v_g1_a,
    audit_approval_sha256=appr_a,
    row="STAGE-ROW",
    checker_digest=chk,
    limits=q13_wb_limits(),
    provenance=q13_wb_prov(),
    attachment_store=store,
    advancing=false,
  ).unwrap()
  let g2_non_adv_raw = g2_non_adv.to_canonical_bytes()
  assert_true(
    advance_pipeline_stage(
      st2_a,
      Stage3,
      g2_non_adv_raw,
      gv,
      store,
      expected_envelope_sha256=@ev.sha256_bytes_hex(g2_non_adv_raw),
    )
    is Err(_),
  )

  // 4. Skipped parent / wrong tip rejected (cannot issue Stage 3 gate with Stage 1 parent!)
  assert_true(
    issue_pipeline_stage_gate_receipt(
      verifier=replay,
      stage=Stage3,
      issuer=master,
      registry=reg,
      evidence_receipts=[v_ev_a],
      parent_receipt=v_g1_a,
      audit_approval_sha256=appr_a,
      row="STAGE-ROW",
      checker_digest=chk,
      limits=q13_wb_limits(),
      provenance=q13_wb_prov(),
      attachment_store=store,
      advancing=true,
    )
    is Err(_),
  )

  // Advance properly Stage2 -> Stage3 -> Stage4a -> Stage4b -> Stage5
  let g2_ok = issue_pipeline_stage_gate_receipt(
    verifier=replay,
    stage=Stage2,
    issuer=master,
    registry=reg,
    evidence_receipts=[v_ev_a],
    parent_receipt=v_g1_a,
    audit_approval_sha256=appr_a,
    row="STAGE-ROW",
    checker_digest=chk,
    limits=q13_wb_limits(),
    provenance=q13_wb_prov(),
    attachment_store=store,
    advancing=true,
  ).unwrap()
  let g2_ok_raw = g2_ok.to_canonical_bytes()
  let v_g2_ok = gv.ingest_receipt_bytes(
    g2_ok_raw,
    attachment_store=store,
    expected_envelope_sha256=@ev.sha256_bytes_hex(g2_ok_raw),
  ).unwrap()
  let st3_a = advance_pipeline_stage(
    st2_a,
    Stage3,
    g2_ok_raw,
    gv,
    store,
    expected_envelope_sha256=@ev.sha256_bytes_hex(g2_ok_raw),
  ).unwrap()
  let g3_ok = issue_pipeline_stage_gate_receipt(
    verifier=replay,
    stage=Stage3,
    issuer=master,
    registry=reg,
    evidence_receipts=[v_ev_a],
    parent_receipt=v_g2_ok,
    audit_approval_sha256=appr_a,
    row="STAGE-ROW",
    checker_digest=chk,
    limits=q13_wb_limits(),
    provenance=q13_wb_prov(),
    attachment_store=store,
    advancing=true,
  ).unwrap()
  let g3_ok_raw = g3_ok.to_canonical_bytes()
  let v_g3_ok = gv.ingest_receipt_bytes(
    g3_ok_raw,
    attachment_store=store,
    expected_envelope_sha256=@ev.sha256_bytes_hex(g3_ok_raw),
  ).unwrap()
  let st4a_a_unverified = advance_pipeline_stage(
    st3_a,
    Stage4a,
    g3_ok_raw,
    gv,
    store,
    expected_envelope_sha256=@ev.sha256_bytes_hex(g3_ok_raw),
  ).unwrap()
  let ev_core1 = @ev.ReceiptV2::create(
    kind=@ev.Evidence,
    result=@ev.Proved,
    evidence_level=@ev.L2,
    tree=tree_a,
    dirty_count=0,
    row="CORE-1",
    method_name="lean-audit",
    backend="lean",
    checker_digest=chk,
    toolchain_digest=tc,
    limits=q13_wb_limits(),
    reads=[],
    attachments=[],
    per_goal_axioms=[],
    named_assumptions=[],
    issuer=worker,
    provenance=q13_wb_prov(),
    extensions=[
      {
        key: "x-evidence.contract-digest",
        value: @ev.ExtString("sha256:" + q13_wb_sha("a")),
      },
    ],
  ).unwrap()
  let ev_core1_raw = ev_core1.to_canonical_bytes()
  let st4a_a = record_verified_obligation_evidence(
    st4a_a_unverified,
    ev_core1_raw,
    gv,
    store,
    expected_envelope_sha256=@ev.sha256_bytes_hex(ev_core1_raw),
    require_proved=true,
  ).unwrap()
  let g4a_ok = issue_pipeline_stage_gate_receipt(
    verifier=replay,
    stage=Stage4a,
    issuer=master,
    registry=reg,
    evidence_receipts=[v_ev_a],
    parent_receipt=v_g3_ok,
    audit_approval_sha256=appr_a,
    row="STAGE-ROW",
    checker_digest=chk,
    limits=q13_wb_limits(),
    provenance=q13_wb_prov(),
    attachment_store=store,
    advancing=true,
    applied_stop_reason="done",
    holding_triggers=["done"],
  ).unwrap()
  let g4a_ok_raw = g4a_ok.to_canonical_bytes()
  let v_g4a_ok = gv.ingest_receipt_bytes(
    g4a_ok_raw,
    attachment_store=store,
    expected_envelope_sha256=@ev.sha256_bytes_hex(g4a_ok_raw),
  ).unwrap()
  let st4b_a = advance_pipeline_stage(
    st4a_a,
    Stage4b,
    g4a_ok_raw,
    gv,
    store,
    expected_envelope_sha256=@ev.sha256_bytes_hex(g4a_ok_raw),
  ).unwrap()
  let g4b_ok = issue_pipeline_stage_gate_receipt(
    verifier=replay,
    stage=Stage4b,
    issuer=master,
    registry=reg,
    evidence_receipts=[v_ev_a],
    parent_receipt=v_g4a_ok,
    audit_approval_sha256=appr_a,
    row="STAGE-ROW",
    checker_digest=chk,
    limits=q13_wb_limits(),
    provenance=q13_wb_prov(),
    attachment_store=store,
    advancing=true,
    applied_stop_reason="plateau",
    holding_triggers=["plateau"],
  ).unwrap()
  let g4b_ok_raw = g4b_ok.to_canonical_bytes()
  let v_g4b_ok = gv.ingest_receipt_bytes(
    g4b_ok_raw,
    attachment_store=store,
    expected_envelope_sha256=@ev.sha256_bytes_hex(g4b_ok_raw),
  ).unwrap()

  // 5. Contradictory soundness stops in E3 (with accepted_count=0 AND accepted_count=2!)
  let fault_ledger = st4b_a.soundness_ledger
    .append(
      entry_id="w3-09-fault",
      kind=@ev.F,
      backend="lean",
      status=@ev.Open,
      reviewer_model_family="audit",
      summary="open fault",
      tree_oid=tree_a,
      created_at="2026-12-19T13:05:00Z",
    )
    .unwrap()
  // Even with accepted_count=2 and a valid-looking plateau gate, open ledger fault blocks Stage 5!
  let fb_contra_pos = resolve_stage4b_fallback(
    stage4a_tree_oid=tree_a,
    incumbent_tree_oid=tree_b,
    accepted_count=2,
    applied_stop=StopPlateau,
    stage4b_gate_bytes=Some(g4b_ok_raw),
    expected_tree_oid=Some(tree_a),
    expected_toolchain_digest=Some(tc),
    soundness_ledger=Some(fault_ledger),
    used_backends=["lean"],
  )
  assert_false(fb_contra_pos.advance_to_stage5)
  assert_eq(fb_contra_pos.selected_tree_oid, tree_a)
  // Same with accepted_count=0
  let fb_contra_zero = resolve_stage4b_fallback(
    stage4a_tree_oid=tree_a,
    incumbent_tree_oid=tree_a,
    accepted_count=0,
    applied_stop=StopPlateau,
    stage4b_gate_bytes=Some(g4b_ok_raw),
    soundness_ledger=Some(fault_ledger),
    used_backends=["lean"],
  )
  assert_false(fb_contra_zero.advance_to_stage5)
  // Advancing with open fault in controller ledger also refused!
  assert_true(
    advance_pipeline_stage(
      { ..st4b_a, soundness_ledger: fault_ledger },
      Stage5,
      g4b_ok_raw,
      gv,
      store,
      expected_envelope_sha256=@ev.sha256_bytes_hex(g4b_ok_raw),
    )
    is Err(_),
  )
  // Issuing contradictory Stage 4b gate with advancing=true + soundness block refused!
  assert_true(
    issue_pipeline_stage_gate_receipt(
      verifier=replay,
      stage=Stage4b,
      issuer=master,
      registry=reg,
      evidence_receipts=[v_ev_a],
      parent_receipt=v_g4a_ok,
      audit_approval_sha256=appr_a,
      row="STAGE-ROW",
      checker_digest=chk,
      limits=q13_wb_limits(),
      provenance=q13_wb_prov(),
      attachment_store=store,
      advancing=true,
      applied_stop_reason="plateau",
      holding_triggers=["soundness block", "plateau"],
    )
    is Err(_),
  )

  // Advance cleanly to Stage 5
  let st5_a = advance_pipeline_stage(
    st4b_a,
    Stage5,
    g4b_ok_raw,
    gv,
    store,
    expected_envelope_sha256=@ev.sha256_bytes_hex(g4b_ok_raw),
  ).unwrap()

  // 6. Stage 5 EasyCrypt discharges: omitted discharge, wrong-tree, wrong-toolchain, caller inventory omission
  let make_ec = fn(ec_tree : String, ec_tc : String) -> Bytes {
    @ev.ReceiptV2::create(
      kind=@ev.Evidence,
      result=@ev.Proved,
      evidence_level=@ev.L2,
      tree=ec_tree,
      dirty_count=0,
      row="FOREIGN-1",
      method_name="easycrypt-discharge",
      backend="easycrypt",
      checker_digest=chk,
      toolchain_digest=ec_tc,
      limits=q13_wb_limits(),
      reads=[],
      attachments=[],
      per_goal_axioms=[],
      named_assumptions=[],
      issuer=worker,
      provenance=q13_wb_prov(),
      extensions=[
        { key: "x-foreign.contract-id", value: @ev.ExtString("FOREIGN-1") },
        { key: "x-foreign.contract-digest", value: @ev.ExtString(foreign_dig) },
      ],
    )
    .unwrap()
    .to_canonical_bytes()
  }
  let base_s5_inp : Stage5GateInputs = {
    stage4b_gate_receipt_bytes: g4b_ok_raw,
    jazz_sources: ["kernel.jazz"],
    jasminc_version: PIPELINE_JASMINC_PIN,
    safe_x86_reference_sha256: "sha256:" + q13_wb_sha("5"),
    q12_observations_sha256: "sha256:" + q13_wb_sha("6"),
    linked_artifact_manifest_sha256: "sha256:" + q13_wb_sha("8"),
    required_foreign_contracts: [],
    discharges: [],
  }
  // 6a. Omitted discharge: even with caller passing empty required_foreign_contracts,
  // controller's Stage-2 sealed foreign contracts STILL require FOREIGN-1!
  let valid_ec_raw = make_ec(tree_a, tc)
  let valid_ec_env = @ev.sha256_bytes_hex(valid_ec_raw)
  let (ok_empty, miss_empty) = evaluate_stage5_gate(
    st5_a,
    base_s5_inp,
    verifier=gv,
    attachment_store=store,
    expected_discharge_envelopes=[("FOREIGN-1", valid_ec_env)],
  ).unwrap()
  assert_false(ok_empty)
  assert_eq(miss_empty, ["FOREIGN-1"])
  // 6b. Wrong-tree discharge (`tree_b` != `tree_a`) rejected!
  let wrong_tree_ec_raw = make_ec(tree_b, tc)
  let wrong_tree_env = @ev.sha256_bytes_hex(wrong_tree_ec_raw)
  let wrong_tree_inp : Stage5GateInputs = {
    ..base_s5_inp,
    discharges: [
      {
        contract_id: "FOREIGN-1",
        contract_digest: foreign_dig,
        discharge_receipt_bytes: wrong_tree_ec_raw,
      },
    ],
  }
  let (ok_wt, miss_wt) = evaluate_stage5_gate(
    st5_a,
    wrong_tree_inp,
    verifier=gv,
    attachment_store=store,
    expected_discharge_envelopes=[("FOREIGN-1", wrong_tree_env)],
  ).unwrap()
  assert_false(ok_wt)
  assert_eq(miss_wt, ["FOREIGN-1"])
  // 6c. Wrong-toolchain discharge (`tc_b` != `tc`) rejected!
  let wrong_tc_ec_raw = make_ec(tree_a, tc_b)
  let wrong_tc_env = @ev.sha256_bytes_hex(wrong_tc_ec_raw)
  let wrong_tc_inp : Stage5GateInputs = {
    ..base_s5_inp,
    discharges: [
      {
        contract_id: "FOREIGN-1",
        contract_digest: foreign_dig,
        discharge_receipt_bytes: wrong_tc_ec_raw,
      },
    ],
  }
  let (ok_wtc, miss_wtc) = evaluate_stage5_gate(
    st5_a,
    wrong_tc_inp,
    verifier=gv,
    attachment_store=store,
    expected_discharge_envelopes=[("FOREIGN-1", wrong_tc_env)],
  ).unwrap()
  assert_false(ok_wtc)
  assert_eq(miss_wtc, ["FOREIGN-1"])
  // 6d. Stage-5 advancing gate issuance refused with missing/wrong-tree discharge!
  assert_true(
    issue_pipeline_stage_gate_receipt(
      verifier=replay,
      stage=Stage5,
      issuer=master,
      registry=reg,
      evidence_receipts=[v_ev_a],
      parent_receipt=v_g4b_ok,
      audit_approval_sha256=appr_a,
      row="STAGE-ROW",
      checker_digest=chk,
      limits=q13_wb_limits(),
      provenance=q13_wb_prov(),
      attachment_store=store,
      advancing=true,
      stage5_state_and_inputs=Some((st5_a, wrong_tree_inp)),
      gate_verifier=Some(gv),
      expected_discharge_envelopes=[("FOREIGN-1", wrong_tree_env)],
    )
    is Err(_),
  )
  // 6e. Positive: exact (tree_a, tc) EasyCrypt proved discharge allows Stage 5 gate & advancement!
  let valid_s5_inp : Stage5GateInputs = {
    ..base_s5_inp,
    discharges: [
      {
        contract_id: "FOREIGN-1",
        contract_digest: foreign_dig,
        discharge_receipt_bytes: valid_ec_raw,
      },
    ],
  }
  let g5_ok = issue_pipeline_stage_gate_receipt(
    verifier=replay,
    stage=Stage5,
    issuer=master,
    registry=reg,
    evidence_receipts=[v_ev_a],
    parent_receipt=v_g4b_ok,
    audit_approval_sha256=appr_a,
    row="STAGE-ROW",
    checker_digest=chk,
    limits=q13_wb_limits(),
    provenance=q13_wb_prov(),
    attachment_store=store,
    advancing=true,
    stage5_state_and_inputs=Some((st5_a, valid_s5_inp)),
    gate_verifier=Some(gv),
    expected_discharge_envelopes=[("FOREIGN-1", valid_ec_env)],
  ).unwrap()
  let g5_ok_raw = g5_ok.to_canonical_bytes()
  // Advancing Stage 5 WITHOUT stage5_inputs refused (no caller Boolean bypass!)
  assert_true(
    advance_pipeline_stage(
      st5_a,
      Stage6,
      g5_ok_raw,
      gv,
      store,
      expected_envelope_sha256=@ev.sha256_bytes_hex(g5_ok_raw),
    )
    is Err(_),
  )
  let st6_a = advance_pipeline_stage(
    st5_a,
    Stage6,
    g5_ok_raw,
    gv,
    store,
    expected_envelope_sha256=@ev.sha256_bytes_hex(g5_ok_raw),
    stage5_inputs=Some(valid_s5_inp),
    expected_discharge_envelopes=[("FOREIGN-1", valid_ec_env)],
  ).unwrap()
  assert_eq(st6_a.current_stage, Stage6)
}

///|
test "W3-10: Stage-2 contract sealing, contract-digest route back to Stage 2, and invalidation/refusal of pre-change gates" {
  let tree = q13_wb_tree()
  let tc = "tc:sha256:" + q13_wb_sha("c")
  let chk = "sha256:" + q13_wb_sha("d")
  let dig_v1 = "sha256:" + q13_wb_sha("a")
  let dig_v2 = "sha256:" + q13_wb_sha("f")
  let master : @ev.ReceiptIssuer = { id: "mc", role: @ev.MasterCoordinator }
  let worker : @ev.ReceiptIssuer = { id: "wk", role: @ev.BackendLane }
  let reg = @ev.IssuerRegistry::new()
  reg.register_master_coordinator("mc")
  reg.register_backend_lane("wk")
  let cat = @ev.TrustCatalog::new(
    catalog_name="q13-w3-10-cat",
    catalog_sha256="sha256:" + q13_wb_sha("7"),
  )
  let gv = @ev.GateVerifier::new(issuers=reg, trust_catalog=cat)
  let store = @ev.AttachmentStore::new()
  let replay : PipelineFixtureReplayVerifier = {
    override_tree: None,
    override_toolchain: None,
  }
  let (st0, ro) = open_pipeline_run(
    run_id="run-w3-10",
    issuer=master,
    registry=reg,
    tree~,
    dirty_count=0,
    toolchain_digest=tc,
    checker_digest=chk,
    target="sf",
    claim="Q13",
    budget="4h",
    min_requirements_sha256=q13_wb_sha("9"),
    limits=q13_wb_limits(),
    provenance=q13_wb_prov(),
  ).unwrap()
  let ro_raw = ro.to_canonical_bytes()
  let v_ro = gv.ingest_receipt_bytes(
    ro_raw,
    attachment_store=store,
    expected_envelope_sha256=st0.run_open_envelope_sha256,
  ).unwrap()
  let st1 = advance_pipeline_stage(
    st0,
    Stage1,
    ro_raw,
    gv,
    store,
    expected_envelope_sha256=st0.run_open_envelope_sha256,
  ).unwrap()
  let ev_r = @ev.ReceiptV2::create(
    kind=@ev.Evidence,
    result=@ev.Proved,
    evidence_level=@ev.L2,
    tree~,
    dirty_count=0,
    row="W3-10-ROW",
    method_name="m",
    backend="lean",
    checker_digest=chk,
    toolchain_digest=tc,
    limits=q13_wb_limits(),
    reads=[],
    attachments=[],
    per_goal_axioms=[],
    named_assumptions=[],
    issuer=worker,
    provenance=q13_wb_prov(),
  ).unwrap()
  let ev_raw = ev_r.to_canonical_bytes()
  let v_ev = gv.ingest_receipt_bytes(
    ev_raw,
    attachment_store=store,
    expected_envelope_sha256=@ev.sha256_bytes_hex(ev_raw),
  ).unwrap()
  let appr = store.store_audit_approval({
    approval_id: "appr-w3-10",
    subject: "W3-10-ROW",
    tree_oid: tree,
    decision: @ev.Approved,
    auditor_id: "astra",
    round: 1,
    report_sha256: q13_wb_sha("b"),
  }).unwrap().sha256

  let g1 = issue_pipeline_stage_gate_receipt(
    verifier=replay,
    stage=Stage1,
    issuer=master,
    registry=reg,
    evidence_receipts=[v_ev],
    parent_receipt=v_ro,
    audit_approval_sha256=appr,
    row="W3-10-ROW",
    checker_digest=chk,
    limits=q13_wb_limits(),
    provenance=q13_wb_prov(),
    attachment_store=store,
  ).unwrap()
  let g1_raw = g1.to_canonical_bytes()
  let v_g1 = gv.ingest_receipt_bytes(
    g1_raw,
    attachment_store=store,
    expected_envelope_sha256=@ev.sha256_bytes_hex(g1_raw),
  ).unwrap()
  let st2_unsealed = advance_pipeline_stage(
    st1,
    Stage2,
    g1_raw,
    gv,
    store,
    expected_envelope_sha256=@ev.sha256_bytes_hex(g1_raw),
  ).unwrap()

  // Unsealed Stage 2 MUST NOT advance to Stage 3!
  let g2 = issue_pipeline_stage_gate_receipt(
    verifier=replay,
    stage=Stage2,
    issuer=master,
    registry=reg,
    evidence_receipts=[v_ev],
    parent_receipt=v_g1,
    audit_approval_sha256=appr,
    row="W3-10-ROW",
    checker_digest=chk,
    limits=q13_wb_limits(),
    provenance=q13_wb_prov(),
    attachment_store=store,
    contract_epoch=0,
  ).unwrap()
  let g2_raw = g2.to_canonical_bytes()
  let v_g2 = gv.ingest_receipt_bytes(
    g2_raw,
    attachment_store=store,
    expected_envelope_sha256=@ev.sha256_bytes_hex(g2_raw),
  ).unwrap()
  assert_true(
    advance_pipeline_stage(
      st2_unsealed,
      Stage3,
      g2_raw,
      gv,
      store,
      expected_envelope_sha256=@ev.sha256_bytes_hex(g2_raw),
    )
    is Err(_),
  )

  // Seal Stage 2 contracts -> sealed_contract_digests populated in controller state!
  let nodes : Array[PipelineObligationNode] = [
    { ..q13_wb_node("C1", @ev.L3, @ev.L2), contract_digest: dig_v1 },
  ]
  let (st2_sealed, rep_s2) = evaluate_and_seal_stage2(st2_unsealed, nodes, None).unwrap()
  assert_true(rep_s2.passed)
  assert_true(st2_sealed.stage2_sealed)
  assert_eq(st2_sealed.sealed_contract_digests, [("C1", dig_v1)])

  let st3 = advance_pipeline_stage(
    st2_sealed,
    Stage3,
    g2_raw,
    gv,
    store,
    expected_envelope_sha256=@ev.sha256_bytes_hex(g2_raw),
  ).unwrap()
  let g3 = issue_pipeline_stage_gate_receipt(
    verifier=replay,
    stage=Stage3,
    issuer=master,
    registry=reg,
    evidence_receipts=[v_ev],
    parent_receipt=v_g2,
    audit_approval_sha256=appr,
    row="W3-10-ROW",
    checker_digest=chk,
    limits=q13_wb_limits(),
    provenance=q13_wb_prov(),
    attachment_store=store,
    contract_epoch=0,
  ).unwrap()
  let g3_raw = g3.to_canonical_bytes()
  let v_g3 = gv.ingest_receipt_bytes(
    g3_raw,
    attachment_store=store,
    expected_envelope_sha256=@ev.sha256_bytes_hex(g3_raw),
  ).unwrap()
  let st4a_unverified = advance_pipeline_stage(
    st3,
    Stage4a,
    g3_raw,
    gv,
    store,
    expected_envelope_sha256=@ev.sha256_bytes_hex(g3_raw),
  ).unwrap()
  let ev_c1 = @ev.ReceiptV2::create(
    kind=@ev.Evidence,
    result=@ev.Proved,
    evidence_level=@ev.L3,
    tree~,
    dirty_count=0,
    row="C1",
    method_name="lean-audit",
    backend="lean",
    checker_digest=chk,
    toolchain_digest=tc,
    limits=q13_wb_limits(),
    reads=[],
    attachments=[],
    per_goal_axioms=[],
    named_assumptions=[],
    issuer=worker,
    provenance=q13_wb_prov(),
    extensions=[
      { key: "x-evidence.contract-digest", value: @ev.ExtString(dig_v1) },
    ],
  ).unwrap()
  let ev_c1_raw = ev_c1.to_canonical_bytes()
  let st4a = record_verified_obligation_evidence(
    st4a_unverified,
    ev_c1_raw,
    gv,
    store,
    expected_envelope_sha256=@ev.sha256_bytes_hex(ev_c1_raw),
    require_proved=true,
  ).unwrap()
  let g4a = issue_pipeline_stage_gate_receipt(
    verifier=replay,
    stage=Stage4a,
    issuer=master,
    registry=reg,
    evidence_receipts=[v_ev],
    parent_receipt=v_g3,
    audit_approval_sha256=appr,
    row="W3-10-ROW",
    checker_digest=chk,
    limits=q13_wb_limits(),
    provenance=q13_wb_prov(),
    attachment_store=store,
    advancing=true,
    applied_stop_reason="done",
    holding_triggers=["done"],
    contract_epoch=0,
  ).unwrap()
  let g4a_raw = g4a.to_canonical_bytes()
  let st4b = advance_pipeline_stage(
    st4a,
    Stage4b,
    g4a_raw,
    gv,
    store,
    expected_envelope_sha256=@ev.sha256_bytes_hex(g4a_raw),
  ).unwrap()

  // Trigger contract digest change at Stage 4b -> MUST mutate controller state back to Stage 2
  // and invalidate ALL pre-change gates (Stage 2, Stage 3, Stage 4a)!
  let inc : HillClimbCandidate = {
    candidate_id: "inc",
    tree_oid: tree,
    obligations: nodes,
    axioms: [],
    security_gate_results: [("ct", @ev.Passed)],
    contract_digests: [("C1", dig_v1)],
    latency_ns: 1000L,
  }
  let changed_cand : HillClimbCandidate = {
    ..inc,
    candidate_id: "cand-mutated-contract",
    contract_digests: [("C1", dig_v2)],
  }
  let (st_rolled_back, adm) = apply_hill_climb_candidate_to_state(
    st4b, inc, changed_cand,
  )
  assert_false(adm.admissible)
  assert_true(adm.contract_digest_changed)
  assert_eq(st_rolled_back.current_stage, Stage2)
  assert_false(st_rolled_back.stage2_sealed)
  assert_eq(st_rolled_back.sealed_contract_digests, [])
  assert_eq(st_rolled_back.contract_epoch, 1)
  assert_eq(st_rolled_back.last_gate_digest, g1.receipt_sha256())
  assert_eq(st_rolled_back.stage_gate_receipt_bytes.length(), 2) // only RunOpen + Stage1 kept
  assert_true(st_rolled_back.invalidated_gate_digests.contains(g2.receipt_sha256()))
  assert_true(st_rolled_back.invalidated_gate_digests.contains(g3.receipt_sha256()))
  assert_true(st_rolled_back.invalidated_gate_digests.contains(g4a.receipt_sha256()))

  // Re-seal Stage 2 in epoch 1, then verify EVERY pre-change gate receipt is STILL REFUSED!
  let nodes_v2 : Array[PipelineObligationNode] = [
    { ..q13_wb_node("C1", @ev.L3, @ev.L2), contract_digest: dig_v2 },
  ]
  let (st_resealed, _) = evaluate_and_seal_stage2(st_rolled_back, nodes_v2, None).unwrap()
  assert_true(
    advance_pipeline_stage(
      st_resealed,
      Stage3,
      g2_raw,
      gv,
      store,
      expected_envelope_sha256=@ev.sha256_bytes_hex(g2_raw),
    )
    is Err(_),
  )
  assert_true(
    advance_pipeline_stage(
      st_resealed,
      Stage4a,
      g3_raw,
      gv,
      store,
      expected_envelope_sha256=@ev.sha256_bytes_hex(g3_raw),
    )
    is Err(_),
  )
  assert_true(
    advance_pipeline_stage(
      st_resealed,
      Stage4b,
      g4a_raw,
      gv,
      store,
      expected_envelope_sha256=@ev.sha256_bytes_hex(g4a_raw),
    )
    is Err(_),
  )
}

///|
test "W3-11: ABBA recomputes gain/p95/nf/ref-gain from verified samples, rejects summary-only mutations, binds run/host/config, and checks +2*NF/+5*NF/+10*NF thresholds" {
  let tree = q13_wb_tree()
  let other_tree = "3333333333333333333333333333333333333333"
  let tc = "tc:sha256:" + q13_wb_sha("c")
  let chk = "sha256:" + q13_wb_sha("d")
  let worker : @ev.ReceiptIssuer = { id: "bench-lane", role: @ev.BackendLane }
  let cfg = q13_wb_bench_cfg(n=21, w=3, c=5, min_ms=10, host="tyr-pinned-0")
  let cfg_raw = create_benchmark_config_receipt(
    cfg~,
    tree~,
    dirty_count=0,
    toolchain_digest=tc,
    checker_digest=chk,
    issuer=worker,
    limits=q13_wb_limits(),
    provenance=q13_wb_prov(),
  ).unwrap().to_canonical_bytes()
  // A/A session with exact nf = 20000 ppm (2%): a1=100000, a2=102000 -> med=1020000, mad=0, nf=20000
  let aa_sess = execute_abba_benchmark_session(
    config_receipt_bytes=cfg_raw,
    baseline_id="inc-0",
    candidate_id="inc-0",
    run_baseline_call=fn(i) { @utf8.encode("v" + i.to_string()) },
    run_candidate_call=fn(i) { @utf8.encode("v" + i.to_string()) },
    expected_output_for_call=fn(i) { @utf8.encode("v" + i.to_string()) },
    measure_baseline_run_ns=fn(_i, _w) { 500000L },
    measure_candidate_run_ns=fn(_i, _w) { 510000L },
  ).unwrap()
  let nf = compute_aa_noise_floor(
    aa_session=aa_sess,
    tree~,
    dirty_count=0,
    toolchain_digest=tc,
    checker_digest=chk,
    issuer=worker,
    limits=q13_wb_limits(),
    provenance=q13_wb_prov(),
  ).unwrap()
  assert_eq(nf.nf_ppm, 20000L)

  let base_st : PipelineRunState = {
    run_id: "r-w3-11",
    tree_oid: tree,
    toolchain_digest: tc,
    current_stage: Stage4b,
    run_open_receipt_sha256: q13_wb_sha("b"),
    run_open_envelope_sha256: q13_wb_sha("b"),
    last_gate_digest: q13_wb_sha("b"),
    stage_gate_receipt_bytes: [],
    stage4a_tree_oid: tree,
    stage5_reference_sha256: "",
    incumbent_id: "inc-0",
    incumbent_tree_oid: tree,
    stage_start_reference_id: "inc-0",
    reference_gain_g_ppm: 0L,
    consecutive_checker_tool_errors: 0,
    recorded_checker_outcomes: [],
    checker_error_streak_candidates: [],
    soundness_ledger: @ev.SoundnessRecordLedger::empty(),
    used_backends: ["lean"],
    sealed_obligations: [],
    verified_obligation_ids: [],
    sealed_obligation_requirements: [],
    sealed_contract_digests: [],
    sealed_foreign_contracts: [],
    stage2_sealed: true,
    contract_epoch: 0,
    invalidated_gate_digests: [],
    benchmark_config_digest: "",
    benchmark_host_id: "",
    accepted_in_current_stage: 0,
  }
  let st = bind_benchmark_config_to_run(base_st, cfg_raw).unwrap()
  assert_eq(st.benchmark_config_digest, cfg.canonical_digest())
  assert_eq(st.benchmark_host_id, "tyr-pinned-0")

  // Threshold fixture 1: +2*NF (gain = 40000 ppm == 2 * 20000 ppm boundary tie) -> REJECTED!
  let sess_2nf = execute_abba_benchmark_session(
    config_receipt_bytes=cfg_raw,
    baseline_id="inc-0",
    candidate_id="cand-2nf",
    run_baseline_call=fn(i) { @utf8.encode("v" + i.to_string()) },
    run_candidate_call=fn(i) { @utf8.encode("v" + i.to_string()) },
    expected_output_for_call=fn(i) { @utf8.encode("v" + i.to_string()) },
    measure_baseline_run_ns=fn(_i, _w) { 500000L },
    measure_candidate_run_ns=fn(_i, _w) { 480000L },
  ).unwrap()
  let dec_2nf = select_abba_candidate(st, sess_2nf, nf).unwrap()
  assert_false(dec_2nf.accepted)
  assert_eq(dec_2nf.gain_ppm, 40000L)

  // Threshold fixture 2: +5*NF (gain = 100000 ppm > 2 * 20000 ppm, valid p95) -> ACCEPTED!
  let sess_5nf = execute_abba_benchmark_session(
    config_receipt_bytes=cfg_raw,
    baseline_id="inc-0",
    candidate_id="cand-5nf",
    run_baseline_call=fn(i) { @utf8.encode("v" + i.to_string()) },
    run_candidate_call=fn(i) { @utf8.encode("v" + i.to_string()) },
    expected_output_for_call=fn(i) { @utf8.encode("v" + i.to_string()) },
    measure_baseline_run_ns=fn(_i, _w) { 500000L },
    measure_candidate_run_ns=fn(_i, _w) { 450000L },
  ).unwrap()
  let dec_5nf = select_abba_candidate(st, sess_5nf, nf).unwrap()
  assert_true(dec_5nf.accepted)
  assert_eq(dec_5nf.gain_ppm, 100000L)

  // Threshold fixture 3: +10*NF (gain = 200000 ppm > 2 * 20000 ppm, valid p95) -> ACCEPTED!
  let sess_10nf = execute_abba_benchmark_session(
    config_receipt_bytes=cfg_raw,
    baseline_id="inc-0",
    candidate_id="cand-10nf",
    run_baseline_call=fn(i) { @utf8.encode("v" + i.to_string()) },
    run_candidate_call=fn(i) { @utf8.encode("v" + i.to_string()) },
    expected_output_for_call=fn(i) { @utf8.encode("v" + i.to_string()) },
    measure_baseline_run_ns=fn(_i, _w) { 500000L },
    measure_candidate_run_ns=fn(_i, _w) { 400000L },
  ).unwrap()
  let dec_10nf = select_abba_candidate(st, sess_10nf, nf).unwrap()
  assert_true(dec_10nf.accepted)
  assert_eq(dec_10nf.gain_ppm, 200000L)

  // Summary-only mutation 1: mutate gain_ppm while keeping entries fixed -> Q13[abba-summary-mismatch]
  match select_abba_candidate(st, { ..sess_2nf, gain_ppm: 90000L }, nf) {
    Err(msg) => assert_true(msg.contains("Q13[abba-summary-mismatch]"))
    Ok(_) => fail("expected Q13[abba-summary-mismatch] for mutated gain_ppm")
  }
  // Summary-only mutation 2: mutate candidate_p95_ns -> Q13[abba-summary-mismatch]
  match select_abba_candidate(st, { ..sess_5nf, candidate_p95_ns: 1000L }, nf) {
    Err(msg) => assert_true(msg.contains("Q13[abba-summary-mismatch]"))
    Ok(_) => fail("expected Q13[abba-summary-mismatch] for mutated candidate_p95_ns")
  }
  // Summary-only mutation 3: mutate baseline_p95_ns -> Q13[abba-summary-mismatch]
  match select_abba_candidate(st, { ..sess_5nf, baseline_p95_ns: 999999L }, nf) {
    Err(msg) => assert_true(msg.contains("Q13[abba-summary-mismatch]"))
    Ok(_) => fail("expected Q13[abba-summary-mismatch] for mutated baseline_p95_ns")
  }
  // Summary-only mutation 4: mutate external nf.nf_ppm while keeping sealed A/A receipt fixed -> Q13[noise-floor-mismatch]
  match select_abba_candidate(st, sess_2nf, { ..nf, nf_ppm: 1000L }) {
    Err(msg) => assert_true(msg.contains("Q13[noise-floor-mismatch]"))
    Ok(_) => fail("expected Q13[noise-floor-mismatch] for mutated external nf_ppm")
  }
  // Summary-only mutation 5: mutate direct_reference_session.gain_ppm -> Q13[ref-gain-mismatch]
  match
    promote_incumbent_with_reference_gain(
      state=st,
      new_incumbent_id="cand-5nf",
      new_incumbent_tree_oid=tree,
      direct_reference_session={ ..sess_5nf, gain_ppm: 500000L },
      tree~,
      dirty_count=0,
      toolchain_digest=tc,
      checker_digest=chk,
      issuer=worker,
      limits=q13_wb_limits(),
      provenance=q13_wb_prov(),
    ) {
    Err(msg) => assert_true(msg.contains("Q13[ref-gain-mismatch]"))
    Ok(_) => fail("expected Q13[ref-gain-mismatch] for mutated direct ref gain_ppm")
  }

  // Run-binding negative tests: wrong host / wrong config / wrong tree / candidate==incumbent
  let other_host_cfg = q13_wb_bench_cfg(n=21, w=3, c=5, min_ms=10, host="other-host")
  let other_host_raw = create_benchmark_config_receipt(
    cfg=other_host_cfg,
    tree~,
    dirty_count=0,
    toolchain_digest=tc,
    checker_digest=chk,
    issuer=worker,
    limits=q13_wb_limits(),
    provenance=q13_wb_prov(),
  ).unwrap().to_canonical_bytes()
  let other_host_sess = execute_abba_benchmark_session(
    config_receipt_bytes=other_host_raw,
    baseline_id="inc-0",
    candidate_id="cand-other-host",
    run_baseline_call=fn(i) { @utf8.encode("v" + i.to_string()) },
    run_candidate_call=fn(i) { @utf8.encode("v" + i.to_string()) },
    expected_output_for_call=fn(i) { @utf8.encode("v" + i.to_string()) },
    measure_baseline_run_ns=fn(_i, _w) { 500000L },
    measure_candidate_run_ns=fn(_i, _w) { 400000L },
  ).unwrap()
  assert_true(select_abba_candidate(st, other_host_sess, nf) is Err(_))
  // Wrong tree on config receipt rejected by bind_benchmark_config_to_run
  let other_tree_cfg_raw = create_benchmark_config_receipt(
    cfg~,
    tree=other_tree,
    dirty_count=0,
    toolchain_digest=tc,
    checker_digest=chk,
    issuer=worker,
    limits=q13_wb_limits(),
    provenance=q13_wb_prov(),
  ).unwrap().to_canonical_bytes()
  assert_true(bind_benchmark_config_to_run(base_st, other_tree_cfg_raw) is Err(_))
  // Candidate ID equal to incumbent ID rejected
  assert_true(select_abba_candidate(st, aa_sess, nf) is Err(_))
}

///|
test "W3-12: E2 tracks distinct (candidate_id, relevant_checker) once, validates attempt history, ignores unused checkers, resets on pass, and opens fault & blocks stage ONLY after 3 distinct exhausted candidates at u=0" {
  let tree = q13_wb_tree()
  let tc = "tc:sha256:" + q13_wb_sha("c")
  let base_st : PipelineRunState = {
    run_id: "r-w3-12",
    tree_oid: tree,
    toolchain_digest: tc,
    current_stage: Stage4a,
    run_open_receipt_sha256: q13_wb_sha("b"),
    run_open_envelope_sha256: q13_wb_sha("b"),
    last_gate_digest: q13_wb_sha("b"),
    stage_gate_receipt_bytes: [],
    stage4a_tree_oid: tree,
    stage5_reference_sha256: "",
    incumbent_id: "inc-0",
    incumbent_tree_oid: tree,
    stage_start_reference_id: "inc-0",
    reference_gain_g_ppm: 0L,
    consecutive_checker_tool_errors: 0,
    recorded_checker_outcomes: [],
    checker_error_streak_candidates: [],
    soundness_ledger: @ev.SoundnessRecordLedger::empty(),
    used_backends: ["lean"],
    sealed_obligations: [],
    verified_obligation_ids: [],
    sealed_obligation_requirements: [],
    sealed_contract_digests: [],
    sealed_foreign_contracts: [],
    stage2_sealed: true,
    contract_epoch: 0,
    invalidated_gate_digests: [],
    benchmark_config_digest: "",
    benchmark_host_id: "",
    accepted_in_current_stage: 0,
  }

  // Case 1: Duplicate delivery of SAME exhausted candidate C1 three times -> counts as 1, NOT 3, NO fault!
  let mut st_dup = base_st
  let c1_exh = evaluate_candidate_with_retry_cap("C1", [
    @ev.ToolError, @ev.ToolError, @ev.ToolError,
  ])
  for _ in 0..<3 {
    let (ns, opened) = record_candidate_checker_outcome(
      st_dup,
      c1_exh,
      backend="lean",
    ).unwrap()
    assert_false(opened)
    st_dup = ns
  }
  assert_eq(st_dup.consecutive_checker_tool_errors, 1)
  assert_eq(st_dup.recorded_checker_outcomes.length(), 1)
  assert_eq(st_dup.soundness_ledger.entries.length(), 0)
  // Conflicting duplicate outcome for C1 rejected!
  let c1_pass = evaluate_candidate_with_retry_cap("C1", [@ev.Passed])
  assert_true(
    record_candidate_checker_outcome(st_dup, c1_pass, backend="lean") is Err(_),
  )
  // Stage 4a at u=0 still allows `done` (no ledger fault opened!)
  assert_eq(
    evaluate_stage4a_stop_from_state(st_dup, 0).applied,
    Some(StopDone),
  )

  // Case 2: Partial retries (< 3 attempts on ToolError/Timeout) REJECTED!
  let part1 = evaluate_candidate_with_retry_cap("C-part1", [@ev.ToolError])
  assert_false(part1.rejected_retry_exhausted)
  assert_false(part1.finished_with_tool_error)
  assert_true(
    record_candidate_checker_outcome(base_st, part1, backend="lean") is Err(_),
  )
  let part2 = evaluate_candidate_with_retry_cap("C-part2", [
    @ev.ToolError, @ev.Timeout,
  ])
  assert_true(
    record_candidate_checker_outcome(base_st, part2, backend="lean") is Err(_),
  )
  // Forged summary claiming finished_with_tool_error=true on 2-attempt history REJECTED!
  let forged_part : CandidateRetryResult = {
    ..part2,
    attempts_run: 3,
    retries_used: 2,
    rejected_retry_exhausted: true,
    finished_with_tool_error: true,
  }
  assert_true(
    record_candidate_checker_outcome(base_st, forged_part, backend="lean")
    is Err(_),
  )
  // Empty attempt history REJECTED!
  let empty_res = evaluate_candidate_with_retry_cap("C-empty", [])
  assert_true(
    record_candidate_checker_outcome(base_st, empty_res, backend="lean")
    is Err(_),
  )

  // Case 3: Unused/irrelevant checker ignored (3 distinct exhausted candidates on unused backend -> 0 streak, 0 faults!)
  let mut st_unused = base_st
  for cid in ["U1", "U2", "U3"] {
    let r = evaluate_candidate_with_retry_cap(cid, [
      @ev.ToolError, @ev.ToolError, @ev.ToolError,
    ])
    let (ns, opened) = record_candidate_checker_outcome(
      st_unused,
      r,
      backend="unused-checker",
    ).unwrap()
    assert_false(opened)
    st_unused = ns
  }
  assert_eq(st_unused.consecutive_checker_tool_errors, 0)
  assert_eq(st_unused.soundness_ledger.entries.length(), 0)
  assert_eq(
    evaluate_stage4a_stop_from_state(st_unused, 0).applied,
    Some(StopDone),
  )

  // Case 4: Streak reset on passing candidate (2 exhausted -> 1 passed resets to 0 -> 1 exhausted => streak 1, NO fault)
  let mut st_rst = base_st
  for cid in ["R1", "R2"] {
    let r = evaluate_candidate_with_retry_cap(cid, [
      @ev.ToolError, @ev.ToolError, @ev.ToolError,
    ])
    let (ns, opened) = record_candidate_checker_outcome(
      st_rst,
      r,
      backend="lean",
    ).unwrap()
    assert_false(opened)
    st_rst = ns
  }
  assert_eq(st_rst.consecutive_checker_tool_errors, 2)
  let r_pass = evaluate_candidate_with_retry_cap("R3-pass", [@ev.Passed])
  let (st_rst2, opened_pass) = record_candidate_checker_outcome(
    st_rst,
    r_pass,
    backend="lean",
  ).unwrap()
  assert_false(opened_pass)
  assert_eq(st_rst2.consecutive_checker_tool_errors, 0)
  assert_eq(st_rst2.checker_error_streak_candidates.length(), 0)
  let r4 = evaluate_candidate_with_retry_cap("R4-te", [
    @ev.ToolError, @ev.ToolError, @ev.ToolError,
  ])
  let (st_rst3, opened_r4) = record_candidate_checker_outcome(
    st_rst2,
    r4,
    backend="lean",
  ).unwrap()
  assert_false(opened_r4)
  assert_eq(st_rst3.consecutive_checker_tool_errors, 1)
  assert_eq(st_rst3.soundness_ledger.entries.length(), 0)
  assert_eq(
    evaluate_stage4a_stop_from_state(st_rst3, 0).applied,
    Some(StopDone),
  )

  // Case 5: 3 DISTINCT exhausted candidates at u=0 on relevant checker open ledger fault & block Stage 4a!
  let mut st_3 = base_st
  let opened_seq : Array[Bool] = []
  for cid in ["D1", "D2", "D3"] {
    let r = evaluate_candidate_with_retry_cap(cid, [
      @ev.ToolError, @ev.ToolError, @ev.ToolError,
    ])
    let (ns, opened) = record_candidate_checker_outcome(
      st_3,
      r,
      backend="lean",
    ).unwrap()
    opened_seq.push(opened)
    st_3 = ns
  }
  assert_eq(opened_seq, [false, false, true])
  assert_eq(st_3.consecutive_checker_tool_errors, 3)
  assert_eq(st_3.soundness_ledger.entries.length(), 1)
  let stop_eval = evaluate_stage4a_stop_from_state(st_3, 0)
  assert_eq(stop_eval.applied, Some(StopSoundnessBlock))
  assert_false(stop_eval.holding_triggers.contains(StopDone))
  assert_false(stage4a_can_exit_done(0, st_3.soundness_ledger, st_3.used_backends))
}

///|
test "W3-03 r3: Stage 2 verifies genuine unmodified MARS link-release receipt format and rejects mutations" {
  let tree = q13_wb_tree()
  let tc = "tc:sha256:" + q13_wb_sha("c")
  let chk = "sha256:" + q13_wb_sha("d")
  let d1 = q13_wb_sha("1")
  let d2 = q13_wb_sha("2")
  let d3 = q13_wb_sha("3")
  let d4 = q13_wb_sha("4")
  let nodes : Array[PipelineObligationNode] = [
    {
      ..q13_wb_node("ALT-A", @ev.L3, @ev.L2, symbol_name="core::alt_a"),
      contract_digest: d3,
    },
    {
      ..q13_wb_node("ALT-B", @ev.L3, @ev.L2, symbol_name="core::alt_b"),
      contract_digest: d4,
    },
    {
      ..q13_wb_node(
        "GIVEN-ASSUMED-1",
        @ev.L0,
        @ev.L1,
        is_named_assumption=true,
        verdict=@ev.Unknown,
        obs_level=@ev.L0,
        symbol_name="given::assumed",
      ),
      contract_digest: d1,
    },
    {
      ..q13_wb_node(
        "OBL-CORE-1",
        @ev.L3,
        @ev.L2,
        plain_uses=["GIVEN-ASSUMED-1"],
        uses_any_groups=[["ALT-B", "ALT-A"]],
        symbol_name="core::obl",
      ),
      contract_digest: d2,
    },
  ]
  let cdigs : Array[(String, String)] = [
    ("ALT-A", d3),
    ("ALT-B", d4),
    ("GIVEN-ASSUMED-1", d1),
    ("OBL-CORE-1", d2),
  ]
  let sym_cdigs : Array[(String, String)] = [
    ("core::alt_a", d3),
    ("core::alt_b", d4),
    ("given::assumed", d1),
    ("core::obl", d2),
  ]
  let exp : Stage2LinkExpectation = {
    release_target: "REL-MARS-1",
    tree_oid: tree,
    toolchain_digest: tc,
    expected_evidence_level: @ev.L3,
    expected_named_assumptions: ["GIVEN-ASSUMED-1"],
    expected_unsatisfied_paths: [],
    expected_leftover_premises: [],
    expected_contract_digests: cdigs,
    expected_symbol_contracts: sym_cdigs,
    expected_method_name: "release-path-link",
    expected_backend: "mars-release-linker",
    expected_tool: "mars1",
  }
  // Exact canonical Stage-2 graph digest matching libs/mars/src/checker/q11_contract_model.mbt
  let canonical_s2_preimage = "domain=silverfire-stage2-release-link-graph/1\n" +
    "target=REL-MARS-1\n" +
    "node=ALT-A|" + d3 + "|fc0|na0|[]|[]\n" +
    "node=ALT-B|" + d4 + "|fc0|na0|[]|[]\n" +
    "node=GIVEN-ASSUMED-1|" + d1 + "|fc0|na1|[]|[]\n" +
    "node=OBL-CORE-1|" + d2 + "|fc0|na0|[\"GIVEN-ASSUMED-1\"]|[\"[\\\"ALT-A\\\",\\\"ALT-B\\\"]\"]\n"
  let expected_s2_sha = @ev.sha256_utf8_hex(canonical_s2_preimage)
  assert_eq(compute_stage2_contract_graph_digest(nodes, "REL-MARS-1"), expected_s2_sha)

  let make_mars_receipt = fn(
    target : String,
    rel_target : String,
    level : @ev.EvidenceLevel,
    rel_level : String,
    assumps : Array[String],
    ext_assumps : Array[String],
    unsat : Array[String],
    leftover : Array[String],
    row_digs : Array[String],
    exp_contracts : Array[String],
    obs_contracts : Array[String],
    s2_graph_sha : String,
    method_name : String,
    backend : String,
    tool : String,
  ) -> Bytes {
    @ev.ReceiptV2::create(
      kind=@ev.Evidence,
      result=@ev.Passed,
      evidence_level=level,
      tree~,
      dirty_count=0,
      row=target,
      method_name~,
      backend~,
      checker_digest=chk,
      toolchain_digest=tc,
      limits=q13_wb_limits(),
      reads=[
        { path: "release-link-graph", sha256: q13_wb_sha("9") },
        { path: "stage2-release-link-graph", sha256: s2_graph_sha },
      ],
      attachments=[],
      per_goal_axioms=[],
      named_assumptions=assumps,
      issuer={ id: "mars-release-linker", role: @ev.BackendLane },
      provenance={
        started_at: "2026-12-19T00:00:00Z",
        finished_at: "2026-12-19T00:00:01Z",
        exit_code: 0,
        tool,
        command: [tool, "link-release", target],
        host: "local",
      },
      extensions=[
        { key: "x-link.target", value: @ev.ExtString(target) },
        { key: "x-link.verdict", value: @ev.ExtString("passed") },
        { key: "x-link.unsatisfied-paths", value: @ev.ExtStringArray(unsat) },
        { key: "x-link.leftover-premises", value: @ev.ExtStringArray(leftover) },
        { key: "x-link.contract-digest-ok", value: @ev.ExtBool(true) },
        { key: "x-link.soundness-gate-ok", value: @ev.ExtBool(true) },
        { key: "x-release.target", value: @ev.ExtString(rel_target) },
        { key: "x-release.evidence-level", value: @ev.ExtString(rel_level) },
        { key: "x-release.graph-sha256", value: @ev.ExtString(q13_wb_sha("9")) },
        { key: "x-release.stage2-graph-sha256", value: @ev.ExtString(s2_graph_sha) },
        { key: "x-release.row-contract-digests", value: @ev.ExtStringArray(row_digs) },
        { key: "x-release.expected-contracts", value: @ev.ExtStringArray(exp_contracts) },
        { key: "x-release.observed-contracts", value: @ev.ExtStringArray(obs_contracts) },
        { key: "x-release.assumptions", value: @ev.ExtStringArray(ext_assumps) },
      ],
    )
    .unwrap()
    .to_canonical_bytes()
  }

  let row_digs = encode_stage2_contract_digests(cdigs)
  let sym_contracts = encode_stage2_symbol_contracts(sym_cdigs).unwrap()
  let genuine_raw = make_mars_receipt(
    "REL-MARS-1",
    "REL-MARS-1",
    @ev.L3,
    "L3",
    ["GIVEN-ASSUMED-1"],
    ["GIVEN-ASSUMED-1"],
    [],
    [],
    row_digs,
    sym_contracts,
    sym_contracts,
    expected_s2_sha,
    "release-path-link",
    "mars-release-linker",
    "mars1",
  )

  // Genuine unmodified MARS link-release receipt MUST succeed first
  let verified_assumps = verify_stage2_link_receipt_bytes(genuine_raw, nodes, exp).unwrap()
  assert_eq(verified_assumps, ["GIVEN-ASSUMED-1"])
  let s2_ok = evaluate_stage2_gate(nodes, Some(genuine_raw), link_expectation=Some(exp)).unwrap()
  assert_true(s2_ok.passed)
  assert_eq(s2_ok.excluded_assumptions, ["GIVEN-ASSUMED-1"])

  // Mutate x-release.target -> MUST fail
  let bad_rel_target = make_mars_receipt(
    "REL-MARS-1",
    "OTHER-TARGET",
    @ev.L3,
    "L3",
    ["GIVEN-ASSUMED-1"],
    ["GIVEN-ASSUMED-1"],
    [],
    [],
    row_digs,
    sym_contracts,
    sym_contracts,
    expected_s2_sha,
    "release-path-link",
    "mars-release-linker",
    "mars1",
  )
  assert_true(verify_stage2_link_receipt_bytes(bad_rel_target, nodes, exp) is Err(_))

  // Mutate graph structure (reuse genuine receipt on modified graph with same contract digests) -> MUST fail
  let alt_nodes : Array[PipelineObligationNode] = [
    nodes[0],
    nodes[1],
    nodes[2],
    { ..nodes[3], uses_any_groups: [["ALT-A", "ALT-C"]] },
  ]
  assert_true(verify_stage2_link_receipt_bytes(genuine_raw, alt_nodes, exp) is Err(_))

  // Mutate x-release.assumptions (extra assumption) -> MUST fail
  let extra_assump_raw = make_mars_receipt(
    "REL-MARS-1",
    "REL-MARS-1",
    @ev.L3,
    "L3",
    ["GIVEN-ASSUMED-1"],
    ["GIVEN-ASSUMED-1", "UNLISTED-ASSUMP"],
    [],
    [],
    row_digs,
    sym_contracts,
    sym_contracts,
    expected_s2_sha,
    "release-path-link",
    "mars-release-linker",
    "mars1",
  )
  assert_true(verify_stage2_link_receipt_bytes(extra_assump_raw, nodes, exp) is Err(_))

  // Mutate x-release.expected-contracts vs x-release.observed-contracts -> MUST fail
  let bad_contracts = make_mars_receipt(
    "REL-MARS-1",
    "REL-MARS-1",
    @ev.L3,
    "L3",
    ["GIVEN-ASSUMED-1"],
    ["GIVEN-ASSUMED-1"],
    [],
    [],
    row_digs,
    sym_contracts,
    ["core::obl=" + q13_wb_sha("f")],
    expected_s2_sha,
    "release-path-link",
    "mars-release-linker",
    "mars1",
  )
  assert_true(verify_stage2_link_receipt_bytes(bad_contracts, nodes, exp) is Err(_))

  // Mutate x-release.evidence-level -> MUST fail
  let bad_rel_level = make_mars_receipt(
    "REL-MARS-1",
    "REL-MARS-1",
    @ev.L3,
    "L2",
    ["GIVEN-ASSUMED-1"],
    ["GIVEN-ASSUMED-1"],
    [],
    [],
    row_digs,
    sym_contracts,
    sym_contracts,
    expected_s2_sha,
    "release-path-link",
    "mars-release-linker",
    "mars1",
  )
  assert_true(verify_stage2_link_receipt_bytes(bad_rel_level, nodes, exp) is Err(_))
}

///|
test "W3-03 fu: Stage-2 link verifier rejects paired expected/observed-contracts substitution and forged symbol" {
  let tree = q13_wb_tree()
  let tc = "tc:sha256:" + q13_wb_sha("c")
  let chk = "sha256:" + q13_wb_sha("d")
  let dig_a = q13_wb_sha("a")
  let dig_b = q13_wb_sha("b")
  let nodes : Array[PipelineObligationNode] = [
    {
      ..q13_wb_node("T", @ev.L3, @ev.L2, symbol_name="x"),
      contract_digest: dig_a,
    },
  ]
  let cdigs : Array[(String, String)] = [("T", dig_a)]
  let sym_cdigs : Array[(String, String)] = [("x", dig_a)]
  let exp : Stage2LinkExpectation = {
    release_target: "T",
    tree_oid: tree,
    toolchain_digest: tc,
    expected_evidence_level: @ev.L3,
    expected_named_assumptions: [],
    expected_unsatisfied_paths: [],
    expected_leftover_premises: [],
    expected_contract_digests: cdigs,
    expected_symbol_contracts: sym_cdigs,
    expected_method_name: "release-path-link",
    expected_backend: "mars-release-linker",
    expected_tool: "mars1",
  }
  let s2_sha = compute_stage2_contract_graph_digest(nodes, "T")
  let row_digs = encode_stage2_contract_digests(cdigs)
  let make_rcpt = fn(exp_c : Array[String], obs_c : Array[String]) -> Bytes {
    @ev.ReceiptV2::create(
      kind=@ev.Evidence,
      result=@ev.Passed,
      evidence_level=@ev.L3,
      tree~,
      dirty_count=0,
      row="T",
      method_name="release-path-link",
      backend="mars-release-linker",
      checker_digest=chk,
      toolchain_digest=tc,
      limits=q13_wb_limits(),
      reads=[
        { path: "release-link-graph", sha256: q13_wb_sha("9") },
        { path: "stage2-release-link-graph", sha256: s2_sha },
      ],
      attachments=[],
      per_goal_axioms=[],
      named_assumptions=[],
      issuer={ id: "mars-release-linker", role: @ev.BackendLane },
      provenance={
        started_at: "2026-12-19T00:00:00Z",
        finished_at: "2026-12-19T00:00:01Z",
        exit_code: 0,
        tool: "mars1",
        command: ["mars1", "link-release", "T"],
        host: "local",
      },
      extensions=[
        { key: "x-link.target", value: @ev.ExtString("T") },
        { key: "x-link.verdict", value: @ev.ExtString("passed") },
        { key: "x-link.unsatisfied-paths", value: @ev.ExtStringArray([]) },
        { key: "x-link.leftover-premises", value: @ev.ExtStringArray([]) },
        { key: "x-link.contract-digest-ok", value: @ev.ExtBool(true) },
        { key: "x-link.soundness-gate-ok", value: @ev.ExtBool(true) },
        { key: "x-release.target", value: @ev.ExtString("T") },
        { key: "x-release.evidence-level", value: @ev.ExtString("L3") },
        { key: "x-release.graph-sha256", value: @ev.ExtString(q13_wb_sha("9")) },
        { key: "x-release.stage2-graph-sha256", value: @ev.ExtString(s2_sha) },
        { key: "x-release.row-contract-digests", value: @ev.ExtStringArray(row_digs) },
        { key: "x-release.expected-contracts", value: @ev.ExtStringArray(exp_c) },
        { key: "x-release.observed-contracts", value: @ev.ExtStringArray(obs_c) },
        { key: "x-release.assumptions", value: @ev.ExtStringArray([]) },
      ],
    )
    .unwrap()
    .to_canonical_bytes()
  }
  // Positive: matching independent symbol-to-row digest passes
  let good_raw = make_rcpt(["x=" + dig_a], ["x=" + dig_a])
  assert_eq(verify_stage2_link_receipt_bytes(good_raw, nodes, exp).unwrap(), [])

  // Astra exact paired substitution: BOTH expected-contracts AND observed-contracts = ["x=" + b*64]
  // while sealed node and row-contract-digests still say T = a*64 -> MUST FAIL!
  let paired_sub = make_rcpt(["x=" + dig_b], ["x=" + dig_b])
  match verify_stage2_link_receipt_bytes(paired_sub, nodes, exp) {
    Err(e) => assert_true(e.contains("independent sealed symbol-to-row"))
    Ok(_) => assert_true(false)
  }

  // Forged symbol name with matching digest: BOTH = ["wrong_sym=" + a*64] -> MUST FAIL!
  let forged_sym = make_rcpt(["wrong_sym=" + dig_a], ["wrong_sym=" + dig_a])
  match verify_stage2_link_receipt_bytes(forged_sym, nodes, exp) {
    Err(e) => assert_true(e.contains("independent sealed symbol-to-row"))
    Ok(_) => assert_true(false)
  }

  // Missing independent symbol_name on node with contract_digest -> MUST FAIL fail-closed!
  let no_sym_nodes : Array[PipelineObligationNode] = [
    { ..nodes[0], symbol_name: "" },
  ]
  match verify_stage2_link_receipt_bytes(good_raw, no_sym_nodes, exp) {
    Err(e) => assert_true(e.contains("missing independent symbol_name"))
    Ok(_) => assert_true(false)
  }

  // Stage2LinkExpectation expected_symbol_contracts mismatch against sealed nodes -> MUST FAIL!
  let bad_exp : Stage2LinkExpectation = {
    ..exp,
    expected_symbol_contracts: [("x", dig_b)],
  }
  match verify_stage2_link_receipt_bytes(good_raw, nodes, bad_exp) {
    Err(e) => assert_true(e.contains("node symbol contracts do not match Stage2LinkExpectation"))
    Ok(_) => assert_true(false)
  }
}

///|
test "W3-09 r3: Stage-5 unauthorized issuer discharge and self-reported done with outstanding obligations MUST fail" {
  let tree = q13_wb_tree()
  let tc = "tc:sha256:" + q13_wb_sha("c")
  let chk = "sha256:" + q13_wb_sha("d")
  let foreign_dig = "sha256:" + q13_wb_sha("e")
  let master : @ev.ReceiptIssuer = { id: "mc-w309", role: @ev.MasterCoordinator }
  let worker : @ev.ReceiptIssuer = { id: "wk-w309", role: @ev.BackendLane }
  let rogue : @ev.ReceiptIssuer = { id: "rogue-unregistered-issuer", role: @ev.BackendLane }
  let reg = @ev.IssuerRegistry::new()
  reg.register_master_coordinator("mc-w309")
  reg.register_backend_lane("wk-w309")
  let cat = @ev.TrustCatalog::new(
    catalog_name="w309-cat",
    catalog_sha256="sha256:" + q13_wb_sha("9"),
  )
  let gv = @ev.GateVerifier::new(issuers=reg, trust_catalog=cat)
  let store = @ev.AttachmentStore::new()
  let replay : PipelineFixtureReplayVerifier = {
    override_tree: None,
    override_toolchain: None,
  }
  let (st0, ro) = open_pipeline_run(
    run_id="run-w309-r3",
    issuer=master,
    registry=reg,
    tree~,
    dirty_count=0,
    toolchain_digest=tc,
    checker_digest=chk,
    target="t",
    claim="c",
    budget="4h",
    min_requirements_sha256=q13_wb_sha("a"),
    limits=q13_wb_limits(),
    provenance=q13_wb_prov(),
  ).unwrap()
  let ro_raw = ro.to_canonical_bytes()
  let v_ro = gv.ingest_receipt_bytes(
    ro_raw,
    attachment_store=store,
    expected_envelope_sha256=@ev.sha256_bytes_hex(ro_raw),
  ).unwrap()
  let ev_other = @ev.ReceiptV2::create(
    kind=@ev.Evidence,
    result=@ev.Proved,
    evidence_level=@ev.L2,
    tree~,
    dirty_count=0,
    row="UNRELATED-ROW",
    method_name="m",
    backend="lean",
    checker_digest=chk,
    toolchain_digest=tc,
    limits=q13_wb_limits(),
    reads=[],
    attachments=[],
    per_goal_axioms=[],
    named_assumptions=[],
    issuer=worker,
    provenance=q13_wb_prov(),
  ).unwrap()
  let ev_other_raw = ev_other.to_canonical_bytes()
  let v_ev_other = gv.ingest_receipt_bytes(
    ev_other_raw,
    attachment_store=store,
    expected_envelope_sha256=@ev.sha256_bytes_hex(ev_other_raw),
  ).unwrap()
  let appr = store
    .store_audit_approval({
      approval_id: "appr-w309-r3",
      subject: "W309-ROW",
      tree_oid: tree,
      decision: @ev.Approved,
      auditor_id: "astra",
      round: 3,
      report_sha256: q13_wb_sha("b"),
    })
    .unwrap()
    .sha256

  let st1 = advance_pipeline_stage(
    st0,
    Stage1,
    ro_raw,
    gv,
    store,
    expected_envelope_sha256=@ev.sha256_bytes_hex(ro_raw),
  ).unwrap()
  let g1 = issue_pipeline_stage_gate_receipt(
    verifier=replay,
    stage=Stage1,
    issuer=master,
    registry=reg,
    evidence_receipts=[v_ev_other],
    parent_receipt=v_ro,
    audit_approval_sha256=appr,
    row="W309-ROW",
    checker_digest=chk,
    limits=q13_wb_limits(),
    provenance=q13_wb_prov(),
    attachment_store=store,
    run_id="run-w309-r3",
  ).unwrap()
  let g1_raw = g1.to_canonical_bytes()
  let v_g1 = gv.ingest_receipt_bytes(
    g1_raw,
    attachment_store=store,
    expected_envelope_sha256=@ev.sha256_bytes_hex(g1_raw),
  ).unwrap()
  let st2_u = advance_pipeline_stage(
    st1,
    Stage2,
    g1_raw,
    gv,
    store,
    expected_envelope_sha256=@ev.sha256_bytes_hex(g1_raw),
  ).unwrap()
  let s2_nodes : Array[PipelineObligationNode] = [
    {
      ..q13_wb_node("FOREIGN-1", @ev.L2, @ev.L2, is_provisional_stage5_foreign=true),
      backend: "easycrypt",
      contract_digest: foreign_dig,
    },
    q13_wb_node("CORE-OWED-1", @ev.L3, @ev.L2, plain_uses=["FOREIGN-1"]),
  ]
  let (st2, _) = evaluate_and_seal_stage2(st2_u, s2_nodes, None).unwrap()
  let g2 = issue_pipeline_stage_gate_receipt(
    verifier=replay,
    stage=Stage2,
    issuer=master,
    registry=reg,
    evidence_receipts=[v_ev_other],
    parent_receipt=v_g1,
    audit_approval_sha256=appr,
    row="W309-ROW",
    checker_digest=chk,
    limits=q13_wb_limits(),
    provenance=q13_wb_prov(),
    attachment_store=store,
    run_id="run-w309-r3",
  ).unwrap()
  let g2_raw = g2.to_canonical_bytes()
  let v_g2 = gv.ingest_receipt_bytes(
    g2_raw,
    attachment_store=store,
    expected_envelope_sha256=@ev.sha256_bytes_hex(g2_raw),
  ).unwrap()
  let st3 = advance_pipeline_stage(
    st2,
    Stage3,
    g2_raw,
    gv,
    store,
    expected_envelope_sha256=@ev.sha256_bytes_hex(g2_raw),
  ).unwrap()
  let g3 = issue_pipeline_stage_gate_receipt(
    verifier=replay,
    stage=Stage3,
    issuer=master,
    registry=reg,
    evidence_receipts=[v_ev_other],
    parent_receipt=v_g2,
    audit_approval_sha256=appr,
    row="W309-ROW",
    checker_digest=chk,
    limits=q13_wb_limits(),
    provenance=q13_wb_prov(),
    attachment_store=store,
    run_id="run-w309-r3",
  ).unwrap()
  let g3_raw = g3.to_canonical_bytes()
  let v_g3 = gv.ingest_receipt_bytes(
    g3_raw,
    attachment_store=store,
    expected_envelope_sha256=@ev.sha256_bytes_hex(g3_raw),
  ).unwrap()
  let st4a = advance_pipeline_stage(
    st3,
    Stage4a,
    g3_raw,
    gv,
    store,
    expected_envelope_sha256=@ev.sha256_bytes_hex(g3_raw),
  ).unwrap()
  // Self-consistent "done" gate receipt claiming unsatisfied-rows=[] while CORE-OWED-1 was NEVER verified!
  let g4a_premature = issue_pipeline_stage_gate_receipt(
    verifier=replay,
    stage=Stage4a,
    issuer=master,
    registry=reg,
    evidence_receipts=[v_ev_other],
    parent_receipt=v_g3,
    audit_approval_sha256=appr,
    row="W309-ROW",
    checker_digest=chk,
    limits=q13_wb_limits(),
    provenance=q13_wb_prov(),
    attachment_store=store,
    advancing=true,
    applied_stop_reason="done",
    holding_triggers=["done"],
    unsatisfied_rows=[],
    run_id="run-w309-r3",
  ).unwrap()
  let g4a_raw = g4a_premature.to_canonical_bytes()
  // Red repro #3: MUST reject self-consistent "done" gate when CORE-OWED-1 is outstanding!
  assert_eq(compute_outstanding_obligations(st4a), ["CORE-OWED-1"])
  match
    advance_pipeline_stage(
      st4a,
      Stage4b,
      g4a_raw,
      gv,
      store,
      expected_envelope_sha256=@ev.sha256_bytes_hex(g4a_raw),
    ) {
    Err(e) => assert_true(e.contains("Q13[done-with-outstanding-obligations]"))
    Ok(_) => assert_true(false)
  }

  // Also reject self-consistent "target met" gate at Stage 4b when CORE-OWED-1 is unverified!
  let v_g4a = gv.ingest_receipt_bytes(
    g4a_raw,
    attachment_store=store,
    expected_envelope_sha256=@ev.sha256_bytes_hex(g4a_raw),
  ).unwrap()
  let g4b_tm = issue_pipeline_stage_gate_receipt(
    verifier=replay,
    stage=Stage4b,
    issuer=master,
    registry=reg,
    evidence_receipts=[v_ev_other],
    parent_receipt=v_g4a,
    audit_approval_sha256=appr,
    row="W309-ROW",
    checker_digest=chk,
    limits=q13_wb_limits(),
    provenance=q13_wb_prov(),
    attachment_store=store,
    advancing=true,
    applied_stop_reason="target met",
    holding_triggers=["target met"],
    unsatisfied_rows=[],
    run_id="run-w309-r3",
  ).unwrap()
  let g4b_tm_raw = g4b_tm.to_canonical_bytes()
  let st4b_unverified = {
    ..st4a,
    current_stage: Stage4b,
    last_gate_digest: g4a_premature.receipt_sha256(),
  }
  match
    advance_pipeline_stage(
      st4b_unverified,
      Stage5,
      g4b_tm_raw,
      gv,
      store,
      expected_envelope_sha256=@ev.sha256_bytes_hex(g4b_tm_raw),
    ) {
    Err(e) => assert_true(e.contains("Q13[done-with-outstanding-obligations]"))
    Ok(_) => assert_true(false)
  }

  // Now record GateVerifier-verified evidence for CORE-OWED-1 -> Stage 4a -> 4b -> 5 succeeds!
  let ev_core_owed = @ev.ReceiptV2::create(
    kind=@ev.Evidence,
    result=@ev.Proved,
    evidence_level=@ev.L3,
    tree~,
    dirty_count=0,
    row="CORE-OWED-1",
    method_name="lean-audit",
    backend="lean",
    checker_digest=chk,
    toolchain_digest=tc,
    limits=q13_wb_limits(),
    reads=[],
    attachments=[],
    per_goal_axioms=[],
    named_assumptions=[],
    issuer=worker,
    provenance=q13_wb_prov(),
    extensions=[
      {
        key: "x-evidence.contract-digest",
        value: @ev.ExtString("sha256:" + q13_wb_sha("a")),
      },
    ],
  ).unwrap()
  let ev_core_owed_raw = ev_core_owed.to_canonical_bytes()
  let st4a_verified = record_verified_obligation_evidence(
    st4a,
    ev_core_owed_raw,
    gv,
    store,
    expected_envelope_sha256=@ev.sha256_bytes_hex(ev_core_owed_raw),
    require_proved=true,
  ).unwrap()
  assert_eq(compute_outstanding_obligations(st4a_verified), [])
  let st4b = advance_pipeline_stage(
    st4a_verified,
    Stage4b,
    g4a_raw,
    gv,
    store,
    expected_envelope_sha256=@ev.sha256_bytes_hex(g4a_raw),
  ).unwrap()
  let g4b = issue_pipeline_stage_gate_receipt(
    verifier=replay,
    stage=Stage4b,
    issuer=master,
    registry=reg,
    evidence_receipts=[v_ev_other],
    parent_receipt=v_g4a,
    audit_approval_sha256=appr,
    row="W309-ROW",
    checker_digest=chk,
    limits=q13_wb_limits(),
    provenance=q13_wb_prov(),
    attachment_store=store,
    advancing=true,
    applied_stop_reason="plateau",
    holding_triggers=["plateau"],
    run_id="run-w309-r3",
  ).unwrap()
  let g4b_raw = g4b.to_canonical_bytes()
  let v_g4b = gv.ingest_receipt_bytes(
    g4b_raw,
    attachment_store=store,
    expected_envelope_sha256=@ev.sha256_bytes_hex(g4b_raw),
  ).unwrap()
  let st5 = advance_pipeline_stage(
    st4b,
    Stage5,
    g4b_raw,
    gv,
    store,
    expected_envelope_sha256=@ev.sha256_bytes_hex(g4b_raw),
  ).unwrap()

  // Red repro #1: Stage 5 gate issuance with reissued same-tree, same-toolchain EasyCrypt
  // discharge from UNAUTHORIZED issuer MUST fail with Q13[stage5-discharge-unverified]!
  let rogue_ec = @ev.ReceiptV2::create(
    kind=@ev.Evidence,
    result=@ev.Proved,
    evidence_level=@ev.L2,
    tree~,
    dirty_count=0,
    row="FOREIGN-1",
    method_name="easycrypt-discharge",
    backend="easycrypt",
    checker_digest=chk,
    toolchain_digest=tc,
    limits=q13_wb_limits(),
    reads=[],
    attachments=[],
    per_goal_axioms=[],
    named_assumptions=[],
    issuer=rogue,
    provenance=q13_wb_prov(),
    extensions=[
      { key: "x-foreign.contract-id", value: @ev.ExtString("FOREIGN-1") },
      { key: "x-foreign.contract-digest", value: @ev.ExtString(foreign_dig) },
    ],
  )
  .unwrap()
  .to_canonical_bytes()
  let rogue_ec_env = @ev.sha256_bytes_hex(rogue_ec)
  let rogue_s5_inp : Stage5GateInputs = {
    stage4b_gate_receipt_bytes: g4b_raw,
    jazz_sources: ["kernel.jazz"],
    jasminc_version: PIPELINE_JASMINC_PIN,
    safe_x86_reference_sha256: "sha256:" + q13_wb_sha("5"),
    q12_observations_sha256: "sha256:" + q13_wb_sha("6"),
    linked_artifact_manifest_sha256: "sha256:" + q13_wb_sha("8"),
    required_foreign_contracts: [("FOREIGN-1", foreign_dig)],
    discharges: [
      {
        contract_id: "FOREIGN-1",
        contract_digest: foreign_dig,
        discharge_receipt_bytes: rogue_ec,
      },
    ],
  }
  // 1a. Missing gate_verifier at Stage 5 issuance -> Q13[stage5-discharge-unverified]
  match
    issue_pipeline_stage_gate_receipt(
      verifier=replay,
      stage=Stage5,
      issuer=master,
      registry=reg,
      evidence_receipts=[v_ev_other],
      parent_receipt=v_g4b,
      audit_approval_sha256=appr,
      row="W309-ROW",
      checker_digest=chk,
      limits=q13_wb_limits(),
      provenance=q13_wb_prov(),
      attachment_store=store,
      advancing=true,
      run_id="run-w309-r3",
      stage5_state_and_inputs=Some((st5, rogue_s5_inp)),
      expected_discharge_envelopes=[("FOREIGN-1", rogue_ec_env)],
    ) {
    Err(e) => assert_true(e.contains("Q13[stage5-discharge-unverified]"))
    Ok(_) => assert_true(false)
  }
  // 1b. With gate_verifier + matching envelope, unauthorized issuer -> Q13[stage5-discharge-unverified]
  match
    issue_pipeline_stage_gate_receipt(
      verifier=replay,
      stage=Stage5,
      issuer=master,
      registry=reg,
      evidence_receipts=[v_ev_other],
      parent_receipt=v_g4b,
      audit_approval_sha256=appr,
      row="W309-ROW",
      checker_digest=chk,
      limits=q13_wb_limits(),
      provenance=q13_wb_prov(),
      attachment_store=store,
      advancing=true,
      run_id="run-w309-r3",
      stage5_state_and_inputs=Some((st5, rogue_s5_inp)),
      gate_verifier=Some(gv),
      expected_discharge_envelopes=[("FOREIGN-1", rogue_ec_env)],
    ) {
    Err(e) => assert_true(e.contains("Q13[stage5-discharge-unverified]"))
    Ok(_) => assert_true(false)
  }

  // Red repro #2: Genuine authorized discharge with MISSING or WRONG expected_discharge_envelopes
  // MUST fail with Q13[stage5-discharge-envelope-mismatch] (no self-hashing!)
  let valid_ec = @ev.ReceiptV2::create(
    kind=@ev.Evidence,
    result=@ev.Proved,
    evidence_level=@ev.L2,
    tree~,
    dirty_count=0,
    row="FOREIGN-1",
    method_name="easycrypt-discharge",
    backend="easycrypt",
    checker_digest=chk,
    toolchain_digest=tc,
    limits=q13_wb_limits(),
    reads=[],
    attachments=[],
    per_goal_axioms=[],
    named_assumptions=[],
    issuer=worker,
    provenance=q13_wb_prov(),
    extensions=[
      { key: "x-foreign.contract-id", value: @ev.ExtString("FOREIGN-1") },
      { key: "x-foreign.contract-digest", value: @ev.ExtString(foreign_dig) },
    ],
  )
  .unwrap()
  .to_canonical_bytes()
  let valid_ec_env = @ev.sha256_bytes_hex(valid_ec)
  let valid_s5_inp : Stage5GateInputs = {
    ..rogue_s5_inp,
    discharges: [
      {
        contract_id: "FOREIGN-1",
        contract_digest: foreign_dig,
        discharge_receipt_bytes: valid_ec,
      },
    ],
  }
  // 2a. Missing expected_discharge_envelopes -> Q13[stage5-discharge-envelope-mismatch]
  match
    evaluate_stage5_gate(
      st5,
      valid_s5_inp,
      verifier=gv,
      attachment_store=store,
      expected_discharge_envelopes=[],
    ) {
    Err(e) => assert_true(e.contains("Q13[stage5-discharge-envelope-mismatch]"))
    Ok(_) => assert_true(false)
  }
  // 2b. Wrong expected_discharge_envelopes -> Q13[stage5-discharge-envelope-mismatch]
  match
    evaluate_stage5_gate(
      st5,
      valid_s5_inp,
      verifier=gv,
      attachment_store=store,
      expected_discharge_envelopes=[("FOREIGN-1", q13_wb_sha("f"))],
    ) {
    Err(e) => assert_true(e.contains("Q13[stage5-discharge-envelope-mismatch]"))
    Ok(_) => assert_true(false)
  }
  // 2c. Positive: authorized issuer + exact independent expected_discharge_envelopes succeeds!
  let g5_ok = issue_pipeline_stage_gate_receipt(
    verifier=replay,
    stage=Stage5,
    issuer=master,
    registry=reg,
    evidence_receipts=[v_ev_other],
    parent_receipt=v_g4b,
    audit_approval_sha256=appr,
    row="W309-ROW",
    checker_digest=chk,
    limits=q13_wb_limits(),
    provenance=q13_wb_prov(),
    attachment_store=store,
    advancing=true,
    run_id="run-w309-r3",
    stage5_state_and_inputs=Some((st5, valid_s5_inp)),
    gate_verifier=Some(gv),
    expected_discharge_envelopes=[("FOREIGN-1", valid_ec_env)],
  ).unwrap()
  let g5_ok_raw = g5_ok.to_canonical_bytes()
  // Advancing Stage 5 with wrong envelope fails with Q13[stage5-discharge-envelope-mismatch]
  match
    advance_pipeline_stage(
      st5,
      Stage6,
      g5_ok_raw,
      gv,
      store,
      expected_envelope_sha256=@ev.sha256_bytes_hex(g5_ok_raw),
      stage5_inputs=Some(valid_s5_inp),
      expected_discharge_envelopes=[("FOREIGN-1", q13_wb_sha("f"))],
    ) {
    Err(e) => assert_true(e.contains("Q13[stage5-discharge-envelope-mismatch]"))
    Ok(_) => assert_true(false)
  }
  // Advancing Stage 5 with exact independent expected_discharge_envelopes succeeds!
  let st6 = advance_pipeline_stage(
    st5,
    Stage6,
    g5_ok_raw,
    gv,
    store,
    expected_envelope_sha256=@ev.sha256_bytes_hex(g5_ok_raw),
    stage5_inputs=Some(valid_s5_inp),
    expected_discharge_envelopes=[("FOREIGN-1", valid_ec_env)],
  ).unwrap()
  assert_eq(st6.current_stage, Stage6)
}

///|
test "W3-09 fu: Stage-2 seal derives required level, proved verdict, and contract digest; rejects L0-for-L3 and stale post-reseal credits" {
  let tree = q13_wb_tree()
  let tc = "tc:sha256:" + q13_wb_sha("c")
  let chk = "sha256:" + q13_wb_sha("d")
  let dig_a = q13_wb_sha("a")
  let dig_b = q13_wb_sha("b")
  let master : @ev.ReceiptIssuer = { id: "mc-w309-fu", role: @ev.MasterCoordinator }
  let worker : @ev.ReceiptIssuer = { id: "wk-w309-fu", role: @ev.BackendLane }
  let reg = @ev.IssuerRegistry::new()
  reg.register_master_coordinator("mc-w309-fu")
  reg.register_backend_lane("wk-w309-fu")
  let cat = @ev.TrustCatalog::new(
    catalog_name="q13-w309-fu-cat",
    catalog_sha256="sha256:" + q13_wb_sha("7"),
  )
  let gv = @ev.GateVerifier::new(issuers=reg, trust_catalog=cat)
  let store = @ev.AttachmentStore::new()
  let (st0, _) = open_pipeline_run(
    run_id="run-w309-fu",
    issuer=master,
    registry=reg,
    tree~,
    dirty_count=0,
    toolchain_digest=tc,
    checker_digest=chk,
    target="T-W309-FU",
    claim="claim",
    budget="1h",
    min_requirements_sha256="sha256:" + q13_wb_sha("2"),
    limits=q13_wb_limits(),
    provenance=q13_wb_prov(),
  ).unwrap()

  let nodes_a : Array[PipelineObligationNode] = [
    {
      ..q13_wb_node("OBL-L3-1", @ev.L3, @ev.L2, symbol_name="core::obl_l3"),
      requires_proved: true,
      contract_digest: dig_a,
    },
  ]
  let (st_sealed_a, rep_a) = evaluate_and_seal_stage2(st0, nodes_a, None).unwrap()
  assert_true(rep_a.passed)
  assert_eq(compute_outstanding_obligations(st_sealed_a), ["OBL-L3-1"])
  assert_eq(
    st_sealed_a.sealed_obligation_requirements,
    [
      {
        row_id: "OBL-L3-1",
        contract_digest: dig_a,
        required_level: @ev.L3,
        requires_proved: true,
      },
    ],
  )

  let make_ev = fn(
    res : @ev.EvidenceStatus,
    lvl : @ev.EvidenceLevel,
    exts : Array[@ev.ExtensionSlot],
  ) -> Bytes {
    @ev.ReceiptV2::create(
      kind=@ev.Evidence,
      result=res,
      evidence_level=lvl,
      tree~,
      dirty_count=0,
      row="OBL-L3-1",
      method_name="lean-audit",
      backend="lean",
      checker_digest=chk,
      toolchain_digest=tc,
      limits=q13_wb_limits(),
      reads=[],
      attachments=[],
      per_goal_axioms=[],
      named_assumptions=[],
      issuer=worker,
      provenance=q13_wb_prov(),
      extensions=exts,
    )
    .unwrap()
    .to_canonical_bytes()
  }

  // Astra bypass #1: verified Passed L0 receipt MUST NOT clear sealed L3 (requires_proved=true) obligation,
  // even when caller leaves require_proved at its default!
  let ev_l0_passed = make_ev(@ev.Passed, @ev.L0, [
    { key: "x-evidence.contract-digest", value: @ev.ExtString(dig_a) },
  ])
  match
    record_verified_obligation_evidence(
      st_sealed_a,
      ev_l0_passed,
      gv,
      store,
      expected_envelope_sha256=@ev.sha256_bytes_hex(ev_l0_passed),
    ) {
    Err(e) =>
      assert_true(
        e.contains("Q13[obligation-requires-proved]") ||
        e.contains("Q13[obligation-insufficient-level]"),
      )
    Ok(_) => assert_true(false)
  }
  assert_eq(st_sealed_a.verified_obligation_ids, [])

  // Passed L3 receipt (wrong verdict when seal requires_proved=true) -> MUST be rejected!
  let ev_l3_passed = make_ev(@ev.Passed, @ev.L3, [
    { key: "x-evidence.contract-digest", value: @ev.ExtString(dig_a) },
  ])
  match
    record_verified_obligation_evidence(
      st_sealed_a,
      ev_l3_passed,
      gv,
      store,
      expected_envelope_sha256=@ev.sha256_bytes_hex(ev_l3_passed),
    ) {
    Err(e) => assert_true(e.contains("Q13[obligation-requires-proved]"))
    Ok(_) => assert_true(false)
  }

  // Proved L0 receipt (insufficient rank for sealed L3) -> MUST be rejected!
  let ev_l0_proved = make_ev(@ev.Proved, @ev.L0, [
    { key: "x-evidence.contract-digest", value: @ev.ExtString(dig_a) },
  ])
  match
    record_verified_obligation_evidence(
      st_sealed_a,
      ev_l0_proved,
      gv,
      store,
      expected_envelope_sha256=@ev.sha256_bytes_hex(ev_l0_proved),
    ) {
    Err(e) => assert_true(e.contains("Q13[obligation-insufficient-level]"))
    Ok(_) => assert_true(false)
  }

  // Proved L2 receipt (below sealed L3 attainable target) -> MUST be rejected!
  let ev_l2_proved = make_ev(@ev.Proved, @ev.L2, [
    { key: "x-evidence.contract-digest", value: @ev.ExtString(dig_a) },
  ])
  match
    record_verified_obligation_evidence(
      st_sealed_a,
      ev_l2_proved,
      gv,
      store,
      expected_envelope_sha256=@ev.sha256_bytes_hex(ev_l2_proved),
    ) {
    Err(e) => assert_true(e.contains("Q13[obligation-insufficient-level]"))
    Ok(_) => assert_true(false)
  }

  // Proved L3 receipt with EMPTY extensions (missing x-evidence.contract-digest) -> MUST be rejected!
  let ev_l3_no_cd = make_ev(@ev.Proved, @ev.L3, [])
  match
    record_verified_obligation_evidence(
      st_sealed_a,
      ev_l3_no_cd,
      gv,
      store,
      expected_envelope_sha256=@ev.sha256_bytes_hex(ev_l3_no_cd),
    ) {
    Err(e) => assert_true(e.contains("Q13[obligation-contract-digest-mismatch]"))
    Ok(_) => assert_true(false)
  }

  // Genuine Proved L3 receipt with matching dig_a -> ACCEPTED and clears OBL-L3-1!
  let ev_l3_a = make_ev(@ev.Proved, @ev.L3, [
    { key: "x-evidence.contract-digest", value: @ev.ExtString(dig_a) },
  ])
  let st_credited_a = record_verified_obligation_evidence(
    st_sealed_a,
    ev_l3_a,
    gv,
    store,
    expected_envelope_sha256=@ev.sha256_bytes_hex(ev_l3_a),
  ).unwrap()
  assert_eq(st_credited_a.verified_obligation_ids, ["OBL-L3-1"])
  assert_eq(compute_outstanding_obligations(st_credited_a), [])

  // Astra bypass #2: contract changes a*64 -> b*64 (rollback + reseal) MUST clear prior credit
  // AND reject re-crediting the old a*64 Proved L3 receipt!
  let inc : HillClimbCandidate = {
    candidate_id: "inc-a",
    tree_oid: tree,
    obligations: nodes_a,
    axioms: [],
    security_gate_results: [("ct", @ev.Passed)],
    contract_digests: [("OBL-L3-1", dig_a)],
    latency_ns: 1000L,
  }
  let cand_b : HillClimbCandidate = {
    ..inc,
    candidate_id: "cand-b",
    contract_digests: [("OBL-L3-1", dig_b)],
  }
  let (st_rolled_back, adm) = apply_hill_climb_candidate_to_state(
    st_credited_a, inc, cand_b,
  )
  assert_true(adm.contract_digest_changed)
  assert_false(st_rolled_back.stage2_sealed)
  assert_eq(st_rolled_back.verified_obligation_ids, [])

  // Attempting to credit while unsealed (after rollback, before reseal) -> MUST fail!
  match
    record_verified_obligation_evidence(
      st_rolled_back,
      ev_l3_a,
      gv,
      store,
      expected_envelope_sha256=@ev.sha256_bytes_hex(ev_l3_a),
    ) {
    Err(e) => assert_true(e.contains("Q13[obligation-not-sealed]"))
    Ok(_) => assert_true(false)
  }

  // Reseal with contract_digest = b*64
  let nodes_b : Array[PipelineObligationNode] = [
    {
      ..q13_wb_node("OBL-L3-1", @ev.L3, @ev.L2, symbol_name="core::obl_l3"),
      requires_proved: true,
      contract_digest: dig_b,
    },
  ]
  let (st_resealed_b, rep_b) = evaluate_and_seal_stage2(
    st_rolled_back, nodes_b, None,
  ).unwrap()
  assert_true(rep_b.passed)
  assert_eq(st_resealed_b.verified_obligation_ids, [])
  assert_eq(compute_outstanding_obligations(st_resealed_b), ["OBL-L3-1"])

  // Also test direct reseal on already-credited state clears verified_obligation_ids
  let (st_direct_reseal_b, _) = evaluate_and_seal_stage2(
    st_credited_a, nodes_b, None,
  ).unwrap()
  assert_eq(st_direct_reseal_b.verified_obligation_ids, [])
  assert_eq(compute_outstanding_obligations(st_direct_reseal_b), ["OBL-L3-1"])

  // Old Proved L3 receipt with stale a*64 digest -> MUST BE REJECTED after reseal to b*64!
  match
    record_verified_obligation_evidence(
      st_resealed_b,
      ev_l3_a,
      gv,
      store,
      expected_envelope_sha256=@ev.sha256_bytes_hex(ev_l3_a),
    ) {
    Err(e) => assert_true(e.contains("Q13[obligation-contract-digest-mismatch]"))
    Ok(_) => assert_true(false)
  }
  assert_eq(st_resealed_b.verified_obligation_ids, [])

  // New Proved L3 receipt with matching b*64 x-evidence.contract-digest -> ACCEPTED!
  let ev_l3_b = make_ev(@ev.Proved, @ev.L3, [
    { key: "x-evidence.contract-digest", value: @ev.ExtString(dig_b) },
  ])
  let st_credited_b = record_verified_obligation_evidence(
    st_resealed_b,
    ev_l3_b,
    gv,
    store,
    expected_envelope_sha256=@ev.sha256_bytes_hex(ev_l3_b),
  ).unwrap()
  assert_eq(st_credited_b.verified_obligation_ids, ["OBL-L3-1"])
  assert_eq(compute_outstanding_obligations(st_credited_b), [])
}

///|
test "W3-11 r3: reject genuine B-vs-B A/A noise floor for incumbent A and reject receipts omitting sealed baseline-id/median/MAD stats" {
  let tree = q13_wb_tree()
  let tc = "tc:sha256:" + q13_wb_sha("c")
  let chk = "sha256:" + q13_wb_sha("d")
  let worker : @ev.ReceiptIssuer = { id: "bench-w311-r3", role: @ev.BackendLane }
  let cfg = q13_wb_bench_cfg(n=21, w=3, c=5, min_ms=10, host="tyr-pinned-0")
  let cfg_raw = create_benchmark_config_receipt(
    cfg~,
    tree~,
    dirty_count=0,
    toolchain_digest=tc,
    checker_digest=chk,
    issuer=worker,
    limits=q13_wb_limits(),
    provenance=q13_wb_prov(),
  )
  .unwrap()
  .to_canonical_bytes()
  let cfg_dig = cfg.canonical_digest()

  let base_st : PipelineRunState = {
    run_id: "r-w3-11-r3",
    tree_oid: tree,
    toolchain_digest: tc,
    current_stage: Stage4b,
    run_open_receipt_sha256: q13_wb_sha("b"),
    run_open_envelope_sha256: q13_wb_sha("b"),
    last_gate_digest: q13_wb_sha("b"),
    stage_gate_receipt_bytes: [],
    stage4a_tree_oid: tree,
    stage5_reference_sha256: "",
    incumbent_id: "A",
    incumbent_tree_oid: tree,
    stage_start_reference_id: "A",
    reference_gain_g_ppm: 0L,
    consecutive_checker_tool_errors: 0,
    recorded_checker_outcomes: [],
    checker_error_streak_candidates: [],
    soundness_ledger: @ev.SoundnessRecordLedger::empty(),
    used_backends: ["lean"],
    sealed_obligations: [],
    verified_obligation_ids: [],
    sealed_obligation_requirements: [],
    sealed_contract_digests: [],
    sealed_foreign_contracts: [],
    stage2_sealed: true,
    contract_epoch: 0,
    invalidated_gate_digests: [],
    benchmark_config_digest: "",
    benchmark_host_id: "",
    accepted_in_current_stage: 0,
  }
  let st = bind_benchmark_config_to_run(base_st, cfg_raw).unwrap()

  // Genuine, UNMUTATED A/A noise-floor receipt for OTHER baseline "B" vs "B" under SAME config/host/tree/toolchain
  let aa_b = execute_abba_benchmark_session(
    config_receipt_bytes=cfg_raw,
    baseline_id="B",
    candidate_id="B",
    run_baseline_call=fn(i) { @utf8.encode("v" + i.to_string()) },
    run_candidate_call=fn(i) { @utf8.encode("v" + i.to_string()) },
    expected_output_for_call=fn(i) { @utf8.encode("v" + i.to_string()) },
    measure_baseline_run_ns=fn(_i, _w) { 500000L },
    measure_candidate_run_ns=fn(_i, _w) { 505000L },
  ).unwrap()
  let nf_b = compute_aa_noise_floor(
    aa_session=aa_b,
    tree~,
    dirty_count=0,
    toolchain_digest=tc,
    checker_digest=chk,
    issuer=worker,
    limits=q13_wb_limits(),
    provenance=q13_wb_prov(),
  ).unwrap()

  // Genuine A/A noise-floor receipt for ACTIVE incumbent "A" vs "A"
  let aa_a = execute_abba_benchmark_session(
    config_receipt_bytes=cfg_raw,
    baseline_id="A",
    candidate_id="A",
    run_baseline_call=fn(i) { @utf8.encode("v" + i.to_string()) },
    run_candidate_call=fn(i) { @utf8.encode("v" + i.to_string()) },
    expected_output_for_call=fn(i) { @utf8.encode("v" + i.to_string()) },
    measure_baseline_run_ns=fn(_i, _w) { 500000L },
    measure_candidate_run_ns=fn(_i, _w) { 505000L },
  ).unwrap()
  let nf_a = compute_aa_noise_floor(
    aa_session=aa_a,
    tree~,
    dirty_count=0,
    toolchain_digest=tc,
    checker_digest=chk,
    issuer=worker,
    limits=q13_wb_limits(),
    provenance=q13_wb_prov(),
  ).unwrap()

  // Candidate session paired against active incumbent "A"
  let cand_vs_a = execute_abba_benchmark_session(
    config_receipt_bytes=cfg_raw,
    baseline_id="A",
    candidate_id="cand-1",
    run_baseline_call=fn(i) { @utf8.encode("v" + i.to_string()) },
    run_candidate_call=fn(i) { @utf8.encode("v" + i.to_string()) },
    expected_output_for_call=fn(i) { @utf8.encode("v" + i.to_string()) },
    measure_baseline_run_ns=fn(_i, _w) { 500000L },
    measure_candidate_run_ns=fn(_i, _w) { 420000L },
  ).unwrap()

  // 1. Genuine unmutated B-vs-B A/A receipt MUST be rejected for incumbent "A"!
  match select_abba_candidate(st, cand_vs_a, nf_b) {
    Err(e) => assert_true(e.contains("Q13[noise-floor-baseline-mismatch]"))
    Ok(_) => fail("expected Q13[noise-floor-baseline-mismatch] for B-vs-B A/A receipt on incumbent A")
  }

  // 2. Receipt omitting x-bench.median-ratio-ppm MUST be rejected!
  let no_median_rcpt = @ev.ReceiptV2::create(
    kind=@ev.Evidence,
    result=@ev.Passed,
    evidence_level=@ev.L0,
    tree~,
    dirty_count=0,
    row="Q13-25",
    method_name="benchmark-aa-noise-floor",
    backend="abba-benchmark-runner",
    checker_digest=chk,
    toolchain_digest=tc,
    limits=q13_wb_limits(),
    reads=[],
    attachments=[],
    per_goal_axioms=[],
    named_assumptions=[],
    issuer=worker,
    provenance=q13_wb_prov(),
    extensions=[
      { key: "x-bench.run-kind", value: @ev.ExtString("aa-noise-floor") },
      { key: "x-bench.config-digest", value: @ev.ExtString(cfg_dig) },
      { key: "x-bench.host-id", value: @ev.ExtString("tyr-pinned-0") },
      { key: "x-bench.baseline-id", value: @ev.ExtString("A") },
      { key: "x-bench.sample-count", value: @ev.ExtInt(21) },
      { key: "x-bench.nf-ppm", value: @ev.ExtInt(nf_a.nf_ppm.to_int()) },
      { key: "x-bench.mad-ppm", value: @ev.ExtInt(nf_a.mad_ppm.to_int()) },
    ],
  )
  .unwrap()
  .to_canonical_bytes()
  match select_abba_candidate(st, cand_vs_a, { ..nf_a, aa_receipt_bytes: no_median_rcpt }) {
    Err(e) => assert_true(e.contains("Q13[noise-floor-incomplete-stats]"))
    Ok(_) => fail("expected Q13[noise-floor-incomplete-stats] when x-bench.median-ratio-ppm omitted")
  }

  // 3. Receipt omitting x-bench.mad-ppm MUST be rejected!
  let no_mad_rcpt = @ev.ReceiptV2::create(
    kind=@ev.Evidence,
    result=@ev.Passed,
    evidence_level=@ev.L0,
    tree~,
    dirty_count=0,
    row="Q13-25",
    method_name="benchmark-aa-noise-floor",
    backend="abba-benchmark-runner",
    checker_digest=chk,
    toolchain_digest=tc,
    limits=q13_wb_limits(),
    reads=[],
    attachments=[],
    per_goal_axioms=[],
    named_assumptions=[],
    issuer=worker,
    provenance=q13_wb_prov(),
    extensions=[
      { key: "x-bench.run-kind", value: @ev.ExtString("aa-noise-floor") },
      { key: "x-bench.config-digest", value: @ev.ExtString(cfg_dig) },
      { key: "x-bench.host-id", value: @ev.ExtString("tyr-pinned-0") },
      { key: "x-bench.baseline-id", value: @ev.ExtString("A") },
      { key: "x-bench.sample-count", value: @ev.ExtInt(21) },
      { key: "x-bench.nf-ppm", value: @ev.ExtInt(nf_a.nf_ppm.to_int()) },
      { key: "x-bench.median-ratio-ppm", value: @ev.ExtInt(nf_a.median_ratio_ppm.to_int()) },
    ],
  )
  .unwrap()
  .to_canonical_bytes()
  match select_abba_candidate(st, cand_vs_a, { ..nf_a, aa_receipt_bytes: no_mad_rcpt }) {
    Err(e) => assert_true(e.contains("Q13[noise-floor-incomplete-stats]"))
    Ok(_) => fail("expected Q13[noise-floor-incomplete-stats] when x-bench.mad-ppm omitted")
  }

  // 4. Receipt omitting x-bench.baseline-id MUST be rejected!
  let no_base_rcpt = @ev.ReceiptV2::create(
    kind=@ev.Evidence,
    result=@ev.Passed,
    evidence_level=@ev.L0,
    tree~,
    dirty_count=0,
    row="Q13-25",
    method_name="benchmark-aa-noise-floor",
    backend="abba-benchmark-runner",
    checker_digest=chk,
    toolchain_digest=tc,
    limits=q13_wb_limits(),
    reads=[],
    attachments=[],
    per_goal_axioms=[],
    named_assumptions=[],
    issuer=worker,
    provenance=q13_wb_prov(),
    extensions=[
      { key: "x-bench.run-kind", value: @ev.ExtString("aa-noise-floor") },
      { key: "x-bench.config-digest", value: @ev.ExtString(cfg_dig) },
      { key: "x-bench.host-id", value: @ev.ExtString("tyr-pinned-0") },
      { key: "x-bench.sample-count", value: @ev.ExtInt(21) },
      { key: "x-bench.nf-ppm", value: @ev.ExtInt(nf_a.nf_ppm.to_int()) },
      { key: "x-bench.median-ratio-ppm", value: @ev.ExtInt(nf_a.median_ratio_ppm.to_int()) },
      { key: "x-bench.mad-ppm", value: @ev.ExtInt(nf_a.mad_ppm.to_int()) },
    ],
  )
  .unwrap()
  .to_canonical_bytes()
  match select_abba_candidate(st, cand_vs_a, { ..nf_a, aa_receipt_bytes: no_base_rcpt }) {
    Err(e) => assert_true(e.contains("Q13[noise-floor-incomplete-stats]"))
    Ok(_) => fail("expected Q13[noise-floor-incomplete-stats] when x-bench.baseline-id omitted")
  }

  // 5. Positive: genuine A-vs-A A/A receipt with all sealed statistics is ACCEPTED!
  let dec_ok = select_abba_candidate(st, cand_vs_a, nf_a).unwrap()
  assert_true(dec_ok.accepted)
}

///|
test "SF90-03: inconclusive run-open (timeout/unknown/unsupported/cancelled) and nonzero-exit stage gate fail closed across issuance, advancement, chain, and pipeline-check" {
  let tree = q13_wb_tree()
  let tc = "tc:sha256:" + q13_wb_sha("a")
  let chk = q13_wb_sha("b")
  let master : @ev.ReceiptIssuer = {
    id: "master-coord-sf90-03",
    role: @ev.MasterCoordinator,
  }
  let worker : @ev.ReceiptIssuer = {
    id: "backend-worker-sf90-03",
    role: @ev.BackendLane,
  }
  let reg = @ev.IssuerRegistry::new()
  reg.register_master_coordinator(master.id)
  reg.register_backend_lane(worker.id)
  let gv = @ev.GateVerifier::new(
    issuers=reg,
    trust_catalog=@ev.TrustCatalog::new(
      catalog_name="sf90-03",
      catalog_sha256=q13_wb_sha("c"),
    ),
  )
  let att = @ev.AttachmentStore::new()
  let ev_r = @ev.ReceiptV2::create(
    kind=@ev.Evidence,
    result=@ev.Passed,
    evidence_level=@ev.L1,
    tree~,
    dirty_count=0,
    row="Q13-01",
    method_name="sf90-03-ev",
    backend="moon",
    checker_digest=chk,
    toolchain_digest=tc,
    limits=q13_wb_limits(),
    reads=[],
    attachments=[],
    per_goal_axioms=[],
    named_assumptions=[],
    issuer=worker,
    provenance=q13_wb_prov(),
  ).unwrap()
  let ev_raw = ev_r.to_canonical_bytes()
  let ev_v = gv
    .ingest_receipt_bytes(
      ev_raw,
      attachment_store=att,
      expected_envelope_sha256=@ev.sha256_bytes_hex(ev_raw),
    )
    .unwrap()
  let appr : @ev.AuditApprovalRecord = {
    approval_id: "appr-sf90-03",
    decision: @ev.Approved,
    subject: "Q13-01",
    tree_oid: tree,
    auditor_id: "auditor-sf90-03",
    round: 1,
    report_sha256: q13_wb_sha("e"),
  }
  let appr_sha = att.store_audit_approval(appr).unwrap().sha256
  let replay_bytes = @utf8.encode("sf90-03-replay-ok")
  let replay_sha = att.store_bytes(
    name="replay_log",
    media_type="text/plain",
    replay_bytes,
  ).sha256
  let rv : PipelineFixtureReplayVerifier = {
    override_tree: None,
    override_toolchain: None,
  }

  // 0. Run-open issuance with nonzero exit code MUST fail closed
  let bad_prov : @ev.ReceiptProvenance = { ..q13_wb_prov(), exit_code: 9 }
  assert_true(
    open_pipeline_run(
      run_id="run-sf90-03-nz",
      issuer=master,
      registry=reg,
      tree~,
      dirty_count=0,
      toolchain_digest=tc,
      checker_digest=chk,
      target="T",
      claim="C",
      budget="B",
      min_requirements_sha256=q13_wb_sha("d"),
      limits=q13_wb_limits(),
      provenance=bad_prov,
    )
    is Err(_),
  )

  // Valid baseline run-open + stage-1 gate
  let (st0, ro_ok) = open_pipeline_run(
    run_id="run-sf90-03",
    issuer=master,
    registry=reg,
    tree~,
    dirty_count=0,
    toolchain_digest=tc,
    checker_digest=chk,
    target="T",
    claim="C",
    budget="B",
    min_requirements_sha256=q13_wb_sha("d"),
    limits=q13_wb_limits(),
    provenance=q13_wb_prov(),
  ).unwrap()
  let ro_ok_raw = ro_ok.to_canonical_bytes()
  let ro_ok_v = gv
    .ingest_receipt_bytes(
      ro_ok_raw,
      attachment_store=att,
      expected_envelope_sha256=@ev.sha256_bytes_hex(ro_ok_raw),
    )
    .unwrap()

  // 1. All 4 inconclusive outcomes on run-open (`timeout`, `unknown`, `unsupported`, `cancelled`)
  //    MUST fail closed in: issuance, advancement, chain verification, and pipeline-check!
  for bad_status in [
    @ev.Timeout,
    @ev.Unknown,
    @ev.Unsupported,
    @ev.Cancelled,
  ] {
    let bad_ro = @ev.ReceiptV2::create(
      kind=@ev.RunOpen,
      result=bad_status,
      evidence_level=@ev.L0,
      tree~,
      dirty_count=0,
      row="Q13-05",
      method_name="run-open",
      backend="master-coordinator",
      checker_digest=chk,
      toolchain_digest=tc,
      limits=q13_wb_limits(),
      reads=[],
      attachments=[],
      per_goal_axioms=[],
      named_assumptions=[],
      issuer=master,
      provenance=q13_wb_prov(),
      run_open_binding=Some({
        target: "T",
        claim: "C",
        budget: "B",
        min_requirements_sha256: q13_wb_sha("d"),
      }),
      extensions=[
        { key: "x-pipeline.run-id", value: @ev.ExtString("run-sf90-03-bad") },
        { key: "x-pipeline.stage", value: @ev.ExtString("run-open") },
      ],
    ).unwrap()
    let bad_ro_raw = bad_ro.to_canonical_bytes()
    let bad_ro_env = @ev.sha256_bytes_hex(bad_ro_raw)
    let bad_ro_v = gv
      .ingest_receipt_bytes(
        bad_ro_raw,
        attachment_store=att,
        expected_envelope_sha256=bad_ro_env,
      )
      .unwrap()
    // 1a. Issuance using inconclusive run-open as parent MUST fail closed
    assert_true(
      issue_pipeline_stage_gate_receipt(
        verifier=rv,
        stage=Stage1,
        issuer=master,
        registry=reg,
        evidence_receipts=[ev_v],
        parent_receipt=bad_ro_v,
        audit_approval_sha256=appr_sha,
        row="Q13-01",
        checker_digest=chk,
        limits=q13_wb_limits(),
        provenance=q13_wb_prov(),
        attachment_store=att,
        run_id="run-sf90-03-bad",
      )
      is Err(_),
    )
    // 1b. Advancement with inconclusive run-open MUST fail closed
    let st_bad_ro : PipelineRunState = {
      ..st0,
      run_id: "run-sf90-03-bad",
      run_open_receipt_sha256: bad_ro.receipt_sha256(),
      run_open_envelope_sha256: bad_ro_env,
      last_gate_digest: bad_ro.receipt_sha256(),
      stage_gate_receipt_bytes: [bad_ro_raw],
    }
    assert_true(
      advance_pipeline_stage(
        st_bad_ro,
        Stage1,
        bad_ro_raw,
        gv,
        att,
        expected_envelope_sha256=bad_ro_env,
      )
      is Err(_),
    )
    // 1c. Synthesize stage-1 gate anchored on bad_ro and test chain + pipeline-check!
    let g1_bad_anchor = @ev.ReceiptV2::create(
      kind=@ev.Gate,
      result=@ev.Passed,
      evidence_level=@ev.L1,
      tree~,
      dirty_count=0,
      row="Q13-01",
      method_name="pipeline-stage-gate",
      backend="master-coordinator",
      checker_digest=chk,
      toolchain_digest=tc,
      limits=q13_wb_limits(),
      reads=[],
      attachments=[],
      per_goal_axioms=[],
      named_assumptions=[],
      issuer=master,
      provenance=q13_wb_prov(),
      parent_digests=[bad_ro.receipt_sha256()],
      gate_binding=Some({
        evidence_digests: [ev_r.receipt_sha256()],
        replay_log_sha256: replay_sha,
        audit_approval_sha256: appr_sha,
        audit_approval: appr,
      }),
      extensions=[
        { key: "x-pipeline.stage", value: @ev.ExtString("stage-1") },
        { key: "x-pipeline.advancing", value: @ev.ExtBool(true) },
        { key: "x-pipeline.run-id", value: @ev.ExtString("run-sf90-03-bad") },
      ],
    ).unwrap()
    let g1_bad_raw = g1_bad_anchor.to_canonical_bytes()
    assert_true(
      verify_pipeline_gate_chain_bytes([bad_ro_raw, g1_bad_raw]) is Err(_),
    )
    assert_true(
      verify_pipeline_check_gate_receipt(
        raw_json=g1_bad_anchor.to_canonical_json(),
        live_tree=Some(tree),
        dirty_count=Some(0),
        require_clean=true,
        expected_stage=Some(Stage1),
        chain_receipt_bytes=[bad_ro_raw, g1_bad_raw],
        independent_stop_state=None,
        gate_verifier=Some(gv),
        attachment_store=Some(att),
        expected_receipt_envelope_sha256=Some(@ev.sha256_bytes_hex(g1_bad_raw)),
        expected_chain_envelopes=Some([
          bad_ro_env,
          @ev.sha256_bytes_hex(g1_bad_raw),
        ]),
      )
      is Err(_),
    )
  }

  // 2. Nonzero exit code (`exit_code: 9`) with `result == Passed` on Stage 1 gate
  //    MUST fail closed in: issuance, advancement, chain verification, and pipeline-check!
  assert_true(
    issue_pipeline_stage_gate_receipt(
      verifier=rv,
      stage=Stage1,
      issuer=master,
      registry=reg,
      evidence_receipts=[ev_v],
      parent_receipt=ro_ok_v,
      audit_approval_sha256=appr_sha,
      row="Q13-01",
      checker_digest=chk,
      limits=q13_wb_limits(),
      provenance=bad_prov,
      attachment_store=att,
      run_id="run-sf90-03",
    )
    is Err(_),
  )
  let g1_nz = @ev.ReceiptV2::create(
    kind=@ev.Gate,
    result=@ev.Passed,
    evidence_level=@ev.L1,
    tree~,
    dirty_count=0,
    row="Q13-01",
    method_name="pipeline-stage-gate",
    backend="master-coordinator",
    checker_digest=chk,
    toolchain_digest=tc,
    limits=q13_wb_limits(),
    reads=[],
    attachments=[],
    per_goal_axioms=[],
    named_assumptions=[],
    issuer=master,
    provenance=bad_prov,
    parent_digests=[ro_ok.receipt_sha256()],
    gate_binding=Some({
      evidence_digests: [ev_r.receipt_sha256()],
      replay_log_sha256: replay_sha,
      audit_approval_sha256: appr_sha,
      audit_approval: appr,
    }),
    extensions=[
      { key: "x-pipeline.stage", value: @ev.ExtString("stage-1") },
      { key: "x-pipeline.advancing", value: @ev.ExtBool(true) },
      { key: "x-pipeline.run-id", value: @ev.ExtString("run-sf90-03") },
    ],
  ).unwrap()
  let g1_nz_raw = g1_nz.to_canonical_bytes()
  let g1_nz_env = @ev.sha256_bytes_hex(g1_nz_raw)
  let st1 = advance_pipeline_stage(
    st0,
    Stage1,
    ro_ok_raw,
    gv,
    att,
    expected_envelope_sha256=@ev.sha256_bytes_hex(ro_ok_raw),
  ).unwrap()
  assert_true(
    advance_pipeline_stage(
      st1,
      Stage2,
      g1_nz_raw,
      gv,
      att,
      expected_envelope_sha256=g1_nz_env,
    )
    is Err(_),
  )
  assert_true(verify_pipeline_gate_chain_bytes([ro_ok_raw, g1_nz_raw]) is Err(_))
  assert_true(
    verify_pipeline_check_gate_receipt(
      raw_json=g1_nz.to_canonical_json(),
      live_tree=Some(tree),
      dirty_count=Some(0),
      require_clean=true,
      expected_stage=Some(Stage1),
      chain_receipt_bytes=[ro_ok_raw, g1_nz_raw],
      independent_stop_state=None,
      gate_verifier=Some(gv),
      attachment_store=Some(att),
      expected_receipt_envelope_sha256=Some(g1_nz_env),
      expected_chain_envelopes=Some([@ev.sha256_bytes_hex(ro_ok_raw), g1_nz_env]),
    )
    is Err(_),
  )

  // 3. Positive control: valid passed/exit-0 run-open + passed/exit-0 stage-1 gate SUCCEEDS!
  let g1_ok = issue_pipeline_stage_gate_receipt(
    verifier=rv,
    stage=Stage1,
    issuer=master,
    registry=reg,
    evidence_receipts=[ev_v],
    parent_receipt=ro_ok_v,
    audit_approval_sha256=appr_sha,
    row="Q13-01",
    checker_digest=chk,
    limits=q13_wb_limits(),
    provenance=q13_wb_prov(),
    attachment_store=att,
    run_id="run-sf90-03",
  ).unwrap()
  let g1_ok_raw = g1_ok.to_canonical_bytes()
  assert_true(
    advance_pipeline_stage(
      st1,
      Stage2,
      g1_ok_raw,
      gv,
      att,
      expected_envelope_sha256=@ev.sha256_bytes_hex(g1_ok_raw),
    )
    is Ok(_),
  )
  assert_true(verify_pipeline_gate_chain_bytes([ro_ok_raw, g1_ok_raw]) is Ok(_))
}

///|
test "SF90-04: verify_pipeline_check_gate_receipt requires trusted issuer registry, external envelope pins, and verified replay/approval/attachment/read stores" {
  let tree = q13_wb_tree()
  let tc = "tc:sha256:" + q13_wb_sha("a")
  let chk = q13_wb_sha("b")
  let master : @ev.ReceiptIssuer = {
    id: "master-coord-sf90-04",
    role: @ev.MasterCoordinator,
  }
  let unregistered_master : @ev.ReceiptIssuer = {
    id: "unregistered-worker",
    role: @ev.MasterCoordinator,
  }
  let reg = @ev.IssuerRegistry::new()
  reg.register_master_coordinator(master.id)
  let gv = @ev.GateVerifier::new(
    issuers=reg,
    trust_catalog=@ev.TrustCatalog::new(
      catalog_name="sf90-04",
      catalog_sha256=q13_wb_sha("c"),
    ),
  )
  let att_full = @ev.AttachmentStore::new()
  let appr : @ev.AuditApprovalRecord = {
    approval_id: "appr-sf90-04",
    decision: @ev.Approved,
    subject: "Q13-01",
    tree_oid: tree,
    auditor_id: "auditor-sf90-04",
    round: 1,
    report_sha256: q13_wb_sha("d"),
  }
  let appr_ref = att_full.store_audit_approval(appr).unwrap()
  let replay_bytes = @utf8.encode("replay-log-sf90-04-bytes")
  let replay_ref = att_full.store_bytes(
    name="replay_log",
    media_type="text/plain",
    replay_bytes,
  )
  let extra_att_bytes = @utf8.encode("proof-artifact-sf90-04")
  let extra_att_ref = att_full.store_bytes(
    name="proof.log",
    media_type="text/plain",
    extra_att_bytes,
  )
  let read_bytes = @utf8.encode("tracked-read-sf90-04-content\n")
  let read_entry : @ev.ReadEntry = {
    path: "src/spec.mbt",
    sha256: @ev.sha256_bytes_hex(read_bytes),
  }
  let rs_good = @ev.ReadStore::new()
  rs_good.put_unverified_raw("src/spec.mbt", read_bytes)
  let rs_tampered = @ev.ReadStore::new()
  rs_tampered.put_unverified_raw(
    "src/spec.mbt",
    @utf8.encode("tampered-read-content\n"),
  )

  let (_, ro) = open_pipeline_run(
    run_id="run-sf90-04",
    issuer=master,
    registry=reg,
    tree~,
    dirty_count=0,
    toolchain_digest=tc,
    checker_digest=chk,
    target="T",
    claim="C",
    budget="B",
    min_requirements_sha256=q13_wb_sha("e"),
    limits=q13_wb_limits(),
    provenance=q13_wb_prov(),
  ).unwrap()
  let ro_raw = ro.to_canonical_bytes()
  let ro_env = @ev.sha256_bytes_hex(ro_raw)

  let g1 = @ev.ReceiptV2::create(
    kind=@ev.Gate,
    result=@ev.Passed,
    evidence_level=@ev.L2,
    tree~,
    dirty_count=0,
    row="Q13-01",
    method_name="pipeline-stage-gate",
    backend="master-coordinator",
    checker_digest=chk,
    toolchain_digest=tc,
    limits=q13_wb_limits(),
    reads=[read_entry],
    attachments=[extra_att_ref],
    per_goal_axioms=[],
    named_assumptions=[],
    issuer=master,
    provenance=q13_wb_prov(),
    parent_digests=[ro.receipt_sha256()],
    gate_binding=Some({
      evidence_digests: [q13_wb_sha("f")],
      replay_log_sha256: replay_ref.sha256,
      audit_approval_sha256: appr_ref.sha256,
      audit_approval: appr,
    }),
    extensions=[
      { key: "x-pipeline.stage", value: @ev.ExtString("stage-1") },
      { key: "x-pipeline.advancing", value: @ev.ExtBool(true) },
      { key: "x-pipeline.run-id", value: @ev.ExtString("run-sf90-04") },
    ],
  ).unwrap()
  let g1_raw = g1.to_canonical_bytes()
  let g1_env = @ev.sha256_bytes_hex(g1_raw)

  // 1. Positive control: all trusted inputs + verified stores -> PASSES!
  assert_true(
    verify_pipeline_check_gate_receipt(
      raw_json=g1.to_canonical_json(),
      live_tree=Some(tree),
      dirty_count=Some(0),
      require_clean=true,
      expected_stage=Some(Stage1),
      chain_receipt_bytes=[ro_raw, g1_raw],
      independent_stop_state=None,
      gate_verifier=Some(gv),
      attachment_store=Some(att_full),
      read_store=Some(rs_good),
      expected_receipt_envelope_sha256=Some(g1_env),
      expected_chain_envelopes=Some([ro_env, g1_env]),
    )
    is Ok(_),
  )

  // 2. Omitting gate_verifier, attachment_store, or external envelope pins -> FAILS CLOSED!
  assert_true(
    verify_pipeline_check_gate_receipt(
      raw_json=g1.to_canonical_json(),
      live_tree=Some(tree),
      dirty_count=Some(0),
      require_clean=true,
      expected_stage=Some(Stage1),
      chain_receipt_bytes=[ro_raw, g1_raw],
      independent_stop_state=None,
    )
    is Err(_),
  )

  // 3. Astra probe A: unregistered issuer ID preserving master-coordinator role -> REJECTED!
  let g1_unreg = @ev.ReceiptV2::create(
    kind=@ev.Gate,
    result=@ev.Passed,
    evidence_level=@ev.L2,
    tree~,
    dirty_count=0,
    row="Q13-01",
    method_name="pipeline-stage-gate",
    backend="master-coordinator",
    checker_digest=chk,
    toolchain_digest=tc,
    limits=q13_wb_limits(),
    reads=[read_entry],
    attachments=[extra_att_ref],
    per_goal_axioms=[],
    named_assumptions=[],
    issuer=unregistered_master,
    provenance=q13_wb_prov(),
    parent_digests=[ro.receipt_sha256()],
    gate_binding=Some({
      evidence_digests: [q13_wb_sha("f")],
      replay_log_sha256: replay_ref.sha256,
      audit_approval_sha256: appr_ref.sha256,
      audit_approval: appr,
    }),
    extensions=[
      { key: "x-pipeline.stage", value: @ev.ExtString("stage-1") },
      { key: "x-pipeline.advancing", value: @ev.ExtBool(true) },
      { key: "x-pipeline.run-id", value: @ev.ExtString("run-sf90-04") },
    ],
  ).unwrap()
  let g1_unreg_raw = g1_unreg.to_canonical_bytes()
  let g1_unreg_env = @ev.sha256_bytes_hex(g1_unreg_raw)
  match
    verify_pipeline_check_gate_receipt(
      raw_json=g1_unreg.to_canonical_json(),
      live_tree=Some(tree),
      dirty_count=Some(0),
      require_clean=true,
      expected_stage=Some(Stage1),
      chain_receipt_bytes=[ro_raw, g1_unreg_raw],
      independent_stop_state=None,
      gate_verifier=Some(gv),
      attachment_store=Some(att_full),
      read_store=Some(rs_good),
      expected_receipt_envelope_sha256=Some(g1_unreg_env),
      expected_chain_envelopes=Some([ro_env, g1_unreg_env]),
    ) {
    Err(e) => assert_true(e.contains("UnauthorizedIssuer"))
    Ok(_) => fail("unregistered issuer must fail closed")
  }

  // 4. Missing replay log bytes -> REJECTED!
  let att_no_replay = @ev.AttachmentStore::new()
  ignore(att_no_replay.store_audit_approval(appr).unwrap())
  ignore(
    att_no_replay.store_bytes(
      name="proof.log",
      media_type="text/plain",
      extra_att_bytes,
    ),
  )
  assert_true(
    verify_pipeline_check_gate_receipt(
      raw_json=g1.to_canonical_json(),
      live_tree=Some(tree),
      dirty_count=Some(0),
      require_clean=true,
      expected_stage=Some(Stage1),
      chain_receipt_bytes=[ro_raw, g1_raw],
      independent_stop_state=None,
      gate_verifier=Some(gv),
      attachment_store=Some(att_no_replay),
      read_store=Some(rs_good),
      expected_receipt_envelope_sha256=Some(g1_env),
      expected_chain_envelopes=Some([ro_env, g1_env]),
    )
    is Err(_),
  )

  // 5. Altered replay log bytes -> REJECTED!
  let att_bad_replay = @ev.AttachmentStore::new()
  ignore(att_bad_replay.store_audit_approval(appr).unwrap())
  ignore(
    att_bad_replay.store_bytes(
      name="proof.log",
      media_type="text/plain",
      extra_att_bytes,
    ),
  )
  att_bad_replay.put_unverified_raw(replay_ref.sha256, @utf8.encode("tampered"))
  assert_true(
    verify_pipeline_check_gate_receipt(
      raw_json=g1.to_canonical_json(),
      live_tree=Some(tree),
      dirty_count=Some(0),
      require_clean=true,
      expected_stage=Some(Stage1),
      chain_receipt_bytes=[ro_raw, g1_raw],
      independent_stop_state=None,
      gate_verifier=Some(gv),
      attachment_store=Some(att_bad_replay),
      read_store=Some(rs_good),
      expected_receipt_envelope_sha256=Some(g1_env),
      expected_chain_envelopes=Some([ro_env, g1_env]),
    )
    is Err(_),
  )

  // 6. Missing approval bytes -> REJECTED!
  let att_no_appr = @ev.AttachmentStore::new()
  ignore(
    att_no_appr.store_bytes(
      name="replay_log",
      media_type="text/plain",
      replay_bytes,
    ),
  )
  ignore(
    att_no_appr.store_bytes(
      name="proof.log",
      media_type="text/plain",
      extra_att_bytes,
    ),
  )
  assert_true(
    verify_pipeline_check_gate_receipt(
      raw_json=g1.to_canonical_json(),
      live_tree=Some(tree),
      dirty_count=Some(0),
      require_clean=true,
      expected_stage=Some(Stage1),
      chain_receipt_bytes=[ro_raw, g1_raw],
      independent_stop_state=None,
      gate_verifier=Some(gv),
      attachment_store=Some(att_no_appr),
      read_store=Some(rs_good),
      expected_receipt_envelope_sha256=Some(g1_env),
      expected_chain_envelopes=Some([ro_env, g1_env]),
    )
    is Err(_),
  )

  // 7. Missing declared attachment bytes -> REJECTED!
  let att_no_extra = @ev.AttachmentStore::new()
  ignore(att_no_extra.store_audit_approval(appr).unwrap())
  ignore(
    att_no_extra.store_bytes(
      name="replay_log",
      media_type="text/plain",
      replay_bytes,
    ),
  )
  assert_true(
    verify_pipeline_check_gate_receipt(
      raw_json=g1.to_canonical_json(),
      live_tree=Some(tree),
      dirty_count=Some(0),
      require_clean=true,
      expected_stage=Some(Stage1),
      chain_receipt_bytes=[ro_raw, g1_raw],
      independent_stop_state=None,
      gate_verifier=Some(gv),
      attachment_store=Some(att_no_extra),
      read_store=Some(rs_good),
      expected_receipt_envelope_sha256=Some(g1_env),
      expected_chain_envelopes=Some([ro_env, g1_env]),
    )
    is Err(_),
  )

  // 8. Missing read store / altered read bytes -> REJECTED!
  assert_true(
    verify_pipeline_check_gate_receipt(
      raw_json=g1.to_canonical_json(),
      live_tree=Some(tree),
      dirty_count=Some(0),
      require_clean=true,
      expected_stage=Some(Stage1),
      chain_receipt_bytes=[ro_raw, g1_raw],
      independent_stop_state=None,
      gate_verifier=Some(gv),
      attachment_store=Some(att_full),
      read_store=None,
      expected_receipt_envelope_sha256=Some(g1_env),
      expected_chain_envelopes=Some([ro_env, g1_env]),
    )
    is Err(_),
  )
  assert_true(
    verify_pipeline_check_gate_receipt(
      raw_json=g1.to_canonical_json(),
      live_tree=Some(tree),
      dirty_count=Some(0),
      require_clean=true,
      expected_stage=Some(Stage1),
      chain_receipt_bytes=[ro_raw, g1_raw],
      independent_stop_state=None,
      gate_verifier=Some(gv),
      attachment_store=Some(att_full),
      read_store=Some(rs_tampered),
      expected_receipt_envelope_sha256=Some(g1_env),
      expected_chain_envelopes=Some([ro_env, g1_env]),
    )
    is Err(_),
  )

  // 9. Mismatched external envelope pin -> REJECTED!
  assert_true(
    verify_pipeline_check_gate_receipt(
      raw_json=g1.to_canonical_json(),
      live_tree=Some(tree),
      dirty_count=Some(0),
      require_clean=true,
      expected_stage=Some(Stage1),
      chain_receipt_bytes=[ro_raw, g1_raw],
      independent_stop_state=None,
      gate_verifier=Some(gv),
      attachment_store=Some(att_full),
      read_store=Some(rs_good),
      expected_receipt_envelope_sha256=Some(q13_wb_sha("9")),
      expected_chain_envelopes=Some([ro_env, q13_wb_sha("9")]),
    )
    is Err(_),
  )
}
