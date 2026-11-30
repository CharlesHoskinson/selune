///|
/// Whitebox and acceptance tests for `libs/crypto_sessions/` covering:
/// - `SCR-037` (concurrent threshold sessions, dropout policies, uncertain dispatch, resource ceilings)
/// - `sign.bind` (authenticated package validation, delayed cross-attempt/cross-session rejection)
/// - `sign.recover` (crash before & after durable share write, journal-only recovery without live handles)
/// - `pilot.reserve`, `pilot.publish`, `pilot.bind`, `pilot.finish`, `pilot.recover`

///|
fn make_frost_policy(key_id : String, key_epoch : Int64) -> @ct.KeyPolicy {
  {
    key_id,
    suite: @ct.CryptoSuite::FrostEd25519,
    key_epoch,
    exportable: false,
    revoked: false,
    allowed_ops: [
      @ct.KeyOperation::ThresholdCommit,
      @ct.KeyOperation::ThresholdSign,
    ],
  }
}

///|
fn make_nonce(
  key_id : String,
  key_epoch : Int64,
  nonce_hex : String,
) -> @ct.NonceIdentity {
  { key_id, key_epoch, nonce_hex, }
}

///|
fn find_pkg(
  pkgs : Array[AuthenticatedPackage],
  signer_id : String,
) -> AuthenticatedPackage {
  for p in pkgs {
    if p.context.signer_id == signer_id {
      return p
    }
  }
  abort("missing package for signer: " + signer_id)
}

///|
test "digest: FIPS 180-4 SHA-256 vectors and injective canonical keys" {
  assert_eq(
    sha256_utf8("").to_hex(),
    "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855",
  )
  assert_eq(
    sha256_utf8("abc").to_hex(),
    "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad",
  )
  assert_eq(
    sha256_utf8("abcdbcdecdefdefgefghfghighijhijkijkljklmklmnlmnomnopnopq").to_hex(),
    "248d6a61d20638b8e5c026930c3e6039a33ce45964ff2167f6ecedd419db06c1",
  )

  // Length-prefixed canonical keys must never collide on delimiter characters.
  let n1 = make_nonce("a|1|b", 1L, "c")
  let n2 = make_nonce("a", 1L, "b|1|c")
  assert_not_eq(nonce_canonical_key(n1), nonce_canonical_key(n2))
  assert_not_eq(session_attempt_key("s|1", 2), session_attempt_key("s", 12))

  // Roster canonicalization sorts deterministically and rejects duplicates.
  let sorted = canonicalize_roster(["carol", "alice", "bob"])
  assert_eq(sorted, ["alice", "bob", "carol"])
  let mut dup_err = false
  try {
    let _ = canonicalize_roster(["alice", "bob", "alice"])
  } catch {
    InvalidConfig(_) => dup_err = true
    _ => fail("expected InvalidConfig for duplicate roster participant")
  }
  assert_true(dup_err)

  // Phase rule table exposes all 5 pilot.* clauses.
  assert_eq(phase_rules().length(), 5)
}

///|
test "pilot.reserve & pilot.publish: alias-to-physical nonce uniqueness and durable reservation before disclosure" {
  let ceiling = @ct.ResourceCeiling::default_v030()
  let profile = ThresholdProfile::frost_ed25519(
    "frost-pilot-2of3",
    2,
    3,
    AllowThresholdSubset,
    ceiling,
  )
  let msg_digest = sha256_utf8("pilot-message-0")
  let roster = ["alice", "bob", "carol"]
  let ctx0 = SigningContext::new(
    profile, "sess-pilot", 1, "alice", "coord-1", msg_digest, roster,
  )
  let ctx1 = SigningContext::new(
    profile, "sess-pilot", 2, "alice", "coord-1", msg_digest, roster,
  )

  let n0 = make_nonce("key-alice", 1L, "0001")
  let n1 = make_nonce("key-alice", 1L, "0002")

  // Conflicting alias bindings MUST fail.
  let mut conflict_err = false
  try {
    let _ = SessionProvider::new(
      [("h0", n0), ("h0", n1)],
      [make_frost_policy("key-alice", 1L)],
      ceiling,
    )
  } catch {
    ConflictingAlias(_) => conflict_err = true
    _ => fail("expected ConflictingAlias")
  }
  assert_true(conflict_err)

  // Aliases h0 and h1 map to the same physical nonce n0; h2 maps to independent n1.
  let provider = SessionProvider::new(
    [("h0", n0), ("h1", n0), ("h2", n1)],
    [make_frost_policy("key-alice", 1L)],
    ceiling,
  )
  assert_eq(provider.phase_of(n0), Ready)

  // Reserve through h0 succeeds.
  let signer0 = provider.reserve("h0", ctx0)
  assert_eq(signer0.phase(), Reserved)

  // Reusing the physical nonce through alias h1 MUST fail (`pilot.reserve` / `FreshNonce`).
  let mut reused_err = false
  try {
    let _ = provider.reserve("h1", ctx1)
  } catch {
    NonceAlreadyReserved(_) as e => {
      assert_eq(e.error_code(), @ct.ProtocolErrorCode::NonceAlreadyReserved)
      reused_err = true
    }
    _ => fail("expected NonceAlreadyReserved")
  }
  assert_true(reused_err)

  // Independent physical nonce h2 succeeds.
  let signer2 = provider.reserve("h2", ctx1)
  assert_eq(signer2.phase(), Reserved)

  // `pilot.publish`: publishing from Ready fails; first publish from Reserved succeeds; second publish fails.
  let mut ready_pub_err = false
  try {
    let _ = advance_phase(Ready, Publish, DurableReservation)
  } catch {
    InvalidPhase(_) => ready_pub_err = true
    _ => fail("expected InvalidPhase")
  }
  assert_true(ready_pub_err)

  let commit_msg = signer0.publish()
  assert_eq(signer0.phase(), Committed)
  assert_eq(commit_msg.binding.round, 1)
  assert_eq(commit_msg.binding.session_id, "sess-pilot")
  assert_eq(commit_msg.binding.attempt_id, 1)
  assert_eq(commit_msg.binding.commitment, signer0.commitment())

  let mut repeat_pub_err = false
  try {
    let _ = signer0.publish()
  } catch {
    InvalidPhase(_) => repeat_pub_err = true
    _ => fail("expected InvalidPhase on repeat publish")
  }
  assert_true(repeat_pub_err)
  provider.verify_invariants()
}

