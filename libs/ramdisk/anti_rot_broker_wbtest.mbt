///|
/// Exhaustive Whitebox Tests for Anti-Rot Enforcement Broker, HMAC-SHA-256 Freshness Leases,
/// and Managed CLI Adapters (`SRC-028`–`SRC-037`).

///|
fn wb_str_contains(haystack : String, needle : String) -> Bool {
  if needle.length() == 0 {
    return true
  }
  let h = haystack.to_array()
  let n = needle.to_array()
  if n.length() > h.length() {
    return false
  }
  for i = 0; i <= h.length() - n.length(); i = i + 1 {
    let mut matched = true
    for j = 0; j < n.length(); j = j + 1 {
      if h[i + j] != n[j] {
        matched = false
        break
      }
    }
    if matched {
      return true
    }
  }
  false
}

///|
fn wb_setup_fresh_session(
  seed : String,
  cfg? : BrokerConfig = BrokerConfig::default(),
  issued_ms? : Int64 = 10_000L,
  issued_turns? : Int64 = 0L,
  issued_tokens? : Int64 = 0L,
) -> (LeaseBroker, FreshnessLease) {
  let broker = LeaseBroker::new(config=cfg, entropy_seed=seed)
  let _ = broker.set_workspace_authority("ws-1", 1L, "pin-digest-v1").unwrap()
  let _ = broker.register_session(
    "sess-1",
    "launch-1",
    "ws-1",
    "cell-08",
    "scope-alpha",
    claude_code_capabilities(),
    os_uid=1000,
  ).unwrap()
  let delivery = broker.begin_recall_delivery(
    "sess-1",
    "scope-alpha",
    0L,
    1L,
    "pin-digest-v1",
    "packet-digest-v1",
  ).unwrap()
  let lease = broker.complete_recall_delivery_and_issue_lease(
    delivery.delivery_id,
    issued_ms,
    issued_turns,
    issued_tokens,
  ).unwrap()
  (broker, lease)
}

///|
test "src028_enforcement_mode_capabilities_all_adapters" {
  // Claude Code: full lifecycle + mediated prompt/tool dispatch -> Enforced.
  let claude_caps = claude_code_capabilities()
  assert_eq(evaluate_enforcement_mode(claude_caps), EnforcementMode::Enforced)

  // Codex CLI: stock without broker hosted-tool coverage -> Advisory with exact guarantee.
  let codex_stock = codex_cli_capabilities()
  assert_eq(
    evaluate_enforcement_mode(codex_stock),
    EnforcementMode::Advisory(["unmanaged_hosted_or_background_tools"]),
  )
  // Codex CLI with broker boundary covering hosted tools -> Enforced.
  let codex_covered = codex_cli_capabilities(broker_covers_hosted_tools=true)
  assert_eq(evaluate_enforcement_mode(codex_covered), EnforcementMode::Enforced)

  // Antigravity CLI: stock lacks native pre-compaction hook -> Advisory with exact guarantee.
  let agy_stock = antigravity_cli_capabilities()
  assert_eq(
    evaluate_enforcement_mode(agy_stock),
    EnforcementMode::Advisory(["missing_pre_compact_boundary"]),
  )
  // Antigravity CLI paired with compensating managed broker boundary -> Enforced.
  let agy_managed = antigravity_cli_capabilities(
    with_compensating_broker_boundary=true,
  )
  assert_eq(evaluate_enforcement_mode(agy_managed), EnforcementMode::Enforced)

  // Verify broker denies protected operations on stock Antigravity session in Advisory mode.
  let broker = LeaseBroker::new(entropy_seed="src028-agy")
  let st = broker.register_session(
    "agy-sess",
    "launch-agy",
    "ws-1",
    "cell-08",
    "scope-a",
    agy_stock,
    os_uid=1000,
  ).unwrap()
  assert_eq(
    st.enforcement_mode,
    EnforcementMode::Advisory(["missing_pre_compact_boundary"]),
  )
  match
    broker.begin_recall_delivery(
      "agy-sess",
      "scope-a",
      0L,
      1L,
      "pin-1",
      "pkt-1",
    ) {
    Ok(_) => abort("advisory session must not receive an enforced lease")
    Err(d) => {
      assert_eq(
        d.reason,
        RecallReason::AdvisoryModeOnly(["missing_pre_compact_boundary"]),
      )
      assert_eq(d.missing_guarantees, ["missing_pre_compact_boundary"])
    }
  }
  match
    broker.admit_user_prompt(
      "agy-sess",
      None,
      Some("scope-a"),
      Some(1000L),
      Some(10L),
      Some(1L),
    ) {
    PromptAdmission::Admitted(_) =>
      abort("advisory session must not admit protected prompt")
    PromptAdmission::Denied(d) =>
      assert_eq(
        d.reason,
        RecallReason::AdvisoryModeOnly(["missing_pre_compact_boundary"]),
      )
  }
  match
    broker.admit_protected_tool_dispatch(
      "d-agy",
      "op-agy",
      "agy-sess",
      "edit_file",
      None,
      Some(1000L),
      Some(0L),
      Some(0L),
      Some("scope-a"),
      Some(1L),
    ) {
    ToolDispatchAdmission::Admitted(_) =>
      abort("advisory session must not admit protected tool dispatch")
    ToolDispatchAdmission::Denied(d) =>
      assert_eq(
        d.reason,
        RecallReason::AdvisoryModeOnly(["missing_pre_compact_boundary"]),
      )
  }

  // Unauthenticated launch + unmediated prompt/tool dispatch reports all missing guarantees.
  let broken_caps : AdapterCapabilities = {
    adapter_kind: AdapterKind::ClaudeCode,
    adapter_name: "Broken",
    governs_prompt_dispatch: false,
    governs_tool_dispatch: false,
    has_unmanaged_tool_surface: false,
    observes_session_start: false,
    has_pre_compact_boundary: false,
    pre_compact_can_veto: false,
    observes_post_compact: false,
    observes_stop: false,
    observes_session_close: false,
    has_compensating_broker_boundary: false,
    trusted_launch_identity: false,
    supported_native_events: [],
  }
  assert_eq(
    evaluate_enforcement_mode(broken_caps),
    EnforcementMode::Advisory([
      "unauthenticated_launch_identity", "unmediated_prompt_dispatch", "unmediated_tool_dispatch",
      "missing_session_start_lifecycle", "missing_pre_compact_boundary",
    ]),
  )
}

///|
test "src029_precompact_normal_and_failed_commit_and_epoch_saturation" {
  // Normal PreCompact: revokes lease FIRST, advances epoch, commits checkpoint, keeps fence.
  let (broker, old_lease) = wb_setup_fresh_session("src029-normal")
  assert_true(
    broker.verify_freshness(
      old_lease,
      Some(10_500L),
      Some(0L),
      Some(0L),
      Some("scope-alpha"),
      Some(1L),
    )
    is Ok(_),
  )

  let pre = broker.handle_pre_compact(
    "sess-1",
    "ev-pre-1",
    true,
    cycle_id="cyc-1",
    event_seq=10L,
  ).unwrap()
  assert_true(pre.lease_revoked_first)
  assert_eq(pre.compaction_epoch, 1L)
  assert_false(pre.epoch_saturated)
  assert_true(pre.checkpoint_acknowledged)
  assert_eq(pre.checkpoint_status, CheckpointStatus::Committed(1L))
  assert_true(pre.fence_retained)

  // Old lease MUST fail immediately after PreCompact.
  match
    broker.verify_freshness(
      old_lease,
      Some(10_600L),
      Some(0L),
      Some(0L),
      Some("scope-alpha"),
      Some(1L),
    ) {
    Ok(_) => abort("old lease must fail after PreCompact")
    Err(d) => assert_eq(d.reason, RecallReason::CompactionEpochStale)
  }

  // Correlated PostCompact keeps epoch=1 and keeps fence.
  let post = broker.handle_post_compact(
    "sess-1",
    "ev-post-1",
    cycle_id="cyc-1",
    event_seq=11L,
  ).unwrap()
  assert_true(post.correlated_with_pre_compact)
  assert_eq(post.compaction_epoch, 1L)
  assert_true(post.fence_retained)

  // Failed PreCompact commit: revokes lease, advances epoch, records missing checkpoint, retains fence.
  let (broker2, old_lease2) = wb_setup_fresh_session("src029-fail")
  let pre_fail = broker2.handle_pre_compact(
    "sess-1",
    "ev-pre-fail",
    false,
    checkpoint_error="enospc_ssd_fsync_failed",
  ).unwrap()
  assert_true(pre_fail.lease_revoked_first)
  assert_eq(pre_fail.compaction_epoch, 1L)
  assert_false(pre_fail.checkpoint_acknowledged)
  assert_true(pre_fail.fence_retained)
  assert_eq(
    pre_fail.checkpoint_status,
    CheckpointStatus::MissingPreCompact(1L, "enospc_ssd_fsync_failed"),
  )
  assert_true(
    broker2.verify_freshness(
      old_lease2,
      Some(10_500L),
      Some(0L),
      Some(0L),
      Some("scope-alpha"),
      Some(1L),
    )
    is Err(_),
  )

  // Uncorrelated PostCompact without PreCompact fences conservatively and advances epoch.
  let (broker3, old_lease3) = wb_setup_fresh_session("src029-uncorr")
  let uncorr = broker3.handle_post_compact("sess-1", "ev-post-stray").unwrap()
  assert_false(uncorr.correlated_with_pre_compact)
  assert_eq(uncorr.compaction_epoch, 1L)
  assert_true(uncorr.fence_retained)
  assert_true(
    broker3.verify_freshness(
      old_lease3,
      Some(10_500L),
      Some(0L),
      Some(0L),
      Some("scope-alpha"),
      Some(1L),
    )
    is Err(_),
  )

  // Compaction epoch saturation at configured limit.
  let sat_cfg : BrokerConfig = {
    ..BrokerConfig::default(),
    max_compaction_epoch: 1L,
  }
  let (broker4, _) = wb_setup_fresh_session("src029-sat", cfg=sat_cfg)
  let p1 = broker4.handle_pre_compact("sess-1", "ev-1", true).unwrap()
  assert_eq(p1.compaction_epoch, 1L)
  assert_false(p1.epoch_saturated)
  let p2 = broker4.handle_pre_compact("sess-1", "ev-2", true).unwrap()
  assert_eq(p2.compaction_epoch, 1L)
  assert_true(p2.epoch_saturated)
  match
    broker4.begin_recall_delivery(
      "sess-1",
      "scope-alpha",
      1L,
      1L,
      "pin-digest-v1",
      "pkt-2",
    ) {
    Ok(_) => abort("saturated compaction epoch must refuse new lease")
    Err(d) => assert_eq(d.reason, RecallReason::CompactionEpochSaturated)
  }
}

///|
test "src030_session_start_matrix_deterministic_preview_and_fork" {
  let reasons : Array[SessionStartReason] = [
    SessionStartReason::Startup,
    SessionStartReason::Resume,
    SessionStartReason::Clear,
    SessionStartReason::Compact,
    SessionStartReason::Fork,
  ]
  for i = 0; i < reasons.length(); i = i + 1 {
    let reason = reasons[i]
    let (broker, old_lease) = wb_setup_fresh_session(
      "src030-matrix-" + i.to_string(),
    )
    let out = broker.handle_session_start(
      "sess-1",
      "ev-start-" + i.to_string(),
      reason,
      event_seq=1L,
    ).unwrap()
    assert_true(out.old_lease_fenced)
    assert_false(out.lease_granted)
    assert_eq(out.recall_command, CANONICAL_RECALL_COMMAND)
    assert_true(wb_str_contains(out.deterministic_preview, reason.label()))
    assert_true(
      wb_str_contains(out.deterministic_preview, "\"lease_granted\":false"),
    )
    // Old lease MUST be denied after every SessionStart reason.
    assert_true(
      broker.verify_freshness(
        old_lease,
        Some(10_500L),
        Some(0L),
        Some(0L),
        Some("scope-alpha"),
        Some(1L),
      )
      is Err(_),
    )
  }

  // Deterministic preview: two independent brokers with identical authority emit identical preview bytes.
  let (b1, _) = wb_setup_fresh_session("src030-det-1")
  let (b2, _) = wb_setup_fresh_session("src030-det-2")
  let p1 = b1.handle_session_start(
    "sess-1",
    "ev-det",
    SessionStartReason::Compact,
  ).unwrap()
  let p2 = b2.handle_session_start(
    "sess-1",
    "ev-det",
    SessionStartReason::Compact,
  ).unwrap()
  assert_eq(p1.deterministic_preview, p2.deterministic_preview)

  // Independently registered fork does not inherit parent lease and requires its own recall.
  let (broker_f, parent_lease) = wb_setup_fresh_session("src030-fork")
  let fork_out = broker_f.register_fork_session(
    "sess-1",
    "sess-fork-1",
    "launch-fork-1",
    "ev-fork-1",
    claude_code_capabilities(),
    os_uid=1000,
  ).unwrap()
  assert_eq(fork_out.reason, SessionStartReason::Fork)
  assert_false(fork_out.lease_granted)
  assert_true(fork_out.old_lease_fenced)
  match
    broker_f.admit_protected_tool_dispatch(
      "d-fork",
      "op-fork",
      "sess-fork-1",
      "write_file",
      Some(parent_lease),
      Some(10_500L),
      Some(0L),
      Some(0L),
      Some("scope-alpha"),
      Some(1L),
    ) {
    ToolDispatchAdmission::Admitted(_) =>
      abort("forked session must not accept parent lease")
    ToolDispatchAdmission::Denied(d) =>
      assert_eq(d.reason, RecallReason::LeaseFieldMismatch("session_id"))
  }
}

