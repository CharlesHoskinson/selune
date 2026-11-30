///|
fn wb_key32(seed : Int) -> FixedArray[Byte] {
  let out = FixedArray::make(32, b'\x00')
  for i = 0; i < 32; i = i + 1 {
    out[i] = ((seed * 53 + i * 17 + 11) & 0xff).to_byte()
  }
  out
}

///|
fn wb_nonce12(seq : Int) -> FixedArray[Byte] {
  let out = FixedArray::make(12, b'\x00')
  out[0] = b'\xaa'
  out[1] = b'\x55'
  out[8] = ((seq >> 24) & 0xff).to_byte()
  out[9] = ((seq >> 16) & 0xff).to_byte()
  out[10] = ((seq >> 8) & 0xff).to_byte()
  out[11] = (seq & 0xff).to_byte()
  out
}

///|
fn wb_setup_provider() -> (KeyProvider, FixedArray[Byte], FixedArray[Byte], FixedArray[Byte]) {
  let p = KeyProvider::new("wb-provider")
  let aead_key = wb_key32(1)
  let sign_seed = wb_key32(2)
  let _ = p.import_aead_key("aead-primary", aead_key, 1L, [Seal, Wrap]).unwrap()
  let _ = p.add_alias("aead-primary", "aead-alias").unwrap()
  let signer = p
    .import_signing_key("signer-main", sign_seed, 1L, [Sign, Verify])
    .unwrap()
  let pub_key = hex_to_fixed(signer.public_key_hex, 32).unwrap()
  (p, aead_key, sign_seed, pub_key)
}

///|
fn wb_recipients() -> (Array[RecipientSpec], FixedArray[Byte], FixedArray[Byte], FixedArray[Byte], FixedArray[Byte]) {
  let alice_sk = wb_key32(101)
  let bob_sk = wb_key32(102)
  let carol_sk = wb_key32(103)
  let dave_sk = wb_key32(104)
  // Deliberately unsorted to verify canonical UTF-8 lexicographical sorting
  let specs : Array[RecipientSpec] = [
    { recipient_id: "dave", x25519_public_key: x25519_public_key(dave_sk).unwrap() },
    { recipient_id: "bob", x25519_public_key: x25519_public_key(bob_sk).unwrap() },
    { recipient_id: "carol", x25519_public_key: x25519_public_key(carol_sk).unwrap() },
    { recipient_id: "alice", x25519_public_key: x25519_public_key(alice_sk).unwrap() },
  ]
  (specs, alice_sk, bob_sk, carol_sk, dave_sk)
}

///|
test "seal.admit: deny joint admission across aliases & reimported handles, admit physically independent pair" {
  let (p, aead_key, _sign_seed, _pub) = wb_setup_provider()
  // Also import the exact same key bytes under a third independent alias
  let h3 = p.import_aead_key("aead-reimport-alias", aead_key, 1L, [Seal, Wrap]).unwrap()
  let h1 = p.resolve_handle("aead-primary", Some(1L)).unwrap()
  let h2 = p.resolve_handle("aead-alias", Some(1L)).unwrap()
  assert_eq(h1.physical_key_id, h2.physical_key_id)
  assert_eq(h1.physical_key_id, h3.physical_key_id)

  // Nonce hex case normalization resolves to identical physical NonceIdentity
  let n_low = p
    .resolve_nonce_identity_hex("aead-primary", Some(1L), "aa550000000000000000000f")
    .unwrap()
  let n_up = p
    .resolve_nonce_identity_hex("aead-alias", Some(1L), "AA550000000000000000000F")
    .unwrap()
  assert_eq(n_low, n_up)

  let ceiling = @ct.ResourceCeiling::default_v030()
  let shared_nonce = wb_nonce12(7)
  let j1 : EncryptionJobSpec = {
    request_id: "req-alias-1",
    key_alias: "aead-primary",
    expected_key_epoch: Some(1L),
    nonce: shared_nonce,
    intent_digest: sha256_digest(b"i1"),
    payload_bytes: 64,
    aad_bytes: 32,
    recipient_count: 2,
  }
  let j2 : EncryptionJobSpec = {
    request_id: "req-alias-2",
    key_alias: "aead-alias",
    expected_key_epoch: Some(1L),
    nonce: shared_nonce,
    intent_digest: sha256_digest(b"i2"),
    payload_bytes: 64,
    aad_bytes: 32,
    recipient_count: 2,
  }
  // Joint admission across aliases MUST be rejected atomically with ZERO reservations
  match admit_joint_pair(p, ceiling, j1, j2) {
    Err(rej) => {
      assert_eq(rej.code, ConflictDetected)
      assert_eq(rej.conflicting_request_id, "req-alias-1")
      assert_eq(rej.physical_identity, Some(p.resolve_nonce_identity("aead-primary", Some(1L), shared_nonce).unwrap()))
    }
    Ok(_) => abort("expected joint admission denial on aliased physical (key, nonce)")
  }
  assert_eq(p.reservation_count(), 0)

  // Joint admission across reimported-material alias MUST also fail atomically
  let j2_reimp = { ..j2, request_id: "req-alias-3", key_alias: "aead-reimport-alias" }
  match admit_joint_pair(p, ceiling, j1, j2_reimp) {
    Err(rej) => assert_eq(rej.code, ConflictDetected)
    Ok(_) => abort("expected joint admission denial across reimported alias")
  }
  assert_eq(p.reservation_count(), 0)

  // Physically independent pair (different nonce on same key) MUST be admitted
  let j2_diff_nonce = { ..j2, request_id: "req-indep-2", nonce: wb_nonce12(8) }
  let (a1, a2) = admit_joint_pair(p, ceiling, j1, j2_diff_nonce).unwrap()
  assert_true(verify_unique_physical_nonce_owners([a1, a2]))
  assert_eq(p.reservation_count(), 2)

  // Physically independent pair (different physical key bytes, SAME nonce!) MUST be admitted
  let second_key = wb_key32(99)
  let _ = p.import_aead_key("aead-second-phys", second_key, 1L, [Seal, Wrap]).unwrap()
  let j3 : EncryptionJobSpec = {
    ..j1,
    request_id: "req-second-key-1",
    key_alias: "aead-second-phys",
    nonce: shared_nonce,
  }
  let j4 : EncryptionJobSpec = {
    ..j1,
    request_id: "req-second-key-2",
    key_alias: "aead-primary",
    nonce: wb_nonce12(9),
  }
  let (a3, a4) = admit_joint_pair(p, ceiling, j3, j4).unwrap()
  assert_true(verify_unique_physical_nonce_owners([a1, a2, a3, a4]))
  assert_eq(p.reservation_count(), 4)
}

