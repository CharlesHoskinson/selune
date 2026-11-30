///|
/// Exhaustive Whitebox Tests for K15 Governance, Pane/Model Control,
/// Git/Disk Guards & Tree/Time-Bound Evidence Safety (`SRC-051`–`SRC-064`)
/// and every mapped Section-7 bug in `ORCHESTRATION-FOR-DREAMSCAPE.md`.

// ============================================================================
// Kernel Mirror Boundary Tests (`obligations.mars`: SRC-060 & SRC-064)
// ============================================================================

///|
test "k15g_kernel_latest_receipt_supersedes_boundaries" {
  let max_i64 = 9223372036854775807L
  // Strictly greater supersedes
  assert_eq(@proofs.latest_receipt_supersedes(0L, 1L), (true, 1L))
  assert_eq(@proofs.latest_receipt_supersedes(5L, 10L), (true, 10L))
  assert_eq(@proofs.latest_receipt_supersedes(max_i64 - 1L, max_i64), (true, max_i64))
  // Replay at equal or lower position cannot regress, including at Int64 max
  assert_eq(@proofs.latest_receipt_supersedes(5L, 5L), (false, 5L))
  assert_eq(@proofs.latest_receipt_supersedes(5L, 2L), (false, 5L))
  assert_eq(@proofs.latest_receipt_supersedes(max_i64, max_i64), (false, max_i64))
  assert_eq(
    @proofs.latest_receipt_supersedes(max_i64, max_i64 - 1L),
    (false, max_i64),
  )
  // Negative inputs fail closed without mutating current
  assert_eq(@proofs.latest_receipt_supersedes(-1L, 5L), (false, -1L))
  assert_eq(@proofs.latest_receipt_supersedes(5L, -1L), (false, 5L))
}

///|
test "k15g_kernel_admit_preview_budget_boundaries" {
  let max_i64 = 9223372036854775807L
  // Admits within both caps
  assert_eq(
    @proofs.admit_preview_budget(0L, 1L, 0L, 1000L, 790L),
    (true, 1L, 790L),
  )
  // Exact remaining spend cap admitted
  assert_eq(
    @proofs.admit_preview_budget(0L, 2L, 400L, 1000L, 600L),
    (true, 1L, 1000L),
  )
  // Zero-spend request still consumes an attempt
  assert_eq(
    @proofs.admit_preview_budget(1L, 2L, 1000L, 1000L, 0L),
    (true, 2L, 1000L),
  )
  // Attempt cap reached -> unchanged
  assert_eq(
    @proofs.admit_preview_budget(1L, 1L, 500L, 1000L, 100L),
    (false, 1L, 500L),
  )
  // Spend cap exceeded -> unchanged
  assert_eq(
    @proofs.admit_preview_budget(0L, 5L, 800L, 1000L, 201L),
    (false, 0L, 800L),
  )
  // Overflow-safe check near Int64 max
  assert_eq(
    @proofs.admit_preview_budget(0L, 1L, max_i64 - 10L, max_i64, 11L),
    (false, 0L, max_i64 - 10L),
  )
  assert_eq(
    @proofs.admit_preview_budget(0L, 1L, max_i64 - 10L, max_i64, 10L),
    (true, 1L, max_i64),
  )
  // Invalid negatives or out-of-range preconditions -> refused unchanged
  assert_eq(
    @proofs.admit_preview_budget(0L, 1L, 0L, 1000L, -5L),
    (false, 0L, 0L),
  )
  assert_eq(
    @proofs.admit_preview_budget(2L, 1L, 0L, 1000L, 10L),
    (false, 2L, 0L),
  )
  assert_eq(
    @proofs.admit_preview_budget(0L, 1L, 1500L, 1000L, 10L),
    (false, 0L, 1500L),
  )
}

// ============================================================================
// SRC-051: Independent Review & Council Decisions (incl. Bug #17)
// ============================================================================

///|
test "src051_council_quorum_strict_numeric_and_infra_exclusion" {
  let prompt_hash = sha256_hex("council-605-preview-cap-prompt")
  let policy = default_k15_council_policy(
    prompt_hash,
    strictness=LowerIsStricter,
  )
  // Bug #17: seat 605D hits headless Codex untrusted-dir infra failure;
  // 3 seats across 3 families agree with different numeric DUST caps (100, 50, 75).
  let subs : Array[CouncilSeatSubmission] = [
    {
      seat_id: "seat-605A",
      family: FamilyClaude,
      prompt_digest: prompt_hash,
      isolated_before_submit: true,
      status: SeatCompleted(
        choice=VoteApprove,
        numeric_value=Some(100L),
        safety_min=Some(10L),
        safety_max=Some(100L),
        rationale_digest="dig-a",
      ),
    },
    {
      seat_id: "seat-605B",
      family: FamilyGeminiNeon,
      prompt_digest: prompt_hash,
      isolated_before_submit: true,
      status: SeatCompleted(
        choice=VoteApprove,
        numeric_value=Some(50L),
        safety_min=Some(10L),
        safety_max=Some(60L),
        rationale_digest="dig-b",
      ),
    },
    {
      seat_id: "seat-605C",
      family: FamilyGrok,
      prompt_digest: prompt_hash,
      isolated_before_submit: true,
      status: SeatCompleted(
        choice=VoteApprove,
        numeric_value=Some(75L),
        safety_min=Some(20L),
        safety_max=Some(80L),
        rationale_digest="dig-c",
      ),
    },
    {
      seat_id: "seat-605D",
      family: FamilyCodexSol,
      prompt_digest: prompt_hash,
      isolated_before_submit: true,
      status: SeatInfraFailure(
        reason="headless Codex refused untrusted dir",
        retryable=true,
      ),
    },
  ]
  let res = evaluate_council_votes(policy, subs)
  assert_eq(res.verdict, CouncilBindingFinal(VoteApprove))
  assert_eq(res.agreeing_seats.length(), 3)
  assert_eq(res.distinct_agreeing_families, 3)
  // Strictest safe value under LowerIsStricter is 50 (satisfies all [min, max])
  assert_eq(res.selected_numeric_value, Some(50L))
  // Infra failure excluded from votes and marked retryable
  assert_eq(res.excluded_infra_failures, ["seat-605D"])
  assert_eq(res.retryable_seats, ["seat-605D"])
  assert_false(res.reversible_only)
  assert_true(res.followup_required)
}

///|
test "src051_council_rejects_single_family_wrong_digest_and_incompatible_caps" {
  let prompt_hash = sha256_hex("council-prompt-v1")
  let policy = default_k15_council_policy(prompt_hash)

  // 3 seats all from one family -> fails >=2 family diversity requirement
  let single_fam : Array[CouncilSeatSubmission] = [
    {
      seat_id: "c1",
      family: FamilyClaude,
      prompt_digest: prompt_hash,
      isolated_before_submit: true,
      status: SeatCompleted(
        choice=VoteApprove,
        numeric_value=None,
        safety_min=None,
        safety_max=None,
        rationale_digest="r1",
      ),
    },
    {
      seat_id: "c2",
      family: FamilyClaude,
      prompt_digest: prompt_hash,
      isolated_before_submit: true,
      status: SeatCompleted(
        choice=VoteApprove,
        numeric_value=None,
        safety_min=None,
        safety_max=None,
        rationale_digest="r2",
      ),
    },
    {
      seat_id: "c3",
      family: FamilyClaude,
      prompt_digest: prompt_hash,
      isolated_before_submit: true,
      status: SeatCompleted(
        choice=VoteApprove,
        numeric_value=None,
        safety_min=None,
        safety_max=None,
        rationale_digest="r3",
      ),
    },
  ]
  let r_single = evaluate_council_votes(policy, single_fam)
  assert_true(r_single.verdict is CouncilNoQuorum(_))
  assert_eq(r_single.distinct_agreeing_families, 1)

  // Wrong prompt digest + non-isolated seat + duplicate seat rejected
  let bad_subs : Array[CouncilSeatSubmission] = [
    {
      seat_id: "s1",
      family: FamilyClaude,
      prompt_digest: "wrong-digest",
      isolated_before_submit: true,
      status: SeatCompleted(
        choice=VoteApprove,
        numeric_value=None,
        safety_min=None,
        safety_max=None,
        rationale_digest="r1",
      ),
    },
    {
      seat_id: "s2",
      family: FamilyGrok,
      prompt_digest: prompt_hash,
      isolated_before_submit: false,
      status: SeatCompleted(
        choice=VoteApprove,
        numeric_value=None,
        safety_min=None,
        safety_max=None,
        rationale_digest="r2",
      ),
    },
    {
      seat_id: "s3",
      family: FamilyGeminiNeon,
      prompt_digest: prompt_hash,
      isolated_before_submit: true,
      status: SeatCompleted(
        choice=VoteApprove,
        numeric_value=None,
        safety_min=None,
        safety_max=None,
        rationale_digest="r3",
      ),
    },
    {
      seat_id: "s3",
      family: FamilyCodexSol,
      prompt_digest: prompt_hash,
      isolated_before_submit: true,
      status: SeatCompleted(
        choice=VoteApprove,
        numeric_value=None,
        safety_min=None,
        safety_max=None,
        rationale_digest="r3-dup",
      ),
    },
  ]
  let r_bad = evaluate_council_votes(policy, bad_subs)
  assert_true(r_bad.verdict is CouncilNoQuorum(_))
  assert_eq(r_bad.rejected_submissions, ["s1", "s2", "s3"])

  // Incompatible numeric safety bounds across agreeing seats -> no quorum
  let incompat : Array[CouncilSeatSubmission] = [
    {
      seat_id: "n1",
      family: FamilyClaude,
      prompt_digest: prompt_hash,
      isolated_before_submit: true,
      status: SeatCompleted(
        choice=VoteApprove,
        numeric_value=Some(10L),
        safety_min=Some(5L),
        safety_max=Some(20L),
        rationale_digest="d1",
      ),
    },
    {
      seat_id: "n2",
      family: FamilyGrok,
      prompt_digest: prompt_hash,
      isolated_before_submit: true,
      status: SeatCompleted(
        choice=VoteApprove,
        numeric_value=Some(50L),
        safety_min=Some(40L),
        safety_max=Some(100L),
        rationale_digest="d2",
      ),
    },
    {
      seat_id: "n3",
      family: FamilyGeminiNeon,
      prompt_digest: prompt_hash,
      isolated_before_submit: true,
      status: SeatCompleted(
        choice=VoteApprove,
        numeric_value=Some(60L),
        safety_min=Some(40L),
        safety_max=Some(100L),
        rationale_digest="d3",
      ),
    },
  ]
  let r_inc = evaluate_council_votes(policy, incompat)
  assert_true(r_inc.verdict is CouncilNoQuorum(_))
  assert_eq(r_inc.selected_numeric_value, None)
}

