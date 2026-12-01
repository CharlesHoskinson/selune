///|
fn green_gate(gate : String, tree : String) -> @agentic_policy.GateReceipt {
  { gate, tree, evidence: Passed, receipt_digest: "sha256:" + gate + ":" + tree }
}

///|
fn proved_gate(gate : String, tree : String) -> @agentic_policy.GateReceipt {
  { gate, tree, evidence: Proved, receipt_digest: "sha256:" + gate + ":" + tree }
}

///|
fn gate_with(
  gate : String,
  tree : String,
  evidence : @agentic_policy.AuditEvidence,
) -> @agentic_policy.GateReceipt {
  { gate, tree, evidence, receipt_digest: "sha256:" + gate + ":" + tree }
}

///|
fn mk_finding(
  id : String,
  root_digest : String,
  round_opened : Int,
  severity : @agentic_policy.Severity,
  finding_class : @agentic_policy.FindingClass,
  in_fix_hunk? : Bool = false,
  references_r1_id? : String = "",
  reproducer? : @agentic_policy.GateReceipt? = None,
  status? : @agentic_policy.FindingStatus = Open,
) -> @agentic_policy.AuditFinding {
  {
    id,
    root_digest,
    round_opened,
    severity,
    finding_class,
    path: "libs/policy/audit_termination.mbt",
    in_fix_hunk,
    references_r1_id,
    reproducer,
    status,
  }
}

///|
test "classify_tier: T0..T3 risk x complexity classification and fail-closed unknown inputs" {
  let doc_file = @agentic_policy.classify_protected_path("docs/README.md")
  let impl_file = @agentic_policy.classify_protected_path("libs/foo/core.mbt")
  let test_file = @agentic_policy.classify_protected_path("libs/foo/core_test.mbt")
  let qnt_file = @agentic_policy.classify_protected_path("models/app.qnt")
  let pkg_file = @agentic_policy.classify_protected_path("libs/foo/moon.pkg")
  let mbtp_file = @agentic_policy.classify_protected_path("proofs/inv.mbtp")
  let held_out = @agentic_policy.classify_protected_path("held_out_tests/secret_test.mbt")
  let mars_file = @agentic_policy.classify_protected_path("openspec/obligations.mars")

  // T0: strictly prose/docs <= 3 files, <= 80 lines, <= 1 component, 0 protected files
  assert_eq(
    @agentic_policy.classify_tier([doc_file], 80, 3, 1, false, false, false),
    T0,
  )
  // T0 complexity bounds exceeded -> latches to T1
  assert_eq(
    @agentic_policy.classify_tier([doc_file], 81, 1, 1, false, false, false),
    T1,
  )
  assert_eq(
    @agentic_policy.classify_tier([doc_file], 10, 4, 1, false, false, false),
    T1,
  )
  assert_eq(
    @agentic_policy.classify_tier([doc_file], 10, 1, 2, false, false, false),
    T1,
  )

  // T1: normal implementation within 12 files / 400 lines / 2 components
  assert_eq(
    @agentic_policy.classify_tier([impl_file], 250, 5, 2, false, false, false),
    T1,
  )
  // T2: complexity overflow > 400 lines or public interface floor or protected paths
  assert_eq(
    @agentic_policy.classify_tier([impl_file], 401, 5, 2, false, false, false),
    T2,
  )
  assert_eq(
    @agentic_policy.classify_tier(
      [impl_file],
      20,
      1,
      1,
      false,
      false,
      false,
      public_interface_changed=true,
    ),
    T2,
  )
  assert_eq(
    @agentic_policy.classify_tier([test_file], 15, 1, 1, false, false, false),
    T2,
  )
  assert_eq(
    @agentic_policy.classify_tier([qnt_file], 15, 1, 1, false, false, false),
    T2,
  )
  assert_eq(
    @agentic_policy.classify_tier([pkg_file], 5, 1, 1, false, false, false),
    T2,
  )

  // T3: HeldOutTest, ProofPredicateMbtp, .mars, sensitive_scope, obligation_changed, > T2 complexity
  assert_eq(
    @agentic_policy.classify_tier([held_out], 1, 1, 1, false, false, false),
    T3,
  )
  assert_eq(
    @agentic_policy.classify_tier([mbtp_file], 1, 1, 1, false, false, false),
    T3,
  )
  assert_eq(
    @agentic_policy.classify_tier([mars_file], 1, 1, 1, false, false, false),
    T3,
  )
  assert_eq(
    @agentic_policy.classify_tier([impl_file], 5, 1, 1, true, false, false),
    T3,
  )
  assert_eq(
    @agentic_policy.classify_tier([impl_file], 5, 1, 1, false, true, false),
    T3,
  )
  assert_eq(
    @agentic_policy.classify_tier([impl_file], 1201, 1, 1, false, false, false),
    T3,
  )
  assert_eq(
    @agentic_policy.classify_tier([impl_file], 10, 31, 1, false, false, false),
    T3,
  )
  assert_eq(
    @agentic_policy.classify_tier([impl_file], 10, 1, 6, false, false, false),
    T3,
  )

  // Fail-closed unknown / negative / missing metadata inputs -> T3
  assert_eq(
    @agentic_policy.classify_tier([doc_file], 1, 1, 1, false, false, true),
    T3,
  )
  assert_eq(
    @agentic_policy.classify_tier([doc_file], -1, 1, 1, false, false, false),
    T3,
  )
  assert_eq(
    @agentic_policy.classify_tier([doc_file], 1, -1, 1, false, false, false),
    T3,
  )
  assert_eq(
    @agentic_policy.classify_tier([doc_file], 1, 1, -1, false, false, false),
    T3,
  )
  assert_eq(
    @agentic_policy.classify_tier([], 10, 2, 1, false, false, false),
    T3,
  )

  // Default caps 1/2/3/3 and configurable T3=4 dissent preset
  assert_eq(@agentic_policy.round_cap(T0), 1)
  assert_eq(@agentic_policy.round_cap(T1), 2)
  assert_eq(@agentic_policy.round_cap(T2), 3)
  assert_eq(@agentic_policy.round_cap(T3), 3)
  let dissent = @agentic_policy.dissent_t3_four_policy_caps()
  assert_eq(@agentic_policy.round_cap_with(T3, dissent), 4)
  let sanitized = @agentic_policy.sanitize_policy_caps({ t0: 0, t1: 3, t2: 2, t3: 1 })
  assert_eq(sanitized, { t0: 1, t1: 3, t2: 3, t3: 3 })
}