///|
test "seal.reserve: duplicate physical nonce rejected across aliases, warm restart, cold restart + key reimport, and journal tamper check" {
  let (p, aead_key, _sign_seed, _pub) = wb_setup_provider()
  let n1 = wb_nonce12(42)
  let res1 = p
    .reserve_nonce("req-orig-1", sha256_digest(b"m1"), "aead-primary", Some(1L), n1)
    .unwrap()
  assert_eq(res1.state, Reserved)

  // Immediate duplicate via second alias rejected BEFORE encryption
  assert_eq(
    p.reserve_nonce("req-dup-alias", sha256_digest(b"m2"), "aead-alias", Some(1L), n1),
    Err(NonceAlreadyReserved),
  )

  // Seal once succeeds; calling seal_and_wrap_reserved a second time on SAME reservation fails
  let (rcps, _a, _b, _c, _d) = wb_recipients()
  let sp = p
    .seal_and_wrap_reserved(
      res1,
      b"aad",
      b"secret",
      rcps,
      sha256_digest(b"ctx"),
      wb_key32(77),
    )
    .unwrap()
  assert_eq(
    p.seal_and_wrap_reserved(
      res1,
      b"aad",
      b"secret-2",
      rcps,
      sha256_digest(b"ctx"),
      wb_key32(78),
    ),
    Err(NonceAlreadyReserved),
  )
  let _ = p.mark_reservation_committed(sp.reservation, sha256_digest(b"done")).unwrap()

  // Reserve a second nonce and leave it in-flight when restart happens
  let n2 = wb_nonce12(43)
  let _res2 = p
    .reserve_nonce("req-inflight-crash", sha256_digest(b"m3"), "aead-primary", Some(1L), n2)
    .unwrap()

  // Warm restart burns in-flight reservation and keeps both n1 and n2 permanently reserved
  let warm = p.simulate_warm_restart().unwrap()
  assert_eq(
    warm.reserve_nonce("req-after-warm-1", sha256_digest(b"x"), "aead-alias", Some(1L), n1),
    Err(NonceAlreadyReserved),
  )
  assert_eq(
    warm.reserve_nonce("req-after-warm-2", sha256_digest(b"y"), "aead-primary", Some(1L), n2),
    Err(NonceAlreadyReserved),
  )
  let burned = warm.lookup_reservation(res1.identity.key_id, fixed_to_hex(n2)).unwrap()
  assert_eq(burned.state, BurnedOnCrash)
  assert_eq(
    warm.lookup_request("req-inflight-crash").unwrap().outcome,
    Unresolved("provider_restart"),
  )

  // Cold restart via durable journal (zero secret key bytes persisted!)
  let journal = p.export_durable_journal()
  // Tampered journal checksum rejected
  let bad_journal = FixedArray::make(journal.length(), b'\x00')
  for i = 0; i < journal.length(); i = i + 1 {
    bad_journal[i] = journal[i]
  }
  bad_journal[10] = (bad_journal[10].to_int() ^ 0x01).to_byte()
  match
    KeyProvider::restore_from_durable_journal(Bytes::from_array(bad_journal)) {
    Err(InvalidProof) => ()
    _ => abort("expected InvalidProof for tampered durable journal")
  }
  // Truncated journal rejected
  match KeyProvider::restore_from_durable_journal(b"SCJ1short") {
    Err(InvalidEncoding) => ()
    _ => abort("expected InvalidEncoding for truncated durable journal")
  }
  // Signed body with trailing bytes rejected with TrailingBytes
  let body_plus_extra = FixedArray::make(journal.length() - 32 + 3, b'\x00')
  for i = 0; i < journal.length() - 32; i = i + 1 {
    body_plus_extra[i] = journal[i]
  }
  body_plus_extra[journal.length() - 32] = b'\xde'
  body_plus_extra[journal.length() - 31] = b'\xad'
  body_plus_extra[journal.length() - 30] = b'\xbe'
  let body_extra_bytes = Bytes::from_array(body_plus_extra)
  let forged_mac = sha256_raw(body_extra_bytes)
  let trailing_journal = FixedArray::make(body_plus_extra.length() + 32, b'\x00')
  for i = 0; i < body_plus_extra.length(); i = i + 1 {
    trailing_journal[i] = body_plus_extra[i]
  }
  for i = 0; i < 32; i = i + 1 {
    trailing_journal[body_plus_extra.length() + i] = forged_mac[i]
  }
  match
    KeyProvider::restore_from_durable_journal(Bytes::from_array(trailing_journal)) {
    Err(TrailingBytes) => ()
    _ => abort("expected TrailingBytes for extra bytes inside signed journal")
  }

  let cold = KeyProvider::restore_from_durable_journal(journal).unwrap()
  // Before key reimport, old alias is stale
  assert_eq(cold.resolve_handle("aead-primary", None), Err(StaleKeyHandle))

  // Reimport the exact same physical key bytes under a BRAND-NEW alias AND bumped epoch (99L)
  let reimp = cold
    .import_aead_key("brand-new-reimport", aead_key, 99L, [Seal, Wrap])
    .unwrap()
  assert_eq(reimp.physical_key_id, res1.identity.key_id)

  // Both previously committed (n1) and previously in-flight crashed (n2) nonces MUST be rejected!
  assert_eq(
    cold.reserve_nonce(
      "req-reimport-dup-1",
      sha256_digest(b"r1"),
      "brand-new-reimport",
      Some(99L),
      n1,
    ),
    Err(NonceAlreadyReserved),
  )
  assert_eq(
    cold.reserve_nonce(
      "req-reimport-dup-2",
      sha256_digest(b"r2"),
      "brand-new-reimport",
      Some(99L),
      n2,
    ),
    Err(NonceAlreadyReserved),
  )

  // Fresh nonce n3 on reimported key succeeds
  let n3 = wb_nonce12(44)
  assert_true(
    cold
      .reserve_nonce(
        "req-reimport-fresh",
        sha256_digest(b"r3"),
        "brand-new-reimport",
        Some(99L),
        n3,
      )
      is Ok(_),
  )
}