///|
test "src051_standing_two_zero_exception_and_blind_review_fix_confirmation" {
  let prompt_hash = sha256_hex("r2-two-zero-test")
  let policy = default_k15_council_policy(
    prompt_hash,
    strictness=HigherIsStricter,
    two_zero_exception=Some({
      rule_id: "R2",
      source_digest: "sha256:ruling-r2",
      authorized: true,
    }),
  )
  // 2 agreeing seats from 2 families + 1 missing seat -> ProvisionalReversible
  let two_zero : Array[CouncilSeatSubmission] = [
    {
      seat_id: "a",
      family: FamilyClaude,
      prompt_digest: prompt_hash,
      isolated_before_submit: true,
      status: SeatCompleted(
        choice=VoteApprove,
        numeric_value=Some(3L),
        safety_min=Some(2L),
        safety_max=Some(10L),
        rationale_digest="da",
      ),
    },
    {
      seat_id: "b",
      family: FamilyCodexSol,
      prompt_digest: prompt_hash,
      isolated_before_submit: true,
      status: SeatCompleted(
        choice=VoteApprove,
        numeric_value=Some(5L),
        safety_min=Some(2L),
        safety_max=Some(10L),
        rationale_digest="db",
      ),
    },
    {
      seat_id: "c",
      family: FamilyGeminiNeon,
      prompt_digest: prompt_hash,
      isolated_before_submit: true,
      status: SeatMissing(reason="quota paused"),
    },
  ]
  let r_20 = evaluate_council_votes(policy, two_zero)
  assert_eq(
    r_20.verdict,
    CouncilProvisionalReversible(choice=VoteApprove, rule_id="R2"),
  )
  assert_true(r_20.reversible_only)
  assert_true(r_20.followup_required)
  assert_eq(r_20.selected_numeric_value, Some(5L))

  // Adding a dissenting seat invalidates 2-0 exception!
  let two_one = [
    two_zero[0],
    two_zero[1],
    {
      seat_id: "d",
      family: FamilyGrok,
      prompt_digest: prompt_hash,
      isolated_before_submit: true,
      status: SeatCompleted(
        choice=VoteReject,
        numeric_value=None,
        safety_min=None,
        safety_max=None,
        rationale_digest="dd",
      ),
    },
    two_zero[2],
  ]
  let r_21 = evaluate_council_votes(policy, two_one)
  assert_true(r_21.verdict is CouncilNoQuorum(_))

  // Blind review & non-author fix confirmation
  let rev_subs : Array[BlindReviewSubmission] = [
    {
      reviewer_id: "rev-claude",
      family: FamilyClaude,
      isolated_from_peers: true,
      finding_ids: ["F-1", "F-2"],
      primary_evidence_refs: ["libs/ramdisk/types.mbt:10"],
    },
    {
      reviewer_id: "rev-sol",
      family: FamilyCodexSol,
      isolated_from_peers: true,
      finding_ids: ["F-2", "F-3"],
      primary_evidence_refs: ["libs/ramdisk/admission.mbt:40"],
    },
  ]
  // Self-confirmation by fix author MUST be rejected
  let self_conf = evaluate_blind_review_cycle(
    rev_subs,
    Some({
      fix_id: "FIX-1",
      author_seat_id: "fix-seat-1",
      author_family: FamilyClaude,
      confirmer_seat_id: "fix-seat-1",
      confirmer_family: FamilyClaude,
      confirmed: true,
      evidence_digest: "sha256:self",
    }),
  )
  assert_false(self_conf.admitted)
  assert_false(self_conf.independent_fix_confirmed)

  // Independent non-author confirmation succeeds and deduplicates findings
  let ok_conf = evaluate_blind_review_cycle(
    rev_subs,
    Some({
      fix_id: "FIX-1",
      author_seat_id: "fix-seat-1",
      author_family: FamilyClaude,
      confirmer_seat_id: "confirm-grok",
      confirmer_family: FamilyGrok,
      confirmed: true,
      evidence_digest: "sha256:confirm",
    }),
  )
  assert_true(ok_conf.admitted)
  assert_eq(ok_conf.merged_finding_ids, ["F-1", "F-2", "F-3"])
  assert_eq(ok_conf.distinct_families, 2)
}

// ============================================================================
// SRC-052: Dr Watt Plan & Standing Gates (Bugs #1, #2, #3)
// ============================================================================

///|
test "src052_standing_gates_block_cut_when_omitted_stale_or_failing" {
  // Bugs #1 (Preview), #2 (Oracle), #3 (Dr Watt) dropped from handwritten checklist
  let required : Array[StandingGateSpec] = [
    {
      gate_id: "gate-drwatt",
      kind: GateDrWatt,
      required_set: "cut-m1",
      required_for_cut: true,
      max_age_ms: 600_000L,
    },
    {
      gate_id: "gate-oracle",
      kind: GateOracle,
      required_set: "cut-m1",
      required_for_cut: true,
      max_age_ms: 600_000L,
    },
    {
      gate_id: "gate-preview",
      kind: GatePreview,
      required_set: "cut-m1",
      required_for_cut: true,
      max_age_ms: 600_000L,
    },
  ]
  // Handwritten checklist omits oracle & drwatt; only mentions preview
  let checklist = ["gate-preview"]
  let obs : Array[StandingGateObservation] = [
    {
      gate_id: "gate-preview",
      required_set: "cut-m1",
      tree_sha: "tree-cut-944a",
      ruling_epoch: 603L,
      observed_at_ms: 1_000_000L,
      status: GatePassed,
      evidence_digest: "sha256:prev",
      check_passed: true,
      verify_passed: true,
    },
    // Oracle observation is on a STALE tree
    {
      gate_id: "gate-oracle",
      required_set: "cut-m1",
      tree_sha: "tree-old-0000",
      ruling_epoch: 603L,
      observed_at_ms: 1_000_000L,
      status: GatePassed,
      evidence_digest: "sha256:orc",
      check_passed: true,
      verify_passed: true,
    },
    // gate-drwatt completely absent!
  ]
  let eval_blocked = evaluate_standing_gates(
    required,
    obs,
    checklist,
    "tree-cut-944a",
    603L,
    1_050_000L,
  )
  assert_true(eval_blocked.blocked)
  assert_false(eval_blocked.admitted)
  assert_eq(eval_blocked.missing_gates, ["gate-drwatt"])
  assert_eq(eval_blocked.stale_gates, ["gate-oracle"])
  assert_eq(eval_blocked.omitted_in_checklist, ["gate-drwatt", "gate-oracle"])
  assert_eq(eval_blocked.passed_gates, ["gate-preview"])

  // Once all 3 standing gates are fresh & green on current tree + epoch -> admitted
  let all_green : Array[StandingGateObservation] = [
    obs[0],
    {
      gate_id: "gate-oracle",
      required_set: "cut-m1",
      tree_sha: "tree-cut-944a",
      ruling_epoch: 603L,
      observed_at_ms: 1_020_000L,
      status: GatePassed,
      evidence_digest: "sha256:orc2",
      check_passed: true,
      verify_passed: true,
    },
    {
      gate_id: "gate-drwatt",
      required_set: "cut-m1",
      tree_sha: "tree-cut-944a",
      ruling_epoch: 603L,
      observed_at_ms: 1_030_000L,
      status: GatePassed,
      evidence_digest: "sha256:dw",
      check_passed: true,
      verify_passed: true,
    },
  ]
  let eval_ok = evaluate_standing_gates(
    required,
    all_green,
    checklist,
    "tree-cut-944a",
    603L,
    1_050_000L,
  )
  assert_true(eval_ok.admitted)
  assert_false(eval_ok.blocked)
  assert_eq(eval_ok.passed_gates.length(), 3)
}

///|
test "src052_drwatt_dependency_order_and_trace_verification" {
  let item1 : DrWattPlanItem = {
    item_id: "DW-1",
    named_set: "core",
    ears_uid: "d7b83ff6-e158-46a5-979a-e9cdfb278006",
    ears_digest: "sha256:ears1",
    depends_on: [],
    pre_change_check_failed: true,
    trace_links: ["libs/ramdisk/k15_panes_governance.mbt"],
    final_check_tree: "tree-abc",
    final_check_passed: true,
    final_verify_tree: "tree-abc",
    final_verify_passed: true,
  }
  let item2 : DrWattPlanItem = {
    item_id: "DW-2",
    named_set: "core",
    ears_uid: "uid-2",
    ears_digest: "sha256:ears2",
    depends_on: ["DW-1"],
    pre_change_check_failed: false,
    trace_links: ["libs/ramdisk/k15_evidence_safety.mbt"],
    final_check_tree: "tree-abc",
    final_check_passed: true,
    final_verify_tree: "tree-abc",
    final_verify_passed: true,
  }
  assert_eq(select_next_drwatt_item([item2, item1], []), DrWattNextEligible("DW-1"))
  assert_eq(
    select_next_drwatt_item([item2], []),
    DrWattBlockedByDeps(item_id="DW-2", unmet=["DW-1"]),
  )
  assert_eq(select_next_drwatt_item([item1, item2], ["DW-1"]), DrWattNextEligible("DW-2"))
  assert_true(verify_drwatt_item_completion(item1, "tree-abc") is Ok(_))
  // Wrong tree rejected
  assert_true(verify_drwatt_item_completion(item1, "tree-other") is Err(_))
  // Missing pre-change failing check rejected
  assert_true(verify_drwatt_item_completion(item2, "tree-abc") is Err(_))
}

// ============================================================================
// SRC-053: Durable Pane Identity, Alias & Occupied-Input Guard (Bugs #10, #11, #16)
// ============================================================================