///|
test "evidence vocabulary (10 values) and non-waivable hard blocks" {
  // Strictly green: Proved | Passed only
  assert_true(@agentic_policy.is_green(Proved))
  assert_true(@agentic_policy.is_green(Passed))
  assert_false(@agentic_policy.is_green(Failed))
  assert_false(@agentic_policy.is_green(Disproved))
  assert_false(@agentic_policy.is_green(Counterexample))
  assert_false(@agentic_policy.is_green(Timeout))
  assert_false(@agentic_policy.is_green(Unknown))
  assert_false(@agentic_policy.is_green(Unsupported))
  assert_false(@agentic_policy.is_green(Cancelled))
  assert_false(@agentic_policy.is_green(ToolError))

  // Hard failures: Failed | Disproved | Counterexample only
  assert_true(@agentic_policy.is_hard_fail(Failed))
  assert_true(@agentic_policy.is_hard_fail(Disproved))
  assert_true(@agentic_policy.is_hard_fail(Counterexample))
  assert_false(@agentic_policy.is_hard_fail(Proved))
  assert_false(@agentic_policy.is_hard_fail(Passed))
  assert_false(@agentic_policy.is_hard_fail(Timeout))
  assert_false(@agentic_policy.is_hard_fail(Unknown))
  assert_false(@agentic_policy.is_hard_fail(Unsupported))
  assert_false(@agentic_policy.is_hard_fail(Cancelled))
  assert_false(@agentic_policy.is_hard_fail(ToolError))

  let base_rec : @agentic_policy.AuditRoundRecord = {
    round: 1,
    auditor_families: ["family-b"],
    tree: "tree-1",
    diff_digest: "diff-1",
    findings: [],
    gates: [green_gate("moon-test", "tree-1"), proved_gate("moon-prove", "tree-1")],
    violations: [],
  }
  assert_eq(@agentic_policy.hard_block(base_rec), None)

  // 1. Hard fail gate
  let r_fail = { ..base_rec, gates: [gate_with("moon-prove", "tree-1", Disproved)] }
  assert_true(@agentic_policy.hard_block(r_fail) is Some(_))

  // 2. Non-green gate (Timeout / Unknown / Unsupported / Cancelled / ToolError)
  let non_green : Array[@agentic_policy.AuditEvidence] = [
    Timeout,
    Unknown,
    Unsupported,
    Cancelled,
    ToolError,
  ]
  for ev in non_green {
    let r_ng = { ..base_rec, gates: [gate_with("quint", "tree-1", ev)] }
    assert_true(@agentic_policy.hard_block(r_ng) is Some(_))
  }

  // 2b. Stale tree gate receipt
  let r_stale = { ..base_rec, gates: [green_gate("moon-test", "old-tree")] }
  assert_true(@agentic_policy.hard_block(r_stale) is Some(_))

  // 3. PolicyViolation on diff
  let r_viol = {
    ..base_rec,
    violations: [{ kind: ProofDisabled, detail: "proof_enabled set false" }],
  }
  assert_true(@agentic_policy.hard_block(r_viol) is Some(_))

  // 4. Critical finding with verified machine reproducer receipt
  let crit_with_poc = mk_finding(
    "F-CRIT-1",
    "root-crit-1",
    1,
    Critical,
    Discovery,
    reproducer=Some(green_gate("exploit-poc", "tree-1")),
  )
  let r_crit = { ..base_rec, findings: [crit_with_poc] }
  assert_true(@agentic_policy.hard_block(r_crit) is Some(_))

  // Critical finding with Timeout reproducer is NOT a verified reproducer
  let crit_timeout = mk_finding(
    "F-CRIT-2",
    "root-crit-2",
    1,
    Critical,
    Discovery,
    reproducer=Some(gate_with("exploit-poc", "tree-1", Timeout)),
  )
  let r_crit_to = { ..base_rec, findings: [crit_timeout] }
  assert_eq(@agentic_policy.hard_block(r_crit_to), None)
}

