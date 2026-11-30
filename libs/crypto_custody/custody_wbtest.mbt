// Whitebox tests verifying internal cryptographic parity, slot zeroization,
// fail-closed missing-sink guards, forged duplicate-record snapshot rejection,
// post-dispatch unresolved restart persistence, and session failure recovery
// without exposing ANY fault-injection mutators in production code (RB-17, RB-18, Note 9).

///|
fn wb_seed(tag : Byte) -> Bytes {
  let arr : FixedArray[Byte] = FixedArray::make(32, tag)
  arr[0] = (tag.to_int() ^ 0x5A).to_byte()
  arr[31] = (tag.to_int() ^ 0xA5).to_byte()
  Bytes::from_array(arr)
}

///|
fn wb_policy(
  key_id : String,
  suite : @crypto_types.CryptoSuite,
  allowed_ops : Array[@crypto_types.KeyOperation],
) -> KeyCustodyPolicy {
  {
    policy: {
      key_id,
      suite,
      key_epoch: 1L,
      exportable: false,
      revoked: false,
      allowed_ops,
    },
    purpose: NodeIdentitySign,
    key_version: 1,
    required_capability: AnyAuthorized,
    recovery_policy: RefuseAutomaticRedispatch,
    exclusive_share_epoch: false,
  }
}

///|
/// Whitebox durable sink that fails on a chosen 1-based persist call, enabling
/// realistic post-dispatch failure simulation without production fault hooks.
priv struct WbControlledSink {
  mut high_water : UInt64
  mut latest : Bytes?
  mut calls : Int
  mut fail_on_call : Int
}

///|
#warnings("-result_error_return")
impl DurableJournalSink for WbControlledSink with persist_snapshot(
  self,
  snapshot_bytes,
  sequence,
) {
  self.calls = self.calls + 1
  if self.fail_on_call > 0 && self.calls == self.fail_on_call {
    return Err(
      CustodyRejected(
        code=@crypto_types.UnresolvedProviderOutcome,
        key_id="",
        request_id="",
        reason="wb_sink_post_dispatch_failure",
      ),
    )
  }
  if sequence < self.high_water {
    return Err(
      CustodyRejected(
        code=@crypto_types.StaleTicket,
        key_id="",
        request_id="",
        reason="wb_sink_rollback_rejected",
      ),
    )
  }
  self.high_water = sequence
  self.latest = Some(snapshot_bytes)
  Ok(())
}

///|
impl DurableJournalSink for WbControlledSink with high_water_sequence(self) {
  self.high_water
}

///|
impl DurableJournalSink for WbControlledSink with latest_snapshot(self) {
  self.latest
}

///|
fn frame_forged_body(
  body_with_header : String,
  total_entries : Int,
  seq : UInt64,
) -> Bytes {
  let checksum = sha256_digest32(@utf8.encode(body_with_header)).to_hex()
  let full = body_with_header +
    "SHA256|" +
    checksum +
    "\nEND_SELUNE_CUSTODY_JOURNAL_V2|" +
    total_entries.to_string() +
    "|" +
    seq.to_string() +
    "\n"
  @utf8.encode(full)
}

///|
test "whitebox: internal HMAC-SHA256 matches RFC 4231 Case 2 vector bit-for-bit" {
  let key = bytes_to_fixed(@utf8.encode("Jefe"))
  let msg = @utf8.encode("what do ya want for nothing?")
  let mac = hmac_sha256_internal(key, msg)
  let digest = @crypto_types.Digest32::from_fixed(mac).unwrap()
  assert_eq(
    digest.to_hex(),
    "5bdcc146bf60754e6a042426089575c75a003f089d2739839dec58b964ec3843",
  )
}