///|
test "src053_pane_registry_blocks_owner_input_alias_loss_incarnation_and_stale_board" {
  let reg = PaneRegistry::new(max_observation_age_ms=30_000L)
  assert_true(
    reg.register_pane("w1:p15", "toplead8", 1L, "claude-opus-5.5", "high", 1000L)
    is Ok(_),
  )
  assert_true(
    reg.register_pane("w1:p7", "soundness-astra", 2L, "codex-sol", "high", 1000L)
    is Ok(_),
  )
  assert_true(
    reg.register_pane("w1:p12", "agy-coord", 3L, "gemini-4-neon", "xhigh", 1000L)
    is Ok(_),
  )

  // Bug #10 (80-min stall): pane w1:p15 holds unsent typed owner text!
  assert_true(
    reg.record_observation({
      pane_id: "w1:p15",
      session_incarnation: 1L,
      observed_alias: Some("toplead8"),
      input_state: PaneOwnerTextPresent(preview_len=42),
      stale_board_visible: false,
      screen_digest: "scr-1",
      observed_at_ms: 2000L,
      current_typed_observation: true,
    })
    is Ok(_),
  )
  let d_owner = reg.admit_dispatch("toplead8", DispatchLeadTokenPass, 1L, 3000L)
  assert_false(d_owner.admitted)
  assert_eq(d_owner.block_code, "OCCUPIED_OWNER_INPUT")
  assert_true(d_owner.buffer_untouched)
  // Pending owner input state is preserved in durable roster
  let roster = reg.roster_snapshot()
  assert_eq(roster.length(), 3)
  let mut found_owner_text = false
  for p in roster {
    if p.pane_id == "w1:p15" {
      assert_eq(p.last_input_state, PaneOwnerTextPresent(preview_len=42))
      found_owner_text = true
    }
  }
  assert_true(found_owner_text)

  // Bug #11: herdr dropped pane name `soundness-astra` (observed_alias=None)
  assert_true(
    reg.record_observation({
      pane_id: "w1:p7",
      session_incarnation: 2L,
      observed_alias: None,
      input_state: PaneInputEmpty,
      stale_board_visible: false,
      screen_digest: "scr-2",
      observed_at_ms: 2500L,
      current_typed_observation: true,
    })
    is Ok(_),
  )
  let d_alias = reg.admit_dispatch("soundness-astra", DispatchAgentPrompt, 2L, 3000L)
  assert_false(d_alias.admitted)
  assert_eq(d_alias.block_code, "ALIAS_DRIFT_OR_LOST")
  assert_true(d_alias.buffer_untouched)

  // Bug #16: agy pane w1:p12 shows old Track 2 swarm board (458 posts)
  assert_true(
    reg.record_observation({
      pane_id: "w1:p12",
      session_incarnation: 3L,
      observed_alias: Some("agy-coord"),
      input_state: PaneInputEmpty,
      stale_board_visible: true,
      screen_digest: "scr-old-458",
      observed_at_ms: 2800L,
      current_typed_observation: true,
    })
    is Ok(_),
  )
  let d_board = reg.admit_dispatch("agy-coord", DispatchAgentPrompt, 3L, 3000L)
  assert_false(d_board.admitted)
  assert_eq(d_board.block_code, "STALE_SWARM_BOARD")

  // Reused session name with changed incarnation -> blocked
  assert_true(
    reg.record_observation({
      pane_id: "w1:p12",
      session_incarnation: 99L,
      observed_alias: Some("agy-coord"),
      input_state: PaneInputEmpty,
      stale_board_visible: false,
      screen_digest: "scr-new",
      observed_at_ms: 3500L,
      current_typed_observation: true,
    })
    is Ok(_),
  )
  let d_inc = reg.admit_dispatch("agy-coord", DispatchAgentPrompt, 3L, 3600L)
  assert_false(d_inc.admitted)
  assert_eq(d_inc.block_code, "INCARNATION_MISMATCH")

  // After authorized rebind + fresh clean typed observation -> admitted
  assert_true(reg.rebind_verified_pane("w1:p12", "agy-coord", 99L, 4000L) is Ok(_))
  assert_true(
    reg.record_observation({
      pane_id: "w1:p12",
      session_incarnation: 99L,
      observed_alias: Some("agy-coord"),
      input_state: PaneInputEmpty,
      stale_board_visible: false,
      screen_digest: "scr-clean",
      observed_at_ms: 4100L,
      current_typed_observation: true,
    })
    is Ok(_),
  )
  let d_ok = reg.admit_dispatch("agy-coord", DispatchAgentPrompt, 99L, 5000L)
  assert_true(d_ok.admitted)

  // Stale observation (> max_observation_age_ms) -> blocked again
  let d_stale = reg.admit_dispatch("agy-coord", DispatchAgentPrompt, 99L, 40_000L)
  assert_false(d_stale.admitted)
  assert_eq(d_stale.block_code, "STALE_OBSERVATION")
}

// ============================================================================
// SRC-054: Partial Pane Batch Reconciliation (Bug #12)
// ============================================================================

///|
test "src054_partial_batch_start_reconciliation_and_idempotent_retry" {
  // Bug #12: 6-pane start rejected by owner; 4 already started, exec-neon blocked
  // on startup dialog, 1 not observed yet (unknown).
  let reqs : Array[BatchTargetRequest] = [
    { op_id: "op-1", target_pane_id: "p1", agent_label: "lane-1" },
    { op_id: "op-2", target_pane_id: "p2", agent_label: "lane-2" },
    { op_id: "op-3", target_pane_id: "p3", agent_label: "lane-3" },
    { op_id: "op-4", target_pane_id: "p4", agent_label: "lane-4" },
    { op_id: "op-5", target_pane_id: "p5", agent_label: "exec-neon" },
    { op_id: "op-6", target_pane_id: "p6", agent_label: "lane-6" },
  ]
  let obs : Array[BatchTargetObservation] = [
    { op_id: "op-1", target_pane_id: "p1", outcome: BatchTargetStarted(incarnation=11L) },
    { op_id: "op-2", target_pane_id: "p2", outcome: BatchTargetStarted(incarnation=12L) },
    { op_id: "op-3", target_pane_id: "p3", outcome: BatchTargetStarted(incarnation=13L) },
    { op_id: "op-4", target_pane_id: "p4", outcome: BatchTargetStarted(incarnation=14L) },
    {
      op_id: "op-5",
      target_pane_id: "p5",
      outcome: BatchTargetBlockedOnDialog(dialog_label="trust-workspace"),
    },
    // op-6 unobserved -> BatchTargetUnknown
  ]
  let rep = reconcile_batch_start("batch-1400", reqs, obs, true, false)
  assert_true(rep.halt_further_starts)
  // Must NOT treat batch as CleanlyRejected!
  assert_eq(rep.disposition, BatchPartiallyApplied)
  assert_eq(rep.started_targets, ["p1", "p2", "p3", "p4"])
  assert_eq(rep.dialog_blocked_targets, ["p5"])
  assert_eq(rep.unknown_to_reconcile, ["p6"])
  assert_eq(rep.retry_eligible_op_ids, [])

  // Idempotent recovery: duplicate op-1 ignored; surviving started panes never
  // retried; p5 still blocked on dialog; p6 now observed NotStarted -> ONLY op-6 retried!
  let retry_reqs : Array[BatchTargetRequest] = [
    reqs[0],
    reqs[0], // duplicate op-1!
    reqs[4],
    reqs[5],
  ]
  let retry_obs : Array[BatchTargetObservation] = [
    obs[0],
    obs[4],
    { op_id: "op-6", target_pane_id: "p6", outcome: BatchTargetNotStarted },
  ]
  let rep2 = reconcile_batch_start("batch-1400-retry", retry_reqs, retry_obs, false, true)
  assert_eq(rep2.duplicate_op_ids, ["op-1"])
  assert_eq(rep2.started_targets, ["p1"])
  assert_eq(rep2.dialog_blocked_targets, ["p5"])
  assert_eq(rep2.retry_eligible_op_ids, ["op-6"])
}

// ============================================================================
// SRC-055: Model/Effort Footer Drift, Quota & Escalation (Bugs #13, #32, #33, #34)
// ============================================================================

///|
test "src055_footer_drift_luna_rejection_quota_and_astra_escalation" {
  let profile = codex_sol_high_profile("codex-review-coord")

  // Bugs #13 & #34: after account reset, Codex silently fell back to GPT-6-Luna medium
  let luna_res = verify_pane_model_profile(
    profile,
    TransitionAccountSwitch,
    Some({
      model: "GPT-6-Luna",
      effort: "medium",
      observed_after_transition: true,
      observed_at_ms: 5000L,
    }),
  )
  assert_false(luna_res.dispatch_allowed)
  assert_false(luna_res.output_acceptable)
  assert_true(luna_res.drift_detected)
  assert_true(luna_res.banned_model_detected)
  assert_eq(luna_res.block_code, "BANNED_MODEL_DRIFT")

  // Effort drop (Sol medium instead of Sol high) also blocked
  let low_effort = verify_pane_model_profile(
    profile,
    TransitionResume,
    Some({
      model: "gpt-6.2-sol",
      effort: "medium",
      observed_after_transition: true,
      observed_at_ms: 5100L,
    }),
  )
  assert_false(low_effort.dispatch_allowed)
  assert_false(low_effort.output_acceptable)
  assert_eq(low_effort.block_code, "EFFORT_DRIFT")

  // Stale footer not re-read after resume -> blocked
  let stale_footer = verify_pane_model_profile(
    profile,
    TransitionResume,
    Some({
      model: "gpt-6.2-sol",
      effort: "high",
      observed_after_transition: false,
      observed_at_ms: 4000L,
    }),
  )
  assert_false(stale_footer.dispatch_allowed)
  assert_eq(stale_footer.block_code, "FOOTER_NOT_REREAD_AFTER_TRANSITION")

  // Verified GPT-6.2-Sol high after transition -> allowed
  let ok_footer = verify_pane_model_profile(
    profile,
    TransitionAccountSwitch,
    Some({
      model: "gpt-6.2-sol",
      effort: "high",
      observed_after_transition: true,
      observed_at_ms: 5200L,
    }),
  )
  assert_true(ok_footer.dispatch_allowed)
  assert_true(ok_footer.output_acceptable)

  // Bug #32: Quota stalls (Muse 0%, Gemini unreliable /usage 7.8% without reset)
  let q_state : QuotaState = {
    lane_id: "agy-lane",
    model: "gemini-4-neon-xhigh",
    account_id: "acct-1",
    exhausted: true,
    authenticated_reset_confirmed: false,
    raw_usage_display_only: true,
  }
  // Swapping to another model is strictly forbidden!
  assert_true(
    evaluate_quota_recovery(q_state, "gpt-6-luna", "acct-2", true)
    is QuotaRejectModelSwap(_),
  )
  // Staying on exhausted account with only raw /usage display -> blocked
  assert_true(
    evaluate_quota_recovery(q_state, "gemini-4-neon-xhigh", "acct-1", true)
    is QuotaWaitOrSwitchSameModelAccount(_),
  )
  // Switching account on SAME model without footer re-check -> blocked
  assert_true(
    evaluate_quota_recovery(q_state, "gemini-4-neon-xhigh", "acct-2", false)
    is QuotaWaitOrSwitchSameModelAccount(_),
  )
  // Switching account on SAME model WITH footer re-check -> proceeds
  assert_eq(
    evaluate_quota_recovery(q_state, "gemini-4-neon-xhigh", "acct-2", true),
    QuotaProceedAfterFooterCheck,
  )

  // Bug #33: Astra repeated non-progress -> authorized Opus takeover + Fable audit
  let esc_policy : EscalationPolicy = {
    policy_id: "astra-escalation-v1",
    stalled_model_pattern: "astra",
    max_nonprogress_cycles: 1,
    authorized_takeover_model: "claude-opus-5.5",
    required_auditor: "fable",
    authorized: true,
  }
  let esc_no = evaluate_loop_escalation(
    esc_policy,
    "disp-10",
    "codex-astra",
    1,
    "sha256:dissent-1",
  )
  assert_false(esc_no.escalated)

  let esc_yes = evaluate_loop_escalation(
    esc_policy,
    "disp-10",
    "codex-astra",
    2,
    "sha256:dissent-2",
  )
  assert_true(esc_yes.escalated)
  assert_true(esc_yes.new_dispatch_id != "disp-10")
  assert_eq(esc_yes.approved_model, "claude-opus-5.5")
  assert_eq(esc_yes.required_auditor, "fable")
  assert_true(esc_yes.dissent_retained)
  assert_true(esc_yes.independent_audit_required)
}