///|
test "src030_duplicate_and_late_lifecycle_events_never_reopen_expired_epoch" {
  let (broker, lease_e0) = wb_setup_fresh_session("src030-dedup")

  // Adapter A delivers PreCompact seq=10, moving epoch 0 -> 1.
  let pre1 = broker.handle_pre_compact(
    "sess-1",
    "ev-pc-10",
    true,
    cycle_id="cyc-10",
    event_seq=10L,
  ).unwrap()
  assert_false(pre1.deduplicated)
  assert_eq(pre1.compaction_epoch, 1L)

  // Adapter B delivers the EXACT same event_id -> deduplicated single transition (epoch stays 1).
  let pre1_dup = broker.handle_pre_compact(
    "sess-1",
    "ev-pc-10",
    true,
    cycle_id="cyc-10",
    event_seq=10L,
  ).unwrap()
  assert_true(pre1_dup.deduplicated)
  assert_eq(pre1_dup.compaction_epoch, 1L)

  // Correlated SessionStart(Compact) seq=11 keeps epoch=1, then duplicate delivery is deduplicated.
  let ss1 = broker.handle_session_start(
    "sess-1",
    "ev-ss-11",
    SessionStartReason::Compact,
    cycle_id="cyc-10",
    event_seq=11L,
  ).unwrap()
  assert_false(ss1.deduplicated)
  assert_eq(ss1.compaction_epoch, 1L)
  assert_false(ss1.lease_granted)

  let ss1_dup = broker.handle_session_start(
    "sess-1",
    "ev-ss-11",
    SessionStartReason::Compact,
    cycle_id="cyc-10",
    event_seq=11L,
  ).unwrap()
  assert_true(ss1_dup.deduplicated)
  assert_eq(ss1_dup.compaction_epoch, 1L)

  // Recall issues a fresh epoch-1 lease via explicit begin_recall_delivery + delivery_id.
  let del_e1 = broker.begin_recall_delivery(
    "sess-1",
    "scope-alpha",
    1L,
    1L,
    "pin-digest-v1",
    "packet-e1",
  ).unwrap()
  let lease_e1 = broker.complete_recall_and_issue_lease(
    "sess-1",
    "scope-alpha",
    1L,
    "pin-digest-v1",
    "packet-e1",
    20_000L,
    0L,
    0L,
    delivery_id=Some(del_e1.delivery_id),
  ).unwrap()
  assert_eq(lease_e1.payload.compaction_epoch, 1L)

  // Late older SessionStart event (seq=3 < last_event_seq=11) arrives from slow adapter:
  // MUST be ignored, NEVER reopen epoch 0, and NEVER invalidate epoch-1 freshness or accept epoch-0 lease.
  let late_ss = broker.handle_session_start(
    "sess-1",
    "ev-late-3",
    SessionStartReason::Startup,
    event_seq=3L,
  ).unwrap()
  assert_true(late_ss.ignored_late_event)
  assert_eq(late_ss.compaction_epoch, 1L)
  assert_false(late_ss.lease_granted)

  // Late older PreCompact event (seq=4 < 11) is also ignored without reopening or regressing epoch.
  let late_pc = broker.handle_pre_compact(
    "sess-1",
    "ev-late-pc-4",
    true,
    event_seq=4L,
  ).unwrap()
  assert_true(late_pc.ignored_late_event)
  assert_eq(late_pc.compaction_epoch, 1L)

  // Epoch-0 lease stays permanently dead; Epoch-1 lease remains valid.
  match
    broker.verify_freshness(
      lease_e0,
      Some(20_500L),
      Some(0L),
      Some(0L),
      Some("scope-alpha"),
      Some(1L),
    ) {
    Ok(_) => abort("expired epoch-0 lease must never reopen")
    Err(d) => assert_eq(d.reason, RecallReason::CompactionEpochStale)
  }
  assert_true(
    broker.verify_freshness(
      lease_e1,
      Some(20_500L),
      Some(0L),
      Some(0L),
      Some("scope-alpha"),
      Some(1L),
    )
    is Ok(_),
  )
}

///|
test "src031_tamper_every_payload_field_replay_cross_scope_and_restart" {
  let (broker, lease) = wb_setup_fresh_session("src031-tamper")
  let p = lease.payload

  // Every single one of the 14 canonical fields + signature must fail verification when tampered.
  let tampered_leases : Array[FreshnessLease] = [
    { payload: { ..p, broker_instance_id: p.broker_instance_id + "x" }, signature_hex: lease.signature_hex },
    { payload: { ..p, launch_id: "launch-evil" }, signature_hex: lease.signature_hex },
    { payload: { ..p, workspace_id: "ws-evil" }, signature_hex: lease.signature_hex },
    { payload: { ..p, cell_id: "cell-99" }, signature_hex: lease.signature_hex },
    { payload: { ..p, session_id: "sess-evil" }, signature_hex: lease.signature_hex },
    { payload: { ..p, authenticated_scope: "scope-evil" }, signature_hex: lease.signature_hex },
    { payload: { ..p, compaction_epoch: p.compaction_epoch + 1L }, signature_hex: lease.signature_hex },
    { payload: { ..p, authority_view_rev: p.authority_view_rev + 1L }, signature_hex: lease.signature_hex },
    { payload: { ..p, pin_digest: "pin-tampered" }, signature_hex: lease.signature_hex },
    { payload: { ..p, packet_digest: "packet-tampered" }, signature_hex: lease.signature_hex },
    { payload: { ..p, policy_version: "evil-policy-v9" }, signature_hex: lease.signature_hex },
    { payload: { ..p, issued_boottime_ms: p.issued_boottime_ms + 1L }, signature_hex: lease.signature_hex },
    { payload: { ..p, issued_turns: p.issued_turns + 1L }, signature_hex: lease.signature_hex },
    { payload: { ..p, issued_tokens: p.issued_tokens + 1L }, signature_hex: lease.signature_hex },
    { payload: p, signature_hex: sha256_hex("forged-signature") },
  ]
  for bad in tampered_leases {
    match
      broker.verify_freshness(
        bad,
        Some(10_500L),
        Some(0L),
        Some(0L),
        Some("scope-alpha"),
        Some(1L),
      ) {
      Ok(_) => abort("tampered lease MUST be denied")
      Err(d) =>
        assert_true(
          d.reason == RecallReason::LeaseSignatureInvalid ||
          d.reason == RecallReason::BrokerRestarted,
        )
    }
  }

  // Legitimate active lease is STILL healthy (tamper attempts must not DoS healthy session).
  assert_true(
    broker.verify_freshness(
      lease,
      Some(10_500L),
      Some(0L),
      Some(0L),
      Some("scope-alpha"),
      Some(1L),
    )
    is Ok(_),
  )

  // Length-prefixed canonical tuple resists delimiter smuggling.
  let tuple_a : LeasePayload = { ..p, workspace_id: "a\nb", cell_id: "c" }
  let tuple_b : LeasePayload = { ..p, workspace_id: "a", cell_id: "b\nc" }
  assert_true(tuple_a.canonical_tuple() != tuple_b.canonical_tuple())

  // Superseded lease replay within the same epoch is rejected.
  let del_v2 = broker.begin_recall_delivery(
    "sess-1",
    "scope-alpha",
    0L,
    1L,
    "pin-digest-v1",
    "packet-digest-v2",
  ).unwrap()
  let lease_v2 = broker.complete_recall_and_issue_lease(
    "sess-1",
    "scope-alpha",
    1L,
    "pin-digest-v1",
    "packet-digest-v2",
    11_000L,
    0L,
    0L,
    delivery_id=Some(del_v2.delivery_id),
  ).unwrap()
  match
    broker.verify_freshness(
      lease,
      Some(11_100L),
      Some(0L),
      Some(0L),
      Some("scope-alpha"),
      Some(1L),
    ) {
    Ok(_) => abort("superseded lease must be rejected")
    Err(d) => assert_eq(d.reason, RecallReason::NoActiveLease)
  }
  assert_true(
    broker.verify_freshness(
      lease_v2,
      Some(11_100L),
      Some(0L),
      Some(0L),
      Some("scope-alpha"),
      Some(1L),
    )
    is Ok(_),
  )

  // Cross-scope replay fails and fences session.
  match
    broker.verify_freshness(
      lease_v2,
      Some(11_200L),
      Some(0L),
      Some(0L),
      Some("scope-other"),
      Some(1L),
    ) {
    Ok(_) => abort("cross-scope replay must be denied")
    Err(d) => assert_eq(d.reason, RecallReason::ScopeChanged)
  }

  // Broker restart generates new broker_instance_id and signing_key; rejects pre-restart lease.
  let (b_pre, pre_lease) = wb_setup_fresh_session("src031-restart")
  let b_post = b_pre.restart(entropy_seed="after-restart")
  assert_true(b_pre.broker_instance_id() != b_post.broker_instance_id())
  assert_true(b_pre.signing_key != b_post.signing_key)
  match
    b_post.verify_freshness(
      pre_lease,
      Some(10_500L),
      Some(0L),
      Some(0L),
      Some("scope-alpha"),
      Some(1L),
    ) {
    Ok(_) => abort("pre-restart lease must be rejected by restarted broker")
    Err(d) => assert_eq(d.reason, RecallReason::BrokerRestarted)
  }
  // Even patching broker_instance_id fails HMAC because signing_key rotated on restart.
  let patched : FreshnessLease = {
    payload: {
      ..pre_lease.payload,
      broker_instance_id: b_post.broker_instance_id(),
    },
    signature_hex: pre_lease.signature_hex,
  }
  match
    b_post.verify_freshness(
      patched,
      Some(10_500L),
      Some(0L),
      Some(0L),
      Some("scope-alpha"),
      Some(1L),
    ) {
    Ok(_) => abort("forged post-restart lease must fail HMAC")
    Err(d) => assert_eq(d.reason, RecallReason::LeaseSignatureInvalid)
  }
}

///|
test "src031_private_signing_key_and_signature_never_rendered" {
  let (broker, lease) = wb_setup_fresh_session("src031-secret-hygiene")
  let secret_key = broker.signing_key
  let raw_sig = lease.signature_hex
  assert_true(secret_key.length() >= 32)
  assert_true(raw_sig.length() == 64)
  assert_false(wb_str_contains(broker.broker_instance_id(), secret_key))

  let status = broker.status_json()
  assert_false(wb_str_contains(status, secret_key))
  assert_false(wb_str_contains(status, raw_sig))

  let sess_status = broker.session_status_json("sess-1").unwrap()
  assert_false(wb_str_contains(sess_status, secret_key))
  assert_false(wb_str_contains(sess_status, raw_sig))

  let redacted = lease.redacted_summary()
  assert_false(wb_str_contains(redacted, secret_key))
  assert_false(wb_str_contains(redacted, raw_sig))
  assert_true(wb_str_contains(redacted, "[REDACTED]"))

  let ss = broker.handle_session_start(
    "sess-1",
    "ev-hygiene",
    SessionStartReason::Resume,
  ).unwrap()
  assert_false(wb_str_contains(ss.deterministic_preview, secret_key))
  assert_false(wb_str_contains(ss.deterministic_preview, raw_sig))

  match
    broker.verify_freshness(
      lease,
      Some(10_500L),
      Some(0L),
      Some(0L),
      Some("scope-alpha"),
      Some(1L),
    ) {
    Ok(_) => abort("lease should be fenced after SessionStart")
    Err(d) => {
      let dj = d.to_json()
      assert_false(wb_str_contains(d.message, secret_key))
      assert_false(wb_str_contains(d.message, raw_sig))
      assert_false(wb_str_contains(dj, secret_key))
      assert_false(wb_str_contains(dj, raw_sig))
    }
  }
}

///|
test "src031_mid_recall_authority_change_refuses_lease_and_requires_recall_again" {
  let broker = LeaseBroker::new(entropy_seed="src031-mid-recall")
  let _ = broker.set_workspace_authority("ws-1", 5L, "pin-v5").unwrap()
  let _ = broker.register_session(
    "sess-1",
    "launch-1",
    "ws-1",
    "cell-08",
    "scope-alpha",
    claude_code_capabilities(),
    os_uid=1000,
  ).unwrap()

  // Recall delivery begins at rev 5, then authority advances from rev 5 -> rev 6 mid-flight.
  let del_v5 = broker.begin_recall_delivery(
    "sess-1",
    "scope-alpha",
    0L,
    5L,
    "pin-v5",
    "packet-v5",
  ).unwrap()
  let next_rev = broker.advance_authority_rev("ws-1", new_pin_digest="pin-v6").unwrap()
  assert_eq(next_rev, 6L)

  // Stale delivery at rev 5 MUST be refused and require recall again.
  match
    broker.complete_recall_and_issue_lease(
      "sess-1",
      "scope-alpha",
      5L,
      "pin-v5",
      "packet-v5",
      10_000L,
      0L,
      0L,
      delivery_id=Some(del_v5.delivery_id),
    ) {
    Ok(_) => abort("stale mid-recall delivery must not receive a lease")
    Err(d) => {
      assert_eq(d.reason, RecallReason::AuthorityRevisionChanged)
      assert_eq(d.recall_command, CANONICAL_RECALL_COMMAND)
      assert_true(d.recovery_available)
    }
  }

  // Fresh recall at rev 6 succeeds and verifies cleanly.
  let del_v6 = broker.begin_recall_delivery(
    "sess-1",
    "scope-alpha",
    0L,
    6L,
    "pin-v6",
    "packet-v6",
  ).unwrap()
  let lease = broker.complete_recall_and_issue_lease(
    "sess-1",
    "scope-alpha",
    6L,
    "pin-v6",
    "packet-v6",
    10_100L,
    0L,
    0L,
    delivery_id=Some(del_v6.delivery_id),
  ).unwrap()
  assert_eq(lease.payload.authority_view_rev, 6L)
  assert_true(
    broker.verify_freshness(
      lease,
      Some(10_200L),
      Some(0L),
      Some(0L),
      Some("scope-alpha"),
      Some(6L),
    )
    is Ok(_),
  )
}