///|
test "round >= 2 three-class admissibility and root replication invariance" {
  let root1 = @agentic_policy.compute_finding_root_digest(
    "libs/policy/audit_termination.mbt",
    "step_arbitrate",
    "hard-block-bypass",
    "dismiss-overrides-failed-gate",
  )
  let root2 = @agentic_policy.compute_finding_root_digest(
    "libs/policy/audit_termination.mbt",
    "step_round",
    "regression",
    "cap-off-by-one",
  )
  let root3 = @agentic_policy.compute_finding_root_digest(
    "libs/policy/audit_termination.mbt",
    "classify_tier",
    "late-bug",
    "negative-lines-t0",
  )

  // Round 1 admits Discovery only
  let f_r1 = mk_finding("F-1", root1, 1, Critical, Discovery)
  assert_true(@agentic_policy.admissible(f_r1, 1, []))
  assert_false(
    @agentic_policy.admissible(
      mk_finding("F-bad", root2, 1, High, FixRegression, in_fix_hunk=true),
      1,
      [],
    ),
  )

  // Replicated root_digest is ALWAYS rejected
  assert_false(@agentic_policy.admissible(f_r1, 1, [root1]))
  assert_false(
    @agentic_policy.admissible(
      mk_finding(
        "F-rep",
        root1,
        2,
        Critical,
        FixRegression,
        in_fix_hunk=true,
      ),
      2,
      [root1],
    ),
  )

  // Round >= 2: Class 1 (FixVerification referencing open R1 ID)
  let f_ver_ok = mk_finding(
    "F-2",
    root2,
    2,
    High,
    FixVerification,
    references_r1_id="F-1",
  )
  assert_true(
    @agentic_policy.admissible(f_ver_ok, 2, [root1], open_r1_ids=Some(["F-1"])),
  )
  // Reject if referenced R1 ID is not open (e.g. closed or fabricated)
  assert_false(
    @agentic_policy.admissible(f_ver_ok, 2, [root1], open_r1_ids=Some([])),
  )

  // Round >= 2: Class 2 (FixRegression Critical/High with in_fix_hunk == true)
  let f_reg_ok = mk_finding("F-3", root2, 2, High, FixRegression, in_fix_hunk=true)
  let f_reg_out = mk_finding("F-3b", root2, 2, High, FixRegression, in_fix_hunk=false)
  assert_true(@agentic_policy.admissible(f_reg_ok, 2, [root1]))
  assert_false(@agentic_policy.admissible(f_reg_out, 2, [root1]))

  // Round >= 2: Class 3 (LateWithReproducer Critical/High with verified machine receipt)
  let f_late_ok = mk_finding(
    "F-4",
    root3,
    2,
    Critical,
    LateWithReproducer,
    reproducer=Some(gate_with("quint", "tree-2", Counterexample)),
  )
  let f_late_prose = mk_finding("F-4b", root3, 2, Critical, LateWithReproducer)
  let f_late_discovery = mk_finding("F-4c", root3, 2, Critical, Discovery)
  assert_true(@agentic_policy.admissible(f_late_ok, 2, [root1]))
  assert_false(@agentic_policy.admissible(f_late_prose, 2, [root1]))
  assert_false(@agentic_policy.admissible(f_late_discovery, 2, [root1]))

  // Medium/Low NEVER admissible at Round >= 2
  let f_med = mk_finding("F-5", root3, 2, Medium, FixRegression, in_fix_hunk=true)
  let f_low = mk_finding(
    "F-6",
    root3,
    2,
    Low,
    LateWithReproducer,
    reproducer=Some(green_gate("poc", "tree-2")),
  )
  assert_false(@agentic_policy.admissible(f_med, 2, [root1]))
  assert_false(@agentic_policy.admissible(f_low, 2, [root1]))
}