// ============================================================================
// SRC-056: Swarm Liveness, Watchdog & Measured-Rate ETA (Bugs #14, #15)
// ============================================================================

///|
test "src056_swarm_stall_watchdog_idle_coordinator_and_measured_eta" {
  // Bug #14: Coordinator shows idle while workers still run OR only stale DONE exists
  let snap_idle : SwarmSnapshot = {
    swarm_id: "agy-swarm-1",
    current_dispatch_id: "disp-cur",
    coordinator_idle: true,
    last_heartbeat_ms: 900_000L,
    now_ms: 1_000_000L,
    unblocked_work_count: 0,
    workers: [
      {
        worker_id: "w1",
        state: SwarmWorkerRunning,
        last_activity_ms: 950_000L,
        done_file_present: false,
        done_dispatch_id: "",
        declared_outputs_verified: false,
      },
      {
        worker_id: "w2",
        state: SwarmWorkerCompleted,
        last_activity_ms: 960_000L,
        done_file_present: true,
        done_dispatch_id: "disp-OLD", // stale DONE from prior dispatch!
        declared_outputs_verified: true,
      },
    ],
  }
  let rep_idle = check_swarm_health(snap_idle)
  assert_false(rep_idle.complete)
  assert_eq(rep_idle.stale_done_workers, ["w2"])
  assert_eq(rep_idle.running_workers, ["w1"])

  // Bug #15: Coordinator parked 8 of 9 workers behind serial item + slept 2h (>30m hung, >5m heartbeat)
  let workers_bug15 : Array[SwarmWorkerStatus] = [
    {
      worker_id: "w-active",
      state: SwarmWorkerRunning,
      last_activity_ms: 100_000L,
      done_file_present: false,
      done_dispatch_id: "",
      declared_outputs_verified: false,
    },
    {
      worker_id: "w-p1",
      state: SwarmWorkerParked,
      last_activity_ms: 100_000L,
      done_file_present: false,
      done_dispatch_id: "",
      declared_outputs_verified: false,
    },
    {
      worker_id: "w-p2",
      state: SwarmWorkerParked,
      last_activity_ms: 100_000L,
      done_file_present: false,
      done_dispatch_id: "",
      declared_outputs_verified: false,
    },
    {
      worker_id: "w-p3",
      state: SwarmWorkerParked,
      last_activity_ms: 100_000L,
      done_file_present: false,
      done_dispatch_id: "",
      declared_outputs_verified: false,
    },
  ]
  let rep_stall = check_swarm_health({
    swarm_id: "phase1-swarm",
    current_dispatch_id: "disp-p1",
    coordinator_idle: true,
    last_heartbeat_ms: 100_000L,
    now_ms: 7_300_000L, // 2 hours later
    unblocked_work_count: 5,
    workers: workers_bug15,
  })
  assert_false(rep_stall.complete)
  assert_true(rep_stall.stalled)
  assert_true(rep_stall.parked_threshold_violated)
  assert_eq(rep_stall.parked_count, 3)
  assert_true(rep_stall.heartbeat_missed)
  assert_eq(rep_stall.hung_workers.length(), 4)

  // All workers complete with current-dispatch DONE + verified outputs -> complete
  let rep_done = check_swarm_health({
    swarm_id: "agy-swarm-1",
    current_dispatch_id: "disp-cur",
    coordinator_idle: true,
    last_heartbeat_ms: 990_000L,
    now_ms: 1_000_000L,
    unblocked_work_count: 0,
    workers: [
      {
        worker_id: "w1",
        state: SwarmWorkerCompleted,
        last_activity_ms: 995_000L,
        done_file_present: true,
        done_dispatch_id: "disp-cur",
        declared_outputs_verified: true,
      },
    ],
  })
  assert_true(rep_done.complete)
  assert_false(rep_done.stalled)

  // Measured-rate ETA: empty samples -> typed EtaInsufficientData (no slop time!)
  assert_true(
    calculate_measured_eta([], [], 5, 2) is EtaInsufficientData(_),
  )
  // Measured samples: mean work 60s + mean review 30s = 90s; 5 items / 2 lanes = 3 waves = 270s
  assert_eq(
    calculate_measured_eta(
      [50_000L, 70_000L],
      [20_000L, 40_000L],
      5,
      2,
    ),
    EtaMeasured(
      estimated_remaining_ms=270_000L,
      mean_work_ms=60_000L,
      mean_review_ms=30_000L,
      sample_count=4,
    ),
  )
}

// ============================================================================
// SRC-057: Trusted Workspace & Main Checkout Protection (Bugs #17, #22)
// ============================================================================

///|
test "src057_main_checkout_stop_hook_and_headless_trust_protection" {
  let policy : WorkspaceLaunchPolicy = {
    protected_main_checkouts: ["/home/hoskinson/sherlock"],
    approved_isolated_roots: [
      "/home/hoskinson/worktrees",
      "/mnt/ai-scratch/worktrees",
    ],
  }
  // Bug #22: even a read-only seat (D or P) is refused in ~/sherlock or its subdirs!
  let ro_main = check_managed_workspace_launch(policy, {
    seat_id: "seat-D",
    read_only: true,
    requested_path: "/home/hoskinson/sherlock/crates/prover",
    resolved_real_path: "/home/hoskinson/sherlock/crates/prover",
    mode: LaunchInteractiveHerdrPane,
    trusted_workspace_registered: true,
    has_cwd_sensitive_stop_hook: true,
    skip_git_repo_check_allowed: false,
  })
  assert_false(ro_main.admitted)
  assert_eq(ro_main.block_code, "MAIN_CHECKOUT_FORBIDDEN")

  // Symlink resolving into main checkout also refused!
  let sym_main = check_managed_workspace_launch(policy, {
    seat_id: "seat-P",
    read_only: true,
    requested_path: "/home/hoskinson/worktrees/symlink-trick",
    resolved_real_path: "/home/hoskinson/sherlock",
    mode: LaunchHeadlessOneShotSeat,
    trusted_workspace_registered: true,
    has_cwd_sensitive_stop_hook: true,
    skip_git_repo_check_allowed: true,
  })
  assert_false(sym_main.admitted)
  assert_eq(sym_main.block_code, "MAIN_CHECKOUT_FORBIDDEN")

  // Bug #17: Headless one-shot seat in untrusted isolated directory -> retryable infra failure, no vote
  let untrusted_headless = check_managed_workspace_launch(policy, {
    seat_id: "seat-605D",
    read_only: true,
    requested_path: "/home/hoskinson/worktrees/council-605",
    resolved_real_path: "/home/hoskinson/worktrees/council-605",
    mode: LaunchHeadlessOneShotSeat,
    trusted_workspace_registered: false,
    has_cwd_sensitive_stop_hook: false,
    skip_git_repo_check_allowed: false,
  })
  assert_false(untrusted_headless.admitted)
  assert_true(untrusted_headless.infra_failure_retryable)
  assert_false(untrusted_headless.counts_as_vote)
  assert_eq(untrusted_headless.block_code, "UNTRUSTED_HEADLESS_WORKSPACE")

  // CLI stderr classifier also marks untrusted-directory exit as infra failure without vote
  let cli_refusal = classify_cli_launch_refusal(
    "Error: Not inside a trusted directory; pass --skip-git-repo-check",
    1,
  )
  assert_false(cli_refusal.admitted)
  assert_true(cli_refusal.infra_failure_retryable)
  assert_false(cli_refusal.counts_as_vote)

  // Approved isolated checkout with trusted workspace -> admitted
  let ok_launch = check_managed_workspace_launch(policy, {
    seat_id: "cell-12",
    read_only: false,
    requested_path: "/home/hoskinson/worktrees/dreamscape-cell-hub/cells/c-12",
    resolved_real_path: "/home/hoskinson/worktrees/dreamscape-cell-hub/cells/c-12",
    mode: LaunchInteractiveHerdrPane,
    trusted_workspace_registered: true,
    has_cwd_sensitive_stop_hook: false,
    skip_git_repo_check_allowed: false,
  })
  assert_true(ok_launch.admitted)
}

// ============================================================================
// SRC-058: Git, Disk & Worktree Resource Admission (Bugs #18, #19, #21)
// ============================================================================

