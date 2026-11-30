///|
/// Blackbox public-API integration and 4-target bit-for-bit parity tests for
/// `hoskinson/agentic_crypto_sessions@0.3.0`.

///|
test "public API: end-to-end threshold session, crash recovery, and 4-target golden digest parity" {
  let ceiling = @ct.ResourceCeiling::default_v030()
  let profile = @agentic_crypto_sessions.ThresholdProfile::frost_ed25519(
    "frost-ed25519-2of3",
    2,
    3,
    @agentic_crypto_sessions.DropoutPolicy::AllowThresholdSubset,
    ceiling,
  )
  let msg = @agentic_crypto_sessions.sha256_utf8(
    "selune-v030-blackbox-golden-vector",
  )
  let hub = @agentic_crypto_sessions.SessionHub::new(ceiling)
  let coord = hub.open_session(profile, "sess-golden", 1, "coord-golden", msg, [
    "carol", "bob", "alice",
  ])

  let pol_a : @ct.KeyPolicy = {
    key_id: "key-alice",
    suite: @ct.CryptoSuite::FrostEd25519,
    key_epoch: 1L,
    exportable: false,
    revoked: false,
    allowed_ops: [
      @ct.KeyOperation::ThresholdCommit,
      @ct.KeyOperation::ThresholdSign,
    ],
  }
  let pol_b : @ct.KeyPolicy = { ..pol_a, key_id: "key-bob", }

  let n_a : @ct.NonceIdentity = {
    key_id: "key-alice",
    key_epoch: 1L,
    nonce_hex: "deadbeef01",
  }
  let n_b : @ct.NonceIdentity = {
    key_id: "key-bob",
    key_epoch: 1L,
    nonce_hex: "deadbeef02",
  }

  let prov_a = @agentic_crypto_sessions.SessionProvider::new(
    [("slot-a", n_a), ("slot-a-recovery", n_a)],
    [pol_a],
    ceiling,
  )
  let prov_b = @agentic_crypto_sessions.SessionProvider::new(
    [("slot-b", n_b)],
    [pol_b],
    ceiling,
  )

  let ctx_a = coord.signer_context("alice")
  let ctx_b = coord.signer_context("bob")

  let alice = prov_a.reserve("slot-a", ctx_a)
  let bob = prov_b.reserve("slot-b", ctx_b)
  assert_eq(
    hub.deliver_commitment("sess-golden", 1, alice.publish()),
    @agentic_crypto_sessions.AdmissionStatus::Accepted,
  )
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
    prov_a.export_journal(),
  )
  let alice_rec = prov_a_rec.recover_signer("slot-a-recovery", ctx_a)
  let out_a = alice_rec.finish_or_recover_share()
  assert_false(out_a.idempotent_replay)

  // Bob completes normally, then crashes after spend and recovers idempotently.
  let _ = bob.complete(bob.begin(pkg_b))
  let prov_b_rec = @agentic_crypto_sessions.SessionProvider::restore_from_journal(
    prov_b.export_journal(),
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
  let snap_a_digest = prov_a_rec.export_journal().digest()

  inspect(
    coord.initial_transcript_digest().to_hex(),
    content=(
      #|fa5870dd5fc81141d1273ef4eca7eefb64dfb1b11054b749d2f8c9276b2de2ee
    ),
  )
  inspect(
    sig.round2_transcript_digest.to_hex(),
    content=(
      #|f43bf1df2ccc8dc25fc59eca5ff2bd7f9c1e327cf5b8be082ddb3a5798048545
    ),
  )
  inspect(
    sig.signature_digest.to_hex(),
    content=(
      #|e9d0c8edb853f4c14c1ee3d31968bb60c22151cc32956570a23d7ec0509df0de
    ),
  )
  inspect(
    snap_a_digest.to_hex(),
    content=(
      #|76d9c293dc1897538c5909163ddccd0ad5aee36ee3ceb53291c430afdfc38fa5
    ),
  )
}