///|
test "negative control: replicated root_digest cannot reopen a Closed finding" {
  let root1 = @agentic_policy.compute_finding_root_digest(
    "libs/foo/a.mbt",
    "parse",
    "bounds",
    "off-by-one",
  )
  let s0 = @agentic_policy.open_audit_episode(T2, "scope-1")
  let m0 = @agentic_policy.measure(s0)

  // R1 opens F-1 (High) and records Medium M-1 to deferred ledger
  let r1 : @agentic_policy.AuditRoundRecord = {
    round: 1,
    auditor_families: ["family-b"],
    tree: "tree-1",
    diff_digest: "diff-1",
    findings: [
      mk_finding("F-1", root1, 1, High, Discovery),
      mk_finding("M-1", "root-med-1", 1, Medium, Discovery),
    ],
    gates: [green_gate("moon-test", "tree-1")],
    violations: [],
  }
  let (s1, d1) = @agentic_policy.step_round(s0, r1)
  assert_eq(d1, Continue(2))
  assert_eq(s1.open_ids, ["F-1"])
  assert_eq(s1.deferred_ids, ["M-1"])
  assert_true(@agentic_policy.measure(s1) < m0)

  // R2 closes F-1, AND an auditor attempts to replay the same root1 as a new FixRegression
  let r2 : @agentic_policy.AuditRoundRecord = {
    round: 2,
    auditor_families: ["family-b"],
    tree: "tree-2",
    diff_digest: "diff-2",
    findings: [
      mk_finding("F-1", root1, 1, High, Discovery, status=Closed),
      mk_finding("F-1-clone", root1, 2, Critical, FixRegression, in_fix_hunk=true),
    ],
    gates: [green_gate("moon-test", "tree-2")],
    violations: [],
  }
  let (s2, d2) = @agentic_policy.step_round(s1, r2)
  assert_eq(d2, Accepted(["M-1"]))
  assert_true(s2.terminal)
  assert_eq(s2.open_ids, [])
  assert_eq(@agentic_policy.measure(s2), 0)
}

