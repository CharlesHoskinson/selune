// Blackbox acceptance & adversarial negative-control tests exercising ONLY the
// public API surface of hoskinson/agentic_crypto_custody@0.3.0.
// Covers SCR-001, SCR-008, SCR-015, SCR-022, SCR-035, RB-17 (Probes B/C/D/CF/HMAC),
// RB-18, and restored StaleKeyHandle / ConfirmResolved negative tests.

///|
fn test_seed(tag : Byte) -> Bytes {
  let arr : FixedArray[Byte] = FixedArray::make(32, tag)
  arr[0] = (tag.to_int() ^ 0x3C).to_byte()
  arr[15] = (tag.to_int() ^ 0x7E).to_byte()
  arr[31] = (tag.to_int() ^ 0xC3).to_byte()
  Bytes::from_array(arr)
}

///|
fn make_policy(
  key_id : String,
  suite : @crypto_types.CryptoSuite,
  allowed_ops : Array[@crypto_types.KeyOperation],
  exportable~ : Bool = false,
  required_capability~ : @agentic_crypto_custody.RequiredCapabilityKind = AnyAuthorized,
  exclusive_share_epoch~ : Bool = false,
) -> @agentic_crypto_custody.KeyCustodyPolicy {
  {
    policy: {
      key_id,
      suite,
      key_epoch: 1L,
      exportable,
      revoked: false,
      allowed_ops,
    },
    purpose: NodeIdentitySign,
    key_version: 1,
    required_capability,
    recovery_policy: RefuseAutomaticRedispatch,
    exclusive_share_epoch,
  }
}

///|
fn bytes_to_hex_test(src : Bytes) -> String {
  let lut = "0123456789abcdef"
  let sb = StringBuilder(capacity=src.length() * 2)
  for i = 0; i < src.length(); i = i + 1 {
    let v = src[i].to_int()
    sb.write_char(lut.get_char((v >> 4) & 0xF).unwrap())
    sb.write_char(lut.get_char(v & 0xF).unwrap())
  }
  sb.to_string()
}

///|
fn contains_substring(haystack : String, needle : String) -> Bool {
  if needle.length() == 0 {
    return true
  }
  if needle.length() > haystack.length() {
    return false
  }
  haystack.contains(needle)
}

///|
test "RB-17 Round-2 & Round-3 Probes C & CF & sealed sink posture: rejects fork seq 8>=4, unseeded import, forged descendant at hw+1, hand-edited header, wrong auth_seed, and reports MemoryJournalSink non-persistent" {
  let auth_seed = test_seed(b'\xB1')
  let wrong_seed = test_seed(b'\xB2')

  // F-01: MemoryJournalSink MUST honestly report non-persistent storage both directly and via &DurableJournalSink.
  let sink1 = @agentic_crypto_custody.MemoryJournalSink::new()
  assert_false(sink1.is_persistent_storage())
  let sink1_trait : &@agentic_crypto_custody.DurableJournalSink = sink1
  assert_false(sink1_trait.is_persistent_storage())

  // PROBE C: fork from s0 advanced to seq 8 >= 4 MUST fail closed on anchor ancestor check
  let prov = @agentic_crypto_custody.KeyProvider::new_software(
    "prov-f",
    "s",
    sink1,
    auth_seed=Some(auth_seed),
  )
  let auth_f = @agentic_crypto_custody.ProviderImportAuthority::issue(
    "prov-f", "boot",
  )
  let raw_key = @utf8.encode("PROBE_C_FIXED_32BYTE_KEY_MAT_001")
  let pol_f = make_policy("k-f", @crypto_types.ChaCha20Poly1305, [
    @crypto_types.Seal,
  ])
  let h = prov.import_key_material(
    auth_f,
    @agentic_crypto_custody.KeyImportEnvelope::seal_for_import(pol_f, raw_key),
  )
  let s0 = prov.export_journal_snapshot()
  let n_shared : @crypto_types.NonceIdentity = {
    key_id: "k-f",
    key_epoch: 1L,
    nonce_hex: "aabbccdd0011223344556677",
  }
  let _ = prov.execute_operation(
    h,
    {
      request_id: "r1",
      intent_digest: @agentic_crypto_custody.compute_operation_intent_digest(
        @crypto_types.Seal,
        "k-f",
        1L,
        Some(n_shared),
        b"m1",
      ),
      key_id: "k-f",
      key_epoch: 1L,
    },
    @crypto_types.Seal,
    b"m1",
    SoftwareKeyUse,
    nonce=Some(n_shared),
  )
  let hw_sink1 = sink1.high_water_sequence()

  let fork_sink = @agentic_crypto_custody.MemoryJournalSink::new()
  let fork = @agentic_crypto_custody.KeyProvider::import_journal_snapshot(
    "prov-f",
    "s",
    SoftwareSimulated,
    s0,
    fork_sink,
    auth_seed=Some(auth_seed),
  )
  let hf = fork.import_key_material(
    auth_f,
    @agentic_crypto_custody.KeyImportEnvelope::seal_for_import(pol_f, raw_key),
  )
  let n_rf1 : @crypto_types.NonceIdentity = {
    key_id: "k-f",
    key_epoch: 1L,
    nonce_hex: "000000000000000000000001",
  }
  let n_rf2 : @crypto_types.NonceIdentity = {
    key_id: "k-f",
    key_epoch: 1L,
    nonce_hex: "000000000000000000000002",
  }
  let _ = fork.execute_operation(
    hf,
    {
      request_id: "rf1",
      intent_digest: @agentic_crypto_custody.compute_operation_intent_digest(
        @crypto_types.Seal,
        "k-f",
        1L,
        Some(n_rf1),
        b"x",
      ),
      key_id: "k-f",
      key_epoch: 1L,
    },
    @crypto_types.Seal,
    b"x",
    SoftwareKeyUse,
    nonce=Some(n_rf1),
  )
  let _ = fork.execute_operation(
    hf,
    {
      request_id: "rf2",
      intent_digest: @agentic_crypto_custody.compute_operation_intent_digest(
        @crypto_types.Seal,
        "k-f",
        1L,
        Some(n_rf2),
        b"x",
      ),
      key_id: "k-f",
      key_epoch: 1L,
    },
    @crypto_types.Seal,
    b"x",
    SoftwareKeyUse,
    nonce=Some(n_rf2),
  )
  assert_true(fork.journal_sequence_u64() > hw_sink1)
  let fork_snap = fork.export_journal_snapshot()

  let mut fork_rejected = false
  try {
    let _ = @agentic_crypto_custody.KeyProvider::import_journal_snapshot(
      "prov-f",
      "s",
      SoftwareSimulated,
      fork_snap,
      sink1,
      auth_seed=Some(auth_seed),
    )
  } catch {
    err => fork_rejected = err.error_code() == @crypto_types.ConflictDetected
  }
  assert_true(fork_rejected)

  // PROBE CF (Round-3 Blocker #3):
  // (1) import_journal_snapshot with auth_seed=None ALWAYS fails closed with missing_journal_auth_seed!
  let mut unseeded_import_rejected = false
  try {
    let _ = @agentic_crypto_custody.KeyProvider::import_journal_snapshot(
      "prov-f",
      "s",
      SoftwareSimulated,
      sink1.latest_snapshot().unwrap(),
      sink1,
    )
  } catch {
    @agentic_crypto_custody.CustodyRejected(code~, reason~, ..) =>
      unseeded_import_rejected = code == @crypto_types.ForbiddenCapability &&
        reason == "missing_journal_auth_seed"
    _ => ()
  }
  assert_true(unseeded_import_rejected)

  // (2) Hand-editing s0 into a forged descendant at hw+1 chaining sink1's anchor digest MUST fail HMAC!
  let anchor1 = match sink1.read_anchor() {
    Ok(Some(a)) => a
    _ => abort("expected sink1 anchor")
  }
  let s0_text = @utf8.decode(s0)
  let lineage = prov.journal_lineage_id()
  let next_seq = (anchor1.high_water_seq + 1UL).to_string()
  let forged_desc_body = "SELUNE_CUSTODY_JOURNAL_V3|3|" +
    lineage +
    "|" +
    next_seq +
    "|" +
    anchor1.last_snapshot_digest.to_hex() +
    "|0|0|0|1|1\nCHAIN|" +
    anchor1.high_water_seq.to_string() +
    "|" +
    anchor1.last_snapshot_digest.to_hex() +
    "\nHMAC|0000000000000000000000000000000000000000000000000000000000000000\nEND_SELUNE_CUSTODY_JOURNAL_V3|1|" +
    next_seq +
    "\n"
  let mut forged_desc_rejected = false
  try {
    let _ = @agentic_crypto_custody.KeyProvider::import_journal_snapshot(
      "prov-f",
      "s",
      SoftwareSimulated,
      @utf8.encode(forged_desc_body),
      sink1,
      auth_seed=Some(auth_seed),
    )
  } catch {
    err => forged_desc_rejected = err.error_code() == @crypto_types.InvalidProof
  }
  assert_true(forged_desc_rejected)

  // (3) Hand-editing header sequence number (|1| -> |99|) MUST fail HMAC verification!
  let edited_s0 = s0_text
    .replace(old=lineage + "|1|", new=lineage + "|99|")
    .replace(
      old="END_SELUNE_CUSTODY_JOURNAL_V3|1|1",
      new="END_SELUNE_CUSTODY_JOURNAL_V3|1|99",
    )
  let mut hand_edit_rejected = false
  try {
    let _ = @agentic_crypto_custody.KeyProvider::import_journal_snapshot(
      "prov-f",
      "s",
      SoftwareSimulated,
      @utf8.encode(edited_s0),
      @agentic_crypto_custody.MemoryJournalSink::new(),
      auth_seed=Some(auth_seed),
    )
  } catch {
    err => hand_edit_rejected = err.error_code() == @crypto_types.InvalidProof
  }
  assert_true(hand_edit_rejected)

  // (4) Importing legitimate snapshot with wrong auth_seed MUST fail HMAC verification!
  let mut wrong_key_rejected = false
  try {
    let _ = @agentic_crypto_custody.KeyProvider::import_journal_snapshot(
      "prov-f",
      "s",
      SoftwareSimulated,
      s0,
      @agentic_crypto_custody.MemoryJournalSink::new(),
      auth_seed=Some(wrong_seed),
    )
  } catch {
    err => wrong_key_rejected = err.error_code() == @crypto_types.InvalidProof
  }
  assert_true(wrong_key_rejected)
}