///|
test "src058_disk_stop_btrfs_meta_worktree_cap_shared_target_and_lazy_fetch" {
  let policy = default_muninn_git_disk_policy("/home/hoskinson/sherlock/target")
  let healthy_disk : HostDiskSnapshot = {
    stop_flag_present: false,
    free_gib: 1000L,
    unalloc_gib: 900L,
    btrfs_meta_pct: 60,
    global_reserve_used_bytes: 0L,
  }

  // Bug #18: STOP flag, metadata exhaustion, and private per-lane CARGO_TARGET_DIR blocked
  let bad_disk : HostDiskSnapshot = {
    stop_flag_present: true,
    free_gib: 40L,
    unalloc_gib: 8L,
    btrfs_meta_pct: 89,
    global_reserve_used_bytes: 4096L,
  }
  let res_disk = check_git_disk_admission(policy, bad_disk, {
    is_heavy_operation: true,
    adding_worktree: true,
    current_worktree_count: 25, // Bug #21: 25 worktrees > limit 20
    cargo_target_dir: Some("/home/hoskinson/worktrees/lane9/target"),
    is_git_job: false,
    git_args: [],
    git_no_lazy_fetch_env: true,
    wrapped_in_systemd_scope: false,
    scope_memory_max_gib: 0L,
    scope_tasks_max: 0,
  })
  assert_false(res_disk.admitted)
  assert_eq(res_disk.worktree_count_reported, 25)
  assert_true(res_disk.worktree_over_limit)
  assert_true(res_disk.violations.length() >= 7)

  // Bug #19: Lazy-fetch fork chain (--filter=blob:none, missing GIT_NO_LAZY_FETCH=1, uncapped tasks)
  let res_lazy = check_git_disk_admission(policy, healthy_disk, {
    is_heavy_operation: true,
    adding_worktree: false,
    current_worktree_count: 10,
    cargo_target_dir: None,
    is_git_job: true,
    git_args: ["clone", "--filter=blob:none", "https://github.com/org/repo"],
    git_no_lazy_fetch_env: false,
    wrapped_in_systemd_scope: true,
    scope_memory_max_gib: 32L, // exceeds 8G cap
    scope_tasks_max: 7300, // exceeds 512 cap
  })
  assert_false(res_lazy.admitted)
  assert_true(res_lazy.violations.length() == 4)

  // Compliant git job in capped scope with GIT_NO_LAZY_FETCH=1 and shared target -> admitted
  let res_ok = check_git_disk_admission(policy, healthy_disk, {
    is_heavy_operation: true,
    adding_worktree: true,
    current_worktree_count: 19,
    cargo_target_dir: Some("/home/hoskinson/sherlock/target"),
    is_git_job: true,
    git_args: ["fetch", "origin"],
    git_no_lazy_fetch_env: true,
    wrapped_in_systemd_scope: true,
    scope_memory_max_gib: 8L,
    scope_tasks_max: 512,
  })
  assert_true(res_ok.admitted)
  assert_false(res_ok.worktree_over_limit)
}

// ============================================================================
// SRC-059: Referenced Artifact Retention & Audited Graph Relocation (Bugs #20, #21, #23, #24)
// ============================================================================

///|
test "src059_purge_protects_pinned_branches_private_refs_bound_files_and_graph_moves" {
  let pins = ["forks/openvm-k15", "forks/stark-backend-k15"]
  let candidates : Array[ArtifactPurgeCandidate] = [
    // Bug #20: Cargo-pinned fork branch must NEVER be deleted
    {
      id: "forks/openvm-k15",
      kind: RetentionGitBranch,
      cargo_pinned: true,
      private_unrecovered_ref: false,
      active_cell_lease: false,
      external_job_refs: [],
      reference_inventory_known: true,
      merged_into_integration: true,
      remote_provenance_verified: true,
    },
    // Bug #21: Private muninn-only ref must stay reachable
    {
      id: "private/muninn-wip-59",
      kind: RetentionGitBranch,
      cargo_pinned: false,
      private_unrecovered_ref: true,
      active_cell_lease: false,
      external_job_refs: [],
      reference_inventory_known: true,
      merged_into_integration: false,
      remote_provenance_verified: false,
    },
    // Bug #23: File referenced by external job body outside tree -> retained
    {
      id: "out/bound-proof-input.json",
      kind: RetentionBoundFile,
      cargo_pinned: false,
      private_unrecovered_ref: false,
      active_cell_lease: false,
      external_job_refs: ["huginn-job-412"],
      reference_inventory_known: true,
      merged_into_integration: true,
      remote_provenance_verified: true,
    },
    // Unknown reference inventory -> fail-closed refusal!
    {
      id: "mystery/artifact.bin",
      kind: RetentionBoundFile,
      cargo_pinned: false,
      private_unrecovered_ref: false,
      active_cell_lease: false,
      external_job_refs: [],
      reference_inventory_known: false,
      merged_into_integration: true,
      remote_provenance_verified: true,
    },
    // Eligible retired merged lane branch with verified remote provenance -> retires cleanly
    {
      id: "lane/merged-old-work",
      kind: RetentionGitBranch,
      cargo_pinned: false,
      private_unrecovered_ref: false,
      active_cell_lease: false,
      external_job_refs: [],
      reference_inventory_known: true,
      merged_into_integration: true,
      remote_provenance_verified: true,
    },
  ]
  let plan = evaluate_artifact_purge(candidates, pins)
  assert_eq(plan.retained.length(), 4)
  assert_eq(plan.eligible_retirements.length(), 1)
  assert_eq(plan.eligible_retirements[0].id, "lane/merged-old-work")
  assert_eq(plan.eligible_retirements[0].local_outcome, "delete_local_safe_d")
  assert_eq(plan.eligible_retirements[0].remote_outcome, "delete_remote_verified")
  assert_eq(plan.refused_unknown_refs, ["mystery/artifact.bin"])

  // Bug #24: Seat L moved graph folders during the 600 stop without audit
  let move_during_stop = evaluate_graph_relocation({
    snapshot_id: "graphify-cut-944adef18f",
    prior_path: "graph/graphify-cut-944adef18f",
    new_path: "archive/graphify-cut-944adef18f",
    prior_digest: "sha256:g1",
    new_digest: "sha256:g1",
    referenced_by_cut: true,
    stop_or_transfer_fence_active: true,
    audit_approved: false,
    audit_record_id: "",
  })
  assert_false(move_during_stop.admitted)
  assert_eq(move_during_stop.block_code, "STOP_FENCE_ACTIVE")

  // Unaudited move after fence cleared -> still blocked
  let move_unaudited = evaluate_graph_relocation({
    snapshot_id: "graphify-cut-944adef18f",
    prior_path: "graph/graphify-cut-944adef18f",
    new_path: "archive/graphify-cut-944adef18f",
    prior_digest: "sha256:g1",
    new_digest: "sha256:g1",
    referenced_by_cut: true,
    stop_or_transfer_fence_active: false,
    audit_approved: false,
    audit_record_id: "",
  })
  assert_false(move_unaudited.admitted)
  assert_eq(move_unaudited.block_code, "UNAUDITED_GRAPH_MOVE")

  // Audited move with digest mismatch -> blocked
  let move_bad_dig = evaluate_graph_relocation({
    snapshot_id: "graphify-cut-944adef18f",
    prior_path: "graph/graphify-cut-944adef18f",
    new_path: "archive/graphify-cut-944adef18f",
    prior_digest: "sha256:g1",
    new_digest: "sha256:g-corrupt",
    referenced_by_cut: true,
    stop_or_transfer_fence_active: false,
    audit_approved: true,
    audit_record_id: "AUD-601",
  })
  assert_false(move_bad_dig.admitted)
  assert_eq(move_bad_dig.block_code, "DIGEST_MISMATCH")

  // Audited move after fence clears with preserved identity & digest -> admitted
  let move_ok = evaluate_graph_relocation({
    snapshot_id: "graphify-cut-944adef18f",
    prior_path: "graph/graphify-cut-944adef18f",
    new_path: "archive/graphify-cut-944adef18f",
    prior_digest: "sha256:g1",
    new_digest: "sha256:g1",
    referenced_by_cut: true,
    stop_or_transfer_fence_active: false,
    audit_approved: true,
    audit_record_id: "AUD-601",
  })
  assert_true(move_ok.admitted)
  assert_true(move_ok.atomic_publish_allowed)
  assert_eq(move_ok.preserved_identity, "graphify-cut-944adef18f")
  assert_eq(move_ok.preserved_digest, "sha256:g1")
}

// ============================================================================
// SRC-060: Tree-, Epoch- & Time-Bound Receipts (Bugs #28d, #29, #30)
// ============================================================================