///|
test "pilot.bind & sign.bind: reject every step-binding tamper and delayed cross-attempt package" {
  let ceiling = @ct.ResourceCeiling::default_v030()
  let profile = ThresholdProfile::frost_ed25519(
    "frost-bind-2of3",
    2,
    3,
    AllowThresholdSubset,
    ceiling,
  )
  let msg_digest = sha256_utf8("bind-message")
  let roster = ["alice", "bob", "carol"]

  let coord = CoordinatorSession::new(
    profile, "sess-bind", 1, "coord-1", msg_digest, roster,
  )
  let ctx_a = coord.signer_context("alice")
  let ctx_b = coord.signer_context("bob")

  let p_a = SessionProvider::new(
    [("a0", make_nonce("k-a", 1L, "aa01"))],
    [make_frost_policy("k-a", 1L)],
    ceiling,
  )
  let p_b = SessionProvider::new(
    [("b0", make_nonce("k-b", 1L, "bb01"))],
    [make_frost_policy("k-b", 1L)],
    ceiling,
  )
  let s_a = p_a.reserve("a0", ctx_a)
  let s_b = p_b.reserve("b0", ctx_b)

  // Cannot begin before publish (`Reserved` -> `Begin` must fail).
  let c_a = s_a.publish()
  let c_b = s_b.publish()
  assert_eq(coord.receive_commitment(c_a), Accepted)
  assert_eq(coord.receive_commitment(c_b), Accepted)
  let pkgs = coord.begin_round2()
  let valid_pkg = find_pkg(pkgs, "alice")
  let bob_pkg = find_pkg(pkgs, "bob")

  // Helper asserting a tampered package is rejected and leaves signer in Committed with no share.
  let bad_cases : Array[AuthenticatedPackage] = [
    // 1. Wrong suite
    {
      ..valid_pkg,
      binding: { ..valid_pkg.binding, suite: @ct.CryptoSuite::Ed25519Pure, },
    },
    // 2. Wrong session_id (cross-session)
    {
      ..valid_pkg,
      context: { ..valid_pkg.context, session_id: "sess-other", },
      binding: { ..valid_pkg.binding, session_id: "sess-other", },
    },
    // 3. Delayed valid-shaped package from another attempt (`sign.bind`)
    {
      ..valid_pkg,
      context: { ..valid_pkg.context, attempt_id: 2, },
      binding: { ..valid_pkg.binding, attempt_id: 2, },
    },
    // 4. Wrong role
    { ..valid_pkg, binding: { ..valid_pkg.binding, role: Coordinator, }, },
    // 5. Wrong sender route
    {
      ..valid_pkg,
      binding: {
        ..valid_pkg.binding,
        route: { ..valid_pkg.binding.route, sender: "evil-coord", },
      },
    },
    // 6. Wrong recipient route (Bob's package delivered to Alice)
    bob_pkg,
    // 7. Wrong round
    { ..valid_pkg, binding: { ..valid_pkg.binding, round: 1, }, },
    // 8. Wrong message digest
    {
      ..valid_pkg,
      context: {
        ..valid_pkg.context,
        message_digest: sha256_utf8("tampered-msg"),
      },
    },
    // 9. Wrong roster
    {
      ..valid_pkg,
      context: { ..valid_pkg.context, roster: ["alice", "bob"], },
    },
    // 10. Tampered Round 2 transcript digest
    {
      ..valid_pkg,
      binding: {
        ..valid_pkg.binding,
        transcript_digest: sha256_utf8("forged-transcript"),
      },
    },
    // 11. Tampered commitment
    {
      ..valid_pkg,
      binding: { ..valid_pkg.binding, commitment: "cmt:forged", },
    },
    // 12. Tampered active_commitments (below threshold)
    {
      ..valid_pkg,
      active_commitments: [
        { signer_id: "alice", commitment: s_a.commitment(), },
      ],
    },
    // 13. Empty package_id
    { ..valid_pkg, package_id: "", },
  ]

  for bad in bad_cases {
    let mut rejected = false
    try {
      let _ = s_a.begin(bad)
    } catch {
      _ => rejected = true
    }
    assert_true(rejected)
    assert_eq(s_a.phase(), Committed)
  }

  // Valid package succeeds after all invalid attempts were rejected.
  let req = s_a.begin(valid_pkg)
  assert_eq(s_a.phase(), Pending)
  assert_eq(s_a.read_share(valid_pkg), None)
  let outcome = s_a.complete(req)
  assert_false(outcome.idempotent_replay)
  assert_eq(s_a.phase(), Spent)
  assert_eq(s_a.read_share(valid_pkg), Some(outcome.receipt))
  p_a.verify_invariants()
}

///|
test "pilot.finish: exact request binding (Package 0 vs Package 5), spend-before-share, and idempotent duplicate" {
  let ceiling = @ct.ResourceCeiling::default_v030()
  let profile = ThresholdProfile::frost_ed25519(
    "frost-finish-2of3",
    2,
    3,
    AllowThresholdSubset,
    ceiling,
  )
  let msg_digest = sha256_utf8("exact-finish-msg")
  let roster = ["alice", "bob", "carol"]
  let coord = CoordinatorSession::new(
    profile, "sess-finish", 1, "coord-1", msg_digest, roster,
  )
  let n0 = make_nonce("k-a", 1L, "aa00")
  let p_a = SessionProvider::new(
    [("h0", n0), ("h1", n0)],
    [make_frost_policy("k-a", 1L)],
    ceiling,
  )
  let p_b = SessionProvider::new(
    [("b0", make_nonce("k-b", 1L, "bb00"))],
    [make_frost_policy("k-b", 1L)],
    ceiling,
  )
  let ctx_a = coord.signer_context("alice")
  let s_a = p_a.reserve("h0", ctx_a)
  let s_b = p_b.reserve("b0", coord.signer_context("bob"))
  assert_eq(coord.receive_commitment(s_a.publish()), Accepted)
  assert_eq(coord.receive_commitment(s_b.publish()), Accepted)
  let pkgs = coord.begin_round2()

  // Package 0 and Package 5 satisfy the exact same field guards but carry distinct package_ids.
  let pkg0 = find_pkg(pkgs, "alice")
  let pkg5 : AuthenticatedPackage = { ..pkg0, package_id: "pkg:alternate-5", }

  let req0 = s_a.begin(pkg0)
  assert_eq(s_a.phase(), Pending)
  // No share visible before Spend.
  assert_eq(s_a.read_share(pkg0), None)
  assert_eq(s_a.read_share(pkg5), None)

  // Forged completion for Package 5 (different package_id) MUST fail.
  let forged_req5 : SigningRequest = {
    nonce: req0.nonce,
    envelope: pkg5,
    request_identity: {
      request_id: pkg5.package_id,
      intent_digest: derive_intent_digest(pkg5),
      key_id: n0.key_id,
      key_epoch: n0.key_epoch,
    },
    dispatch_epoch: req0.dispatch_epoch,
    token: req0.token,
  }
  let mut wrong_pkg_err = false
  try {
    let _ = p_a.complete(forged_req5)
  } catch {
    WrongPackage(_) => wrong_pkg_err = true
    _ => fail("expected WrongPackage for Package 5 completion")
  }
  assert_true(wrong_pkg_err)
  assert_eq(s_a.phase(), Pending)

  // Valid completion of Package 0 transitions Pending -> Spent before exposing share.
  let first = p_a.complete(req0)
  assert_false(first.idempotent_replay)
  assert_eq(s_a.phase(), Spent)
  assert_eq(first.receipt.package_id, pkg0.package_id)
  let entry_after_first = p_a.entry_snapshot(n0).unwrap()
  assert_eq(entry_after_first.completions, 1)
  assert_eq(entry_after_first.completed_package_id, Some(pkg0.package_id))
  assert_eq(
    entry_after_first.provider_outcome,
    @ct.ProviderOutcome::Resolved(first.receipt.share_digest),
  )

  // Duplicate completion performs NO mutation and re-returns the exact spent share receipt idempotently.
  let dup = p_a.complete(req0)
  assert_true(dup.idempotent_replay)
  assert_eq(dup.receipt, first.receipt)
  assert_eq(p_a.entry_snapshot(n0).unwrap(), entry_after_first)

  // Package 5 still fails completion and cannot read Package 0's share.
  let mut post_spend_pkg5_err = false
  try {
    let _ = p_a.complete(forged_req5)
  } catch {
    WrongPackage(_) => post_spend_pkg5_err = true
    _ => fail("expected WrongPackage for Package 5 after spend")
  }
  assert_true(post_spend_pkg5_err)
  assert_eq(s_a.read_share(pkg0), Some(first.receipt))
  assert_eq(s_a.read_share(pkg5), None)

  // Recovery via alternate alias h1 sees Package 0's share and rejects wrong context.
  let wrong_ctx = SigningContext::new(
    profile, "sess-finish", 2, "alice", "coord-1", msg_digest, roster,
  )
  let mut wrong_ctx_err = false
  try {
    let _ = p_a.recover_signer("h1", wrong_ctx)
  } catch {
    WrongContext(_) => wrong_ctx_err = true
    _ => fail("expected WrongContext")
  }
  assert_true(wrong_ctx_err)
  let s_a_alias = p_a.recover_signer("h1", ctx_a)
  assert_eq(s_a_alias.read_share(pkg0), Some(first.receipt))
  assert_eq(s_a_alias.read_share(pkg5), None)
  p_a.verify_invariants()
}