///|
test "src032_exact_boundaries_turns_tokens_age_and_unknown_counters" {
  // 1. Age boundary: 1,799,999 ms FRESH vs 1,800,000 ms EXPIRED.
  let (b_age, l_age) = wb_setup_fresh_session(
    "src032-age",
    issued_ms=100_000L,
    issued_turns=0L,
    issued_tokens=0L,
  )
  match
    b_age.verify_freshness(
      l_age,
      Some(100_000L + 1_799_999L),
      Some(0L),
      Some(0L),
      Some("scope-alpha"),
      Some(1L),
    ) {
    Ok(ok) => assert_eq(ok.remaining_age_ms, 1L)
    Err(_) => abort("age 1,799,999 ms must remain fresh")
  }
  match
    b_age.verify_freshness(
      l_age,
      Some(100_000L + 1_800_000L),
      Some(0L),
      Some(0L),
      Some("scope-alpha"),
      Some(1L),
    ) {
    Ok(_) => abort("age 1,800,000 ms must expire")
    Err(d) => assert_eq(d.reason, RecallReason::AgeLimitReached)
  }

  // 2. Turn boundary: 29 turns FRESH vs 30 turns EXPIRED (both from 0 and non-zero baseline).
  let (b_turn, l_turn) = wb_setup_fresh_session(
    "src032-turn",
    issued_ms=10_000L,
    issued_turns=7L,
    issued_tokens=0L,
  )
  match
    b_turn.verify_freshness(
      l_turn,
      Some(10_500L),
      Some(7L + 29L),
      Some(0L),
      Some("scope-alpha"),
      Some(1L),
    ) {
    Ok(ok) => assert_eq(ok.remaining_turns, 1L)
    Err(_) => abort("29 completed turns must remain fresh")
  }
  match
    b_turn.verify_freshness(
      l_turn,
      Some(10_500L),
      Some(7L + 30L),
      Some(0L),
      Some("scope-alpha"),
      Some(1L),
    ) {
    Ok(_) => abort("30 completed turns must expire")
    Err(d) => assert_eq(d.reason, RecallReason::TurnLimitReached)
  }

  // 3. Token boundary: 63,999 tokens FRESH vs 64,000 tokens EXPIRED.
  let (b_tok, l_tok) = wb_setup_fresh_session(
    "src032-tok",
    issued_ms=10_000L,
    issued_turns=0L,
    issued_tokens=500L,
  )
  match
    b_tok.verify_freshness(
      l_tok,
      Some(10_500L),
      Some(0L),
      Some(500L + 63_999L),
      Some("scope-alpha"),
      Some(1L),
    ) {
    Ok(ok) => assert_eq(ok.remaining_tokens, 1L)
    Err(_) => abort("63,999 tokens must remain fresh")
  }
  match
    b_tok.verify_freshness(
      l_tok,
      Some(10_500L),
      Some(0L),
      Some(500L + 64_000L),
      Some("scope-alpha"),
      Some(1L),
    ) {
    Ok(_) => abort("64,000 tokens must expire")
    Err(d) => assert_eq(d.reason, RecallReason::TokenLimitReached)
  }

  // 4. Unknown counters fail closed in Enforced mode and preserve recovery path.
  let (b_u1, l_u1) = wb_setup_fresh_session("src032-unk-ms")
  match
    b_u1.verify_freshness(
      l_u1,
      None,
      Some(0L),
      Some(0L),
      Some("scope-alpha"),
      Some(1L),
    ) {
    Ok(_) => abort("unknown boottime must fail closed")
    Err(d) => {
      assert_eq(d.reason, RecallReason::CounterUnknown("boottime_ms"))
      assert_true(d.recovery_available)
      assert_eq(d.recall_command, CANONICAL_RECALL_COMMAND)
    }
  }
  // Recovery path remains available after unknown-counter failure.
  assert_true(
    b_u1.admit_recovery_operation("sess-1", "selune context recall")
    is RecoveryDecision::Allowed(RecoveryHandler::FixedContextRecall, _),
  )

  let (b_u2, l_u2) = wb_setup_fresh_session("src032-unk-turns")
  match
    b_u2.verify_freshness(
      l_u2,
      Some(10_500L),
      None,
      Some(0L),
      Some("scope-alpha"),
      Some(1L),
    ) {
    Ok(_) => abort("unknown turns must fail closed")
    Err(d) => assert_eq(d.reason, RecallReason::CounterUnknown("turns"))
  }

  let (b_u3, l_u3) = wb_setup_fresh_session("src032-unk-tokens")
  match
    b_u3.verify_freshness(
      l_u3,
      Some(10_500L),
      Some(0L),
      None,
      Some("scope-alpha"),
      Some(1L),
    ) {
    Ok(_) => abort("unknown tokens must fail closed")
    Err(d) => assert_eq(d.reason, RecallReason::CounterUnknown("tokens"))
  }

  let (b_u4, l_u4) = wb_setup_fresh_session("src032-unk-rev")
  match
    b_u4.verify_freshness(
      l_u4,
      Some(10_500L),
      Some(0L),
      Some(0L),
      Some("scope-alpha"),
      None,
    ) {
    Ok(_) => abort("unknown authority_view_rev must fail closed")
    Err(d) =>
      assert_eq(d.reason, RecallReason::CounterUnknown("authority_view_rev"))
  }

  // 5. Counter regression fails closed.
  let (b_reg, l_reg) = wb_setup_fresh_session(
    "src032-reg",
    issued_ms=10_000L,
    issued_turns=5L,
    issued_tokens=1_000L,
  )
  match
    b_reg.verify_freshness(
      l_reg,
      Some(9_999L),
      Some(5L),
      Some(1_000L),
      Some("scope-alpha"),
      Some(1L),
    ) {
    Ok(_) => abort("boottime regression must fail closed")
    Err(d) => assert_eq(d.reason, RecallReason::CounterRegression("boottime_ms"))
  }
}

///|
test "src033_prompt_and_scope_gate_positive_delta_and_scope_fence" {
  let (broker, lease) = wb_setup_fresh_session("src033-prompt")

  // In-scope prompt updates positive-delta tokens and boot-time counter.
  match
    broker.admit_user_prompt(
      "sess-1",
      Some(lease),
      Some("scope-alpha"),
      Some(12_000L),
      Some(1_500L),
      Some(1L),
    ) {
    PromptAdmission::Admitted(ok) => {
      assert_eq(ok.remaining_tokens, 64_000L - 1_500L)
      let st = broker.session_state("sess-1").unwrap()
      assert_eq(st.current_tokens, 1_500L)
      assert_eq(st.last_boottime_ms, 12_000L)
    }
    PromptAdmission::Denied(_) => abort("in-scope fresh prompt must be admitted")
  }

  // Negative token delta must NOT reduce cumulative positive-delta counter.
  match
    broker.admit_user_prompt(
      "sess-1",
      Some(lease),
      Some("scope-alpha"),
      Some(13_000L),
      Some(-500L),
      Some(1L),
    ) {
    PromptAdmission::Admitted(_) => {
      let st = broker.session_state("sess-1").unwrap()
      assert_eq(st.current_tokens, 1_500L)
    }
    PromptAdmission::Denied(_) =>
      abort("negative token delta should clamp to 0 positive delta")
  }

  // Scope change fences prior scope and invalidates old lease.
  match
    broker.admit_user_prompt(
      "sess-1",
      Some(lease),
      Some("scope-beta"),
      Some(14_000L),
      Some(100L),
      Some(1L),
    ) {
    PromptAdmission::Admitted(_) =>
      abort("scope change must fence and deny prompt")
    PromptAdmission::Denied(d) => {
      assert_eq(d.reason, RecallReason::ScopeChanged)
      assert_eq(d.recall_command, CANONICAL_RECALL_COMMAND)
    }
  }
  // Old lease on prior scope is now revoked too.
  match
    broker.admit_user_prompt(
      "sess-1",
      Some(lease),
      Some("scope-alpha"),
      Some(14_100L),
      Some(100L),
      Some(1L),
    ) {
    PromptAdmission::Admitted(_) =>
      abort("prior scope must stay fenced after scope change")
    PromptAdmission::Denied(d) => assert_eq(d.reason, RecallReason::ScopeChanged)
  }

  // Unknown scope fences session and requires recall.
  let (b2, l2) = wb_setup_fresh_session("src033-unk-scope")
  match
    b2.admit_user_prompt(
      "sess-1",
      Some(l2),
      None,
      Some(12_000L),
      Some(50L),
      Some(1L),
    ) {
    PromptAdmission::Admitted(_) => abort("unknown scope must deny prompt")
    PromptAdmission::Denied(d) => assert_eq(d.reason, RecallReason::ScopeUnknown)
  }
}

///|
test "src034_protected_tool_gate_single_use_and_queued_dispatch_race" {
  let (broker, lease) = wb_setup_fresh_session("src034-tool")
  let gen0 = broker.session_state("sess-1").unwrap().generation_seq

  // Single-use dispatch authorization admitted once.
  let auth1 = match
    broker.admit_protected_tool_dispatch(
      "disp-001",
      "sha256:edit-main",
      "sess-1",
      "edit_file",
      Some(lease),
      Some(11_000L),
      Some(0L),
      Some(0L),
      Some("scope-alpha"),
      Some(1L),
      expected_generation_seq=Some(gen0),
    ) {
    ToolDispatchAdmission::Admitted(a) => a
    ToolDispatchAdmission::Denied(_) => abort("valid tool dispatch must be admitted")
  }
  assert_eq(auth1.dispatch_id, "disp-001")
  assert_eq(auth1.op_digest, "sha256:edit-main")

  // Replay of exact same dispatch_id MUST be rejected even with same valid lease.
  match
    broker.admit_protected_tool_dispatch(
      "disp-001",
      "sha256:edit-main",
      "sess-1",
      "edit_file",
      Some(lease),
      Some(11_100L),
      Some(0L),
      Some(0L),
      Some("scope-alpha"),
      Some(1L),
      expected_generation_seq=Some(gen0),
    ) {
    ToolDispatchAdmission::Admitted(_) =>
      abort("replayed dispatch_id must be denied")
    ToolDispatchAdmission::Denied(d) =>
      assert_eq(d.reason, RecallReason::DispatchReplayed)
  }

  // Staged publication works while generation/lease unchanged, and rejects op_digest mismatch or double publish.
  match
    broker.verify_staged_publication(
      auth1,
      "sha256:other-op",
      lease,
      Some(11_200L),
      Some(0L),
      Some(0L),
      Some("scope-alpha"),
      Some(1L),
    ) {
    ToolDispatchAdmission::Admitted(_) =>
      abort("staged publication with mismatched op_digest must fail")
    ToolDispatchAdmission::Denied(d) =>
      assert_eq(d.reason, RecallReason::LeaseFieldMismatch("op_digest"))
  }
  assert_true(
    broker.verify_staged_publication(
      auth1,
      "sha256:edit-main",
      lease,
      Some(11_200L),
      Some(0L),
      Some(0L),
      Some("scope-alpha"),
      Some(1L),
    )
    is ToolDispatchAdmission::Admitted(_),
  )
  match
    broker.verify_staged_publication(
      auth1,
      "sha256:edit-main",
      lease,
      Some(11_250L),
      Some(0L),
      Some(0L),
      Some("scope-alpha"),
      Some(1L),
    ) {
    ToolDispatchAdmission::Admitted(_) =>
      abort("staged dispatch must not publish twice")
    ToolDispatchAdmission::Denied(d) =>
      assert_eq(d.reason, RecallReason::DispatchReplayed)
  }

  // Queued dispatch race: stage disp-002 AND queue disp-003 at gen0, then PreCompact arrives!
  let auth2 = match
    broker.admit_protected_tool_dispatch(
      "disp-002",
      "sha256:write-staged",
      "sess-1",
      "write_file",
      Some(lease),
      Some(11_300L),
      Some(0L),
      Some(0L),
      Some("scope-alpha"),
      Some(1L),
      expected_generation_seq=Some(gen0),
    ) {
    ToolDispatchAdmission::Admitted(a) => a
    ToolDispatchAdmission::Denied(_) => abort("disp-002 should stage cleanly")
  }

  // Compaction fence arrives before disp-002 publishes and before queued disp-003 dispatches.
  let _ = broker.handle_pre_compact("sess-1", "ev-race-pc", true).unwrap()

  // Uncommitted staged effect disp-002 CANNOT publish with old lease.
  match
    broker.verify_staged_publication(
      auth2,
      "sha256:write-staged",
      lease,
      Some(11_400L),
      Some(0L),
      Some(0L),
      Some("scope-alpha"),
      Some(1L),
    ) {
    ToolDispatchAdmission::Admitted(_) =>
      abort("staged effect must not publish after compaction fence")
    ToolDispatchAdmission::Denied(d) =>
      assert_eq(d.reason, RecallReason::DispatchStaleGeneration)
  }

  // Queued disp-003 with stale expected_generation_seq MUST be rejected.
  match
    broker.admit_protected_tool_dispatch(
      "disp-003",
      "sha256:queued-write",
      "sess-1",
      "write_file",
      Some(lease),
      Some(11_500L),
      Some(0L),
      Some(0L),
      Some("scope-alpha"),
      Some(1L),
      expected_generation_seq=Some(gen0),
    ) {
    ToolDispatchAdmission::Admitted(_) =>
      abort("queued dispatch from stale generation must be denied")
    ToolDispatchAdmission::Denied(d) =>
      assert_eq(d.reason, RecallReason::DispatchStaleGeneration)
  }

  // Authority change race also blocks staged publication.
  let (b_auth, l_auth) = wb_setup_fresh_session("src034-auth-race")
  let auth_staged = match
    b_auth.admit_protected_tool_dispatch(
      "disp-auth-1",
      "sha256:pub-decision",
      "sess-1",
      "publish_decision",
      Some(l_auth),
      Some(11_000L),
      Some(0L),
      Some(0L),
      Some("scope-alpha"),
      Some(1L),
    ) {
    ToolDispatchAdmission::Admitted(a) => a
    ToolDispatchAdmission::Denied(_) => abort("should admit before authority bump")
  }
  let _ = b_auth.advance_authority_rev("ws-1").unwrap()
  match
    b_auth.verify_staged_publication(
      auth_staged,
      "sha256:pub-decision",
      l_auth,
      Some(11_100L),
      Some(0L),
      Some(0L),
      Some("scope-alpha"),
      Some(2L),
    ) {
    ToolDispatchAdmission::Admitted(_) =>
      abort("authority change must block uncommitted staged publication")
    ToolDispatchAdmission::Denied(d) =>
      assert_eq(d.reason, RecallReason::DispatchStaleGeneration)
  }
}