///|
test "RB-17: truncated/corrupted snapshots rejected, rollback blocked by high-water mark, and mixed-case nonces collide" {
  let j_seed = test_seed(b'\xE2')
  let sink = @agentic_crypto_custody.MemoryJournalSink::new()
  let prov = @agentic_crypto_custody.KeyProvider::new_software(
    "prov-rb17",
    "signer-rb17",
    sink,
    auth_seed=Some(j_seed),
  )
  let auth = @agentic_crypto_custody.ProviderImportAuthority::issue(
    "prov-rb17", "vault-rb17",
  )
  let raw_key = @utf8.encode("RB17_PHYSICAL_AEAD_KEY_MATERIAL_")
  let pol = make_policy("aead-key", @crypto_types.ChaCha20Poly1305, [
    @crypto_types.Seal,
    @crypto_types.Open,
  ])
  let h = prov.import_key_material(
    auth,
    @agentic_crypto_custody.KeyImportEnvelope::seal_for_import(pol, raw_key),
  )

  let old_snap_bytes = prov.export_journal_snapshot()
  let old_seq = prov.journal_sequence_u64()
  assert_eq(sink.high_water_sequence(), old_seq)

  let count_before_seal = sink.persist_count()
  let m1 = @utf8.encode("message-one-under-nonce-N")
  let nonce_lower : @crypto_types.NonceIdentity = {
    key_id: "aead-key",
    key_epoch: 1L,
    nonce_hex: "aabbccdd0011223344556677",
  }
  let intent_m1 = @agentic_crypto_custody.compute_operation_intent_digest(
    @crypto_types.Seal,
    "aead-key",
    1L,
    Some(nonce_lower),
    m1,
  )
  let _ = prov.execute_operation(
    h,
    {
      request_id: "req-seal-m1",
      intent_digest: intent_m1,
      key_id: "aead-key",
      key_epoch: 1L,
    },
    @crypto_types.Seal,
    m1,
    SoftwareKeyUse,
    nonce=Some(nonce_lower),
  )
  assert_eq(sink.persist_count(), count_before_seal + 2)
  assert_true(sink.high_water_sequence() > old_seq)

  let mut rollback_rejected = false
  try {
    let _ = @agentic_crypto_custody.KeyProvider::import_journal_snapshot(
      "prov-rb17",
      "signer-rb17",
      SoftwareSimulated,
      old_snap_bytes,
      sink,
      auth_seed=Some(j_seed),
    )
  } catch {
    err => rollback_rejected = err.error_code() == @crypto_types.StaleTicket
  }
  assert_true(rollback_rejected)

  let m2 = @utf8.encode("message-two-same-nonce-uppercase")
  for variant in ["AABBCCDD0011223344556677", "AaBbCcDd0011223344556677"] {
    let n_var : @crypto_types.NonceIdentity = {
      key_id: "aead-key",
      key_epoch: 1L,
      nonce_hex: variant,
    }
    let intent_m2 = @agentic_crypto_custody.compute_operation_intent_digest(
      @crypto_types.Seal,
      "aead-key",
      1L,
      Some(n_var),
      m2,
    )
    let mut dup_nonce_rejected = false
    try {
      let _ = prov.execute_operation(
        h,
        {
          request_id: "req-dup-" + variant,
          intent_digest: intent_m2,
          key_id: "aead-key",
          key_epoch: 1L,
        },
        @crypto_types.Seal,
        m2,
        SoftwareKeyUse,
        nonce=Some(n_var),
      )
    } catch {
      err =>
        dup_nonce_rejected = err.error_code() ==
          @crypto_types.NonceAlreadyReserved
    }
    assert_true(dup_nonce_rejected)
  }

  for
    bad_nonce in [
      "", "0102", "aabbccdd001122334455667", "zzbbccdd0011223344556677", "0xaabbccdd0011223344556677",
    ] {
    let mut bad_rejected = false
    try {
      let _ = @agentic_crypto_custody.canonicalize_nonce_hex(bad_nonce)
    } catch {
      err => bad_rejected = err.error_code() == @crypto_types.InvalidEncoding
    }
    assert_true(bad_rejected)
  }

  let fresh_sink = @agentic_crypto_custody.MemoryJournalSink::new()
  let full_text = prov.export_journal_snapshot_text()
  let lines : Array[String] = []
  let sb_line = StringBuilder(capacity=64)
  for ch in full_text {
    if ch == '\n' {
      lines.push(sb_line.to_string())
      sb_line.reset()
    } else {
      sb_line.write_char(ch)
    }
  }
  assert_true(lines.length() >= 6)
  let truncated_header_key = lines[0] + "\n" + lines[1] + "\n"
  let mut truncated_rejected = false
  try {
    let _ = @agentic_crypto_custody.KeyProvider::import_journal_snapshot(
      "prov-rb17",
      "signer-rb17",
      SoftwareSimulated,
      @utf8.encode(truncated_header_key),
      fresh_sink,
      auth_seed=Some(j_seed),
    )
  } catch {
    err =>
      truncated_rejected = err.error_code() == @crypto_types.InvalidEncoding
  }
  assert_true(truncated_rejected)

  let without_end = StringBuilder(capacity=full_text.length())
  for i = 0; i < lines.length() - 1; i = i + 1 {
    without_end.write_string(lines[i])
    without_end.write_char('\n')
  }
  let mut no_end_rejected = false
  try {
    let _ = @agentic_crypto_custody.KeyProvider::import_journal_snapshot(
      "prov-rb17",
      "signer-rb17",
      SoftwareSimulated,
      @utf8.encode(without_end.to_string()),
      fresh_sink,
      auth_seed=Some(j_seed),
    )
  } catch {
    err => no_end_rejected = err.error_code() == @crypto_types.InvalidEncoding
  }
  assert_true(no_end_rejected)

  let corrupted_text = full_text.replace(old="req-seal-m1", new="req-seal-X1")
  let mut checksum_rejected = false
  try {
    let _ = @agentic_crypto_custody.KeyProvider::import_journal_snapshot(
      "prov-rb17",
      "signer-rb17",
      SoftwareSimulated,
      @utf8.encode(corrupted_text),
      fresh_sink,
      auth_seed=Some(j_seed),
    )
  } catch {
    err => checksum_rejected = err.error_code() == @crypto_types.InvalidProof
  }
  assert_true(checksum_rejected)

  let latest_bytes = sink.latest_snapshot().unwrap()
  let restored = @agentic_crypto_custody.KeyProvider::import_journal_snapshot(
    "prov-rb17",
    "signer-rb17",
    SoftwareSimulated,
    latest_bytes,
    sink,
    auth_seed=Some(j_seed),
  )
  let h_restored = restored.import_key_material(
    auth,
    @agentic_crypto_custody.KeyImportEnvelope::seal_for_import(pol, raw_key),
  )
  let mut post_restore_dup_denied = false
  try {
    let _ = restored.execute_operation(
      h_restored,
      {
        request_id: "req-seal-m2-after-restore",
        intent_digest: @agentic_crypto_custody.compute_operation_intent_digest(
          @crypto_types.Seal,
          "aead-key",
          1L,
          Some(nonce_lower),
          m2,
        ),
        key_id: "aead-key",
        key_epoch: 1L,
      },
      @crypto_types.Seal,
      m2,
      SoftwareKeyUse,
      nonce=Some(nonce_lower),
    )
  } catch {
    err =>
      post_restore_dup_denied = err.error_code() ==
        @crypto_types.NonceAlreadyReserved
  }
  assert_true(post_restore_dup_denied)
}