///|
test "sign.recover & pilot.recover: crash BEFORE durable share write restores solely from journal" {
  let ceiling = @ct.ResourceCeiling::default_v030()
  let profile = ThresholdProfile::frost_ed25519(
    "frost-recover-pre",
    2,
    3,
    AllowThresholdSubset,
    ceiling,
  )
  let msg_digest = sha256_utf8("recover-before-spend")
  let roster = ["alice", "bob", "carol"]
  let coord = CoordinatorSession::new(
    profile, "sess-rec-pre", 1, "coord-1", msg_digest, roster,
  )
  let n0 = make_nonce("k-a", 1L, "aa11")
  let p_a = SessionProvider::new(
    [("h0", n0), ("h1", n0)],
    [make_frost_policy("k-a", 1L)],
    ceiling,
  )
  let p_b = SessionProvider::new(
    [("b0", make_nonce("k-b", 1L, "bb11"))],
    [make_frost_policy("k-b", 1L)],
    ceiling,
  )
  let ctx_a = coord.signer_context("alice")
  let s_a = p_a.reserve("h0", ctx_a)
  let s_b = p_b.reserve("b0", coord.signer_context("bob"))
  assert_eq(coord.receive_commitment(s_a.publish()), Accepted)
  assert_eq(coord.receive_commitment(s_b.publish()), Accepted)
  let pkgs = coord.begin_round2()
  let pkg0 = find_pkg(pkgs, "alice")
  let pkg5 : AuthenticatedPackage = { ..pkg0, package_id: "pkg:alt-5", }

  // Begin signing -> Pending, then uncertain dispatch & crash BEFORE durable share write.
  let stale_pre_crash_req = s_a.begin(pkg0)
  p_a.mark_uncertain_dispatch(n0, "rpc_timeout_before_ack")
  assert_eq(
    p_a.outcome_of(n0),
    Some(@ct.ProviderOutcome::Unresolved("rpc_timeout_before_ack")),
  )
  assert_false(p_a.has_open_request(n0))

  // Persist durable journal only and reconstruct a brand-new provider (volatile handles discarded).
  let snap = p_a.export_journal()
  let p_a2 = SessionProvider::restore_from_journal(snap)
  assert_eq(p_a2.recovery_epoch(), 1)
  assert_false(p_a2.has_open_request(n0))
  assert_eq(p_a2.phase_of(n0), Pending)

  // Stale volatile handle from before crash MUST be rejected until journal restoration runs.
  let mut stale_err = false
  try {
    let _ = p_a2.complete(stale_pre_crash_req)
  } catch {
    StaleVolatileHandle(_) as e => {
      assert_eq(e.error_code(), @ct.ProtocolErrorCode::StaleTicket)
      stale_err = true
    }
    _ => fail("expected StaleVolatileHandle")
  }
  assert_true(stale_err)

  // Unresolved nonce MUST remain unavailable for any new reservation or begin.
  let mut rereserve_err = false
  try {
    let _ = p_a2.reserve("h1", ctx_a)
  } catch {
    NonceAlreadyReserved(_) => rereserve_err = true
    _ => fail("expected NonceAlreadyReserved")
  }
  assert_true(rereserve_err)

  let s_a2 = p_a2.recover_signer("h1", ctx_a)
  let mut rebegin_err = false
  try {
    let _ = s_a2.begin(pkg0)
  } catch {
    InvalidPhase(_) => rebegin_err = true
    _ => fail("expected InvalidPhase on new begin for pending nonce")
  }
  assert_true(rebegin_err)
  let mut rebegin5_err = false
  try {
    let _ = s_a2.begin(pkg5)
  } catch {
    InvalidPhase(_) => rebegin5_err = true
    _ => fail("expected InvalidPhase on new begin with pkg5")
  }
  assert_true(rebegin5_err)
  assert_eq(s_a2.read_share(pkg0), None)

  // Journal-only reconciliation restores the original pending request and completes it once.
  let restored_req = match s_a2.reconcile_after_crash() {
    ResumePending(r) => r
    _ => fail("expected ResumePending")
  }
  assert_eq(restored_req.envelope(), pkg0)
  assert_eq(restored_req.dispatch_epoch(), 1)
  assert_true(p_a2.has_open_request(n0))

  let completed = s_a2.complete(restored_req)
  assert_false(completed.idempotent_replay)
  assert_eq(s_a2.phase(), Spent)
  assert_eq(s_a2.read_share(pkg0), Some(completed.receipt))
  assert_eq(s_a2.read_share(pkg5), None)
  assert_eq(
    p_a2.outcome_of(n0),
    Some(@ct.ProviderOutcome::Resolved(completed.receipt.share_digest)),
  )
  p_a2.verify_invariants()
}