///|
test "src035_loop_free_recovery_allowlist_and_compound_command_rejection" {
  let (broker, old_lease) = wb_setup_fresh_session("src035-recovery")
  let _ = broker.handle_pre_compact("sess-1", "ev-pc", true).unwrap()

  // Protected dispatch is denied while stale.
  match
    broker.admit_protected_tool_dispatch(
      "d-stale",
      "op-edit",
      "sess-1",
      "edit_file",
      Some(old_lease),
      Some(11_000L),
      Some(0L),
      Some(0L),
      Some("scope-alpha"),
      Some(1L),
    ) {
    ToolDispatchAdmission::Admitted(_) => abort("stale tool dispatch must deny")
    ToolDispatchAdmission::Denied(d) =>
      assert_eq(d.recall_command, CANONICAL_RECALL_COMMAND)
  }

  // Allowed fixed recovery handlers (recall + scoped read-only status).
  assert_true(
    broker.admit_recovery_operation("sess-1", "selune context recall")
    is RecoveryDecision::Allowed(RecoveryHandler::FixedContextRecall, _),
  )
  assert_true(
    broker.admit_recovery_operation(
      "sess-1",
      "selune context recall --workspace ws-1 --session sess-1 --scope scope-alpha --json",
    )
    is RecoveryDecision::Allowed(RecoveryHandler::FixedContextRecall, _),
  )
  assert_true(
    broker.admit_recovery_operation(
      "sess-1",
      "selune context status --workspace ws-1 --json",
    )
    is RecoveryDecision::Allowed(RecoveryHandler::ScopedReadOnlyStatus, _),
  )
  assert_true(
    broker.admit_recovery_operation("sess-1", "selune ramdisk status --json")
    is RecoveryDecision::Allowed(RecoveryHandler::ScopedReadOnlyStatus, _),
  )

  // Compound, shell, cross-workspace, mutating, and unknown commands MUST be rejected.
  let forbidden_cmds : Array[String] = [
    "",
    "selune context recall && rm -rf /",
    "selune context status || id",
    "selune context status; cat /etc/passwd",
    "selune context status | tee /tmp/out",
    "selune context status > /tmp/out",
    "selune context status < /etc/passwd",
    "selune context recall $(whoami)",
    "selune context recall `whoami`",
    "selune context recall\nrm -rf /",
    "bash -c 'selune context recall'",
    "sh -c \"selune context status\"",
    "selune ramdisk flush",
    "selune ramdisk purge",
    "selune ramdisk teardown",
    "selune context write --pin evil",
    "selune context status --workspace ws-OTHER",
    "selune context recall --session sess-OTHER",
    "selune context status --scope ../escape",
    "cat /etc/shadow",
  ]
  for cmd in forbidden_cmds {
    match broker.admit_recovery_operation("sess-1", cmd) {
      RecoveryDecision::Allowed(_, _) =>
        abort("forbidden recovery command must be denied: " + cmd)
      RecoveryDecision::Denied(d) =>
        assert_eq(d.reason, RecallReason::CompoundOrUnsafeRecoveryCommand)
    }
  }

  // Completing recall after recovery restores protected dispatch cleanly.
  let rec_ep = broker.session_state("sess-1").unwrap().compaction_epoch
  let rec_del = broker.begin_recall_delivery(
    "sess-1",
    "scope-alpha",
    rec_ep,
    1L,
    "pin-digest-v1",
    "packet-recovered",
  ).unwrap()
  let new_lease = broker.complete_recall_and_issue_lease(
    "sess-1",
    "scope-alpha",
    1L,
    "pin-digest-v1",
    "packet-recovered",
    12_000L,
    0L,
    0L,
    delivery_id=Some(rec_del.delivery_id),
  ).unwrap()
  assert_true(
    broker.admit_protected_tool_dispatch(
      "d-after-recall",
      "op-edit",
      "sess-1",
      "edit_file",
      Some(new_lease),
      Some(12_100L),
      Some(0L),
      Some(0L),
      Some("scope-alpha"),
      Some(1L),
    )
    is ToolDispatchAdmission::Admitted(_),
  )
}

///|
test "src036_adapter_disconnect_reconnect_and_herdr_reconciliation" {
  let (broker, lease) = wb_setup_fresh_session("src036-herdr")
  let binding = bind_herdr_session(
    "herdr-s-1",
    "pane-01",
    "launch-1",
    "ws-1",
    "cell-08",
    "sess-1",
    AdapterKind::ClaudeCode,
    "/run/user/1000/herdr.sock",
  ).unwrap()

  // Normal sequential heartbeat -> NoDrift.
  let (b1, act1) = reconcile_herdr_continuity(binding, "launch-1", 1L, true)
  assert_eq(act1, HerdrReconciliationAction::NoDrift)
  assert_eq(b1.last_observed_seq, 1L)

  // Socket disconnect -> fences broker immediately and rejects old lease.
  let (b2, act2) = reconcile_herdr_continuity(b1, "launch-1", 1L, false)
  assert_true(act2 is HerdrReconciliationAction::FenceDisconnected(_))
  let res2 = apply_herdr_reconciliation(
    broker,
    b2,
    "ev-herdr-disc-1",
    act2,
    claude_code_capabilities(),
  ).unwrap()
  assert_eq(res2, "fenced_disconnected")
  match
    broker.admit_protected_tool_dispatch(
      "d-disc",
      "op-1",
      "sess-1",
      "edit_file",
      Some(lease),
      Some(11_000L),
      Some(0L),
      Some(0L),
      Some("scope-alpha"),
      Some(1L),
    ) {
    ToolDispatchAdmission::Admitted(_) =>
      abort("disconnected adapter must fence protected dispatch")
    ToolDispatchAdmission::Denied(d) =>
      assert_eq(d.reason, RecallReason::AdapterDisconnected)
  }

  // Socket restore after disconnect -> reconciles and keeps fenced until recall.
  let (b3, act3) = reconcile_herdr_continuity(b2, "launch-1", 2L, true)
  assert_true(
    act3 is HerdrReconciliationAction::FenceAndRequireRecallOnRestore(_),
  )
  assert_eq(b3.restore_count, 1)
  let res3 = apply_herdr_reconciliation(
    broker,
    b3,
    "ev-herdr-rest-1",
    act3,
    claude_code_capabilities(),
  ).unwrap()
  assert_eq(res3, "fenced_restored_recall_required")

  // Old lease still rejected because epoch advanced on disconnect.
  assert_true(
    broker.verify_freshness(
      lease,
      Some(11_500L),
      Some(0L),
      Some(0L),
      Some("scope-alpha"),
      Some(1L),
    )
    is Err(_),
  )

  // Recall succeeds after reconnect and restores freshness.
  let reconn_ep = broker.session_state("sess-1").unwrap().compaction_epoch
  let reconn_del = broker.begin_recall_delivery(
    "sess-1",
    "scope-alpha",
    reconn_ep,
    1L,
    "pin-digest-v1",
    "packet-reconnected",
  ).unwrap()
  let fresh2 = broker.complete_recall_and_issue_lease(
    "sess-1",
    "scope-alpha",
    1L,
    "pin-digest-v1",
    "packet-reconnected",
    12_000L,
    0L,
    0L,
    delivery_id=Some(reconn_del.delivery_id),
  ).unwrap()
  assert_true(
    broker.verify_freshness(
      fresh2,
      Some(12_100L),
      Some(0L),
      Some(0L),
      Some("scope-alpha"),
      Some(1L),
    )
    is Ok(_),
  )

  // Sequence gap (lost events: seq 2 -> seq 7) triggers FenceAndRequireRecallOnRestore!
  let (b4, act4) = reconcile_herdr_continuity(b3, "launch-1", 7L, true)
  assert_true(
    act4 is HerdrReconciliationAction::FenceAndRequireRecallOnRestore(_),
  )
  let _ = apply_herdr_reconciliation(
    broker,
    b4,
    "ev-herdr-gap",
    act4,
    claude_code_capabilities(),
  ).unwrap()
  assert_true(
    broker.verify_freshness(
      fresh2,
      Some(12_200L),
      Some(0L),
      Some(0L),
      Some("scope-alpha"),
      Some(1L),
    )
    is Err(_),
  )

  // Launch identity mismatch triggers RejectLaunchIdentityMismatch.
  let (_, act_bad) = reconcile_herdr_continuity(b4, "launch-SPOOFED", 8L, true)
  assert_true(
    act_bad is HerdrReconciliationAction::RejectLaunchIdentityMismatch(_),
  )
}

///|
test "src037_stop_vs_session_close_and_bounded_checkpoint_failure" {
  let cfg : BrokerConfig = {
    ..BrokerConfig::default(),
    max_turns: 3L,
    max_checkpoint_retries: 1,
  }
  let (broker, lease) = wb_setup_fresh_session("src037-stop", cfg=cfg)

  // Stop counts completed turn ONCE and does NOT close session.
  let s1 = broker.handle_stop(
    "sess-1",
    "ev-stop-1",
    true,
    observed_token_delta=500L,
  ).unwrap()
  assert_true(s1.turn_counted)
  assert_eq(s1.completed_turns, 1L)
  assert_false(s1.session_closed)
  assert_false(s1.lease_revoked_on_drift)
  assert_false(s1.recursive_retry_triggered)
  assert_false(s1.grants_authority)

  // Duplicate Stop event_id does NOT double-count turn.
  let s1_dup = broker.handle_stop("sess-1", "ev-stop-1", true).unwrap()
  assert_true(s1_dup.deduplicated)
  assert_false(s1_dup.turn_counted)
  assert_eq(s1_dup.completed_turns, 1L)

  // Failed Stop checkpoint records typed IncompleteStop without recursive retry or new authority.
  let s2_fail = broker.handle_stop(
    "sess-1",
    "ev-stop-2",
    false,
    checkpoint_error="ssd_io_timeout",
  ).unwrap()
  assert_true(s2_fail.turn_counted)
  assert_eq(s2_fail.completed_turns, 2L)
  assert_true(s2_fail.checkpoint_incomplete)
  assert_eq(
    s2_fail.checkpoint_status,
    CheckpointStatus::IncompleteStop("ssd_io_timeout", 1),
  )
  assert_false(s2_fail.recursive_retry_triggered)
  assert_false(s2_fail.grants_authority)
  assert_false(s2_fail.retry_budget_exhausted)

  // Third Stop reaches max_turns=3 -> revokes lease on drift, and second failure exhausts retry budget cleanly without loop.
  let s3_drift = broker.handle_stop(
    "sess-1",
    "ev-stop-3",
    false,
    checkpoint_error="ssd_io_timeout_2",
  ).unwrap()
  assert_eq(s3_drift.completed_turns, 3L)
  assert_true(s3_drift.lease_revoked_on_drift)
  assert_true(s3_drift.retry_budget_exhausted)
  assert_false(s3_drift.recursive_retry_triggered)
  assert_false(s3_drift.grants_authority)
  assert_eq(s3_drift.attempts, 2)
  assert_false(s3_drift.session_closed)

  // Fourth Stop failure stays bounded at max_retries + 1 = 2 (no unbounded counter/loop).
  let s4_bounded = broker.handle_stop(
    "sess-1",
    "ev-stop-4",
    false,
    checkpoint_error="ssd_io_timeout_3",
  ).unwrap()
  assert_eq(s4_bounded.attempts, 2)
  assert_true(s4_bounded.retry_budget_exhausted)
  assert_false(s4_bounded.recursive_retry_triggered)

  // Re-recall and then test distinct SessionClose invalidating active lease permanently.
  let close_ep = broker.session_state("sess-1").unwrap().compaction_epoch
  let close_del = broker.begin_recall_delivery(
    "sess-1",
    "scope-alpha",
    close_ep,
    1L,
    "pin-digest-v1",
    "packet-v2",
  ).unwrap()
  let lease2 = broker.complete_recall_and_issue_lease(
    "sess-1",
    "scope-alpha",
    1L,
    "pin-digest-v1",
    "packet-v2",
    20_000L,
    4L,
    500L,
    delivery_id=Some(close_del.delivery_id),
  ).unwrap()
  assert_true(
    broker.verify_freshness(
      lease2,
      Some(20_100L),
      Some(4L),
      Some(500L),
      Some("scope-alpha"),
      Some(1L),
    )
    is Ok(_),
  )

  let close_out = broker.handle_session_close("sess-1", "ev-close-1", true).unwrap()
  assert_true(close_out.lease_invalidated)
  assert_true(close_out.final_record.closed)
  assert_eq(close_out.final_record.total_completed_turns, 4L)
  assert_false(close_out.recursive_retry_triggered)
  assert_false(close_out.grants_authority)
  assert_true(broker.final_session_record("sess-1") is Some(_))

  // Closed session rejects old lease, new recall, and recovery recall.
  match
    broker.verify_freshness(
      lease2,
      Some(20_200L),
      Some(4L),
      Some(500L),
      Some("scope-alpha"),
      Some(1L),
    ) {
    Ok(_) => abort("closed session lease must fail")
    Err(d) => assert_eq(d.reason, RecallReason::SessionClosed)
  }
  match
    broker.verify_freshness(
      lease,
      Some(20_200L),
      Some(4L),
      Some(500L),
      Some("scope-alpha"),
      Some(1L),
    ) {
    Ok(_) => abort("earlier closed session lease must fail")
    Err(d) => assert_eq(d.reason, RecallReason::SessionClosed)
  }
  match broker.admit_recovery_operation("sess-1", "selune context recall") {
    RecoveryDecision::Allowed(_, _) =>
      abort("cannot recall into closed session")
    RecoveryDecision::Denied(d) =>
      assert_eq(d.reason, RecallReason::SessionClosed)
  }

  // Registering a brand-new session starts unfreshed and requires recall.
  let new_st = broker.register_session(
    "sess-2",
    "launch-2",
    "ws-1",
    "cell-08",
    "scope-alpha",
    claude_code_capabilities(),
    os_uid=1000,
  ).unwrap()
  assert_false(new_st.has_active_lease)
  assert_eq(new_st.lifecycle_state, SessionLifecycleState::AwaitingRecall)
}