///|
test "whitebox: slot secret bytes and import envelope are overwritten with zeros on import, rotate, revoke, and close" {
  let sink = MemoryJournalSink::new()
  let prov = KeyProvider::new_software("sw-wb", "signer-wb", sink)
  let auth = ProviderImportAuthority::issue("sw-wb", "ops-import")
  let pol = wb_policy("wb-zero-key", @crypto_types.Ed25519Pure, [
    @crypto_types.Sign,
    @crypto_types.Verify,
  ])
  let raw = @utf8.encode("SUPER_SECRET_MATERIAL_DO_NOT_LEAK_32B")
  let env = KeyImportEnvelope::seal_for_import(pol, raw)
  let h1 = prov.import_key_material(auth, env)

  // Transient import envelope buffer must be zeroized immediately after import
  let mut env_acc = 0
  for b in env.raw_material {
    env_acc = env_acc | b.to_int()
  }
  assert_eq(env_acc, 0)

  // Live slot 0 holds non-zero secret
  let mut live_acc = 0
  for b in prov.slots[0].secret {
    live_acc = live_acc | b.to_int()
  }
  assert_true(live_acc != 0)

  // Rotate: old slot 0 must be zeroized and marked !live
  let h2 = prov.rotate_key(h1, wb_seed(b'\x11'))
  let mut old_acc = 0
  for b in prov.slots[0].secret {
    old_acc = old_acc | b.to_int()
  }
  assert_eq(old_acc, 0)
  assert_false(prov.slots[0].live)

  // Revoke h2: slot 1 must be zeroized and marked revoked
  prov.revoke_key(h2)
  let mut rev_acc = 0
  for b in prov.slots[1].secret {
    rev_acc = rev_acc | b.to_int()
  }
  assert_eq(rev_acc, 0)
  assert_true(prov.slots[1].custody_policy.policy.revoked)

  // Create another key and close handle: slot 2 must be zeroized
  let pol2 : KeyCustodyPolicy = {
    ..pol,
    policy: { ..pol.policy, key_id: "wb-close-key" },
  }
  let h3 = prov.create_key(pol2, wb_seed(b'\x22'))
  prov.close_handle(h3)
  let mut close_acc = 0
  for b in prov.slots[2].secret {
    close_acc = close_acc | b.to_int()
  }
  assert_eq(close_acc, 0)
  assert_false(prov.slots[2].live)
}