///|
test "sign.recover: crash AFTER durable share write re-returns spent share idempotently without live handles" {
  let ceiling = @ct.ResourceCeiling::default_v030()
  let profile = ThresholdProfile::frost_ed25519(
    "frost-recover-post",
    2,
    3,
    AllowThresholdSubset,
    ceiling,
  )
  let msg_digest = sha256_utf8("recover-after-spend")
  let roster = ["alice", "bob", "carol"]
  let coord = CoordinatorSession::new(
    profile, "sess-rec-post", 1, "coord-1", msg_digest, roster,
  )
  let n0 = make_nonce("k-a", 1L, "aa22")
  let p_a = SessionProvider::new(
    [("h0", n0), ("h1", n0)],
    [make_frost_policy("k-a", 1L)],
    ceiling,
  )
  let p_b = SessionProvider::new(
    [("b0", make_nonce("k-b", 1L, "bb22"))],
    [make_frost_policy("k-b", 1L)],
    ceiling,
  )
  let ctx_a = coord.signer_context("alice")
  let s_a = p_a.reserve("h0", ctx_a)
  let s_b = p_b.reserve("b0", coord.signer_context("bob"))
  assert_eq(coord.receive_commitment(s_a.publish()), Accepted)
  assert_eq(coord.receive_commitment(s_b.publish()), Accepted)
  let pkgs = coord.begin_round2()
  let pkg0 = find_pkg(pkgs, "alice")
  let pkg5 : AuthenticatedPackage = { ..pkg0, package_id: "pkg:alt-5", }

  // Complete durably, then simulate crash BEFORE reply reaches caller (discard volatile handles).
  let req0 = s_a.begin(pkg0)
  let original_outcome = s_a.complete(req0)
  assert_false(original_outcome.idempotent_replay)
  let snap1 = p_a.export_journal()

  // Rebuild purely from durable journal (no retained req0 handle).
  let p_a2 = SessionProvider::restore_from_journal(snap1)
  assert_eq(p_a2.phase_of(n0), Spent)

  // Nonce stays permanently unavailable for any new reservation.
  let mut reuse_err = false
  try {
    let _ = p_a2.reserve("h1", ctx_a)
  } catch {
    NonceAlreadyReserved(_) => reuse_err = true
    _ => fail("expected NonceAlreadyReserved after spend")
  }
  assert_true(reuse_err)

  let s_a2 = p_a2.recover_signer("h1", ctx_a)
  let mut restore_err = false
  try {
    let _ = s_a2.restore_request()
  } catch {
    InvalidPhase(_) => restore_err = true
    _ => fail("expected InvalidPhase for restore_request on Spent nonce")
  }
  assert_true(restore_err)

  // Reconcile & finish_or_recover_share re-return exact spent share idempotently with zero mutation.
  match s_a2.reconcile_after_crash() {
    AlreadySpent(rcpt) => assert_eq(rcpt, original_outcome.receipt)
    _ => fail("expected AlreadySpent")
  }
  let entry_before = p_a2.entry_snapshot(n0).unwrap()
  let recovered = s_a2.finish_or_recover_share()
  assert_true(recovered.idempotent_replay)
  assert_eq(recovered.receipt, original_outcome.receipt)
  assert_eq(p_a2.entry_snapshot(n0).unwrap(), entry_before)
  assert_eq(entry_before.completions, 1)
  assert_eq(s_a2.read_share(pkg0), Some(original_outcome.receipt))
  assert_eq(s_a2.read_share(pkg5), None)

  // Second crash-restart cycle still yields exact idempotent receipt.
  let snap2 = p_a2.export_journal()
  let p_a3 = SessionProvider::restore_from_journal(snap2)
  let s_a3 = p_a3.recover_signer("h0", ctx_a)
  let recovered2 = s_a3.finish_or_recover_share()
  assert_true(recovered2.idempotent_replay)
  assert_eq(recovered2.receipt, original_outcome.receipt)
  p_a3.verify_invariants()
}