///|
test "src028_src036_cli_adapter_event_parsers_and_dispatch" {
  // Claude Code JSON payload parsing.
  let claude_json = "{\"event\":\"PreCompact\",\"event_id\":\"cc-1\",\"event_seq\":5,\"launch_id\":\"launch-1\",\"session_id\":\"sess-1\",\"workspace_id\":\"ws-1\",\"cell_id\":\"cell-08\",\"cycle_id\":\"cyc-cc\"}"
  let cc_ev = parse_adapter_event_json(AdapterKind::ClaudeCode, claude_json).unwrap()
  assert_eq(cc_ev.kind, NormalizedEventKind::PreCompact)
  assert_eq(cc_ev.cycle_id, Some("cyc-cc"))
  assert_eq(cc_ev.event_seq, 5L)

  // Codex CLI parser covers PreCompact, PostCompact, SessionStart, UserPromptSubmit, PreToolUse.
  let codex_ev = parse_codex_cli_event(
    "SessionStart",
    "cx-1",
    "launch-1",
    "sess-1",
    "ws-1",
    "cell-08",
    start_reason="compact",
  ).unwrap()
  assert_eq(
    codex_ev.kind,
    NormalizedEventKind::SessionStart(SessionStartReason::Compact),
  )

  // Antigravity CLI normalizes PreInvocation -> UserPromptSubmit, rejects native PreCompact, accepts ManagedPreCompact.
  let agy_pre_inv = parse_antigravity_cli_event(
    "PreInvocation",
    "agy-1",
    "launch-1",
    "sess-1",
    "ws-1",
    "cell-08",
  ).unwrap()
  assert_eq(agy_pre_inv.kind, NormalizedEventKind::UserPromptSubmit)
  let agy_tool = parse_antigravity_cli_event(
    "PreToolUse",
    "agy-2",
    "launch-1",
    "sess-1",
    "ws-1",
    "cell-08",
    tool_name="edit_file",
  ).unwrap()
  assert_eq(agy_tool.kind, NormalizedEventKind::PreToolUse)
  assert_eq(agy_tool.tool_name, Some("edit_file"))
  assert_true(
    parse_antigravity_cli_event(
      "PreCompact",
      "agy-bad",
      "launch-1",
      "sess-1",
      "ws-1",
      "cell-08",
    )
    is Err(DreamscapeError::UnsupportedOperation(_)),
  )
  let agy_managed_pc = parse_antigravity_cli_event(
    "ManagedPreCompact",
    "agy-mpc",
    "launch-1",
    "sess-1",
    "ws-1",
    "cell-08",
  ).unwrap()
  assert_eq(agy_managed_pc.kind, NormalizedEventKind::PreCompact)

  // herdr event parser + end-to-end dispatch into LeaseBroker with launch-identity check.
  let (broker, lease) = wb_setup_fresh_session("src036-dispatch")
  let spoofed_ev = parse_claude_code_event(
    "PreCompact",
    "ev-spoof",
    "launch-SPOOF",
    "sess-1",
    "ws-1",
    "cell-08",
  ).unwrap()
  match apply_normalized_event(broker, spoofed_ev) {
    Ok(_) => abort("spoofed launch_id event must be rejected")
    Err(d) =>
      assert_eq(d.reason, RecallReason::LeaseFieldMismatch("event_launch_identity"))
  }

  // Genuine normalized event routes cleanly with explicit test persistence sink and fences active lease.
  let wb_sink : (LifecycleFenceTransition) -> Result[Unit, DreamscapeError] = fn(
    _tr,
  ) {
    Ok(())
  }
  match apply_normalized_event(broker, cc_ev, persist_transition=Some(wb_sink)) {
    Ok(LifecycleDispatchResult::PreCompactHandled(o)) => {
      assert_true(o.lease_revoked_first)
      assert_eq(o.compaction_epoch, 1L)
    }
    _ => abort("expected PreCompactHandled")
  }
  assert_true(
    broker.verify_freshness(
      lease,
      Some(10_500L),
      Some(0L),
      Some(0L),
      Some("scope-alpha"),
      Some(1L),
    )
    is Err(_),
  )

  let herdr_disc = parse_herdr_event(
    "session.disconnected",
    "hd-1",
    "launch-1",
    "sess-1",
    "ws-1",
    "cell-08",
    detail="eof",
  ).unwrap()
  assert_eq(herdr_disc.kind, NormalizedEventKind::AdapterDisconnect)
  match
    apply_normalized_event(broker, herdr_disc, persist_transition=Some(wb_sink)) {
    Ok(LifecycleDispatchResult::DisconnectHandled(o)) => assert_true(o.fenced)
    _ => abort("expected DisconnectHandled")
  }
}

///|
test "src032_zero_baseline_exact_boundaries_and_error_mapping" {
  // Exact zero-baseline checks: 29 vs 30 turns, 63999 vs 64000 tokens, 1799999 vs 1800000 ms.
  let (b_turns, l_turns) = wb_setup_fresh_session(
    "src032-zero-turns",
    issued_ms=0L,
    issued_turns=0L,
    issued_tokens=0L,
  )
  assert_true(
    b_turns.verify_freshness(
      l_turns,
      Some(0L),
      Some(29L),
      Some(0L),
      Some("scope-alpha"),
      Some(1L),
    )
    is Ok(_),
  )
  match
    b_turns.verify_freshness(
      l_turns,
      Some(0L),
      Some(30L),
      Some(0L),
      Some("scope-alpha"),
      Some(1L),
    ) {
    Err(d) => {
      assert_eq(d.reason, RecallReason::TurnLimitReached)
      assert_eq(d.reason.code(), "TURN_LIMIT_REACHED")
      assert_true(d.reason.to_error(d.message) is DreamscapeError::LeaseExpired(_))
    }
    Ok(_) => abort("30 turns from 0 must expire")
  }

  let (b_toks, l_toks) = wb_setup_fresh_session(
    "src032-zero-toks",
    issued_ms=0L,
    issued_turns=0L,
    issued_tokens=0L,
  )
  assert_true(
    b_toks.verify_freshness(
      l_toks,
      Some(0L),
      Some(0L),
      Some(63_999L),
      Some("scope-alpha"),
      Some(1L),
    )
    is Ok(_),
  )
  match
    b_toks.verify_freshness(
      l_toks,
      Some(0L),
      Some(0L),
      Some(64_000L),
      Some("scope-alpha"),
      Some(1L),
    ) {
    Err(d) => assert_eq(d.reason, RecallReason::TokenLimitReached)
    Ok(_) => abort("64000 tokens from 0 must expire")
  }

  let (b_ms, l_ms) = wb_setup_fresh_session(
    "src032-zero-ms",
    issued_ms=0L,
    issued_turns=0L,
    issued_tokens=0L,
  )
  assert_true(
    b_ms.verify_freshness(
      l_ms,
      Some(1_799_999L),
      Some(0L),
      Some(0L),
      Some("scope-alpha"),
      Some(1L),
    )
    is Ok(_),
  )
  match
    b_ms.verify_freshness(
      l_ms,
      Some(1_800_000L),
      Some(0L),
      Some(0L),
      Some("scope-alpha"),
      Some(1L),
    ) {
    Err(d) => assert_eq(d.reason, RecallReason::AgeLimitReached)
    Ok(_) => abort("1800000 ms from 0 must expire")
  }

  // Error classification sanity checks.
  assert_true(
    RecallReason::LeaseSignatureInvalid.to_error("bad")
    is DreamscapeError::LeaseTampered(_),
  )
  assert_true(
    RecallReason::AuthorityRevisionChanged.to_error("stale")
    is DreamscapeError::StaleGeneration(_),
  )
  assert_true(
    RecallReason::ScopeChanged.to_error("scope")
    is DreamscapeError::WorkspaceScopeError(_),
  )
  assert_true(
    RecallReason::DispatchReplayed.to_error("replay")
    is DreamscapeError::AuthorizationDenied(_),
  )
}

///|
test "src028_src036_codex_herdr_supervision_and_json_validation" {
  // AdapterKind roundtrip parsing.
  assert_eq(AdapterKind::from_str("claude-code"), Some(AdapterKind::ClaudeCode))
  assert_eq(AdapterKind::from_str("Codex"), Some(AdapterKind::CodexCli))
  assert_eq(AdapterKind::from_str("agy"), Some(AdapterKind::AntigravityCli))
  assert_eq(AdapterKind::from_str("herdr"), Some(AdapterKind::Herdr))
  assert_eq(AdapterKind::from_str("unknown"), None)

  // herdr supervision preserves missing pre-compact on Antigravity unless compensating boundary is enabled,
  // and strips trusted_launch_identity when socket disconnects.
  let agy_herdr_stock = herdr_supervised_capabilities(
    antigravity_cli_capabilities(),
    true,
  )
  assert_eq(
    evaluate_enforcement_mode(agy_herdr_stock),
    EnforcementMode::Advisory(["missing_pre_compact_boundary"]),
  )
  let agy_herdr_comp = herdr_supervised_capabilities(
    antigravity_cli_capabilities(),
    true,
    compensating_broker_boundary=true,
  )
  assert_eq(evaluate_enforcement_mode(agy_herdr_comp), EnforcementMode::Enforced)
  let claude_herdr_disc = herdr_supervised_capabilities(
    claude_code_capabilities(),
    false,
  )
  assert_eq(
    evaluate_enforcement_mode(claude_herdr_disc),
    EnforcementMode::Advisory(["unauthenticated_launch_identity"]),
  )

  // Codex CLI full event suite via JSON parser.
  let codex_events : Array[(String, NormalizedEventKind)] = [
    ("PreCompact", NormalizedEventKind::PreCompact),
    ("PostCompact", NormalizedEventKind::PostCompact),
    ("UserPromptSubmit", NormalizedEventKind::UserPromptSubmit),
    ("PreToolUse", NormalizedEventKind::PreToolUse),
    ("TurnComplete", NormalizedEventKind::Stop),
    ("SessionClose", NormalizedEventKind::SessionClose),
  ]
  for i = 0; i < codex_events.length(); i = i + 1 {
    let (ev_name, expected_kind) = codex_events[i]
    let payload = "{\"hook_event_name\":\"" +
      ev_name +
      "\",\"event_id\":\"cx-" +
      i.to_string() +
      "\",\"event_seq\":" +
      i.to_string() +
      ",\"launch_id\":\"launch-1\",\"session_id\":\"sess-1\",\"workspace_id\":\"ws-1\",\"cell_id\":\"cell-08\"}"
    let parsed = parse_adapter_event_json(AdapterKind::CodexCli, payload).unwrap()
    assert_eq(parsed.kind, expected_kind)
  }

  // Malformed JSON and invalid socket path rejected.
  assert_true(
    parse_adapter_event_json(AdapterKind::ClaudeCode, "not-json")
    is Err(DreamscapeError::InvalidInput(_)),
  )
  assert_true(
    bind_herdr_session(
      "h1",
      "p1",
      "l1",
      "ws1",
      "c1",
      "s1",
      AdapterKind::ClaudeCode,
      "/tmp/herdr.sock;rm -rf /",
    )
    is Err(DreamscapeError::InvalidInput(_)),
  )
}

///|
test "audit_h3_os_csprng_entropy_and_fail_closed" {
  // Real OS CSPRNG entropy returns 64 distinct lowercase hex chars (32 bytes).
  let r1 = broker_read_os_csprng_hex().unwrap()
  let r2 = broker_read_os_csprng_hex().unwrap()
  assert_eq(r1.length(), 64)
  assert_eq(r2.length(), 64)
  assert_true(r1 != r2)

  // Missing entropy device and all-zero device fail closed (no PID+clock fallback!).
  assert_true(
    broker_read_os_csprng_hex(device_path="/nonexistent/dreamscape_urandom")
    is Err(DreamscapeError::HostCommandError(_)),
  )
  assert_true(
    broker_read_os_csprng_hex(device_path="/dev/zero")
    is Err(DreamscapeError::HostCommandError(_)),
  )
  assert_true(
    LeaseBroker::try_new(entropy_device="/nonexistent/dreamscape_urandom")
    is Err(DreamscapeError::HostCommandError(_)),
  )
  let ok_broker = LeaseBroker::try_new(entropy_seed="csprng-ok").unwrap()
  assert_true(
    ok_broker.try_restart(entropy_device="/nonexistent/dreamscape_urandom")
    is Err(DreamscapeError::HostCommandError(_)),
  )
  // Live boot clock observation succeeds on Linux host.
  match ok_broker.observe_boot_clock_ms() {
    Some(ms) => assert_true(ms >= 0L)
    None => abort("expected valid OS boot clock ms")
  }
}