///|
test "SCR-036 custody: export denial, revocation across aliases & reimport, stale epoch, and policy enforcement" {
  let (p, aead_key, _sign_seed, _pub) = wb_setup_provider()
  assert_eq(p.export_secret("aead-primary"), Err(ExportForbidden))
  assert_eq(p.export_secret("signer-main"), Err(ExportForbidden))

  // Stale epoch handle rejected
  assert_eq(p.resolve_handle("aead-primary", Some(2L)), Err(StaleKeyHandle))

  // Retired alias rejected while other alias stays active
  let _ = p.retire_alias("aead-alias").unwrap()
  assert_eq(p.resolve_handle("aead-alias", None), Err(StaleKeyHandle))
  assert_true(p.resolve_handle("aead-primary", Some(1L)) is Ok(_))

  // Wrong key operation policy rejected
  let seal_only_key = wb_key32(55)
  let _ = p.import_aead_key("seal-only", seal_only_key, 1L, [Open]).unwrap()
  assert_eq(
    p.reserve_nonce("req-unauth", sha256_digest(b"u"), "seal-only", Some(1L), wb_nonce12(1)),
    Err(UnauthorizedOperation),
  )

  // Revoke physical key -> blocks ALL aliases AND survives cold restart + key reimport!
  let _ = p.add_alias("aead-primary", "aead-second").unwrap()
  let _ = p.revoke_key("aead-primary").unwrap()
  assert_eq(p.resolve_handle("aead-primary", None), Err(RevokedKey))
  assert_eq(p.resolve_handle("aead-second", None), Err(RevokedKey))

  let cold = KeyProvider::restore_from_durable_journal(p.export_durable_journal()).unwrap()
  let _ = cold.import_aead_key("resurrect-attempt", aead_key, 5L, [Seal, Wrap]).unwrap()
  assert_eq(cold.resolve_handle("resurrect-attempt", Some(5L)), Err(RevokedKey))
  assert_eq(
    cold.reserve_nonce("req-revoked", sha256_digest(b"rv"), "resurrect-attempt", Some(5L), wb_nonce12(5)),
    Err(RevokedKey),
  )
}

///|
test "SCR-036 artifact registry: full tamper matrix, bad contexts, wrong recipient keys, and rogue envelope swap" {
  let (p, _aead, _sign, pub_key) = wb_setup_provider()
  let (rcps, alice_sk, bob_sk, carol_sk, dave_sk) = wb_recipients()
  let outsider_sk = wb_key32(250)
  let reg = ArtifactRegistry::new("reg-alpha", @ct.ResourceCeiling::default_v030())
  let ctx : ArtifactContext = {
    registry_id: "reg-alpha",
    artifact_id: "firmware-image",
    release_version: 3,
    content_type: "application/octet-stream",
    domain_label: "selune.v030.firmware",
  }
  let pt = @utf8.encode("confidential-release-image-bytes-0123456789")
  let batch = reg
    .execute_batch(
      p,
      [
        {
          request_id: "fw-1",
          key_alias: "aead-primary",
          expected_key_epoch: Some(1L),
          signer_alias: "signer-main",
          expected_signer_epoch: Some(1L),
          nonce: wb_nonce12(1),
          context: ctx,
          plaintext: pt,
          recipients: rcps,
          wrap_seed: wb_key32(200),
          fault: NoFault,
        },
      ],
      2,
    )
    .unwrap()
  assert_eq(batch.committed_count, 1)
  let bundle = reg.get_artifact("firmware-image", 3).unwrap()

  // Envelopes must be canonically sorted: alice, bob, carol, dave
  assert_eq(bundle.envelopes[0].recipient_id, "alice")
  assert_eq(bundle.envelopes[1].recipient_id, "bob")
  assert_eq(bundle.envelopes[2].recipient_id, "carol")
  assert_eq(bundle.envelopes[3].recipient_id, "dave")

  // All 4 authorized recipients recover exact plaintext
  for pair in [
    ("alice", alice_sk),
    ("bob", bob_sk),
    ("carol", carol_sk),
    ("dave", dave_sk),
  ] {
    let (rid, rsk) = pair
    let opened = open_artifact_for_recipient(bundle, ctx, pub_key, rid, rsk).unwrap()
    assert_true(ct_equal_bytes(opened, pt))
  }

  // Wrong recipient keys & unauthorized outsider
  assert_eq(
    open_artifact_for_recipient(bundle, ctx, pub_key, "alice", bob_sk),
    Err(UnauthorizedOperation),
  )
  assert_eq(
    open_artifact_for_recipient(bundle, ctx, pub_key, "alice", outsider_sk),
    Err(UnauthorizedOperation),
  )
  assert_eq(
    open_artifact_for_recipient(bundle, ctx, pub_key, "outsider", outsider_sk),
    Err(UnauthorizedOperation),
  )

  // Every bad context field deterministically returns BoundaryMismatch
  assert_eq(
    open_artifact_for_recipient(bundle, { ..ctx, registry_id: "reg-beta" }, pub_key, "alice", alice_sk),
    Err(BoundaryMismatch),
  )
  assert_eq(
    open_artifact_for_recipient(bundle, { ..ctx, artifact_id: "other" }, pub_key, "alice", alice_sk),
    Err(BoundaryMismatch),
  )
  assert_eq(
    open_artifact_for_recipient(bundle, { ..ctx, release_version: 4 }, pub_key, "alice", alice_sk),
    Err(BoundaryMismatch),
  )
  assert_eq(
    open_artifact_for_recipient(bundle, { ..ctx, content_type: "text/plain" }, pub_key, "alice", alice_sk),
    Err(BoundaryMismatch),
  )
  assert_eq(
    open_artifact_for_recipient(bundle, { ..ctx, domain_label: "wrong" }, pub_key, "alice", alice_sk),
    Err(BoundaryMismatch),
  )

  // Tamper 1: altered ciphertext bit
  let bad_ct = FixedArray::make(bundle.ciphertext.length(), b'\x00')
  for i = 0; i < bundle.ciphertext.length(); i = i + 1 {
    bad_ct[i] = bundle.ciphertext[i]
  }
  bad_ct[0] = (bad_ct[0].to_int() ^ 1).to_byte()
  assert_eq(
    open_artifact_for_recipient(
      { ..bundle, ciphertext: Bytes::from_array(bad_ct) },
      ctx,
      pub_key,
      "alice",
      alice_sk,
    ),
    Err(InvalidProof),
  )

  // Tamper 2: altered AEAD tag bit
  let bad_tag = clone_fixed(bundle.aead_tag)
  bad_tag[15] = (bad_tag[15].to_int() ^ 1).to_byte()
  assert_eq(
    open_artifact_for_recipient(
      { ..bundle, aead_tag: bad_tag },
      ctx,
      pub_key,
      "alice",
      alice_sk,
    ),
    Err(InvalidProof),
  )

  // Tamper 3: altered suite
  assert_eq(
    open_artifact_for_recipient(
      { ..bundle, aead_suite: Sha256 },
      ctx,
      pub_key,
      "alice",
      alice_sk,
    ),
    Err(UnauthorizedOperation),
  )

  // Tamper 4: altered release signature bit & wrong publisher key
  let bad_sig = clone_fixed(bundle.release_signature)
  bad_sig[0] = (bad_sig[0].to_int() ^ 0x40).to_byte()
  assert_eq(
    open_artifact_for_recipient(
      { ..bundle, release_signature: bad_sig },
      ctx,
      pub_key,
      "alice",
      alice_sk,
    ),
    Err(InvalidProof),
  )
  let wrong_pub = ed25519_public_key(wb_key32(251)).unwrap()
  assert_eq(
    open_artifact_for_recipient(bundle, ctx, wrong_pub, "alice", alice_sk),
    Err(InvalidProof),
  )

  // Tamper 5: reordered envelopes
  let reordered = [
    bundle.envelopes[1],
    bundle.envelopes[0],
    bundle.envelopes[2],
    bundle.envelopes[3],
  ]
  assert_eq(
    open_artifact_for_recipient(
      { ..bundle, envelopes: reordered },
      ctx,
      pub_key,
      "alice",
      alice_sk,
    ),
    Err(InvalidFieldOrder),
  )

  // Tamper 6: dropped recipient envelope (signature binds full recipient list!)
  let dropped = [bundle.envelopes[0], bundle.envelopes[1], bundle.envelopes[2]]
  assert_eq(
    open_artifact_for_recipient(
      { ..bundle, envelopes: dropped },
      ctx,
      pub_key,
      "alice",
      alice_sk,
    ),
    Err(InvalidProof),
  )

  // Tamper 7: altered recipient wrap tag in Dave's envelope fails verification even for Alice
  let dave_bad_tag = clone_fixed(bundle.envelopes[3].wrapped_cek_tag)
  dave_bad_tag[0] = (dave_bad_tag[0].to_int() ^ 1).to_byte()
  let envs_dave_bad = [
    bundle.envelopes[0],
    bundle.envelopes[1],
    bundle.envelopes[2],
    { ..bundle.envelopes[3], wrapped_cek_tag: dave_bad_tag },
  ]
  assert_eq(
    open_artifact_for_recipient(
      { ..bundle, envelopes: envs_dave_bad },
      ctx,
      pub_key,
      "alice",
      alice_sk,
    ),
    Err(InvalidProof),
  )
}

