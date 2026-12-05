// Whitebox tests verifying internal cryptographic parity, slot zeroization,
// fail-closed missing-sink guards, V3 keyed duplicate-record rejection,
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
  mut anchor : DurableAnchor?
  mut latest : Bytes?
  mut calls : Int32
  mut fail_on_call : Int32
}

///|
#warnings("-result_error_return")
impl DurableJournalSink for WbControlledSink with fn persist_snapshot(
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
  let candidate = match extract_anchor_from_snapshot_bytes(snapshot_bytes) {
    Some(a) => a
    None =>
      return Err(
        CustodyRejected(
          code=@crypto_types.InvalidEncoding,
          key_id="",
          request_id="",
          reason="wb_sink_unframed_snapshot",
        ),
      )
  }
  match self.anchor {
    Some(cur) =>
      if sequence < cur.high_water_seq {
        return Err(
          CustodyRejected(
            code=@crypto_types.StaleTicket,
            key_id="",
            request_id="",
            reason="wb_sink_rollback_rejected",
          ),
        )
      }
    None => ()
  }
  self.anchor = Some(candidate)
  self.latest = Some(snapshot_bytes)
  Ok(())
}

///|
impl DurableJournalSink for WbControlledSink with fn high_water_sequence(self) {
  match self.anchor {
    Some(a) => a.high_water_seq
    None => 0UL
  }
}

///|
impl DurableJournalSink for WbControlledSink with fn latest_snapshot(self) {
  self.latest
}

///|
#warnings("-result_error_return")
impl DurableJournalSink for WbControlledSink with fn read_anchor(self) {
  Ok(self.anchor)
}

///|
fn frame_forged_v3_body(
  body_with_header : String,
  total_entries : Int32,
  seq : UInt64,
  seed : Bytes,
) -> Bytes raise CustodyError {
  let key = derive_standalone_journal_auth_key(seed)
  let mac = compute_journal_hmac(key, body_with_header).to_hex()
  zeroize_fixed(key)
  let full = body_with_header +
    "HMAC|" +
    mac +
    "\nEND_SELUNE_CUSTODY_JOURNAL_V3|" +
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
  let prov = KeyProvider::new_software(
    "sw-wb",
    "signer-wb",
    sink,
    auth_seed=Some(wb_seed(b'\x01')),
  )
  let auth = ProviderImportAuthority::issue("sw-wb", "ops-import")
  let pol = wb_policy("wb-zero-key", @crypto_types.Ed25519Pure, [
    @crypto_types.Sign,
    @crypto_types.Verify,
  ])
  let raw = @utf8.encode("SUPER_SECRET_MATERIAL_DO_NOT_LEAK_32B")
  let env = KeyImportEnvelope::seal_for_import(pol, raw)
  let h1 = prov.import_key_material(auth, env)

  let mut env_acc = 0
  for b in env.raw_material {
    env_acc = env_acc | b.to_int()
  }
  assert_eq(env_acc, 0)

  let mut live_acc = 0
  for b in prov.slots[0].secret {
    live_acc = live_acc | b.to_int()
  }
  assert_true(live_acc != 0)

  let h2 = prov.rotate_key(h1, wb_seed(b'\x11'))
  let mut old_acc = 0
  for b in prov.slots[0].secret {
    old_acc = old_acc | b.to_int()
  }
  assert_eq(old_acc, 0)
  assert_false(prov.slots[0].live)

  prov.revoke_key(h2)
  let mut rev_acc = 0
  for b in prov.slots[1].secret {
    rev_acc = rev_acc | b.to_int()
  }
  assert_eq(rev_acc, 0)
  assert_true(prov.slots[1].custody_policy.policy.revoked)

  let pol2 : KeyCustodyPolicy = {
    ..pol,
    policy: { ..pol.policy, key_id: "wb-close-key", },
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
test "whitebox RB-17: missing DurableJournalSink refuses execution fail-closed and forged V3 duplicate/chain records are rejected" {
  let j_seed = wb_seed(b'\x02')
  let sink = MemoryJournalSink::new()
  let prov = KeyProvider::new_software(
    "sw-nosink",
    "signer-nosink",
    sink,
    auth_seed=Some(j_seed),
  )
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

  let prov_no_sink : KeyProvider = { ..prov, sink: None, }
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

  // Standalone CustodyJournal::new_with_seed round-trip + duplicate rejection under valid keyed HMAC
  let standalone = CustodyJournal::new_with_seed(j_seed)
  let _ = standalone.export_framed_bytes()

  let lineage = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
  let zero64 = "0000000000000000000000000000000000000000000000000000000000000000"
  let phys = "1111111111111111111111111111111111111111111111111111111111111111"
  let dup_key_body = "SELUNE_CUSTODY_JOURNAL_V3|3|" +
    lineage +
    "|2|" +
    zero64 +
    "|2|0|0|0|2\n" +
    "KEY|k1|" +
    phys +
    "|1|0\n" +
    "KEY|k1|" +
    phys +
    "|1|0\n"
  let mut dup_key_rejected = false
  try {
    let _ = CustodyJournal::import_framed_bytes(
      frame_forged_v3_body(dup_key_body, 2, 2UL, j_seed),
      j_seed,
    )
  } catch {
    err => dup_key_rejected = err.error_code() == @crypto_types.ConflictDetected
  }
  assert_true(dup_key_rejected)

  let dup_nonce_body = "SELUNE_CUSTODY_JOURNAL_V3|3|" +
    lineage +
    "|3|" +
    zero64 +
    "|0|2|0|0|2\n" +
    "NONCE|k1|" +
    phys +
    "|1|aabbccdd0011223344556677|r1\n" +
    "NONCE|k1|" +
    phys +
    "|1|AABBCCDD0011223344556677|r2\n"
  let mut dup_nonce_rejected = false
  try {
    let _ = CustodyJournal::import_framed_bytes(
      frame_forged_v3_body(dup_nonce_body, 2, 3UL, j_seed),
      j_seed,
    )
  } catch {
    err =>
      dup_nonce_rejected = err.error_code() == @crypto_types.ConflictDetected
  }
  assert_true(dup_nonce_rejected)

  let dup_req_body = "SELUNE_CUSTODY_JOURNAL_V3|3|" +
    lineage +
    "|4|" +
    zero64 +
    "|0|0|2|0|2\n" +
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
      frame_forged_v3_body(dup_req_body, 2, 4UL, j_seed),
      j_seed,
    )
  } catch {
    err => dup_req_rejected = err.error_code() == @crypto_types.ConflictDetected
  }
  assert_true(dup_req_rejected)

  let bad_chain_body = "SELUNE_CUSTODY_JOURNAL_V3|3|" +
    lineage +
    "|5|" +
    phys +
    "|0|0|0|2|2\n" +
    "CHAIN|3|" +
    phys +
    "\nCHAIN|2|" +
    phys +
    "\n"
  let mut bad_chain_rejected = false
  try {
    let _ = CustodyJournal::import_framed_bytes(
      frame_forged_v3_body(bad_chain_body, 2, 5UL, j_seed),
      j_seed,
    )
  } catch {
    err =>
      bad_chain_rejected = err.error_code() == @crypto_types.ConflictDetected
  }
  assert_true(bad_chain_rejected)
}

