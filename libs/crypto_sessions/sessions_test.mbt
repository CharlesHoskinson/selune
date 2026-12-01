///|
/// Blackbox public-API integration, RFC 9591 FROST(Ed25519, SHA-512) verification,
/// randomized nonce independence (Probe N defense), monotonic lineage/WAL rollback
/// defense (Probe S defense), and 4-target bit-for-bit parity tests for
/// `hoskinson/agentic_crypto_sessions@0.3.0`.

///|
test "public API: end-to-end RFC 9591 FROST Ed25519 signing, WAL rollback defense, and 4-target golden parity" {
  let ceiling = @ct.ResourceCeiling::default_v030()
  let profile = @agentic_crypto_sessions.ThresholdProfile::frost_ed25519(
    "frost-ed25519-2of3",
    2,
    3,
    @agentic_crypto_sessions.DropoutPolicy::AllowThresholdSubset,
    ceiling,
  )
  let dealer_seed = @agentic_crypto_sessions.sha256_utf8(
    "selune-v030-blackbox-dealer-seed",
  ).to_bytes()
  let dealt = @agentic_crypto_sessions.deal_threshold_keys(
    dealer_seed,
    2,
    "coord-golden",
    ["carol", "bob", "alice"],
    1L,
  )
  let msg = @agentic_crypto_sessions.sha256_utf8(
    "selune-v030-blackbox-golden-vector",
  )
  let hub = @agentic_crypto_sessions.SessionHub::new(
    dealt.coordinator_credentials(),
    ceiling,
  )
  let coord = hub.open_session(
    profile,
    "sess-golden",
    1,
    msg,
    dealt.group_keys(),
  )

  let creds_a = dealt.credentials_for("alice")
  let creds_b = dealt.credentials_for("bob")
  let n_a : @ct.NonceIdentity = {
    key_id: creds_a.key_id(),
    key_epoch: 1L,
    nonce_hex: "deadbeef01",
  }
  let n_b : @ct.NonceIdentity = {
    key_id: creds_b.key_id(),
    key_epoch: 1L,
    nonce_hex: "deadbeef02",
  }

  let store_a = @agentic_crypto_sessions.DurableJournalStore::new()
  let store_b = @agentic_crypto_sessions.DurableJournalStore::new()
  let prov_a = @agentic_crypto_sessions.SessionProvider::new(
    creds_a,
    [("slot-a", n_a), ("slot-a-recovery", n_a)],
    [dealt.policy_for("alice")],
    ceiling,
    store_a,
  )
  let prov_b = @agentic_crypto_sessions.SessionProvider::new(
    creds_b,
    [("slot-b", n_b)],
    [dealt.policy_for("bob")],
    ceiling,
    store_b,
  )

  let ctx_a = coord.signer_context("alice")
  let ctx_b = coord.signer_context("bob")

  // Explicit fixed 64-byte RFC 9591 §4.1 auxiliary randomness for deterministic 4-target golden parity.
  let aux_a = @agentic_crypto_sessions.hex_to_bytes(
    "0fd2e39e111cdc266f6c0f4d0fd45c947761f1f5d3cb583dfcb9bbaf8d4c9fec69cd85f631d5f7f2721ed5e40519b1366f340a87c2f6856363dbdcda348a7501",
  ).unwrap()
  let aux_b = @agentic_crypto_sessions.hex_to_bytes(
    "86d64a260059e495d0fb4fcc17ea3da7452391baa494d4b00321098ed2a0062f13e6b25afb2eba51716a9a7d44130c0dbae0004a9ef8d7b5550c8a0e07c61775",
  ).unwrap()

  let alice = prov_a.reserve_with_aux_rand("slot-a", ctx_a, aux_a)
  let bob = prov_b.reserve_with_aux_rand("slot-b", ctx_b, aux_b)
  assert_not_eq(alice.hiding_point(), alice.binding_point())
  assert_eq(
    hub.deliver_commitment("sess-golden", 1, alice.publish()),
    @agentic_crypto_sessions.AdmissionStatus::Accepted,
  )
  let older_a_snap = prov_a.export_journal()

  assert_eq(
    hub.deliver_commitment("sess-golden", 1, bob.publish()),
    @agentic_crypto_sessions.AdmissionStatus::Accepted,
  )
  let _ = hub.record_dropout("sess-golden", 1, "carol", "absent")

  let pkgs = hub.begin_round2("sess-golden", 1)
  assert_eq(pkgs.length(), 2)
  let pkg_a = pkgs[0]
  let pkg_b = pkgs[1]
  assert_eq(pkg_a.context.signer_id, "alice")
  assert_eq(pkg_b.context.signer_id, "bob")

  // Alice begins, crashes before spend, recovers solely from durable journal without live handles.
  let _ = alice.begin(pkg_a)
  prov_a.mark_uncertain_dispatch(n_a, "crash_before_spend")
  let prov_a_rec = @agentic_crypto_sessions.SessionProvider::restore_from_journal(
    creds_a,
    prov_a.export_journal(),
    store_a,
  )
  let alice_rec = prov_a_rec.recover_signer("slot-a-recovery", ctx_a)
  let out_a = alice_rec.finish_or_recover_share()
  assert_false(out_a.idempotent_replay)

  // Rollback to older_a_snap MUST fail both on store_a (seq < high_water_seq) AND on a fresh store (lineage mismatch)!
  let mut rollback_same = false
  try {
    let _ = @agentic_crypto_sessions.SessionProvider::restore_from_journal(
      creds_a, older_a_snap, store_a,
    )
  } catch {
    @agentic_crypto_sessions.RollbackRejected(_) => rollback_same = true
    _ => fail("expected RollbackRejected on same store")
  }
  assert_true(rollback_same)

  let mut rollback_fresh = false
  try {
    let _ = @agentic_crypto_sessions.SessionProvider::restore_from_journal(
      creds_a,
      older_a_snap,
      @agentic_crypto_sessions.DurableJournalStore::new(),
    )
  } catch {
    @agentic_crypto_sessions.RollbackRejected(_) => rollback_fresh = true
    _ => fail("expected RollbackRejected on fresh store (probe S)")
  }
  assert_true(rollback_fresh)

  // Bob completes normally, then crashes after spend and recovers idempotently.
  let _ = bob.complete(bob.begin(pkg_b))
  let prov_b_rec = @agentic_crypto_sessions.SessionProvider::restore_from_journal(
    creds_b,
    prov_b.export_journal(),
    store_b,
  )
  let bob_rec = prov_b_rec.recover_signer("slot-b", ctx_b)
  let out_b = bob_rec.finish_or_recover_share()
  assert_true(out_b.idempotent_replay)

  assert_eq(
    hub.deliver_share("sess-golden", 1, out_a.receipt),
    @agentic_crypto_sessions.AdmissionStatus::Accepted,
  )
  assert_eq(
    hub.deliver_share("sess-golden", 1, out_b.receipt),
    @agentic_crypto_sessions.AdmissionStatus::Accepted,
  )
  let sig = hub.try_finalize("sess-golden", 1)

  // Verify the final 64-byte RFC 9591 FROST threshold signature as a standard RFC 8032 Ed25519 signature!
  sig.verify()
  @agentic_crypto_sessions.ed25519_verify_strict(
    dealt.group_keys().group_public_key(),
    msg.to_bytes(),
    sig.signature_bytes,
  )

  inspect(
    @agentic_crypto_sessions.bytes_to_hex(sig.group_public_key),
    content=(
      #|23fb4ee19b707557d09db42fae114f2fb028e5c852edbab8a77b26f5ef5ce981
    ),
  )
  inspect(
    @agentic_crypto_sessions.bytes_to_hex(sig.signature_bytes),
    content=(
      #|8e0963dcd0c361d57280cfdb6ad47ce198457a692f9edb5877261844dc13e47606b24788b7a95854513ccdbd75943ddb337d27126ec7e0b389ce42cae0f9040e
    ),
  )
  inspect(
    sig.signature_digest.to_hex(),
    content=(
      #|6057afe6811e0eb4f1d9753c4dbe0726da4aa769c57a3b01e7eded0881dbe85e
    ),
  )
}