///|
test "SCR-036 ceilings: max_items, max_bytes, max_gas enforce strict bounds without burning nonces" {
  let (p, _aead, _sign, _pub) = wb_setup_provider()
  let (rcps, _a, _b, _c, _d) = wb_recipients()
  let tight_ceiling : @ct.ResourceCeiling = {
    max_items: 4,
    max_bytes: 1024,
    max_depth: 8,
    max_snapshots: 8,
    max_work_units: 100L,
    max_gas: 5000L, // 4 recipients alone require 500 + 4*1500 + 1000 = 7500+ gas
  }
  let reg = ArtifactRegistry::new("tight-reg", tight_ceiling)
  let ctx : ArtifactContext = {
    registry_id: "tight-reg",
    artifact_id: "too-expensive",
    release_version: 1,
    content_type: "application/octet-stream",
    domain_label: "selune.v030.tight",
  }
  let res = reg
    .execute_batch(
      p,
      [
        {
          request_id: "over-gas-1",
          key_alias: "aead-primary",
          expected_key_epoch: Some(1L),
          signer_alias: "signer-main",
          expected_signer_epoch: Some(1L),
          nonce: wb_nonce12(88),
          context: ctx,
          plaintext: b"small",
          recipients: rcps,
          wrap_seed: wb_key32(205),
          fault: NoFault,
        },
      ],
      2,
    )
    .unwrap()
  assert_eq(res.committed_count, 0)
  assert_eq(res.rejected_count, 1)
  match res.records[0].outcome {
    Rejected(OutOfGas, _) => ()
    _ => abort("expected OutOfGas rejection")
  }
  // Rejected job MUST NOT have burned its nonce
  assert_eq(p.reservation_count(), 0)
}