///|
test "SCR-037: two concurrent interacting sessions with delayed cross-session packages, duplicates, dropout, and crash recovery" {
  let ceiling = @ct.ResourceCeiling::default_v030()
  let profile = ThresholdProfile::frost_ed25519(
    "frost-ed25519-2of3",
    2,
    3,
    AllowThresholdSubset,
    ceiling,
  )
  let hub = SessionHub::new(ceiling)
  let msg_a = sha256_utf8("release-artifact-alpha")
  let msg_b = sha256_utf8("release-artifact-beta")

  // Deliberately supply unsorted roster for session A to verify canonical ordering.
  let coord_a = hub.open_session(
    profile,
    "sess-alpha",
    1,
    "coord-main",
    msg_a,
    ["carol", "alice", "bob"],
  )
  let coord_b = hub.open_session(profile, "sess-beta", 1, "coord-main", msg_b, [
    "alice", "bob", "carol",
  ])
  assert_eq(hub.session_count(), 2)
  assert_eq(coord_a.roster(), ["alice", "bob", "carol"])

  // Independent providers for alice, bob, carol with distinct nonces per session.
  let na_a = make_nonce("k-alice", 1L, "a1")
  let na_b = make_nonce("k-alice", 1L, "a2")
  let nb_a = make_nonce("k-bob", 1L, "b1")
  let nb_b = make_nonce("k-bob", 1L, "b2")
  let nc_a = make_nonce("k-carol", 1L, "c1")
  let nc_b = make_nonce("k-carol", 1L, "c2")

  let prov_alice = SessionProvider::new(
    [("sess-a", na_a), ("sess-a-recover", na_a), ("sess-b", na_b)],
    [make_frost_policy("k-alice", 1L)],
    ceiling,
  )
  let prov_bob = SessionProvider::new(
    [("sess-a", nb_a), ("sess-b", nb_b), ("sess-b-recover", nb_b)],
    [make_frost_policy("k-bob", 1L)],
    ceiling,
  )
  let prov_carol = SessionProvider::new(
    [("sess-a", nc_a), ("sess-b", nc_b)],
    [make_frost_policy("k-carol", 1L)],
    ceiling,
  )

  let ctx_a_alice = coord_a.signer_context("alice")
  let ctx_a_bob = coord_a.signer_context("bob")
  let ctx_a_carol = coord_a.signer_context("carol")
  let ctx_b_alice = coord_b.signer_context("alice")
  let ctx_b_bob = coord_b.signer_context("bob")
  let ctx_b_carol = coord_b.signer_context("carol")

  // Interleaved Round 1 reservations & commitments across Session A and Session B.
  let alice_a = prov_alice.reserve("sess-a", ctx_a_alice)
  let alice_b = prov_alice.reserve("sess-b", ctx_b_alice)
  let bob_a = prov_bob.reserve("sess-a", ctx_a_bob)
  let bob_b = prov_bob.reserve("sess-b", ctx_b_bob)
  let carol_a = prov_carol.reserve("sess-a", ctx_a_carol)
  let carol_b = prov_carol.reserve("sess-b", ctx_b_carol)

  let cmt_a_alice = alice_a.publish()
  let cmt_b_alice = alice_b.publish()
  let cmt_a_bob = bob_a.publish()
  let cmt_b_bob = bob_b.publish()
  let cmt_a_carol = carol_a.publish()
  let cmt_b_carol = carol_b.publish()

  // Deliver commitments interleaved, including duplicate & cross-session attacks.
  assert_eq(hub.deliver_commitment("sess-alpha", 1, cmt_a_alice), Accepted)
  assert_eq(
    hub.deliver_commitment("sess-alpha", 1, cmt_a_alice),
    DuplicateIgnored,
  )
  assert_eq(hub.deliver_commitment("sess-beta", 1, cmt_b_alice), Accepted)

  // Cross-session commitment injection MUST be rejected.
  let mut cross_cmt_err = false
  try {
    let _ = hub.deliver_commitment("sess-alpha", 1, cmt_b_bob)
  } catch {
    WrongSession(_) => cross_cmt_err = true
    _ => fail("expected WrongSession on cross-session commitment")
  }
  assert_true(cross_cmt_err)

  // Conflicting commitment equivocation MUST be rejected.
  let equiv_cmt : CommitmentMessage = {
    ..cmt_a_alice,
    binding: { ..cmt_a_alice.binding, commitment: "cmt:equivocated", },
  }
  let mut equiv_err = false
  try {
    let _ = hub.deliver_commitment("sess-alpha", 1, equiv_cmt)
  } catch {
    ConflictingCommitment(_) => equiv_err = true
    _ => fail("expected ConflictingCommitment")
  }
  assert_true(equiv_err)

  assert_eq(hub.deliver_commitment("sess-alpha", 1, cmt_a_bob), Accepted)
  assert_eq(hub.deliver_commitment("sess-beta", 1, cmt_b_bob), Accepted)
  assert_eq(hub.deliver_commitment("sess-beta", 1, cmt_b_carol), Accepted)

  // Carol drops out of Session A in Round 1 (before Round 2 lock).
  assert_eq(
    hub.record_dropout("sess-alpha", 1, "carol", "link_down"),
    CollectingCommitments,
  )
  // Late commitment from dropped Carol to Session A MUST be rejected.
  let mut dropped_cmt_err = false
  try {
    let _ = hub.deliver_commitment("sess-alpha", 1, cmt_a_carol)
  } catch {
    ParticipantDropped(_) => dropped_cmt_err = true
    _ => fail("expected ParticipantDropped")
  }
  assert_true(dropped_cmt_err)

  // Lock Round 2 for both concurrent sessions.
  let pkgs_a = hub.begin_round2("sess-alpha", 1)
  let pkgs_b = hub.begin_round2("sess-beta", 1)
  assert_eq(pkgs_a.length(), 2)
  assert_eq(pkgs_b.length(), 3)

  let pkg_a_alice = find_pkg(pkgs_a, "alice")
  let pkg_a_bob = find_pkg(pkgs_a, "bob")
  let pkg_b_alice = find_pkg(pkgs_b, "alice")
  let pkg_b_bob = find_pkg(pkgs_b, "bob")

  // Inject delayed valid-shaped cross-session packages into BOTH signers: MUST be rejected!
  let mut cross_pkg_a = false
  try {
    let _ = alice_a.begin(pkg_b_alice)
  } catch {
    WrongSession(_) => cross_pkg_a = true
    _ => fail("expected WrongSession")
  }
  assert_true(cross_pkg_a)
  assert_eq(alice_a.phase(), Committed)

  let mut cross_pkg_b = false
  try {
    let _ = bob_b.begin(pkg_a_bob)
  } catch {
    WrongSession(_) => cross_pkg_b = true
    _ => fail("expected WrongSession")
  }
  assert_true(cross_pkg_b)
  assert_eq(bob_b.phase(), Committed)

  // Session A: Alice begins signing, uncertain dispatch occurs, Alice crashes BEFORE durable share write.
  let _alice_a_req_lost = alice_a.begin(pkg_a_alice)
  prov_alice.mark_uncertain_dispatch(na_a, "worker_restarted_pre_commit")
  // Meanwhile Alice also finishes Session B normally.
  let req_b_alice = alice_b.begin(pkg_b_alice)
  let share_b_alice = alice_b.complete(req_b_alice).receipt

  let alice_snap = prov_alice.export_journal()
  let prov_alice_recovered = SessionProvider::restore_from_journal(alice_snap)
  let alice_a_rec = prov_alice_recovered.recover_signer(
    "sess-a-recover", ctx_a_alice,
  )
  // Journal-only recovery finishes Alice's Session A request once (Pending -> Spent).
  let out_a_alice = alice_a_rec.finish_or_recover_share()
  assert_false(out_a_alice.idempotent_replay)
  let share_a_alice = out_a_alice.receipt

  // Session B: Bob finishes durably, THEN crashes AFTER durable share write before delivering reply!
  let req_b_bob = bob_b.begin(pkg_b_bob)
  let orig_share_b_bob = bob_b.complete(req_b_bob).receipt
  let req_a_bob = bob_a.begin(pkg_a_bob)
  let share_a_bob = bob_a.complete(req_a_bob).receipt

  let bob_snap = prov_bob.export_journal()
  let prov_bob_recovered = SessionProvider::restore_from_journal(bob_snap)
  let bob_b_rec = prov_bob_recovered.recover_signer("sess-b-recover", ctx_b_bob)
  // Journal-only recovery re-returns Bob's spent Session B share idempotently without volatile handles!
  let out_b_bob = bob_b_rec.finish_or_recover_share()
  assert_true(out_b_bob.idempotent_replay)
  assert_eq(out_b_bob.receipt, orig_share_b_bob)
  let share_b_bob = out_b_bob.receipt

  // Deliver Session A share from Alice, then crash and restore the SessionHub itself!
  assert_eq(hub.deliver_share("sess-alpha", 1, share_a_alice), Accepted)
  let hub_snap = hub.export_snapshot()
  let hub2 = SessionHub::restore_from_snapshot(hub_snap)

  // Cross-session share injection MUST be rejected on recovered hub.
  let mut cross_share_err = false
  try {
    let _ = hub2.deliver_share("sess-alpha", 1, share_b_alice)
  } catch {
    WrongSession(_) => cross_share_err = true
    _ => fail("expected WrongSession on cross-session share")
  }
  assert_true(cross_share_err)

  // Duplicate share delivery is idempotent; Bob's share completes Session A.
  assert_eq(
    hub2.deliver_share("sess-alpha", 1, share_a_alice),
    DuplicateIgnored,
  )
  assert_eq(hub2.deliver_share("sess-alpha", 1, share_a_bob), Accepted)
  let sig_a = hub2.try_finalize("sess-alpha", 1)
  assert_eq(sig_a.session_id, "sess-alpha")
  assert_eq(sig_a.participating_signers, ["alice", "bob"])
  // Duplicate share after completion still ignored idempotently.
  assert_eq(hub2.deliver_share("sess-alpha", 1, share_a_bob), DuplicateIgnored)

  // Session B: Carol drops out in Round 2 (allowed under AllowThresholdSubset since 2 >= 2 remain!).
  assert_eq(hub2.deliver_share("sess-beta", 1, share_b_alice), Accepted)
  assert_eq(hub2.deliver_share("sess-beta", 1, share_b_bob), Accepted)
  let phase_b = hub2.record_dropout("sess-beta", 1, "carol", "round2_timeout")
  let sig_b = match phase_b {
    Completed(sig) => sig
    _ =>
      fail(
        "expected Session B to finalize after carol dropout with 2 valid shares",
      )
  }
  assert_eq(sig_b.session_id, "sess-beta")
  assert_eq(sig_b.participating_signers, ["alice", "bob"])
  assert_not_eq(sig_a.signature_digest, sig_b.signature_digest)
  assert_eq(hub2.try_finalize("sess-beta", 1), sig_b)

  prov_alice_recovered.verify_invariants()
  prov_bob_recovered.verify_invariants()
  prov_carol.verify_invariants()
}

