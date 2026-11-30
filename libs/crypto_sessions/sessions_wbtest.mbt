///|
/// Whitebox, cryptographic, and RB-22 adversarial negative-control tests for `libs/crypto_sessions/`:
/// - RFC 8032 Ed25519 test vectors + FIPS 180-4 SHA-256/SHA-512 + Curve25519 scalar/Lagrange math
/// - RB-22 (i): Outsider forged commitments, Round 2 packages, and shares -> REJECTED
/// - RB-22 (ii): Tampered share scalar failing `[s_i]B == R_i + [c * lambda_i]Y_i` -> REJECTED
/// - RB-22 (iii): Real FROST 2-of-3 & 3-of-3 aggregate `(R, S)` verified against standard Ed25519
/// - RB-22 (iv): Write-ahead durable journal sink + monotonic rollback protection -> REJECTED
/// - Full `SCR-037`, `sign.bind`, `sign.recover`, and `pilot.reserve`..`pilot.recover` coverage.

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
fn seed32(label : String) -> Bytes {
  sha256_utf8(label).to_bytes()
}

///|
fn flip_bit(src : Bytes, byte_idx : Int32, mask : Int32) -> Bytes {
  let out = FixedArray::make(src.length(), b'\x00')
  for i = 0; i < src.length(); i = i + 1 {
    out[i] = src[i]
  }
  out[byte_idx] = (out[byte_idx].to_int() ^ mask).to_byte()
  Bytes::from_array(out)
}

///|
test "crypto: FIPS 180-4 SHA-256/SHA-512, RFC 8032 Ed25519 vectors, and Curve25519 scalar/Lagrange math" {
  // FIPS 180-4 SHA-256 vectors.
  assert_eq(
    sha256_utf8("").to_hex(),
    "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855",
  )
  assert_eq(
    sha256_utf8("abc").to_hex(),
    "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad",
  )
  // FIPS 180-4 SHA-512 vectors.
  assert_eq(
    bytes_to_hex(sha512(Bytes::from_array([]))),
    "cf83e1357eefb8bdf1542850d66d8007d620e4050b5715dc83f4a921d36ce9ce47d0d13c5d85f2b0ff8318d2877eec2f63b931bd47417a81a538327af927da3e",
  )
  assert_eq(
    bytes_to_hex(sha512(Bytes::from_array(utf8_bytes("abc")))),
    "ddaf35a193617abacc417349ae20413112e6fa4e89a97ea20a9eeee64b55d39a2192992a274fc1a836ba3c23a3feebbd454d4423643ce80e2a9ac94fa54ca49f",
  )

  // RFC 8032 Section 7.1 Test Vector 1 (empty message).
  let tv1_sk = hex_to_bytes(
    "9d61b19deffd5a60ba844af492ec2cc44449c5697b326919703bac031cae7f60",
  ).unwrap()
  let tv1_pk = hex_to_bytes(
    "d75a980182b10ab7d54bfed3c964073a0ee172f3daa62325af021a68f707511a",
  ).unwrap()
  let tv1_sig = hex_to_bytes(
    "e5564300c360ac729086e2cc806e828a84877f1eb8e5d974d873e065224901555fb8821590a33bacc61e39701cf9b46bd25bf5f0595bbe24655141438e7a100b",
  ).unwrap()
  assert_eq(ed25519_public_key_from_seed(tv1_sk), tv1_pk)
  let sig1 = ed25519_sign(tv1_sk, Bytes::from_array([]))
  assert_eq(sig1, tv1_sig)
  ed25519_verify_strict(tv1_pk, Bytes::from_array([]), sig1)

  // RFC 8032 Section 7.1 Test Vector 2 (1-byte message 0x72).
  let tv2_sk = hex_to_bytes(
    "4ccd089b28ff96da9db6c346ec114e0f5b8a319f35aba624da8cf6ed4fb8a6fb",
  ).unwrap()
  let tv2_pk = hex_to_bytes(
    "3d4017c3e843895a92b70aa74d1b7ebc9c982ccf2ec4968cc0cd55f12af4660c",
  ).unwrap()
  let tv2_msg = Bytes::from_array([b'\x72'])
  let tv2_sig = hex_to_bytes(
    "92a009a9f0d4cab8720e820b5f642540a2b27b5416503f8fb3762223ebdb69da085ac1e43e15996e458f3613d0f11d8c387b2eaeb4302aeeb00d291612bb0c00",
  ).unwrap()
  assert_eq(ed25519_public_key_from_seed(tv2_sk), tv2_pk)
  let sig2 = ed25519_sign(tv2_sk, tv2_msg)
  assert_eq(sig2, tv2_sig)
  ed25519_verify_strict(tv2_pk, tv2_msg, sig2)

  // RFC 8032 Section 7.1 Test Vector 3 (2-byte message 0xaf82).
  let tv3_sk = hex_to_bytes(
    "c5aa8df43f9f837bedb7442f31dcb7b166d38535076f094b85ce3a2e0b4458f7",
  ).unwrap()
  let tv3_pk = hex_to_bytes(
    "fc51cd8e6218a1a38da47ed00230f0580816ed13ba3303ac5deb911548908025",
  ).unwrap()
  let tv3_msg = Bytes::from_array([b'\xaf', b'\x82'])
  let tv3_sig = hex_to_bytes(
    "6291d657deec24024827e69c3abe01a30ce548a284743a445e3680d7db5ac3ac18ff9b538d16f290ae67f760984dc6594a7c15e9716ed28dc027beceea1ec40a",
  ).unwrap()
  assert_eq(ed25519_public_key_from_seed(tv3_sk), tv3_pk)
  let sig3 = ed25519_sign(tv3_sk, tv3_msg)
  assert_eq(sig3, tv3_sig)
  ed25519_verify_strict(tv3_pk, tv3_msg, sig3)

  // Scalar arithmetic mod L: (L - 1)^2 == 1, a * a^(-1) == 1, Lagrange sum == 1.
  let one = scalar_from_int(1)
  let zero = scalar_from_int(0)
  let l_minus_1 = scalar_sub(zero, one)
  assert_eq(scalar_mul(l_minus_1, l_minus_1), one)
  let full_scalar = scalar_reduce64(sha512(seed32("scalar-inv-test")))
  assert_eq(scalar_mul(full_scalar, scalar_inv(full_scalar)), one)

  // Lagrange coefficients over {1, 2} and {1, 2, 3} sum to 1 mod L.
  let lam_12_1 = lagrange_coefficient(1, [1, 2])
  let lam_12_2 = lagrange_coefficient(2, [1, 2])
  assert_eq(scalar_add(lam_12_1, lam_12_2), one)
  let lam_123_1 = lagrange_coefficient(1, [1, 2, 3])
  let lam_123_2 = lagrange_coefficient(2, [1, 2, 3])
  let lam_123_3 = lagrange_coefficient(3, [1, 2, 3])
  assert_eq(scalar_add(scalar_add(lam_123_1, lam_123_2), lam_123_3), one)

  // Injective canonical keys and lexical roster sort.
  assert_not_eq(
    nonce_canonical_key(make_nonce("a|1|b", 1L, "c")),
    nonce_canonical_key(make_nonce("a", 1L, "b|1|c")),
  )
  assert_not_eq(session_attempt_key("s|1", 2), session_attempt_key("s", 12))
  assert_eq(canonicalize_roster(["carol", "alice", "bob"]), [
    "alice", "bob", "carol",
  ])
  assert_eq(phase_rules().length(), 5)
}

