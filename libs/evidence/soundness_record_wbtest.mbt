///|
/// Comprehensive positive and negative control test suite for `Q11-24` & `Q11-25`
/// Append-Only Hash-Chained `SoundnessRecord` Ledger and Release Gate Blocker
/// (`libs/evidence/soundness_record_wbtest.mbt`).

///|
let sr_test_tree_1 : String = "1111111122222222333333334444444455555555"

///|
let sr_test_tree_2 : String = "aaaaaaaabbbbbbbbccccccccddddddddeeeeeeee"

///|
let sr_test_hex64 : String = "0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef"

///|
test "Q11-24 positive: append all 4 kinds (F, S, N, Q), verify chain, round-trip JSON, and check append-only history" {
  let l0 = SoundnessRecordLedger::empty()
  assert_true(l0.verify() is Ok(_))
  let l1 = match
    l0.append(
      entry_id="SR-001",
      kind=F,
      backend="lean",
      status=Open,
      reviewer_model_family="openai-gpt",
      summary="Falsification finding on proof audit rule",
      tree_oid=sr_test_tree_1,
      created_at="2026-12-19T12:00:00Z",
    ) {
    Ok(l) => l
    Err(e) => fail("append SR-001 failed: " + e.to_string())
  }
  let l2 = match
    l1.append(
      entry_id="SR-002",
      kind=S,
      backend="quint",
      status=Open,
      reviewer_model_family="anthropic-claude",
      summary="Statement boundary defect on invariant projection",
      tree_oid=sr_test_tree_1,
      created_at="2026-12-19T12:05:00Z",
    ) {
    Ok(l) => l
    Err(e) => fail("append SR-002 failed: " + e.to_string())
  }
  let l3 = match
    l2.append(
      entry_id="SR-003",
      kind=N,
      backend="moon_prove",
      status=Open,
      reviewer_model_family="google-gemini",
      summary="Non-vacuity witness check missing premise drop",
      tree_oid=sr_test_tree_2,
      created_at="2026-12-19T12:10:00Z",
    ) {
    Ok(l) => l
    Err(e) => fail("append SR-003 failed: " + e.to_string())
  }
  let l4 = match
    l3.append(
      entry_id="SR-004",
      kind=Q,
      backend="cbmc",
      status=Open,
      reviewer_model_family="xai-grok",
      summary="3 consecutive tool-errors on CBMC lane (Erratum E2)",
      tree_oid=sr_test_tree_2,
      created_at="2026-12-19T12:15:00Z",
    ) {
    Ok(l) => l
    Err(e) => fail("append SR-004 failed: " + e.to_string())
  }
  assert_true(verify_soundness_history_append_only(l0, l1) is Ok(_))
  assert_true(verify_soundness_history_append_only(l1, l4) is Ok(_))
  assert_true(verify_soundness_history_append_only(l4, l4) is Ok(_))
  // Canonical JSON round-trip & byte verification
  let raw_json = l4.to_canonical_json()
  let parsed = match parse_soundness_record_json(raw_json) {
    Ok(p) => p
    Err(e) => fail("parse_soundness_record_json failed: " + e.to_string())
  }
  assert_eq(parsed, l4)
  assert_true(parse_soundness_record_bytes(l4.to_canonical_bytes()) is Ok(_))
  // Append-only resolution closes SR-001 without mutating historical entry 0
  let l5 = match
    l4.append(
      entry_id="SR-005",
      kind=F,
      backend="lean",
      status=Resolved,
      resolves_entry_id="SR-001",
      reviewer_model_family="anthropic-claude",
      summary="Fixed proof audit rule and re-verified on clean tree",
      tree_oid=sr_test_tree_2,
      created_at="2026-12-19T12:30:00Z",
    ) {
    Ok(l) => l
    Err(e) => fail("append resolution SR-005 failed: " + e.to_string())
  }
  assert_true(verify_soundness_history_append_only(l4, l5) is Ok(_))
  let open_list = match open_soundness_faults(l5) {
    Ok(xs) => xs
    Err(e) => fail("open_soundness_faults failed: " + e.to_string())
  }
  assert_eq(open_list.length(), 3)
  assert_eq(open_list[0].entry_id, "SR-002")
  assert_eq(open_list[1].entry_id, "SR-003")
  assert_eq(open_list[2].entry_id, "SR-004")
}