///|
test "audit_h3_single_use_epoch_bound_recall_delivery_record" {
  // Sol High #2: pre-compaction recall delivery MUST NOT be signed under post-compaction epoch.
  let broker = LeaseBroker::new(entropy_seed="h3-delivery-epoch")
  let _ = broker.set_workspace_authority("ws-1", 1L, "pin-v1").unwrap()
  let _ = broker.register_session(
    "sess-1",
    "launch-1",
    "ws-1",
    "cell-08",
    "scope-alpha",
    claude_code_capabilities(),
    os_uid=1000,
  ).unwrap()

  // Begin delivery at epoch=0, authority_view_rev=1.
  let stale_delivery = broker.begin_recall_delivery(
    "sess-1",
    "scope-alpha",
    0L,
    1L,
    "pin-v1",
    "pkt-epoch0",
  ).unwrap()
  assert_false(stale_delivery.consumed)
  assert_eq(stale_delivery.compaction_epoch, 0L)

  // Compaction arrives before completion -> epoch advances 0 -> 1, authority_view_rev stays 1!
  let pc = broker.handle_pre_compact("sess-1", "pc-1", true).unwrap()
  assert_eq(pc.compaction_epoch, 1L)

  // Completing the pre-compaction delivery MUST fail with CompactionEpochStale!
  match
    broker.complete_recall_delivery_and_issue_lease(
      stale_delivery.delivery_id,
      10_000L,
      0L,
      0L,
    ) {
    Ok(_) => abort("pre-compaction delivery must NEVER be signed under epoch 1")
    Err(d) => assert_eq(d.reason, RecallReason::CompactionEpochStale)
  }
  // Session remains fenced and the delivery record is now consumed (single-use).
  assert_true(
    broker.recall_delivery_record(stale_delivery.delivery_id).unwrap().consumed,
  )
  match
    broker.complete_recall_delivery_and_issue_lease(
      stale_delivery.delivery_id,
      10_000L,
      0L,
      0L,
    ) {
    Ok(_) => abort("consumed delivery must reject replay")
    Err(d) => assert_eq(d.reason, RecallReason::DispatchReplayed)
  }

  // Fresh delivery at current epoch=1 succeeds ONCE and rejects second consumption.
  let fresh_delivery = broker.begin_recall_delivery(
    "sess-1",
    "scope-alpha",
    1L,
    1L,
    "pin-v1",
    "pkt-epoch1",
  ).unwrap()
  let lease1 = broker.complete_recall_delivery_and_issue_lease(
    fresh_delivery.delivery_id,
    11_000L,
    0L,
    0L,
    current_scope=Some("scope-alpha"),
  ).unwrap()
  assert_eq(lease1.payload.compaction_epoch, 1L)
  match
    broker.complete_recall_delivery_and_issue_lease(
      fresh_delivery.delivery_id,
      11_000L,
      0L,
      0L,
    ) {
    Ok(_) => abort("single-use delivery must not issue a second lease")
    Err(d) => assert_eq(d.reason, RecallReason::DispatchReplayed)
  }

  // Scope drift mid-delivery rejects with ScopeChanged.
  let scope_del = broker.begin_recall_delivery(
    "sess-1",
    "scope-alpha",
    1L,
    1L,
    "pin-v1",
    "pkt-scope",
  ).unwrap()
  match
    broker.complete_recall_delivery_and_issue_lease(
      scope_del.delivery_id,
      11_500L,
      0L,
      0L,
      current_scope=Some("scope-beta"),
    ) {
    Ok(_) => abort("scope mismatch on delivery completion must fail")
    Err(d) => assert_eq(d.reason, RecallReason::ScopeChanged)
  }

  // Authority rev drift mid-delivery rejects with AuthorityRevisionChanged.
  let rev_del = broker.begin_recall_delivery(
    "sess-1",
    "scope-alpha",
    1L,
    1L,
    "pin-v1",
    "pkt-rev1",
  ).unwrap()
  let _ = broker.advance_authority_rev("ws-1", new_pin_digest="pin-v2").unwrap()
  match
    broker.complete_recall_delivery_and_issue_lease(
      rev_del.delivery_id,
      12_000L,
      0L,
      0L,
    ) {
    Ok(_) => abort("authority rev drift mid-delivery must fail")
    Err(d) => assert_eq(d.reason, RecallReason::AuthorityRevisionChanged)
  }

  // Tampered arguments on complete_recall_and_issue_lease with delivery_id fail closed and burn record.
  let tam_del = broker.begin_recall_delivery(
    "sess-1",
    "scope-alpha",
    1L,
    2L,
    "pin-v2",
    "pkt-real",
  ).unwrap()
  match
    broker.complete_recall_and_issue_lease(
      "sess-1",
      "scope-alpha",
      2L,
      "pin-v2",
      "pkt-FORGED",
      12_500L,
      0L,
      0L,
      delivery_id=Some(tam_del.delivery_id),
    ) {
    Ok(_) => abort("tampered packet_digest against delivery_id must fail")
    Err(d) => assert_eq(d.reason, RecallReason::LeaseFieldMismatch("delivery_record"))
  }
  assert_true(broker.recall_delivery_record(tam_del.delivery_id).unwrap().consumed)

  // Pre-restart delivery is invalidated across broker restart.
  let pre_restart_del = broker.begin_recall_delivery(
    "sess-1",
    "scope-alpha",
    1L,
    2L,
    "pin-v2",
    "pkt-pre-restart",
  ).unwrap()
  let restarted = broker.restart(entropy_seed="h3-delivery-restart")
  match
    restarted.complete_recall_delivery_and_issue_lease(
      pre_restart_del.delivery_id,
      13_000L,
      0L,
      0L,
    ) {
    Ok(_) => abort("pre-restart delivery must fail after broker restart")
    Err(d) => assert_eq(d.reason, RecallReason::LeaseFieldMismatch("delivery_id"))
  }
}

///|
test "audit_h3_monotonic_counters_at_dispatch_reject_regression" {
  // Sol Med #4: regressive observations below prior observed high-water marks fail closed
  // even when still >= lease.payload.issued_*.
  let (b_ms, l_ms) = wb_setup_fresh_session(
    "h3-mono-ms",
    issued_ms=10_000L,
    issued_turns=0L,
    issued_tokens=0L,
  )
  assert_true(
    b_ms.admit_protected_tool_dispatch(
      "d-1",
      "op-1",
      "sess-1",
      "edit_file",
      Some(l_ms),
      Some(20_000L),
      Some(5L),
      Some(2_000L),
      Some("scope-alpha"),
      Some(1L),
    )
    is ToolDispatchAdmission::Admitted(_),
  )
  // Regressive boot clock (15_000 < 20_000, even though > issued 10_000) MUST fail closed!
  match
    b_ms.admit_protected_tool_dispatch(
      "d-2",
      "op-2",
      "sess-1",
      "edit_file",
      Some(l_ms),
      Some(15_000L),
      Some(5L),
      Some(2_000L),
      Some("scope-alpha"),
      Some(1L),
    ) {
    ToolDispatchAdmission::Admitted(_) =>
      abort("regressive boottime_ms below prior dispatch must fail closed")
    ToolDispatchAdmission::Denied(d) =>
      assert_eq(d.reason, RecallReason::CounterRegression("boottime_ms"))
  }

  // Regressive turns (4 < 5, even though > issued 0) MUST fail closed!
  let (b_turns, l_turns) = wb_setup_fresh_session("h3-mono-turns")
  assert_true(
    b_turns.admit_protected_tool_dispatch(
      "dt-1",
      "op-1",
      "sess-1",
      "edit_file",
      Some(l_turns),
      Some(12_000L),
      Some(5L),
      Some(100L),
      Some("scope-alpha"),
      Some(1L),
    )
    is ToolDispatchAdmission::Admitted(_),
  )
  match
    b_turns.admit_protected_tool_dispatch(
      "dt-2",
      "op-2",
      "sess-1",
      "edit_file",
      Some(l_turns),
      Some(12_500L),
      Some(4L),
      Some(100L),
      Some("scope-alpha"),
      Some(1L),
    ) {
    ToolDispatchAdmission::Admitted(_) =>
      abort("regressive turns below prior dispatch must fail closed")
    ToolDispatchAdmission::Denied(d) =>
      assert_eq(d.reason, RecallReason::CounterRegression("turns"))
  }

  // Regressive tokens (1999 < 2000, even though > issued 0) MUST fail closed!
  let (b_tok, l_tok) = wb_setup_fresh_session("h3-mono-tok")
  assert_true(
    b_tok.admit_protected_tool_dispatch(
      "dk-1",
      "op-1",
      "sess-1",
      "edit_file",
      Some(l_tok),
      Some(12_000L),
      Some(1L),
      Some(2_000L),
      Some("scope-alpha"),
      Some(1L),
    )
    is ToolDispatchAdmission::Admitted(_),
  )
  match
    b_tok.admit_protected_tool_dispatch(
      "dk-2",
      "op-2",
      "sess-1",
      "edit_file",
      Some(l_tok),
      Some(12_500L),
      Some(1L),
      Some(1_999L),
      Some("scope-alpha"),
      Some(1L),
    ) {
    ToolDispatchAdmission::Admitted(_) =>
      abort("regressive tokens below prior dispatch must fail closed")
    ToolDispatchAdmission::Denied(d) =>
      assert_eq(d.reason, RecallReason::CounterRegression("tokens"))
  }
}

///|
test "audit_h3_cli_adapters_active_gates_no_claude_default_no_true_checkpoint" {
  // Sol High #1:
  // 1. UserPromptSubmit & PreToolUse route actively through broker admission (no passive GateEventObserved).
  let (broker, lease) = wb_setup_fresh_session("h3-cli-gates")
  let prompt_ev = parse_claude_code_event(
    "UserPromptSubmit",
    "pr-1",
    "launch-1",
    "sess-1",
    "ws-1",
    "cell-08",
  ).unwrap()
  let wb_sink : (LifecycleFenceTransition) -> Result[Unit, DreamscapeError] = fn(
    _tr,
  ) {
    Ok(())
  }
  let wb_ssd_dir = fn(name : String) -> String {
    let base = match canonicalize_path(".") {
      Ok(cwd) => path_join(cwd, "_build/ds_test_ssd")
      Err(_) => "/var/tmp"
    }
    ignore(mkdir_p(base))
    path_join(base, name)
  }
  match
    apply_normalized_event(
      broker,
      prompt_ev,
      persist_transition=Some(wb_sink),
      lease=Some(lease),
      prompt_scope=Some("scope-alpha"),
      current_boottime_ms=Some(10_500L),
      observed_token_delta=Some(200L),
      current_authority_rev=Some(1L),
    ) {
    Ok(LifecycleDispatchResult::PromptGateAdmitted(ok)) =>
      assert_eq(ok.remaining_tokens, 64_000L - 200L)
    _ => abort("expected active PromptGateAdmitted")
  }

  let tool_ev = parse_claude_code_event(
    "PreToolUse",
    "tu-1",
    "launch-1",
    "sess-1",
    "ws-1",
    "cell-08",
    detail="edit_file",
  ).unwrap()
  match
    apply_normalized_event(
      broker,
      tool_ev,
      persist_transition=Some(wb_sink),
      lease=Some(lease),
      prompt_scope=Some("scope-alpha"),
      op_digest="sha256:op-1",
      current_boottime_ms=Some(10_600L),
      current_turns=Some(0L),
      current_tokens=Some(200L),
      current_authority_rev=Some(1L),
    ) {
    Ok(LifecycleDispatchResult::ToolGateAdmitted(auth)) => {
      assert_eq(auth.dispatch_id, "tu-1")
      assert_eq(auth.tool_name, "edit_file")
    }
    _ => abort("expected active ToolGateAdmitted")
  }

  // 2. PreCompact with omitted DurableCheckpointReceipt MUST NOT default to committed!
  let pc_ev = parse_claude_code_event(
    "PreCompact",
    "pc-omit",
    "launch-1",
    "sess-1",
    "ws-1",
    "cell-08",
  ).unwrap()
  match apply_normalized_event(broker, pc_ev, persist_transition=Some(wb_sink)) {
    Ok(LifecycleDispatchResult::PreCompactHandled(o)) => {
      assert_true(o.lease_revoked_first)
      assert_false(o.checkpoint_acknowledged)
      assert_eq(
        o.checkpoint_status,
        CheckpointStatus::MissingPreCompact(
          1L,
          "durable_checkpoint_receipt_missing",
        ),
      )
    }
    _ => abort("expected PreCompactHandled with unacknowledged checkpoint")
  }

  // After PreCompact fence, both UserPromptSubmit and PreToolUse MUST be denied by broker!
  let prompt_after = parse_claude_code_event(
    "UserPromptSubmit",
    "pr-after",
    "launch-1",
    "sess-1",
    "ws-1",
    "cell-08",
  ).unwrap()
  assert_true(
    apply_normalized_event(
      broker,
      prompt_after,
      persist_transition=Some(wb_sink),
      lease=Some(lease),
      prompt_scope=Some("scope-alpha"),
      current_boottime_ms=Some(11_000L),
      observed_token_delta=Some(10L),
      current_authority_rev=Some(1L),
    )
    is Err(_),
  )
  let tool_after = parse_claude_code_event(
    "PreToolUse",
    "tu-after",
    "launch-1",
    "sess-1",
    "ws-1",
    "cell-08",
    detail="edit_file",
  ).unwrap()
  assert_true(
    apply_normalized_event(
      broker,
      tool_after,
      persist_transition=Some(wb_sink),
      lease=Some(lease),
      prompt_scope=Some("scope-alpha"),
      op_digest="sha256:op-2",
      current_boottime_ms=Some(11_000L),
      current_turns=Some(0L),
      current_tokens=Some(200L),
      current_authority_rev=Some(1L),
    )
    is Err(_),
  )

  // Explicit durable commit callback returning verified DurableCheckpointReceipt acknowledges checkpoint on Stop.
  let stop_omit = parse_claude_code_event(
    "Stop",
    "st-omit",
    "launch-1",
    "sess-1",
    "ws-1",
    "cell-08",
  ).unwrap()
  match
    apply_normalized_event(broker, stop_omit, persist_transition=Some(wb_sink)) {
    Ok(LifecycleDispatchResult::StopHandled(o)) =>
      assert_true(o.checkpoint_incomplete)
    _ => abort("expected StopHandled with incomplete checkpoint when omitted")
  }
  let stop_ok = parse_claude_code_event(
    "Stop",
    "st-ok",
    "launch-1",
    "sess-1",
    "ws-1",
    "cell-08",
  ).unwrap()
  let stop_cp_dir = wb_ssd_dir("dreamscape_cp_wbtest_" + getpid().to_string() + "_stop")
  let stop_cp_path = path_join(stop_cp_dir, "cp-stop-1.json")
  let stop_cp_body = "{\"kind\":\"stop_checkpoint\",\"workspace\":\"ws-1\",\"epoch\":1}"
  ignore(mkdir_p(stop_cp_dir).unwrap())
  ignore(write_file_atomic(stop_cp_path, stop_cp_body).unwrap())
  defer {
    ignore(remove_file(stop_cp_path))
    ignore(remove_file(stop_cp_dir))
  }
  let valid_stop_receipt : DurableCheckpointReceipt = {
    workspace_id: "ws-1",
    session_id: "sess-1",
    compaction_epoch: 1L,
    authority_generation: 1L,
    checkpoint_digest: sha256_hex(stop_cp_body),
    durable_path: stop_cp_path,
    fsynced: true,
  }
  match
    apply_normalized_event(
      broker,
      stop_ok,
      checkpoint_commit=Some(fn() { Ok(valid_stop_receipt) }),
      persist_transition=Some(wb_sink),
    ) {
    Ok(LifecycleDispatchResult::StopHandled(o)) =>
      assert_false(o.checkpoint_incomplete)
    _ => abort("expected StopHandled with committed checkpoint")
  }

  // 3. Unspecified reconnect profile MUST NOT default to Claude capabilities!
  let disc_ev = parse_herdr_event(
    "session.disconnected",
    "hd-disc",
    "launch-1",
    "sess-1",
    "ws-1",
    "cell-08",
  ).unwrap()
  assert_true(
    apply_normalized_event(broker, disc_ev, persist_transition=Some(wb_sink))
    is Ok(_),
  )
  let rest_ev = parse_herdr_event(
    "session.restored",
    "hd-rest",
    "launch-1",
    "sess-1",
    "ws-1",
    "cell-08",
  ).unwrap()
  match
    apply_normalized_event(broker, rest_ev, persist_transition=Some(wb_sink)) {
    Ok(LifecycleDispatchResult::RestoreHandled(o)) =>
      assert_eq(
        o.enforcement_mode,
        EnforcementMode::Advisory(["unknown_client_profile"]),
      )
    _ => abort("expected RestoreHandled with Advisory([unknown_client_profile])")
  }
}