///|
test "public API: default reserve() uses randomized RFC 9591 §4.1 nonces across fresh providers (Probe N defense)" {
  let ceiling = @ct.ResourceCeiling::default_v030()
  let profile = @agentic_crypto_sessions.ThresholdProfile::frost_ed25519(
    "frost-ed25519-randomized",
    2,
    3,
    @agentic_crypto_sessions.DropoutPolicy::AllowThresholdSubset,
    ceiling,
  )
  let dealt = @agentic_crypto_sessions.deal_threshold_keys(
    @agentic_crypto_sessions.sha256_utf8("selune-v030-blackbox-rand-dealer").to_bytes(),
    2,
    "coord-rand",
    ["alice", "bob", "carol"],
    1L,
  )
  let msg = @agentic_crypto_sessions.sha256_utf8(
    "selune-v030-blackbox-rand-msg",
  )
  let c1 = @agentic_crypto_sessions.CoordinatorSession::new(
    dealt.coordinator_credentials(),
    profile,
    "sess-rand",
    1,
    msg,
    dealt.group_keys(),
  )
  let c2 = @agentic_crypto_sessions.CoordinatorSession::new(
    dealt.coordinator_credentials(),
    profile,
    "sess-rand",
    1,
    msg,
    dealt.group_keys(),
  )
  let creds_a = dealt.credentials_for("alice")
  let creds_b = dealt.credentials_for("bob")
  let n_a : @ct.NonceIdentity = {
    key_id: creds_a.key_id(),
    key_epoch: 1L,
    nonce_hex: "same-nonce-after-wipe",
  }
  let n_b : @ct.NonceIdentity = {
    key_id: creds_b.key_id(),
    key_epoch: 1L,
    nonce_hex: "bob-nonce",
  }

  // Two completely fresh providers initialized with identical credentials, nonce, and context:
  // default `reserve()` MUST produce independent randomized (D_i, E_i) pairs!
  let p_a1 = @agentic_crypto_sessions.SessionProvider::new(
    creds_a,
    [("slot-a", n_a)],
    [dealt.policy_for("alice")],
    ceiling,
    @agentic_crypto_sessions.DurableJournalStore::new(),
  )
  let p_a2 = @agentic_crypto_sessions.SessionProvider::new(
    creds_a,
    [("slot-a", n_a)],
    [dealt.policy_for("alice")],
    ceiling,
    @agentic_crypto_sessions.DurableJournalStore::new(),
  )
  let s_a1 = p_a1.reserve("slot-a", c1.signer_context("alice"))
  let s_a2 = p_a2.reserve("slot-a", c2.signer_context("alice"))
  assert_not_eq(s_a1.hiding_point(), s_a2.hiding_point())
  assert_not_eq(s_a1.binding_point(), s_a2.binding_point())
  assert_not_eq(s_a1.commitment(), s_a2.commitment())

  // Complete both independent sessions and verify both yield valid RFC 8032 Ed25519 signatures.
  let p_b1 = @agentic_crypto_sessions.SessionProvider::new(
    creds_b,
    [("slot-b", n_b)],
    [dealt.policy_for("bob")],
    ceiling,
    @agentic_crypto_sessions.DurableJournalStore::new(),
  )
  let p_b2 = @agentic_crypto_sessions.SessionProvider::new(
    creds_b,
    [("slot-b", n_b)],
    [dealt.policy_for("bob")],
    ceiling,
    @agentic_crypto_sessions.DurableJournalStore::new(),
  )
  let s_b1 = p_b1.reserve("slot-b", c1.signer_context("bob"))
  let s_b2 = p_b2.reserve("slot-b", c2.signer_context("bob"))

  assert_eq(
    c1.receive_commitment(s_a1.publish()),
    @agentic_crypto_sessions.AdmissionStatus::Accepted,
  )
  assert_eq(
    c1.receive_commitment(s_b1.publish()),
    @agentic_crypto_sessions.AdmissionStatus::Accepted,
  )
  let pkgs1 = c1.begin_round2()
  assert_eq(
    c1.receive_share(s_a1.complete(s_a1.begin(pkgs1[0])).receipt),
    @agentic_crypto_sessions.AdmissionStatus::Accepted,
  )
  assert_eq(
    c1.receive_share(s_b1.complete(s_b1.begin(pkgs1[1])).receipt),
    @agentic_crypto_sessions.AdmissionStatus::Accepted,
  )
  let sig1 = c1.try_finalize()
  sig1.verify()

  assert_eq(
    c2.receive_commitment(s_a2.publish()),
    @agentic_crypto_sessions.AdmissionStatus::Accepted,
  )
  assert_eq(
    c2.receive_commitment(s_b2.publish()),
    @agentic_crypto_sessions.AdmissionStatus::Accepted,
  )
  let pkgs2 = c2.begin_round2()
  assert_eq(
    c2.receive_share(s_a2.complete(s_a2.begin(pkgs2[0])).receipt),
    @agentic_crypto_sessions.AdmissionStatus::Accepted,
  )
  assert_eq(
    c2.receive_share(s_b2.complete(s_b2.begin(pkgs2[1])).receipt),
    @agentic_crypto_sessions.AdmissionStatus::Accepted,
  )
  let sig2 = c2.try_finalize()
  sig2.verify()
  assert_not_eq(sig1.signature_bytes, sig2.signature_bytes)
}