///|
test "Q11-24 negative controls: reject unknown kind, missing reviewer family, zero tree OID, truncation, and historical rewrite" {
  // Unknown kind code rejected
  assert_true(SoundnessKind::parse("X") is Err(InvalidKind(_)))
  assert_true(SoundnessKind::parse("f") is Err(InvalidKind(_)))
  let l0 = SoundnessRecordLedger::empty()
  // Missing reviewer_model_family rejected
  assert_true(
    l0.append(
      entry_id="SR-BAD-1",
      kind=F,
      backend="lean",
      status=Open,
      reviewer_model_family="   ",
      summary="Missing family",
      tree_oid=sr_test_tree_1,
      created_at="2026-12-19T12:00:00Z",
    )
      is Err(MissingField("reviewer_model_family")),
  )
  // 40-zero and 64-zero placeholder tree OIDs rejected
  assert_true(
    l0.append(
      entry_id="SR-BAD-2",
      kind=F,
      backend="lean",
      status=Open,
      reviewer_model_family="openai-gpt",
      summary="Zero tree 40",
      tree_oid="0000000000000000000000000000000000000000",
      created_at="2026-12-19T12:00:00Z",
    )
      is Err(InvalidTreeOid(_)),
  )
  assert_true(
    l0.append(
      entry_id="SR-BAD-3",
      kind=F,
      backend="lean",
      status=Open,
      reviewer_model_family="openai-gpt",
      summary="Zero tree 64",
      tree_oid="0000000000000000000000000000000000000000000000000000000000000000",
      created_at="2026-12-19T12:00:00Z",
    )
      is Err(InvalidTreeOid(_)),
  )
  // Build valid 2-entry history
  let l1 = match
    l0.append(
      entry_id="SR-001",
      kind=F,
      backend="lean",
      status=Open,
      reviewer_model_family="openai-gpt",
      summary="Entry 1",
      tree_oid=sr_test_tree_1,
      created_at="2026-12-19T12:00:00Z",
    ) {
    Ok(l) => l
    Err(_) => fail("unexpected error")
  }
  let l2 = match
    l1.append(
      entry_id="SR-002",
      kind=Q,
      backend="cbmc",
      status=Open,
      reviewer_model_family="google-gemini",
      summary="Entry 2",
      tree_oid=sr_test_tree_1,
      created_at="2026-12-19T12:05:00Z",
    ) {
    Ok(l) => l
    Err(_) => fail("unexpected error")
  }
  // Truncation / deletion rejected
  assert_true(
    verify_soundness_history_append_only(l2, l1) is Err(HistoryTruncated(..)),
  )
  // Historical entry rewritten (even with validly recomputed hashes!) rejected by append-only check
  let forged_l1 = match
    l0.append(
      entry_id="SR-001",
      kind=F,
      backend="lean",
      status=Open,
      reviewer_model_family="openai-gpt",
      summary="REWRITTEN HISTORY",
      tree_oid=sr_test_tree_1,
      created_at="2026-12-19T12:00:00Z",
    ) {
    Ok(l) => l
    Err(_) => fail("unexpected error")
  }
  let forged_l2 = match
    forged_l1.append(
      entry_id="SR-002",
      kind=Q,
      backend="cbmc",
      status=Open,
      reviewer_model_family="google-gemini",
      summary="Entry 2",
      tree_oid=sr_test_tree_1,
      created_at="2026-12-19T12:05:00Z",
    ) {
    Ok(l) => l
    Err(_) => fail("unexpected error")
  }
  assert_true(
    verify_soundness_history_append_only(l2, forged_l2)
      is Err(HistoryMutated(..)),
  )
  // Tampered JSON digest rejected by parse_soundness_record_json
  let tampered_json = l2
    .to_canonical_json()
    .replace(old="Entry 1", new="Entry X")
  assert_true(
    parse_soundness_record_json(tampered_json) is Err(EntryDigestMismatch(..)),
  )
  // Unknown kind in raw JSON rejected
  let bad_kind_json = l1
    .to_canonical_json()
    .replace(old="\"kind\":\"F\"", new="\"kind\":\"Z\"")
  assert_true(parse_soundness_record_json(bad_kind_json) is Err(InvalidKind(_)))
}