///|
test "SCR-036 cancellation and crash stages: CancelBeforeReserve keeps nonce free; post-reserve cancel/crash burns permanently" {
  let (p, _aead, _sign, pub_key) = wb_setup_provider()
  let (rcps, alice_sk, _b, _c, _d) = wb_recipients()
  let reg = ArtifactRegistry::new("fault-reg", @ct.ResourceCeiling::default_v030())
  let base_ctx : ArtifactContext = {
    registry_id: "fault-reg",
    artifact_id: "a0",
    release_version: 1,
    content_type: "application/octet-stream",
    domain_label: "selune.v030.fault",
  }
  let n_before = wb_nonce12(1)
  let n_cancel_seal = wb_nonce12(2)
  let n_cancel_wrap = wb_nonce12(3)
  let n_crash_seal = wb_nonce12(4)
  let n_crash_wrap = wb_nonce12(5)
  let n_crash_sign = wb_nonce12(6)

  let r1 = reg
    .execute_batch(
      p,
      [
        {
          request_id: "f-cancel-before",
          key_alias: "aead-primary",
          expected_key_epoch: Some(1L),
          signer_alias: "signer-main",
          expected_signer_epoch: Some(1L),
          nonce: n_before,
          context: { ..base_ctx, artifact_id: "art-cb" },
          plaintext: b"p1",
          recipients: rcps,
          wrap_seed: wb_key32(10),
          fault: CancelBeforeReserve,
        },
        {
          request_id: "f-cancel-seal",
          key_alias: "aead-primary",
          expected_key_epoch: Some(1L),
          signer_alias: "signer-main",
          expected_signer_epoch: Some(1L),
          nonce: n_cancel_seal,
          context: { ..base_ctx, artifact_id: "art-cs" },
          plaintext: b"p2",
          recipients: rcps,
          wrap_seed: wb_key32(11),
          fault: CancelDuringSealing,
        },
        {
          request_id: "f-cancel-wrap",
          key_alias: "aead-primary",
          expected_key_epoch: Some(1L),
          signer_alias: "signer-main",
          expected_signer_epoch: Some(1L),
          nonce: n_cancel_wrap,
          context: { ..base_ctx, artifact_id: "art-cw" },
          plaintext: b"p3",
          recipients: rcps,
          wrap_seed: wb_key32(12),
          fault: CancelDuringWrapping,
        },
        {
          request_id: "f-crash-seal",
          key_alias: "aead-primary",
          expected_key_epoch: Some(1L),
          signer_alias: "signer-main",
          expected_signer_epoch: Some(1L),
          nonce: n_crash_seal,
          context: { ..base_ctx, artifact_id: "art-xs" },
          plaintext: b"p4",
          recipients: rcps,
          wrap_seed: wb_key32(13),
          fault: CrashDuringSealing,
        },
        {
          request_id: "f-crash-wrap",
          key_alias: "aead-primary",
          expected_key_epoch: Some(1L),
          signer_alias: "signer-main",
          expected_signer_epoch: Some(1L),
          nonce: n_crash_wrap,
          context: { ..base_ctx, artifact_id: "art-xw" },
          plaintext: b"p5",
          recipients: rcps,
          wrap_seed: wb_key32(14),
          fault: CrashDuringWrapping,
        },
        {
          request_id: "f-crash-sign",
          key_alias: "aead-primary",
          expected_key_epoch: Some(1L),
          signer_alias: "signer-main",
          expected_signer_epoch: Some(1L),
          nonce: n_crash_sign,
          context: { ..base_ctx, artifact_id: "art-xsg" },
          plaintext: b"p6",
          recipients: rcps,
          wrap_seed: wb_key32(15),
          fault: CrashDuringSigning,
        },
      ],
      3,
      schedule_mode=InterleavedRoundRobin,
    )
    .unwrap()
  assert_eq(r1.committed_count, 0)
  assert_eq(r1.cancelled_count, 3)
  assert_eq(r1.crashed_count, 3)
  assert_eq(reg.committed_count(), 0)
  // 5 nonces burned (all except CancelBeforeReserve)
  assert_eq(p.reservation_count(), 5)

  // Every post-reserve cancelled/crashed nonce MUST fail with NonceAlreadyReserved;
  // CancelBeforeReserve nonce MUST still be usable and commit cleanly!
  let r2 = reg
    .execute_batch(
      p,
      [
        {
          request_id: "retry-cb-ok",
          key_alias: "aead-primary",
          expected_key_epoch: Some(1L),
          signer_alias: "signer-main",
          expected_signer_epoch: Some(1L),
          nonce: n_before,
          context: { ..base_ctx, artifact_id: "art-cb" },
          plaintext: b"recovered-cb",
          recipients: rcps,
          wrap_seed: wb_key32(16),
          fault: NoFault,
        },
        {
          request_id: "retry-cs-fail",
          key_alias: "aead-alias",
          expected_key_epoch: Some(1L),
          signer_alias: "signer-main",
          expected_signer_epoch: Some(1L),
          nonce: n_cancel_seal,
          context: { ..base_ctx, artifact_id: "art-cs" },
          plaintext: b"p2",
          recipients: rcps,
          wrap_seed: wb_key32(17),
          fault: NoFault,
        },
        {
          request_id: "retry-cw-fail",
          key_alias: "aead-alias",
          expected_key_epoch: Some(1L),
          signer_alias: "signer-main",
          expected_signer_epoch: Some(1L),
          nonce: n_cancel_wrap,
          context: { ..base_ctx, artifact_id: "art-cw" },
          plaintext: b"p3",
          recipients: rcps,
          wrap_seed: wb_key32(18),
          fault: NoFault,
        },
        {
          request_id: "retry-xs-fail",
          key_alias: "aead-alias",
          expected_key_epoch: Some(1L),
          signer_alias: "signer-main",
          expected_signer_epoch: Some(1L),
          nonce: n_crash_seal,
          context: { ..base_ctx, artifact_id: "art-xs" },
          plaintext: b"p4",
          recipients: rcps,
          wrap_seed: wb_key32(19),
          fault: NoFault,
        },
        {
          request_id: "retry-xw-fail",
          key_alias: "aead-alias",
          expected_key_epoch: Some(1L),
          signer_alias: "signer-main",
          expected_signer_epoch: Some(1L),
          nonce: n_crash_wrap,
          context: { ..base_ctx, artifact_id: "art-xw" },
          plaintext: b"p5",
          recipients: rcps,
          wrap_seed: wb_key32(20),
          fault: NoFault,
        },
        {
          request_id: "retry-xsg-fail",
          key_alias: "aead-alias",
          expected_key_epoch: Some(1L),
          signer_alias: "signer-main",
          expected_signer_epoch: Some(1L),
          nonce: n_crash_sign,
          context: { ..base_ctx, artifact_id: "art-xsg" },
          plaintext: b"p6",
          recipients: rcps,
          wrap_seed: wb_key32(21),
          fault: NoFault,
        },
      ],
      2,
    )
    .unwrap()
  assert_eq(r2.committed_count, 1)
  assert_eq(r2.rejected_count, 5)
  for i = 1; i <= 5; i = i + 1 {
    match r2.records[i].outcome {
      Rejected(NonceAlreadyReserved, _) => ()
      _ => abort("expected NonceAlreadyReserved for previously burned nonce")
    }
  }
  let bundle = reg.get_artifact("art-cb", 1).unwrap()
  let pt = open_artifact_for_recipient(
    bundle,
    { ..base_ctx, artifact_id: "art-cb" },
    pub_key,
    "alice",
    alice_sk,
  ).unwrap()
  assert_true(ct_equal_bytes(pt, b"recovered-cb"))
}

///|
test "SCR-036 worker-count determinism across 1, 2, 3, 4, 8, 16 workers and all schedule modes" {
  let (d1, s1) = run_worker_count_parity_trial(1, ForwardLaneOrder).unwrap()
  for cfg in [
    (1, ReverseLaneOrder),
    (2, ForwardLaneOrder),
    (2, ReverseLaneOrder),
    (3, InterleavedRoundRobin),
    (4, ForwardLaneOrder),
    (4, InterleavedRoundRobin),
    (8, ReverseLaneOrder),
    (16, InterleavedRoundRobin),
  ] {
    let (w, mode) = cfg
    let (dw, sw) = run_worker_count_parity_trial(w, mode).unwrap()
    assert_eq(dw, d1)
    assert_eq(sw, s1)
  }
}