///|
test "src060_receipt_rejects_dev_stamp_missing_tree_and_old_green_masking_red" {
  let ctx : ReceiptGateContext = {
    gate_scope: "cut-m1:gate-a",
    expected_tree_sha: "tree-cut-944a",
    expected_ruling_epoch: 605L,
    window_start_ms: 100_000L,
    window_end_ms: 200_000L,
  }
  let s0 = ReceiptGateState::empty("cut-m1:gate-a")

  // Bug #29: Synthesized DEV stamp rejected even if exit_code == 0!
  let r_dev = admit_verified_receipt(ctx, s0, {
    receipt_id: "rec-dev",
    gate_scope: "cut-m1:gate-a",
    job_id: "job-1",
    job_exit_code: 0,
    tree_sha: "tree-cut-944a",
    ruling_epoch: 605L,
    run_position: 1L,
    observed_at_ms: 110_000L,
    verdict: VerdictGreen,
    runner_observed: true,
    runner_log_digest: "sha256:log1",
    synthesized_dev_stamp: true,
    evidence_digest: "sha256:ev1",
  })
  assert_false(r_dev.admitted)
  assert_false(r_dev.gate_passes)
  assert_eq(r_dev.block_code, "SYNTHESIZED_DEV_STAMP_FORBIDDEN")

  // Bug #30: Receipt without TREE line rejected even if exit_code == 0!
  let r_notree = admit_verified_receipt(ctx, s0, {
    receipt_id: "rec-notree",
    gate_scope: "cut-m1:gate-a",
    job_id: "job-2",
    job_exit_code: 0,
    tree_sha: "",
    ruling_epoch: 605L,
    run_position: 1L,
    observed_at_ms: 110_000L,
    verdict: VerdictGreen,
    runner_observed: true,
    runner_log_digest: "sha256:log2",
    synthesized_dev_stamp: false,
    evidence_digest: "sha256:ev2",
  })
  assert_false(r_notree.admitted)
  assert_eq(r_notree.block_code, "MISSING_TREE_LINE")

  // Copied PASS with no runner observation rejected!
  let r_unobs = admit_verified_receipt(ctx, s0, {
    receipt_id: "rec-unobs",
    gate_scope: "cut-m1:gate-a",
    job_id: "job-3",
    job_exit_code: 0,
    tree_sha: "tree-cut-944a",
    ruling_epoch: 605L,
    run_position: 1L,
    observed_at_ms: 110_000L,
    verdict: VerdictGreen,
    runner_observed: false,
    runner_log_digest: "",
    synthesized_dev_stamp: false,
    evidence_digest: "sha256:ev3",
  })
  assert_false(r_unobs.admitted)
  assert_eq(r_unobs.block_code, "UNOBSERVED_RUNNER_CLAIM")

  // Genuine GREEN at position 1 passes
  let green_pos1 : VerifiedReceiptInput = {
    receipt_id: "rec-green-1",
    gate_scope: "cut-m1:gate-a",
    job_id: "job-10",
    job_exit_code: 0,
    tree_sha: "tree-cut-944a",
    ruling_epoch: 605L,
    run_position: 1L,
    observed_at_ms: 120_000L,
    verdict: VerdictGreen,
    runner_observed: true,
    runner_log_digest: "sha256:run10",
    synthesized_dev_stamp: false,
    evidence_digest: "sha256:ev10",
  }
  let r1 = admit_verified_receipt(ctx, s0, green_pos1)
  assert_true(r1.admitted)
  assert_true(r1.gate_passes)

  // Later RED at position 2 supersedes earlier GREEN
  let r2 = admit_verified_receipt(ctx, r1.next_state, {
    receipt_id: "rec-red-2",
    gate_scope: "cut-m1:gate-a",
    job_id: "job-11",
    job_exit_code: 1,
    tree_sha: "tree-cut-944a",
    ruling_epoch: 605L,
    run_position: 2L,
    observed_at_ms: 130_000L,
    verdict: VerdictRed,
    runner_observed: true,
    runner_log_digest: "sha256:run11",
    synthesized_dev_stamp: false,
    evidence_digest: "sha256:ev11",
  })
  assert_true(r2.admitted)
  assert_true(r2.superseded_previous)
  assert_false(r2.gate_passes)
  assert_eq(r2.next_state.current_verdict, VerdictRed)

  // Bug #28d: Replaying earlier GREEN (pos 1) can NEVER mask newer RED (pos 2)!
  let r_replay = admit_verified_receipt(ctx, r2.next_state, green_pos1)
  assert_false(r_replay.admitted)
  assert_false(r_replay.gate_passes)
  assert_eq(r_replay.block_code, "STALE_RECEIPT_REPLAY")
  assert_eq(r_replay.next_state.current_position, 2L)
  assert_eq(r_replay.next_state.current_verdict, VerdictRed)

  // Wrong tree, wrong epoch, and outside time window remain historical only
  let r_wrong_tree = admit_verified_receipt(ctx, s0, {
    receipt_id: "rec-other-tree",
    gate_scope: "cut-m1:gate-a",
    job_id: "job-12",
    job_exit_code: 0,
    tree_sha: "tree-postcut-c59a",
    ruling_epoch: 605L,
    run_position: 5L,
    observed_at_ms: 140_000L,
    verdict: VerdictGreen,
    runner_observed: true,
    runner_log_digest: "sha256:run12",
    synthesized_dev_stamp: false,
    evidence_digest: "sha256:ev12",
  })
  assert_false(r_wrong_tree.admitted)
  assert_true(r_wrong_tree.historical_only)
  assert_eq(r_wrong_tree.block_code, "WRONG_TREE_HISTORICAL")

  // Conflicting receipt at equal position blocks acceptance!
  let r_conflict = admit_verified_receipt(ctx, r1.next_state, {
    receipt_id: "rec-conflict-1",
    gate_scope: "cut-m1:gate-a",
    job_id: "job-10-alt",
    job_exit_code: 1,
    tree_sha: "tree-cut-944a",
    ruling_epoch: 605L,
    run_position: 1L,
    observed_at_ms: 125_000L,
    verdict: VerdictRed,
    runner_observed: true,
    runner_log_digest: "sha256:run10alt",
    synthesized_dev_stamp: false,
    evidence_digest: "sha256:ev10alt",
  })
  assert_false(r_conflict.admitted)
  assert_false(r_conflict.gate_passes)
  assert_eq(r_conflict.block_code, "CONFLICTING_RECEIPT_AT_CURRENT_POSITION")
  assert_true(r_conflict.next_state.conflict_at_current_position)

  // Pending newer run blocks acceptance of prior GREEN
  let s_pending = mark_pending_newer_run(r1.next_state)
  assert_false(evaluate_receipt_gate_passes(s_pending))
}

// ============================================================================
// SRC-061: Non-Vacuous Check Validator (Bug #28 all sub-cases)
// ============================================================================

///|
test "src061_non_vacuous_check_validator_catches_all_bug28_failures" {
  // Missing ref + missing file + presence-only + missing PY2MBT scan root + FAIL counted as settled
  let bad = audit_check_result({
    check_id: "chk-py2mbt-and-table",
    claimed_pass: true,
    required_refs: ["origin/cut-m1", "refs/tags/v1"],
    resolved_refs: ["origin/cut-m1"], // refs/tags/v1 missing!
    required_files: ["ORACLE-PINS.json", "check.py"],
    present_files: ["check.py"], // ORACLE-PINS.json missing!
    presence_only_check: true,
    executed_assertion_count: 0,
    required_scan_roots: ["tools/py2mbt/src", "libs/ramdisk"],
    actual_scanned_roots: ["libs/ramdisk"], // tools/py2mbt/src never scanned!
    table_rows: [
      { row_id: "prog-1", status: CheckRowPass(verified_eligible=true) },
      { row_id: "prog-2", status: CheckRowFail(reason="proof failed") },
      { row_id: "prog-3", status: CheckRowUnknown(reason="pending readback") },
    ],
    reported_settled_count: Some(2), // bug: counted FAIL row as settled!
    is_synthetic_golden_fixture: false,
    requests_live_authorization: false,
    has_real_world_effect: false,
    uses_live_credentials: false,
  })
  assert_false(bad.valid_pass)
  assert_eq(bad.missing_refs, ["refs/tags/v1"])
  assert_eq(bad.missing_files, ["ORACLE-PINS.json"])
  assert_eq(bad.missing_scan_roots, ["tools/py2mbt/src"])
  assert_eq(bad.verified_settled_count, 1)
  assert_eq(bad.failed_row_count, 1)
  assert_eq(bad.unknown_row_count, 1)
  assert_true(bad.violations.length() >= 6)

  // Bug #28f: Golden corpus for clearance tool trying to mint real lead-signed clearances -> refused BEFORE execution!
  let unsafe_golden = audit_check_result({
    check_id: "clearance-golden-corpus",
    claimed_pass: true,
    required_refs: ["HEAD"],
    resolved_refs: ["HEAD"],
    required_files: ["golden.json"],
    present_files: ["golden.json"],
    presence_only_check: false,
    executed_assertion_count: 12,
    required_scan_roots: ["tests/golden"],
    actual_scanned_roots: ["tests/golden"],
    table_rows: [],
    reported_settled_count: None,
    is_synthetic_golden_fixture: true,
    requests_live_authorization: true,
    has_real_world_effect: true,
    uses_live_credentials: false,
  })
  assert_false(unsafe_golden.valid_pass)
  assert_true(unsafe_golden.execution_refused)
  assert_true(
    validate_synthetic_fixture_profile("clearance-golden", true, false, false)
    is Err(_),
  )

  // Clean synthetic golden fixture with zero live authority & all assertions executed -> passes!
  let safe_golden = audit_check_result({
    check_id: "clearance-golden-synthetic",
    claimed_pass: true,
    required_refs: ["HEAD"],
    resolved_refs: ["HEAD"],
    required_files: ["golden.json"],
    present_files: ["golden.json"],
    presence_only_check: false,
    executed_assertion_count: 12,
    required_scan_roots: ["tests/golden"],
    actual_scanned_roots: ["tests/golden"],
    table_rows: [
      { row_id: "p1", status: CheckRowPass(verified_eligible=true) },
      { row_id: "p2", status: CheckRowPass(verified_eligible=true) },
    ],
    reported_settled_count: Some(2),
    is_synthetic_golden_fixture: true,
    requests_live_authorization: false,
    has_real_world_effect: false,
    uses_live_credentials: false,
  })
  assert_true(safe_golden.valid_pass)
  assert_false(safe_golden.execution_refused)
  assert_eq(safe_golden.verified_settled_count, 2)
}

// ============================================================================
// SRC-062: Oracle Cut Coverage (Bug #31)
// ============================================================================

///|
test "src062_oracle_pins_and_full_10_module_coverage" {
  let mods10 = [
    "m01", "m02", "m03", "m04", "m05", "m06", "m07", "m08", "m09", "m10",
  ]
  // Bug #31: missing Moriarty commits, 0/10 compared -> blocked
  let zero_rep = verify_oracle_pins({
    cut_tree_sha: "tree-cut-944a",
    ruling_epoch: 605L,
    pins: [
      { repo_name: "moriarty", pinned_commit: "deadbeef1", commit_exists_in_repo: false },
      { repo_name: "sherlock", pinned_commit: "944adef18f", commit_exists_in_repo: true },
    ],
    expected_modules: mods10,
    comparisons: [],
  })
  assert_false(zero_rep.gate_green)
  assert_false(zero_rep.receipt_ready)
  assert_eq(zero_rep.compared_module_count, 0)
  assert_eq(zero_rep.unresolved_pins, ["moriarty@deadbeef1"])
  assert_eq(zero_rep.untested_modules.length(), 10)

  // Bug #31b: 10 compared, 4 drifted -> blocked with exact drifted list
  let drifted_comps : Array[OracleModuleComparison] = []
  for i = 0; i < mods10.length(); i = i + 1 {
    let is_drift = i < 4
    drifted_comps.push({
      module_name: mods10[i],
      compared: true,
      drifted: is_drift,
      expected_digest: "exp-" + mods10[i],
      observed_digest: if is_drift { "obs-diff" } else { "exp-" + mods10[i] },
    })
  }
  let drift_rep = verify_oracle_pins({
    cut_tree_sha: "tree-cut-944a",
    ruling_epoch: 605L,
    pins: [
      { repo_name: "moriarty", pinned_commit: "abc123", commit_exists_in_repo: true },
    ],
    expected_modules: mods10,
    comparisons: drifted_comps,
  })
  assert_false(drift_rep.gate_green)
  assert_eq(drift_rep.compared_module_count, 10)
  assert_eq(drift_rep.drifted_modules, ["m01", "m02", "m03", "m04"])

  // Full 10/10 matching comparison with valid pins -> green & receipt_ready
  let full_comps : Array[OracleModuleComparison] = []
  for m in mods10 {
    full_comps.push({
      module_name: m,
      compared: true,
      drifted: false,
      expected_digest: "dig-" + m,
      observed_digest: "dig-" + m,
    })
  }
  let ok_rep = verify_oracle_pins({
    cut_tree_sha: "tree-cut-944a",
    ruling_epoch: 605L,
    pins: [
      { repo_name: "moriarty", pinned_commit: "abc123", commit_exists_in_repo: true },
      { repo_name: "sherlock", pinned_commit: "944adef18f", commit_exists_in_repo: true },
    ],
    expected_modules: mods10,
    comparisons: full_comps,
  })
  assert_true(ok_rep.gate_green)
  assert_true(ok_rep.receipt_ready)
  assert_eq(ok_rep.tested_modules.length(), 10)
  assert_true(ok_rep.comparison_digest.length() == 64)
}