///|
test "Q11-25 acceptance and negative control: block release Gate on used Backend open fault, allow when fault is only on unused Backend, and issue verified ReceiptV2" {
  let l0 = SoundnessRecordLedger::empty()
  let l1 = match
    l0.append(
      entry_id="SR-CBMC-1",
      kind=Q,
      backend="cbmc",
      status=Open,
      reviewer_model_family="openai-gpt",
      summary="Open soundness fault in CBMC backend",
      tree_oid=sr_test_tree_1,
      created_at="2026-12-19T13:00:00Z",
    ) {
    Ok(l) => l
    Err(e) => fail("append failed: " + e.to_string())
  }
  // Acceptance (Q11-25): release target uses ["lean", "cbmc"] -> MUST BLOCK (failed)
  let blocked = check_release_gate_soundness(l1, ["lean", "cbmc"])
  assert_false(blocked.allowed)
  assert_eq(blocked.verdict, Failed)
  assert_eq(blocked.blocking_faults.length(), 1)
  assert_eq(blocked.blocking_faults[0].entry_id, "SR-CBMC-1")
  assert_eq(blocked.unused_backend_open_faults.length(), 0)

  // Negative control (Q11-25): release target uses ["lean", "moon_prove"] -> unused cbmc fault MUST NOT BLOCK
  let allowed = check_release_gate_soundness(l1, ["lean", "moon_prove"])
  assert_true(allowed.allowed)
  assert_eq(allowed.verdict, Passed)
  assert_eq(allowed.blocking_faults.length(), 0)
  assert_eq(allowed.unused_backend_open_faults.length(), 1)
  assert_eq(allowed.unused_backend_open_faults[0].entry_id, "SR-CBMC-1")

  // Closing SR-CBMC-1 via append-only Resolved entry unblocks ["lean", "cbmc"]
  let l2 = match
    l1.append(
      entry_id="SR-CBMC-2",
      kind=Q,
      backend="cbmc",
      status=Resolved,
      resolves_entry_id="SR-CBMC-1",
      reviewer_model_family="anthropic-claude",
      summary="CBMC soundness issue patched and re-audited",
      tree_oid=sr_test_tree_2,
      created_at="2026-12-19T13:30:00Z",
    ) {
    Ok(l) => l
    Err(e) => fail("resolve failed: " + e.to_string())
  }
  let unblocked = check_release_gate_soundness(l2, ["lean", "cbmc"])
  assert_true(unblocked.allowed)
  assert_eq(unblocked.verdict, Passed)

  // ReceiptV2 integration: verify typed x-* extension slots decode via parse_receipt_v2_json
  let rec = match
    issue_soundness_check_receipt_v2(
      l1,
      ["lean", "cbmc"],
      tree=sr_test_tree_1,
      dirty_count=0,
      row="Q11_25",
      checker_digest=sr_test_hex64,
      toolchain_digest="tc:sha256:" + sr_test_hex64,
      issuer={ id: "mars-ci", role: BackendLane },
      provenance={
        started_at: "2026-12-19T13:01:00Z",
        finished_at: "2026-12-19T13:01:01Z",
        exit_code: 1,
        tool: "mars1",
        command: ["mars1", "check-soundness-record"],
        host: "tyr",
      },
    ) {
    Ok(r) => r
    Err(e) =>
      fail(
        "issue_soundness_check_receipt_v2 failed: " + @debug.to_string(e),
      )
  }
  assert_eq(rec.result(), Failed)
  let decoded = match parse_receipt_v2_json(rec.to_canonical_json()) {
    Ok(r) => r
    Err(e) => fail("parse_receipt_v2_json failed: " + @debug.to_string(e))
  }
  assert_eq(decoded.receipt_sha256(), rec.receipt_sha256())
  assert_eq(decoded.result(), Failed)
  // Zero placeholder tree OID rejected on receipt emission
  assert_true(
    issue_soundness_check_receipt_v2(
      l1,
      ["lean"],
      tree="0000000000000000000000000000000000000000",
      dirty_count=0,
      row="Q11_25",
      checker_digest=sr_test_hex64,
      toolchain_digest="tc:sha256:" + sr_test_hex64,
      issuer={ id: "mars-ci", role: BackendLane },
      provenance={
        started_at: "2026-12-19T13:01:00Z",
        finished_at: "2026-12-19T13:01:01Z",
        exit_code: 0,
        tool: "mars1",
        command: ["mars1", "check-soundness-record"],
        host: "tyr",
      },
    )
      is Err(InvalidFieldValue(..)),
  )
}