///|
test "RB-18: canonical intent_digest binding rejects payload swap, weak seeds rejected, and simulated token backend is honest" {
  let j_seed = test_seed(b'\xE3')
  let sink = @agentic_crypto_custody.MemoryJournalSink::new()
  let prov = @agentic_crypto_custody.KeyProvider::new_software(
    "prov-rb18",
    "signer-rb18",
    sink,
    auth_seed=Some(j_seed),
  )

  let pol = make_policy("pay-key", @crypto_types.Ed25519Pure, [
    @crypto_types.Sign,
    @crypto_types.Verify,
  ])
  for
    bad_seed in [
      b"",
      b"short-seed",
      Bytes::make(31, b'\x01'),
      Bytes::make(33, b'\x01'),
      Bytes::make(32, b'\x00'),
    ] {
    let mut seed_rejected = false
    try {
      let _ = prov.create_key(pol, bad_seed)
    } catch {
      err => seed_rejected = err.error_code() == @crypto_types.InvalidEncoding
    }
    assert_true(seed_rejected)
  }

  let h = prov.create_key(pol, test_seed(b'\x77'))

  let mut weak_rot_rejected = false
  try {
    let _ = prov.rotate_key(h, b"")
  } catch {
    err => weak_rot_rejected = err.error_code() == @crypto_types.InvalidEncoding
  }
  assert_true(weak_rot_rejected)

  let authorized_payload = @utf8.encode("pay 1 coin to alice")
  let malicious_payload = @utf8.encode("pay 1000000 coins to mallory")
  let alice_intent = @agentic_crypto_custody.compute_operation_intent_digest(
    @crypto_types.Sign,
    "pay-key",
    1L,
    None,
    authorized_payload,
  )
  let mut mismatch_variant_caught = false
  let mut malicious_signed = false
  try {
    let _ = prov.execute_operation(
      h,
      {
        request_id: "req-pay-swap",
        intent_digest: alice_intent,
        key_id: "pay-key",
        key_epoch: 1L,
      },
      @crypto_types.Sign,
      malicious_payload,
      SoftwareKeyUse,
    )
    malicious_signed = true
  } catch {
    @agentic_crypto_custody.IntentDigestMismatch(
      key_id~,
      request_id~,
      expected~,
      provided~,
    ) =>
      mismatch_variant_caught = key_id == "pay-key" &&
        request_id == "req-pay-swap" &&
        provided == alice_intent &&
        expected != alice_intent
    _ => ()
  }
  assert_false(malicious_signed)
  assert_true(mismatch_variant_caught)
  assert_true(prov.lookup_journal_request("req-pay-swap") is None)

  let n_a : @crypto_types.NonceIdentity = {
    key_id: "pay-key",
    key_epoch: 1L,
    nonce_hex: "111111111111111111111111",
  }
  let n_b : @crypto_types.NonceIdentity = {
    key_id: "pay-key",
    key_epoch: 1L,
    nonce_hex: "222222222222222222222222",
  }
  let intent_n_a = @agentic_crypto_custody.compute_operation_intent_digest(
    @crypto_types.Sign,
    "pay-key",
    1L,
    Some(n_a),
    authorized_payload,
  )
  let mut nonce_swap_mismatch = false
  try {
    let _ = prov.execute_operation(
      h,
      {
        request_id: "req-nonce-swap",
        intent_digest: intent_n_a,
        key_id: "pay-key",
        key_epoch: 1L,
      },
      @crypto_types.Sign,
      authorized_payload,
      SoftwareKeyUse,
      nonce=Some(n_b),
    )
  } catch {
    @agentic_crypto_custody.IntentDigestMismatch(..) =>
      nonce_swap_mismatch = true
    _ => ()
  }
  assert_true(nonce_swap_mismatch)

  let ok_res = prov.execute_operation(
    h,
    {
      request_id: "req-pay-alice-ok",
      intent_digest: alice_intent,
      key_id: "pay-key",
      key_epoch: 1L,
    },
    @crypto_types.Sign,
    authorized_payload,
    SoftwareKeyUse,
  )
  assert_eq(ok_res.mechanism_tag, "SOFTWARE_SIMULATED_HMAC_PRF_V1")
  assert_false(prov.trust_profile().is_hardware_backed)

  let tok_profile = @agentic_crypto_custody.SimulatedTokenProfile::default_eddsa_sim(
    1, "selune-sim-tok-0",
  )
  let tok_sink = @agentic_crypto_custody.MemoryJournalSink::new()
  let sim_tok = @agentic_crypto_custody.KeyProvider::new_simulated_token(
    "sim-tok-1",
    "signer-sim-1",
    tok_profile,
    tok_sink,
    auth_seed=Some(j_seed),
  )
  let trust = sim_tok.trust_profile()
  assert_false(trust.is_hardware_backed)
  assert_true(
    contains_substring(trust.attestation_trust_root, "no_hardware_hsm"),
  )
  assert_true(sim_tok.session_state() == LoggedOut)
  sim_tok.token_login(true)
  let th = sim_tok.create_key(
    make_policy("tok-k1", @crypto_types.Ed25519Pure, [@crypto_types.Sign]),
    test_seed(b'\x88'),
  )
  let tok_intent = @agentic_crypto_custody.compute_operation_intent_digest(
    @crypto_types.Sign,
    "tok-k1",
    1L,
    None,
    authorized_payload,
  )
  let tok_res = sim_tok.execute_operation(
    th,
    {
      request_id: "req-sim-tok-1",
      intent_digest: tok_intent,
      key_id: "tok-k1",
      key_epoch: 1L,
    },
    @crypto_types.Sign,
    authorized_payload,
    SoftwareKeyUse,
  )
  assert_eq(tok_res.mechanism_tag, "SIMULATED_TOKEN_SIM_CKM_EDDSA")
}