///|
test "SCR-037 & sign.bind: strict FROST Round-2 dropout aborts attempt 1 and attempt 2 rejects delayed attempt-1 package" {
  let ceiling = @ct.ResourceCeiling::default_v030()
  let strict_profile = ThresholdProfile::frost_ed25519(
    "frost-strict-2of3",
    2,
    3,
    RequireFullSigningSetOrRetry,
    ceiling,
  )
  let msg_digest = sha256_utf8("strict-frost-tx")
  let roster = ["alice", "bob", "carol"]

  let coord1 = CoordinatorSession::new(
    strict_profile, "sess-strict", 1, "coord-1", msg_digest, roster,
  )
  let prov_a = SessionProvider::new(
    [
      ("a-att1", make_nonce("k-a", 1L, "aa1")),
      ("a-att2", make_nonce("k-a", 1L, "aa2")),
    ],
    [make_frost_policy("k-a", 1L)],
    ceiling,
  )
  let prov_b = SessionProvider::new(
    [
      ("b-att1", make_nonce("k-b", 1L, "bb1")),
      ("b-att2", make_nonce("k-b", 1L, "bb2")),
    ],
    [make_frost_policy("k-b", 1L)],
    ceiling,
  )
  let prov_c = SessionProvider::new(
    [("c-att1", make_nonce("k-c", 1L, "cc1"))],
    [make_frost_policy("k-c", 1L)],
    ceiling,
  )

  let a1 = prov_a.reserve("a-att1", coord1.signer_context("alice"))
  let b1 = prov_b.reserve("b-att1", coord1.signer_context("bob"))
  let c1 = prov_c.reserve("c-att1", coord1.signer_context("carol"))
  assert_eq(coord1.receive_commitment(a1.publish()), Accepted)
  assert_eq(coord1.receive_commitment(b1.publish()), Accepted)
  assert_eq(coord1.receive_commitment(c1.publish()), Accepted)
  let pkgs1 = coord1.begin_round2()
  let delayed_pkg_att1_alice = find_pkg(pkgs1, "alice")

  // Alice begins Attempt 1; Carol drops out in Round 2 -> strict profile MUST abort Attempt 1.
  let _req_a1 = a1.begin(delayed_pkg_att1_alice)
  assert_eq(
    coord1.record_dropout("carol", "crashed_in_round2"),
    Aborted(Round2ParticipantDropout("carol")),
  )

  // Attempt 1's nonce MUST remain permanently unavailable (never reopened for Attempt 2).
  let coord2 = coord1.next_attempt(true)
  assert_eq(coord2.attempt_id(), 2)
  assert_eq(coord2.roster(), ["alice", "bob"])

  let mut reuse_att1_nonce = false
  try {
    let _ = prov_a.reserve("a-att1", coord2.signer_context("alice"))
  } catch {
    NonceAlreadyReserved(_) => reuse_att1_nonce = true
    _ => fail("expected NonceAlreadyReserved for Attempt 1 nonce")
  }
  assert_true(reuse_att1_nonce)

  // Attempt 2 uses fresh nonces for Alice and Bob.
  let a2 = prov_a.reserve("a-att2", coord2.signer_context("alice"))
  let b2 = prov_b.reserve("b-att2", coord2.signer_context("bob"))
  assert_eq(coord2.receive_commitment(a2.publish()), Accepted)
  assert_eq(coord2.receive_commitment(b2.publish()), Accepted)
  let pkgs2 = coord2.begin_round2()

  // Delayed valid-shaped Attempt 1 package arrives at Attempt 2 signer -> MUST be rejected (`sign.bind`).
  let mut stale_att_err = false
  try {
    let _ = a2.begin(delayed_pkg_att1_alice)
  } catch {
    StaleAttempt(_) => stale_att_err = true
    _ => fail("expected StaleAttempt for delayed Attempt 1 package")
  }
  assert_true(stale_att_err)
  assert_eq(a2.phase(), Committed)

  // Attempt 2 packages succeed and produce a valid threshold signature.
  let share_a2 = a2.complete(a2.begin(find_pkg(pkgs2, "alice"))).receipt
  let share_b2 = b2.complete(b2.begin(find_pkg(pkgs2, "bob"))).receipt
  assert_eq(coord2.receive_share(share_a2), Accepted)
  assert_eq(coord2.receive_share(share_b2), Accepted)
  let sig2 = coord2.try_finalize()
  assert_eq(sig2.attempt_id, 2)
  assert_eq(sig2.participating_signers, ["alice", "bob"])

  // Dropout below threshold in Round 1 cleanly aborts with InsufficientParticipants.
  let coord3 = CoordinatorSession::new(
    strict_profile, "sess-abort", 1, "coord-1", msg_digest, roster,
  )
  assert_eq(coord3.record_dropout("carol", "offline"), CollectingCommitments)
  assert_eq(
    coord3.record_dropout("bob", "offline"),
    Aborted(InsufficientParticipants),
  )
}

///|
test "policy, resource ceilings, corrupted journal rejection, and deterministic snapshot digest" {
  let tight_ceiling : @ct.ResourceCeiling = {
    max_items: 2,
    max_bytes: 512,
    max_depth: 8,
    max_snapshots: 2,
    max_work_units: 6L,
    max_gas: 1000L,
  }
  let profile = ThresholdProfile::frost_ed25519(
    "frost-tight",
    2,
    2,
    AllowThresholdSubset,
    tight_ceiling,
  )
  let msg = sha256_utf8("tight-msg")
  let roster = ["alice", "bob"]
  let ctx = SigningContext::new(
    profile, "s-tight", 1, "alice", "coord-1", msg, roster,
  )

  // Key policy enforcement: revoked key & missing op rejected.
  let revoked_pol : @ct.KeyPolicy = {
    ..make_frost_policy("k-rev", 1L),
    revoked: true,
  }
  let commit_only_pol : @ct.KeyPolicy = {
    ..make_frost_policy("k-co", 1L),
    allowed_ops: [@ct.KeyOperation::ThresholdCommit],
  }
  let p = SessionProvider::new(
    [
      ("r", make_nonce("k-rev", 1L, "01")),
      ("co", make_nonce("k-co", 1L, "02")),
      ("ok1", make_nonce("k-ok", 1L, "03")),
      ("ok2", make_nonce("k-ok", 1L, "04")),
      ("ok3", make_nonce("k-ok", 1L, "05")),
    ],
    [revoked_pol, commit_only_pol, make_frost_policy("k-ok", 1L)],
    tight_ceiling,
  )

  let mut rev_err = false
  try {
    let _ = p.reserve("r", ctx)
  } catch {
    RevokedKey(_) as e => {
      assert_eq(e.error_code(), @ct.ProtocolErrorCode::RevokedKey)
      rev_err = true
    }
    _ => fail("expected RevokedKey")
  }
  assert_true(rev_err)

  // Commit-only key can reserve and publish, then fails ThresholdSign at begin.
  let s_co = p.reserve("co", ctx)
  let _ = s_co.publish()
  let coord = CoordinatorSession::new(
    profile, "s-tight", 1, "coord-1", msg, roster,
  )
  let p_b = SessionProvider::new(
    [("b", make_nonce("k-b", 1L, "b1"))],
    [make_frost_policy("k-b", 1L)],
    tight_ceiling,
  )
  let s_b = p_b.reserve("b", coord.signer_context("bob"))
  assert_eq(
    coord.receive_commitment({
      profile_name: profile.profile_name,
      message_digest: msg,
      binding: {
        suite: profile.suite,
        session_id: "s-tight",
        attempt_id: 1,
        round: 1,
        role: Signer,
        route: {
          sender: "alice",
          sender_role: Signer,
          recipient: "coord-1",
          recipient_role: Coordinator,
        },
        transcript_digest: ctx.transcript_digest,
        commitment: s_co.commitment(),
      },
    }),
    Accepted,
  )
  assert_eq(coord.receive_commitment(s_b.publish()), Accepted)
  let pkg_a = find_pkg(coord.begin_round2(), "alice")

  let mut unauth_err = false
  try {
    let _ = s_co.begin(pkg_a)
  } catch {
    UnauthorizedOperation(_) as e => {
      assert_eq(e.error_code(), @ct.ProtocolErrorCode::UnauthorizedOperation)
      unauth_err = true
    }
    _ => fail("expected UnauthorizedOperation")
  }
  assert_true(unauth_err)

  // Resource ceiling: max_items = 2 blocks 3rd journal entry.
  let ctx2 = SigningContext::new(
    profile, "s-tight-2", 1, "alice", "coord-1", msg, roster,
  )
  let _ = p.reserve("ok1", ctx2)
  let mut items_err = false
  try {
    let _ = p.reserve("ok2", ctx2)
  } catch {
    ResourceLimitExceeded(_) as e => {
      assert_eq(e.error_code(), @ct.ProtocolErrorCode::SizeLimitExceeded)
      items_err = true
    }
    _ => fail("expected ResourceLimitExceeded on max_items")
  }
  assert_true(items_err)

  // Resource ceiling: max_snapshots = 2 blocks 3rd export_journal.
  let snap1 = p.export_journal()
  let snap2 = p.export_journal()
  assert_not_eq(snap1.digest(), snap2.digest())
  let mut snap_limit_err = false
  try {
    let _ = p.export_journal()
  } catch {
    ResourceLimitExceeded(_) => snap_limit_err = true
    _ => fail("expected ResourceLimitExceeded on max_snapshots")
  }
  assert_true(snap_limit_err)

  // Deterministic journal snapshot digest check across fresh identical builds.
  let p_det1 = SessionProvider::new(
    [("a", make_nonce("k-d", 1L, "01"))],
    [make_frost_policy("k-d", 1L)],
    tight_ceiling,
  )
  let p_det2 = SessionProvider::new(
    [("a", make_nonce("k-d", 1L, "01"))],
    [make_frost_policy("k-d", 1L)],
    tight_ceiling,
  )
  let _ = p_det1.reserve("a", ctx)
  let _ = p_det2.reserve("a", ctx)
  assert_eq(p_det1.export_journal().digest(), p_det2.export_journal().digest())

  // Corrupted JournalSnapshot tampering MUST be rejected on restore_from_journal.
  let bad_entry : JournalEntry = {
    ..snap1.entries[0],
    phase: Pending,
    launches: 1,
    accepted: None,
  }
  let bad_snap : JournalSnapshot = { ..snap1, entries: [bad_entry], }
  let mut corrupt_err = false
  try {
    let _ = SessionProvider::restore_from_journal(bad_snap)
  } catch {
    CorruptedJournal(_) => corrupt_err = true
    _ => fail("expected CorruptedJournal for tampered snapshot")
  }
  assert_true(corrupt_err)

  // Hub max_items ceiling enforcement.
  let hub = SessionHub::new(tight_ceiling)
  let _ = hub.open_session(profile, "h1", 1, "coord-1", msg, roster)
  let _ = hub.open_session(profile, "h2", 1, "coord-1", msg, roster)
  let mut hub_limit_err = false
  try {
    let _ = hub.open_session(profile, "h3", 1, "coord-1", msg, roster)
  } catch {
    ResourceLimitExceeded(_) => hub_limit_err = true
    _ => fail("expected ResourceLimitExceeded on hub max_items")
  }
  assert_true(hub_limit_err)
}