///|
test "RB-22 (i): outsider forged commitments, Round 2 packages, and shares for alice & bob are REJECTED" {
  let ceiling = @ct.ResourceCeiling::default_v030()
  let profile = ThresholdProfile::frost_ed25519(
    "frost-rb22-auth",
    2,
    3,
    AllowThresholdSubset,
    ceiling,
  )
  let dealt = deal_threshold_keys(
    seed32("rb22-auth-dealer"),
    2,
    "coord-1",
    ["alice", "bob", "carol"],
    1L,
  )
  let msg = sha256_utf8("rb22-target-tx")
  let coord = CoordinatorSession::new(
    dealt.coordinator_credentials(),
    profile,
    "sess-rb22-auth",
    1,
    msg,
    dealt.group_keys(),
  )

  // Outsider has its own Ed25519 keypair, NOT alice's or bob's registered identity key!
  let outsider_seed = seed32("mallory-outsider-key")
  let forged_k = scalar_reduce64(sha512(seed32("mallory-nonce")))
  let forged_r = point_base_mult_bytes(forged_k)
  let forged_cmt_str = format_commitment_point(forged_r)

  let forged_binding_a : StepBinding = {
    suite: @ct.CryptoSuite::FrostEd25519,
    session_id: "sess-rb22-auth",
    attempt_id: 1,
    round: 1,
    role: Signer,
    route: {
      sender: "alice",
      sender_role: Signer,
      recipient: "coord-1",
      recipient_role: Coordinator,
    },
    transcript_digest: coord.initial_transcript_digest(),
    commitment: forged_cmt_str,
  }
  let forged_auth_a = canonical_commitment_auth_bytes(
    profile.profile_name,
    msg,
    forged_binding_a,
    forged_r,
  )
  // Case 1: Commitment signed by outsider's key claiming sender="alice" -> AuthenticationFailed!
  let outsider_cmt_a : CommitmentMessage = {
    profile_name: profile.profile_name,
    message_digest: msg,
    binding: forged_binding_a,
    commitment_point: forged_r,
    transport_signature: ed25519_sign(outsider_seed, forged_auth_a),
  }
  let mut err_outsider_cmt = false
  try {
    let _ = coord.receive_commitment(outsider_cmt_a)
  } catch {
    AuthenticationFailed(_) as e => {
      assert_eq(e.error_code(), @ct.ProtocolErrorCode::InvalidProof)
      err_outsider_cmt = true
    }
    _ => fail("expected AuthenticationFailed for outsider-signed commitment")
  }
  assert_true(err_outsider_cmt)
  assert_eq(coord.commitment_count(), 0)

  // Case 2: Commitment with zeroed/unsigned 64-byte signature claiming sender="bob" -> AuthenticationFailed!
  let forged_binding_b : StepBinding = {
    ..forged_binding_a,
    route: { ..forged_binding_a.route, sender: "bob", },
  }
  let unsigned_cmt_b : CommitmentMessage = {
    profile_name: profile.profile_name,
    message_digest: msg,
    binding: forged_binding_b,
    commitment_point: forged_r,
    transport_signature: Bytes::from_array(FixedArray::make(64, b'\x00')),
  }
  let mut err_unsigned_cmt = false
  try {
    let _ = coord.receive_commitment(unsigned_cmt_b)
  } catch {
    AuthenticationFailed(_) => err_unsigned_cmt = true
    _ => fail("expected AuthenticationFailed for unsigned commitment")
  }
  assert_true(err_unsigned_cmt)
  assert_eq(coord.commitment_count(), 0)

  // Now have real alice & bob legitimately commit and enter Round 2.
  let creds_a = dealt.credentials_for("alice")
  let creds_b = dealt.credentials_for("bob")
  let store_a = DurableJournalStore::new()
  let store_b = DurableJournalStore::new()
  let prov_a = SessionProvider::new(
    creds_a,
    [("a0", make_nonce(creds_a.key_id(), 1L, "aa01"))],
    [dealt.policy_for("alice")],
    ceiling,
    store_a,
  )
  let prov_b = SessionProvider::new(
    creds_b,
    [("b0", make_nonce(creds_b.key_id(), 1L, "bb01"))],
    [dealt.policy_for("bob")],
    ceiling,
    store_b,
  )
  let s_a = prov_a.reserve("a0", coord.signer_context("alice"))
  let s_b = prov_b.reserve("b0", coord.signer_context("bob"))
  assert_eq(coord.receive_commitment(s_a.publish()), Accepted)
  assert_eq(coord.receive_commitment(s_b.publish()), Accepted)
  let pkgs = coord.begin_round2()
  let pkg_a = find_pkg(pkgs, "alice")

  // Case 3: Outsider forges Round 2 AuthenticatedPackage claiming sender="coord-1" -> AuthenticationFailed!
  let forged_pkg_a : AuthenticatedPackage = {
    ..pkg_a,
    coordinator_signature: ed25519_sign(
      outsider_seed,
      canonical_package_auth_bytes(
        pkg_a.context,
        pkg_a.binding,
        pkg_a.active_commitments,
        pkg_a.aggregate_nonce_point,
        pkg_a.package_id,
      ),
    ),
  }
  let mut err_forged_pkg = false
  try {
    let _ = s_a.begin(forged_pkg_a)
  } catch {
    AuthenticationFailed(_) => err_forged_pkg = true
    _ =>
      fail("expected AuthenticationFailed for outsider-forged Round 2 package")
  }
  assert_true(err_forged_pkg)
  assert_eq(s_a.phase(), Committed)

  // Case 4: Outsider forges Round 3 ShareReceipt claiming signer_id="alice" -> AuthenticationFailed!
  let fake_r3_binding : StepBinding = {
    suite: profile.suite,
    session_id: "sess-rb22-auth",
    attempt_id: 1,
    round: 3,
    role: Signer,
    route: {
      sender: "alice",
      sender_role: Signer,
      recipient: "coord-1",
      recipient_role: Coordinator,
    },
    transcript_digest: pkg_a.binding.transcript_digest,
    commitment: pkg_a.binding.commitment,
  }
  let fake_scalar = scalar_from_int(42)
  let fake_digest = compute_share_digest(
    "alice",
    pkg_a.package_id,
    fake_r3_binding,
    s_a.commitment_point(),
    fake_scalar,
  )
  let fake_ref = "share:" + fake_digest.to_hex()
  let fake_share_auth = canonical_share_auth_bytes(
    "alice",
    pkg_a.package_id,
    fake_r3_binding,
    s_a.commitment_point(),
    fake_scalar,
    fake_ref,
    fake_digest,
  )
  let outsider_share : ShareReceipt = {
    signer_id: "alice",
    package_id: pkg_a.package_id,
    binding: fake_r3_binding,
    commitment_point: s_a.commitment_point(),
    share_scalar: fake_scalar,
    share_ref: fake_ref,
    share_digest: fake_digest,
    transport_signature: ed25519_sign(outsider_seed, fake_share_auth),
  }
  let mut err_outsider_share = false
  try {
    let _ = coord.receive_share(outsider_share)
  } catch {
    AuthenticationFailed(_) => err_outsider_share = true
    _ => fail("expected AuthenticationFailed for outsider-forged share")
  }
  assert_true(err_outsider_share)
  assert_eq(coord.share_count(), 0)
}