///|
test "negative control: round past cap rejected & out-of-order round rejected" {
  // T0 cap = 1
  let s0 = @agentic_policy.open_audit_episode(T0, "scope-t0")
  let r1 : @agentic_policy.AuditRoundRecord = {
    round: 1,
    auditor_families: ["family-b"],
    tree: "tree-1",
    diff_digest: "diff-1",
    findings: [mk_finding("F-1", "root-1", 1, High, Discovery)],
    gates: [green_gate("doc-lint", "tree-1")],
    violations: [],
  }
  let (s1, d1) = @agentic_policy.step_round(s0, r1)
  assert_eq(d1, ArbitrationRequired)
  assert_eq(s1.rounds_left, 0)
  assert_false(s1.terminal)

  // Attempting Round 2 past cap is strictly rejected and terminates as EscalatedToOwner
  let r2 : @agentic_policy.AuditRoundRecord = {
    round: 2,
    auditor_families: ["family-b"],
    tree: "tree-2",
    diff_digest: "diff-2",
    findings: [],
    gates: [green_gate("doc-lint", "tree-2")],
    violations: [],
  }
  let (s2, d2) = @agentic_policy.step_round(s1, r2)
  assert_eq(d2, EscalatedToOwner("round_after_cap"))
  assert_true(s2.terminal)
  assert_eq(s2.rounds_used, 1)
  assert_eq(@agentic_policy.measure(s2), 0)

  // Out-of-order round number rejected
  let t2_start = @agentic_policy.open_audit_episode(T2, "scope-ooo")
  let bad_r = { ..r2, round: 3 }
  let (s_bad, d_bad) = @agentic_policy.step_round(t2_start, bad_r)
  assert_eq(d_bad, EscalatedToOwner("unexpected_round_number"))
  assert_true(s_bad.terminal)
}

///|
test "negative control: same-family arbiter rejected (including case/whitespace & cumulative auditors)" {
  let base_packet : @agentic_policy.ArbitrationPacket = {
    tier: T1,
    tree: "tree-2",
    diff_digest: "diff-2",
    disputed: [mk_finding("F-1", "root-1", 1, High, Discovery, status=Disputed)],
    gates: [green_gate("moon-test", "tree-2")],
    violations: [],
    author_brief_digest: "sha256:author",
    auditor_brief_digest: "sha256:auditor",
    author_families: ["family-a"],
    auditor_families: ["family-b"],
    arbiter_family: "family-c",
  }
  assert_true(@agentic_policy.arbiter_independent(base_packet))

  // Empty arbiter, same as author, same as auditor (with case/whitespace variation), empty provenance
  assert_false(
    @agentic_policy.arbiter_independent({ ..base_packet, arbiter_family: "" }),
  )
  assert_false(
    @agentic_policy.arbiter_independent({
      ..base_packet,
      arbiter_family: "  FAMILY-A ",
    }),
  )
  assert_false(
    @agentic_policy.arbiter_independent({
      ..base_packet,
      arbiter_family: "Family-B",
    }),
  )
  assert_false(
    @agentic_policy.arbiter_independent({ ..base_packet, author_families: [] }),
  )
  assert_false(
    @agentic_policy.arbiter_independent({ ..base_packet, auditor_families: [] }),
  )

  // Drive T0 episode to cap with auditor family "family-c" in R1
  let s0 = @agentic_policy.open_audit_episode(T0, "scope-arb")
  let (s1, d1) = @agentic_policy.step_round(
    s0,
    {
      round: 1,
      auditor_families: ["family-c"],
      tree: "tree-1",
      diff_digest: "diff-1",
      findings: [mk_finding("F-1", "root-1", 1, High, Discovery)],
      gates: [green_gate("moon-test", "tree-1")],
      violations: [],
    },
  )
  assert_eq(d1, ArbitrationRequired)

  // Same-family arbiter directly in packet -> rejected
  let same_author_pkt = { ..base_packet, arbiter_family: "family-a" }
  let (s_rej1, d_rej1) = @agentic_policy.step_arbitrate(
    s1,
    same_author_pkt,
    [("F-1", Dismiss)],
  )
  assert_eq(d_rej1, EscalatedToOwner("no_disjoint_arbiter_family"))
  assert_true(s_rej1.terminal)

  // Forged packet omitting R1 auditor "family-c" -> STILL caught via cumulative state.auditor_families!
  let (s_rej2, d_rej2) = @agentic_policy.step_arbitrate(
    s1,
    base_packet,
    [("F-1", Dismiss)],
  )
  assert_eq(d_rej2, EscalatedToOwner("no_disjoint_arbiter_family"))
  assert_true(s_rej2.terminal)
}

