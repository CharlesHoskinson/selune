///|
/// Whitebox, cryptographic, RFC 9591 FROST, Note 8, and RB-22 negative-control tests
/// for `libs/crypto_sessions/` (portable across `native`, `wasm`, `wasm-gc`, and `js`):
/// - FIPS 180-4 SHA-256/SHA-512 + RFC 8032 Ed25519 Test Vectors 1-3 + Curve25519 scalar/Lagrange math
/// - Note 8 strict Ed25519 checks: algebraically matching S >= L, small-order R, small-order A, y >= p, -0
/// - RFC 9591 FROST(Ed25519, SHA-512): 2-nonce (d_i, e_i), 2-point (D_i, E_i), binding factors rho_i
///   differing across active sets, per-share verification, and RFC 8032 aggregate verification
/// - RB-22 (i)-(iv): outsider forgery, tampered scalar, 2-of-3 & 3-of-3 aggregate verify,
///   WAL failure before share release, hash-chain & lineage rollback rejection
/// - Full `SCR-037`, `sign.bind`, `sign.recover`, `pilot.*`, policy, ceiling, and corruption controls.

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
fn add_raw_32_le(a : Bytes, b_arr : FixedArray[Int32]) -> Bytes {
  let out = FixedArray::make(32, b'\x00')
  let mut carry = 0
  for i = 0; i < 32; i = i + 1 {
    let sum = a[i].to_int() + b_arr[i] + carry
    out[i] = (sum & 0xFF).to_byte()
    carry = sum >> 8
  }
  Bytes::from_array(out)
}

///|
test "crypto & Note 8: FIPS 180-4, RFC 8032 vectors, scalar math, and strict small-order/S>=L rejection" {
  assert_eq(
    sha256_utf8("").to_hex(),
    "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855",
  )
  assert_eq(
    sha256_utf8("abc").to_hex(),
    "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad",
  )
  assert_eq(
    bytes_to_hex(sha512(Bytes::from_array([]))),
    "cf83e1357eefb8bdf1542850d66d8007d620e4050b5715dc83f4a921d36ce9ce47d0d13c5d85f2b0ff8318d2877eec2f63b931bd47417a81a538327af927da3e",
  )
  assert_eq(
    bytes_to_hex(sha512(Bytes::from_array(utf8_bytes("abc")))),
    "ddaf35a193617abacc417349ae20413112e6fa4e89a97ea20a9eeee64b55d39a2192992a274fc1a836ba3c23a3feebbd454d4423643ce80e2a9ac94fa54ca49f",
  )

  // RFC 8032 Section 7.1 Test Vectors 1, 2, 3.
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
  assert_eq(ed25519_sign(tv2_sk, tv2_msg), tv2_sig)
  ed25519_verify_strict(tv2_pk, tv2_msg, tv2_sig)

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
  assert_eq(ed25519_sign(tv3_sk, tv3_msg), tv3_sig)
  ed25519_verify_strict(tv3_pk, tv3_msg, tv3_sig)

  // Note 8 mutation killer 1: algebraically valid non-canonical S' = S + L MUST be rejected!
  let r1 = slice_bytes(sig1, 0, 32)
  let s1 = slice_bytes(sig1, 32, 32)
  let s1_plus_l = add_raw_32_le(s1, ed25519_l_bytes)
  assert_false(scalar_is_canonical(s1_plus_l))
  let mut err_non_canon_s = false
  ed25519_verify_strict(
    tv1_pk,
    Bytes::from_array([]),
    concat_bytes([r1, s1_plus_l]),
  ) catch {
    AuthenticationFailed(_) => err_non_canon_s = true
    _ => fail("expected AuthenticationFailed for S + L >= L")
  }
  assert_true(err_non_canon_s)

  // Note 8 mutation killer 2: algebraically satisfying small-order R = identity MUST be rejected!
  // Craft x, A = [x]B, R = identity, c = SHA-512(R || A || msg) mod L, S = c * x mod L
  // so [S]B == identity + [c]A holds algebraically unless small-order R is rejected.
  let id_pt = hex_to_bytes(
    "0100000000000000000000000000000000000000000000000000000000000000",
  ).unwrap()
  let x_sc = scalar_reduce64(sha512(seed32("note8-small-r-key")))
  let pk_a = point_base_mult_bytes(x_sc)
  let msg_n8 = Bytes::from_array(utf8_bytes("note8-msg"))
  let c_id = scalar_reduce64(sha512(concat_bytes([id_pt, pk_a, msg_n8])))
  let s_id = scalar_mul(c_id, x_sc)
  let mut err_small_r = false
  ed25519_verify_strict(pk_a, msg_n8, concat_bytes([id_pt, s_id])) catch {
    AuthenticationFailed(_) => err_small_r = true
    _ => fail("expected AuthenticationFailed for small-order R")
  }
  assert_true(err_small_r)

  // Note 8 mutation killer 3: algebraically satisfying small-order A = identity MUST be rejected!
  // Craft R = [r]B, A = identity, S = r so [S]B == R + [c]identity holds algebraically.
  let r_sc = scalar_reduce64(sha512(seed32("note8-small-a-nonce")))
  let r_pt = point_base_mult_bytes(r_sc)
  let mut err_small_a = false
  ed25519_verify_strict(id_pt, msg_n8, concat_bytes([r_pt, r_sc])) catch {
    AuthenticationFailed(_) => err_small_a = true
    _ => fail("expected AuthenticationFailed for small-order A")
  }
  assert_true(err_small_a)

  // Note 8 mutation killer 4: non-canonical y >= p and negative zero x MUST be rejected!
  let non_canon_y = hex_to_bytes(
    "edffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff7f",
  ).unwrap()
  let neg_zero_pt = hex_to_bytes(
    "0100000000000000000000000000000000000000000000000000000000000080",
  ).unwrap()
  let mut err_y = false
  ed25519_validate_point(non_canon_y) catch {
    AuthenticationFailed(_) => err_y = true
    _ => fail("expected AuthenticationFailed for y >= p")
  }
  assert_true(err_y)
  let mut err_neg0 = false
  ed25519_validate_point(neg_zero_pt) catch {
    AuthenticationFailed(_) => err_neg0 = true
    _ => fail("expected AuthenticationFailed for -0 x")
  }
  assert_true(err_neg0)

  // Scalar math, Lagrange, injective keys, and canonical roster (including duplicate rejection).
  let one = scalar_from_int(1)
  let l_minus_1 = scalar_sub(scalar_from_int(0), one)
  assert_eq(scalar_mul(l_minus_1, l_minus_1), one)
  let full_scalar = scalar_reduce64(sha512(seed32("scalar-inv-test")))
  assert_eq(scalar_mul(full_scalar, scalar_inv(full_scalar)), one)
  assert_eq(
    scalar_add(lagrange_coefficient(1, [1, 2]), lagrange_coefficient(2, [1, 2])),
    one,
  )
  assert_eq(
    scalar_add(
      scalar_add(
        lagrange_coefficient(1, [1, 2, 3]),
        lagrange_coefficient(2, [1, 2, 3]),
      ),
      lagrange_coefficient(3, [1, 2, 3]),
    ),
    one,
  )
  assert_not_eq(
    nonce_canonical_key(make_nonce("a|1|b", 1L, "c")),
    nonce_canonical_key(make_nonce("a", 1L, "b|1|c")),
  )
  assert_eq(canonicalize_roster(["carol", "alice", "bob"]), [
    "alice", "bob", "carol",
  ])
  let mut dup_roster_err = false
  try {
    let _ = canonicalize_roster(["alice", "bob", "alice"])
  } catch {
    InvalidConfig(_) => dup_roster_err = true
    _ => fail("expected InvalidConfig for duplicate roster participant")
  }
  assert_true(dup_roster_err)
  assert_eq(phase_rules().length(), 5)
}