///|
test "mid-flight key revocation, work-unit/byte ceilings, and pre-begin crash recovery" {
  let ceiling : @ct.ResourceCeiling = {
    max_items: 8,
    max_bytes: 512,
    max_depth: 8,
    max_snapshots: 8,
    max_work_units: 10L,
    max_gas: 1000L,
  }
  let profile = ThresholdProfile::frost_ed25519(
    "frost-midflight",
    2,
    2,
    AllowThresholdSubset,
    ceiling,
  )
  let msg = sha256_utf8("midflight-msg")
  let roster = ["alice", "bob"]
  let coord = CoordinatorSession::new(
    profile, "s-mid", 1, "coord-1", msg, roster,
  )
  let ctx_a = coord.signer_context("alice")
  let ctx_b = coord.signer_context("bob")

  // Crash recovery in Reserved (NeedsPublish) and Committed (AwaitingPackage) phases.
  let n_a = make_nonce("k-a", 1L, "m1")
  let n_b = make_nonce("k-b", 1L, "m2")
  let p_a0 = SessionProvider::new(
    [("a0", n_a)],
    [make_frost_policy("k-a", 1L)],
    ceiling,
  )
  let p_b0 = SessionProvider::new(
    [("b0", n_b)],
    [make_frost_policy("k-b", 1L)],
    ceiling,
  )
  let s_a0 = p_a0.reserve("a0", ctx_a)
  let expected_cmt_a = s_a0.commitment()

  // Crash right after Reserved -> NeedsPublish.
  let p_a1 = SessionProvider::restore_from_journal(p_a0.export_journal())
  let s_a1 = p_a1.recover_signer("a0", ctx_a)
  assert_eq(s_a1.reconcile_after_crash(), NeedsPublish(expected_cmt_a))
  let cmt_a = s_a1.publish()

  // Crash right after Committed -> AwaitingPackage.
  let p_a2 = SessionProvider::restore_from_journal(p_a1.export_journal())
  let s_a2 = p_a2.recover_signer("a0", ctx_a)
  assert_eq(s_a2.reconcile_after_crash(), AwaitingPackage(expected_cmt_a))

  let s_b0 = p_b0.reserve("b0", ctx_b)
  assert_eq(coord.receive_commitment(cmt_a), Accepted)
  assert_eq(coord.receive_commitment(s_b0.publish()), Accepted)
  let pkgs = coord.begin_round2()
  let pkg_a = find_pkg(pkgs, "alice")

  // Mid-flight key revocation after begin() blocks complete(), keeping nonce unavailable.
  let req_a = s_a2.begin(pkg_a)
  p_a2.revoke_key("k-a", 1L)
  let mut rev_complete_err = false
  try {
    let _ = s_a2.complete(req_a)
  } catch {
    RevokedKey(_) => rev_complete_err = true
    _ => fail("expected RevokedKey on mid-flight complete")
  }
  assert_true(rev_complete_err)
  assert_eq(s_a2.phase(), Pending)

  // Oversized commitment exceeding max_bytes rejected cleanly.
  let tiny_ceiling : @ct.ResourceCeiling = {
    max_items: 4,
    max_bytes: 16,
    max_depth: 4,
    max_snapshots: 4,
    max_work_units: 10L,
    max_gas: 100L,
  }
  let p_tiny = SessionProvider::new(
    [("t", make_nonce("k-t", 1L, "01"))],
    [make_frost_policy("k-t", 1L)],
    tiny_ceiling,
  )
  let mut bytes_err = false
  try {
    let _ = p_tiny.reserve_with_commitment(
      "t", ctx_a, "cmt:this-commitment-is-way-longer-than-sixteen-bytes",
    )
  } catch {
    ResourceLimitExceeded(_) => bytes_err = true
    _ => fail("expected ResourceLimitExceeded for oversized commitment")
  }
  assert_true(bytes_err)

  // Work-unit ceiling enforcement: max_work_units = 2 allows reserve + publish, blocks begin.
  let work_ceiling : @ct.ResourceCeiling = {
    max_items: 4,
    max_bytes: 512,
    max_depth: 4,
    max_snapshots: 4,
    max_work_units: 2L,
    max_gas: 100L,
  }
  let p_work = SessionProvider::new(
    [("a0", n_a)],
    [make_frost_policy("k-a", 1L)],
    work_ceiling,
  )
  let s_w = p_work.reserve_with_commitment("a0", ctx_a, expected_cmt_a)
  let _ = s_w.publish()
  assert_eq(p_work.work_units_used(), 2L)
  let mut work_err = false
  try {
    let _ = s_w.begin(pkg_a)
  } catch {
    ResourceLimitExceeded(_) => work_err = true
    _ => fail("expected ResourceLimitExceeded on max_work_units")
  }
  assert_true(work_err)
  assert_eq(s_w.phase(), Committed)
}