///|
test "negative control: arbiter Dismiss is unconditionally overridden by hard blocks" {
  let s0 = @agentic_policy.open_audit_episode(T0, "scope-hb")
  let (s_cap, d_cap) = @agentic_policy.step_round(
    s0,
    {
      round: 1,
      auditor_families: ["family-b"],
      tree: "tree-1",
      diff_digest: "diff-1",
      findings: [mk_finding("F-1", "root-1", 1, Critical, Discovery)],
      gates: [green_gate("moon-test", "tree-1")],
      violations: [],
    },
  )
  assert_eq(d_cap, ArbitrationRequired)

  let clean_pkt : @agentic_policy.ArbitrationPacket = {
    tier: T0,
    tree: "tree-1",
    diff_digest: "diff-1",
    disputed: [mk_finding("F-1", "root-1", 1, Critical, Discovery, status=Disputed)],
    gates: [green_gate("moon-test", "tree-1")],
    violations: [],
    author_brief_digest: "sha256:a",
    auditor_brief_digest: "sha256:b",
    author_families: ["family-a"],
    auditor_families: ["family-b"],
    arbiter_family: "family-c",
  }

  // Case A: Failed gate overrides Dismiss
  let pkt_fail = {
    ..clean_pkt,
    gates: [gate_with("moon-prove", "tree-1", Counterexample)],
  }
  let (sa, da) = @agentic_policy.step_arbitrate(s_cap, pkt_fail, [("F-1", Dismiss)])
  assert_eq(da, EscalatedToOwner("hard_block:hard_fail_gate:moon-prove"))
  assert_true(sa.terminal)

  // Case B: Timeout (non-green) gate overrides Dismiss
  let pkt_to = { ..clean_pkt, gates: [gate_with("quint", "tree-1", Timeout)] }
  let (sb, db) = @agentic_policy.step_arbitrate(s_cap, pkt_to, [("F-1", Dismiss)])
  assert_eq(db, EscalatedToOwner("hard_block:non_green_gate:quint"))
  assert_true(sb.terminal)

  // Case C: PolicyViolation overrides Dismiss
  let pkt_viol = {
    ..clean_pkt,
    violations: [{ kind: AddedProofAxiomatized, detail: "axiomatized kernel" }],
  }
  let (sc, dc) = @agentic_policy.step_arbitrate(s_cap, pkt_viol, [("F-1", Dismiss)])
  assert_eq(
    dc,
    EscalatedToOwner(
      "hard_block:policy_violation:AddedProofAxiomatized:axiomatized kernel",
    ),
  )
  assert_true(sc.terminal)

  // Case D: Critical finding with verified machine reproducer overrides Dismiss
  let pkt_poc = {
    ..clean_pkt,
    disputed: [
      mk_finding(
        "F-1",
        "root-1",
        1,
        Critical,
        Discovery,
        reproducer=Some(green_gate("poc-test", "tree-1")),
        status=Disputed,
      ),
    ],
  }
  let (sd, dd) = @agentic_policy.step_arbitrate(s_cap, pkt_poc, [("F-1", Dismiss)])
  assert_eq(sd.terminal, true)
  assert_eq(dd, EscalatedToOwner("hard_block:critical_reproducer:F-1"))

  // Missing verdict for disputed finding counts as UpholdEscalate
  let (se, de) = @agentic_policy.step_arbitrate(s_cap, clean_pkt, [])
  assert_eq(de, EscalatedToOwner("upheld_escalate:F-1"))
  assert_true(se.terminal)

  // Clean packet with independent arbiter Dismiss -> Accepted
  let (sf, df) = @agentic_policy.step_arbitrate(s_cap, clean_pkt, [("F-1", Dismiss)])
  assert_eq(df, Accepted([]))
  assert_true(sf.terminal)
  assert_eq(@agentic_policy.measure(sf), 0)
}