///|
test "whitebox RB-17: missing DurableJournalSink refuses execution fail-closed and forged duplicate records are rejected" {
  let sink = MemoryJournalSink::new()
  let prov = KeyProvider::new_software("sw-nosink", "signer-nosink", sink)
  let pol = wb_policy("nosink-key", @crypto_types.Ed25519Pure, [
    @crypto_types.Sign,
  ])
  let h = prov.create_key(pol, wb_seed(b'\x33'))
  let seq_before = prov.journal_sequence_u64()
  let msg = @utf8.encode("must-not-execute-without-sink")
  let intent = compute_operation_intent_digest(
    @crypto_types.Sign,
    "nosink-key",
    1L,
    None,
    msg,
  )

  let prov_no_sink : KeyProvider = { ..prov, sink: None }
  let mut emitted = false
  let mut refused_missing_sink = false
  try {
    let _ = prov_no_sink.execute_operation(
      h,
      {
        request_id: "req-missing-sink",
        intent_digest: intent,
        key_id: "nosink-key",
        key_epoch: 1L,
      },
      @crypto_types.Sign,
      msg,
      SoftwareKeyUse,
    )
    emitted = true
  } catch {
    CustodyRejected(code~, reason~, ..) =>
      refused_missing_sink = code == @crypto_types.UnresolvedProviderOutcome &&
        reason == "missing_durable_journal_sink"
    _ => ()
  }
  assert_false(emitted)
  assert_true(refused_missing_sink)
  assert_eq(prov_no_sink.journal_sequence_u64(), seq_before)
  assert_true(prov_no_sink.lookup_journal_request("req-missing-sink") is None)

  // Forged snapshots with VALID SHA-256 checksum & counts but DUPLICATE KEY / NONCE / REQ MUST fail!
  let phys = "1111111111111111111111111111111111111111111111111111111111111111"
  let dup_key_body = "SELUNE_CUSTODY_JOURNAL_V2|2|2|2|0|0|2\n" +
    "KEY|k1|" +
    phys +
    "|1|0\n" +
    "KEY|k1|" +
    phys +
    "|1|0\n"
  let mut dup_key_rejected = false
  try {
    let _ = CustodyJournal::import_framed_bytes(
      frame_forged_body(dup_key_body, 2, 2UL),
    )
  } catch {
    err => dup_key_rejected = err.error_code() == @crypto_types.ConflictDetected
  }
  assert_true(dup_key_rejected)

  // Duplicate NONCE with uppercase vs lowercase hex MUST collide & be rejected!
  let dup_nonce_body = "SELUNE_CUSTODY_JOURNAL_V2|2|3|0|2|0|2\n" +
    "NONCE|k1|" +
    phys +
    "|1|aabbccdd0011223344556677|r1\n" +
    "NONCE|k1|" +
    phys +
    "|1|AABBCCDD0011223344556677|r2\n"
  let mut dup_nonce_rejected = false
  try {
    let _ = CustodyJournal::import_framed_bytes(
      frame_forged_body(dup_nonce_body, 2, 3UL),
    )
  } catch {
    err =>
      dup_nonce_rejected = err.error_code() == @crypto_types.ConflictDetected
  }
  assert_true(dup_nonce_rejected)

  // Duplicate REQ ID MUST be rejected!
  let dup_req_body = "SELUNE_CUSTODY_JOURNAL_V2|2|4|0|0|2|2\n" +
    "REQ|r1|" +
    phys +
    "|k1|1|Sign|-|" +
    phys +
    "|1|p1|1|UNRESOLVED|timeout\n" +
    "REQ|r1|" +
    phys +
    "|k1|1|Sign|-|" +
    phys +
    "|1|p1|1|UNRESOLVED|timeout\n"
  let mut dup_req_rejected = false
  try {
    let _ = CustodyJournal::import_framed_bytes(
      frame_forged_body(dup_req_body, 2, 4UL),
    )
  } catch {
    err => dup_req_rejected = err.error_code() == @crypto_types.ConflictDetected
  }
  assert_true(dup_req_rejected)
}

