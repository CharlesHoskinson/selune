///|
/// Blackbox public-API integration, RFC 8032 Ed25519 aggregate verification,
/// monotonic WAL rollback defense, and 4-target bit-for-bit parity tests for
/// `hoskinson/agentic_crypto_sessions@0.3.0`.

///|
test "public API: end-to-end FROST Ed25519 threshold signing, WAL rollback defense, and 4-target golden parity" {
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

  let alice = prov_a.reserve("slot-a", ctx_a)
  let bob = prov_b.reserve("slot-b", ctx_b)
  assert_eq(
    hub.deliver_commitment("sess-golden", 1, alice.publish()),
    @agentic_crypto_sessions.AdmissionStatus::Accepted,
  )
  // Save pre-spend snapshot to assert rollback protection after completion.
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

  // Attempting to roll back Alice to older_a_snap after spend MUST be rejected.
  let mut rollback_blocked = false
  try {
    let _ = @agentic_crypto_sessions.SessionProvider::restore_from_journal(
      creds_a, older_a_snap, store_a,
    )
  } catch {
    @agentic_crypto_sessions.RollbackRejected(_) => rollback_blocked = true
    _ => fail("expected RollbackRejected")
  }
  assert_true(rollback_blocked)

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

  // Verify the final 64-byte threshold signature as a standard RFC 8032 Ed25519 signature!
  sig.verify()
  @agentic_crypto_sessions.ed25519_verify_strict(
    dealt.group_keys().group_public_key,
    msg.to_bytes(),
    sig.signature_bytes,
  )

  let snap_a_digest = prov_a_rec.export_journal().digest()
  inspect(
    @agentic_crypto_sessions.bytes_to_hex(sig.group_public_key),
    content=(
      #|23fb4ee19b707557d09db42fae114f2fb028e5c852edbab8a77b26f5ef5ce981
    ),
  )
  inspect(
    @agentic_crypto_sessions.bytes_to_hex(sig.signature_bytes),
    content=(
      #|616f4d9915fc3600922a4a1173007ad03d4c9a1ffcdef8ca12dcdd5f089f17dc0ad8575e49cc3107ad34b3b611f101145d80b25d249a2a7d6a0b7c126162c10c
    ),
  )
  inspect(
    sig.signature_digest.to_hex(),
    content=(
      #|adfb0ac52674604d645f0ab7c1358a79261b0604c05114179ffd5dcf9461bc65
    ),
  )
  inspect(
    snap_a_digest.to_hex(),
    content=(
      #|61e539315d73f04678a5a91c11e4f65eef77657b4d463d6247658445e278f55c
    ),
  )
}