///|
test "step_recheck allowed at most once, zero auditor prose, and terminal replay idempotent" {
  let s0 = @agentic_policy.open_audit_episode(
    T0,
    "scope-recheck",
    required_gates=["moon-test", "moon-prove"],
  )
  let (s1, d1) = @agentic_policy.step_round(
    s0,
    {
      round: 1,
      auditor_families: ["family-b"],
      tree: "tree-1",
      diff_digest: "diff-1",
      findings: [mk_finding("F-1", "root-1", 1, High, Discovery)],
      gates: [
        green_gate("moon-test", "tree-1"),
        proved_gate("moon-prove", "tree-1"),
      ],
      violations: [],
    },
  )
  assert_eq(d1, ArbitrationRequired)
  let m_before_arb = @agentic_policy.measure(s1)

  let pkt : @agentic_policy.ArbitrationPacket = {
    tier: T0,
    tree: "tree-1",
    diff_digest: "diff-1",
    disputed: [mk_finding("F-1", "root-1", 1, High, Discovery, status=Disputed)],
    gates: [
      green_gate("moon-test", "tree-1"),
      proved_gate("moon-prove", "tree-1"),
    ],
    violations: [],
    author_brief_digest: "sha256:a",
    auditor_brief_digest: "sha256:b",
    author_families: ["family-a"],
    auditor_families: ["family-b"],
    arbiter_family: "family-c",
  }

  // Blinding packet digest invariance across family metadata changes
  let pkt_other_labels = {
    ..pkt,
    author_families: ["party-a"],
    auditor_families: ["party-b"],
    arbiter_family: "party-c",
  }
  assert_eq(
    @agentic_policy.compute_arbitration_packet_digest(pkt),
    @agentic_policy.compute_arbitration_packet_digest(pkt_other_labels),
  )

  let (s2, d2) = @agentic_policy.step_arbitrate(
    s1,
    pkt,
    [("F-1", UpholdFixRequired)],
  )
  assert_eq(d2, FixThenGateRecheck(["F-1"]))
  assert_false(s2.terminal)
  assert_true(s2.arbitration_used)
  assert_false(s2.recheck_used)
  assert_true(@agentic_policy.measure(s2) < m_before_arb)

  // Attempting a second arbitration while awaiting recheck fails closed
  let (s_dup_arb, d_dup_arb) = @agentic_policy.step_arbitrate(
    s2,
    pkt,
    [("F-1", Dismiss)],
  )
  assert_eq(d_dup_arb, EscalatedToOwner("arbitration_already_used"))
  assert_true(s_dup_arb.terminal)

  // Recheck negative: mixed-tree receipt splicing fails closed
  let (s_splice, d_splice) = @agentic_policy.step_recheck(
    s2,
    [green_gate("moon-test", "tree-2"), proved_gate("moon-prove", "tree-1")],
    [],
  )
  assert_eq(d_splice, EscalatedToOwner("recheck_hard_block:stale_gate_tree:moon-prove"))
  assert_true(s_splice.terminal)

  // Recheck negative: missing required gate fails closed
  let (s_miss, d_miss) = @agentic_policy.step_recheck(
    s2,
    [green_gate("moon-test", "tree-2")],
    [],
  )
  assert_eq(
    d_miss,
    EscalatedToOwner("recheck_hard_block:missing_required_gate:moon-prove"),
  )
  assert_true(s_miss.terminal)

  // Recheck negative: PolicyViolation on fix diff fails closed
  let (s_pv, d_pv) = @agentic_policy.step_recheck(
    s2,
    [green_gate("moon-test", "tree-2"), proved_gate("moon-prove", "tree-2")],
    [{ kind: DeletedTest, detail: "deleted regression test" }],
  )
  assert_eq(
    d_pv,
    EscalatedToOwner(
      "recheck_hard_block:policy_violation:DeletedTest:deleted regression test",
    ),
  )
  assert_true(s_pv.terminal)

  // Recheck positive: all required gates green on tree-2 + 0 violations -> Accepted
  let (s3, d3) = @agentic_policy.step_recheck(
    s2,
    [green_gate("moon-test", "tree-2"), proved_gate("moon-prove", "tree-2")],
    [],
  )
  assert_eq(d3, Accepted([]))
  assert_true(s3.terminal)
  assert_true(s3.recheck_used)
  assert_eq(@agentic_policy.measure(s3), 0)

  // Terminal absorption: replaying ALL 4 transitions on terminal state is strictly idempotent
  let (r_rep, d_rep1) = @agentic_policy.step_round(
    s3,
    {
      round: 2,
      auditor_families: ["family-b"],
      tree: "tree-3",
      diff_digest: "diff-3",
      findings: [],
      gates: [green_gate("moon-test", "tree-3")],
      violations: [],
    },
  )
  assert_eq(r_rep, s3)
  assert_eq(d_rep1, Accepted([]))

  let (a_rep, d_rep2) = @agentic_policy.step_arbitrate(s3, pkt, [("F-1", UpholdEscalate)])
  assert_eq(a_rep, s3)
  assert_eq(d_rep2, Accepted([]))

  let (c_rep, d_rep3) = @agentic_policy.step_recheck(s3, [], [])
  assert_eq(c_rep, s3)
  assert_eq(d_rep3, Accepted([]))

  let (e_rep, d_rep4) = @agentic_policy.step_expire(s3)
  assert_eq(e_rep, s3)
  assert_eq(d_rep4, Accepted([]))

  // Manually forged non-terminal state with recheck_used == true is ALSO rejected
  let forged = { ..s2, recheck_used: true }
  let (s_forged, d_forged) = @agentic_policy.step_recheck(
    forged,
    [green_gate("moon-test", "tree-2"), proved_gate("moon-prove", "tree-2")],
    [],
  )
  assert_eq(d_forged, EscalatedToOwner("recheck_already_used"))
  assert_true(s_forged.terminal)
}