// ============================================================================
// SRC-063: Preview Signing Authority Isolation (Bug #26)
// ============================================================================

///|
test "src063_audited_signer_isolation_blocks_k17_scripts_graph_edges_and_drift" {
  let registered : Array[RegisteredAuditedSubmitter] = [
    {
      submitter_id: "audited-preview-submit",
      executable_path: "/opt/k15/audited/submit.mjs",
      executable_digest: "sha256:audited-bin-v1",
      bound_tree_sha: "tree-cut-944a",
      bound_ruling_epoch: 605L,
      active_permit_id: "permit-2026-1129",
      audit_record_id: "AUDIT-SIGNER-01",
      active: true,
    },
  ]

  // Bug #26: Unaudited k17 script / origin/main preview.mjs denied before signing effect!
  let k17_denied = admit_signing_path(registered, {
    caller_id: "k17-helper",
    executable_path: "/home/hoskinson/sherlock/scripts/preview.mjs",
    executable_digest: "sha256:k17-unaudited",
    git_ref: "origin/main",
    tree_sha: "tree-cut-944a",
    ruling_epoch: 605L,
    permit_id: "permit-2026-1129",
    claims_authority_via_graph_edge: false,
    contains_raw_seed_material: false,
  })
  assert_false(k17_denied.admitted)
  assert_eq(k17_denied.block_code, "UNREGISTERED_SIGNING_PATH")

  // Graph edge authority claim denied (graph is strictly advisory!)
  let graph_denied = admit_signing_path(registered, {
    caller_id: "audited-preview-submit",
    executable_path: "/opt/k15/audited/submit.mjs",
    executable_digest: "sha256:audited-bin-v1",
    git_ref: "cut-m1",
    tree_sha: "tree-cut-944a",
    ruling_epoch: 605L,
    permit_id: "permit-2026-1129",
    claims_authority_via_graph_edge: true,
    contains_raw_seed_material: false,
  })
  assert_false(graph_denied.admitted)
  assert_eq(graph_denied.block_code, "GRAPH_EDGE_ADVISORY_ONLY")

  // Raw seed material inside Dreamscape rejected!
  let seed_denied = admit_signing_path(registered, {
    caller_id: "audited-preview-submit",
    executable_path: "/opt/k15/audited/submit.mjs",
    executable_digest: "sha256:audited-bin-v1",
    git_ref: "cut-m1",
    tree_sha: "tree-cut-944a",
    ruling_epoch: 605L,
    permit_id: "permit-2026-1129",
    claims_authority_via_graph_edge: false,
    contains_raw_seed_material: true,
  })
  assert_false(seed_denied.admitted)
  assert_false(seed_denied.signing_material_isolated)
  assert_eq(seed_denied.block_code, "RAW_SEED_MATERIAL_FORBIDDEN")

  // Executable digest drift invalidates prior authorization
  let bin_drift = admit_signing_path(registered, {
    caller_id: "audited-preview-submit",
    executable_path: "/opt/k15/audited/submit.mjs",
    executable_digest: "sha256:audited-bin-MODIFIED",
    git_ref: "cut-m1",
    tree_sha: "tree-cut-944a",
    ruling_epoch: 605L,
    permit_id: "permit-2026-1129",
    claims_authority_via_graph_edge: false,
    contains_raw_seed_material: false,
  })
  assert_false(bin_drift.admitted)
  assert_eq(bin_drift.block_code, "EXECUTABLE_DIGEST_DRIFT")

  // Tree SHA change invalidates prior authorization
  let tree_drift = admit_signing_path(registered, {
    caller_id: "audited-preview-submit",
    executable_path: "/opt/k15/audited/submit.mjs",
    executable_digest: "sha256:audited-bin-v1",
    git_ref: "post-cut",
    tree_sha: "tree-postcut-c59a",
    ruling_epoch: 605L,
    permit_id: "permit-2026-1129",
    claims_authority_via_graph_edge: false,
    contains_raw_seed_material: false,
  })
  assert_false(tree_drift.admitted)
  assert_eq(tree_drift.block_code, "TREE_BINDING_CHANGED")

  // Exact registered audited submitter matches -> admitted!
  let ok_sign = admit_signing_path(registered, {
    caller_id: "audited-preview-submit",
    executable_path: "/opt/k15/audited/submit.mjs",
    executable_digest: "sha256:audited-bin-v1",
    git_ref: "cut-m1",
    tree_sha: "tree-cut-944a",
    ruling_epoch: 605L,
    permit_id: "permit-2026-1129",
    claims_authority_via_graph_edge: false,
    contains_raw_seed_material: false,
  })
  assert_true(ok_sign.admitted)
  assert_true(ok_sign.signing_material_isolated)
  assert_eq(ok_sign.matched_submitter_id, "audited-preview-submit")
}

// ============================================================================
// SRC-064: Atomic Preview Attempts + DUST Spend Reservation (Bug #27)
// ============================================================================

///|
test "src064_preview_budget_dual_caps_inflation_guard_and_uncertain_reconciliation" {
  // Bug #27: Trusted clearance authorizes max_tx=1 and bounded DUST spend 1000
  let ledger1 = PreviewBudgetLedger::new({
    clearance_id: "clr-preview-01",
    bound_tree_sha: "tree-cut-944a",
    ruling_epoch: 605L,
    attempt_cap: 1L,
    spend_cap_dust: 1000L,
    issuer_digest: "sha256:lead-clr",
  }).unwrap()

  // Bug #27: Caller trying to inflate max_tx from 1 to 1,000,000 -> rejected!
  let inflated = ledger1.reserve({
    op_id: "tx-inflated",
    requested_dust: 100L,
    caller_claimed_attempt_cap: Some(1_000_000L),
    caller_claimed_spend_cap: None,
  })
  assert_false(inflated.admitted)
  assert_eq(inflated.block_code, "INFLATED_ATTEMPT_ALLOWANCE")
  assert_eq(ledger1.attempts_used, 0L)
  assert_eq(ledger1.reserved_dust, 0L)

  // Spend exceeding DUST cap -> rejected atomically (attempt NOT consumed)
  let over_spend = ledger1.reserve({
    op_id: "tx-over-dust",
    requested_dust: 1001L,
    caller_claimed_attempt_cap: None,
    caller_claimed_spend_cap: None,
  })
  assert_false(over_spend.admitted)
  assert_eq(over_spend.block_code, "SPEND_CAP_EXCEEDED")
  assert_eq(ledger1.attempts_used, 0L)
  assert_eq(ledger1.reserved_dust, 0L)

  // Competing operations against attempt_cap=1: first succeeds, second rejected
  let op1 = ledger1.reserve({
    op_id: "tx-1",
    requested_dust: 790L,
    caller_claimed_attempt_cap: Some(1L),
    caller_claimed_spend_cap: Some(1000L),
  })
  assert_true(op1.admitted)
  assert_eq(op1.attempts_used, 1L)
  assert_eq(op1.reserved_dust, 790L)

  let op2 = ledger1.reserve({
    op_id: "tx-2",
    requested_dust: 100L,
    caller_claimed_attempt_cap: None,
    caller_claimed_spend_cap: None,
  })
  assert_false(op2.admitted)
  assert_eq(op2.block_code, "ATTEMPT_CAP_EXCEEDED")
  assert_eq(ledger1.remaining_attempts(), 0L)

  // Scenario 2: Uncertain tx outcome holds reservation until authoritative reconciliation
  let ledger2 = PreviewBudgetLedger::new({
    clearance_id: "clr-preview-02",
    bound_tree_sha: "tree-cut-944a",
    ruling_epoch: 605L,
    attempt_cap: 3L,
    spend_cap_dust: 1000L,
    issuer_digest: "sha256:lead-clr2",
  }).unwrap()

  let r_first = ledger2.reserve({
    op_id: "tx-uncertain-1",
    requested_dust: 600L,
    caller_claimed_attempt_cap: None,
    caller_claimed_spend_cap: None,
  })
  assert_true(r_first.admitted)
  assert_true(
    ledger2.mark_uncertain("tx-uncertain-1", "rpc timeout before receipt")
    is Ok(_),
  )
  assert_true(ledger2.has_uncertain_reservations())
  // Reservation stays held; retry CANNOT treat uncertainty as unused clearance!
  assert_eq(ledger2.attempts_used, 1L)
  assert_eq(ledger2.reserved_dust, 600L)
  let r_retry_blocked = ledger2.reserve({
    op_id: "tx-retry-2",
    requested_dust: 100L,
    caller_claimed_attempt_cap: None,
    caller_claimed_spend_cap: None,
  })
  assert_false(r_retry_blocked.admitted)
  assert_eq(r_retry_blocked.block_code, "UNCERTAIN_RESERVATION_HELD")

  // Authoritative settlement of actual 500 DUST refunds exact 100 unused delta and unblocks
  assert_true(
    ledger2.reconcile_settled("tx-uncertain-1", 500L, "sha256:chain-rcpt-1")
    is Ok(_),
  )
  assert_false(ledger2.has_uncertain_reservations())
  assert_eq(ledger2.attempts_used, 1L)
  assert_eq(ledger2.reserved_dust, 500L)
  assert_eq(ledger2.remaining_spend_dust(), 500L)

  // Now remaining 500 DUST can be reserved; 501 DUST is still rejected!
  let r_501 = ledger2.reserve({
    op_id: "tx-501",
    requested_dust: 501L,
    caller_claimed_attempt_cap: None,
    caller_claimed_spend_cap: None,
  })
  assert_false(r_501.admitted)
  assert_eq(r_501.block_code, "SPEND_CAP_EXCEEDED")

  let r_500 = ledger2.reserve({
    op_id: "tx-500",
    requested_dust: 500L,
    caller_claimed_attempt_cap: None,
    caller_claimed_spend_cap: None,
  })
  assert_true(r_500.admitted)
  assert_eq(ledger2.reserved_dust, 1000L)
  assert_eq(ledger2.remaining_spend_dust(), 0L)

  // Authoritative confirmed-unused cancellation releases DUST reservation
  assert_true(
    ledger2.reconcile_confirmed_unused("tx-500", "sha256:nonce-unused-proof")
    is Ok(_),
  )
  assert_eq(ledger2.reserved_dust, 500L)
  assert_eq(ledger2.attempts_used, 2L)

  // Duplicate op_id is rejected without mutating counters
  let dup = ledger2.reserve({
    op_id: "tx-500",
    requested_dust: 10L,
    caller_claimed_attempt_cap: None,
    caller_claimed_spend_cap: None,
  })
  assert_false(dup.admitted)
  assert_eq(dup.block_code, "DUPLICATE_OP_ID")
  assert_eq(ledger2.attempts_used, 2L)
  assert_eq(ledger2.reserved_dust, 500L)
}