///|
test "RB-22 (ii): tampered share scalar failing [s_i]B == R_i + [c * lambda_i]Y_i is REJECTED even with valid transport auth" {
  let ceiling = @ct.ResourceCeiling::default_v030()
  let profile = ThresholdProfile::frost_ed25519(
    "frost-rb22-share",
    2,
    3,
    AllowThresholdSubset,
    ceiling,
  )
  let dealt = deal_threshold_keys(
    seed32("rb22-share-dealer"),
    2,
    "coord-1",
    ["alice", "bob", "carol"],
    1L,
  )
  let msg = sha256_utf8("rb22-share-check-msg")
  let coord = CoordinatorSession::new(
    dealt.coordinator_credentials(),
    profile,
    "sess-rb22-share",
    1,
    msg,
    dealt.group_keys(),
  )
  let creds_a = dealt.credentials_for("alice")
  let creds_b = dealt.credentials_for("bob")
  let prov_a = SessionProvider::new(
    creds_a,
    [("a0", make_nonce(creds_a.key_id(), 1L, "aa01"))],
    [dealt.policy_for("alice")],
    ceiling,
    DurableJournalStore::new(),
  )
  let prov_b = SessionProvider::new(
    creds_b,
    [("b0", make_nonce(creds_b.key_id(), 1L, "bb01"))],
    [dealt.policy_for("bob")],
    ceiling,
    DurableJournalStore::new(),
  )
  let s_a = prov_a.reserve("a0", coord.signer_context("alice"))
  let s_b = prov_b.reserve("b0", coord.signer_context("bob"))
  assert_eq(coord.receive_commitment(s_a.publish()), Accepted)
  assert_eq(coord.receive_commitment(s_b.publish()), Accepted)
  let pkgs = coord.begin_round2()

  let real_share_a = s_a.complete(s_a.begin(find_pkg(pkgs, "alice"))).receipt
  let real_share_b = s_b.complete(s_b.begin(find_pkg(pkgs, "bob"))).receipt

  // Case 1: Tamper alice's scalar by +1 mod L and re-sign with ALICE'S OWN real Ed25519 key!
  // Transport authentication passes, so ONLY the algebraic FROST equation catches this!
  let bad_scalar = scalar_add(real_share_a.share_scalar, scalar_from_int(1))
  let bad_digest = compute_share_digest(
    real_share_a.signer_id,
    real_share_a.package_id,
    real_share_a.binding,
    real_share_a.commitment_point,
    bad_scalar,
  )
  let bad_ref = "share:" + bad_digest.to_hex()
  let bad_sig = ed25519_sign(
    creds_a.identity_seed,
    canonical_share_auth_bytes(
      real_share_a.signer_id,
      real_share_a.package_id,
      real_share_a.binding,
      real_share_a.commitment_point,
      bad_scalar,
      bad_ref,
      bad_digest,
    ),
  )
  let tampered_share_a : ShareReceipt = {
    ..real_share_a,
    share_scalar: bad_scalar,
    share_ref: bad_ref,
    share_digest: bad_digest,
    transport_signature: bad_sig,
  }
  let mut err_bad_scalar = false
  try {
    let _ = coord.receive_share(tampered_share_a)
  } catch {
    InvalidShareSignature(_) as e => {
      assert_eq(e.error_code(), @ct.ProtocolErrorCode::InvalidProof)
      err_bad_scalar = true
    }
    _ => fail("expected InvalidShareSignature for tampered scalar")
  }
  assert_true(err_bad_scalar)
  assert_eq(coord.share_count(), 0)

  // Case 2: Non-canonical scalar s >= L (specifically s = L) signed by Alice -> InvalidShareSignature!
  let non_canon_l = FixedArray::make(32, b'\x00')
  for i = 0; i < 32; i = i + 1 {
    non_canon_l[i] = ed25519_l_bytes[i].to_byte()
  }
  let bad_s_l = Bytes::from_array(non_canon_l)
  let bad_l_digest = compute_share_digest(
    real_share_a.signer_id,
    real_share_a.package_id,
    real_share_a.binding,
    real_share_a.commitment_point,
    bad_s_l,
  )
  let bad_l_ref = "share:" + bad_l_digest.to_hex()
  let bad_l_sig = ed25519_sign(
    creds_a.identity_seed,
    canonical_share_auth_bytes(
      real_share_a.signer_id,
      real_share_a.package_id,
      real_share_a.binding,
      real_share_a.commitment_point,
      bad_s_l,
      bad_l_ref,
      bad_l_digest,
    ),
  )
  let mut err_non_canon = false
  try {
    let _ = coord.receive_share({
      ..real_share_a,
      share_scalar: bad_s_l,
      share_ref: bad_l_ref,
      share_digest: bad_l_digest,
      transport_signature: bad_l_sig,
    })
  } catch {
    InvalidShareSignature(_) => err_non_canon = true
    _ => fail("expected InvalidShareSignature for s >= L")
  }
  assert_true(err_non_canon)

  // Real shares succeed and aggregate into a valid standard RFC 8032 Ed25519 signature.
  assert_eq(coord.receive_share(real_share_a), Accepted)
  assert_eq(coord.receive_share(real_share_b), Accepted)
  let sig = coord.try_finalize()
  sig.verify()
  ed25519_verify_strict(
    dealt.group_keys().group_public_key,
    msg.to_bytes(),
    sig.signature_bytes,
  )
}

///|
test "RB-22 (iii): all 2-of-3 subsets and full 3-of-3 aggregate (R, S) verify as standard RFC 8032 Ed25519" {
  let ceiling = @ct.ResourceCeiling::default_v030()
  let dealt = deal_threshold_keys(
    seed32("rb22-subsets-dealer"),
    2,
    "coord-1",
    ["alice", "bob", "carol"],
    1L,
  )
  let group_pk = dealt.group_keys().group_public_key
  let msg = sha256_utf8("rb22-standard-ed25519-msg")

  // Inconsistent GroupKeyConfig (forged group public key) MUST be rejected!
  let mut bad_gk = false
  try {
    let _ = GroupKeyConfig::new(
      2,
      ed25519_public_key_from_seed(seed32("wrong-group-key")),
      dealt.group_keys().coordinator_public_key,
      dealt.group_keys().participants,
    )
  } catch {
    InvalidConfig(_) => bad_gk = true
    _ => fail("expected InvalidConfig for inconsistent group public key")
  }
  assert_true(bad_gk)

  // Exercise all four valid signing sets: {alice,bob}, {alice,carol}, {bob,carol}, and {alice,bob,carol}.
  let subsets : Array[(String, Array[String])] = [
    ("sub-ab", ["alice", "bob"]),
    ("sub-ac", ["alice", "carol"]),
    ("sub-bc", ["bob", "carol"]),
    ("sub-abc", ["alice", "bob", "carol"]),
  ]
  for idx = 0; idx < subsets.length(); idx = idx + 1 {
    let (sess_id, active_names) = subsets[idx]
    let profile = ThresholdProfile::frost_ed25519(
      "frost-ed25519-2of3",
      2,
      3,
      RequireFullSigningSetOrRetry,
      ceiling,
    )
    let coord = CoordinatorSession::new(
      dealt.coordinator_credentials(),
      profile,
      sess_id,
      1,
      msg,
      dealt.group_keys(),
    )
    let signers : Array[Signer] = []
    for name in active_names {
      let c = dealt.credentials_for(name)
      let p = SessionProvider::new(
        c,
        [("slot", make_nonce(c.key_id(), 1L, sess_id + "-" + name))],
        [dealt.policy_for(name)],
        ceiling,
        DurableJournalStore::new(),
      )
      let s = p.reserve("slot", coord.signer_context(name))
      assert_eq(coord.receive_commitment(s.publish()), Accepted)
      signers.push(s)
    }
    let pkgs = coord.begin_round2()
    assert_eq(pkgs.length(), active_names.length())
    for s in signers {
      let pkg = find_pkg(pkgs, s.context().signer_id)
      let rcpt = s.complete(s.begin(pkg)).receipt
      assert_eq(coord.receive_share(rcpt), Accepted)
    }
    let sig = coord.try_finalize()
    assert_eq(sig.participating_signers, active_names)
    assert_eq(sig.signature_bytes.length(), 64)
    assert_eq(sig.group_public_key, group_pk)

    // Standard RFC 8032 Ed25519 verification `[S]B == R + [SHA-512(R || Y || msg) mod L]Y`!
    sig.verify()
    ed25519_verify_strict(group_pk, msg.to_bytes(), sig.signature_bytes)

    // Flipping a single bit in signature, message, or group key MUST fail RFC 8032 verification!
    let mut bitflip_sig_err = false
    ed25519_verify_strict(
      group_pk,
      msg.to_bytes(),
      flip_bit(sig.signature_bytes, 40, 1),
    ) catch {
      AuthenticationFailed(_) => bitflip_sig_err = true
      _ => fail("expected AuthenticationFailed on 1-bit signature flip")
    }
    assert_true(bitflip_sig_err)

    let mut wrong_msg_err = false
    ed25519_verify_strict(
      group_pk,
      sha256_utf8("different-message").to_bytes(),
      sig.signature_bytes,
    ) catch {
      AuthenticationFailed(_) => wrong_msg_err = true
      _ => fail("expected AuthenticationFailed on wrong message")
    }
    assert_true(wrong_msg_err)
  }
}