///|
test "SCR-001: opaque KeyHandle isolation, distinct provider import path, and zero secret leakage" {
  let j_seed = test_seed(b'\xE4')
  let sink_a = @agentic_crypto_custody.MemoryJournalSink::new()
  let sink_b = @agentic_crypto_custody.MemoryJournalSink::new()
  let prov_a = @agentic_crypto_custody.KeyProvider::new_software(
    "prov-alpha",
    "signer-a",
    sink_a,
    auth_seed=Some(j_seed),
  )
  let prov_b = @agentic_crypto_custody.KeyProvider::new_software(
    "prov-beta",
    "signer-b",
    sink_b,
    auth_seed=Some(j_seed),
  )

  let secret_sentinel = "SECRET_CANARY_9f4b2c8e_NEVER_LEAK"
  let secret_bytes = @utf8.encode(secret_sentinel)
  let secret_hex = bytes_to_hex_test(secret_bytes)
  let pol = make_policy("node-sign-key", @crypto_types.Ed25519Pure, [
    @crypto_types.Sign,
    @crypto_types.Verify,
  ])

  let wrong_auth = @agentic_crypto_custody.ProviderImportAuthority::issue(
    "prov-beta", "wrong-vault",
  )
  let env_wrong = @agentic_crypto_custody.KeyImportEnvelope::seal_for_import(
    pol, secret_bytes,
  )
  let mut wrong_auth_rejected = false
  try {
    let _ = prov_a.import_key_material(wrong_auth, env_wrong)
  } catch {
    err =>
      wrong_auth_rejected = err.error_code() ==
        @crypto_types.ForbiddenCapability
  }
  assert_true(wrong_auth_rejected)

  let auth_a = @agentic_crypto_custody.ProviderImportAuthority::issue(
    "prov-alpha", "vault-importer",
  )
  let env_a = @agentic_crypto_custody.KeyImportEnvelope::seal_for_import(
    pol, secret_bytes,
  )
  let handle = prov_a.import_key_material(auth_a, env_a)
  assert_eq(handle.key_id(), "node-sign-key")
  assert_eq(handle.key_epoch(), 1L)
  assert_eq(handle.provider_id(), "prov-alpha")
  assert_eq(handle.redacted_label(), "[opaque-key-handle]")

  let msg = @utf8.encode("block-header-epoch-42")
  let intent = @agentic_crypto_custody.compute_operation_intent_digest(
    @crypto_types.Sign,
    handle.key_id(),
    handle.key_epoch(),
    None,
    msg,
  )
  let req : @crypto_types.RequestIdentity = {
    request_id: "req-scr001-1",
    intent_digest: intent,
    key_id: handle.key_id(),
    key_epoch: handle.key_epoch(),
  }
  let res = prov_a.execute_operation(
    handle,
    req,
    @crypto_types.Sign,
    msg,
    SoftwareKeyUse,
  )
  assert_true(
    prov_a.verify_operation_output(
      handle,
      @crypto_types.Verify,
      @crypto_types.Sign,
      msg,
      None,
      res,
    ),
  )

  let mut cross_prov_rejected = false
  let mut cross_prov_summary = ""
  try {
    let _ = prov_b.execute_operation(
      handle,
      { ..req, request_id: "req-cross-prov", },
      @crypto_types.Sign,
      msg,
      SoftwareKeyUse,
    )
  } catch {
    err => {
      cross_prov_rejected = err.error_code() ==
        @crypto_types.ForbiddenCapability
      cross_prov_summary = err.safe_summary()
    }
  }
  assert_true(cross_prov_rejected)

  let journal_dump = prov_a.export_journal_snapshot_text()
  let res_hex = bytes_to_hex_test(res.payload)
  assert_false(contains_substring(handle.redacted_label(), secret_sentinel))
  assert_false(contains_substring(cross_prov_summary, secret_sentinel))
  assert_false(contains_substring(cross_prov_summary, secret_hex))
  assert_false(contains_substring(journal_dump, secret_sentinel))
  assert_false(contains_substring(journal_dump, secret_hex))
  assert_false(contains_substring(res_hex, secret_hex))
  assert_false(contains_substring(res.output_digest.to_hex(), secret_hex))
  for ev in prov_a.audit_log() {
    assert_false(contains_substring(ev.detail, secret_sentinel))
    assert_false(contains_substring(ev.detail, secret_hex))
    assert_false(contains_substring(ev.action, secret_sentinel))
  }
}