///|
test "tier latching UP only, monotone Lyapunov measure descent, and step_expire" {
  // Start at T1 (default cap=2), latch UP to T3 (cap=3) on R2, attempt downward latch to T0 on R3
  let s0 = @agentic_policy.open_audit_episode(T1, "scope-latch")
  let m0 = @agentic_policy.measure(s0)
  assert_eq(s0.rounds_left, 2)

  let (s1, d1) = @agentic_policy.step_round(
    s0,
    {
      round: 1,
      auditor_families: ["family-b"],
      tree: "tree-1",
      diff_digest: "diff-1",
      findings: [mk_finding("F-1", "root-1", 1, High, Discovery)],
      gates: [green_gate("moon-test", "tree-1")],
      violations: [],
    },
  )
  assert_eq(d1, Continue(1))
  assert_eq(s1.rounds_used, 1)
  let m1 = @agentic_policy.measure(s1)
  assert_true(m1 < m0)

  // R2 fix touches sensitive crypto path -> latches tier UP to T3 (cap=3); rounds_used=2 (never resets!)
  let (s2, d2) = @agentic_policy.step_round(
    s1,
    {
      round: 2,
      auditor_families: ["family-b"],
      tree: "tree-2",
      diff_digest: "diff-2",
      findings: [
        mk_finding(
          "F-2",
          "root-2",
          2,
          High,
          FixVerification,
          references_r1_id="F-1",
        ),
      ],
      gates: [green_gate("moon-test", "tree-2")],
      violations: [],
    },
    new_tier=Some(T3),
  )
  assert_eq(s2.tier, T3)
  assert_eq(s2.rounds_used, 2)
  assert_eq(s2.rounds_left, 1)
  assert_eq(d2, Continue(1))
  let m2 = @agentic_policy.measure(s2)
  // Global Lyapunov measure strictly decreased even across the T1 -> T3 latch!
  assert_true(m2 < m1)

  // R3 tries to pass T0 (downward attempt) -> tier stays T3, reaches cap at round 3
  let (s3, d3) = @agentic_policy.step_round(
    s2,
    {
      round: 3,
      auditor_families: ["family-b"],
      tree: "tree-3",
      diff_digest: "diff-3",
      findings: [],
      gates: [green_gate("moon-test", "tree-3")],
      violations: [],
    },
    new_tier=Some(T0),
  )
  assert_eq(s3.tier, T3)
  assert_eq(s3.rounds_used, 3)
  assert_eq(s3.rounds_left, 0)
  assert_eq(d3, ArbitrationRequired)
  let m3 = @agentic_policy.measure(s3)
  assert_true(m3 < m2)

  // Expire at arbitration -> terminal EscalatedToOwner("expired"), measure == 0
  let (s4, d4) = @agentic_policy.step_expire(s3)
  assert_eq(d4, EscalatedToOwner("expired"))
  assert_true(s4.terminal)
  assert_eq(@agentic_policy.measure(s4), 0)

  // Expire during review with can_arbitrate_at_cap=true seals directly at cap without granting rounds
  let (s_seal, d_seal) = @agentic_policy.step_expire(s1, can_arbitrate_at_cap=true)
  assert_eq(d_seal, ArbitrationRequired)
  assert_eq(s_seal.rounds_left, 0)
  assert_eq(s_seal.rounds_used, 2)
  assert_true(@agentic_policy.measure(s_seal) < m1)
}