///|
test "W3-05: anchored SoundnessRecord release gate rejects omitted history, shorter prefix rollback, and replacement chain, and accepts appended resolution" {
  let l0 = SoundnessRecordLedger::empty()
  let l_open = match
    l0.append(
      entry_id="SR-LEAN-1",
      kind=Q,
      backend="lean",
      status=Open,
      reviewer_model_family="openai-gpt",
      summary="Open Lean kernel fault",
      tree_oid=sr_test_tree_1,
      created_at="2026-12-19T12:00:00Z",
    ) {
    Ok(l) => l
    Err(e) => fail(e.to_string())
  }
  // (a) Omitted ledger or omitted prior rejected fail-closed
  let r_no_both = check_release_gate_soundness_anchored(
    prior=None,
    next=None,
    used_backends=["lean"],
  )
  assert_false(r_no_both.allowed)
  assert_true(
    r_no_both.error_detail.contains("Q11-24/25[missing-soundness-history]"),
  )
  let r_no_prior = check_release_gate_soundness_anchored(
    prior=None,
    next=Some(l0),
    used_backends=["lean"],
  )
  assert_false(r_no_prior.allowed)
  assert_true(
    r_no_prior.error_detail.contains("Q11-24/25[missing-soundness-history]"),
  )

  // (b) Valid shorter prefix (rollback/truncation to empty l0 after opening fault l_open) rejected!
  let r_rollback = check_release_gate_soundness_anchored(
    prior=Some(l_open),
    next=Some(l0),
    used_backends=["lean"],
  )
  assert_false(r_rollback.allowed)
  assert_true(r_rollback.error_detail.contains("soundness-history-truncated"))

  // (c) Replacement chain (same length 1, different entry on unused backend) rejected!
  let l_replace = match
    l0.append(
      entry_id="SR-UNUSED-1",
      kind=N,
      backend="quint",
      status=Open,
      reviewer_model_family="google-gemini",
      summary="Replacement chain hiding lean fault",
      tree_oid=sr_test_tree_1,
      created_at="2026-12-19T12:05:00Z",
    ) {
    Ok(l) => l
    Err(e) => fail(e.to_string())
  }
  let r_replace = check_release_gate_soundness_anchored(
    prior=Some(l_open),
    next=Some(l_replace),
    used_backends=["lean"],
  )
  assert_false(r_replace.allowed)
  assert_true(r_replace.error_detail.contains("soundness-history-mutated"))

  // (d) Legitimate appended resolution entry -> accepted!
  let l_resolved = match
    l_open.append(
      entry_id="SR-LEAN-1-RES",
      kind=Q,
      backend="lean",
      status=Resolved,
      resolves_entry_id="SR-LEAN-1",
      reviewer_model_family="anthropic-claude",
      summary="Verified fix and closed fault",
      tree_oid=sr_test_tree_2,
      created_at="2026-12-19T13:00:00Z",
    ) {
    Ok(l) => l
    Err(e) => fail(e.to_string())
  }
  let r_ok = check_release_gate_soundness_anchored(
    prior=Some(l_open),
    next=Some(l_resolved),
    used_backends=["lean"],
  )
  assert_true(r_ok.allowed)
  assert_eq(r_ok.verdict, Passed)
  assert_true(r_ok.blocking_faults.is_empty())
}