///|
test "r2c_h2_complete_recall_rejects_none_and_wrong_epoch_delivery_id" {
  // Sol H2: complete_recall_and_issue_lease MUST NEVER mint a fresh delivery record at
  // completion time when delivery_id is None, empty, unknown, or bound to a mismatched epoch.
  let broker = LeaseBroker::new(entropy_seed="r2c-h2-strict-delivery")
  let _ = broker.set_workspace_authority("ws-1", 1L, "pin-v1").unwrap()
  let _ = broker.register_session(
    "sess-1",
    "launch-1",
    "ws-1",
    "cell-08",
    "scope-alpha",
    claude_code_capabilities(),
    os_uid=1000,
  ).unwrap()

  // 1. Omitted delivery_id (None) MUST fail closed with NoActiveLease -> LeaseExpired!
  match
    broker.complete_recall_and_issue_lease(
      "sess-1",
      "scope-alpha",
      1L,
      "pin-v1",
      "pkt-none",
      10_000L,
      0L,
      0L,
    ) {
    Ok(_) => abort("omitted delivery_id must never mint a fresh delivery record")
    Err(d) => {
      assert_eq(d.reason, RecallReason::NoActiveLease)
      assert_true(d.reason.to_error(d.message) is DreamscapeError::LeaseExpired(_))
    }
  }
  assert_false(broker.session_state("sess-1").unwrap().has_active_lease)

  // 2. Empty and unknown delivery_id MUST fail closed!
  match
    broker.complete_recall_and_issue_lease(
      "sess-1",
      "scope-alpha",
      1L,
      "pin-v1",
      "pkt-empty",
      10_000L,
      0L,
      0L,
      delivery_id=Some(""),
    ) {
    Ok(_) => abort("empty delivery_id must fail closed")
    Err(d) => assert_eq(d.reason, RecallReason::LeaseFieldMismatch("delivery_id"))
  }
  match
    broker.complete_recall_and_issue_lease(
      "sess-1",
      "scope-alpha",
      1L,
      "pin-v1",
      "pkt-unknown",
      10_000L,
      0L,
      0L,
      delivery_id=Some("rcd-999-forged"),
    ) {
    Ok(_) => abort("unknown delivery_id must fail closed")
    Err(d) => assert_eq(d.reason, RecallReason::LeaseFieldMismatch("delivery_id"))
  }

  // 3. Wrong expected_epoch against a real pre-issued delivery MUST fail closed (LeaseExpired) and burn it!
  let del0 = broker.begin_recall_delivery(
    "sess-1",
    "scope-alpha",
    0L,
    1L,
    "pin-v1",
    "pkt-e0",
  ).unwrap()
  match
    broker.complete_recall_and_issue_lease(
      "sess-1",
      "scope-alpha",
      1L,
      "pin-v1",
      "pkt-e0",
      10_100L,
      0L,
      0L,
      delivery_id=Some(del0.delivery_id),
      expected_epoch=Some(1L),
    ) {
    Ok(_) => abort("wrong expected_epoch must fail closed")
    Err(d) => {
      assert_eq(d.reason, RecallReason::CompactionEpochStale)
      assert_true(d.reason.to_error(d.message) is DreamscapeError::LeaseExpired(_))
    }
  }
  assert_true(broker.recall_delivery_record(del0.delivery_id).unwrap().consumed)

  // 4. Pre-compaction delivery followed by PreCompact MUST fail closed via complete_recall_and_issue_lease too!
  let pre_del = broker.begin_recall_delivery(
    "sess-1",
    "scope-alpha",
    0L,
    1L,
    "pin-v1",
    "pkt-pre",
  ).unwrap()
  let _ = broker.handle_pre_compact("sess-1", "pc-h2", true).unwrap()
  match
    broker.complete_recall_and_issue_lease(
      "sess-1",
      "scope-alpha",
      1L,
      "pin-v1",
      "pkt-pre",
      10_200L,
      0L,
      0L,
      delivery_id=Some(pre_del.delivery_id),
    ) {
    Ok(_) => abort("pre-compaction delivery must fail closed after PreCompact")
    Err(d) => {
      assert_eq(d.reason, RecallReason::CompactionEpochStale)
      assert_true(d.reason.to_error(d.message) is DreamscapeError::LeaseExpired(_))
    }
  }
  assert_true(broker.recall_delivery_record(pre_del.delivery_id).unwrap().consumed)

  // 5. Post-compaction delivery under epoch 1 succeeds cleanly!
  let post_del = broker.begin_recall_delivery(
    "sess-1",
    "scope-alpha",
    1L,
    1L,
    "pin-v1",
    "pkt-post",
  ).unwrap()
  let lease = broker.complete_recall_and_issue_lease(
    "sess-1",
    "scope-alpha",
    1L,
    "pin-v1",
    "pkt-post",
    10_300L,
    0L,
    0L,
    delivery_id=Some(post_del.delivery_id),
    expected_epoch=Some(1L),
  ).unwrap()
  assert_eq(lease.payload.compaction_epoch, 1L)
  assert_true(broker.session_state("sess-1").unwrap().has_active_lease)
}

///|
test "r2c_h1_durable_checkpoint_receipt_and_lifecycle_fence_transitions" {
  // Sol H1: apply_normalized_event_tracked enforces verified DurableCheckpointReceipt
  // (rejecting unfsynced/mismatched/missing receipts) and records+persists every fence transition.
  let (broker, lease) = wb_setup_fresh_session("r2c-h1-receipts")
  let persisted : Array[LifecycleFenceTransition] = []
  let sink = fn(tr : LifecycleFenceTransition) -> Result[Unit, DreamscapeError] {
    persisted.push(tr)
    Ok(())
  }

  // 1. PreCompact with unfsynced receipt MUST NOT acknowledge checkpoint, yet MUST fence & record transition!
  let bad_unfsynced : DurableCheckpointReceipt = {
    workspace_id: "ws-1",
    session_id: "sess-1",
    compaction_epoch: 1L,
    authority_generation: 1L,
    checkpoint_digest: sha256_hex("unfsynced"),
    durable_path: "/var/lib/dreamscape/ws-1/cp-1.json",
    fsynced: false,
  }
  let pc1 = parse_claude_code_event(
    "PreCompact",
    "pc-unfsynced",
    "launch-1",
    "sess-1",
    "ws-1",
    "cell-08",
  ).unwrap()
  let tr1 = apply_normalized_event_tracked(
    broker,
    pc1,
    checkpoint_receipt=Some(bad_unfsynced),
    persist_transition=Some(sink),
  ).unwrap()
  match tr1.result {
    LifecycleDispatchResult::PreCompactHandled(o) => {
      assert_false(o.checkpoint_acknowledged)
      assert_eq(
        o.checkpoint_status,
        CheckpointStatus::MissingPreCompact(1L, "checkpoint_receipt_not_fsynced"),
      )
    }
    _ => abort("expected PreCompactHandled")
  }
  assert_true(tr1.transition.lease_revoked)
  assert_true(tr1.transition.session_fenced)
  assert_eq(tr1.transition.prev_compaction_epoch, 0L)
  assert_eq(tr1.transition.next_compaction_epoch, 1L)
  assert_false(tr1.transition.checkpoint_acknowledged)
  assert_eq(tr1.transition.checkpoint_digest, "")
  assert_eq(persisted.length(), 1)
  assert_eq(broker.recorded_lifecycle_transitions().length(), 1)
  assert_eq(broker.last_lifecycle_transition("sess-1"), Some(tr1.transition))

  // 2. PreCompact with wrong workspace / wrong generation / stale epoch receipts are all rejected!
  let wrong_ws : DurableCheckpointReceipt = {
    workspace_id: "ws-OTHER",
    session_id: "sess-1",
    compaction_epoch: 2L,
    authority_generation: 1L,
    checkpoint_digest: sha256_hex("wrong-ws"),
    durable_path: "/var/lib/dreamscape/ws-other/cp-2.json",
    fsynced: true,
  }
  assert_eq(
    verify_durable_checkpoint_receipt(wrong_ws, "ws-1", "sess-1", 2L, 1L),
    Err("checkpoint_receipt_workspace_mismatch"),
  )
  let wrong_gen : DurableCheckpointReceipt = {
    ..wrong_ws,
    workspace_id: "ws-1",
    authority_generation: 99L,
  }
  assert_eq(
    verify_durable_checkpoint_receipt(wrong_gen, "ws-1", "sess-1", 2L, 1L),
    Err("checkpoint_receipt_generation_mismatch"),
  )
  let stale_ep : DurableCheckpointReceipt = {
    ..wrong_ws,
    workspace_id: "ws-1",
    compaction_epoch: 1L,
  }
  assert_eq(
    verify_durable_checkpoint_receipt(stale_ep, "ws-1", "sess-1", 2L, 1L),
    Err("checkpoint_receipt_epoch_mismatch"),
  )
  let bad_dig : DurableCheckpointReceipt = {
    ..wrong_ws,
    workspace_id: "ws-1",
    checkpoint_digest: "too-short",
  }
  assert_eq(
    verify_durable_checkpoint_receipt(bad_dig, "ws-1", "sess-1", 2L, 1L),
    Err("checkpoint_receipt_invalid_digest"),
  )

  // 3. Valid DurableCheckpointReceipt for epoch 2 with real on-disk SSD file & matching SHA-256 acknowledges checkpoint!
  let pc2_base = match canonicalize_path(".") {
    Ok(cwd) => path_join(cwd, "_build/ds_test_ssd")
    Err(_) => "/var/tmp"
  }
  ignore(mkdir_p(pc2_base))
  let pc2_dir = path_join(pc2_base, "dreamscape_cp_wbtest_" + getpid().to_string() + "_pc2")
  let pc2_path = path_join(pc2_dir, "cp-2.json")
  let pc2_body = "{\"kind\":\"pre_compact\",\"workspace\":\"ws-1\",\"epoch\":2}"
  ignore(mkdir_p(pc2_dir).unwrap())
  ignore(write_file_atomic(pc2_path, pc2_body).unwrap())
  defer {
    ignore(remove_file(pc2_path))
    ignore(remove_file(pc2_dir))
  }
  let valid_digest = sha256_hex(pc2_body)
  let valid_pc2_receipt : DurableCheckpointReceipt = {
    workspace_id: "ws-1",
    session_id: "sess-1",
    compaction_epoch: 2L,
    authority_generation: 1L,
    checkpoint_digest: valid_digest,
    durable_path: pc2_path,
    fsynced: true,
  }
  let pc2 = parse_claude_code_event(
    "PreCompact",
    "pc-valid-2",
    "launch-1",
    "sess-1",
    "ws-1",
    "cell-08",
  ).unwrap()
  let tr2 = apply_normalized_event_tracked(
    broker,
    pc2,
    checkpoint_receipt=Some(valid_pc2_receipt),
    persist_transition=Some(sink),
  ).unwrap()
  assert_true(tr2.transition.checkpoint_acknowledged)
  assert_eq(tr2.transition.checkpoint_digest, valid_digest)
  assert_eq(tr2.transition.next_compaction_epoch, 2L)
  assert_eq(persisted.length(), 2)

  // 4. Denied PreToolUse ALSO records & persists a LifecycleFenceTransition with outcome_admitted=false!
  let denied_tu = parse_claude_code_event(
    "PreToolUse",
    "tu-denied-fenced",
    "launch-1",
    "sess-1",
    "ws-1",
    "cell-08",
    detail="edit_file",
  ).unwrap()
  match
    apply_normalized_event_tracked(
      broker,
      denied_tu,
      persist_transition=Some(sink),
      lease=Some(lease),
      prompt_scope=Some("scope-alpha"),
      op_digest="sha256:op-denied",
      current_boottime_ms=Some(12_000L),
      current_turns=Some(0L),
      current_tokens=Some(0L),
      current_authority_rev=Some(1L),
    ) {
    Ok(_) => abort("fenced PreToolUse must be denied")
    Err((_, Some(tr_denied))) => {
      assert_false(tr_denied.outcome_admitted)
      assert_true(tr_denied.session_fenced)
      assert_eq(tr_denied.event_kind, "pre_tool_use")
    }
    Err((_, None)) => abort("denied PreToolUse must still return recorded transition")
  }
  assert_eq(persisted.length(), 3)

  // 5. Failed persist_transition sink fails closed so unpersisted transitions never silently succeed!
  let failing_sink = fn(_tr : LifecycleFenceTransition) -> Result[Unit, DreamscapeError] {
    Err(DreamscapeError::StorageError("simulated disk full"))
  }
  let post_ev = parse_claude_code_event(
    "PostCompact",
    "post-fail-persist",
    "launch-1",
    "sess-1",
    "ws-1",
    "cell-08",
  ).unwrap()
  match
    apply_normalized_event_tracked(
      broker,
      post_ev,
      persist_transition=Some(failing_sink),
    ) {
    Ok(_) => abort("failing persist_transition sink must fail closed")
    Err((denial, Some(tr_fail))) => {
      assert_eq(tr_fail.event_id, "post-fail-persist")
      assert_true(denial.reason is RecallReason::CheckpointIncomplete(_))
    }
    Err((_, None)) => abort("expected transition alongside persistence failure")
  }

  // 6. Both DurableCheckpointReceipt and LifecycleFenceTransition serialize cleanly via ToJson!
  let rec_json_str = ToJson::to_json(valid_pc2_receipt).stringify()
  assert_true(rec_json_str.contains(valid_digest))
  assert_true(rec_json_str.contains("\"fsynced\":true"))
  let tr_json_str = ToJson::to_json(tr2.transition).stringify()
  assert_true(tr_json_str.contains("\"event_kind\":\"pre_compact\""))
  assert_true(tr_json_str.contains("\"checkpoint_acknowledged\":true"))
  assert_true(tr_json_str.contains(valid_digest))
}