///|
test "SCR-036 adversarial: rogue re-signed envelope swap, bad registry context, duplicate artifact, and concurrent open parity" {
  let (p, _aead, _sign, pub_key) = wb_setup_provider()
  let (rcps, alice_sk, bob_sk, carol_sk, _dave_sk) = wb_recipients()
  let reg = ArtifactRegistry::new("reg-strict", @ct.ResourceCeiling::default_v030())
  let ctx : ArtifactContext = {
    registry_id: "reg-strict",
    artifact_id: "pkg-strict",
    release_version: 1,
    content_type: "application/octet-stream",
    domain_label: "selune.v030.strict",
  }

  // Submitting wrong registry_id MUST reject BoundaryMismatch without burning nonce
  let n_wrong_reg = wb_nonce12(300)
  let bad_reg_res = reg
    .execute_batch(
      p,
      [
        {
          request_id: "wrong-reg-1",
          key_alias: "aead-primary",
          expected_key_epoch: Some(1L),
          signer_alias: "signer-main",
          expected_signer_epoch: Some(1L),
          nonce: n_wrong_reg,
          context: { ..ctx, registry_id: "other-registry" },
          plaintext: b"nope",
          recipients: rcps,
          wrap_seed: wb_key32(210),
          fault: NoFault,
        },
      ],
      2,
    )
    .unwrap()
  assert_eq(bad_reg_res.rejected_count, 1)
  assert_eq(p.reservation_count(), 0)
  match bad_reg_res.records[0].outcome {
    Rejected(BoundaryMismatch, _) => ()
    _ => abort("expected BoundaryMismatch for wrong registry_id")
  }

  // Now commit the legitimate artifact + attempt duplicate artifact release in same batch
  let n_good = wb_nonce12(301)
  let n_dup_art = wb_nonce12(302)
  let batch = reg
    .execute_batch(
      p,
      [
        {
          request_id: "good-1",
          key_alias: "aead-primary",
          expected_key_epoch: Some(1L),
          signer_alias: "signer-main",
          expected_signer_epoch: Some(1L),
          nonce: n_good,
          context: ctx,
          plaintext: b"authentic-strict-payload",
          recipients: rcps,
          wrap_seed: wb_key32(211),
          fault: NoFault,
        },
        {
          request_id: "dup-art-2",
          key_alias: "aead-primary",
          expected_key_epoch: Some(1L),
          signer_alias: "signer-main",
          expected_signer_epoch: Some(1L),
          nonce: n_dup_art,
          context: ctx,
          plaintext: b"duplicate-release",
          recipients: rcps,
          wrap_seed: wb_key32(212),
          fault: NoFault,
        },
      ],
      2,
    )
    .unwrap()
  assert_eq(batch.committed_count, 1)
  assert_eq(batch.rejected_count, 1)
  match batch.records[1].outcome {
    Rejected(ConflictDetected, _) => ()
    _ => abort("expected ConflictDetected for duplicate artifact_id+version")
  }
  // Duplicate artifact rejection happened pre-reserve so n_dup_art stays free
  assert_eq(p.reservation_count(), 1)

  let bundle = reg.get_artifact("pkg-strict", 1).unwrap()

  // Rogue publisher attack: swap Alice's envelope under Bob's recipient_id and re-sign with rogue key
  let rogue_seed = wb_key32(249)
  let rogue_pub = ed25519_public_key(rogue_seed).unwrap()
  let swapped_env : RecipientEnvelope = {
    ..bundle.envelopes[0], // Alice's envelope
    recipient_id: "bob",
  }
  let rogue_envs : Array[RecipientEnvelope] = [swapped_env]
  let rogue_env_commit = compute_envelopes_commitment(rogue_envs)
  let rogue_transcript = build_release_signing_transcript(
    bundle.aead_suite,
    bundle.wrap_suite,
    bundle.sig_suite,
    bundle.context,
    bundle.nonce,
    bundle.ciphertext_commitment,
    rogue_env_commit,
    "rogue-signer",
    1L,
  )
  let rogue_sig = ed25519_sign(rogue_seed, rogue_transcript).unwrap()
  let rogue_digest = compute_bundle_digest(
    bundle.version,
    bundle.aead_suite,
    bundle.wrap_suite,
    bundle.sig_suite,
    bundle.context,
    bundle.nonce,
    bundle.ciphertext,
    bundle.aead_tag,
    bundle.ciphertext_commitment,
    rogue_envs,
    rogue_env_commit,
    "rogue-signer",
    1L,
    rogue_sig,
  )
  let rogue_bundle : SealedArtifactBundle = {
    ..bundle,
    envelopes: rogue_envs,
    envelopes_commitment: rogue_env_commit,
    signer_key_id: "rogue-signer",
    signer_key_epoch: 1L,
    release_signature: rogue_sig,
    bundle_digest: rogue_digest,
  }
  // Against genuine publisher pubkey -> fails signature check (InvalidProof)
  assert_eq(
    open_artifact_for_recipient(rogue_bundle, ctx, pub_key, "bob", bob_sk),
    Err(InvalidProof),
  )
  // Even against rogue publisher pubkey, Bob's X25519 wrap AAD/key mismatch STILL denies unwrap!
  assert_eq(
    open_artifact_for_recipient(rogue_bundle, ctx, rogue_pub, "bob", bob_sk),
    Err(UnauthorizedOperation),
  )

  // Concurrent open determinism across 1, 2, 4, 8 workers
  let open_reqs : Array[RecipientOpenRequest] = [
    { recipient_id: "alice", x25519_secret_key: alice_sk, expected_context: ctx },
    { recipient_id: "bob", x25519_secret_key: bob_sk, expected_context: ctx },
    { recipient_id: "carol", x25519_secret_key: carol_sk, expected_context: ctx },
    { recipient_id: "bob", x25519_secret_key: alice_sk, expected_context: ctx },
  ]
  let ref_open = concurrent_open_recipients(
    bundle,
    pub_key,
    open_reqs,
    1,
    schedule_mode=ForwardLaneOrder,
  ).unwrap()
  assert_eq(ref_open.opened_count, 3)
  assert_eq(ref_open.denied_count, 1)
  for pair in [
    (2, ReverseLaneOrder),
    (4, InterleavedRoundRobin),
    (8, ReverseLaneOrder),
  ] {
    let (w, mode) = pair
    let res = concurrent_open_recipients(
      bundle,
      pub_key,
      open_reqs,
      w,
      schedule_mode=mode,
    ).unwrap()
    assert_eq(res.outcome_digest, ref_open.outcome_digest)
    assert_eq(res.opened_count, ref_open.opened_count)
    assert_eq(res.denied_count, ref_open.denied_count)
  }
}