///|
test "SCR-022: export denial, allowed_ops enforcement, distinct capabilities, rotation, stale epoch request check, revocation, and duplicate provider conflict" {
  let j_seed = test_seed(b'\xE5')
  let mut bad_tok_rejected = false
  try {
    let _ = @agentic_crypto_custody.KeyProvider::new_simulated_token(
      "sim-bad",
      "s-0",
      {
        slot_id: 0,
        token_label: "bad-token",
        mechanism: SimCkmEddsa,
        cka_sensitive: true,
        cka_extractable: true,
        cka_token: true,
      },
      @agentic_crypto_custody.MemoryJournalSink::new(),
      auth_seed=Some(j_seed),
    )
  } catch {
    err => bad_tok_rejected = err.error_code() == @crypto_types.ExportForbidden
  }
  assert_true(bad_tok_rejected)

  let reg = @agentic_crypto_custody.ProviderRegistry::new()
  let tok_prof = @agentic_crypto_custody.SimulatedTokenProfile::default_eddsa_sim(
    1, "selune-sim-0",
  )
  assert_eq(tok_prof.mechanism.mechanism_id(), 0x00001057U)
  reg.register("prov-1", SoftwareSimulated)
  reg.register("sim-slot-1", SimulatedTokenBackend(tok_prof))
  assert_eq(reg.count(), 2)
  let mut dup_id_denied = false
  reg.register("prov-1", SoftwareSimulated) catch {
    err => dup_id_denied = err.error_code() == @crypto_types.ConflictDetected
  }
  assert_true(dup_id_denied)
  let mut dup_slot_denied = false
  reg.register("sim-slot-1-clone", SimulatedTokenBackend(tok_prof)) catch {
    err => dup_slot_denied = err.error_code() == @crypto_types.ConflictDetected
  }
  assert_true(dup_slot_denied)

  let tok_sink = @agentic_crypto_custody.MemoryJournalSink::new()
  let tok = @agentic_crypto_custody.KeyProvider::new_simulated_token(
    "sim-primary",
    "signer-sim",
    tok_prof,
    tok_sink,
    auth_seed=Some(j_seed),
  )
  let tok_pol = make_policy(
    "sim-eddsa-1",
    @crypto_types.Ed25519Pure,
    [@crypto_types.Sign, @crypto_types.Verify],
    required_capability=RequireHsmSigning,
  )
  let mut logged_out_denied = false
  try {
    let _ = tok.create_key(tok_pol, test_seed(b'\x21'))
  } catch {
    err =>
      logged_out_denied = err.error_code() == @crypto_types.ForbiddenCapability
  }
  assert_true(logged_out_denied)

  let mut bad_pin_denied = false
  tok.token_login(false) catch {
    err =>
      bad_pin_denied = err.error_code() == @crypto_types.ForbiddenCapability
  }
  assert_true(bad_pin_denied)
  tok.token_login(true)

  let exportable_pol = make_policy(
    "bad-export-key",
    @crypto_types.Ed25519Pure,
    [@crypto_types.Sign],
    exportable=true,
  )
  let mut create_exportable_denied = false
  try {
    let _ = tok.create_key(exportable_pol, test_seed(b'\x22'))
  } catch {
    err =>
      create_exportable_denied = err.error_code() ==
        @crypto_types.ExportForbidden
  }
  assert_true(create_exportable_denied)

  let k1 = tok.create_key(tok_pol, test_seed(b'\x23'))
  let mut export_denied = false
  try {
    let _ = tok.request_export(k1)
  } catch {
    err => export_denied = err.error_code() == @crypto_types.ExportForbidden
  }
  assert_true(export_denied)

  let msg = @utf8.encode("cap-payload")
  let hsm_cap : @agentic_crypto_custody.CustodyCapability = HsmSigning({
    token_label: "selune-sim-0",
    slot_id: 1,
    mechanism: SimCkmEddsa,
    session_epoch: 1L,
    authenticated: true,
  })
  let fido2_cap : @agentic_crypto_custody.CustodyCapability = Fido2Authorization({
      rp_id: "selune.local",
      credential_id: "cred-1",
      user_presence: true,
      user_verification: true,
      auth_counter: 1L,
      challenge_digest: @crypto_types.Digest32::zero(),
    },
  )
  let enclave_cap : @agentic_crypto_custody.CustodyCapability = EnclaveAttested({
      enclave_measurement: @crypto_types.Digest32::zero(),
      signer_measurement: @crypto_types.Digest32::zero(),
      nonce_digest: @crypto_types.Digest32::zero(),
      quote_version: 3,
      verified: true,
    },
  )

  let mut unauth_op_denied = false
  try {
    let _ = tok.execute_operation(
      k1,
      {
        request_id: "req-unauth-seal",
        intent_digest: @agentic_crypto_custody.compute_operation_intent_digest(
          @crypto_types.Seal,
          "sim-eddsa-1",
          1L,
          None,
          msg,
        ),
        key_id: "sim-eddsa-1",
        key_epoch: 1L,
      },
      @crypto_types.Seal,
      msg,
      hsm_cap,
    )
  } catch {
    err =>
      unauth_op_denied = err.error_code() == @crypto_types.UnauthorizedOperation
  }
  assert_true(unauth_op_denied)

  let sign_intent_ep1 = @agentic_crypto_custody.compute_operation_intent_digest(
    @crypto_types.Sign,
    "sim-eddsa-1",
    1L,
    None,
    msg,
  )
  for
    wrong_cap in [
      @agentic_crypto_custody.CustodyCapability::SoftwareKeyUse,
      fido2_cap,
      enclave_cap,
    ] {
    let mut cap_denied = false
    try {
      let _ = tok.execute_operation(
        k1,
        {
          request_id: "req-wrong-cap",
          intent_digest: sign_intent_ep1,
          key_id: "sim-eddsa-1",
          key_epoch: 1L,
        },
        @crypto_types.Sign,
        msg,
        wrong_cap,
      )
    } catch {
      err => cap_denied = err.error_code() == @crypto_types.ForbiddenCapability
    }
    assert_true(cap_denied)
  }

  let k2 = tok.rotate_key(k1, test_seed(b'\x24'))
  assert_eq(k2.key_epoch(), 2L)
  let mut stale_h1_denied = false
  try {
    let _ = tok.execute_operation(
      k1,
      {
        request_id: "req-stale-h1",
        intent_digest: sign_intent_ep1,
        key_id: "sim-eddsa-1",
        key_epoch: 1L,
      },
      @crypto_types.Sign,
      msg,
      hsm_cap,
    )
  } catch {
    err => stale_h1_denied = err.error_code() == @crypto_types.StaleKeyHandle
  }
  assert_true(stale_h1_denied)

  let mut stale_req_epoch_denied = false
  try {
    let _ = tok.execute_operation(
      k2,
      {
        request_id: "req-stale-epoch-on-k2",
        intent_digest: sign_intent_ep1,
        key_id: "sim-eddsa-1",
        key_epoch: 1L,
      },
      @crypto_types.Sign,
      msg,
      hsm_cap,
    )
  } catch {
    err =>
      stale_req_epoch_denied = err.error_code() == @crypto_types.StaleKeyHandle
  }
  assert_true(stale_req_epoch_denied)

  let sign_intent_ep2 = @agentic_crypto_custody.compute_operation_intent_digest(
    @crypto_types.Sign,
    "sim-eddsa-1",
    2L,
    None,
    msg,
  )
  let res2 = tok.execute_operation(
    k2,
    {
      request_id: "req-ep2-ok",
      intent_digest: sign_intent_ep2,
      key_id: "sim-eddsa-1",
      key_epoch: 2L,
    },
    @crypto_types.Sign,
    msg,
    hsm_cap,
  )
  assert_eq(res2.key_epoch, 2L)

  tok.revoke_key(k2)
  let mut revoked_denied = false
  try {
    let _ = tok.execute_operation(
      k2,
      {
        request_id: "req-after-revoke",
        intent_digest: sign_intent_ep2,
        key_id: "sim-eddsa-1",
        key_epoch: 2L,
      },
      @crypto_types.Sign,
      msg,
      hsm_cap,
    )
  } catch {
    err => revoked_denied = err.error_code() == @crypto_types.RevokedKey
  }
  assert_true(revoked_denied)

  let restarted = @agentic_crypto_custody.KeyProvider::import_journal_snapshot(
    "sim-primary",
    "signer-sim",
    SimulatedTokenBackend(tok_prof),
    tok_sink.latest_snapshot().unwrap(),
    tok_sink,
    auth_seed=Some(j_seed),
  )
  restarted.token_login(true)
  let mut recreate_revoked_denied = false
  try {
    let _ = restarted.create_key(tok_pol, test_seed(b'\x25'))
  } catch {
    err =>
      recreate_revoked_denied = err.error_code() == @crypto_types.RevokedKey
  }
  assert_true(recreate_revoked_denied)

  let sw = @agentic_crypto_custody.KeyProvider::new_software(
    "sw-cap",
    "s-cap",
    @agentic_crypto_custody.MemoryJournalSink::new(),
    auth_seed=Some(j_seed),
  )
  let fido_key = sw.create_key(
    make_policy(
      "fido-key",
      @crypto_types.Ed25519Pure,
      [@crypto_types.Sign],
      required_capability=RequireFido2UserAuth,
    ),
    test_seed(b'\x26'),
  )
  let fido_intent = @agentic_crypto_custody.compute_operation_intent_digest(
    @crypto_types.Sign,
    "fido-key",
    1L,
    None,
    msg,
  )
  let _ = sw.execute_operation(
    fido_key,
    {
      request_id: "req-fido-ok",
      intent_digest: fido_intent,
      key_id: "fido-key",
      key_epoch: 1L,
    },
    @crypto_types.Sign,
    msg,
    fido2_cap,
  )
  let enc_key = sw.create_key(
    make_policy(
      "enc-key",
      @crypto_types.ChaCha20Poly1305,
      [@crypto_types.Seal],
      required_capability=RequireEnclaveAttestation,
    ),
    test_seed(b'\x27'),
  )
  let enc_intent = @agentic_crypto_custody.compute_operation_intent_digest(
    @crypto_types.Seal,
    "enc-key",
    1L,
    None,
    msg,
  )
  let _ = sw.execute_operation(
    enc_key,
    {
      request_id: "req-enc-ok",
      intent_digest: enc_intent,
      key_id: "enc-key",
      key_epoch: 1L,
    },
    @crypto_types.Seal,
    msg,
    enclave_cap,
  )
}