///|
test "whitebox SCR-022 & SCR-035: post-dispatch unresolved outcome persists across restart, blocks redispatch & reimport nonce reuse, and enforces recall fencing" {
  let raw_key = @utf8.encode("DURABLE_CUSTODY_KEY_MATERIAL_32B")
  let sim_tok = SimulatedTokenProfile::default_eddsa_sim(0, "sim-restart-tok")
  // Call 1: import_key_material; Call 2: record_pending (SUCCEEDS); Call 3: post-outcome (FAILS -> Unresolved!)
  let sink : WbControlledSink = {
    high_water: 0UL,
    latest: None,
    calls: 0,
    fail_on_call: 3,
  }
  let prov1 = KeyProvider::new_simulated_token(
    "sim-durable", "signer-node-1", sim_tok, sink,
  )
  prov1.token_login(true)
  let sched1 = IsolatedCapacityScheduler::new(2, 4, 2, 2)
  let auth1 = ProviderImportAuthority::issue("sim-durable", "bootstrap")
  let pol = wb_policy("tx-signer", @crypto_types.Ed25519Pure, [
    @crypto_types.Sign,
    @crypto_types.Verify,
  ])
  let h1 = prov1.import_key_material(
    auth1,
    KeyImportEnvelope::seal_for_import(pol, raw_key),
  )

  let payload = @utf8.encode("spend-intent-001")
  let nonce1 : @crypto_types.NonceIdentity = {
    key_id: "tx-signer",
    key_epoch: 1L,
    nonce_hex: "aabbccdd0011223344556677",
  }
  let req1 : @crypto_types.RequestIdentity = {
    request_id: "req-post-dispatch-01",
    intent_digest: compute_operation_intent_digest(
      @crypto_types.Sign,
      "tx-signer",
      1L,
      Some(nonce1),
      payload,
    ),
    key_id: "tx-signer",
    key_epoch: 1L,
  }

  // Post-outcome sink failure leaves entry Unresolved and suppresses output!
  let mut post_fail_unresolved = false
  try {
    let _ = prov1.execute_operation(
      h1,
      req1,
      @crypto_types.Sign,
      payload,
      SoftwareKeyUse,
      nonce=Some(nonce1),
      holder_epoch=5L,
      scheduler=Some(sched1),
    )
  } catch {
    err =>
      post_fail_unresolved = err.error_code() ==
        @crypto_types.UnresolvedProviderOutcome
  }
  assert_true(post_fail_unresolved)
  assert_eq(prov1.unresolved_count(), 1)
  assert_eq(sched1.metrics().secret_held_unresolved, 1)
  assert_eq(sched1.metrics().secret_available, 1)

  // Clear sink failure; automatic redispatch BEFORE restart MUST be refused!
  sink.fail_on_call = 0
  let mut pre_restart_redispatch_denied = false
  try {
    let _ = prov1.execute_operation(
      h1,
      req1,
      @crypto_types.Sign,
      payload,
      SoftwareKeyUse,
      nonce=Some(nonce1),
      holder_epoch=5L,
      scheduler=Some(sched1),
    )
  } catch {
    err =>
      pre_restart_redispatch_denied = err.error_code() ==
        @crypto_types.UnresolvedProviderOutcome
  }
  assert_true(pre_restart_redispatch_denied)

  // Restart from the sink's persisted pre-dispatch snapshot (which holds Pending -> promoted to Unresolved!)
  let durable_snapshot = sink.latest.unwrap()
  let prov2 = KeyProvider::import_journal_snapshot(
    "sim-durable",
    "signer-node-1",
    SimulatedTokenBackend(sim_tok),
    durable_snapshot,
    sink,
  )
  prov2.token_login(true)
  let sched2 = IsolatedCapacityScheduler::new(2, 4, 2, 2)
  prov2.sync_unresolved_reservations(sched2)
  assert_eq(prov2.unresolved_count(), 1)
  assert_eq(sched2.metrics().secret_held_unresolved, 1)
  assert_eq(sched2.metrics().secret_available, 1)

  let h2 = prov2.import_key_material(
    auth1,
    KeyImportEnvelope::seal_for_import(pol, raw_key),
  )

  // 1) Automatic redispatch AFTER restart MUST be refused!
  let mut post_restart_redispatch_denied = false
  try {
    let _ = prov2.execute_operation(
      h2,
      req1,
      @crypto_types.Sign,
      payload,
      SoftwareKeyUse,
      nonce=Some(nonce1),
      holder_epoch=5L,
      scheduler=Some(sched2),
    )
  } catch {
    err =>
      post_restart_redispatch_denied = err.error_code() ==
        @crypto_types.UnresolvedProviderOutcome
  }
  assert_true(post_restart_redispatch_denied)

  // 2) New one-use op on same (key_id, key_epoch) MUST be blocked until reconciled
  let nonce2 : @crypto_types.NonceIdentity = {
    key_id: "tx-signer",
    key_epoch: 1L,
    nonce_hex: "ffeeddcc9988776655443322",
  }
  let req2 : @crypto_types.RequestIdentity = {
    request_id: "req-new-while-unresolved",
    intent_digest: compute_operation_intent_digest(
      @crypto_types.Sign,
      "tx-signer",
      1L,
      Some(nonce2),
      b"next-tx",
    ),
    key_id: "tx-signer",
    key_epoch: 1L,
  }
  let mut new_one_use_blocked = false
  try {
    let _ = prov2.execute_operation(
      h2,
      req2,
      @crypto_types.Sign,
      b"next-tx",
      SoftwareKeyUse,
      nonce=Some(nonce2),
      holder_epoch=6L,
      scheduler=Some(sched2),
    )
  } catch {
    err =>
      new_one_use_blocked = err.error_code() ==
        @crypto_types.UnresolvedProviderOutcome
  }
  assert_true(new_one_use_blocked)

  // 3) Reimporting same raw key under DIFFERENT alias MUST reject reusing nonce1 (even UPPERCASE!)
  let alias_pol = wb_policy(
    "tx-signer-reimported-alias",
    @crypto_types.Ed25519Pure,
    [@crypto_types.Sign],
  )
  let h_alias = prov2.import_key_material(
    auth1,
    KeyImportEnvelope::seal_for_import(alias_pol, raw_key),
  )
  let upper_nonce_alias : @crypto_types.NonceIdentity = {
    key_id: "tx-signer-reimported-alias",
    key_epoch: 1L,
    nonce_hex: "AABBCCDD0011223344556677",
  }
  let mut physical_nonce_reuse_denied = false
  try {
    let _ = prov2.execute_operation(
      h_alias,
      {
        request_id: "req-reimport-nonce-reuse",
        intent_digest: compute_operation_intent_digest(
          @crypto_types.Sign,
          "tx-signer-reimported-alias",
          1L,
          Some(upper_nonce_alias),
          b"alias-tx",
        ),
        key_id: "tx-signer-reimported-alias",
        key_epoch: 1L,
      },
      @crypto_types.Sign,
      b"alias-tx",
      SoftwareKeyUse,
      nonce=Some(upper_nonce_alias),
    )
  } catch {
    err =>
      physical_nonce_reuse_denied = err.error_code() ==
        @crypto_types.NonceAlreadyReserved
  }
  assert_true(physical_nonce_reuse_denied)

  // 4) Stale old-holder reconciliation attempt (recall epoch 4 < holder epoch 5) MUST be fenced
  let mut stale_recall_fenced = false
  try {
    let _ = prov2.reconcile_unresolved(
      req1.request_id,
      ConfirmAborted(@crypto_types.UnresolvedProviderOutcome),
      {
        operator_id: "old-holder",
        fresh_recall_epoch: 4L,
        reason: "stale_attempt",
      },
      scheduler=Some(sched2),
    )
  } catch {
    err => stale_recall_fenced = err.error_code() == @crypto_types.StaleTicket
  }
  assert_true(stale_recall_fenced)

  // 5) Authorized reconciliation resolves req1, persists to sink, and frees secret slot
  let rec = prov2.reconcile_unresolved(
    req1.request_id,
    ConfirmAborted(@crypto_types.UnresolvedProviderOutcome),
    {
      operator_id: "custody-operator",
      fresh_recall_epoch: 6L,
      reason: "audit_confirmed_not_signed",
    },
    scheduler=Some(sched2),
  )
  assert_eq(
    rec.outcome,
    @crypto_types.Rejected(@crypto_types.UnresolvedProviderOutcome),
  )
  assert_eq(prov2.unresolved_count(), 0)
  assert_eq(sched2.metrics().secret_held_unresolved, 0)
  assert_eq(sched2.metrics().secret_available, 2)

  // 6) Spent nonce1 remains permanently reserved while fresh nonce2 succeeds
  let ok_after_rec = prov2.execute_operation(
    h2,
    req2,
    @crypto_types.Sign,
    b"next-tx",
    SoftwareKeyUse,
    nonce=Some(nonce2),
    holder_epoch=6L,
    scheduler=Some(sched2),
  )
  assert_eq(ok_after_rec.key_epoch, 1L)
  assert_eq(sched2.metrics().secret_available, 2)
}