///|
test "whitebox SCR-022 & SCR-035: post-dispatch unresolved outcome persists across restart, blocks redispatch & reimport nonce reuse, and enforces recall fencing" {
  let raw_key = @utf8.encode("DURABLE_CUSTODY_KEY_MATERIAL_32B")
  let j_seed = wb_seed(b'\x03')
  let sim_tok = SimulatedTokenProfile::default_eddsa_sim(0, "sim-restart-tok")
  let sink : WbControlledSink = {
    anchor: None,
    latest: None,
    calls: 0,
    fail_on_call: 3,
  }
  let prov1 = KeyProvider::new_simulated_token(
    "sim-durable",
    "signer-node-1",
    sim_tok,
    sink,
    auth_seed=Some(j_seed),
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
  let stale_transfer_4 = prov1.record_holder_transfer(4L)
  let old_holder_cred = prov1.issue_reconciliation_credential("old-holder")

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

  let durable_snapshot = sink.latest.unwrap()
  let prov2 = KeyProvider::import_journal_snapshot(
    "sim-durable",
    "signer-node-1",
    SimulatedTokenBackend(sim_tok),
    durable_snapshot,
    sink,
    auth_seed=Some(j_seed),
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

  let mut stale_recall_fenced = false
  try {
    let stale_auth = old_holder_cred.authorize_reconciliation(
      stale_transfer_4,
      "stale_attempt",
    )
    let _ = prov2.reconcile_unresolved(
      req1.request_id,
      ConfirmAborted(@crypto_types.UnresolvedProviderOutcome),
      stale_auth,
      scheduler=Some(sched2),
    )
  } catch {
    err => stale_recall_fenced = err.error_code() == @crypto_types.StaleTicket
  }
  assert_true(stale_recall_fenced)

  // D2: holder-transfer epoch regression below observed entry epoch 5L is rejected!
  let mut transfer_regression_denied = false
  try {
    let _ = prov2.record_holder_transfer(4L)
  } catch {
    err =>
      transfer_regression_denied = err.error_code() == @crypto_types.StaleTicket
  }
  assert_true(transfer_regression_denied)

  let op_cred = prov2.issue_reconciliation_credential("custody-operator")
  let transfer_6 = prov2.record_holder_transfer(6L)
  let rec_auth = op_cred.authorize_reconciliation(
    transfer_6,
    "audit_confirmed_not_signed",
  )
  let rec = prov2.reconcile_unresolved(
    req1.request_id,
    ConfirmAborted(@crypto_types.UnresolvedProviderOutcome),
    rec_auth,
    scheduler=Some(sched2),
  )
  assert_eq(
    rec.outcome,
    @crypto_types.Rejected(@crypto_types.UnresolvedProviderOutcome),
  )
  assert_eq(prov2.unresolved_count(), 0)
  assert_eq(sched2.metrics().secret_held_unresolved, 0)
  assert_eq(sched2.metrics().secret_available, 2)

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
    anchor: None,
    latest: None,
    calls: 0,
    fail_on_call: 0,
  }
  let prov = KeyProvider::new_simulated_token(
    "sim-loss",
    "signer-loss",
    sim_tok,
    sink,
    auth_seed=Some(wb_seed(b'\x04')),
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

  let sched = IsolatedCapacityScheduler::new(2, 4, 2, 2)
  sched.submit_public_work("p1")
  sched.submit_public_work("p2")
  sched.submit_public_work("p3")
  sched.submit_public_work("p4")
  assert_true(sched.metrics().public_saturated)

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

///|
priv struct WbFailingTestSink {
  mut high_water : UInt64
  mut latest : Bytes?
  mut calls : Int32
  mut fail_on_call : Int32
}

///|
#warnings("-result_error_return")
impl DurableJournalSink for WbFailingTestSink with fn persist_snapshot(
  self,
  snapshot_bytes,
  sequence,
) {
  self.calls = self.calls + 1
  if self.fail_on_call > 0 && self.calls == self.fail_on_call {
    return Err(CustodyError::sink_failure("injected_sink_io_failure"))
  }
  if sequence < self.high_water {
    return Err(
      CustodyError::rollback_rejected("sink_high_water_rollback_refused"),
    )
  }
  self.high_water = sequence
  self.latest = Some(snapshot_bytes)
  Ok(())
}

///|
impl DurableJournalSink for WbFailingTestSink with fn high_water_sequence(self) {
  self.high_water
}

///|
impl DurableJournalSink for WbFailingTestSink with fn latest_snapshot(self) {
  self.latest
}

///|
priv struct WbNoOpSink {
  mut calls : Int32
}

///|
#warnings("-result_error_return")
impl DurableJournalSink for WbNoOpSink with fn persist_snapshot(
  self,
  _snapshot_bytes,
  _sequence,
) {
  self.calls = self.calls + 1
  Ok(())
}

///|
impl DurableJournalSink for WbNoOpSink with fn high_water_sequence(self) {
  let _ = self.calls
  0UL
}

///|
impl DurableJournalSink for WbNoOpSink with fn latest_snapshot(self) {
  let _ = self.calls
  None
}

///|
priv struct WbPermissiveSink {
  mut high_water : UInt64
  mut latest : Bytes?
}

///|
#warnings("-result_error_return")
impl DurableJournalSink for WbPermissiveSink with fn persist_snapshot(
  self,
  snapshot_bytes,
  sequence,
) {
  self.high_water = sequence
  self.latest = Some(snapshot_bytes)
  Ok(())
}

///|
impl DurableJournalSink for WbPermissiveSink with fn high_water_sequence(self) {
  self.high_water
}

///|
impl DurableJournalSink for WbPermissiveSink with fn latest_snapshot(self) {
  self.latest
}

///|
test "whitebox RB-17: fail-closed DurableJournalSink prevents execution on pre-dispatch failure, suppresses output on post-outcome failure, rejects no-op & permissive re-init, and ConfirmResolved reconciles cleanly" {
  let j_seed = wb_seed(b'\xE1')
  let sink_pre : WbFailingTestSink = {
    high_water: 0UL,
    latest: None,
    calls: 0,
    fail_on_call: 2,
  }
  let sink_pre_trait : &DurableJournalSink = sink_pre
  assert_false(sink_pre_trait.is_persistent_storage())
  let prov_pre = KeyProvider::new_software(
    "prov-sink-pre",
    "signer-sink-pre",
    sink_pre,
    auth_seed=Some(j_seed),
  )
  let h_pre = prov_pre.create_key(
    wb_policy("seal-key", @crypto_types.ChaCha20Poly1305, [@crypto_types.Seal]),
    wb_seed(b'\x11'),
  )
  assert_eq(sink_pre.calls, 1)

  let msg1 = @utf8.encode("confidential-record-1")
  let nonce1 : @crypto_types.NonceIdentity = {
    key_id: "seal-key",
    key_epoch: 1L,
    nonce_hex: "0102030405060708090a0b0c",
  }
  let intent1 = compute_operation_intent_digest(
    @crypto_types.Seal,
    "seal-key",
    1L,
    Some(nonce1),
    msg1,
  )
  let mut emitted_on_pre_fail = false
  let mut pre_fail_caught = false
  try {
    let _ = prov_pre.execute_operation(
      h_pre,
      {
        request_id: "req-pre-sink-fail",
        intent_digest: intent1,
        key_id: "seal-key",
        key_epoch: 1L,
      },
      @crypto_types.Seal,
      msg1,
      SoftwareKeyUse,
      nonce=Some(nonce1),
    )
    emitted_on_pre_fail = true
  } catch {
    err =>
      pre_fail_caught = err.error_code() ==
        @crypto_types.UnresolvedProviderOutcome
  }
  assert_false(emitted_on_pre_fail)
  assert_true(pre_fail_caught)
  assert_eq(sink_pre.calls, 2)
  assert_true(prov_pre.lookup_journal_request("req-pre-sink-fail") is None)

  let sink_post : WbFailingTestSink = {
    high_water: 0UL,
    latest: None,
    calls: 0,
    fail_on_call: 3,
  }
  let prov_post = KeyProvider::new_software(
    "prov-sink-post",
    "signer-sink-post",
    sink_post,
    auth_seed=Some(j_seed),
  )
  let sched_post = IsolatedCapacityScheduler::new(1, 2, 1, 2)
  let h_post = prov_post.create_key(
    wb_policy("seal-key", @crypto_types.ChaCha20Poly1305, [@crypto_types.Seal]),
    wb_seed(b'\x12'),
  )
  let mut emitted_on_post_fail = false
  let mut post_fail_caught = false
  try {
    let _ = prov_post.execute_operation(
      h_post,
      {
        request_id: "req-post-sink-fail",
        intent_digest: intent1,
        key_id: "seal-key",
        key_epoch: 1L,
      },
      @crypto_types.Seal,
      msg1,
      SoftwareKeyUse,
      nonce=Some(nonce1),
      scheduler=Some(sched_post),
    )
    emitted_on_post_fail = true
  } catch {
    err =>
      post_fail_caught = err.error_code() ==
        @crypto_types.UnresolvedProviderOutcome
  }
  assert_false(emitted_on_post_fail)
  assert_true(post_fail_caught)
  assert_eq(sink_post.calls, 3)
  assert_eq(prov_post.unresolved_count(), 1)
  assert_eq(sched_post.metrics().secret_held_unresolved, 1)

  sink_post.fail_on_call = 0
  let confirmed_digest = compute_operation_intent_digest(
    @crypto_types.Seal,
    "seal-key",
    1L,
    Some(nonce1),
    b"confirmed-device-output",
  )
  let post_op_cred = prov_post.issue_reconciliation_credential(
    "custody-recovery-op",
  )
  let post_transfer_2 = prov_post.record_holder_transfer(2L)
  let post_rec_auth = post_op_cred.authorize_reconciliation(
    post_transfer_2,
    "confirmed_completed_on_device",
  )
  let rec = prov_post.reconcile_unresolved(
    "req-post-sink-fail",
    ConfirmResolved(confirmed_digest),
    post_rec_auth,
    scheduler=Some(sched_post),
  )
  assert_eq(rec.outcome, @crypto_types.Resolved(confirmed_digest))
  assert_eq(prov_post.unresolved_count(), 0)
  assert_eq(sched_post.metrics().secret_held_unresolved, 0)
  assert_eq(sched_post.metrics().secret_available, 2)

  // PROBE B: no-op sink returning Ok(()) without storing anchor is rejected by read-back verification
  let noop : WbNoOpSink = { calls: 0, }
  let prov_noop = KeyProvider::new_software(
    "prov-noop",
    "s-noop",
    noop,
    auth_seed=Some(wb_seed(b'\xB1')),
  )
  let mut noop_create_denied = false
  try {
    let _ = prov_noop.create_key(
      wb_policy("k-noop", @crypto_types.ChaCha20Poly1305, [@crypto_types.Seal]),
      wb_seed(b'\xB3'),
    )
  } catch {
    err =>
      noop_create_denied = err.error_code() ==
        @crypto_types.UnresolvedProviderOutcome
  }
  assert_true(noop_create_denied)
  assert_eq(noop.calls, 1)

  // PROBE D: provider-side check refuses new_software on already-initialized WbPermissiveSink
  let perm : WbPermissiveSink = { high_water: 0UL, latest: None, }
  let p_perm = KeyProvider::new_software(
    "prov-d",
    "s-d",
    perm,
    auth_seed=Some(wb_seed(b'\xB1')),
  )
  let _ = p_perm.create_key(
    wb_policy("k-d", @crypto_types.Ed25519Pure, [@crypto_types.Sign]),
    wb_seed(b'\xB4'),
  )
  let mut provider_reinit_rejected = false
  try {
    let _ = KeyProvider::new_software(
      "prov-d",
      "s-d",
      perm,
      auth_seed=Some(wb_seed(b'\xB1')),
    )
  } catch {
    err =>
      provider_reinit_rejected = err.error_code() ==
        @crypto_types.ConflictDetected
  }
  assert_true(provider_reinit_rejected)
}

///|
test "whitebox Finding #3 & #5: legacy 10-field revoked snapshot blocks reimport, alias slots zeroized on revoke, and duplicate REVKEY rejected" {
  let j_seed = wb_seed(b'\xD1')
  let raw_mat = @utf8.encode("WB_REVOKED_MATERIAL_32BYTES_0001")
  let phys = compute_key_material_fingerprint(raw_mat).to_hex()

  // 1) Legacy 10-field snapshot containing KEY|k-old|<phys>|1|1 (no REVKEY section)
  //    MUST still seed revoked_physical_keys and reject re-import under a brand-new key_id!
  let lineage = "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"
  let zero64 = "0000000000000000000000000000000000000000000000000000000000000000"
  let legacy_revoked_body = "SELUNE_CUSTODY_JOURNAL_V3|3|" +
    lineage +
    "|1|" +
    zero64 +
    "|1|0|0|0|1\nKEY|k-old|" +
    phys +
    "|1|1\n"
  let legacy_snap = frame_forged_v3_body(legacy_revoked_body, 1, 1UL, j_seed)
  let restored_j = CustodyJournal::import_framed_bytes(legacy_snap, j_seed)
  assert_true(restored_j.is_physical_key_revoked(phys))
  assert_eq(restored_j.revocation_count(), 1)
  assert_eq(restored_j.revoked_physical_keys(), [phys])

  // 2) Duplicate REVKEY record inside an 11-field snapshot MUST be rejected with ConflictDetected
  let dup_revkey_body = "SELUNE_CUSTODY_JOURNAL_V3|3|" +
    lineage +
    "|2|" +
    zero64 +
    "|0|0|0|0|2|2\nREVKEY|" +
    phys +
    "\nREVKEY|" +
    phys +
    "\n"
  let mut dup_revkey_rejected = false
  try {
    let _ = CustodyJournal::import_framed_bytes(
      frame_forged_v3_body(dup_revkey_body, 2, 2UL, j_seed),
      j_seed,
    )
  } catch {
    err =>
      dup_revkey_rejected = err.error_code() == @crypto_types.ConflictDetected
  }
  assert_true(dup_revkey_rejected)

  // 3) Revoking one handle MUST zeroize ALL in-memory alias slots holding the same material
  //    AND reject re-import under a fresh key_id while zeroizing the rejected envelope!
  let sink = MemoryJournalSink::new()
  let prov = KeyProvider::new_software(
    "wb-rev-prov",
    "wb-rev-signer",
    sink,
    auth_seed=Some(j_seed),
  )
  let auth = ProviderImportAuthority::issue("wb-rev-prov", "wb-ops")
  let h1 = prov.import_key_material(
    auth,
    KeyImportEnvelope::seal_for_import(
      wb_policy("wb-k1", @crypto_types.Ed25519Pure, [@crypto_types.Sign]),
      raw_mat,
    ),
  )
  let _h2 = prov.import_key_material(
    auth,
    KeyImportEnvelope::seal_for_import(
      wb_policy("wb-k2", @crypto_types.Ed25519Pure, [@crypto_types.Sign]),
      raw_mat,
    ),
  )
  assert_eq(prov.slots.length(), 2)
  prov.revoke_key(h1)
  for s in prov.slots {
    assert_false(s.live)
    assert_true(s.custody_policy.policy.revoked)
    let mut acc = 0
    for b in s.secret {
      acc = acc | b.to_int()
    }
    assert_eq(acc, 0)
  }
  let bad_env = KeyImportEnvelope::seal_for_import(
    wb_policy("wb-k3-fresh", @crypto_types.Ed25519Pure, [@crypto_types.Sign]),
    raw_mat,
  )
  let mut fresh_id_rejected = false
  try {
    let _ = prov.import_key_material(auth, bad_env)
  } catch {
    err => fresh_id_rejected = err.error_code() == @crypto_types.RevokedKey
  }
  assert_true(fresh_id_rejected)
  let mut env_acc = 0
  for b in bad_env.raw_material {
    env_acc = env_acc | b.to_int()
  }
  assert_eq(env_acc, 0)
  assert_eq(prov.slots.length(), 2)

  // 4) Legacy unbound KEY fails closed on verify_key_reload_binding (BoundaryMismatch)
  let unbound_j = CustodyJournal::new_with_seed(j_seed)
  let other_phys = compute_key_material_fingerprint(
    @utf8.encode("UNBOUND_LEGACY_KEY_MATERIAL_32BB"),
  ).to_hex()
  unbound_j.upsert_key_meta("legacy-k", other_phys, 1L, false)
  let mut unbound_denied = false
  try {
    let _ = unbound_j.verify_key_reload_binding(
      "legacy-k", other_phys, "secp256k1", "0279be667ef9dcbbac55a06295ce870b07029bfcdb2dce28d959f2815b16f81798",
      false,
    )
  } catch {
    err => unbound_denied = err.error_code() == @crypto_types.BoundaryMismatch
  }
  assert_true(unbound_denied)
}

///|
/// 07-07: Deterministic journal compaction and auto-compaction preserve ALL `REVKEY`
/// revocations, ALL `PersistedKeyBinding` metadata, `high_water_seq`, lineage/chain-tip
/// continuity, ALL `Pending` & `Unresolved` fences, and active-epoch nonce protection.
test "07-07: deterministic journal compaction and auto-compaction preserve revocations, key bindings, and unresolved fences" {
  let seed = wb_seed(b'\x77')
  let sink = MemoryJournalSink::new()
  let j = CustodyJournal::new_with_seed(seed)

  let phys_rev = compute_key_material_fingerprint(
    @utf8.encode("COMPACT_REVOKED_KEY_MATERIAL_32B"),
  ).to_hex()
  let phys_live = compute_key_material_fingerprint(
    @utf8.encode("COMPACT_LIVE_KEY_MATERIAL_32BYTE"),
  ).to_hex()
  let pk_rev = "0279be667ef9dcbbac55a06295ce870b07029bfcdb2dce28d959f2815b16f81798"
  let pk_live = "02c6047f9441ed7d6d3045406e95c07cd85c778e4b8cef3ca7abac09b95c709ee5"

  j.upsert_key_meta_with_binding(
    "k-rev",
    phys_rev,
    1L,
    false,
    curve=Some("secp256k1"),
    public_key_hex=Some(pk_rev),
    allow_prehashed=Some(false),
  )
  j.upsert_key_meta_with_binding(
    "k-live",
    phys_live,
    1L,
    false,
    curve=Some("secp256k1"),
    public_key_hex=Some(pk_live),
    allow_prehashed=Some(true),
  )
  j.flush_to_sink(sink)

  // Add 36 settled requests (forcing chain_history > 32 as well) across both keys.
  for i = 0; i < 36; i = i + 1 {
    let req_id = "compact-req-" + i.to_string()
    let use_rev = i < 6
    let kid = if use_rev { "k-rev" } else { "k-live" }
    let phex = if use_rev { phys_rev } else { phys_live }
    let nhex = sha256_digest32(@utf8.encode("compact-nonce-" + i.to_string())).to_hex()
    let idig = sha256_digest32(@utf8.encode("compact-intent-" + i.to_string()))
    let nident : @crypto_types.NonceIdentity = {
      key_id: kid,
      key_epoch: 1L,
      nonce_hex: nhex,
    }
    j.record_pending(
      { request_id: req_id, intent_digest: idig, key_id: kid, key_epoch: 1L },
      @crypto_types.Sign,
      Some(nident),
      phex,
      1L,
      "prov-compact",
    )
    let _ = j.mark_resolved(req_id, idig)
    j.flush_to_sink(sink)
  }

  // Revoke `k-rev` (`REVKEY`), and add 1 Unresolved + 1 Pending fence on `k-live`.
  j.revoke_physical_key(phys_rev)
  let unres_nonce_hex = sha256_digest32(@utf8.encode("compact-unres-nonce")).to_hex()
  let unres_dig = sha256_digest32(@utf8.encode("compact-unres-intent"))
  j.record_pending(
    {
      request_id: "compact-unres-req",
      intent_digest: unres_dig,
      key_id: "k-live",
      key_epoch: 1L,
    },
    @crypto_types.Sign,
    Some({ key_id: "k-live", key_epoch: 1L, nonce_hex: unres_nonce_hex }),
    phys_live,
    1L,
    "prov-compact",
  )
  let _ = j.mark_unresolved("compact-unres-req", "crash-before-receipt")
  let pend_nonce_hex = sha256_digest32(@utf8.encode("compact-pend-nonce")).to_hex()
  let pend_dig = sha256_digest32(@utf8.encode("compact-pend-intent"))
  j.record_pending(
    {
      request_id: "compact-pend-req",
      intent_digest: pend_dig,
      key_id: "k-live",
      key_epoch: 1L,
    },
    @crypto_types.Sign,
    Some({ key_id: "k-live", key_epoch: 1L, nonce_hex: pend_nonce_hex }),
    phys_live,
    1L,
    "prov-compact",
  )
  j.flush_to_sink(sink)

  let size_before = j.serialized_size_bytes()
  let seq_before = j.sequence_u64()
  assert_eq(j.entry_count(), 38)

  let summary = j.compact()
  j.flush_to_sink(sink)
  let size_after = j.serialized_size_bytes()

  assert_eq(summary.compaction_count, 1)
  assert_eq(summary.pruned_entries, 36)
  assert_eq(summary.pruned_nonces, 6) // 6 revoked-key nonces pruned, 32 active-epoch nonces preserved
  assert_true(summary.pruned_chain_records > 0)
  assert_eq(summary.retained_entries, 2) // Pending + Unresolved fences preserved!
  assert_eq(summary.retained_keys, 2)
  assert_eq(summary.retained_revocations, 1)
  assert_true(j.sequence_u64() > seq_before)
  assert_true(size_after < size_before)

  // Round-trip through `restore_from_sink`: Pending promotes to Unresolved,
  // revocations, key bindings, checkpoint metadata, and active-epoch nonces survive!
  let j_rec = CustodyJournal::restore_from_sink(sink, seed)
  assert_eq(j_rec.compaction_count(), 1)
  assert_eq(j_rec.checkpoint_digest(), summary.checkpoint_digest)
  assert_true(j_rec.is_physical_key_revoked(phys_rev))
  assert_eq(j_rec.revocation_count(), 1)
  let bind_live = j_rec.verify_key_reload_binding(
    "k-live", phys_live, "secp256k1", pk_live, true,
  )
  assert_eq(bind_live.allow_prehashed, Some(true))
  assert_eq(j_rec.unresolved_count(), 2)
  assert_true(j_rec.lookup_request("compact-unres-req") is Some(_))
  assert_true(j_rec.lookup_request("compact-pend-req") is Some(_))
  // Active-epoch duplicate nonce is STILL blocked after compaction!
  let dup_nonce_hex = sha256_digest32(@utf8.encode("compact-nonce-10")).to_hex()
  assert_true(
    j_rec.is_nonce_reserved(
      phys_live,
      { key_id: "k-live", key_epoch: 1L, nonce_hex: dup_nonce_hex },
    ),
  )

  // Tampering with CHECKPOINT line MUST fail HMAC verification!
  let raw_text = j_rec.export_framed_text()
  assert_true(raw_text.contains("CHECKPOINT|"))
  let tampered_text = raw_text.replace(old="CHECKPOINT|1|", new="CHECKPOINT|2|")
  let mut tamper_denied = false
  try {
    let _ = CustodyJournal::import_framed_bytes(@utf8.encode(tampered_text), seed)
  } catch {
    err => tamper_denied = err.error_code() == @crypto_types.InvalidProof
  }
  assert_true(tamper_denied)

  // Auto-compaction test: configure a low byte threshold (2048 B) and verify `flush_to_sink`
  // compacts automatically while keeping revocations & unresolved fences intact!
  let sink_auto = MemoryJournalSink::new()
  let j_auto = CustodyJournal::new_with_seed(seed)
  j_auto.set_compaction_threshold(2048)
  j_auto.upsert_key_meta_with_binding(
    "k-auto",
    phys_live,
    1L,
    false,
    curve=Some("secp256k1"),
    public_key_hex=Some(pk_live),
    allow_prehashed=Some(false),
  )
  j_auto.revoke_physical_key(phys_rev)
  j_auto.flush_to_sink(sink_auto)
  for i = 0; i < 20; i = i + 1 {
    let rid = "auto-req-" + i.to_string()
    let idig = sha256_digest32(@utf8.encode("auto-int-" + i.to_string()))
    let nhex = sha256_digest32(@utf8.encode("auto-nonce-" + i.to_string())).to_hex()
    j_auto.record_pending(
      { request_id: rid, intent_digest: idig, key_id: "k-auto", key_epoch: 1L },
      @crypto_types.Sign,
      Some({ key_id: "k-auto", key_epoch: 1L, nonce_hex: nhex }),
      phys_live,
      1L,
      "prov-auto",
    )
    let _ = j_auto.mark_resolved(rid, idig)
    j_auto.flush_to_sink(sink_auto)
  }
  assert_true(j_auto.compaction_count() >= 1)
  assert_true(j_auto.is_physical_key_revoked(phys_rev))
  let j_auto_rec = CustodyJournal::restore_from_sink(sink_auto, seed)
  assert_true(j_auto_rec.compaction_count() >= 1)
  assert_true(j_auto_rec.is_physical_key_revoked(phys_rev))
}

///|
/// 07-09: Reconciliation durably records `ReconciliationAttribution` (`operator_id`,
/// `fresh_recall_epoch`, `reason`) inside the authenticated `JournalRecord` and round-trips
/// through snapshot persistence while rejecting whitespace/delimiter spoofing and tampering.
test "07-09: reconciliation attribution persists in durable journal record and round-trips under HMAC" {
  let seed = wb_seed(b'\x79')
  let sink = MemoryJournalSink::new()
  let j = CustodyJournal::new_with_seed(seed)
  let phys = compute_key_material_fingerprint(
    @utf8.encode("RECONCILE_ATTRIBUTION_KEY_MAT_32"),
  ).to_hex()
  let idig = sha256_digest32(@utf8.encode("reconcile-attr-intent"))
  let out_dig = sha256_digest32(@utf8.encode("reconcile-attr-output"))
  let nhex = sha256_digest32(@utf8.encode("reconcile-attr-nonce")).to_hex()
  j.record_pending(
    {
      request_id: "req-attr-1",
      intent_digest: idig,
      key_id: "k-attr",
      key_epoch: 2L,
    },
    @crypto_types.Sign,
    Some({ key_id: "k-attr", key_epoch: 2L, nonce_hex: nhex }),
    phys,
    2L,
    "prov-attr",
  )
  let _ = j.mark_unresolved("req-attr-1", "sink-timeout")
  j.flush_to_sink(sink)

  // Reject whitespace-only operator_id, whitespace-only reason, and wire delimiters at D2 credential/auth boundaries.
  let mut ws_op_rejected = false
  try {
    let _ = j.issue_reconciliation_credential("   ")
  } catch {
    err => ws_op_rejected = err.error_code() == @crypto_types.ForbiddenCapability
  }
  assert_true(ws_op_rejected)

  let alice_cred = j.issue_reconciliation_credential("ops-alice")
  let transfer_2 = j.record_holder_transfer(2L)

  let mut ws_reason_rejected = false
  try {
    let _ = alice_cred.authorize_reconciliation(transfer_2, "  \t ")
  } catch {
    err => ws_reason_rejected = err.error_code() == @crypto_types.InvalidEncoding
  }
  assert_true(ws_reason_rejected)

  let mut delim_rejected = false
  try {
    let _ = j.issue_reconciliation_credential("ops|forged")
  } catch {
    err => delim_rejected = err.error_code() == @crypto_types.InvalidEncoding
  }
  assert_true(delim_rejected)

  // D2: cross-lineage forged authority from another journal CANNOT settle this entry!
  let j_other = CustodyJournal::new_with_seed(wb_seed(b'\x91'))
  let other_cred = j_other.issue_reconciliation_credential("sec-ops-alice")
  let other_transfer = j_other.record_holder_transfer(99L)
  let forged_cross_lineage_auth = other_cred.authorize_reconciliation(
    other_transfer,
    "forged-cross-lineage-epoch",
  )
  let mut cross_lineage_denied = false
  try {
    let _ = j.reconcile_unresolved(
      "req-attr-1",
      ConfirmResolved(out_dig),
      forged_cross_lineage_auth,
    )
  } catch {
    err =>
      cross_lineage_denied = err.error_code() ==
        @crypto_types.UnauthorizedOperation
  }
  assert_true(cross_lineage_denied)

  // Valid reconciliation persists operator_id, fresh_recall_epoch (derived from HolderTransferRecord), and reason.
  let expected_attr : ReconciliationAttribution = {
    operator_id: "sec-ops-alice",
    fresh_recall_epoch: 5L,
    reason: "verified-external-receipt-42",
  }
  let sec_cred = j.issue_reconciliation_credential(expected_attr.operator_id)
  let transfer_5 = j.record_holder_transfer(expected_attr.fresh_recall_epoch)
  let valid_auth = sec_cred.authorize_reconciliation(
    transfer_5,
    expected_attr.reason,
  )
  assert_eq(valid_auth.operator_id(), expected_attr.operator_id)
  assert_eq(valid_auth.fresh_recall_epoch(), expected_attr.fresh_recall_epoch)
  assert_eq(valid_auth.reason(), expected_attr.reason)
  let updated = j.reconcile_unresolved(
    "req-attr-1",
    ConfirmResolved(out_dig),
    valid_auth,
  )
  assert_eq(updated.reconciliation, Some(expected_attr))
  j.flush_to_sink(sink)

  // Round-trip through `restore_from_sink` and verify attribution survives intact!
  let j_rec = CustodyJournal::restore_from_sink(sink, seed)
  let rec_entry = j_rec.lookup_request("req-attr-1").unwrap()
  assert_eq(rec_entry.outcome, @crypto_types.Resolved(out_dig))
  assert_eq(rec_entry.reconciliation, Some(expected_attr))

  // Tampering with operator_id in the persisted snapshot fails HMAC verification!
  let framed_text = j_rec.export_framed_text()
  assert_true(framed_text.contains("sec-ops-alice"))
  assert_true(framed_text.contains("verified-external-receipt-42"))
  let forged = framed_text.replace(old="sec-ops-alice", new="sec-ops-mallory")
  let mut forged_denied = false
  try {
    let _ = CustodyJournal::import_framed_bytes(@utf8.encode(forged), seed)
  } catch {
    err => forged_denied = err.error_code() == @crypto_types.InvalidProof
  }
  assert_true(forged_denied)
}

///|
/// A2: Revoking key material under label A MUST unload & zeroize EVERY live label
/// holding that same key material (e.g. label B) and reject re-import under label C.
test "A2: revoking key material unloads every live label holding that material and refuses re-import" {
  let sink = MemoryJournalSink::new()
  let seed = wb_seed(b'\xA2')
  let prov = KeyProvider::new_software(
    "prov-a2",
    "node-a2",
    sink,
    auth_seed=Some(seed),
  )
  let auth = ProviderImportAuthority::issue("prov-a2", "ops-a2")
  let shared_secret = @utf8.encode("SHARED_KEY_MATERIAL_32_BYTES_A2!")
  let pol_a = wb_policy("label-a", @crypto_types.Ed25519Pure, [
    @crypto_types.Sign,
  ])
  let pol_b = wb_policy("label-b", @crypto_types.Ed25519Pure, [
    @crypto_types.Sign,
  ])
  let pol_c = wb_policy("label-c", @crypto_types.Ed25519Pure, [
    @crypto_types.Sign,
  ])
  let h_a = prov.import_key_material(
    auth,
    KeyImportEnvelope::seal_for_import(pol_a, shared_secret),
  )
  let h_b = prov.import_key_material(
    auth,
    KeyImportEnvelope::seal_for_import(pol_b, shared_secret),
  )
  assert_eq(prov.physical_key_id(h_a), prov.physical_key_id(h_b))

  // Revoke label A -> MUST unload BOTH label A and label B immediately!
  prov.revoke_key(h_a)

  let nonce_b : @crypto_types.NonceIdentity = {
    key_id: "label-b",
    key_epoch: 1L,
    nonce_hex: "0102030405060708090a0b0c",
  }
  let mut label_b_blocked = false
  try {
    let _ = prov.execute_operation(
      h_b,
      {
        request_id: "req-a2-label-b",
        intent_digest: compute_operation_intent_digest(
          @crypto_types.Sign,
          "label-b",
          1L,
          Some(nonce_b),
          b"payload-b",
        ),
        key_id: "label-b",
        key_epoch: 1L,
      },
      @crypto_types.Sign,
      b"payload-b",
      SoftwareKeyUse,
      nonce=Some(nonce_b),
    )
  } catch {
    err =>
      label_b_blocked = err.error_code() == @crypto_types.StaleKeyHandle ||
        err.error_code() == @crypto_types.RevokedKey
  }
  assert_true(label_b_blocked)

  // Every backing slot holding that material must be dead and zeroized.
  for slot in prov.slots {
    assert_false(slot.live)
    assert_true(slot.custody_policy.policy.revoked)
    let mut non_zero = 0
    for b in slot.secret {
      non_zero = non_zero | b.to_int()
    }
    assert_eq(non_zero, 0)
  }

  // Re-importing the exact same key material under a brand-new label C MUST fail closed!
  let mut reimport_c_blocked = false
  try {
    let _ = prov.import_key_material(
      auth,
      KeyImportEnvelope::seal_for_import(pol_c, shared_secret),
    )
  } catch {
    err => reimport_c_blocked = err.error_code() == @crypto_types.RevokedKey
  }
  assert_true(reimport_c_blocked)
}

///|
/// R8 Portable Test: Incremental `Sha256StreamState` bit-for-bit parity with `sha256_digest32`
/// across boundary block sizes and chunked splits, plus portable `B || W_1 || W_2` WAL frame
/// encode/decode/HMAC/checksum verification across native, wasm, wasm-gc, and js targets.
test "R8 portable: streaming SHA-256 parity and authenticated binary WAL tail round-trip & tamper rejection" {
  // 1) Streaming SHA-256 parity across 0, 1, 55, 56, 63, 64, 65, 119, 120, 128, 300, 1024 bytes
  for n in [0, 1, 55, 56, 63, 64, 65, 119, 120, 128, 300, 1024] {
    let arr : FixedArray[Byte] = FixedArray::make(n, b'\x00')
    for i = 0; i < n; i = i + 1 {
      arr[i] = ((i * 37 + n * 13 + 7) & 0xFF).to_byte()
    }
    let msg = Bytes::from_array(arr)
    let expected = sha256_digest32(msg)
    let st_whole = Sha256StreamState::from_bytes(msg)
    assert_eq(st_whole.finalize_digest(), expected)
    // Chunked split (7-byte steps) + clone non-interference check
    let st_chunk = Sha256StreamState::new()
    let mut off = 0
    while off < n {
      let take = if n - off < 7 { n - off } else { 7 }
      st_chunk.update_slice(msg, off, take)
      let _ = st_chunk.finalize_digest()
      off = off + take
    }
    assert_eq(st_chunk.finalize_digest(), expected)
  }

  // 2) Portable B || W_1 || W_2 authenticated WAL tail round-trip (including reconciliation)
  let seed = wb_seed(b'\x88')
  let wrong_seed = wb_seed(b'\x99')
  let sink = MemoryJournalSink::new()
  let j = CustodyJournal::new_with_seed(seed)
  let phys = compute_key_material_fingerprint(
    @utf8.encode("PORTABLE_WAL_KEY_MATERIAL_32BYTE"),
  ).to_hex()
  j.upsert_key_meta("p-k1", phys, 1L, false)
  j.flush_to_sink(sink)
  let base_bytes = j.export_framed_bytes()
  let base_sha = Sha256StreamState::from_bytes(base_bytes)
  let h0 = base_sha.finalize_digest()
  let idig = sha256_digest32(@utf8.encode("p-wal-intent-1"))
  let odig = sha256_digest32(@utf8.encode("p-wal-out-1"))
  let nhex = sha256_digest32(@utf8.encode("p-wal-nonce-1")).to_hex()

  let w1 = encode_wal_record_fast(
    j.lineage_id_bytes,
    j.wal_hmac_inner_base,
    j.wal_hmac_outer_base,
    j.sequence_u64() + 2UL,
    j.revocation_count(),
    h0,
    [
      WalOpRecordPending(
        {
          request_id: "p-req-1",
          intent_digest: idig,
          key_id: "p-k1",
          key_epoch: 1L,
        },
        @crypto_types.Sign,
        Some({ key_id: "p-k1", key_epoch: 1L, nonce_hex: nhex }),
        phys,
        1L,
        "ecdsa-custody-signer",
      ),
    ],
  )
  let s1 = base_sha.clone()
  s1.update_bytes(w1)
  let h1 = s1.finalize_digest()

  let w2 = encode_wal_record_fast(
    j.lineage_id_bytes,
    j.wal_hmac_inner_base,
    j.wal_hmac_outer_base,
    j.sequence_u64() + 3UL,
    j.revocation_count(),
    h1,
    [
      WalOpUpdateEntry(
        "p-req-1",
        @crypto_types.Resolved(odig),
        true,
        Some({
          operator_id: "ops-portable",
          fresh_recall_epoch: 2L,
          reason: "verified-wal-reconcile",
        }),
      ),
    ],
  )
  let s2 = s1.clone()
  s2.update_bytes(w2)
  let h2 = s2.finalize_digest()

  let combined = concat_chunks([base_bytes, w1, w2])
  assert_eq(sha256_digest32(combined), h2)
  let meta = extract_snapshot_anchor_meta(combined).unwrap()
  assert_eq(meta.anchor.high_water_seq, j.sequence_u64() + 3UL)
  assert_eq(meta.anchor.last_snapshot_digest, h2)

  let restored = CustodyJournal::import_framed_bytes(combined, seed)
  assert_eq(restored.sequence_u64(), j.sequence_u64() + 3UL)
  assert_eq(restored.entry_count(), 1)
  assert_eq(restored.reserved_nonce_count(), 1)
  let rec = restored.lookup_request("p-req-1").unwrap()
  assert_eq(rec.outcome, @crypto_types.Resolved(odig))
  assert_eq(
    rec.reconciliation,
    Some({
      operator_id: "ops-portable",
      fresh_recall_epoch: 2L,
      reason: "verified-wal-reconcile",
    }),
  )

  // Wrong seed MUST fail closed with InvalidProof
  let mut wrong_seed_denied = false
  try {
    let _ = CustodyJournal::import_framed_bytes(combined, wrong_seed)
  } catch {
    err => wrong_seed_denied = err.error_code() == @crypto_types.InvalidProof
  }
  assert_true(wrong_seed_denied)

  // Single-bit flip in WAL record MUST fail closed
  let bad = bytes_to_fixed(combined)
  bad[bad.length() - 10] = (bad[bad.length() - 10].to_int() ^ 0x01).to_byte()
  let mut bitflip_denied = false
  try {
    let _ = CustodyJournal::import_framed_bytes(Bytes::from_array(bad), seed)
  } catch {
    err => bitflip_denied = err.error_code() == @crypto_types.InvalidProof
  }
  assert_true(bitflip_denied)
}