///|
test "SCR-035: public-queue saturation isolation, co-location gate, and restored signer clone rejection" {
  let j_seed = test_seed(b'\xE6')
  let mut no_leak_denied = false
  @agentic_crypto_custody.admit_colocation({
    hardware_id: "muninn-n1x",
    provider_id: "tok-0",
    concurrent_leakage_checked: false,
    availability_checked: true,
    evidence_digest: "sha256:abc",
  }) catch {
    err =>
      no_leak_denied = err.error_code() == @crypto_types.ForbiddenCapability
  }
  assert_true(no_leak_denied)
  @agentic_crypto_custody.admit_colocation({
    hardware_id: "muninn-n1x",
    provider_id: "tok-0",
    concurrent_leakage_checked: true,
    availability_checked: true,
    evidence_digest: "sha256:verified-colocation-receipt",
  })

  let sched = @agentic_crypto_custody.IsolatedCapacityScheduler::new(2, 4, 2, 2)
  sched.submit_public_work("pub-1")
  sched.submit_public_work("pub-2")
  sched.submit_public_work("pub-3")
  sched.submit_public_work("pub-4")
  let mut pub_sat = false
  sched.submit_public_work("pub-5") catch {
    err => pub_sat = err.error_code() == @crypto_types.SizeLimitExceeded
  }
  assert_true(pub_sat)
  sched.retry_public_work("pub-1")
  sched.retry_public_work("pub-1")
  let mut retry_sat = false
  sched.retry_public_work("pub-1") catch {
    err => retry_sat = err.error_code() == @crypto_types.SizeLimitExceeded
  }
  assert_true(retry_sat)
  assert_true(sched.metrics().public_saturated)
  assert_eq(sched.metrics().secret_available, 2)

  let share_reg = @agentic_crypto_custody.ExclusiveShareRegistry::new()
  let raw_share = @utf8.encode("FROST_THRESHOLD_SHARE_SECRET_32B")
  let share_pol = make_policy(
    "frost-share-1",
    @crypto_types.FrostEd25519,
    [@crypto_types.ThresholdCommit, @crypto_types.ThresholdSign],
    exclusive_share_epoch=true,
  )
  let primary_sink = @agentic_crypto_custody.MemoryJournalSink::new()
  let primary = @agentic_crypto_custody.KeyProvider::new_software(
    "frost-prov",
    "signer-instance-primary",
    primary_sink,
    auth_seed=Some(j_seed),
  )
  let auth = @agentic_crypto_custody.ProviderImportAuthority::issue(
    "frost-prov", "dkg-ceremony",
  )
  let primary_h = primary.import_key_material(
    auth,
    @agentic_crypto_custody.KeyImportEnvelope::seal_for_import(
      share_pol, raw_share,
    ),
  )
  let share_phys = primary.physical_key_id(primary_h)
  share_reg.claim_exclusive_share(
    share_phys,
    1L,
    primary.signer_instance_id(),
    1L,
    primary.journal_seq(),
  )
  let pre_op_snapshot = primary.export_journal_snapshot()

  let _ = primary.execute_operation(
    primary_h,
    {
      request_id: "req-frost-primary-1",
      intent_digest: @agentic_crypto_custody.compute_operation_intent_digest(
        @crypto_types.ThresholdCommit,
        "frost-share-1",
        1L,
        None,
        b"round-1",
      ),
      key_id: "frost-share-1",
      key_epoch: 1L,
    },
    @crypto_types.ThresholdCommit,
    b"round-1",
    SoftwareKeyUse,
    share_registry=Some(share_reg),
    scheduler=Some(sched),
  )
  let _ = primary.execute_operation(
    primary_h,
    {
      request_id: "req-frost-primary-2",
      intent_digest: @agentic_crypto_custody.compute_operation_intent_digest(
        @crypto_types.ThresholdSign,
        "frost-share-1",
        1L,
        None,
        b"round-2",
      ),
      key_id: "frost-share-1",
      key_epoch: 1L,
    },
    @crypto_types.ThresholdSign,
    b"round-2",
    SoftwareKeyUse,
    share_registry=Some(share_reg),
    scheduler=Some(sched),
  )

  let clone_a = @agentic_crypto_custody.KeyProvider::new_software(
    "frost-prov",
    "signer-instance-clone-a",
    @agentic_crypto_custody.MemoryJournalSink::new(),
    auth_seed=Some(j_seed),
  )
  let clone_a_h = clone_a.import_key_material(
    auth,
    @agentic_crypto_custody.KeyImportEnvelope::seal_for_import(
      share_pol, raw_share,
    ),
  )
  let mut clone_a_rejected = false
  try {
    let _ = clone_a.execute_operation(
      clone_a_h,
      {
        request_id: "req-frost-clone-a-distinct",
        intent_digest: @agentic_crypto_custody.compute_operation_intent_digest(
          @crypto_types.ThresholdSign,
          "frost-share-1",
          1L,
          None,
          b"equivocation",
        ),
        key_id: "frost-share-1",
        key_epoch: 1L,
      },
      @crypto_types.ThresholdSign,
      b"equivocation",
      SoftwareKeyUse,
      share_registry=Some(share_reg),
    )
  } catch {
    err => clone_a_rejected = err.error_code() == @crypto_types.ConflictDetected
  }
  assert_true(clone_a_rejected)

  let clone_b = @agentic_crypto_custody.KeyProvider::import_journal_snapshot(
    "frost-prov",
    "signer-instance-primary",
    SoftwareSimulated,
    pre_op_snapshot,
    @agentic_crypto_custody.MemoryJournalSink::new(),
    auth_seed=Some(j_seed),
  )
  let clone_b_h = clone_b.import_key_material(
    auth,
    @agentic_crypto_custody.KeyImportEnvelope::seal_for_import(
      share_pol, raw_share,
    ),
  )
  let mut clone_b_rejected = false
  try {
    let _ = clone_b.execute_operation(
      clone_b_h,
      {
        request_id: "req-frost-stale-restore-distinct",
        intent_digest: @agentic_crypto_custody.compute_operation_intent_digest(
          @crypto_types.ThresholdSign,
          "frost-share-1",
          1L,
          None,
          b"stale-equivocation",
        ),
        key_id: "frost-share-1",
        key_epoch: 1L,
      },
      @crypto_types.ThresholdSign,
      b"stale-equivocation",
      SoftwareKeyUse,
      share_registry=Some(share_reg),
    )
  } catch {
    err => clone_b_rejected = err.error_code() == @crypto_types.ConflictDetected
  }
  assert_true(clone_b_rejected)
}