///|
test "RB-22 (iv): write-ahead durable journal sink and monotonic rollback protection refuse older snapshot" {
  let ceiling = @ct.ResourceCeiling::default_v030()
  let profile = ThresholdProfile::frost_ed25519(
    "frost-rb22-wal",
    2,
    3,
    AllowThresholdSubset,
    ceiling,
  )
  let dealt = deal_threshold_keys(
    seed32("rb22-wal-dealer"),
    2,
    "coord-1",
    ["alice", "bob", "carol"],
    1L,
  )
  let msg1 = sha256_utf8("rb22-wal-msg-1")
  let coord = CoordinatorSession::new(
    dealt.coordinator_credentials(),
    profile,
    "sess-wal-1",
    1,
    msg1,
    dealt.group_keys(),
  )

  // Attach explicit write-ahead sink hook recording every persisted (seq, byte_len).
  let persisted_seqs : Array[Int64] = []
  let persisted_headers : Array[Bytes] = []
  let store_a = DurableJournalStore::with_sink(fn(
    wire_bytes,
    seq,
  ) raise SessionError {
    if wire_bytes.length() <= 40 {
      raise JournalPersistFailed("framed WAL record too short")
    }
    persisted_seqs.push(seq)
    persisted_headers.push(slice_bytes(wire_bytes, 0, 8))
  })
  let creds_a = dealt.credentials_for("alice")
  let creds_b = dealt.credentials_for("bob")
  let n_a = make_nonce(creds_a.key_id(), 1L, "wal-nonce-0")

  let prov_a = SessionProvider::new(
    creds_a,
    [("a0", n_a), ("a0-alias", n_a)],
    [dealt.policy_for("alice")],
    ceiling,
    store_a,
  )
  let prov_b = SessionProvider::new(
    creds_b,
    [("b0", make_nonce(creds_b.key_id(), 1L, "wal-nonce-b"))],
    [dealt.policy_for("bob")],
    ceiling,
    DurableJournalStore::new(),
  )

  let ctx_a = coord.signer_context("alice")
  let s_a = prov_a.reserve("a0", ctx_a) // seq 1
  let cmt_a = s_a.publish() // seq 2
  assert_eq(store_a.high_water_seq(), 2L)
  assert_eq(persisted_seqs, [1L, 2L])

  // Save an OLDER valid signed journal snapshot at seq = 2 (phase = Committed)!
  let older_committed_snap = prov_a.export_journal()
  assert_eq(older_committed_snap.seq, 2L)

  let s_b = prov_b.reserve("b0", coord.signer_context("bob"))
  assert_eq(coord.receive_commitment(cmt_a), Accepted)
  assert_eq(coord.receive_commitment(s_b.publish()), Accepted)
  let pkgs = coord.begin_round2()
  let pkg_a = find_pkg(pkgs, "alice")

  let req_a = s_a.begin(pkg_a) // seq 3
  assert_eq(store_a.high_water_seq(), 3L)

  // Write-ahead check: inject sink persistence failure BEFORE complete() -> NO share emitted!
  store_a.inject_next_persist_failure()
  let mut wal_fail_err = false
  try {
    let _ = s_a.complete(req_a)
  } catch {
    JournalPersistFailed(_) as e => {
      assert_eq(
        e.error_code(),
        @ct.ProtocolErrorCode::UnresolvedProviderOutcome,
      )
      wal_fail_err = true
    }
    _ => fail("expected JournalPersistFailed when WAL sink fails")
  }
  assert_true(wal_fail_err)
  assert_eq(s_a.phase(), Pending)
  assert_eq(store_a.high_water_seq(), 3L)
  assert_eq(s_a.read_share(pkg_a), None)

  // Now complete succeeds: WAL persists seq = 4 BEFORE emitting share!
  let out_a = s_a.complete(req_a)
  assert_false(out_a.idempotent_replay)
  assert_eq(store_a.high_water_seq(), 4L)
  assert_eq(persisted_seqs, [1L, 2L, 3L, 4L])

  // RB-22 Rollback Attack 1: attempt restoring older_committed_snap (seq 2 < high_water_seq 4)
  // to reopen nonce n_a and issue a second share -> MUST FAIL with RollbackRejected!
  let mut rollback_err = false
  try {
    let _ = SessionProvider::restore_from_journal(
      creds_a, older_committed_snap, store_a,
    )
  } catch {
    RollbackRejected(_) as e => {
      assert_eq(e.error_code(), @ct.ProtocolErrorCode::StaleTicket)
      rollback_err = true
    }
    _ => fail("expected RollbackRejected on older snapshot restore")
  }
  assert_true(rollback_err)

  // RB-22 Rollback Attack 2: attempt initializing a fresh SessionProvider onto the non-empty store -> RollbackRejected!
  let mut fresh_on_used_store_err = false
  try {
    let _ = SessionProvider::new(
      creds_a,
      [("a0", n_a)],
      [dealt.policy_for("alice")],
      ceiling,
      store_a,
    )
  } catch {
    RollbackRejected(_) => fresh_on_used_store_err = true
    _ =>
      fail(
        "expected RollbackRejected when initializing fresh provider on non-empty store",
      )
  }
  assert_true(fresh_on_used_store_err)

  // RB-22 Rollback Attack 3: tamper older_committed_snap.seq to 5 and recompute SHA-256 checksum
  // without identity_seed signature -> MUST FAIL with AuthenticationFailed!
  let forged_seq5_unsigned : JournalSnapshot = {
    ..older_committed_snap,
    seq: 5L,
  }
  let forged_frame = frame_journal_snapshot(forged_seq5_unsigned)
  let forged_seq5 : JournalSnapshot = {
    ..forged_seq5_unsigned,
    checksum: forged_frame.checksum,
  }
  let mut forged_seq_err = false
  try {
    let _ = SessionProvider::restore_from_journal(creds_a, forged_seq5, store_a)
  } catch {
    AuthenticationFailed(_) => forged_seq_err = true
    _ => fail("expected AuthenticationFailed for forged seq=5 snapshot")
  }
  assert_true(forged_seq_err)

  // Legitimate recovery from latest seq=4 snapshot succeeds and re-returns Spent share idempotently.
  let prov_a_rec = SessionProvider::restore_latest(creds_a, store_a)
  assert_eq(prov_a_rec.seq(), 4L)
  let s_a_rec = prov_a_rec.recover_signer("a0-alias", ctx_a)
  let replay = s_a_rec.finish_or_recover_share()
  assert_true(replay.idempotent_replay)
  assert_eq(replay.receipt, out_a.receipt)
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
  let dealt = deal_threshold_keys(
    seed32("pilot-reserve-dealer"),
    2,
    "coord-1",
    ["alice", "bob", "carol"],
    1L,
  )
  let msg_digest = sha256_utf8("pilot-message-0")
  let ctx0 = SigningContext::new(
    profile,
    "sess-pilot",
    1,
    "alice",
    "coord-1",
    msg_digest,
    dealt.group_keys(),
  )
  let ctx1 = SigningContext::new(
    profile,
    "sess-pilot",
    2,
    "alice",
    "coord-1",
    msg_digest,
    dealt.group_keys(),
  )
  let creds_a = dealt.credentials_for("alice")
  let n0 = make_nonce(creds_a.key_id(), 1L, "0001")
  let n1 = make_nonce(creds_a.key_id(), 1L, "0002")

  let mut conflict_err = false
  try {
    let _ = SessionProvider::new(
      creds_a,
      [("h0", n0), ("h0", n1)],
      [dealt.policy_for("alice")],
      ceiling,
      DurableJournalStore::new(),
    )
  } catch {
    ConflictingAlias(_) => conflict_err = true
    _ => fail("expected ConflictingAlias")
  }
  assert_true(conflict_err)

  let provider = SessionProvider::new(
    creds_a,
    [("h0", n0), ("h1", n0), ("h2", n1)],
    [dealt.policy_for("alice")],
    ceiling,
    DurableJournalStore::new(),
  )
  assert_eq(provider.phase_of(n0), Ready)

  let signer0 = provider.reserve("h0", ctx0)
  assert_eq(signer0.phase(), Reserved)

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

  let signer2 = provider.reserve("h2", ctx1)
  assert_eq(signer2.phase(), Reserved)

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
  let dealt = deal_threshold_keys(
    seed32("pilot-bind-dealer"),
    2,
    "coord-1",
    ["alice", "bob", "carol"],
    1L,
  )
  let msg_digest = sha256_utf8("bind-message")
  let coord = CoordinatorSession::new(
    dealt.coordinator_credentials(),
    profile,
    "sess-bind",
    1,
    msg_digest,
    dealt.group_keys(),
  )
  let creds_a = dealt.credentials_for("alice")
  let creds_b = dealt.credentials_for("bob")
  let p_a = SessionProvider::new(
    creds_a,
    [("a0", make_nonce(creds_a.key_id(), 1L, "aa01"))],
    [dealt.policy_for("alice")],
    ceiling,
    DurableJournalStore::new(),
  )
  let p_b = SessionProvider::new(
    creds_b,
    [("b0", make_nonce(creds_b.key_id(), 1L, "bb01"))],
    [dealt.policy_for("bob")],
    ceiling,
    DurableJournalStore::new(),
  )
  let s_a = p_a.reserve("a0", coord.signer_context("alice"))
  let s_b = p_b.reserve("b0", coord.signer_context("bob"))
  assert_eq(coord.receive_commitment(s_a.publish()), Accepted)
  assert_eq(coord.receive_commitment(s_b.publish()), Accepted)
  let pkgs = coord.begin_round2()
  let valid_pkg = find_pkg(pkgs, "alice")
  let bob_pkg = find_pkg(pkgs, "bob")

  let bad_cases : Array[AuthenticatedPackage] = [
    {
      ..valid_pkg,
      binding: { ..valid_pkg.binding, suite: @ct.CryptoSuite::Ed25519Pure, },
    },
    {
      ..valid_pkg,
      context: { ..valid_pkg.context, session_id: "sess-other", },
      binding: { ..valid_pkg.binding, session_id: "sess-other", },
    },
    {
      ..valid_pkg,
      context: { ..valid_pkg.context, attempt_id: 2, },
      binding: { ..valid_pkg.binding, attempt_id: 2, },
    },
    { ..valid_pkg, binding: { ..valid_pkg.binding, role: Coordinator, }, },
    {
      ..valid_pkg,
      binding: {
        ..valid_pkg.binding,
        route: { ..valid_pkg.binding.route, sender: "evil-coord", },
      },
    },
    bob_pkg,
    { ..valid_pkg, binding: { ..valid_pkg.binding, round: 1, }, },
    {
      ..valid_pkg,
      context: {
        ..valid_pkg.context,
        message_digest: sha256_utf8("tampered-msg"),
      },
    },
    {
      ..valid_pkg,
      context: { ..valid_pkg.context, roster: ["alice", "bob"], },
    },
    {
      ..valid_pkg,
      binding: {
        ..valid_pkg.binding,
        transcript_digest: sha256_utf8("forged-transcript"),
      },
    },
    {
      ..valid_pkg,
      binding: { ..valid_pkg.binding, commitment: "cmt:forged", },
    },
    {
      ..valid_pkg,
      active_commitments: [
        {
          signer_id: "alice",
          participant_index: 1,
          commitment: s_a.commitment(),
          commitment_point: s_a.commitment_point(),
        },
      ],
    },
    { ..valid_pkg, package_id: "", },
    {
      ..valid_pkg,
      coordinator_signature: flip_bit(valid_pkg.coordinator_signature, 0, 1),
    },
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
  let dealt = deal_threshold_keys(
    seed32("pilot-finish-dealer"),
    2,
    "coord-1",
    ["alice", "bob", "carol"],
    1L,
  )
  let msg_digest = sha256_utf8("exact-finish-msg")
  let coord = CoordinatorSession::new(
    dealt.coordinator_credentials(),
    profile,
    "sess-finish",
    1,
    msg_digest,
    dealt.group_keys(),
  )
  let creds_a = dealt.credentials_for("alice")
  let creds_b = dealt.credentials_for("bob")
  let n0 = make_nonce(creds_a.key_id(), 1L, "aa00")
  let p_a = SessionProvider::new(
    creds_a,
    [("h0", n0), ("h1", n0)],
    [dealt.policy_for("alice")],
    ceiling,
    DurableJournalStore::new(),
  )
  let p_b = SessionProvider::new(
    creds_b,
    [("b0", make_nonce(creds_b.key_id(), 1L, "bb00"))],
    [dealt.policy_for("bob")],
    ceiling,
    DurableJournalStore::new(),
  )
  let ctx_a = coord.signer_context("alice")
  let s_a = p_a.reserve("h0", ctx_a)
  let s_b = p_b.reserve("b0", coord.signer_context("bob"))
  assert_eq(coord.receive_commitment(s_a.publish()), Accepted)
  assert_eq(coord.receive_commitment(s_b.publish()), Accepted)
  let pkgs = coord.begin_round2()

  // Package 0 and Package 5 BOTH have valid coordinator Ed25519 signatures and identical guards,
  // differing ONLY in canonical `package_id`!
  let pkg0 = find_pkg(pkgs, "alice")
  let pkg5 = coord.sign_package(
    pkg0.context,
    pkg0.binding,
    pkg0.active_commitments,
    pkg0.aggregate_nonce_point,
    "pkg:alternate-5",
  )

  let req0 = s_a.begin(pkg0)
  assert_eq(s_a.phase(), Pending)
  assert_eq(s_a.read_share(pkg0), None)
  assert_eq(s_a.read_share(pkg5), None)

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

  let first = p_a.complete(req0)
  assert_false(first.idempotent_replay)
  assert_eq(s_a.phase(), Spent)
  let entry_after_first = p_a.entry_snapshot(n0).unwrap()
  assert_eq(entry_after_first.completions, 1)

  let dup = p_a.complete(req0)
  assert_true(dup.idempotent_replay)
  assert_eq(dup.receipt, first.receipt)
  assert_eq(p_a.entry_snapshot(n0).unwrap(), entry_after_first)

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

  let wrong_ctx = SigningContext::new(
    profile,
    "sess-finish",
    2,
    "alice",
    "coord-1",
    msg_digest,
    dealt.group_keys(),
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
test "sign.recover & pilot.recover: crash BEFORE and AFTER durable share write restore solely from journal" {
  let ceiling = @ct.ResourceCeiling::default_v030()
  let profile = ThresholdProfile::frost_ed25519(
    "frost-recover",
    2,
    3,
    AllowThresholdSubset,
    ceiling,
  )
  let dealt = deal_threshold_keys(
    seed32("recover-dealer"),
    2,
    "coord-1",
    ["alice", "bob", "carol"],
    1L,
  )
  let msg = sha256_utf8("recover-before-and-after")
  let coord = CoordinatorSession::new(
    dealt.coordinator_credentials(),
    profile,
    "sess-rec",
    1,
    msg,
    dealt.group_keys(),
  )
  let creds_a = dealt.credentials_for("alice")
  let creds_b = dealt.credentials_for("bob")
  let n_a = make_nonce(creds_a.key_id(), 1L, "aa11")
  let n_b = make_nonce(creds_b.key_id(), 1L, "bb11")
  let store_a = DurableJournalStore::new()
  let store_b = DurableJournalStore::new()

  let p_a = SessionProvider::new(
    creds_a,
    [("h0", n_a), ("h1", n_a)],
    [dealt.policy_for("alice")],
    ceiling,
    store_a,
  )
  let p_b = SessionProvider::new(
    creds_b,
    [("b0", n_b), ("b1", n_b)],
    [dealt.policy_for("bob")],
    ceiling,
    store_b,
  )
  let ctx_a = coord.signer_context("alice")
  let ctx_b = coord.signer_context("bob")
  let s_a = p_a.reserve("h0", ctx_a)
  let s_b = p_b.reserve("b0", ctx_b)
  assert_eq(coord.receive_commitment(s_a.publish()), Accepted)
  assert_eq(coord.receive_commitment(s_b.publish()), Accepted)
  let pkgs = coord.begin_round2()
  let pkg_a = find_pkg(pkgs, "alice")
  let pkg_b = find_pkg(pkgs, "bob")

  // Alice: crash BEFORE durable share write.
  let stale_req_a = s_a.begin(pkg_a)
  p_a.mark_uncertain_dispatch(n_a, "rpc_timeout_before_ack")
  let snap_a = p_a.export_journal()
  let p_a2 = SessionProvider::restore_from_journal(creds_a, snap_a, store_a)
  assert_eq(p_a2.recovery_epoch(), 1)
  assert_false(p_a2.has_open_request(n_a))
  assert_eq(p_a2.phase_of(n_a), Pending)

  let mut stale_err = false
  try {
    let _ = p_a2.complete(stale_req_a)
  } catch {
    StaleVolatileHandle(_) => stale_err = true
    _ => fail("expected StaleVolatileHandle")
  }
  assert_true(stale_err)

  let mut reuse_err = false
  try {
    let _ = p_a2.reserve("h1", ctx_a)
  } catch {
    NonceAlreadyReserved(_) => reuse_err = true
    _ => fail("expected NonceAlreadyReserved")
  }
  assert_true(reuse_err)

  let s_a2 = p_a2.recover_signer("h1", ctx_a)
  let restored_req_a = match s_a2.reconcile_after_crash() {
    ResumePending(r) => r
    _ => fail("expected ResumePending")
  }
  let out_a = s_a2.complete(restored_req_a)
  assert_false(out_a.idempotent_replay)
  assert_eq(s_a2.phase(), Spent)

  // Bob: crash AFTER durable share write (discard volatile handle completely).
  let orig_b = s_b.complete(s_b.begin(pkg_b))
  assert_false(orig_b.idempotent_replay)
  let snap_b = p_b.export_journal()
  let p_b2 = SessionProvider::restore_from_journal(creds_b, snap_b, store_b)
  let s_b2 = p_b2.recover_signer("b1", ctx_b)
  let entry_b_before = p_b2.entry_snapshot(n_b).unwrap()
  let rec_b = s_b2.finish_or_recover_share()
  assert_true(rec_b.idempotent_replay)
  assert_eq(rec_b.receipt, orig_b.receipt)
  assert_eq(p_b2.entry_snapshot(n_b).unwrap(), entry_b_before)

  // Both recovered shares aggregate into a valid RFC 8032 Ed25519 signature!
  assert_eq(coord.receive_share(out_a.receipt), Accepted)
  assert_eq(coord.receive_share(rec_b.receipt), Accepted)
  let sig = coord.try_finalize()
  sig.verify()
  p_a2.verify_invariants()
  p_b2.verify_invariants()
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
  let dealt = deal_threshold_keys(
    seed32("concurrent-sessions-dealer"),
    2,
    "coord-main",
    ["carol", "alice", "bob"],
    1L,
  )
  let hub = SessionHub::new(dealt.coordinator_credentials(), ceiling)
  let msg_a = sha256_utf8("release-artifact-alpha")
  let msg_b = sha256_utf8("release-artifact-beta")

  let coord_a = hub.open_session(
    profile,
    "sess-alpha",
    1,
    msg_a,
    dealt.group_keys(),
  )
  let coord_b = hub.open_session(
    profile,
    "sess-beta",
    1,
    msg_b,
    dealt.group_keys(),
  )
  assert_eq(hub.session_count(), 2)
  assert_eq(coord_a.roster(), ["alice", "bob", "carol"])

  let creds_a = dealt.credentials_for("alice")
  let creds_b = dealt.credentials_for("bob")
  let creds_c = dealt.credentials_for("carol")
  let na_a = make_nonce(creds_a.key_id(), 1L, "a1")
  let na_b = make_nonce(creds_a.key_id(), 1L, "a2")
  let nb_a = make_nonce(creds_b.key_id(), 1L, "b1")
  let nb_b = make_nonce(creds_b.key_id(), 1L, "b2")
  let nc_a = make_nonce(creds_c.key_id(), 1L, "c1")
  let nc_b = make_nonce(creds_c.key_id(), 1L, "c2")

  let store_a = DurableJournalStore::new()
  let store_b = DurableJournalStore::new()
  let store_c = DurableJournalStore::new()
  let prov_alice = SessionProvider::new(
    creds_a,
    [("sess-a", na_a), ("sess-a-recover", na_a), ("sess-b", na_b)],
    [dealt.policy_for("alice")],
    ceiling,
    store_a,
  )
  let prov_bob = SessionProvider::new(
    creds_b,
    [("sess-a", nb_a), ("sess-b", nb_b), ("sess-b-recover", nb_b)],
    [dealt.policy_for("bob")],
    ceiling,
    store_b,
  )
  let prov_carol = SessionProvider::new(
    creds_c,
    [("sess-a", nc_a), ("sess-b", nc_b)],
    [dealt.policy_for("carol")],
    ceiling,
    store_c,
  )

  let ctx_a_alice = coord_a.signer_context("alice")
  let ctx_b_bob = coord_b.signer_context("bob")

  let alice_a = prov_alice.reserve("sess-a", ctx_a_alice)
  let alice_b = prov_alice.reserve("sess-b", coord_b.signer_context("alice"))
  let bob_a = prov_bob.reserve("sess-a", coord_a.signer_context("bob"))
  let bob_b = prov_bob.reserve("sess-b", ctx_b_bob)
  let carol_a = prov_carol.reserve("sess-a", coord_a.signer_context("carol"))
  let carol_b = prov_carol.reserve("sess-b", coord_b.signer_context("carol"))

  let cmt_a_alice = alice_a.publish()
  let cmt_b_alice = alice_b.publish()
  let cmt_a_bob = bob_a.publish()
  let cmt_b_bob = bob_b.publish()
  let cmt_a_carol = carol_a.publish()
  let cmt_b_carol = carol_b.publish()

  assert_eq(hub.deliver_commitment("sess-alpha", 1, cmt_a_alice), Accepted)
  assert_eq(
    hub.deliver_commitment("sess-alpha", 1, cmt_a_alice),
    DuplicateIgnored,
  )
  assert_eq(hub.deliver_commitment("sess-beta", 1, cmt_b_alice), Accepted)

  // Cross-session commitment rejected.
  let mut cross_cmt_err = false
  try {
    let _ = hub.deliver_commitment("sess-alpha", 1, cmt_b_bob)
  } catch {
    WrongSession(_) => cross_cmt_err = true
    _ => fail("expected WrongSession")
  }
  assert_true(cross_cmt_err)

  // Genuine equivocating commitment signed by Alice's real key rejected with ConflictingCommitment!
  let equiv_r = point_base_mult_bytes(
    scalar_reduce64(sha512(seed32("alice-equivocation-nonce"))),
  )
  let equiv_binding : StepBinding = {
    ..cmt_a_alice.binding,
    commitment: format_commitment_point(equiv_r),
  }
  let equiv_sig = ed25519_sign(
    creds_a.identity_seed,
    canonical_commitment_auth_bytes(
      cmt_a_alice.profile_name,
      cmt_a_alice.message_digest,
      equiv_binding,
      equiv_r,
    ),
  )
  let mut equiv_err = false
  try {
    let _ = hub.deliver_commitment("sess-alpha", 1, {
      ..cmt_a_alice,
      binding: equiv_binding,
      commitment_point: equiv_r,
      transport_signature: equiv_sig,
    })
  } catch {
    ConflictingCommitment(_) => equiv_err = true
    _ => fail("expected ConflictingCommitment")
  }
  assert_true(equiv_err)

  assert_eq(hub.deliver_commitment("sess-alpha", 1, cmt_a_bob), Accepted)
  assert_eq(hub.deliver_commitment("sess-beta", 1, cmt_b_bob), Accepted)
  assert_eq(hub.deliver_commitment("sess-beta", 1, cmt_b_carol), Accepted)

  // Carol drops out of Session A in Round 1.
  assert_eq(
    hub.record_dropout("sess-alpha", 1, "carol", "link_down"),
    CollectingCommitments,
  )
  let mut dropped_cmt_err = false
  try {
    let _ = hub.deliver_commitment("sess-alpha", 1, cmt_a_carol)
  } catch {
    ParticipantDropped(_) => dropped_cmt_err = true
    _ => fail("expected ParticipantDropped")
  }
  assert_true(dropped_cmt_err)

  // Lock Round 2 on both sessions (AllowThresholdSubset locks 2-of-3 active set [alice, bob]).
  let pkgs_a = hub.begin_round2("sess-alpha", 1)
  let pkgs_b = hub.begin_round2("sess-beta", 1)
  assert_eq(pkgs_a.length(), 2)
  assert_eq(pkgs_b.length(), 2)

  let pkg_a_alice = find_pkg(pkgs_a, "alice")
  let pkg_a_bob = find_pkg(pkgs_a, "bob")
  let pkg_b_alice = find_pkg(pkgs_b, "alice")
  let pkg_b_bob = find_pkg(pkgs_b, "bob")

  // Cross-session Round 2 packages rejected on both signers.
  let mut cross_pkg_a = false
  try {
    let _ = alice_a.begin(pkg_b_alice)
  } catch {
    WrongSession(_) => cross_pkg_a = true
    _ => fail("expected WrongSession")
  }
  assert_true(cross_pkg_a)

  let mut cross_pkg_b = false
  try {
    let _ = bob_b.begin(pkg_a_bob)
  } catch {
    WrongSession(_) => cross_pkg_b = true
    _ => fail("expected WrongSession")
  }
  assert_true(cross_pkg_b)

  // Alice crashes BEFORE durable share write in Session A while finishing Session B.
  let _ = alice_a.begin(pkg_a_alice)
  prov_alice.mark_uncertain_dispatch(na_a, "worker_restarted_pre_commit")
  let share_b_alice = alice_b.complete(alice_b.begin(pkg_b_alice)).receipt

  let prov_alice_rec = SessionProvider::restore_from_journal(
    creds_a,
    prov_alice.export_journal(),
    store_a,
  )
  let out_a_alice = prov_alice_rec
    .recover_signer("sess-a-recover", ctx_a_alice)
    .finish_or_recover_share()
  assert_false(out_a_alice.idempotent_replay)

  // Bob crashes AFTER durable share write in Session B.
  let orig_b_bob = bob_b.complete(bob_b.begin(pkg_b_bob)).receipt
  let share_a_bob = bob_a.complete(bob_a.begin(pkg_a_bob)).receipt
  let prov_bob_rec = SessionProvider::restore_from_journal(
    creds_b,
    prov_bob.export_journal(),
    store_b,
  )
  let out_b_bob = prov_bob_rec
    .recover_signer("sess-b-recover", ctx_b_bob)
    .finish_or_recover_share()
  assert_true(out_b_bob.idempotent_replay)
  assert_eq(out_b_bob.receipt, orig_b_bob)

  // Standby participant Carol drops out of Session B in Round 2 -> Session B remains healthy!
  assert_eq(
    hub.record_dropout("sess-beta", 1, "carol", "standby_offline"),
    CollectingShares,
  )

  // Crash & recover the SessionHub mid-Round-3!
  assert_eq(hub.deliver_share("sess-alpha", 1, out_a_alice.receipt), Accepted)
  let hub2 = SessionHub::restore_from_snapshot(
    dealt.coordinator_credentials(),
    hub.export_snapshot(),
  )

  // Cross-session share rejected on recovered hub.
  let mut cross_share_err = false
  try {
    let _ = hub2.deliver_share("sess-alpha", 1, share_b_alice)
  } catch {
    WrongSession(_) => cross_share_err = true
    _ => fail("expected WrongSession")
  }
  assert_true(cross_share_err)

  assert_eq(
    hub2.deliver_share("sess-alpha", 1, out_a_alice.receipt),
    DuplicateIgnored,
  )
  assert_eq(hub2.deliver_share("sess-alpha", 1, share_a_bob), Accepted)
  let sig_a = hub2.try_finalize("sess-alpha", 1)
  assert_eq(hub2.deliver_share("sess-alpha", 1, share_a_bob), DuplicateIgnored)

  assert_eq(hub2.deliver_share("sess-beta", 1, share_b_alice), Accepted)
  assert_eq(hub2.deliver_share("sess-beta", 1, out_b_bob.receipt), Accepted)
  let sig_b = hub2.try_finalize("sess-beta", 1)

  // Both completed sessions produce distinct, genuine RFC 8032 Ed25519 signatures!
  sig_a.verify()
  sig_b.verify()
  assert_not_eq(sig_a.signature_bytes, sig_b.signature_bytes)
  assert_eq(sig_a.participating_signers, ["alice", "bob"])
  assert_eq(sig_b.participating_signers, ["alice", "bob"])
  prov_alice_rec.verify_invariants()
  prov_bob_rec.verify_invariants()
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
  let dealt = deal_threshold_keys(
    seed32("strict-retry-dealer"),
    2,
    "coord-1",
    ["alice", "bob", "carol"],
    1L,
  )
  let msg = sha256_utf8("strict-frost-tx")
  let coord1 = CoordinatorSession::new(
    dealt.coordinator_credentials(),
    strict_profile,
    "sess-strict",
    1,
    msg,
    dealt.group_keys(),
  )
  let creds_a = dealt.credentials_for("alice")
  let creds_b = dealt.credentials_for("bob")
  let creds_c = dealt.credentials_for("carol")

  let prov_a = SessionProvider::new(
    creds_a,
    [
      ("a-att1", make_nonce(creds_a.key_id(), 1L, "aa1")),
      ("a-att2", make_nonce(creds_a.key_id(), 1L, "aa2")),
    ],
    [dealt.policy_for("alice")],
    ceiling,
    DurableJournalStore::new(),
  )
  let prov_b = SessionProvider::new(
    creds_b,
    [
      ("b-att1", make_nonce(creds_b.key_id(), 1L, "bb1")),
      ("b-att2", make_nonce(creds_b.key_id(), 1L, "bb2")),
    ],
    [dealt.policy_for("bob")],
    ceiling,
    DurableJournalStore::new(),
  )
  let prov_c = SessionProvider::new(
    creds_c,
    [("c-att1", make_nonce(creds_c.key_id(), 1L, "cc1"))],
    [dealt.policy_for("carol")],
    ceiling,
    DurableJournalStore::new(),
  )

  let a1 = prov_a.reserve("a-att1", coord1.signer_context("alice"))
  let b1 = prov_b.reserve("b-att1", coord1.signer_context("bob"))
  let c1 = prov_c.reserve("c-att1", coord1.signer_context("carol"))
  assert_eq(coord1.receive_commitment(a1.publish()), Accepted)
  assert_eq(coord1.receive_commitment(b1.publish()), Accepted)
  assert_eq(coord1.receive_commitment(c1.publish()), Accepted)
  let pkgs1 = coord1.begin_round2()
  let delayed_pkg_att1_alice = find_pkg(pkgs1, "alice")

  let _ = a1.begin(delayed_pkg_att1_alice)
  assert_eq(
    coord1.record_dropout("carol", "crashed_in_round2"),
    Aborted(Round2ParticipantDropout("carol")),
  )

  // Retry Attempt 2 excluding dropped Carol; Attempt 1 nonce remains unavailable!
  let coord2 = coord1.next_attempt(true)
  assert_eq(coord2.attempt_id(), 2)
  assert_eq(coord2.roster(), ["alice", "bob"])

  let mut reuse_att1 = false
  try {
    let _ = prov_a.reserve("a-att1", coord2.signer_context("alice"))
  } catch {
    NonceAlreadyReserved(_) => reuse_att1 = true
    _ => fail("expected NonceAlreadyReserved")
  }
  assert_true(reuse_att1)

  let a2 = prov_a.reserve("a-att2", coord2.signer_context("alice"))
  let b2 = prov_b.reserve("b-att2", coord2.signer_context("bob"))
  assert_eq(coord2.receive_commitment(a2.publish()), Accepted)
  assert_eq(coord2.receive_commitment(b2.publish()), Accepted)
  let pkgs2 = coord2.begin_round2()

  // Delayed valid-shaped Attempt 1 package rejected on Attempt 2 (`sign.bind`).
  let mut stale_att_err = false
  try {
    let _ = a2.begin(delayed_pkg_att1_alice)
  } catch {
    StaleAttempt(_) => stale_att_err = true
    _ => fail("expected StaleAttempt")
  }
  assert_true(stale_att_err)
  assert_eq(a2.phase(), Committed)

  assert_eq(
    coord2.receive_share(
      a2.complete(a2.begin(find_pkg(pkgs2, "alice"))).receipt,
    ),
    Accepted,
  )
  assert_eq(
    coord2.receive_share(b2.complete(b2.begin(find_pkg(pkgs2, "bob"))).receipt),
    Accepted,
  )
  let sig2 = coord2.try_finalize()
  sig2.verify()
  assert_eq(sig2.attempt_id, 2)

  // Dropout below threshold in Round 1 cleanly aborts with InsufficientParticipants.
  let coord3 = CoordinatorSession::new(
    dealt.coordinator_credentials(),
    strict_profile,
    "sess-abort",
    1,
    msg,
    dealt.group_keys(),
  )
  assert_eq(coord3.record_dropout("carol", "offline"), CollectingCommitments)
  assert_eq(
    coord3.record_dropout("bob", "offline"),
    Aborted(InsufficientParticipants),
  )
}

///|
test "policy revocation, resource ceilings, pre-begin recovery, and snapshot tamper detection" {
  let ceiling : @ct.ResourceCeiling = {
    max_items: 2,
    max_bytes: 2048,
    max_depth: 8,
    max_snapshots: 2,
    max_work_units: 12L,
    max_gas: 1000L,
  }
  let profile = ThresholdProfile::frost_ed25519(
    "frost-tight",
    2,
    2,
    AllowThresholdSubset,
    ceiling,
  )
  let dealt = deal_threshold_keys(
    seed32("tight-dealer"),
    2,
    "coord-1",
    ["alice", "bob"],
    1L,
  )
  let msg = sha256_utf8("tight-msg")
  let coord = CoordinatorSession::new(
    dealt.coordinator_credentials(),
    profile,
    "s-tight",
    1,
    msg,
    dealt.group_keys(),
  )
  let creds_a = dealt.credentials_for("alice")
  let creds_b = dealt.credentials_for("bob")
  let ctx_a = coord.signer_context("alice")

  // Revoked key rejected at reserve.
  let revoked_pol : @ct.KeyPolicy = {
    ..dealt.policy_for("alice"),
    revoked: true,
  }
  let p_rev = SessionProvider::new(
    creds_a,
    [("r", make_nonce(creds_a.key_id(), 1L, "r1"))],
    [revoked_pol],
    ceiling,
    DurableJournalStore::new(),
  )
  let mut rev_err = false
  try {
    let _ = p_rev.reserve("r", ctx_a)
  } catch {
    RevokedKey(_) as e => {
      assert_eq(e.error_code(), @ct.ProtocolErrorCode::RevokedKey)
      rev_err = true
    }
    _ => fail("expected RevokedKey")
  }
  assert_true(rev_err)

  // Crash recovery in Reserved & Committed + mid-flight key revocation between begin and complete.
  let store_a = DurableJournalStore::new()
  let p_a0 = SessionProvider::new(
    creds_a,
    [
      ("a0", make_nonce(creds_a.key_id(), 1L, "m1")),
      ("a1", make_nonce(creds_a.key_id(), 1L, "m2")),
      ("a2", make_nonce(creds_a.key_id(), 1L, "m3")),
    ],
    [dealt.policy_for("alice")],
    ceiling,
    store_a,
  )
  let s_a0 = p_a0.reserve("a0", ctx_a)
  let cmt_expected = s_a0.commitment()
  let p_a1 = SessionProvider::restore_from_journal(
    creds_a,
    p_a0.export_journal(),
    store_a,
  )
  let s_a1 = p_a1.recover_signer("a0", ctx_a)
  assert_eq(s_a1.reconcile_after_crash(), NeedsPublish(cmt_expected))
  let cmt_a = s_a1.publish()

  let p_a2 = SessionProvider::restore_from_journal(
    creds_a,
    p_a1.export_journal(),
    store_a,
  )
  let s_a2 = p_a2.recover_signer("a0", ctx_a)
  assert_eq(s_a2.reconcile_after_crash(), AwaitingPackage(cmt_expected))

  let p_b = SessionProvider::new(
    creds_b,
    [("b0", make_nonce(creds_b.key_id(), 1L, "b1"))],
    [dealt.policy_for("bob")],
    ceiling,
    DurableJournalStore::new(),
  )
  let s_b = p_b.reserve("b0", coord.signer_context("bob"))
  assert_eq(coord.receive_commitment(cmt_a), Accepted)
  assert_eq(coord.receive_commitment(s_b.publish()), Accepted)
  let pkgs = coord.begin_round2()

  // Mid-flight revocation blocks complete() while preserving Pending state.
  let req_a = s_a2.begin(find_pkg(pkgs, "alice"))
  p_a2.revoke_key(creds_a.key_id(), 1L)
  let mut mid_rev_err = false
  try {
    let _ = s_a2.complete(req_a)
  } catch {
    RevokedKey(_) => mid_rev_err = true
    _ => fail("expected RevokedKey on mid-flight complete")
  }
  assert_true(mid_rev_err)
  assert_eq(s_a2.phase(), Pending)

  // max_items = 2 blocks 3rd reservation & max_snapshots = 2 blocks 3rd export_journal.
  let p_lim = SessionProvider::new(
    creds_a,
    [
      ("a0", make_nonce(creds_a.key_id(), 1L, "l1")),
      ("a1", make_nonce(creds_a.key_id(), 1L, "l2")),
      ("a2", make_nonce(creds_a.key_id(), 1L, "l3")),
    ],
    [dealt.policy_for("alice")],
    ceiling,
    DurableJournalStore::new(),
  )
  let _ = p_lim.reserve("a0", ctx_a)
  let _ = p_lim.reserve("a1", ctx_a)
  let mut items_err = false
  try {
    let _ = p_lim.reserve("a2", ctx_a)
  } catch {
    ResourceLimitExceeded(_) => items_err = true
    _ => fail("expected ResourceLimitExceeded on max_items")
  }
  assert_true(items_err)
  let snap1 = p_lim.export_journal()
  let snap2 = p_lim.export_journal()
  assert_eq(snap1.digest(), snap2.digest())
  let mut snap_err = false
  try {
    let _ = p_lim.export_journal()
  } catch {
    ResourceLimitExceeded(_) => snap_err = true
    _ => fail("expected ResourceLimitExceeded on max_snapshots")
  }
  assert_true(snap_err)

  // Tampered JournalSnapshot checksum rejected on restore.
  let mut bad_chk = false
  try {
    let _ = SessionProvider::restore_from_journal(
      creds_a,
      { ..snap1, checksum: sha256_utf8("tampered"), },
      DurableJournalStore::new(),
    )
  } catch {
    CorruptedJournal(_) => bad_chk = true
    _ => fail("expected CorruptedJournal on checksum tamper")
  }
  assert_true(bad_chk)

  // Tampered CoordinatorSnapshot signature rejected on restore.
  let coord_ok = CoordinatorSession::new(
    dealt.coordinator_credentials(),
    profile,
    "s-ok",
    1,
    msg,
    dealt.group_keys(),
  )
  let pa_ok = SessionProvider::new(
    creds_a,
    [("a", make_nonce(creds_a.key_id(), 1L, "ok1"))],
    [dealt.policy_for("alice")],
    ceiling,
    DurableJournalStore::new(),
  )
  let pb_ok = SessionProvider::new(
    creds_b,
    [("b", make_nonce(creds_b.key_id(), 1L, "ok2"))],
    [dealt.policy_for("bob")],
    ceiling,
    DurableJournalStore::new(),
  )
  let sa_ok = pa_ok.reserve("a", coord_ok.signer_context("alice"))
  let sb_ok = pb_ok.reserve("b", coord_ok.signer_context("bob"))
  assert_eq(coord_ok.receive_commitment(sa_ok.publish()), Accepted)
  assert_eq(coord_ok.receive_commitment(sb_ok.publish()), Accepted)
  let pkgs_ok = coord_ok.begin_round2()
  assert_eq(
    coord_ok.receive_share(
      sa_ok.complete(sa_ok.begin(find_pkg(pkgs_ok, "alice"))).receipt,
    ),
    Accepted,
  )
  assert_eq(
    coord_ok.receive_share(
      sb_ok.complete(sb_ok.begin(find_pkg(pkgs_ok, "bob"))).receipt,
    ),
    Accepted,
  )
  let sig_ok = coord_ok.try_finalize()
  let csnap = coord_ok.export_snapshot()
  let mut bad_csnap = false
  try {
    let _ = CoordinatorSession::restore_from_snapshot(
      dealt.coordinator_credentials(),
      {
        ..csnap,
        phase: Completed({
          ..sig_ok,
          signature_bytes: flip_bit(sig_ok.signature_bytes, 35, 1),
        }),
      },
    )
  } catch {
    InvalidShareSignature(_) | AuthenticationFailed(_) | CorruptedJournal(_) =>
      bad_csnap = true
    _ => fail("expected error on tampered CoordinatorSnapshot signature")
  }
  assert_true(bad_csnap)
}