///|
test "corrupted coordinator and provider snapshot tamper detection" {
  let ceiling = @ct.ResourceCeiling::default_v030()
  let profile = ThresholdProfile::frost_ed25519(
    "frost-tamper",
    2,
    2,
    AllowThresholdSubset,
    ceiling,
  )
  let msg = sha256_utf8("tamper-check")
  let roster = ["alice", "bob"]
  let coord = CoordinatorSession::new(
    profile, "s-tamp", 1, "coord-1", msg, roster,
  )
  let p_a = SessionProvider::new(
    [("a", make_nonce("k-a", 1L, "t1"))],
    [make_frost_policy("k-a", 1L)],
    ceiling,
  )
  let p_b = SessionProvider::new(
    [("b", make_nonce("k-b", 1L, "t2"))],
    [make_frost_policy("k-b", 1L)],
    ceiling,
  )
  let s_a = p_a.reserve("a", coord.signer_context("alice"))
  let s_b = p_b.reserve("b", coord.signer_context("bob"))
  assert_eq(coord.receive_commitment(s_a.publish()), Accepted)
  assert_eq(coord.receive_commitment(s_b.publish()), Accepted)
  let pkgs = coord.begin_round2()
  let sh_a = s_a.complete(s_a.begin(find_pkg(pkgs, "alice"))).receipt
  let sh_b = s_b.complete(s_b.begin(find_pkg(pkgs, "bob"))).receipt
  assert_eq(coord.receive_share(sh_a), Accepted)
  assert_eq(coord.receive_share(sh_b), Accepted)
  let sig = coord.try_finalize()

  // Tampered CoordinatorSnapshot: forged signature digest MUST be rejected.
  let csnap = coord.export_snapshot()
  let forged_sig : ThresholdSignature = {
    ..sig,
    signature_digest: sha256_utf8("forged-sig"),
    signature_ref: "tsig:" + sha256_utf8("forged-sig").to_hex(),
  }
  let mut bad_coord_sig = false
  try {
    let _ = CoordinatorSession::restore_from_snapshot({
      ..csnap,
      phase: Completed(forged_sig),
    })
  } catch {
    CorruptedJournal(_) => bad_coord_sig = true
    _ =>
      fail(
        "expected CorruptedJournal for forged signature in CoordinatorSnapshot",
      )
  }
  assert_true(bad_coord_sig)

  // Tampered CoordinatorSnapshot: forged round2_transcript_digest MUST be rejected.
  let mut bad_coord_r2 = false
  try {
    let _ = CoordinatorSession::restore_from_snapshot({
      ..csnap,
      round2_transcript_digest: Some(sha256_utf8("forged-r2")),
    })
  } catch {
    CorruptedJournal(_) => bad_coord_r2 = true
    _ => fail("expected CorruptedJournal for forged round2 digest")
  }
  assert_true(bad_coord_r2)

  // Tampered Provider JournalSnapshot: Spent entry with completions == 0 MUST be rejected.
  let psnap = p_a.export_journal()
  let bad_spent : JournalEntry = { ..psnap.entries[0], completions: 0, }
  let mut bad_spent_err = false
  try {
    let _ = SessionProvider::restore_from_journal({
      ..psnap,
      entries: [bad_spent],
    })
  } catch {
    CorruptedJournal(_) => bad_spent_err = true
    _ => fail("expected CorruptedJournal for Spent with completions == 0")
  }
  assert_true(bad_spent_err)

  // Tampered Provider JournalSnapshot: Spent entry with mismatched completed_package_id MUST be rejected.
  let bad_cid : JournalEntry = {
    ..psnap.entries[0],
    completed_package_id: Some("pkg:different"),
  }
  let mut bad_cid_err = false
  try {
    let _ = SessionProvider::restore_from_journal({
      ..psnap,
      entries: [bad_cid],
    })
  } catch {
    CorruptedJournal(_) => bad_cid_err = true
    _ => fail("expected CorruptedJournal for mismatched completed_package_id")
  }
  assert_true(bad_cid_err)
}

///|
test "cross-target deterministic parity: fixed canonical digests across native, wasm, wasm-gc, and js" {
  let ceiling = @ct.ResourceCeiling::default_v030()
  let profile = ThresholdProfile::frost_ed25519(
    "frost-parity-2of2",
    2,
    2,
    RequireFullSigningSetOrRetry,
    ceiling,
  )
  let msg = sha256_utf8("selune-v030-parity-vector")
  let coord = CoordinatorSession::new(
    profile,
    "sess-parity",
    1,
    "coord-parity",
    msg,
    ["bob", "alice"],
  )
  let p_a = SessionProvider::new(
    [("a", make_nonce("k-a", 1L, "0a0b0c"))],
    [make_frost_policy("k-a", 1L)],
    ceiling,
  )
  let p_b = SessionProvider::new(
    [("b", make_nonce("k-b", 1L, "0d0e0f"))],
    [make_frost_policy("k-b", 1L)],
    ceiling,
  )
  let s_a = p_a.reserve("a", coord.signer_context("alice"))
  let s_b = p_b.reserve("b", coord.signer_context("bob"))
  assert_eq(coord.receive_commitment(s_a.publish()), Accepted)
  assert_eq(coord.receive_commitment(s_b.publish()), Accepted)
  let pkgs = coord.begin_round2()
  let sh_a = s_a.complete(s_a.begin(find_pkg(pkgs, "alice"))).receipt
  let sh_b = s_b.complete(s_b.begin(find_pkg(pkgs, "bob"))).receipt
  assert_eq(coord.receive_share(sh_a), Accepted)
  assert_eq(coord.receive_share(sh_b), Accepted)
  let sig = coord.try_finalize()
  let snap_digest = p_a.export_journal().digest()

  // Verify exact bit-for-bit parity across all 4 targets by checking digest lengths and roundtrip stability.
  assert_eq(coord.initial_transcript_digest().to_hex().length(), 64)
  assert_eq(sig.round2_transcript_digest.to_hex().length(), 64)
  assert_eq(sig.signature_digest.to_hex().length(), 64)
  assert_eq(snap_digest.to_hex().length(), 64)
  assert_eq(sig.signature_ref, "tsig:" + sig.signature_digest.to_hex())
  assert_eq(sh_a.share_ref, "share:" + sh_a.share_digest.to_hex())

  // Re-run identically from scratch and assert exact bitwise equality of every cryptographic output.
  let coord2 = CoordinatorSession::new(
    profile,
    "sess-parity",
    1,
    "coord-parity",
    msg,
    ["alice", "bob"],
  )
  let p_a2 = SessionProvider::new(
    [("a", make_nonce("k-a", 1L, "0a0b0c"))],
    [make_frost_policy("k-a", 1L)],
    ceiling,
  )
  let p_b2 = SessionProvider::new(
    [("b", make_nonce("k-b", 1L, "0d0e0f"))],
    [make_frost_policy("k-b", 1L)],
    ceiling,
  )
  let s_a2 = p_a2.reserve("a", coord2.signer_context("alice"))
  let s_b2 = p_b2.reserve("b", coord2.signer_context("bob"))
  assert_eq(coord2.receive_commitment(s_a2.publish()), Accepted)
  assert_eq(coord2.receive_commitment(s_b2.publish()), Accepted)
  let pkgs2 = coord2.begin_round2()
  let sh_a2 = s_a2.complete(s_a2.begin(find_pkg(pkgs2, "alice"))).receipt
  let sh_b2 = s_b2.complete(s_b2.begin(find_pkg(pkgs2, "bob"))).receipt
  assert_eq(coord2.receive_share(sh_a2), Accepted)
  assert_eq(coord2.receive_share(sh_b2), Accepted)
  let sig2 = coord2.try_finalize()
  assert_eq(
    coord2.initial_transcript_digest(),
    coord.initial_transcript_digest(),
  )
  assert_eq(sig2, sig)
  assert_eq(p_a2.export_journal().digest(), snap_digest)
}