///|
test "whitebox SCR-022 & SCR-035: session failure & unavailable states and public-queue saturation isolation" {
  let sim_tok = SimulatedTokenProfile::default_eddsa_sim(3, "sim-session-loss")
  let sink : WbControlledSink = {
    high_water: 0UL,
    latest: None,
    calls: 0,
    fail_on_call: 0,
  }
  let prov = KeyProvider::new_simulated_token(
    "sim-loss", "signer-loss", sim_tok, sink,
  )
  prov.token_login(true)
  let key_a = prov.create_key(
    wb_policy("loss-key-a", @crypto_types.Ed25519Pure, [@crypto_types.Sign]),
    wb_seed(b'\x44'),
  )
  let key_b = prov.create_key(
    wb_policy("loss-key-b", @crypto_types.Ed25519Pure, [@crypto_types.Sign]),
    wb_seed(b'\x55'),
  )

  // Unavailable session fails pre-dispatch without creating journal entry
  prov.session_state = Unavailable("bus_offline")
  let msg = @utf8.encode("session-drop-payload")
  let intent_a = compute_operation_intent_digest(
    @crypto_types.Sign,
    "loss-key-a",
    1L,
    None,
    msg,
  )
  let mut unavail_err = false
  try {
    let _ = prov.execute_operation(
      key_a,
      {
        request_id: "req-unavail-pre",
        intent_digest: intent_a,
        key_id: "loss-key-a",
        key_epoch: 1L,
      },
      @crypto_types.Sign,
      msg,
      SoftwareKeyUse,
    )
  } catch {
    err => unavail_err = err.error_code() == @crypto_types.ForbiddenCapability
  }
  assert_true(unavail_err)
  assert_true(prov.lookup_journal_request("req-unavail-pre") is None)

  // SessionFailed state rejects operations until re-authenticated via token_login
  prov.session_state = SessionFailed("sim_device_removed")
  let mut sess_failed_err = false
  try {
    let _ = prov.execute_operation(
      key_a,
      {
        request_id: "req-sess-failed",
        intent_digest: intent_a,
        key_id: "loss-key-a",
        key_epoch: 1L,
      },
      @crypto_types.Sign,
      msg,
      SoftwareKeyUse,
    )
  } catch {
    err =>
      sess_failed_err = err.error_code() ==
        @crypto_types.UnresolvedProviderOutcome
  }
  assert_true(sess_failed_err)
  prov.token_login(true)

  // Saturate public queue while key_a suffers post-outcome persist failure & key_b rotates/signs
  let sched = IsolatedCapacityScheduler::new(2, 4, 2, 2)
  sched.submit_public_work("p1")
  sched.submit_public_work("p2")
  sched.submit_public_work("p3")
  sched.submit_public_work("p4")
  assert_true(sched.metrics().public_saturated)

  // Fail on the post-outcome persist of key_a (current calls + 2)
  sink.fail_on_call = sink.calls + 2
  let mut unresolved_a = false
  try {
    let _ = prov.execute_operation(
      key_a,
      {
        request_id: "req-iso-unresolved-a",
        intent_digest: intent_a,
        key_id: "loss-key-a",
        key_epoch: 1L,
      },
      @crypto_types.Sign,
      msg,
      SoftwareKeyUse,
      scheduler=Some(sched),
    )
  } catch {
    err =>
      unresolved_a = err.error_code() == @crypto_types.UnresolvedProviderOutcome
  }
  assert_true(unresolved_a)
  assert_eq(sched.metrics().secret_held_unresolved, 1)
  assert_eq(sched.metrics().secret_available, 1)

  // Clear sink failure: key_b rotates & signs cleanly using remaining isolated secret slot
  // even while public queue stays 100% saturated!
  sink.fail_on_call = 0
  let key_b_ep2 = prov.rotate_key(key_b, wb_seed(b'\x66'))
  let intent_b2 = compute_operation_intent_digest(
    @crypto_types.Sign,
    "loss-key-b",
    2L,
    None,
    b"tx-b-ep2",
  )
  let res_b = prov.execute_operation(
    key_b_ep2,
    {
      request_id: "req-b-while-pub-saturated",
      intent_digest: intent_b2,
      key_id: "loss-key-b",
      key_epoch: 2L,
    },
    @crypto_types.Sign,
    b"tx-b-ep2",
    SoftwareKeyUse,
    scheduler=Some(sched),
  )
  assert_eq(res_b.key_epoch, 2L)
  assert_true(sched.metrics().public_saturated)
}