///|
test "SCR-036 edge cases: empty plaintext artifact round-trip and key rotation to new physical key allows fresh nonce namespace" {
  let (p, _aead_old, _sign, pub_key) = wb_setup_provider()
  let (rcps, alice_sk, _bob_sk, _carol_sk, _dave_sk) = wb_recipients()
  let reg = ArtifactRegistry::new("edge-reg", @ct.ResourceCeiling::default_v030())
  let n_shared = wb_nonce12(500)
  let ctx1 : ArtifactContext = {
    registry_id: "edge-reg",
    artifact_id: "empty-payload-art",
    release_version: 1,
    content_type: "application/octet-stream",
    domain_label: "selune.v030.edge",
  }
  let b1 = reg
    .execute_batch(
      p,
      [
        {
          request_id: "empty-pt-1",
          key_alias: "aead-primary",
          expected_key_epoch: Some(1L),
          signer_alias: "signer-main",
          expected_signer_epoch: Some(1L),
          nonce: n_shared,
          context: ctx1,
          plaintext: b"",
          recipients: rcps,
          wrap_seed: wb_key32(220),
          fault: NoFault,
        },
      ],
      1,
    )
    .unwrap()
  assert_eq(b1.committed_count, 1)
  let bundle1 = reg.get_artifact("empty-payload-art", 1).unwrap()
  let opened1 = open_artifact_for_recipient(
    bundle1,
    ctx1,
    pub_key,
    "alice",
    alice_sk,
  ).unwrap()
  assert_eq(opened1.length(), 0)

  // Rotate alias "aead-primary" to genuinely NEW physical key bytes at epoch 2L
  let aead_new = wb_key32(221)
  let new_h = p.import_aead_key("aead-primary", aead_new, 2L, [Seal, Wrap]).unwrap()
  // Old epoch 1L handle on rotated alias MUST now be rejected as StaleKeyHandle
  assert_eq(p.resolve_handle("aead-primary", Some(1L)), Err(StaleKeyHandle))
  // New physical key has its own distinct physical_key_id, so n_shared is valid under the new physical key!
  let ctx2 : ArtifactContext = { ..ctx1, release_version: 2 }
  let b2 = reg
    .execute_batch(
      p,
      [
        {
          request_id: "rotated-key-2",
          key_alias: "aead-primary",
          expected_key_epoch: Some(2L),
          signer_alias: "signer-main",
          expected_signer_epoch: Some(1L),
          nonce: n_shared,
          context: ctx2,
          plaintext: b"post-rotation-payload",
          recipients: rcps,
          wrap_seed: wb_key32(222),
          fault: NoFault,
        },
      ],
      2,
    )
    .unwrap()
  assert_eq(b2.committed_count, 1)
  let bundle2 = reg.get_artifact("empty-payload-art", 2).unwrap()
  let opened2 = open_artifact_for_recipient(
    bundle2,
    ctx2,
    pub_key,
    "alice",
    alice_sk,
  ).unwrap()
  assert_true(ct_equal_bytes(opened2, b"post-rotation-payload"))
  // Verify old alias ("aead-alias" still pointing to old physical key at epoch 1L) STILL rejects n_shared!
  assert_eq(
    p.reserve_nonce(
      "old-phys-dup",
      sha256_digest(b"old"),
      "aead-alias",
      Some(1L),
      n_shared,
    ),
    Err(NonceAlreadyReserved),
  )
  assert_true(
    new_h.physical_key_id !=
    p.resolve_handle("aead-alias", Some(1L)).unwrap().physical_key_id,
  )
}

///|
fn wb_unwrap_recipient_cek(
  bundle : SealedArtifactBundle,
  recipient_id : String,
  recipient_sk : FixedArray[Byte],
) -> FixedArray[Byte] {
  let rpub = x25519_public_key(recipient_sk).unwrap()
  let mut matched : RecipientEnvelope? = None
  for env in bundle.envelopes {
    if env.recipient_id == recipient_id {
      matched = Some(env)
      break
    }
  }
  let env = matched.unwrap()
  let shared = x25519_scalarmult(recipient_sk, env.ephemeral_public_key).unwrap()
  let ctx_digest = bundle.context.digest()
  let wk = derive_recipient_wrap_key(
    shared,
    ctx_digest,
    recipient_id,
    env.ephemeral_public_key,
    rpub,
  ).unwrap()
  let waad = build_recipient_wrap_aad(
    ctx_digest,
    recipient_id,
    env.ephemeral_public_key,
    rpub,
  )
  let cek_b = chacha20_poly1305_open(
    wk,
    env.wrap_nonce,
    waad,
    env.wrapped_cek_ciphertext,
    env.wrapped_cek_tag,
  ).unwrap()
  bytes_to_fixed(cek_b, 32).unwrap()
}