///|
test "SCR-008: cross-target deterministic custody digest and keyed V3 journal round-trip parity" {
  let j_seed = test_seed(b'\xE7')
  let sink = @agentic_crypto_custody.MemoryJournalSink::new()
  let prov = @agentic_crypto_custody.KeyProvider::new_software(
    "parity-prov",
    "parity-signer",
    sink,
    auth_seed=Some(j_seed),
  )
  let h = prov.create_key(
    make_policy("parity-key", @crypto_types.Ed25519Pure, [
      @crypto_types.Sign,
      @crypto_types.Verify,
    ]),
    test_seed(b'\x99'),
  )
  let msg = @utf8.encode("selune-v030-cross-target-vector")
  let nonce : @crypto_types.NonceIdentity = {
    key_id: "parity-key",
    key_epoch: 1L,
    nonce_hex: "00112233445566778899AABB",
  }
  let intent = @agentic_crypto_custody.compute_operation_intent_digest(
    @crypto_types.Sign,
    "parity-key",
    1L,
    Some(nonce),
    msg,
  )
  let res = prov.execute_operation(
    h,
    {
      request_id: "req-parity-1",
      intent_digest: intent,
      key_id: "parity-key",
      key_epoch: 1L,
    },
    @crypto_types.Sign,
    msg,
    SoftwareKeyUse,
    nonce=Some(nonce),
  )
  assert_eq(intent.to_hex().length(), 64)
  assert_eq(res.payload.length(), 32)
  assert_true(
    prov.verify_operation_output(
      h,
      @crypto_types.Verify,
      @crypto_types.Sign,
      msg,
      Some({ ..nonce, nonce_hex: "00112233445566778899aabb", }),
      res,
    ),
  )
  let snap1 = prov.export_journal_snapshot()
  let prov2 = @agentic_crypto_custody.KeyProvider::import_journal_snapshot(
    "parity-prov",
    "parity-signer",
    SoftwareSimulated,
    snap1,
    sink,
    auth_seed=Some(j_seed),
  )
  assert_eq(prov2.export_journal_snapshot(), snap1)
  assert_eq(prov2.current_anchor(), sink.read_anchor().unwrap())
}

///|
test "Finding #3: KeyProvider revocation binds to key-material fingerprint across fresh key_ids, aliases, and restarts" {
  let j_seed = test_seed(b'\x71')
  let sink = @agentic_crypto_custody.MemoryJournalSink::new()
  let prov = @agentic_crypto_custody.KeyProvider::new_software(
    "rev-prov",
    "rev-signer",
    sink,
    auth_seed=Some(j_seed),
  )
  let auth = @agentic_crypto_custody.ProviderImportAuthority::issue(
    "rev-prov", "ops-rev",
  )
  let raw_material = @utf8.encode("REVOKED_KEY_MATERIAL_32BYTES_001")
  let distinct_material = @utf8.encode("FRESH_UNREVOKED_MATERIAL_32B_002")

  let pol_k1 = make_policy("key-orig-1", @crypto_types.Ed25519Pure, [
    @crypto_types.Sign,
    @crypto_types.Verify,
  ])
  let h1 = prov.import_key_material(
    auth,
    @agentic_crypto_custody.KeyImportEnvelope::seal_for_import(
      pol_k1, raw_material,
    ),
  )
  let expected_fp = @agentic_crypto_custody.compute_key_material_fingerprint(
    raw_material,
  ).to_hex()
  assert_eq(prov.physical_key_id(h1), expected_fp)

  // Concurrent alias holding the same key material BEFORE revocation
  let pol_alias = make_policy("key-live-alias", @crypto_types.Ed25519Pure, [
    @crypto_types.Sign,
    @crypto_types.Verify,
  ])
  let h_alias = prov.import_key_material(
    auth,
    @agentic_crypto_custody.KeyImportEnvelope::seal_for_import(
      pol_alias, raw_material,
    ),
  )
  assert_eq(prov.physical_key_id(h_alias), expected_fp)

  // Revoke h1 -> MUST revoke the key-material fingerprint AND invalidate live alias h_alias
  prov.revoke_key(h1)
  let seq_after_revoke = prov.journal_sequence_u64()

  let msg = @utf8.encode("post-revoke-attempt")
  let mut alias_op_denied = false
  try {
    let _ = prov.execute_operation(
      h_alias,
      {
        request_id: "req-alias-after-revoke",
        intent_digest: @agentic_crypto_custody.compute_operation_intent_digest(
          @crypto_types.Sign,
          "key-live-alias",
          1L,
          None,
          msg,
        ),
        key_id: "key-live-alias",
        key_epoch: 1L,
      },
      @crypto_types.Sign,
      msg,
      SoftwareKeyUse,
    )
  } catch {
    err => alias_op_denied = err.error_code() == @crypto_types.RevokedKey
  }
  assert_true(alias_op_denied)

  // Negative test 1: re-importing the SAME raw material under a brand-new key_id MUST fail closed!
  let pol_k2 = make_policy("key-brand-new-id", @crypto_types.Ed25519Pure, [
    @crypto_types.Sign,
  ])
  let mut reimport_same_prov_denied = false
  try {
    let _ = prov.import_key_material(
      auth,
      @agentic_crypto_custody.KeyImportEnvelope::seal_for_import(
        pol_k2, raw_material,
      ),
    )
  } catch {
    @agentic_crypto_custody.CustodyRejected(code~, reason~, ..) =>
      reimport_same_prov_denied = code == @crypto_types.RevokedKey &&
        reason == "key_material_revoked_in_durable_journal"
    _ => ()
  }
  assert_true(reimport_same_prov_denied)
  assert_eq(prov.journal_sequence_u64(), seq_after_revoke)

  // Negative test 2: after restart from durable journal snapshot, re-import under yet another brand-new key_id MUST fail closed!
  let restarted = @agentic_crypto_custody.KeyProvider::import_journal_snapshot(
    "rev-prov",
    "rev-signer",
    SoftwareSimulated,
    sink.latest_snapshot().unwrap(),
    sink,
    auth_seed=Some(j_seed),
  )
  let pol_k3 = make_policy("key-after-restart-new", @crypto_types.Ed25519Pure, [
    @crypto_types.Sign,
  ])
  let mut reimport_after_restart_denied = false
  try {
    let _ = restarted.import_key_material(
      auth,
      @agentic_crypto_custody.KeyImportEnvelope::seal_for_import(
        pol_k3, raw_material,
      ),
    )
  } catch {
    @agentic_crypto_custody.CustodyRejected(code~, reason~, ..) =>
      reimport_after_restart_denied = code == @crypto_types.RevokedKey &&
        reason == "key_material_revoked_in_durable_journal"
    _ => ()
  }
  assert_true(reimport_after_restart_denied)

  // Positive control: distinct unrevoked key material under a fresh key_id STILL succeeds!
  let pol_fresh = make_policy("key-distinct-ok", @crypto_types.Ed25519Pure, [
    @crypto_types.Sign,
  ])
  let h_fresh = restarted.import_key_material(
    auth,
    @agentic_crypto_custody.KeyImportEnvelope::seal_for_import(
      pol_fresh, distinct_material,
    ),
  )
  let ok_msg = @utf8.encode("fresh-key-signs-ok")
  let ok_res = restarted.execute_operation(
    h_fresh,
    {
      request_id: "req-fresh-ok",
      intent_digest: @agentic_crypto_custody.compute_operation_intent_digest(
        @crypto_types.Sign,
        "key-distinct-ok",
        1L,
        None,
        ok_msg,
      ),
      key_id: "key-distinct-ok",
      key_epoch: 1L,
    },
    @crypto_types.Sign,
    ok_msg,
    SoftwareKeyUse,
  )
  assert_eq(ok_res.payload.length(), 32)
}