///|
test "r3b_h1_checkpoint_receipt_rejects_forged_missing_mismatched_and_symlink_files" {
  // Sol H1: verify_durable_checkpoint_receipt MUST verify real on-disk regular non-symlink
  // file on persistent storage, call real fsync(fd)+parent fsync, and check SHA-256 bytes,
  // NEVER trusting caller-supplied fsynced=true. Adapter dispatch MUST fail closed without persistence.
  let ssd_base = match canonicalize_path(".") {
    Ok(cwd) => path_join(cwd, "_build/ds_test_ssd")
    Err(_) => "/var/tmp"
  }
  ignore(mkdir_p(ssd_base))
  let root = path_join(ssd_base, "dreamscape_cp_wbtest_" + getpid().to_string() + "_r3b_h1")
  let tmpfs_root = "/tmp/dreamscape_cp_wbtest_" + getpid().to_string() + "_r4_tmpfs"
  let real_path = path_join(root, "cp-real.json")
  let tmpfs_path = path_join(tmpfs_root, "cp-volatile.json")
  let missing_path = path_join(root, "cp-does-not-exist.json")
  let sym_path = path_join(root, "cp-symlink.json")
  let real_body = "{\"checkpoint\":\"authentic-bytes\",\"epoch\":1}"
  let real_sha = sha256_hex(real_body)
  let forged_sha = sha256_hex("forged-different-bytes")

  ignore(mkdir_p(root).unwrap())
  ignore(mkdir_p(tmpfs_root).unwrap())
  ignore(write_file_atomic(real_path, real_body).unwrap())
  ignore(write_file_atomic(tmpfs_path, real_body).unwrap())
  let ln_res = run_argv(["/usr/bin/ln", "-s", "--", real_path, sym_path]).unwrap()
  assert_eq(ln_res.returncode, 0, msg=ln_res.stderr)
  defer {
    ignore(remove_file(sym_path))
    ignore(remove_file(real_path))
    ignore(remove_file(root))
    ignore(remove_file(tmpfs_path))
    ignore(remove_file(tmpfs_root))
  }

  // 1. Forged receipt with fsynced=true pointing to a MISSING file MUST be rejected!
  let forged_missing : DurableCheckpointReceipt = {
    workspace_id: "ws-1",
    session_id: "sess-1",
    compaction_epoch: 1L,
    authority_generation: 1L,
    checkpoint_digest: real_sha,
    durable_path: missing_path,
    fsynced: true,
  }
  assert_eq(
    verify_durable_checkpoint_receipt(forged_missing, "ws-1", "sess-1", 1L, 1L),
    Err("checkpoint_receipt_file_missing"),
  )

  // 2. Forged receipt with fsynced=true pointing to a real file with MISMATCHED SHA-256 MUST be rejected!
  let forged_mismatch : DurableCheckpointReceipt = {
    ..forged_missing,
    durable_path: real_path,
    checkpoint_digest: forged_sha,
  }
  assert_eq(
    verify_durable_checkpoint_receipt(forged_mismatch, "ws-1", "sess-1", 1L, 1L),
    Err("checkpoint_receipt_digest_mismatch"),
  )

  // 3. Forged receipt pointing to a SYMLINK (even when target bytes match digest!) MUST be rejected!
  let forged_symlink : DurableCheckpointReceipt = {
    ..forged_missing,
    durable_path: sym_path,
    checkpoint_digest: real_sha,
  }
  assert_eq(
    verify_durable_checkpoint_receipt(forged_symlink, "ws-1", "sess-1", 1L, 1L),
    Err("checkpoint_receipt_symlink_rejected"),
  )

  // 4. Forged receipt pointing to a DIRECTORY MUST be rejected!
  let forged_dir : DurableCheckpointReceipt = {
    ..forged_missing,
    durable_path: root,
    checkpoint_digest: real_sha,
  }
  assert_eq(
    verify_durable_checkpoint_receipt(forged_dir, "ws-1", "sess-1", 1L, 1L),
    Err("checkpoint_receipt_not_regular_file"),
  )

  // 4b. Spoofed fsynced=true on a volatile unpersisted tmpfs file (/tmp) MUST be rejected!
  let tmpfs_stat = stat_mount(tmpfs_root)
  match tmpfs_stat {
    Ok(ms) if ms.is_tmpfs => {
      let forged_tmpfs : DurableCheckpointReceipt = {
        ..forged_missing,
        durable_path: tmpfs_path,
        checkpoint_digest: real_sha,
      }
      assert_eq(
        verify_durable_checkpoint_receipt(forged_tmpfs, "ws-1", "sess-1", 1L, 1L),
        Err("checkpoint_receipt_volatile_fs_rejected"),
      )
    }
    _ => ()
  }

  // 4c. Production adapter event dispatch with missing persist_transition MUST fail closed!
  let (broker_unwired, lease_unwired) = wb_setup_fresh_session("r4-h1-unwired")
  let prompt_unwired = parse_claude_code_event(
    "UserPromptSubmit",
    "pr-unwired",
    "launch-1",
    "sess-1",
    "ws-1",
    "cell-08",
  ).unwrap()
  match
    apply_normalized_event_tracked(
      broker_unwired,
      prompt_unwired,
      lease=Some(lease_unwired),
      prompt_scope=Some("scope-alpha"),
      current_boottime_ms=Some(10_500L),
      observed_token_delta=Some(10L),
      current_authority_rev=Some(1L),
    ) {
    Ok(_) => abort("missing persist_transition on prompt gate must fail closed")
    Err((denial, _)) =>
      assert_eq(
        denial.reason,
        RecallReason::CheckpointIncomplete(
          "lifecycle_transition_persistence_unwired",
        ),
      )
  }
  let pc_unwired = parse_claude_code_event(
    "PreCompact",
    "pc-unwired",
    "launch-1",
    "sess-1",
    "ws-1",
    "cell-08",
  ).unwrap()
  match apply_normalized_event_tracked(broker_unwired, pc_unwired) {
    Ok(_) => abort("missing persist_transition on PreCompact must fail closed")
    Err((denial, Some(tr_u))) => {
      assert_eq(
        denial.reason,
        RecallReason::CheckpointIncomplete(
          "lifecycle_transition_persistence_unwired",
        ),
      )
      // Even when persistence is missing, in-memory lease MUST still be revoked!
      assert_true(tr_u.lease_revoked)
      assert_true(tr_u.session_fenced)
    }
    Err((_, None)) => abort("expected transition with unwired persistence error")
  }

  // 5. End-to-end PreCompact with explicit persistence sink rejects forged missing & mismatched
  //    receipts (never acknowledging checkpoint), then accepts a genuine SSD checkpoint receipt!
  let wb_sink : (LifecycleFenceTransition) -> Result[Unit, DreamscapeError] = fn(
    _tr,
  ) {
    Ok(())
  }
  let (broker, _lease) = wb_setup_fresh_session("r3b-h1-forged-e2e")
  let pc_missing = parse_claude_code_event(
    "PreCompact",
    "pc-forged-missing",
    "launch-1",
    "sess-1",
    "ws-1",
    "cell-08",
  ).unwrap()
  let tr_missing = apply_normalized_event_tracked(
    broker,
    pc_missing,
    checkpoint_receipt=Some(forged_missing),
    persist_transition=Some(wb_sink),
  ).unwrap()
  assert_false(tr_missing.transition.checkpoint_acknowledged)
  assert_eq(tr_missing.transition.checkpoint_digest, "")
  match tr_missing.result {
    LifecycleDispatchResult::PreCompactHandled(o) => {
      assert_false(o.checkpoint_acknowledged)
      assert_eq(
        o.checkpoint_status,
        CheckpointStatus::MissingPreCompact(1L, "checkpoint_receipt_file_missing"),
      )
    }
    _ => abort("expected PreCompactHandled")
  }

  let forged_mismatch_ep2 : DurableCheckpointReceipt = {
    ..forged_mismatch,
    compaction_epoch: 2L,
  }
  let pc_mismatch = parse_claude_code_event(
    "PreCompact",
    "pc-forged-mismatch",
    "launch-1",
    "sess-1",
    "ws-1",
    "cell-08",
  ).unwrap()
  let tr_mismatch = apply_normalized_event_tracked(
    broker,
    pc_mismatch,
    checkpoint_receipt=Some(forged_mismatch_ep2),
    persist_transition=Some(wb_sink),
  ).unwrap()
  assert_false(tr_mismatch.transition.checkpoint_acknowledged)
  assert_eq(tr_mismatch.transition.checkpoint_digest, "")
  match tr_mismatch.result {
    LifecycleDispatchResult::PreCompactHandled(o) => {
      assert_false(o.checkpoint_acknowledged)
      assert_eq(
        o.checkpoint_status,
        CheckpointStatus::MissingPreCompact(2L, "checkpoint_receipt_digest_mismatch"),
      )
    }
    _ => abort("expected PreCompactHandled")
  }

  let genuine_ep3 : DurableCheckpointReceipt = {
    workspace_id: "ws-1",
    session_id: "sess-1",
    compaction_epoch: 3L,
    authority_generation: 1L,
    checkpoint_digest: real_sha,
    durable_path: real_path,
    fsynced: true,
  }
  assert_eq(
    verify_durable_checkpoint_receipt(genuine_ep3, "ws-1", "sess-1", 3L, 1L),
    Ok(real_sha),
  )
  let pc_genuine = parse_claude_code_event(
    "PreCompact",
    "pc-genuine-3",
    "launch-1",
    "sess-1",
    "ws-1",
    "cell-08",
  ).unwrap()
  let tr_genuine = apply_normalized_event_tracked(
    broker,
    pc_genuine,
    checkpoint_receipt=Some(genuine_ep3),
    persist_transition=Some(wb_sink),
  ).unwrap()
  assert_true(tr_genuine.transition.checkpoint_acknowledged)
  assert_eq(tr_genuine.transition.checkpoint_digest, real_sha)
}