///|
test "RB-21 negative control: per-artifact CEK isolation prevents recipient of Artifact A from decrypting Artifact B under same provider key" {
  let (p, provider_master_key, _sign, pub_key) = wb_setup_provider()
  let (_rcps, alice_sk, bob_sk, carol_sk, _dave_sk) = wb_recipients()
  let alice_pk = x25519_public_key(alice_sk).unwrap()
  let bob_pk = x25519_public_key(bob_sk).unwrap()
  let carol_pk = x25519_public_key(carol_sk).unwrap()

  let reg = ArtifactRegistry::new("rb21-reg", @ct.ResourceCeiling::default_v030())
  let ctx_a : ArtifactContext = {
    registry_id: "rb21-reg",
    artifact_id: "artifact-alpha",
    release_version: 1,
    content_type: "application/octet-stream",
    domain_label: "selune.v030.rb21",
  }
  let ctx_b : ArtifactContext = {
    ..ctx_a,
    artifact_id: "artifact-beta",
  }
  let ctx_c : ArtifactContext = {
    ..ctx_a,
    artifact_id: "artifact-gamma",
  }
  let shared_wrap_seed = wb_key32(230)

  // Seal Artifact A (Alice-only), Artifact B (Bob-only), and Artifact C (Carol-only via alias)
  // under the EXACT SAME physical provider master key and even the same wrap_seed.
  let res = reg
    .execute_batch(
      p,
      [
        {
          request_id: "rb21-req-a",
          key_alias: "aead-primary",
          expected_key_epoch: Some(1L),
          signer_alias: "signer-main",
          expected_signer_epoch: Some(1L),
          nonce: wb_nonce12(601),
          context: ctx_a,
          plaintext: b"alice-confidential-alpha",
          recipients: [{ recipient_id: "alice", x25519_public_key: alice_pk }],
          wrap_seed: shared_wrap_seed,
          fault: NoFault,
        },
        {
          request_id: "rb21-req-b",
          key_alias: "aead-primary",
          expected_key_epoch: Some(1L),
          signer_alias: "signer-main",
          expected_signer_epoch: Some(1L),
          nonce: wb_nonce12(602),
          context: ctx_b,
          plaintext: b"bob-top-secret-beta",
          recipients: [{ recipient_id: "bob", x25519_public_key: bob_pk }],
          wrap_seed: shared_wrap_seed,
          fault: NoFault,
        },
        {
          request_id: "rb21-req-c",
          key_alias: "aead-alias",
          expected_key_epoch: Some(1L),
          signer_alias: "signer-main",
          expected_signer_epoch: Some(1L),
          nonce: wb_nonce12(603),
          context: ctx_c,
          plaintext: b"carol-private-gamma",
          recipients: [{ recipient_id: "carol", x25519_public_key: carol_pk }],
          wrap_seed: shared_wrap_seed,
          fault: NoFault,
        },
      ],
      2,
    )
    .unwrap()
  assert_eq(res.committed_count, 3)

  let bundle_a = reg.get_artifact("artifact-alpha", 1).unwrap()
  let bundle_b = reg.get_artifact("artifact-beta", 1).unwrap()
  let bundle_c = reg.get_artifact("artifact-gamma", 1).unwrap()

  // Authorized recipients open their own artifacts cleanly
  assert_true(
    ct_equal_bytes(
      open_artifact_for_recipient(bundle_a, ctx_a, pub_key, "alice", alice_sk).unwrap(),
      b"alice-confidential-alpha",
    ),
  )
  assert_true(
    ct_equal_bytes(
      open_artifact_for_recipient(bundle_b, ctx_b, pub_key, "bob", bob_sk).unwrap(),
      b"bob-top-secret-beta",
    ),
  )
  assert_true(
    ct_equal_bytes(
      open_artifact_for_recipient(bundle_c, ctx_c, pub_key, "carol", carol_sk).unwrap(),
      b"carol-private-gamma",
    ),
  )

  // Unwrap per-artifact CEKs and verify pairwise distinctness & isolation from provider master key
  let cek_a = wb_unwrap_recipient_cek(bundle_a, "alice", alice_sk)
  let cek_b = wb_unwrap_recipient_cek(bundle_b, "bob", bob_sk)
  let cek_c = wb_unwrap_recipient_cek(bundle_c, "carol", carol_sk)

  assert_false(ct_equal_fixed(cek_a, cek_b))
  assert_false(ct_equal_fixed(cek_a, cek_c))
  assert_false(ct_equal_fixed(cek_b, cek_c))
  assert_false(ct_equal_fixed(cek_a, provider_master_key))
  assert_false(ct_equal_fixed(cek_b, provider_master_key))
  assert_false(ct_equal_fixed(cek_c, provider_master_key))

  // RB-21 direct exploit attempt: Recipient 1 (Alice) uses unwrapped cek_A to decrypt Artifact B & C -> MUST FAIL!
  let aad_a = build_artifact_aead_aad(
    ctx_a,
    bundle_a.aead_suite,
    bundle_a.wrap_suite,
    bundle_a.sig_suite,
  )
  let aad_b = build_artifact_aead_aad(
    ctx_b,
    bundle_b.aead_suite,
    bundle_b.wrap_suite,
    bundle_b.sig_suite,
  )
  let aad_c = build_artifact_aead_aad(
    ctx_c,
    bundle_c.aead_suite,
    bundle_c.wrap_suite,
    bundle_c.sig_suite,
  )
  assert_eq(
    chacha20_poly1305_open(
      cek_a,
      bundle_b.nonce,
      aad_b,
      bundle_b.ciphertext,
      bundle_b.aead_tag,
    ),
    None,
  )
  assert_eq(
    chacha20_poly1305_open(
      cek_a,
      bundle_c.nonce,
      aad_c,
      bundle_c.ciphertext,
      bundle_c.aead_tag,
    ),
    None,
  )
  assert_eq(
    chacha20_poly1305_open(
      cek_b,
      bundle_a.nonce,
      aad_a,
      bundle_a.ciphertext,
      bundle_a.aead_tag,
    ),
    None,
  )
  // Even provider_master_key directly MUST NOT decrypt any artifact ciphertext directly
  assert_eq(
    chacha20_poly1305_open(
      provider_master_key,
      bundle_a.nonce,
      aad_a,
      bundle_a.ciphertext,
      bundle_a.aead_tag,
    ),
    None,
  )
  assert_eq(
    chacha20_poly1305_open(
      provider_master_key,
      bundle_b.nonce,
      aad_b,
      bundle_b.ciphertext,
      bundle_b.aead_tag,
    ),
    None,
  )
  // Registry open API also denies Alice on Artifact B
  assert_eq(
    open_artifact_for_recipient(bundle_b, ctx_b, pub_key, "alice", alice_sk),
    Err(UnauthorizedOperation),
  )
  assert_eq(
    open_artifact_for_recipient(bundle_b, ctx_b, pub_key, "bob", alice_sk),
    Err(UnauthorizedOperation),
  )
}

///|
test "SCR-036 standalone acceptance fixture passes end-to-end" {
  let report = run_standalone_acceptance_fixture().unwrap()
  assert_eq(report.checks_passed, 10)
  assert_true(report.alias_joint_admission_denied)
  assert_true(report.reimport_duplicate_rejected)
  assert_eq(report.worker_parity_digest_1, report.worker_parity_digest_2)
  assert_eq(report.worker_parity_digest_1, report.worker_parity_digest_4)
  assert_eq(report.worker_parity_digest_1, report.worker_parity_digest_8)
}