///|
test "Finding #5: CustodyJournal persists curve, public_key_hex, and allow_prehashed across restart and fails closed on mismatch" {
  let seed = test_seed(b'\x72')
  let sink = @agentic_crypto_custody.MemoryJournalSink::new()
  let j1 = @agentic_crypto_custody.CustodyJournal::new_with_seed(seed)
  let phys_a = @agentic_crypto_custody.compute_key_material_fingerprint(
    @utf8.encode("ECDSA_SECP256K1_SECRET_MATERIAL_"),
  ).to_hex()
  let pub_a = "0279be667ef9dcbbac55a06295ce870b07029bfcdb2dce28d959f2815b16f81798"
  let pub_b = "02c6047f9441ed7d6d3045406e95c07cd85c778e4b8cef3ca7abac09b95c709ee5"

  j1.upsert_key_meta_with_binding(
    "ecdsa-k1",
    phys_a,
    1L,
    false,
    curve=Some("secp256k1"),
    public_key_hex=Some(pub_a.to_upper()),
    allow_prehashed=Some(false),
  )
  // Legacy upsert_key_meta epoch bump MUST preserve curve/public_key_hex/allow_prehashed
  j1.upsert_key_meta("ecdsa-k1", phys_a, 2L, false)
  j1.flush_to_sink(sink)

  // Recover from durable sink and verify all three persisted bindings survive restart
  let j2 = @agentic_crypto_custody.CustodyJournal::restore_from_sink(sink, seed)
  let binding = j2.lookup_key_binding("ecdsa-k1").unwrap()
  assert_eq(binding.current_epoch, 2L)
  assert_eq(binding.curve, Some("secp256k1"))
  assert_eq(binding.public_key_hex, Some(pub_a))
  assert_eq(binding.allow_prehashed, Some(false))
  assert_eq(j2.key_bindings().length(), 1)
  assert_eq(j2.lookup_key_binding_by_physical_key(phys_a).length(), 1)

  // Exact match reload succeeds (case-insensitive public_key_hex normalized)
  let verified = j2.verify_key_reload_binding(
    "ecdsa-k1",
    phys_a,
    "secp256k1",
    pub_a.to_upper(),
    false,
  )
  assert_eq(verified, binding)

  // Negative 1: cross-curve reload (secp256k1 -> p256) MUST fail closed!
  let mut wrong_curve_denied = false
  try {
    let _ = j2.verify_key_reload_binding(
      "ecdsa-k1", phys_a, "p256", pub_a, false,
    )
  } catch {
    @agentic_crypto_custody.CustodyRejected(code~, reason~, ..) =>
      wrong_curve_denied = code == @crypto_types.ConflictDetected &&
        reason == "reload_curve_mismatch"
    _ => ()
  }
  assert_true(wrong_curve_denied)

  // Negative 2: different public key Q MUST fail closed!
  let mut wrong_pubkey_denied = false
  try {
    let _ = j2.verify_key_reload_binding(
      "ecdsa-k1", phys_a, "secp256k1", pub_b, false,
    )
  } catch {
    @agentic_crypto_custody.CustodyRejected(code~, reason~, ..) =>
      wrong_pubkey_denied = code == @crypto_types.ConflictDetected &&
        reason == "reload_public_key_mismatch"
    _ => ()
  }
  assert_true(wrong_pubkey_denied)

  // Negative 3: escalating standard key to allow_prehashed=true MUST fail closed!
  let mut prehash_escalation_denied = false
  try {
    let _ = j2.verify_key_reload_binding(
      "ecdsa-k1", phys_a, "secp256k1", pub_a, true,
    )
  } catch {
    @agentic_crypto_custody.CustodyRejected(code~, reason~, ..) =>
      prehash_escalation_denied = code == @crypto_types.ForbiddenCapability &&
        reason == "reload_prehash_policy_mismatch"
    _ => ()
  }
  assert_true(prehash_escalation_denied)

  // Negative 4: tampering with persisted curve/prehash in framed bytes fails keyed HMAC!
  let tampered_text = j2
    .export_framed_text()
    .replace(old="|secp256k1|", new="|p256|")
  let mut tamper_denied = false
  try {
    let _ = @agentic_crypto_custody.CustodyJournal::import_framed_bytes(
      @utf8.encode(tampered_text),
      seed,
    )
  } catch {
    err => tamper_denied = err.error_code() == @crypto_types.InvalidProof
  }
  assert_true(tamper_denied)

  // Negative 5: revoking physical key blocks reload AND blocks upsert_key_meta_with_binding under a new key_id!
  j2.revoke_physical_key(phys_a)
  j2.flush_to_sink(sink)
  let j3 = @agentic_crypto_custody.CustodyJournal::restore_from_sink(sink, seed)
  assert_true(j3.is_physical_key_revoked(phys_a))
  assert_eq(j3.revocation_count(), 1)
  let mut revoked_reload_denied = false
  try {
    let _ = j3.verify_key_reload_binding(
      "ecdsa-k1", phys_a, "secp256k1", pub_a, false,
    )
  } catch {
    err => revoked_reload_denied = err.error_code() == @crypto_types.RevokedKey
  }
  assert_true(revoked_reload_denied)
  let mut rebind_revoked_denied = false
  j3.upsert_key_meta_with_binding(
    "ecdsa-k-new-alias",
    phys_a,
    1L,
    false,
    curve=Some("secp256k1"),
    public_key_hex=Some(pub_a),
    allow_prehashed=Some(false),
  ) catch {
    err => rebind_revoked_denied = err.error_code() == @crypto_types.RevokedKey
  }
  assert_true(rebind_revoked_denied)
}