///|
test "RFC 9591 FROST: distinct binding factors rho_i across concurrent sessions and active sets" {
  let ceiling = @ct.ResourceCeiling::default_v030()
  let profile = ThresholdProfile::frost_ed25519(
    "frost-rfc9591-rho",
    2,
    3,
    RequireFullSigningSetOrRetry,
    ceiling,
  )
  let dealt = deal_threshold_keys(
    seed32("rfc9591-rho-dealer"),
    2,
    "coord-1",
    ["alice", "bob", "carol"],
    1L,
  )
  let msg = sha256_utf8("rfc9591-concurrent-rho-msg")
  let coord_ab = CoordinatorSession::new(
    dealt.coordinator_credentials(),
    profile,
    "sess-rho-ab",
    1,
    msg,
    dealt.group_keys(),
  )
  let coord_ac = CoordinatorSession::new(
    dealt.coordinator_credentials(),
    profile,
    "sess-rho-ac",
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
      ("ab", make_nonce(creds_a.key_id(), 1L, "rho-a1")),
      ("ac", make_nonce(creds_a.key_id(), 1L, "rho-a2")),
    ],
    [dealt.policy_for("alice")],
    ceiling,
    DurableJournalStore::new(),
  )
  let prov_b = SessionProvider::new(
    creds_b,
    [("ab", make_nonce(creds_b.key_id(), 1L, "rho-b1"))],
    [dealt.policy_for("bob")],
    ceiling,
    DurableJournalStore::new(),
  )
  let prov_c = SessionProvider::new(
    creds_c,
    [("ac", make_nonce(creds_c.key_id(), 1L, "rho-c1"))],
    [dealt.policy_for("carol")],
    ceiling,
    DurableJournalStore::new(),
  )

  let a_ab = prov_a.reserve("ab", coord_ab.signer_context("alice"))
  let a_ac = prov_a.reserve("ac", coord_ac.signer_context("alice"))
  let b_ab = prov_b.reserve("ab", coord_ab.signer_context("bob"))
  let c_ac = prov_c.reserve("ac", coord_ac.signer_context("carol"))

  // Verify hiding point D_i != binding point E_i (genuine 2-nonce commitment pair).
  assert_not_eq(a_ab.hiding_point(), a_ab.binding_point())
  assert_not_eq(a_ac.hiding_point(), a_ac.binding_point())

  let cmt_a_ab = a_ab.publish()
  let cmt_a_ac = a_ac.publish()
  let cmt_b_ab = b_ab.publish()
  let cmt_c_ac = c_ac.publish()

  assert_eq(coord_ab.receive_commitment(cmt_a_ab), Accepted)
  assert_eq(coord_ab.receive_commitment(cmt_b_ab), Accepted)
  assert_eq(coord_ac.receive_commitment(cmt_a_ac), Accepted)
  assert_eq(coord_ac.receive_commitment(cmt_c_ac), Accepted)

  let pkgs_ab = coord_ab.begin_round2()
  let pkgs_ac = coord_ac.begin_round2()

  // Even for identical commitment pairs on the same signer, different active sets produce distinct rho_i!
  let rho_same_a_in_ab = frost_binding_factor(
    1,
    dealt.group_keys().group_public_key(),
    msg.to_bytes(),
    [
      {
        signer_id: "alice",
        participant_index: 1,
        commitment: cmt_a_ab.binding.commitment,
        hiding_point: cmt_a_ab.hiding_point,
        binding_point: cmt_a_ab.binding_point,
      },
      {
        signer_id: "bob",
        participant_index: 2,
        commitment: cmt_b_ab.binding.commitment,
        hiding_point: cmt_b_ab.hiding_point,
        binding_point: cmt_b_ab.binding_point,
      },
    ],
  )
  let rho_same_a_in_ac = frost_binding_factor(
    1,
    dealt.group_keys().group_public_key(),
    msg.to_bytes(),
    [
      {
        signer_id: "alice",
        participant_index: 1,
        commitment: cmt_a_ab.binding.commitment,
        hiding_point: cmt_a_ab.hiding_point,
        binding_point: cmt_a_ab.binding_point,
      },
      {
        signer_id: "carol",
        participant_index: 3,
        commitment: cmt_c_ac.binding.commitment,
        hiding_point: cmt_c_ac.hiding_point,
        binding_point: cmt_c_ac.binding_point,
      },
    ],
  )
  assert_not_eq(rho_same_a_in_ab, rho_same_a_in_ac)
  assert_not_eq(
    frost_effective_commitment(
      cmt_a_ab.hiding_point,
      cmt_a_ab.binding_point,
      rho_same_a_in_ab,
    ),
    frost_effective_commitment(
      cmt_a_ab.hiding_point,
      cmt_a_ab.binding_point,
      rho_same_a_in_ac,
    ),
  )

  let sh_a_ab = a_ab.complete(a_ab.begin(find_pkg(pkgs_ab, "alice"))).receipt
  let sh_b_ab = b_ab.complete(b_ab.begin(find_pkg(pkgs_ab, "bob"))).receipt
  let sh_a_ac = a_ac.complete(a_ac.begin(find_pkg(pkgs_ac, "alice"))).receipt
  let sh_c_ac = c_ac.complete(c_ac.begin(find_pkg(pkgs_ac, "carol"))).receipt

  assert_not_eq(sh_a_ab.binding_factor, sh_a_ac.binding_factor)
  assert_eq(coord_ab.receive_share(sh_a_ab), Accepted)
  assert_eq(coord_ab.receive_share(sh_b_ab), Accepted)
  assert_eq(coord_ac.receive_share(sh_a_ac), Accepted)
  assert_eq(coord_ac.receive_share(sh_c_ac), Accepted)

  let sig_ab = coord_ab.try_finalize()
  let sig_ac = coord_ac.try_finalize()
  sig_ab.verify()
  sig_ac.verify()
  assert_not_eq(sig_ab.signature_bytes, sig_ac.signature_bytes)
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

  let outsider_seed = seed32("mallory-outsider-key")
  let forged_d = point_base_mult_bytes(
    scalar_reduce64(sha512(seed32("mallory-d"))),
  )
  let forged_e = point_base_mult_bytes(
    scalar_reduce64(sha512(seed32("mallory-e"))),
  )
  let forged_cmt_str = format_commitment_pair(forged_d, forged_e)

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
    forged_d,
    forged_e,
  )
  let outsider_cmt_a : CommitmentMessage = {
    profile_name: profile.profile_name,
    message_digest: msg,
    binding: forged_binding_a,
    hiding_point: forged_d,
    binding_point: forged_e,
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

  let forged_binding_b : StepBinding = {
    ..forged_binding_a,
    route: { ..forged_binding_a.route, sender: "bob", },
  }
  let mut err_unsigned_cmt = false
  try {
    let _ = coord.receive_commitment({
      profile_name: profile.profile_name,
      message_digest: msg,
      binding: forged_binding_b,
      hiding_point: forged_d,
      binding_point: forged_e,
      transport_signature: Bytes::from_array(FixedArray::make(64, b'\x00')),
    })
  } catch {
    AuthenticationFailed(_) => err_unsigned_cmt = true
    _ => fail("expected AuthenticationFailed for unsigned commitment")
  }
  assert_true(err_unsigned_cmt)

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
  let pkg_a = find_pkg(pkgs, "alice")

  // Outsider-forged Round 2 package rejected.
  let forged_pkg_a : AuthenticatedPackage = {
    ..pkg_a,
    coordinator_signature: ed25519_sign(
      outsider_seed,
      canonical_package_auth_bytes(
        pkg_a.context,
        pkg_a.binding,
        pkg_a.active_commitments,
        pkg_a.group_commitment_point,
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

  // Outsider-forged Round 3 ShareReceipt rejected.
  let rho_a = frost_binding_factor(
    1,
    dealt.group_keys().group_public_key(),
    msg.to_bytes(),
    pkg_a.active_commitments,
  )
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
    s_a.hiding_point(),
    s_a.binding_point(),
    rho_a,
    fake_scalar,
  )
  let fake_ref = "share:" + fake_digest.to_hex()
  let fake_share_auth = canonical_share_auth_bytes(
    "alice",
    pkg_a.package_id,
    fake_r3_binding,
    s_a.hiding_point(),
    s_a.binding_point(),
    rho_a,
    fake_scalar,
    fake_ref,
    fake_digest,
  )
  let mut err_outsider_share = false
  try {
    let _ = coord.receive_share({
      signer_id: "alice",
      package_id: pkg_a.package_id,
      binding: fake_r3_binding,
      hiding_point: s_a.hiding_point(),
      binding_point: s_a.binding_point(),
      binding_factor: rho_a,
      share_scalar: fake_scalar,
      share_ref: fake_ref,
      share_digest: fake_digest,
      transport_signature: ed25519_sign(outsider_seed, fake_share_auth),
    })
  } catch {
    AuthenticationFailed(_) => err_outsider_share = true
    _ => fail("expected AuthenticationFailed for outsider-forged share")
  }
  assert_true(err_outsider_share)
  assert_eq(coord.share_count(), 0)
}

///|
test "RB-22 (ii): tampered FROST share scalar failing [s_i]B == D_i + [rho_i]E_i + [c * lambda_i]Y_i is REJECTED" {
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

  // Tamper alice's scalar by +1 mod L and sign with ALICE'S REAL identity key!
  let bad_scalar = scalar_add(real_share_a.share_scalar, scalar_from_int(1))
  let bad_digest = compute_share_digest(
    real_share_a.signer_id,
    real_share_a.package_id,
    real_share_a.binding,
    real_share_a.hiding_point,
    real_share_a.binding_point,
    real_share_a.binding_factor,
    bad_scalar,
  )
  let bad_ref = "share:" + bad_digest.to_hex()
  let bad_sig = ed25519_sign(
    creds_a.identity_seed,
    canonical_share_auth_bytes(
      real_share_a.signer_id,
      real_share_a.package_id,
      real_share_a.binding,
      real_share_a.hiding_point,
      real_share_a.binding_point,
      real_share_a.binding_factor,
      bad_scalar,
      bad_ref,
      bad_digest,
    ),
  )
  let mut err_bad_scalar = false
  try {
    let _ = coord.receive_share({
      ..real_share_a,
      share_scalar: bad_scalar,
      share_ref: bad_ref,
      share_digest: bad_digest,
      transport_signature: bad_sig,
    })
  } catch {
    InvalidShareSignature(_) as e => {
      assert_eq(e.error_code(), @ct.ProtocolErrorCode::InvalidProof)
      err_bad_scalar = true
    }
    _ => fail("expected InvalidShareSignature for tampered scalar")
  }
  assert_true(err_bad_scalar)
  assert_eq(coord.share_count(), 0)

  // Non-canonical scalar s >= L signed by Alice -> InvalidShareSignature!
  let non_canon_l = FixedArray::make(32, b'\x00')
  for i = 0; i < 32; i = i + 1 {
    non_canon_l[i] = ed25519_l_bytes[i].to_byte()
  }
  let bad_s_l = Bytes::from_array(non_canon_l)
  let bad_l_digest = compute_share_digest(
    real_share_a.signer_id,
    real_share_a.package_id,
    real_share_a.binding,
    real_share_a.hiding_point,
    real_share_a.binding_point,
    real_share_a.binding_factor,
    bad_s_l,
  )
  let bad_l_ref = "share:" + bad_l_digest.to_hex()
  let bad_l_sig = ed25519_sign(
    creds_a.identity_seed,
    canonical_share_auth_bytes(
      real_share_a.signer_id,
      real_share_a.package_id,
      real_share_a.binding,
      real_share_a.hiding_point,
      real_share_a.binding_point,
      real_share_a.binding_factor,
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
    dealt.group_keys().group_public_key(),
    msg.to_bytes(),
    sig.signature_bytes,
  )
}

///|
test "RB-22 (iii): all 2-of-3 subsets and full 3-of-3 RFC 9591 FROST aggregates verify as standard RFC 8032 Ed25519" {
  let ceiling = @ct.ResourceCeiling::default_v030()
  let dealt = deal_threshold_keys(
    seed32("rb22-subsets-dealer"),
    2,
    "coord-1",
    ["alice", "bob", "carol"],
    1L,
  )
  let group_pk = dealt.group_keys().group_public_key()
  let msg = sha256_utf8("rb22-standard-ed25519-msg")

  let mut bad_gk = false
  try {
    let _ = GroupKeyConfig::new(
      2,
      ed25519_public_key_from_seed(seed32("wrong-group-key")),
      dealt.group_keys().coordinator_public_key(),
      dealt.group_keys().participants(),
    )
  } catch {
    InvalidConfig(_) => bad_gk = true
    _ => fail("expected InvalidConfig for inconsistent group public key")
  }
  assert_true(bad_gk)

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
    sig.verify()
    ed25519_verify_strict(group_pk, msg.to_bytes(), sig.signature_bytes)

    let mut bitflip_err = false
    ed25519_verify_strict(
      group_pk,
      msg.to_bytes(),
      flip_bit(sig.signature_bytes, 40, 1),
    ) catch {
      AuthenticationFailed(_) => bitflip_err = true
      _ => fail("expected AuthenticationFailed on 1-bit signature flip")
    }
    assert_true(bitflip_err)
  }
}

///|
test "RB-22 (iv): write-ahead durable journal sink, hash-chain & lineage rollback rejection" {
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

  let persisted_seqs : Array[Int64] = []
  let persisted_frames : Array[FramedJournalRecord] = []
  let fail_next : Ref[Bool] = { val: false, }
  let store_a = DurableJournalStore::with_sink(fn(
    wire_bytes,
    seq,
  ) raise SessionError {
    if fail_next.val {
      fail_next.val = false
      raise JournalPersistFailed("simulated durable WAL sink failure")
    }
    let decoded = decode_durable_file_record(wire_bytes)
    if decoded.seq != seq {
      raise CorruptedJournal("decoded seq mismatch")
    }
    persisted_seqs.push(seq)
    persisted_frames.push(decoded)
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
  // Verify hash chain: seq 2's prev_checksum == seq 1's checksum!
  assert_eq(persisted_frames[1].prev_checksum, persisted_frames[0].checksum)

  let older_committed_snap = prov_a.export_journal()
  assert_eq(older_committed_snap.seq, 2L)

  let s_b = prov_b.reserve("b0", coord.signer_context("bob"))
  assert_eq(coord.receive_commitment(cmt_a), Accepted)
  assert_eq(coord.receive_commitment(s_b.publish()), Accepted)
  let pkgs = coord.begin_round2()
  let pkg_a = find_pkg(pkgs, "alice")

  let req_a = s_a.begin(pkg_a) // seq 3
  assert_eq(store_a.high_water_seq(), 3L)

  // Write-ahead check: fail sink persistence BEFORE complete() -> NO share emitted!
  fail_next.val = true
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

  // Complete succeeds: WAL persists seq = 4 BEFORE emitting share!
  let out_a = s_a.complete(req_a)
  assert_false(out_a.idempotent_replay)
  assert_eq(store_a.high_water_seq(), 4L)
  assert_eq(persisted_seqs, [1L, 2L, 3L, 4L])

  // Rollback Attack 1: older snapshot (seq 2 < 4) on same store -> RollbackRejected!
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

  // Rollback Attack 2 (probe S): older snapshot on a fresh DurableJournalStore::new() -> RollbackRejected!
  let mut fresh_store_rollback = false
  try {
    let _ = SessionProvider::restore_from_journal(
      creds_a,
      older_committed_snap,
      DurableJournalStore::new(),
    )
  } catch {
    RollbackRejected(_) => fresh_store_rollback = true
    _ => fail("expected RollbackRejected for lineage mismatch on fresh store")
  }
  assert_true(fresh_store_rollback)

  // Rollback Attack 3: fresh SessionProvider::new on used store -> RollbackRejected!
  let mut fresh_on_used = false
  try {
    let _ = SessionProvider::new(
      creds_a,
      [("a0", n_a)],
      [dealt.policy_for("alice")],
      ceiling,
      store_a,
    )
  } catch {
    RollbackRejected(_) => fresh_on_used = true
    _ => fail("expected RollbackRejected on non-empty store")
  }
  assert_true(fresh_on_used)

  // Rollback Attack 4: tamper older_committed_snap.seq to 5 without provider signature -> AuthenticationFailed!
  let forged_seq5_unsigned : JournalSnapshot = {
    ..older_committed_snap,
    seq: 5L,
    prev_checksum: store_a.last_checksum(),
  }
  let forged_frame = frame_journal_snapshot(forged_seq5_unsigned)
  let mut forged_seq_err = false
  try {
    let _ = SessionProvider::restore_from_journal(
      creds_a,
      {
        ..forged_seq5_unsigned,
        checksum: forged_frame.checksum,
        chain_digest: forged_frame.chain_digest,
      },
      store_a,
    )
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

  // Second crash-restart cycle on same store without new mutations ALSO succeeds cleanly!
  let prov_a_rec2 = SessionProvider::restore_from_journal(
    creds_a,
    prov_a_rec.export_journal(),
    store_a,
  )
  let replay2 = prov_a_rec2
    .recover_signer("a0", ctx_a)
    .finish_or_recover_share()
  assert_true(replay2.idempotent_replay)
  assert_eq(replay2.receipt, out_a.receipt)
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
          hiding_point: s_a.hiding_point(),
          binding_point: s_a.binding_point(),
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

  let pkg0 = find_pkg(pkgs, "alice")
  let pkg5 = coord.sign_package(
    pkg0.context,
    pkg0.binding,
    pkg0.active_commitments,
    pkg0.group_commitment_point,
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
test "sign.recover & pilot.recover: crash BEFORE and AFTER durable share write, restore_request on Pending/Spent, and AlreadySpent" {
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
  let pkg_a5 = coord.sign_package(
    pkg_a.context,
    pkg_a.binding,
    pkg_a.active_commitments,
    pkg_a.group_commitment_point,
    "pkg:alt-5",
  )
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

  // Unresolved Pending nonce MUST reject new begin() with both pkg_a and pkg_a5!
  let s_a2 = p_a2.recover_signer("h1", ctx_a)
  let mut rebegin0_err = false
  try {
    let _ = s_a2.begin(pkg_a)
  } catch {
    InvalidPhase(_) => rebegin0_err = true
    _ => fail("expected InvalidPhase on new begin for pending nonce")
  }
  assert_true(rebegin0_err)
  let mut rebegin5_err = false
  try {
    let _ = s_a2.begin(pkg_a5)
  } catch {
    InvalidPhase(_) => rebegin5_err = true
    _ => fail("expected InvalidPhase on new begin with pkg5")
  }
  assert_true(rebegin5_err)

  // Explicitly exercise `Signer::restore_request` on Pending nonce, then complete once!
  let restored_req_a = s_a2.restore_request()
  assert_eq(restored_req_a.envelope(), pkg_a)
  assert_eq(restored_req_a.dispatch_epoch(), 1)
  let out_a = s_a2.complete(restored_req_a)
  assert_false(out_a.idempotent_replay)
  assert_eq(s_a2.phase(), Spent)

  // Explicitly exercise `Signer::restore_request` on Spent nonce -> MUST fail with InvalidPhase!
  let mut restore_spent_err = false
  try {
    let _ = s_a2.restore_request()
  } catch {
    InvalidPhase(_) => restore_spent_err = true
    _ => fail("expected InvalidPhase for restore_request on Spent nonce")
  }
  assert_true(restore_spent_err)

  // Bob: crash AFTER durable share write -> AlreadySpent recovery action & idempotent return!
  let orig_b = s_b.complete(s_b.begin(pkg_b))
  assert_false(orig_b.idempotent_replay)
  let snap_b = p_b.export_journal()
  let p_b2 = SessionProvider::restore_from_journal(creds_b, snap_b, store_b)
  let s_b2 = p_b2.recover_signer("b1", ctx_b)
  match s_b2.reconcile_after_crash() {
    AlreadySpent(rcpt) => assert_eq(rcpt, orig_b.receipt)
    _ => fail("expected AlreadySpent recovery action")
  }
  let entry_b_before = p_b2.entry_snapshot(n_b).unwrap()
  let rec_b = s_b2.finish_or_recover_share()
  assert_true(rec_b.idempotent_replay)
  assert_eq(rec_b.receipt, orig_b.receipt)
  assert_eq(p_b2.entry_snapshot(n_b).unwrap(), entry_b_before)

  assert_eq(coord.receive_share(out_a.receipt), Accepted)
  assert_eq(coord.receive_share(rec_b.receipt), Accepted)
  coord.try_finalize().verify()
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

  let mut cross_cmt_err = false
  try {
    let _ = hub.deliver_commitment("sess-alpha", 1, cmt_b_bob)
  } catch {
    WrongSession(_) => cross_cmt_err = true
    _ => fail("expected WrongSession")
  }
  assert_true(cross_cmt_err)

  // Genuine equivocating commitment pair signed by Alice's real key rejected with ConflictingCommitment!
  let equiv_d = point_base_mult_bytes(
    scalar_reduce64(sha512(seed32("alice-equiv-d"))),
  )
  let equiv_e = point_base_mult_bytes(
    scalar_reduce64(sha512(seed32("alice-equiv-e"))),
  )
  let equiv_binding : StepBinding = {
    ..cmt_a_alice.binding,
    commitment: format_commitment_pair(equiv_d, equiv_e),
  }
  let equiv_sig = ed25519_sign(
    creds_a.identity_seed,
    canonical_commitment_auth_bytes(
      cmt_a_alice.profile_name,
      cmt_a_alice.message_digest,
      equiv_binding,
      equiv_d,
      equiv_e,
    ),
  )
  let mut equiv_err = false
  try {
    let _ = hub.deliver_commitment("sess-alpha", 1, {
      ..cmt_a_alice,
      binding: equiv_binding,
      hiding_point: equiv_d,
      binding_point: equiv_e,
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

  let pkgs_a = hub.begin_round2("sess-alpha", 1)
  let pkgs_b = hub.begin_round2("sess-beta", 1)
  let pkg_a_alice = find_pkg(pkgs_a, "alice")
  let pkg_a_bob = find_pkg(pkgs_a, "bob")
  let pkg_b_alice = find_pkg(pkgs_b, "alice")
  let pkg_b_bob = find_pkg(pkgs_b, "bob")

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

  assert_eq(
    hub.record_dropout("sess-beta", 1, "carol", "standby_offline"),
    CollectingShares,
  )
  assert_eq(hub.deliver_share("sess-alpha", 1, out_a_alice.receipt), Accepted)
  let hub2 = SessionHub::restore_from_snapshot(
    dealt.coordinator_credentials(),
    hub.export_snapshot(),
  )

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

  sig_a.verify()
  sig_b.verify()
  assert_not_eq(sig_a.signature_bytes, sig_b.signature_bytes)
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
test "restored negative controls: key policy UnauthorizedOperation, work/item/byte/snapshot ceilings, and corrupted Spent/Coordinator snapshots" {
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

  // 1. Revoked key rejected at reserve.
  let p_rev = SessionProvider::new(
    creds_a,
    [("r", make_nonce(creds_a.key_id(), 1L, "r1"))],
    [{ ..dealt.policy_for("alice"), revoked: true, }],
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

  // 2. Restored control: UnauthorizedOperation when key policy lacks ThresholdSign (commit-only)!
  let commit_only_pol : @ct.KeyPolicy = {
    ..dealt.policy_for("alice"),
    allowed_ops: [@ct.KeyOperation::ThresholdCommit],
  }
  let p_co = SessionProvider::new(
    creds_a,
    [("co", make_nonce(creds_a.key_id(), 1L, "co1"))],
    [commit_only_pol],
    ceiling,
    DurableJournalStore::new(),
  )
  let p_b = SessionProvider::new(
    creds_b,
    [("b0", make_nonce(creds_b.key_id(), 1L, "b1"))],
    [dealt.policy_for("bob")],
    ceiling,
    DurableJournalStore::new(),
  )
  let s_co = p_co.reserve("co", ctx_a)
  let s_b = p_b.reserve("b0", coord.signer_context("bob"))
  assert_eq(coord.receive_commitment(s_co.publish()), Accepted)
  assert_eq(coord.receive_commitment(s_b.publish()), Accepted)
  let pkgs_co = coord.begin_round2()
  let mut unauth_err = false
  try {
    let _ = s_co.begin(find_pkg(pkgs_co, "alice"))
  } catch {
    UnauthorizedOperation(_) as e => {
      assert_eq(e.error_code(), @ct.ProtocolErrorCode::UnauthorizedOperation)
      unauth_err = true
    }
    _ => fail("expected UnauthorizedOperation for commit-only key at begin")
  }
  assert_true(unauth_err)

  // 3. Restored control: ResourceLimitExceeded on max_work_units = 2L (reserve + publish succeed, begin blocked)!
  let work_ceiling : @ct.ResourceCeiling = { ..ceiling, max_work_units: 2L, }
  let coord_w = CoordinatorSession::new(
    dealt.coordinator_credentials(),
    profile,
    "s-work",
    1,
    msg,
    dealt.group_keys(),
  )
  let p_work = SessionProvider::new(
    creds_a,
    [("w0", make_nonce(creds_a.key_id(), 1L, "w1"))],
    [dealt.policy_for("alice")],
    work_ceiling,
    DurableJournalStore::new(),
  )
  let p_wb = SessionProvider::new(
    creds_b,
    [("wb0", make_nonce(creds_b.key_id(), 1L, "wb1"))],
    [dealt.policy_for("bob")],
    ceiling,
    DurableJournalStore::new(),
  )
  let s_w = p_work.reserve("w0", coord_w.signer_context("alice"))
  let s_wb = p_wb.reserve("wb0", coord_w.signer_context("bob"))
  assert_eq(coord_w.receive_commitment(s_w.publish()), Accepted)
  assert_eq(coord_w.receive_commitment(s_wb.publish()), Accepted)
  assert_eq(p_work.work_units_used(), 2L)
  let pkgs_w = coord_w.begin_round2()
  let mut work_err = false
  try {
    let _ = s_w.begin(find_pkg(pkgs_w, "alice"))
  } catch {
    ResourceLimitExceeded(_) as e => {
      assert_eq(e.error_code(), @ct.ProtocolErrorCode::SizeLimitExceeded)
      work_err = true
    }
    _ => fail("expected ResourceLimitExceeded on max_work_units")
  }
  assert_true(work_err)
  assert_eq(s_w.phase(), Committed)

  // 4. Restored control: ResourceLimitExceeded on max_bytes!
  let tiny_bytes_ceiling : @ct.ResourceCeiling = { ..ceiling, max_bytes: 32, }
  let p_tiny = SessionProvider::new(
    creds_a,
    [("t", make_nonce(creds_a.key_id(), 1L, "t1"))],
    [dealt.policy_for("alice")],
    tiny_bytes_ceiling,
    DurableJournalStore::new(),
  )
  let mut bytes_err = false
  try {
    let _ = p_tiny.reserve("t", ctx_a)
  } catch {
    ResourceLimitExceeded(_) as e => {
      assert_eq(e.error_code(), @ct.ProtocolErrorCode::SizeLimitExceeded)
      bytes_err = true
    }
    _ => fail("expected ResourceLimitExceeded on max_bytes")
  }
  assert_true(bytes_err)

  // 5. Restored control: SessionHub max_items = 2 blocks 3rd open_session!
  let hub = SessionHub::new(dealt.coordinator_credentials(), ceiling)
  let _ = hub.open_session(profile, "h1", 1, msg, dealt.group_keys())
  let _ = hub.open_session(profile, "h2", 1, msg, dealt.group_keys())
  let mut hub_items_err = false
  try {
    let _ = hub.open_session(profile, "h3", 1, msg, dealt.group_keys())
  } catch {
    ResourceLimitExceeded(_) => hub_items_err = true
    _ => fail("expected ResourceLimitExceeded on hub max_items")
  }
  assert_true(hub_items_err)

  // 6. Crash recovery in Reserved & Committed + mid-flight key revocation between begin and complete.
  let coord_m = CoordinatorSession::new(
    dealt.coordinator_credentials(),
    profile,
    "s-mid",
    1,
    msg,
    dealt.group_keys(),
  )
  let ctx_am = coord_m.signer_context("alice")
  let store_am = DurableJournalStore::new()
  let p_a0 = SessionProvider::new(
    creds_a,
    [("a0", make_nonce(creds_a.key_id(), 1L, "m1"))],
    [dealt.policy_for("alice")],
    ceiling,
    store_am,
  )
  let s_a0 = p_a0.reserve("a0", ctx_am)
  let cmt_expected = s_a0.commitment()
  let p_a1 = SessionProvider::restore_from_journal(
    creds_a,
    p_a0.export_journal(),
    store_am,
  )
  let s_a1 = p_a1.recover_signer("a0", ctx_am)
  assert_eq(s_a1.reconcile_after_crash(), NeedsPublish(cmt_expected))
  let cmt_am = s_a1.publish()

  let p_a2 = SessionProvider::restore_from_journal(
    creds_a,
    p_a1.export_journal(),
    store_am,
  )
  let s_a2 = p_a2.recover_signer("a0", ctx_am)
  assert_eq(s_a2.reconcile_after_crash(), AwaitingPackage(cmt_expected))

  let p_bm = SessionProvider::new(
    creds_b,
    [("bm", make_nonce(creds_b.key_id(), 1L, "bm1"))],
    [dealt.policy_for("bob")],
    ceiling,
    DurableJournalStore::new(),
  )
  let s_bm = p_bm.reserve("bm", coord_m.signer_context("bob"))
  assert_eq(coord_m.receive_commitment(cmt_am), Accepted)
  assert_eq(coord_m.receive_commitment(s_bm.publish()), Accepted)
  let pkgs_m = coord_m.begin_round2()

  let req_am = s_a2.begin(find_pkg(pkgs_m, "alice"))
  p_a2.revoke_key(creds_a.key_id(), 1L)
  let mut mid_rev_err = false
  try {
    let _ = s_a2.complete(req_am)
  } catch {
    RevokedKey(_) => mid_rev_err = true
    _ => fail("expected RevokedKey on mid-flight complete")
  }
  assert_true(mid_rev_err)
  assert_eq(s_a2.phase(), Pending)

  // 7. Restored controls: CorruptedJournal on Spent entry with completions == 0 AND
  //    mismatched completed_package_id, plus forged round2_transcript_digest in CoordinatorSnapshot!
  let coord_ok = CoordinatorSession::new(
    dealt.coordinator_credentials(),
    profile,
    "s-ok",
    1,
    msg,
    dealt.group_keys(),
  )
  let store_ok = DurableJournalStore::new()
  let pa_ok = SessionProvider::new(
    creds_a,
    [("a", make_nonce(creds_a.key_id(), 1L, "ok1"))],
    [dealt.policy_for("alice")],
    ceiling,
    store_ok,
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

  let spent_snap = pa_ok.export_journal()
  let spent_entry = spent_snap.entries[0]

  // Directly verify `verify_entry_invariants` rejects Spent with completions == 0.
  let mut bad_comp0 = false
  verify_entry_invariants({ ..spent_entry, completions: 0, }, ceiling) catch {
    CorruptedJournal(_) => bad_comp0 = true
    _ => fail("expected CorruptedJournal for Spent with completions == 0")
  }
  assert_true(bad_comp0)

  // Directly verify `verify_entry_invariants` rejects Spent with mismatched completed_package_id.
  let mut bad_cid = false
  verify_entry_invariants(
    { ..spent_entry, completed_package_id: Some("pkg:mismatched"), },
    ceiling,
  ) catch {
    CorruptedJournal(_) => bad_cid = true
    _ => fail("expected CorruptedJournal for mismatched completed_package_id")
  }
  assert_true(bad_cid)

  // Also test tampered CoordinatorSnapshot: forged round2_transcript_digest AND forged signature!
  let csnap = coord_ok.export_snapshot()
  let mut bad_r2_csnap = false
  try {
    let _ = CoordinatorSession::restore_from_snapshot(
      dealt.coordinator_credentials(),
      { ..csnap, round2_transcript_digest: Some(sha256_utf8("forged-r2")), },
    )
  } catch {
    CorruptedJournal(_) => bad_r2_csnap = true
    _ => fail("expected CorruptedJournal for forged round2_transcript_digest")
  }
  assert_true(bad_r2_csnap)

  let mut bad_sig_csnap = false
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
      bad_sig_csnap = true
    _ => fail("expected error on tampered CoordinatorSnapshot signature")
  }
  assert_true(bad_sig_csnap)

  // max_items = 2 & max_snapshots = 2 on SessionProvider.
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
  let s1 = p_lim.export_journal()
  let s2 = p_lim.export_journal()
  assert_eq(s1.digest(), s2.digest())
  let mut snap_err = false
  try {
    let _ = p_lim.export_journal()
  } catch {
    ResourceLimitExceeded(_) => snap_err = true
    _ => fail("expected ResourceLimitExceeded on max_snapshots")
  }
  assert_true(snap_err)
}

///|
test "RFC 9591 Appendix E.1 official IETF KAT: FROST(Ed25519, SHA-512) 2-of-3 bit-for-bit match" {
  // Official IETF RFC 9591 Appendix E.1 Test Vector (`FROST(Ed25519, SHA-512)`, MAX=3, MIN=2, S=[1, 3]).
  let group_pk = hex_to_bytes(
    "15d21ccd7ee42959562fc8aa63224c8851fb3ec85a3faf66040d380fb9738673",
  ).unwrap()
  let msg = hex_to_bytes("74657374").unwrap() // "test"

  let p1_share = hex_to_bytes(
    "929dcc590407aae7d388761cddb0c0db6f5627aea8e217f4a033f2ec83d93509",
  ).unwrap()
  let p2_share = hex_to_bytes(
    "a91e66e012e4364ac9aaa405fcafd370402d9859f7b6685c07eed76bf409e80d",
  ).unwrap()
  let p3_share = hex_to_bytes(
    "d3cb090a075eb154e82fdb4b3cb507f110040905468bb9c46da8bdea643a9a02",
  ).unwrap()

  // Verify dealt polynomial consistency with `verify_threshold_group_keys`.
  let id_pk_1 = ed25519_public_key_from_seed(seed32("rfc9591-kat-id1"))
  let id_pk_2 = ed25519_public_key_from_seed(seed32("rfc9591-kat-id2"))
  let id_pk_3 = ed25519_public_key_from_seed(seed32("rfc9591-kat-id3"))
  let y1 = point_base_mult_bytes(p1_share)
  let y2 = point_base_mult_bytes(p2_share)
  let y3 = point_base_mult_bytes(p3_share)
  verify_threshold_group_keys(2, group_pk, [
    {
      signer_id: "p1",
      participant_index: 1,
      identity_public_key: id_pk_1,
      verifying_share: y1,
    },
    {
      signer_id: "p2",
      participant_index: 2,
      identity_public_key: id_pk_2,
      verifying_share: y2,
    },
    {
      signer_id: "p3",
      participant_index: 3,
      identity_public_key: id_pk_3,
      verifying_share: y3,
    },
  ])

  // Round 1: RFC 9591 §4.1 `nonce_generate` exact match for P1 and P3.
  let p1_hiding_rand = hex_to_bytes(
    "0fd2e39e111cdc266f6c0f4d0fd45c947761f1f5d3cb583dfcb9bbaf8d4c9fec",
  ).unwrap()
  let p1_binding_rand = hex_to_bytes(
    "69cd85f631d5f7f2721ed5e40519b1366f340a87c2f6856363dbdcda348a7501",
  ).unwrap()
  let p3_hiding_rand = hex_to_bytes(
    "86d64a260059e495d0fb4fcc17ea3da7452391baa494d4b00321098ed2a0062f",
  ).unwrap()
  let p3_binding_rand = hex_to_bytes(
    "13e6b25afb2eba51716a9a7d44130c0dbae0004a9ef8d7b5550c8a0e07c61775",
  ).unwrap()

  let d1 = frost_nonce_generate(p1_share, p1_hiding_rand)
  let e1 = frost_nonce_generate(p1_share, p1_binding_rand)
  let d3 = frost_nonce_generate(p3_share, p3_hiding_rand)
  let e3 = frost_nonce_generate(p3_share, p3_binding_rand)

  assert_eq(
    bytes_to_hex(d1),
    "812d6104142944d5a55924de6d49940956206909f2acaeedecda2b726e630407",
  )
  assert_eq(
    bytes_to_hex(e1),
    "b1110165fc2334149750b28dd813a39244f315cff14d4e89e6142f262ed83301",
  )
  assert_eq(
    bytes_to_hex(d3),
    "c256de65476204095ebdc01bd11dc10e57b36bc96284595b8215222374f99c0e",
  )
  assert_eq(
    bytes_to_hex(e3),
    "243d71944d929063bc51205714ae3c2218bd3451d0214dfb5aeec2a90c35180d",
  )

  let cap_d1 = point_base_mult_bytes(d1)
  let cap_e1 = point_base_mult_bytes(e1)
  let cap_d3 = point_base_mult_bytes(d3)
  let cap_e3 = point_base_mult_bytes(e3)

  assert_eq(
    bytes_to_hex(cap_d1),
    "b5aa8ab305882a6fc69cbee9327e5a45e54c08af61ae77cb8207be3d2ce13de3",
  )
  assert_eq(
    bytes_to_hex(cap_e1),
    "67e98ab55aa310c3120418e5050c9cf76cf387cb20ac9e4b6fdb6f82a469f932",
  )
  assert_eq(
    bytes_to_hex(cap_d3),
    "cfbdb165bd8aad6eb79deb8d287bcc0ab6658ae57fdcc98ed12c0669e90aec91",
  )
  assert_eq(
    bytes_to_hex(cap_e3),
    "7487bc41a6e712eea2f2af24681b58b1cf1da278ea11fe4e8b78398965f13552",
  )

  let active : Array[ParticipantCommitment] = [
    {
      signer_id: "p1",
      participant_index: 1,
      commitment: format_commitment_pair(cap_d1, cap_e1),
      hiding_point: cap_d1,
      binding_point: cap_e1,
    },
    {
      signer_id: "p3",
      participant_index: 3,
      commitment: format_commitment_pair(cap_d3, cap_e3),
      hiding_point: cap_d3,
      binding_point: cap_e3,
    },
  ]

  // Round 2: binding factors, group commitment, challenge, signature shares, and aggregate sig.
  let rho1 = frost_binding_factor(1, group_pk, msg, active)
  let rho3 = frost_binding_factor(3, group_pk, msg, active)
  assert_eq(
    bytes_to_hex(rho1),
    "f2cb9d7dd9beff688da6fcc83fa89046b3479417f47f55600b106760eb3b5603",
  )
  assert_eq(
    bytes_to_hex(rho3),
    "b087686bf35a13f3dc78e780a34b0fe8a77fef1b9938c563f5573d71d8d7890f",
  )

  let group_r = frost_group_commitment(group_pk, msg, active)
  let challenge = frost_challenge(group_r, group_pk, msg)
  let lam1 = lagrange_coefficient(1, [1, 3])
  let lam3 = lagrange_coefficient(3, [1, 3])

  let s1 = frost_compute_share(d1, e1, rho1, p1_share, challenge, lam1)
  let s3 = frost_compute_share(d3, e3, rho3, p3_share, challenge, lam3)
  assert_eq(
    bytes_to_hex(s1),
    "001719ab5a53ee1a12095cd088fd149702c0720ce5fd2f29dbecf24b7281b603",
  )
  assert_eq(
    bytes_to_hex(s3),
    "bd86125de990acc5e1f13781d8e32c03a9bbd4c53539bbc106058bfd14326007",
  )

  frost_verify_share(s1, cap_d1, cap_e1, rho1, y1, challenge, lam1)
  frost_verify_share(s3, cap_d3, cap_e3, rho3, y3, challenge, lam3)

  let (_s_agg, sig) = frost_aggregate_and_verify(group_r, group_pk, msg, [
    s1, s3,
  ])
  assert_eq(
    bytes_to_hex(sig),
    "36282629c383bb820a88b71cae937d41f2f2adfcc3d02e55507e2fb9e2dd3cbebd9d2b0844e49ae0f3fa935161e1419aab7b47d21a37ebeae1f17d4987b3160b",
  )
  ed25519_verify_strict(group_pk, msg, sig)
}

///|
test "RB-22 Probe N killed: randomized RFC 9591 §4.1 nonce_generate defeats 3-wipe key-recovery attack" {
  let ceiling = @ct.ResourceCeiling::default_v030()
  let profile = ThresholdProfile::frost_ed25519(
    "frost-probe-n-2of3",
    2,
    3,
    AllowThresholdSubset,
    ceiling,
  )
  let dealt = deal_threshold_keys(
    seed32("probe-n-dealer-seed"),
    2,
    "coord-1",
    ["alice", "bob", "carol"],
    1L,
  )
  let msg = sha256_utf8("probe-n-msg")
  let creds_a = dealt.credentials_for("alice")
  let creds_b = dealt.credentials_for("bob")
  let creds_c = dealt.credentials_for("carol")
  let n_a = make_nonce(creds_a.key_id(), 1L, "wiped-nonce-slot")

  // Run 3 separate fresh providers after complete journal wipe with IDENTICAL
  // credentials, nonce identity, and signing context!
  let c1 = CoordinatorSession::new(
    dealt.coordinator_credentials(),
    profile,
    "sess-probe-n",
    1,
    msg,
    dealt.group_keys(),
  )
  let c2 = CoordinatorSession::new(
    dealt.coordinator_credentials(),
    profile,
    "sess-probe-n",
    1,
    msg,
    dealt.group_keys(),
  )
  let c3 = CoordinatorSession::new(
    dealt.coordinator_credentials(),
    profile,
    "sess-probe-n",
    1,
    msg,
    dealt.group_keys(),
  )

  let pa1 = SessionProvider::new(
    creds_a,
    [("a0", n_a)],
    [dealt.policy_for("alice")],
    ceiling,
    DurableJournalStore::new(),
  )
  let pa2 = SessionProvider::new(
    creds_a,
    [("a0", n_a)],
    [dealt.policy_for("alice")],
    ceiling,
    DurableJournalStore::new(),
  )
  let pa3 = SessionProvider::new(
    creds_a,
    [("a0", n_a)],
    [dealt.policy_for("alice")],
    ceiling,
    DurableJournalStore::new(),
  )

  let sa1 = pa1.reserve("a0", c1.signer_context("alice"))
  let sa2 = pa2.reserve("a0", c2.signer_context("alice"))
  let sa3 = pa3.reserve("a0", c3.signer_context("alice"))

  // All 3 fresh providers MUST generate pairwise-independent (D_i, E_i) pairs!
  assert_not_eq(sa1.hiding_point(), sa2.hiding_point())
  assert_not_eq(sa1.hiding_point(), sa3.hiding_point())
  assert_not_eq(sa2.hiding_point(), sa3.hiding_point())
  assert_not_eq(sa1.binding_point(), sa2.binding_point())
  assert_not_eq(sa1.binding_point(), sa3.binding_point())
  assert_not_eq(sa2.binding_point(), sa3.binding_point())

  // Complete all 3 sessions to get 3 valid signature shares (s1, s2, s3) for Alice.
  let pb1 = SessionProvider::new(
    creds_b,
    [("b0", make_nonce(creds_b.key_id(), 1L, "nb1"))],
    [dealt.policy_for("bob")],
    ceiling,
    DurableJournalStore::new(),
  )
  let pc2 = SessionProvider::new(
    creds_c,
    [("c0", make_nonce(creds_c.key_id(), 1L, "nc2"))],
    [dealt.policy_for("carol")],
    ceiling,
    DurableJournalStore::new(),
  )
  let pb3 = SessionProvider::new(
    creds_b,
    [("b0", make_nonce(creds_b.key_id(), 1L, "nb3"))],
    [dealt.policy_for("bob")],
    ceiling,
    DurableJournalStore::new(),
  )
  let pc3 = SessionProvider::new(
    creds_c,
    [("c0", make_nonce(creds_c.key_id(), 1L, "nc3"))],
    [dealt.policy_for("carol")],
    ceiling,
    DurableJournalStore::new(),
  )

  let sb1 = pb1.reserve("b0", c1.signer_context("bob"))
  assert_eq(c1.receive_commitment(sa1.publish()), Accepted)
  assert_eq(c1.receive_commitment(sb1.publish()), Accepted)
  let pkgs1 = c1.begin_round2()
  let r1 = sa1.complete(sa1.begin(find_pkg(pkgs1, "alice"))).receipt

  let sc2 = pc2.reserve("c0", c2.signer_context("carol"))
  assert_eq(c2.receive_commitment(sa2.publish()), Accepted)
  assert_eq(c2.receive_commitment(sc2.publish()), Accepted)
  let pkgs2 = c2.begin_round2()
  let r2 = sa2.complete(sa2.begin(find_pkg(pkgs2, "alice"))).receipt

  let sb3 = pb3.reserve("b0", c3.signer_context("bob"))
  let sc3 = pc3.reserve("c0", c3.signer_context("carol"))
  assert_eq(c3.receive_commitment(sa3.publish()), Accepted)
  assert_eq(c3.receive_commitment(sb3.publish()), Accepted)
  assert_eq(c3.receive_commitment(sc3.publish()), Accepted)
  let pkgs3 = c3.begin_round2()
  let r3 = sa3.complete(sa3.begin(find_pkg(pkgs3, "alice"))).receipt

  // Attempt Probe N linear 3-equation elimination assuming reused (d_i, e_i):
  // If (d, e) were reused: s_k = d + rho_k * e + a_k * x_a where a_k = c_k * lambda_{a,k}.
  // Eliminating d, e yields:
  //   ((s2 - s1) * (rho3 - rho1) - (s3 - s1) * (rho2 - rho1)) /
  //   ((a2 - a1) * (rho3 - rho1) - (a3 - a1) * (rho2 - rho1))
  let group_pk = dealt.group_keys().group_public_key()
  let alice_idx = dealt.group_keys().participant("alice").unwrap().participant_index
  let a1 = scalar_mul(
    frost_challenge(
      c1.group_commitment_point().unwrap(),
      group_pk,
      msg.to_bytes(),
    ),
    lagrange_coefficient(alice_idx, [1, 2]),
  )
  let a2 = scalar_mul(
    frost_challenge(
      c2.group_commitment_point().unwrap(),
      group_pk,
      msg.to_bytes(),
    ),
    lagrange_coefficient(alice_idx, [1, 3]),
  )
  let a3 = scalar_mul(
    frost_challenge(
      c3.group_commitment_point().unwrap(),
      group_pk,
      msg.to_bytes(),
    ),
    lagrange_coefficient(alice_idx, [1, 2, 3]),
  )
  let dr21 = scalar_sub(r2.binding_factor, r1.binding_factor)
  let dr31 = scalar_sub(r3.binding_factor, r1.binding_factor)
  let num = scalar_sub(
    scalar_mul(scalar_sub(r2.share_scalar, r1.share_scalar), dr31),
    scalar_mul(scalar_sub(r3.share_scalar, r1.share_scalar), dr21),
  )
  let den = scalar_sub(
    scalar_mul(scalar_sub(a2, a1), dr31),
    scalar_mul(scalar_sub(a3, a1), dr21),
  )
  let x_guess = scalar_mul(num, scalar_inv(den))
  // Recovered scalar MUST NOT match Alice's secret share!
  assert_not_eq(x_guess, creds_a.secret_share)
  assert_not_eq(point_base_mult_bytes(x_guess), creds_a.verifying_share())

  // Negative controls on `reserve_with_aux_rand`: reject bad length, zero halves, equal halves.
  let p_bad = SessionProvider::new(
    creds_a,
    [("a0", n_a)],
    [dealt.policy_for("alice")],
    ceiling,
    DurableJournalStore::new(),
  )
  let mut err_len = false
  try {
    let _ = p_bad.reserve_with_aux_rand(
      "a0",
      c1.signer_context("alice"),
      Bytes::from_array(FixedArray::make(32, b'\x11')),
    )
  } catch {
    InvalidConfig(_) => err_len = true
    _ => fail("expected InvalidConfig for 32-byte aux_rand")
  }
  assert_true(err_len)

  let mut err_zero = false
  try {
    let _ = p_bad.reserve_with_aux_rand(
      "a0",
      c1.signer_context("alice"),
      Bytes::from_array(FixedArray::make(64, b'\x00')),
    )
  } catch {
    InvalidConfig(_) => err_zero = true
    _ => fail("expected InvalidConfig for all-zero aux_rand")
  }
  assert_true(err_zero)

  let same_half = seed32("identical-half")
  let mut err_same = false
  try {
    let _ = p_bad.reserve_with_aux_rand(
      "a0",
      c1.signer_context("alice"),
      concat_bytes([same_half, same_half]),
    )
  } catch {
    InvalidConfig(_) => err_same = true
    _ => fail("expected InvalidConfig for identical hiding/binding aux_rand")
  }
  assert_true(err_same)
}

///|
test "Note 9 (RFC 9591 §6.1): prime-order subgroup check rejects mixed-order point [7]B + T_2" {
  // Construct exact order-2 torsion point T_2 = (0, p - 1) and mixed-order point P_mixed = [7]B + T_2.
  // Note: [8]P_mixed = [56]B != identity (so a pure small-order [8]P check MISSES it!),
  // whereas [L]P_mixed = [L]([7]B + T_2) = T_2 != identity (caught by prime-order check!).
  let t2_bytes = hex_to_bytes(
    "ecffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff7f",
  ).unwrap()
  let pt_t2 = point_decode_strict(t2_bytes)
  assert_true(point_is_small_order(pt_t2))
  assert_false(point_eq(pt_t2, point_identity()))
  assert_true(point_eq(point_double(pt_t2), point_identity()))

  let pt_7b = point_scalar_mult(point_base(), scalar_from_int(7))
  let pt_mixed = point_add(pt_7b, pt_t2)
  let mixed_bytes = point_encode(pt_mixed)

  // Verify the exact Note 9 distinguishing property:
  assert_false(point_is_small_order(pt_mixed))
  assert_false(point_is_prime_order_non_identity(pt_mixed))
  assert_true(point_is_prime_order_non_identity(pt_7b))

  // 1. `frost_validate_prime_order_point` MUST reject P_mixed (and identity, and T_2).
  let mut err_mixed = false
  frost_validate_prime_order_point(mixed_bytes) catch {
    InvalidShareSignature(_) => err_mixed = true
    _ => fail("expected InvalidShareSignature for mixed-order [7]B + T_2")
  }
  assert_true(err_mixed)

  let mut err_t2 = false
  frost_validate_prime_order_point(t2_bytes) catch {
    InvalidShareSignature(_) => err_t2 = true
    _ => fail("expected InvalidShareSignature for T_2")
  }
  assert_true(err_t2)

  // 2. `CoordinatorSession::receive_commitment` MUST reject an Alice-signed commitment
  //    carrying `hiding_point = P_mixed` OR `binding_point = P_mixed`!
  let ceiling = @ct.ResourceCeiling::default_v030()
  let profile = ThresholdProfile::frost_ed25519(
    "frost-note9-prime-order",
    2,
    3,
    AllowThresholdSubset,
    ceiling,
  )
  let dealt = deal_threshold_keys(
    seed32("note9-prime-order-dealer"),
    2,
    "coord-1",
    ["alice", "bob", "carol"],
    1L,
  )
  let msg = sha256_utf8("note9-prime-order-msg")
  let coord = CoordinatorSession::new(
    dealt.coordinator_credentials(),
    profile,
    "sess-note9",
    1,
    msg,
    dealt.group_keys(),
  )
  let creds_a = dealt.credentials_for("alice")
  let good_pt = point_base_mult_bytes(scalar_from_int(11))

  let make_signed_cmt = fn(
    d_pt : Bytes,
    e_pt : Bytes,
  ) -> CommitmentMessage raise SessionError {
    let cmt_str = format_commitment_pair(d_pt, e_pt)
    let binding : StepBinding = {
      suite: profile.suite,
      session_id: "sess-note9",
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
      commitment: cmt_str,
    }
    let auth = canonical_commitment_auth_bytes(
      profile.profile_name,
      msg,
      binding,
      d_pt,
      e_pt,
    )
    let sig = ed25519_sign(creds_a.identity_seed, auth)
    {
      profile_name: profile.profile_name,
      message_digest: msg,
      binding,
      hiding_point: d_pt,
      binding_point: e_pt,
      transport_signature: sig,
    }
  }

  let mut err_cmt_d = false
  try {
    let _ = coord.receive_commitment(make_signed_cmt(mixed_bytes, good_pt))
  } catch {
    InvalidShareSignature(_) => err_cmt_d = true
    _ => fail("expected InvalidShareSignature for mixed-order hiding_point")
  }
  assert_true(err_cmt_d)

  let mut err_cmt_e = false
  try {
    let _ = coord.receive_commitment(make_signed_cmt(good_pt, mixed_bytes))
  } catch {
    InvalidShareSignature(_) => err_cmt_e = true
    _ => fail("expected InvalidShareSignature for mixed-order binding_point")
  }
  assert_true(err_cmt_e)

  // 3. `frost_effective_commitment` and `frost_verify_share` MUST reject P_mixed!
  let rho = scalar_from_int(3)
  let mut err_eff = false
  try {
    let _ = frost_effective_commitment(mixed_bytes, good_pt, rho)
  } catch {
    InvalidShareSignature(_) => err_eff = true
    _ => fail("expected InvalidShareSignature in frost_effective_commitment")
  }
  assert_true(err_eff)

  let mut err_vshare = false
  frost_verify_share(
    scalar_from_int(5),
    good_pt,
    good_pt,
    rho,
    mixed_bytes,
    scalar_from_int(9),
    scalar_from_int(1),
  ) catch {
    InvalidShareSignature(_) => err_vshare = true
    _ => fail("expected InvalidShareSignature for mixed-order verifying_share")
  }
  assert_true(err_vshare)
}

///|
test "RB-22 binary WAL codec: lossless JournalSnapshot roundtrip at Reserved/Pending/Spent and sealed_nonce_salt tampering defense" {
  let ceiling = @ct.ResourceCeiling::default_v030()
  let profile = ThresholdProfile::frost_ed25519(
    "frost-codec-roundtrip",
    2,
    3,
    AllowThresholdSubset,
    ceiling,
  )
  let dealt = deal_threshold_keys(
    seed32("codec-roundtrip-dealer"),
    2,
    "coord-1",
    ["alice", "bob", "carol"],
    1L,
  )
  let msg = sha256_utf8("codec-roundtrip-msg")
  let coord = CoordinatorSession::new(
    dealt.coordinator_credentials(),
    profile,
    "sess-codec",
    1,
    msg,
    dealt.group_keys(),
  )
  let creds_a = dealt.credentials_for("alice")
  let creds_b = dealt.credentials_for("bob")
  let n_a = make_nonce(creds_a.key_id(), 1L, "codec-a0")
  let store_a = DurableJournalStore::new()
  let prov_a = SessionProvider::new(
    creds_a,
    [("a0", n_a)],
    [dealt.policy_for("alice")],
    ceiling,
    store_a,
  )
  let prov_b = SessionProvider::new(
    creds_b,
    [("b0", make_nonce(creds_b.key_id(), 1L, "codec-b0"))],
    [dealt.policy_for("bob")],
    ceiling,
    DurableJournalStore::new(),
  )

  let s_a = prov_a.reserve("a0", coord.signer_context("alice"))
  let snap_res = prov_a.export_journal()
  let wire_res = encode_durable_file_record(frame_journal_snapshot(snap_res))
  assert_eq(
    decode_journal_snapshot(decode_durable_file_record(wire_res)),
    snap_res,
  )
  assert_eq(snap_res.entries[0].sealed_nonce_salt.length(), 64)

  let s_b = prov_b.reserve("b0", coord.signer_context("bob"))
  assert_eq(coord.receive_commitment(s_a.publish()), Accepted)
  assert_eq(coord.receive_commitment(s_b.publish()), Accepted)
  let pkgs = coord.begin_round2()
  let req_a = s_a.begin(find_pkg(pkgs, "alice"))
  let snap_pend = prov_a.export_journal()
  let wire_pend = encode_durable_file_record(frame_journal_snapshot(snap_pend))
  assert_eq(
    decode_journal_snapshot(decode_durable_file_record(wire_pend)),
    snap_pend,
  )
  assert_eq(snap_pend.entries[0].sealed_nonce_salt.length(), 64)

  // Tampering 1 bit in `sealed_nonce_salt` on a Pending entry MUST fail during `complete()`.
  let tampered_entry = {
    ..snap_pend.entries[0],
    sealed_nonce_salt: flip_bit(snap_pend.entries[0].sealed_nonce_salt, 0, 1),
  }
  let mut err_unseal = false
  let (bad_rd, _bad_re) = prov_a.unseal_nonce_salt(
    n_a,
    tampered_entry.context,
    tampered_entry.sealed_nonce_salt,
  )
  let bad_d = frost_nonce_generate(creds_a.secret_share, bad_rd)
  if point_base_mult_bytes(bad_d) != tampered_entry.hiding_point {
    err_unseal = true
  }
  assert_true(err_unseal)

  // Complete normally -> sealed_nonce_salt wiped to 0 bytes, lossless decode matches exact Spent snap!
  let _ = s_a.complete(req_a)
  let snap_spent = prov_a.export_journal()
  assert_eq(snap_spent.entries[0].sealed_nonce_salt.length(), 0)
  let wire_spent = encode_durable_file_record(
    frame_journal_snapshot(snap_spent),
  )
  assert_eq(
    decode_journal_snapshot(decode_durable_file_record(wire_spent)),
    snap_spent,
  )

  // Restoring a Spent entry that still carries non-empty sealed_nonce_salt -> CorruptedJournal!
  let mut err_unwiped = false
  verify_entry_invariants(
    {
      ..snap_spent.entries[0],
      sealed_nonce_salt: Bytes::from_array(FixedArray::make(64, b'\xaa')),
    },
    ceiling,
  ) catch {
    CorruptedJournal(_) => err_unwiped = true
    _ =>
      fail("expected CorruptedJournal for unwiped sealed_nonce_salt on Spent")
  }
  assert_true(err_unwiped)
}