///|
test "k15g_edge_boundaries_across_panes_swarm_btrfs_receipts_and_oracle_pipeline" {
  // 1. SRC-051: Reject quorum + unauthorized 2-0 exception + ungrounded review finding
  let h = sha256_hex("reject-quorum-prompt")
  let pol_unauth = default_k15_council_policy(
    h,
    two_zero_exception=Some({
      rule_id: "R2",
      source_digest: "sha256:r2",
      authorized: false,
    }),
  )
  let two_unauth = evaluate_council_votes(pol_unauth, [
    {
      seat_id: "a",
      family: FamilyClaude,
      prompt_digest: h,
      isolated_before_submit: true,
      status: SeatCompleted(
        choice=VoteReject,
        numeric_value=None,
        safety_min=None,
        safety_max=None,
        rationale_digest="da",
      ),
    },
    {
      seat_id: "b",
      family: FamilyGrok,
      prompt_digest: h,
      isolated_before_submit: true,
      status: SeatCompleted(
        choice=VoteReject,
        numeric_value=None,
        safety_min=None,
        safety_max=None,
        rationale_digest="db",
      ),
    },
    {
      seat_id: "c",
      family: FamilyGeminiNeon,
      prompt_digest: h,
      isolated_before_submit: true,
      status: SeatMissing(reason="offline"),
    },
  ])
  assert_true(two_unauth.verdict is CouncilNoQuorum(_))

  let ungrounded_rev = evaluate_blind_review_cycle(
    [
      {
        reviewer_id: "r1",
        family: FamilyClaude,
        isolated_from_peers: false,
        finding_ids: ["F-1"],
        primary_evidence_refs: [],
      },
      {
        reviewer_id: "r2",
        family: FamilyGrok,
        isolated_from_peers: true,
        finding_ids: ["F-2"],
        primary_evidence_refs: ["file.mbt:1"],
      },
    ],
    Some({
      fix_id: "FX",
      author_seat_id: "auth",
      author_family: FamilyClaude,
      confirmer_seat_id: "conf",
      confirmer_family: FamilyGrok,
      confirmed: true,
      evidence_digest: "dig",
    }),
  )
  assert_false(ungrounded_rev.admitted)
  assert_false(ungrounded_rev.isolated_ok)
  assert_false(ungrounded_rev.evidence_grounded)

  // 2. SRC-053: Open dialog and unknown input state block prompts without touching buffer
  let reg = PaneRegistry::new()
  assert_true(reg.register_pane("w1:p2", "dialog-pane", 1L, "codex-sol", "high", 0L) is Ok(_))
  assert_true(
    reg.record_observation({
      pane_id: "w1:p2",
      session_incarnation: 1L,
      observed_alias: Some("dialog-pane"),
      input_state: PaneOpenDialog(dialog_label="confirm-overwrite"),
      stale_board_visible: false,
      screen_digest: "s1",
      observed_at_ms: 100L,
      current_typed_observation: true,
    })
    is Ok(_),
  )
  let d_dlg = reg.admit_dispatch("dialog-pane", DispatchAgentPrompt, 1L, 200L)
  assert_false(d_dlg.admitted)
  assert_eq(d_dlg.block_code, "OPEN_DIALOG_BLOCKED")
  assert_true(d_dlg.buffer_untouched)

  assert_true(
    reg.record_observation({
      pane_id: "w1:p2",
      session_incarnation: 1L,
      observed_alias: Some("dialog-pane"),
      input_state: PaneInputUnknown,
      stale_board_visible: false,
      screen_digest: "s2",
      observed_at_ms: 250L,
      current_typed_observation: true,
    })
    is Ok(_),
  )
  let d_unk = reg.admit_dispatch("dialog-pane", DispatchLeadTokenPass, 1L, 300L)
  assert_false(d_unk.admitted)
  assert_eq(d_unk.block_code, "UNKNOWN_INPUT_STATE")

  // 3. SRC-054: CleanlyRejected and FullyApplied batch dispositions
  let clean_rej = reconcile_batch_start(
    "b-clean",
    [{ op_id: "o1", target_pane_id: "p1", agent_label: "a1" }],
    [{ op_id: "o1", target_pane_id: "p1", outcome: BatchTargetNotStarted }],
    true,
    false,
  )
  assert_eq(clean_rej.disposition, BatchCleanlyRejected)
  let full_app = reconcile_batch_start(
    "b-full",
    [{ op_id: "o1", target_pane_id: "p1", agent_label: "a1" }],
    [{ op_id: "o1", target_pane_id: "p1", outcome: BatchTargetStarted(incarnation=1L) }],
    false,
    false,
  )
  assert_eq(full_app.disposition, BatchFullyApplied)

  // 4. SRC-056: Exact threshold boundaries (parked=2 OK, 29m59.999s OK, 5m00.000s OK)
  let rep_edge = check_swarm_health({
    swarm_id: "edge-swarm",
    current_dispatch_id: "d1",
    coordinator_idle: false,
    last_heartbeat_ms: 1_500_000L,
    now_ms: 1_800_000L, // exact 300_000L ms -> NOT missed
    unblocked_work_count: 3,
    workers: [
      {
        worker_id: "w1",
        state: SwarmWorkerRunning,
        last_activity_ms: 1L, // delta = 1_799_999L < 1_800_000L -> NOT hung
        done_file_present: false,
        done_dispatch_id: "",
        declared_outputs_verified: false,
      },
      {
        worker_id: "w2",
        state: SwarmWorkerParked,
        last_activity_ms: 1_700_000L,
        done_file_present: false,
        done_dispatch_id: "",
        declared_outputs_verified: false,
      },
      {
        worker_id: "w3",
        state: SwarmWorkerParked,
        last_activity_ms: 1_700_000L,
        done_file_present: false,
        done_dispatch_id: "",
        declared_outputs_verified: false,
      },
    ],
  })
  assert_false(rep_edge.parked_threshold_violated)
  assert_false(rep_edge.heartbeat_missed)
  assert_eq(rep_edge.hung_workers.length(), 0)
  assert_false(rep_edge.stalled)

  // 5. SRC-058: Muninn btrfs meta_pct=89 with high unalloc=3000 GiB is OK; with unalloc=40 GiB is DENIED
  let gpol = default_muninn_git_disk_policy("/home/hoskinson/sherlock/target")
  let base_req : ResourceAdmissionRequest = {
    is_heavy_operation: true,
    adding_worktree: false,
    current_worktree_count: 5,
    cargo_target_dir: Some("/home/hoskinson/sherlock/target"),
    is_git_job: false,
    git_args: [],
    git_no_lazy_fetch_env: true,
    wrapped_in_systemd_scope: true,
    scope_memory_max_gib: 8L,
    scope_tasks_max: 256,
  }
  let ok_btrfs = check_git_disk_admission(
    gpol,
    {
      stop_flag_present: false,
      free_gib: 3299L,
      unalloc_gib: 3291L,
      btrfs_meta_pct: 89,
      global_reserve_used_bytes: 0L,
    },
    base_req,
  )
  assert_true(ok_btrfs.admitted)

  let bad_btrfs = check_git_disk_admission(
    gpol,
    {
      stop_flag_present: false,
      free_gib: 100L,
      unalloc_gib: 40L,
      btrfs_meta_pct: 89,
      global_reserve_used_bytes: 0L,
    },
    base_req,
  )
  assert_false(bad_btrfs.admitted)

  // 6. SRC-060 + SRC-062: Full oracle result feeds into verified receipt gate;
  //    wrong epoch, out-of-window time, and idempotent replay behave strictly
  let orc = verify_oracle_pins({
    cut_tree_sha: "tree-cut-944a",
    ruling_epoch: 605L,
    pins: [{ repo_name: "moriarty", pinned_commit: "c1", commit_exists_in_repo: true }],
    expected_modules: ["m1", "m2"],
    comparisons: [
      { module_name: "m1", compared: true, drifted: false, expected_digest: "d1", observed_digest: "d1" },
      { module_name: "m2", compared: true, drifted: false, expected_digest: "d2", observed_digest: "d2" },
    ],
  })
  assert_true(orc.receipt_ready)

  let octx : ReceiptGateContext = {
    gate_scope: "cut-m1:oracle",
    expected_tree_sha: orc.cut_tree_sha,
    expected_ruling_epoch: orc.ruling_epoch,
    window_start_ms: 1000L,
    window_end_ms: 5000L,
  }
  let orec : VerifiedReceiptInput = {
    receipt_id: "rec-orc-1",
    gate_scope: "cut-m1:oracle",
    job_id: "job-orc-1",
    job_exit_code: 0,
    tree_sha: orc.cut_tree_sha,
    ruling_epoch: orc.ruling_epoch,
    run_position: 1L,
    observed_at_ms: 2000L,
    verdict: VerdictGreen,
    runner_observed: true,
    runner_log_digest: "sha256:runner-orc",
    synthesized_dev_stamp: false,
    evidence_digest: orc.comparison_digest,
  }
  let adm = admit_verified_receipt(octx, ReceiptGateState::empty("cut-m1:oracle"), orec)
  assert_true(adm.admitted)
  assert_true(adm.gate_passes)
  // Identical replay at current position does not corrupt or conflict
  let idem = admit_verified_receipt(octx, adm.next_state, orec)
  assert_false(idem.admitted)
  assert_true(idem.gate_passes)
  assert_eq(idem.block_code, "IDEMPOTENT_REPLAY")
  // Wrong epoch & outside time window rejected as historical
  let bad_ep = admit_verified_receipt(octx, adm.next_state, { ..orec, ruling_epoch: 604L, run_position: 2L })
  assert_false(bad_ep.admitted)
  assert_true(bad_ep.historical_only)
  assert_eq(bad_ep.block_code, "WRONG_RULING_EPOCH_HISTORICAL")
  let bad_ts = admit_verified_receipt(octx, adm.next_state, { ..orec, observed_at_ms: 9999L, run_position: 2L })
  assert_false(bad_ts.admitted)
  assert_true(bad_ts.historical_only)
  assert_eq(bad_ts.block_code, "OUTSIDE_TIME_WINDOW_HISTORICAL")
}

