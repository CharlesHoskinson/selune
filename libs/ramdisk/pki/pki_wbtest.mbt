///|
/// Comprehensive verification & negative-control test suite for Dreamscape PKI & Vault (`cell-01`).
/// Covers RFC 8032, RFC 8410, OpenSSL 3.6.5 X.509/Ed25519 interop, strict bounded DER,
/// deterministic CBOR, and all positive + negative controls for DMT-001..006, DMT-019, DMT-023, DMT-030.

///|
fn must_hex(h : String) -> Bytes {
  match hex_to_bytes(h) {
    Ok(b) => b
    Err(_) => abort("invalid test hex: " + h)
  }
}

///|
fn make_bytes16(tag : Int) -> Bytes {
  let arr : FixedArray[Byte] = FixedArray::make(16, b'\x00')
  arr[0] = b'\x11' // positive high byte (< 0x80) so serial is always positive 16-byte DER integer
  arr[14] = ((tag >> 8) & 0xff).to_byte()
  arr[15] = (tag & 0xff).to_byte()
  Bytes::from_array(arr)
}

///|
fn make_bytes32(tag : Int) -> Bytes {
  sha256(@utf8.encode("dreamscape-test-vec-" + tag.to_string()))
}

///|
fn default_master_quotas() -> CapQuotas {
  {
    tmpfs_bytes: 1073741824L, // 1 GiB
    tmpfs_inodes: 65536L,
    ssd_bytes: 4294967296L,
    kg_nodes: 100000L,
    rag_nodes: 100000L,
    lease_ms: 3600000L,
  }
}

///|
fn default_tenant_quotas() -> CapQuotas {
  {
    tmpfs_bytes: 268435456L, // 256 MiB
    tmpfs_inodes: 8192L,
    ssd_bytes: 1073741824L,
    kg_nodes: 20000L,
    rag_nodes: 20000L,
    lease_ms: 900000L,
  }
}

///|
fn default_seat_quotas() -> CapQuotas {
  {
    tmpfs_bytes: 67108864L, // 64 MiB
    tmpfs_inodes: 2048L,
    ssd_bytes: 268435456L,
    kg_nodes: 5000L,
    rag_nodes: 5000L,
    lease_ms: 300000L,
  }
}

///|
fn full_master_rules() -> Array[CapRule] {
  let all_tenant_caps = PFM_READER_PROFILE_MASK |
    COORDINATOR_LEAF_MASK |
    PKI_CAP_CERT_ISSUE |
    PKI_CAP_CERT_REVOKE |
    PKI_CAP_PLAN_APPROVE |
    PKI_CAP_TENANT_BOOTSTRAP
  match
    sort_cap_rules_canonical([
      {
        tenant: None,
        workspace: None,
        kind: ResourceKind::Tenant,
        resource_id: None,
        mask: all_tenant_caps,
      },
      {
        tenant: None,
        workspace: None,
        kind: ResourceKind::Workspace,
        resource_id: None,
        mask: all_tenant_caps,
      },
    ]) {
    Ok(r) => r
    Err(_) => abort("failed sorting master rules")
  }
}

///|
/// Helper to mint a signed certificate directly through a VaultSigner for fixture construction.
fn[V : VaultSigner] mint_cert_via_vault(
  caller : CallerIdentity,
  vault : V,
  issuer_handle : OpaqueKeyHandle,
  purpose : SignerPurpose,
  tpl : CertTemplate,
) -> Result[Bytes, PkiError] {
  let tbs = match build_dreamscape_tbs(tpl) {
    Ok(b) => b
    Err(e) => return Err(e)
  }
  let sig = match vault.sign(caller, issuer_handle, purpose, tbs) {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  assemble_dreamscape_cert(tbs, sig)
}

///|
test "fips180-4: SHA-256 and SHA-512 NIST vectors" {
  assert_eq(
    sha256_hex(@utf8.encode("")),
    "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855",
  )
  assert_eq(
    sha256_hex(@utf8.encode("abc")),
    "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad",
  )
  assert_eq(
    sha256_hex(
      @utf8.encode("abcdbcdecdefdefgefghfghighijhijkijkljklmklmnlmnomnopnopq"),
    ),
    "248d6a61d20638b8e5c026930c3e6039a33ce45964ff2167f6ecedd419db06c1",
  )
  assert_eq(
    bytes_to_hex(sha512(@utf8.encode(""))),
    "cf83e1357eefb8bdf1542850d66d8007d620e4050b5715dc83f4a921d36ce9ce47d0d13c5d85f2b0ff8318d2877eec2f63b931bd47417a81a538327af927da3e",
  )
  assert_eq(
    bytes_to_hex(sha512(@utf8.encode("abc"))),
    "ddaf35a193617abacc417349ae20413112e6fa4e89a97ea20a9eeee64b55d39a2192992a274fc1a836ba3c23a3feebbd454d4423643ce80e2a9ac94fa54ca49f",
  )
}

///|
test "rfc8032: PureEdDSA vectors 1, 2, 3, SHA(abc) and strict malleability/torsion negative controls" {
  // RFC 8032 Section 7.1 Test 1 (empty message)
  let seed1 = must_hex(
    "9d61b19deffd5a60ba844af492ec2cc44449c5697b326919703bac031cae7f60",
  )
  let pk1_exp = "d75a980182b10ab7d54bfed3c964073a0ee172f3daa62325af021a68f707511a"
  let sig1_exp = "e5564300c360ac729086e2cc806e828a84877f1eb8e5d974d873e065224901555fb8821590a33bacc61e39701cf9b46bd25bf5f0595bbe24655141438e7a100b"
  let pk1 = ed25519_public_key_from_seed(seed1).unwrap()
  assert_eq(bytes_to_hex(pk1), pk1_exp)
  let sig1 = ed25519_sign(seed1, Bytes::from_array([])).unwrap()
  assert_eq(bytes_to_hex(sig1), sig1_exp)
  assert_true(ed25519_verify(pk1, Bytes::from_array([]), sig1))

  // RFC 8032 Section 7.1 Test 2 (1-byte 0x72)
  let seed2 = must_hex(
    "4ccd089b28ff96da9db6c346ec114e0f5b8a319f35aba624da8cf6ed4fb8a6fb",
  )
  let pk2_exp = "3d4017c3e843895a92b70aa74d1b7ebc9c982ccf2ec4968cc0cd55f12af4660c"
  let sig2_exp = "92a009a9f0d4cab8720e820b5f642540a2b27b5416503f8fb3762223ebdb69da085ac1e43e15996e458f3613d0f11d8c387b2eaeb4302aeeb00d291612bb0c00"
  let pk2 = ed25519_public_key_from_seed(seed2).unwrap()
  assert_eq(bytes_to_hex(pk2), pk2_exp)
  let msg2 = must_hex("72")
  let sig2 = ed25519_sign(seed2, msg2).unwrap()
  assert_eq(bytes_to_hex(sig2), sig2_exp)
  assert_true(ed25519_verify(pk2, msg2, sig2))

  // RFC 8032 Section 7.1 Test 3 (2-byte 0xaf82)
  let seed3 = must_hex(
    "c5aa8df43f9f837bedb7442f31dcb7b166d38535076f094b85ce3a2e0b4458f7",
  )
  let pk3_exp = "fc51cd8e6218a1a38da47ed00230f0580816ed13ba3303ac5deb911548908025"
  let sig3_exp = "6291d657deec24024827e69c3abe01a30ce548a284743a445e3680d7db5ac3ac18ff9b538d16f290ae67f760984dc6594a7c15e9716ed28dc027beceea1ec40a"
  let pk3 = ed25519_public_key_from_seed(seed3).unwrap()
  assert_eq(bytes_to_hex(pk3), pk3_exp)
  let msg3 = must_hex("af82")
  let sig3 = ed25519_sign(seed3, msg3).unwrap()
  assert_eq(bytes_to_hex(sig3), sig3_exp)
  assert_true(ed25519_verify(pk3, msg3, sig3))

  // RFC 8032 Section 7.1 Test SHA(abc)
  let seed4 = must_hex(
    "833fe62409237b9d62ec77587520911e9a759cec1d19755b7da901b96dca3d42",
  )
  let pk4_exp = "ec172b93ad5e563bf4932c70e1245034c35467ef2efd4d64ebf819683467e2bf"
  let sig4_exp = "dc2a4459e7369633a52b1bf277839a00201009a3efbf3ecb69bea2186c26b58909351fc9ac90b3ecfdfbc7c66431e0303dca179c138ac17ad9bef1177331a704"
  let msg4 = sha512(@utf8.encode("abc"))
  let pk4 = ed25519_public_key_from_seed(seed4).unwrap()
  assert_eq(bytes_to_hex(pk4), pk4_exp)
  let sig4 = ed25519_sign(seed4, msg4).unwrap()
  assert_eq(bytes_to_hex(sig4), sig4_exp)
  assert_true(ed25519_verify(pk4, msg4, sig4))

  // Negative control 1: flipped message byte fails
  assert_false(ed25519_verify(pk2, must_hex("73"), sig2))

  // Negative control 2: malleable signature S' = S + L (non-canonical S >= L) rejected!
  let s_orig = slice_bytes(sig2, 32, 32)
  let s_mal : FixedArray[Byte] = FixedArray::make(32, b'\x00')
  let mut carry = 0
  for i = 0; i < 32; i = i + 1 {
    let sum = s_orig[i].to_int() + ed25519_l_bytes[i] + carry
    s_mal[i] = (sum & 0xff).to_byte()
    carry = sum >> 8
  }
  let sig2_mal = concat_bytes([slice_bytes(sig2, 0, 32), Bytes::from_array(s_mal)])
  assert_false(scalar_is_canonical(Bytes::from_array(s_mal)))
  match ed25519_verify_strict(pk2, msg2, sig2_mal) {
    Err(PkiError::SignatureInvalid(_)) => ()
    _ => abort("expected non-canonical S >= L rejection")
  }

  // Negative control 3: non-canonical public key y = p = 2^255 - 19 rejected!
  let non_canon_y = must_hex(
    "edffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff7f",
  )
  match ed25519_validate_public_key(non_canon_y) {
    Err(PkiError::SignatureInvalid(_)) => ()
    _ => abort("expected non-canonical y >= p rejection")
  }

  // Negative control 4: non-canonical negative zero x=0, sign=1 rejected!
  let neg_zero_pk = must_hex(
    "0100000000000000000000000000000000000000000000000000000000000080",
  )
  match ed25519_validate_public_key(neg_zero_pk) {
    Err(PkiError::SignatureInvalid(_)) => ()
    _ => abort("expected -0 rejection")
  }

  // Negative control 5: small-order torsion points rejected (identity & order-2 point)
  let identity_pk = must_hex(
    "0100000000000000000000000000000000000000000000000000000000000000",
  )
  let order2_pk = must_hex(
    "ecffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff7f",
  )
  match ed25519_validate_public_key(identity_pk) {
    Err(PkiError::SignatureInvalid(_)) => ()
    _ => abort("expected small-order identity rejection")
  }
  match ed25519_validate_public_key(order2_pk) {
    Err(PkiError::SignatureInvalid(_)) => ()
    _ => abort("expected small-order order-2 rejection")
  }
}

///|
test "rfc8410 & openssl 3.6.5 interop: SPKI, UUID OIDs, PEM, and real OpenSSL X.509 v3 Ed25519 cert" {
  // RFC 8410 Section 10.2 / 10.3 Ed25519 seed & SPKI DER
  let rfc8410_seed = must_hex(
    "d4ee72dbf913584ad5b6d8f1f769f8ad3afe7c28cbf1d4fbe097a88f44755842",
  )
  let rfc8410_pk = ed25519_public_key_from_seed(rfc8410_seed).unwrap()
  assert_eq(
    bytes_to_hex(rfc8410_pk),
    "19bf44096984cdfe8541bac167dc3b96c85086aa30b6b6cb0c5c38ad703166e1",
  )
  let rfc8410_spki = build_ed25519_spki_der(rfc8410_pk).unwrap()
  assert_eq(
    bytes_to_hex(rfc8410_spki),
    "302a300506032b657003210019bf44096984cdfe8541bac167dc3b96c85086aa30b6b6cb0c5c38ad703166e1",
  )
  assert_eq(parse_ed25519_spki_der(rfc8410_spki).unwrap(), rfc8410_pk)

  // Verify exact frozen UUID OID DER bytes match OpenSSL 3.6.5 `asn1parse`!
  let cap_oid_der = der_oid(OID_DREAMSCAPE_CAPABILITIES).unwrap()
  assert_eq(
    bytes_to_hex(cap_oid_der),
    "06146983b59feabbd6f2cac6f594bef3def8c9f4cd73",
  )
  let ses_eku_der = der_oid(OID_EKU_SESSION).unwrap()
  assert_eq(
    bytes_to_hex(ses_eku_der),
    "061369b2f9ffddf08282ddcdb486c0d78da5f2fd4f",
  )
  let app_eku_der = der_oid(OID_EKU_APPROVAL).unwrap()
  assert_eq(
    bytes_to_hex(app_eku_der),
    "06146982e180a7e1b7fdaaeae79d9e9c83e5a69b8012",
  )
  // Round-trip OID parsing back to exact 128-bit dotted decimal!
  let r1 = DerReader::new(cap_oid_der).unwrap().read_expected(TAG_OID).unwrap()
  assert_eq(parse_der_oid(r1.value).unwrap(), OID_DREAMSCAPE_CAPABILITIES)
  let r2 = DerReader::new(ses_eku_der).unwrap().read_expected(TAG_OID).unwrap()
  assert_eq(parse_der_oid(r2.value).unwrap(), OID_EKU_SESSION)
  let r3 = DerReader::new(app_eku_der).unwrap().read_expected(TAG_OID).unwrap()
  assert_eq(parse_der_oid(r3.value).unwrap(), OID_EKU_APPROVAL)

  // Real OpenSSL 3.6.5 self-signed Ed25519 X.509 v3 certificate DER interoperability test!
  let ossl_cert_der = must_hex(
    "3082018130820133a00302010202147c87b8ffb36637d0932f9851d5963a77785bb054300506032b657030363134303206035504030c2b646d742d6d61737465722d3031323334353637383961626364656630313233343536373839616263646566301e170d3236313133303230333233375a170d3237313133303230333233375a30363134303206035504030c2b646d742d6d61737465722d3031323334353637383961626364656630313233343536373839616263646566302a300506032b657003210049de19417baae608b24b49d5583a042e7dca323131d8bda4e4044cbf160b194ba3533051301d0603551d0e04160414cb09d6ab2003a5f039efdc729b95320cebd13819301f0603551d23041830168014cb09d6ab2003a5f039efdc729b95320cebd13819300f0603551d130101ff040530030101ff300506032b65700341006a4b5960deaaeb4ca19bfd402df04e646710d6a348d46bdbd0a85f0b39ca1a3f519b5064489ea9529e5f2a4eb0fb7071cd7aa982e7df202ced83c10265b4900b",
  )
  let parsed_ossl = parse_generic_ed25519_cert(ossl_cert_der).unwrap()
  assert_eq(
    bytes_to_hex(parsed_ossl.spki_der),
    "302a300506032b657003210049de19417baae608b24b49d5583a042e7dca323131d8bda4e4044cbf160b194b",
  )
  assert_true(
    verify_generic_ed25519_cert_sig(parsed_ossl, parsed_ossl.public_key)
    is Ok(_),
  )

  // RFC 7468 PEM encode/decode round-trip + negative control (multiple PEM blocks rejected!)
  let pem = encode_cert_pem(ossl_cert_der)
  assert_eq(decode_single_cert_pem(pem).unwrap(), ossl_cert_der)
  match decode_single_cert_pem(pem + pem) {
    Err(PkiError::PemMalformed(_)) => ()
    _ => abort("expected multiple PEM blocks rejection")
  }
  match decode_single_cert_pem(pem + "trailing-junk\n") {
    Err(PkiError::PemMalformed(_)) => ()
    _ => abort("expected trailing PEM junk rejection")
  }
}

///|
test "strict DER and deterministic CBOR negative controls" {
  // 1. Long-form DER length for value < 128 (`0x04 0x81 0x02 0xaa 0xbb`)
  let non_min_len = must_hex("048102aabb")
  match DerReader::new(non_min_len).unwrap().read_tlv() {
    Err(PkiError::DerNonCanonical(_)) => ()
    _ => abort("expected long-form DER length <128 rejection")
  }
  // 2. Leading zero in DER length (`0x04 0x82 0x00 0x02 0xaa 0xbb`)
  let lead_zero_len = must_hex("04820002aabb")
  match DerReader::new(lead_zero_len).unwrap().read_tlv() {
    Err(PkiError::DerNonCanonical(_)) => ()
    _ => abort("expected leading-zero DER length rejection")
  }
  // 3. Indefinite DER length (`0x30 0x80 0x00 0x00`)
  let indef_der = must_hex("30800000")
  match DerReader::new(indef_der).unwrap().read_tlv() {
    Err(PkiError::DerNonCanonical(_)) => ()
    _ => abort("expected indefinite DER length rejection")
  }
  // 4. Non-minimal DER INTEGER with redundant leading 0x00 (`0x00 0x01`)
  match validate_der_integer_minimal(must_hex("0001")) {
    Err(PkiError::DerNonCanonical(_)) => ()
    _ => abort("expected redundant leading 0x00 DER integer rejection")
  }
  // 5. Non-canonical DER BOOLEAN `0x01`
  match parse_der_boolean(must_hex("01")) {
    Err(PkiError::DerNonCanonical(_)) => ()
    _ => abort("expected non-canonical DER BOOLEAN rejection")
  }
  // 6. BIT STRING with non-zero unused bit (`unused=1`, last byte `0x01`)
  match parse_der_bit_string(must_hex("0101")) {
    Err(PkiError::DerNonCanonical(_)) => ()
    _ => abort("expected non-zero BIT STRING unused bit rejection")
  }
  // 7. Non-minimal KeyUsage BIT STRING (trailing zero bit not trimmed: `unused=0, 0x80`)
  match parse_der_key_usage(must_hex("0080")) {
    Err(PkiError::DerNonCanonical(_)) => ()
    _ => abort("expected non-minimal KeyUsage BIT STRING rejection")
  }
  // 8. GeneralizedTime used for year 2026 (RFC 5280 mandates UTCTime for 1950..2049)
  let bad_time = DerReader::new(
    der_tlv(TAG_GENERALIZED_TIME, @utf8.encode("20261130120000Z")),
  )
    .unwrap()
    .read_tlv()
    .unwrap()
  match parse_der_x509_time(bad_time) {
    Err(PkiError::DerNonCanonical(_)) => ()
    _ => abort("expected GeneralizedTime for 2026 rejection")
  }
  // 9. Ed25519 SPKI with explicit NULL parameters rejected!
  let pk = ed25519_public_key_from_seed(make_bytes32(1)).unwrap()
  let bad_spki = der_sequence([
    der_sequence([der_oid(OID_ED25519).unwrap(), der_tlv(TAG_NULL, Bytes::from_array([]))]),
    der_bit_string(pk, unused_bits=0),
  ])
  match parse_ed25519_spki_der(bad_spki) {
    Err(PkiError::DerNonCanonical(_)) => ()
    _ => abort("expected Ed25519 SPKI with NULL params rejection")
  }

  // Deterministic CBOR negative controls:
  // Non-shortest uint (`0x18 0x05` instead of `0x05`)
  match cbor_decode_canonical(must_hex("1805")) {
    Err(PkiError::CborNonCanonical(_)) => ()
    _ => abort("expected non-shortest CBOR uint rejection")
  }
  // CBOR map (`0xa0`) forbidden
  match cbor_decode_canonical(must_hex("a0")) {
    Err(PkiError::CborNonCanonical(_)) => ()
    _ => abort("expected CBOR map rejection")
  }
  // CBOR tag (`0xc0 0x60`) forbidden
  match cbor_decode_canonical(must_hex("c060")) {
    Err(PkiError::CborNonCanonical(_)) => ()
    _ => abort("expected CBOR tag rejection")
  }
  // CBOR indefinite array (`0x9f 0xff`) forbidden
  match cbor_decode_canonical(must_hex("9fff")) {
    Err(PkiError::CborNonCanonical(_)) => ()
    _ => abort("expected CBOR indefinite array rejection")
  }
  // CBOR trailing byte (`0x01 0x00`) forbidden
  match cbor_decode_canonical(must_hex("0100")) {
    Err(PkiError::CborNonCanonical(_)) => ()
    _ => abort("expected CBOR trailing byte rejection")
  }
}

///|
test "DMT-001 & DMT-002 & DMT-030: owner bootstrap race, crash recovery, vault lock & Master signer isolation" {
  let owner_seed = make_bytes32(101)
  let owner_pk = ed25519_public_key_from_seed(owner_seed).unwrap()
  let policy : OwnerPolicy = {
    owner_principal: "uid:1000:hoskinson",
    deployment_mode: @authority_contracts.DeploymentMode::IsolatedDaemon,
    team_admin_pks: [owner_pk],
    team_quorum_m: 1,
    recovery_authority_pk: None,
  }
  let vault = InMemoryVaultAdapter::new(
    VaultBackendKind::LocalVaultCli,
    "dreamscape-master-prod",
    make_bytes32(200),
    owner_principal=Some("uid:1000:hoskinson"),
  )
  let store = TrustStore::new()
  let inst_id = make_bytes16(1)
  let master_id = make_bytes16(2)
  let master_ser = make_bytes16(3)
  let t0 = 1796000000L // 2026-11-30
  let t_end = t0 + MAX_LIFETIME_MASTER_S

  // Unregistered / non-owner peer gains NO authority (`DMT-001`)!
  match
    store.begin_master_bootstrap(
      CallerIdentity::AgentSession("rogue-tab"),
      policy,
      vault,
      inst_id,
      master_id,
      master_ser,
      t0,
      t_end,
      default_master_quotas(),
      full_master_rules(),
    ) {
    Err(PkiError::UnauthorizedCaller(_)) => ()
    _ => abort("expected unregistered peer bootstrap denial")
  }

  // Authorized owner starts Phase 1 (creates key & persists pending intent)
  let owner = CallerIdentity::Owner("uid:1000:hoskinson")
  let handle1 = store
    .begin_master_bootstrap(
      owner,
      policy,
      vault,
      inst_id,
      master_id,
      master_ser,
      t0,
      t_end,
      default_master_quotas(),
      full_master_rules(),
    )
    .unwrap()

  // Competing initialization races while exclusive guard held -> rejected!
  match
    store.begin_master_bootstrap(
      owner,
      policy,
      vault,
      make_bytes16(99),
      make_bytes16(100),
      make_bytes16(101),
      t0,
      t_end,
      default_master_quotas(),
      full_master_rules(),
    ) {
    Err(PkiError::BootstrapConflict(_)) => ()
    _ => abort("expected bootstrap race conflict")
  }

  // Inject crash AFTER vault key creation & pending intent persistence, BEFORE anchor publication!
  store.simulate_crash_before_anchor_publish()
  assert_eq(store.active_anchor_fingerprints().length(), 0)

  // Recovery resumes the SAME pending intent & idempotent vault key label and pins ONE fingerprint!
  let anchor = store
    .bootstrap_or_resume_master(
      owner,
      policy,
      vault,
      make_bytes16(777), // ignored because pending intent wins!
      make_bytes16(778),
      make_bytes16(779),
      t0,
      t_end,
      t0 + 10L,
      default_master_quotas(),
      full_master_rules(),
    )
    .unwrap()
  assert_eq(anchor.instance_id, inst_id)
  let parsed_master = parse_dreamscape_cert(anchor.anchor_der).unwrap()
  assert_eq(parsed_master.public_key, handle1.public_key)

  // Repeat init returns exact same pinned fingerprint idempotently!
  let anchor_repeat = store
    .bootstrap_or_resume_master(
      owner,
      policy,
      vault,
      inst_id,
      master_id,
      master_ser,
      t0,
      t_end,
      t0 + 20L,
      default_master_quotas(),
      full_master_rules(),
    )
    .unwrap()
  assert_eq(anchor_repeat.der_sha256_hex, anchor.der_sha256_hex)

  // DMT-002: Master signer isolation & locked-vault verification!
  let verifier = store.to_verifier_context().unwrap()
  // RuntimeVerifier and AgentSession CANNOT request a Master signature!
  match
    vault.sign(
      CallerIdentity::RuntimeVerifier("dreamscape-daemon"),
      handle1,
      SignerPurpose::MasterIssueSubCa,
      @utf8.encode("forged-tbs"),
    ) {
    Err(PkiError::UnauthorizedCaller(_)) => ()
    _ => abort("expected RuntimeVerifier Master sign denial")
  }
  match
    vault.sign(
      CallerIdentity::AgentSession("agent-1"),
      handle1,
      SignerPurpose::MasterIssueSubCa,
      @utf8.encode("forged-tbs"),
    ) {
    Err(PkiError::UnauthorizedCaller(_)) => ()
    _ => abort("expected AgentSession Master sign denial")
  }
  // Lock vault -> Master signing fails closed with exit code 1 (RuntimeUnavailable),
  // while isolated verifier STILL verifies pinned Master anchor cleanly!
  vault.lock()
  match
    vault.sign(
      owner,
      handle1,
      SignerPurpose::MasterIssueSubCa,
      @utf8.encode("blocked-tbs"),
    ) {
    Err(e) => {
      assert_true(e is PkiError::VaultLocked(_))
      assert_eq(e.exit_code(), 1)
    }
    Ok(_) => abort("expected locked vault failure")
  }
  assert_true(
    verifier.verify_chain(
      [anchor.anchor_der],
      t0 + 30L,
      expected_target_role=Some(PkiRole::Master),
    )
    is Ok(_),
  )

  // DMT-030: Provider adapter capability controls (AWS/GCP/PKCS#11 raw vs prehashed & WebAuthn rejected)
  let raw_caps : ProviderCapabilities = {
    supports_raw_ed25519: true,
    prehashed_only: false,
    webauthn_only: false,
    max_input_bytes: 4096,
    exportable_backup: false,
  }
  assert_true(
    validate_provider_capabilities(VaultBackendKind::AwsKms, raw_caps, 1024)
    is Ok(_),
  )
  assert_true(
    validate_provider_capabilities(VaultBackendKind::GcpKms, raw_caps, 1024)
    is Ok(_),
  )
  assert_true(
    validate_provider_capabilities(VaultBackendKind::Pkcs11Piv, raw_caps, 1024)
    is Ok(_),
  )
  match
    validate_provider_capabilities(
      VaultBackendKind::AwsKms,
      { ..raw_caps, prehashed_only: true },
      1024,
    ) {
    Err(PkiError::UnsupportedProvider(_)) => ()
    _ => abort("expected prehashed-only provider rejection")
  }
  match
    validate_provider_capabilities(
      VaultBackendKind::Pkcs11Piv,
      { ..raw_caps, webauthn_only: true },
      1024,
    ) {
    Err(PkiError::UnsupportedProvider(_)) => ()
    _ => abort("expected WebAuthn-only X.509 signer rejection")
  }
}

///|
test "DMT-003: Team CA single-owner and fleet M-of-N approval quorum with negative controls" {
  let s1 = make_bytes32(301)
  let s2 = make_bytes32(302)
  let s3 = make_bytes32(303)
  let outsider_s = make_bytes32(399)
  let pk1 = ed25519_public_key_from_seed(s1).unwrap()
  let pk2 = ed25519_public_key_from_seed(s2).unwrap()
  let pk3 = ed25519_public_key_from_seed(s3).unwrap()

  let inst_id = make_bytes16(10)
  let now = 1796000000L
  let intent : TeamApprovalIntent = {
    instance_id: inst_id,
    action: TeamApprovalAction::IssueTenantCa,
    deployment_id: "fleet-west-1",
    target_digest: make_bytes32(400),
    expires_utc_s: now + 300L,
  }

  // Single-owner mode (M = 1)
  let single_policy : OwnerPolicy = {
    owner_principal: "uid:1000:owner",
    deployment_mode: @authority_contracts.DeploymentMode::DirectCli,
    team_admin_pks: [pk1],
    team_quorum_m: 1,
    recovery_authority_pk: None,
  }
  let ap1 = sign_team_approval_with_seed(s1, intent).unwrap()
  assert_eq(
    verify_team_approval_quorum(single_policy, intent, [ap1], now + 10L).unwrap(),
    1,
  )

  // Fleet threshold mode (M = 2 of N = 3)
  let fleet_policy : OwnerPolicy = {
    owner_principal: "fleet:ctrl",
    deployment_mode: @authority_contracts.DeploymentMode::Fleet,
    team_admin_pks: [pk1, pk2, pk3],
    team_quorum_m: 2,
    recovery_authority_pk: None,
  }
  let ap2 = sign_team_approval_with_seed(s2, intent).unwrap()
  assert_eq(
    verify_team_approval_quorum(fleet_policy, intent, [ap1, ap2], now + 10L).unwrap(),
    2,
  )

  // Negative 1: duplicate approval from admin 1 CANNOT satisfy M=2!
  match verify_team_approval_quorum(fleet_policy, intent, [ap1, ap1], now + 10L) {
    Err(PkiError::QuorumInsufficient(_)) => ()
    _ => abort("expected duplicate approver rejection")
  }
  // Negative 2: expired approval rejected!
  match verify_team_approval_quorum(fleet_policy, intent, [ap1, ap2], now + 300L) {
    Err(PkiError::CertificateExpired(_)) => ()
    _ => abort("expected expired approval rejection")
  }
  // Negative 3: wrong-intent approval rejected!
  let wrong_intent : TeamApprovalIntent = {
    ..intent,
    deployment_id: "fleet-east-9",
  }
  let ap2_wrong = sign_team_approval_with_seed(s2, wrong_intent).unwrap()
  match
    verify_team_approval_quorum(fleet_policy, intent, [ap1, ap2_wrong], now + 10L) {
    Err(PkiError::QuorumInsufficient(_)) => ()
    _ => abort("expected wrong-intent approval rejection")
  }
  // Negative 4: unconfigured outsider approval rejected!
  let ap_outsider = sign_team_approval_with_seed(outsider_s, intent).unwrap()
  match
    verify_team_approval_quorum(
      fleet_policy,
      intent,
      [ap1, ap_outsider],
      now + 10L,
    ) {
    Err(PkiError::UnauthorizedCaller(_)) => ()
    _ => abort("expected outsider approver rejection")
  }
}

///|
test "DMT-004 & DMT-005: both chain shapes, cert inspect JSON, DER/role/EKU/pathLen/attenuation negative controls" {
  let owner = CallerIdentity::Owner("uid:1000:owner")
  let vault = InMemoryVaultAdapter::new(
    VaultBackendKind::LocalVaultCli,
    "dmt004-vault",
    make_bytes32(500),
    owner_principal=Some("uid:1000:owner"),
  )
  let admin_pk = ed25519_public_key_from_seed(make_bytes32(501)).unwrap()
  let policy : OwnerPolicy = {
    owner_principal: "uid:1000:owner",
    deployment_mode: @authority_contracts.DeploymentMode::IsolatedDaemon,
    team_admin_pks: [admin_pk],
    team_quorum_m: 1,
    recovery_authority_pk: None,
  }
  let inst_id = make_bytes16(50)
  let inst_hex = bytes_to_hex(inst_id)
  let t0 = 1796000000L
  let store = TrustStore::new()
  let anchor = store
    .bootstrap_or_resume_master(
      owner,
      policy,
      vault,
      inst_id,
      make_bytes16(51),
      make_bytes16(52),
      t0,
      t0 + MAX_LIFETIME_MASTER_S,
      t0 + 10L,
      default_master_quotas(),
      full_master_rules(),
    )
    .unwrap()
  let master_cert = parse_dreamscape_cert(anchor.anchor_der).unwrap()
  let master_handle = vault
    .create_or_resume(owner, "dreamscape-master-" + inst_hex, KeyRole::Master)
    .unwrap()
  let verifier = store.to_verifier_context().unwrap()

  // Mint Team CA (`pathLen=1`, Name Constraints for `pfm` and `crypto`)
  let team_handle = vault.create_or_resume(owner, "team-ca-1", KeyRole::Team).unwrap()
  let team_rules = sort_cap_rules_canonical([
    {
      tenant: Some("pfm"),
      workspace: None,
      kind: ResourceKind::Workspace,
      resource_id: None,
      mask: COORDINATOR_LEAF_MASK | PKI_CAP_CERT_ISSUE | PKI_CAP_PLAN_APPROVE,
    },
    {
      tenant: Some("crypto"),
      workspace: None,
      kind: ResourceKind::Workspace,
      resource_id: None,
      mask: PFM_READER_PROFILE_MASK | PKI_CAP_CERT_ISSUE,
    },
  ]).unwrap()
  let team_der = mint_cert_via_vault(
    owner,
    vault,
    master_handle,
    SignerPurpose::MasterIssueSubCa,
    {
      serial: make_bytes16(53),
      subject_id: make_bytes16(54),
      issuer_cn: master_cert.subject_cn,
      issuer_ski: master_cert.ski,
      subject_public_key: team_handle.public_key,
      not_before_s: t0,
      not_after_s: t0 + MAX_LIFETIME_TEAM_S,
      capabilities: {
        role: PkiRole::Team,
        instance_id: inst_id,
        tenant: None,
        namespace_str: None,
        session_id: None,
        quotas: default_tenant_quotas(),
        rules: team_rules,
      },
      permitted_uri_hosts: [
        format_uri_host(inst_hex, Some("pfm")),
        format_uri_host(inst_hex, Some("crypto")),
      ],
    },
  ).unwrap()
  let team_cert = parse_dreamscape_cert(team_der).unwrap()

  // Mint Tenant CA 1 directly under Master (Shape 1: Master -> Tenant -> Session)
  let tenant_direct_h = vault
    .create_or_resume(owner, "tenant-pfm-direct", KeyRole::Tenant)
    .unwrap()
  let pfm_tenant_rules = [
    {
      tenant: Some("pfm"),
      workspace: Some("ws-pfm"),
      kind: ResourceKind::Workspace,
      resource_id: None,
      mask: PFM_READER_PROFILE_MASK | PKI_CAP_CERT_ISSUE | PKI_CAP_PLAN_APPROVE,
    },
  ]
  let tenant_direct_der = mint_cert_via_vault(
    owner,
    vault,
    master_handle,
    SignerPurpose::MasterIssueSubCa,
    {
      serial: make_bytes16(55),
      subject_id: make_bytes16(56),
      issuer_cn: master_cert.subject_cn,
      issuer_ski: master_cert.ski,
      subject_public_key: tenant_direct_h.public_key,
      not_before_s: t0,
      not_after_s: t0 + MAX_LIFETIME_TENANT_S,
      capabilities: {
        role: PkiRole::Tenant,
        instance_id: inst_id,
        tenant: Some("pfm"),
        namespace_str: Some("tenant:pfm/ws-pfm"),
        session_id: None,
        quotas: default_tenant_quotas(),
        rules: pfm_tenant_rules,
      },
      permitted_uri_hosts: [format_uri_host(inst_hex, Some("pfm"))],
    },
  ).unwrap()
  let tenant_direct_cert = parse_dreamscape_cert(tenant_direct_der).unwrap()

  // Mint Tenant CA 2 under Team CA (Shape 2: Master -> Team -> Tenant -> Session)
  let tenant_via_team_h = vault
    .create_or_resume(owner, "tenant-pfm-via-team", KeyRole::Tenant)
    .unwrap()
  let tenant_via_team_der = mint_cert_via_vault(
    owner,
    vault,
    team_handle,
    SignerPurpose::TeamIssueTenantCa,
    {
      serial: make_bytes16(57),
      subject_id: make_bytes16(58),
      issuer_cn: team_cert.subject_cn,
      issuer_ski: team_cert.ski,
      subject_public_key: tenant_via_team_h.public_key,
      not_before_s: t0,
      not_after_s: t0 + MAX_LIFETIME_TENANT_S,
      capabilities: {
        role: PkiRole::Tenant,
        instance_id: inst_id,
        tenant: Some("pfm"),
        namespace_str: Some("tenant:pfm/ws-pfm"),
        session_id: None,
        quotas: default_tenant_quotas(),
        rules: pfm_tenant_rules,
      },
      permitted_uri_hosts: [format_uri_host(inst_hex, Some("pfm"))],
    },
  ).unwrap()
  let tenant_via_team_cert = parse_dreamscape_cert(tenant_via_team_der).unwrap()

  // Mint Session leaf under Shape 1 and Shape 2
  let leaf1_pk = ed25519_public_key_from_seed(make_bytes32(510)).unwrap()
  let leaf1_sid = make_bytes16(59)
  let leaf1_der = mint_cert_via_vault(
    CallerIdentity::IssuerService("issuer"),
    vault,
    tenant_direct_h,
    SignerPurpose::TenantIssueLeaf,
    {
      serial: make_bytes16(60),
      subject_id: leaf1_sid,
      issuer_cn: tenant_direct_cert.subject_cn,
      issuer_ski: tenant_direct_cert.ski,
      subject_public_key: leaf1_pk,
      not_before_s: t0 + 10L,
      not_after_s: t0 + 610L,
      capabilities: build_pfm_reader_seat_cap(
        inst_id,
        "pfm",
        Some("ws-pfm"),
        leaf1_sid,
        default_seat_quotas(),
      ).unwrap(),
      permitted_uri_hosts: [],
    },
  ).unwrap()

  let leaf2_pk = ed25519_public_key_from_seed(make_bytes32(511)).unwrap()
  let leaf2_sid = make_bytes16(61)
  let leaf2_der = mint_cert_via_vault(
    CallerIdentity::IssuerService("issuer"),
    vault,
    tenant_via_team_h,
    SignerPurpose::TenantIssueLeaf,
    {
      serial: make_bytes16(62),
      subject_id: leaf2_sid,
      issuer_cn: tenant_via_team_cert.subject_cn,
      issuer_ski: tenant_via_team_cert.ski,
      subject_public_key: leaf2_pk,
      not_before_s: t0 + 10L,
      not_after_s: t0 + 610L,
      capabilities: build_pfm_reader_seat_cap(
        inst_id,
        "pfm",
        Some("ws-pfm"),
        leaf2_sid,
        default_seat_quotas(),
      ).unwrap(),
      permitted_uri_hosts: [],
    },
  ).unwrap()

  // Shape 1 passes!
  let v1 = verifier
    .verify_chain(
      [leaf1_der, tenant_direct_der, anchor.anchor_der],
      t0 + 20L,
      expected_target_role=Some(PkiRole::Session),
    )
    .unwrap()
  let scope1 = v1.to_contract_scope()
  assert_eq(scope1.tenant_id, "pfm")
  assert_eq(scope1.namespace_prefix, "tenant:pfm/ws-pfm")
  assert_eq(scope1.capability_mask, @authority_contracts.CAP_READER_PROFILE_MASK)

  // Shape 2 passes!
  assert_true(
    verifier.verify_chain(
      [leaf2_der, tenant_via_team_der, team_der, anchor.anchor_der],
      t0 + 20L,
      expected_target_role=Some(PkiRole::Session),
    )
    is Ok(_),
  )

  // Approval leaf passes with Approval EKU & plan:approve!
  let app_pk = ed25519_public_key_from_seed(make_bytes32(512)).unwrap()
  let app_der = mint_cert_via_vault(
    CallerIdentity::IssuerService("issuer"),
    vault,
    tenant_direct_h,
    SignerPurpose::TenantIssueLeaf,
    {
      serial: make_bytes16(63),
      subject_id: make_bytes16(64),
      issuer_cn: tenant_direct_cert.subject_cn,
      issuer_ski: tenant_direct_cert.ski,
      subject_public_key: app_pk,
      not_before_s: t0 + 10L,
      not_after_s: t0 + 310L,
      capabilities: {
        role: PkiRole::Approval,
        instance_id: inst_id,
        tenant: Some("pfm"),
        namespace_str: Some("tenant:pfm/ws-pfm"),
        session_id: None,
        quotas: default_seat_quotas(),
        rules: [
          {
            tenant: Some("pfm"),
            workspace: Some("ws-pfm"),
            kind: ResourceKind::Workspace,
            resource_id: None,
            mask: PKI_CAP_PLAN_APPROVE,
          },
        ],
      },
      permitted_uri_hosts: [],
    },
  ).unwrap()
  assert_true(
    verifier.verify_chain(
      [app_der, tenant_direct_der, anchor.anchor_der],
      t0 + 20L,
      expected_target_role=Some(PkiRole::Approval),
    )
    is Ok(_),
  )
  // `cert_inspect_json` emits read-only JSON from validated DER!
  let inspected = cert_inspect_json(leaf1_der).unwrap()
  assert_true(inspected.contains("\"role\":\"session\""))
  assert_true(inspected.contains("\"tenant\":\"pfm\""))

  // --- DMT-004 NEGATIVE CONTROLS ---
  // 1. Trailing byte on valid cert DER -> DerNonCanonical
  match parse_dreamscape_cert(concat_bytes([leaf1_der, Bytes::from_array([b'\x00'])])) {
    Err(PkiError::DerNonCanonical(_)) => ()
    _ => abort("expected trailing DER byte rejection")
  }
  // 2. Wrong issuer (leaf1 presented under tenant_via_team_der!)
  match
    verifier.verify_chain(
      [leaf1_der, tenant_via_team_der, team_der, anchor.anchor_der],
      t0 + 20L,
    ) {
    Err(PkiError::WrongIssuer(_)) => ()
    _ => abort("expected wrong issuer rejection")
  }
  // 3. Disallowed role order: Master directly signing Session leaf!
  let direct_leaf_der = mint_cert_via_vault(
    owner,
    vault,
    master_handle,
    SignerPurpose::MasterIssueSubCa,
    {
      serial: make_bytes16(65),
      subject_id: leaf1_sid,
      issuer_cn: master_cert.subject_cn,
      issuer_ski: master_cert.ski,
      subject_public_key: leaf1_pk,
      not_before_s: t0 + 10L,
      not_after_s: t0 + 610L,
      capabilities: build_pfm_reader_seat_cap(
        inst_id,
        "pfm",
        Some("ws-pfm"),
        leaf1_sid,
        default_seat_quotas(),
      ).unwrap(),
      permitted_uri_hosts: [],
    },
  ).unwrap()
  match verifier.verify_chain([direct_leaf_der, anchor.anchor_der], t0 + 20L) {
    Err(PkiError::InvalidRoleOrder(_)) => ()
    _ => abort("expected Master->Session disallowed role order rejection")
  }
  // 4. Excess pathLen: pathLen=0 Tenant CA attempting to issue a subordinate Tenant CA!
  let sub_tenant_der = mint_cert_via_vault(
    CallerIdentity::IssuerService("issuer"),
    vault,
    tenant_direct_h,
    SignerPurpose::TenantIssueLeaf,
    {
      serial: make_bytes16(66),
      subject_id: make_bytes16(67),
      issuer_cn: tenant_direct_cert.subject_cn,
      issuer_ski: tenant_direct_cert.ski,
      subject_public_key: leaf2_pk,
      not_before_s: t0 + 10L,
      not_after_s: t0 + 1000L,
      capabilities: {
        role: PkiRole::Tenant,
        instance_id: inst_id,
        tenant: Some("pfm"),
        namespace_str: Some("tenant:pfm/ws-pfm"),
        session_id: None,
        quotas: default_seat_quotas(),
        rules: pfm_tenant_rules,
      },
      permitted_uri_hosts: [format_uri_host(inst_hex, Some("pfm"))],
    },
  ).unwrap()
  match
    verifier.verify_chain(
      [sub_tenant_der, tenant_direct_der, anchor.anchor_der],
      t0 + 20L,
    ) {
    Err(PkiError::InvalidRoleOrder(_)) | Err(PkiError::ExcessPathLen(_)) => ()
    _ => abort("expected excess pathLen / Tenant->Tenant rejection")
  }
  // 5. Duplicate critical extension & unknown critical extension (hand-built raw DER TBS)
  let bc_ext = der_sequence([
    der_oid(OID_BASIC_CONSTRAINTS).unwrap(),
    der_boolean(true),
    der_octet_string(der_sequence([])),
  ])
  let unk_crit_ext = der_sequence([
    der_oid("1.2.840.99999.1").unwrap(),
    der_boolean(true),
    der_octet_string(Bytes::from_array([b'\x05', b'\x00'])),
  ])
  let alg_der = der_sequence([der_oid(OID_ED25519).unwrap()])
  let dn = build_single_cn_dn(format_subject_cn(PkiRole::Session, bytes_to_hex(leaf1_sid))).unwrap()
  let val_der = der_sequence([der_x509_time(t0).unwrap(), der_x509_time(t0 + 600L).unwrap()])
  let spki = build_ed25519_spki_der(leaf1_pk).unwrap()
  let dup_tbs = der_sequence([
    der_tlv(TAG_CTX_EXPLICIT_0, der_nonneg_int64(2L)),
    der_positive_integer_bytes(make_bytes16(68)).unwrap(),
    alg_der,
    dn,
    val_der,
    dn,
    spki,
    der_tlv(TAG_CTX_EXPLICIT_3, der_sequence([bc_ext, bc_ext])),
  ])
  let fake_sig = FixedArray::make(64, b'\x11')
  match
    parse_dreamscape_cert(
      assemble_dreamscape_cert(dup_tbs, Bytes::from_array(fake_sig)).unwrap(),
    ) {
    Err(PkiError::DuplicateExtension(_)) => ()
    _ => abort("expected duplicate critical extension rejection")
  }
  let unk_tbs = der_sequence([
    der_tlv(TAG_CTX_EXPLICIT_0, der_nonneg_int64(2L)),
    der_positive_integer_bytes(make_bytes16(69)).unwrap(),
    alg_der,
    dn,
    val_der,
    dn,
    spki,
    der_tlv(TAG_CTX_EXPLICIT_3, der_sequence([bc_ext, unk_crit_ext])),
  ])
  match
    parse_dreamscape_cert(
      assemble_dreamscape_cert(unk_tbs, Bytes::from_array(fake_sig)).unwrap(),
    ) {
    Err(PkiError::UnknownCriticalExtension(_)) => ()
    _ => abort("expected unknown critical extension rejection")
  }
  // 6. Wrong EKU: Session leaf carrying Approval EKU!
  let wrong_eku_ext = der_sequence([
    der_oid(OID_EKU).unwrap(),
    der_boolean(true),
    der_octet_string(der_sequence([der_oid(OID_EKU_APPROVAL).unwrap()])),
  ])
  let ku_ext = der_sequence([
    der_oid(OID_KEY_USAGE).unwrap(),
    der_boolean(true),
    der_octet_string(der_key_usage_bit_string(KU_DIGITAL_SIGNATURE).unwrap()),
  ])
  let cap_ext = der_sequence([
    der_oid(OID_DREAMSCAPE_CAPABILITIES).unwrap(),
    der_boolean(true),
    der_octet_string(
      der_octet_string(
        encode_cap_payload_cbor(
          build_pfm_reader_seat_cap(
            inst_id,
            "pfm",
            Some("ws-pfm"),
            leaf1_sid,
            default_seat_quotas(),
          ).unwrap(),
        ).unwrap(),
      ),
    ),
  ])
  let ski_ext = der_sequence([
    der_oid(OID_SKI).unwrap(),
    der_octet_string(der_octet_string(sha256(spki))),
  ])
  let aki_ext = der_sequence([
    der_oid(OID_AKI).unwrap(),
    der_octet_string(der_sequence([der_tlv(TAG_CTX_PRIMITIVE_0, tenant_direct_cert.ski)])),
  ])
  let san_ext = der_sequence([
    der_oid(OID_SAN).unwrap(),
    der_octet_string(
      der_sequence([
        der_ia5_implicit(
          TAG_CTX_PRIMITIVE_6,
          format_dreamscape_uri(inst_hex, Some("pfm"), PkiRole::Session, bytes_to_hex(leaf1_sid)),
        ).unwrap(),
      ]),
    ),
  ])
  let wrong_eku_tbs = der_sequence([
    der_tlv(TAG_CTX_EXPLICIT_0, der_nonneg_int64(2L)),
    der_positive_integer_bytes(make_bytes16(70)).unwrap(),
    alg_der,
    build_single_cn_dn(tenant_direct_cert.subject_cn).unwrap(),
    val_der,
    dn,
    spki,
    der_tlv(
      TAG_CTX_EXPLICIT_3,
      der_sequence([bc_ext, ku_ext, wrong_eku_ext, cap_ext, ski_ext, aki_ext, san_ext]),
    ),
  ])
  match
    parse_dreamscape_cert(
      assemble_dreamscape_cert(wrong_eku_tbs, Bytes::from_array(fake_sig)).unwrap(),
    ) {
    Err(PkiError::WrongEku(_)) => ()
    _ => abort("expected wrong EKU rejection")
  }
  // 7. Clock rollback & unpinned root rejected!
  match verifier.verify_chain([leaf1_der, tenant_direct_der, anchor.anchor_der], t0 - 1L) {
    Err(PkiError::ClockRollback(_)) => ()
    _ => abort("expected clock rollback rejection")
  }
  let rogue_vault = InMemoryVaultAdapter::new(
    VaultBackendKind::LocalVaultCli,
    "rogue",
    make_bytes32(999),
    owner_principal=Some("uid:1000:owner"),
  )
  let rogue_store = TrustStore::new()
  let rogue_anchor = rogue_store
    .bootstrap_or_resume_master(
      owner,
      policy,
      rogue_vault,
      inst_id,
      make_bytes16(71),
      make_bytes16(72),
      t0,
      t0 + MAX_LIFETIME_MASTER_S,
      t0 + 10L,
      default_master_quotas(),
      full_master_rules(),
    )
    .unwrap()
  match verifier.verify_chain([rogue_anchor.anchor_der], t0 + 20L) {
    Err(PkiError::UnpinnedAnchor(_)) => ()
    _ => abort("expected unpinned root rejection")
  }

  // --- DMT-005 CHILD ATTENUATION NEGATIVE CONTROLS (correctly signed by valid parent!) ---
  // A. Child exceeds parent namespace (`tenant:pfm/*` under `tenant:pfm/ws-pfm`)
  let broader_ns_der = mint_cert_via_vault(
    CallerIdentity::IssuerService("issuer"),
    vault,
    tenant_direct_h,
    SignerPurpose::TenantIssueLeaf,
    {
      serial: make_bytes16(73),
      subject_id: leaf1_sid,
      issuer_cn: tenant_direct_cert.subject_cn,
      issuer_ski: tenant_direct_cert.ski,
      subject_public_key: leaf1_pk,
      not_before_s: t0 + 10L,
      not_after_s: t0 + 610L,
      capabilities: build_pfm_reader_seat_cap(
        inst_id,
        "pfm",
        None, // wildcard exceeds parent `/ws-pfm`!
        leaf1_sid,
        default_seat_quotas(),
      ).unwrap(),
      permitted_uri_hosts: [],
    },
  ).unwrap()
  match
    verifier.verify_chain([broader_ns_der, tenant_direct_der, anchor.anchor_der], t0 + 20L) {
    Err(PkiError::AttenuationViolation(_)) => ()
    _ => abort("expected broader namespace attenuation rejection")
  }

  // B. Child exceeds parent capability mask (`PKI_CAP_KG_INGEST` not granted to tenant_direct!)
  let broader_op_der = mint_cert_via_vault(
    CallerIdentity::IssuerService("issuer"),
    vault,
    tenant_direct_h,
    SignerPurpose::TenantIssueLeaf,
    {
      serial: make_bytes16(74),
      subject_id: leaf1_sid,
      issuer_cn: tenant_direct_cert.subject_cn,
      issuer_ski: tenant_direct_cert.ski,
      subject_public_key: leaf1_pk,
      not_before_s: t0 + 10L,
      not_after_s: t0 + 610L,
      capabilities: {
        role: PkiRole::Session,
        instance_id: inst_id,
        tenant: Some("pfm"),
        namespace_str: Some("tenant:pfm/ws-pfm"),
        session_id: Some(leaf1_sid),
        quotas: default_seat_quotas(),
        rules: [
          {
            tenant: Some("pfm"),
            workspace: Some("ws-pfm"),
            kind: ResourceKind::Workspace,
            resource_id: None,
            mask: PFM_READER_PROFILE_MASK | PKI_CAP_KG_INGEST,
          },
        ],
      },
      permitted_uri_hosts: [],
    },
  ).unwrap()
  match
    verifier.verify_chain([broader_op_der, tenant_direct_der, anchor.anchor_der], t0 + 20L) {
    Err(PkiError::AttenuationViolation(_)) => ()
    _ => abort("expected broader operation mask attenuation rejection")
  }

  // C. Child exceeds parent quota (`tmpfs_bytes` > parent)
  let broader_q_der = mint_cert_via_vault(
    CallerIdentity::IssuerService("issuer"),
    vault,
    tenant_direct_h,
    SignerPurpose::TenantIssueLeaf,
    {
      serial: make_bytes16(75),
      subject_id: leaf1_sid,
      issuer_cn: tenant_direct_cert.subject_cn,
      issuer_ski: tenant_direct_cert.ski,
      subject_public_key: leaf1_pk,
      not_before_s: t0 + 10L,
      not_after_s: t0 + 610L,
      capabilities: build_pfm_reader_seat_cap(
        inst_id,
        "pfm",
        Some("ws-pfm"),
        leaf1_sid,
        { ..default_seat_quotas(), tmpfs_bytes: default_tenant_quotas().tmpfs_bytes + 1L },
      ).unwrap(),
      permitted_uri_hosts: [],
    },
  ).unwrap()
  match
    verifier.verify_chain([broader_q_der, tenant_direct_der, anchor.anchor_der], t0 + 20L) {
    Err(PkiError::AttenuationViolation(_)) => ()
    _ => abort("expected broader quota attenuation rejection")
  }

  // D. Child exceeds parent validity window (`not_after` past parent's `not_after`)
  let broader_time_der = mint_cert_via_vault(
    CallerIdentity::IssuerService("issuer"),
    vault,
    tenant_direct_h,
    SignerPurpose::TenantIssueLeaf,
    {
      serial: make_bytes16(76),
      subject_id: leaf1_sid,
      issuer_cn: tenant_direct_cert.subject_cn,
      issuer_ski: tenant_direct_cert.ski,
      subject_public_key: leaf1_pk,
      not_before_s: tenant_direct_cert.not_after_s - 100L,
      not_after_s: tenant_direct_cert.not_after_s + 100L,
      capabilities: build_pfm_reader_seat_cap(
        inst_id,
        "pfm",
        Some("ws-pfm"),
        leaf1_sid,
        default_seat_quotas(),
      ).unwrap(),
      permitted_uri_hosts: [],
    },
  ).unwrap()
  match
    verifier.verify_chain(
      [broader_time_der, tenant_direct_der, anchor.anchor_der],
      tenant_direct_cert.not_after_s - 50L,
    ) {
    Err(PkiError::AttenuationViolation(_)) => ()
    _ => abort("expected broader validity interval attenuation rejection")
  }

  // E. Child under wrong tenant violates parent Name Constraints (`crypto` under `pfm` Tenant CA)
  let cross_tenant_der = mint_cert_via_vault(
    CallerIdentity::IssuerService("issuer"),
    vault,
    tenant_direct_h,
    SignerPurpose::TenantIssueLeaf,
    {
      serial: make_bytes16(77),
      subject_id: leaf1_sid,
      issuer_cn: tenant_direct_cert.subject_cn,
      issuer_ski: tenant_direct_cert.ski,
      subject_public_key: leaf1_pk,
      not_before_s: t0 + 10L,
      not_after_s: t0 + 610L,
      capabilities: build_pfm_reader_seat_cap(
        inst_id,
        "crypto",
        Some("ws-crypto"),
        leaf1_sid,
        default_seat_quotas(),
      ).unwrap(),
      permitted_uri_hosts: [],
    },
  ).unwrap()
  match
    verifier.verify_chain(
      [cross_tenant_der, tenant_direct_der, anchor.anchor_der],
      t0 + 20L,
    ) {
    Err(PkiError::NameConstraintViolation(_)) => ()
    _ => abort("expected Name Constraints violation rejection")
  }
}

///|
test "DMT-006: one-use session enrollment, independent sessions without owner tokens, replay/key/revoked-launch denial, and renewal" {
  let owner = CallerIdentity::Owner("uid:1000:owner")
  let issuer = CallerIdentity::IssuerService("tenant-issuer-svc")
  let vault = InMemoryVaultAdapter::new(
    VaultBackendKind::LocalVaultCli,
    "dmt006-vault",
    make_bytes32(600),
    owner_principal=Some("uid:1000:owner"),
  )
  let admin_pk = ed25519_public_key_from_seed(make_bytes32(601)).unwrap()
  let policy : OwnerPolicy = {
    owner_principal: "uid:1000:owner",
    deployment_mode: @authority_contracts.DeploymentMode::IsolatedDaemon,
    team_admin_pks: [admin_pk],
    team_quorum_m: 1,
    recovery_authority_pk: None,
  }
  let inst_id = make_bytes16(60)
  let inst_hex = bytes_to_hex(inst_id)
  let t0 = 1796000000L
  let store = TrustStore::new()
  let anchor = store
    .bootstrap_or_resume_master(
      owner,
      policy,
      vault,
      inst_id,
      make_bytes16(61),
      make_bytes16(62),
      t0,
      t0 + MAX_LIFETIME_MASTER_S,
      t0 + 10L,
      default_master_quotas(),
      full_master_rules(),
    )
    .unwrap()
  let master_cert = parse_dreamscape_cert(anchor.anchor_der).unwrap()
  let master_h = vault
    .create_or_resume(owner, "dreamscape-master-" + inst_hex, KeyRole::Master)
    .unwrap()
  let tenant_h = vault
    .create_or_resume(owner, "tenant-crypto-ca", KeyRole::Tenant)
    .unwrap()
  let tenant_der = mint_cert_via_vault(
    owner,
    vault,
    master_h,
    SignerPurpose::MasterIssueSubCa,
    {
      serial: make_bytes16(63),
      subject_id: make_bytes16(64),
      issuer_cn: master_cert.subject_cn,
      issuer_ski: master_cert.ski,
      subject_public_key: tenant_h.public_key,
      not_before_s: t0,
      not_after_s: t0 + MAX_LIFETIME_TENANT_S,
      capabilities: {
        role: PkiRole::Tenant,
        instance_id: inst_id,
        tenant: Some("crypto"),
        namespace_str: Some("tenant:crypto/*"),
        session_id: None,
        quotas: default_tenant_quotas(),
        rules: [
          {
            tenant: Some("crypto"),
            workspace: None,
            kind: ResourceKind::Workspace,
            resource_id: None,
            mask: PFM_READER_PROFILE_MASK | PKI_CAP_CERT_ISSUE,
          },
        ],
      },
      permitted_uri_hosts: [format_uri_host(inst_hex, Some("crypto"))],
    },
  ).unwrap()
  let verifier = store.to_verifier_context().unwrap()
  let registry = EnrollmentRegistry::new()
  let master_signs_before = vault.sign_count_for_role(KeyRole::Master)

  // Enroll TWO sessions independently WITHOUT owner tokens!
  let s1_seed = make_bytes32(610)
  let s1_pk = ed25519_public_key_from_seed(s1_seed).unwrap()
  let s1_id = make_bytes16(610)
  let s1_cap = build_pfm_reader_seat_cap(
    inst_id,
    "crypto",
    Some("ws-selune-crypto"),
    s1_id,
    default_seat_quotas(),
  ).unwrap()
  let t1_id = make_bytes32(620)
  let c1 = make_bytes32(621)
  registry
    .register_ticket({
      ticket_id: t1_id,
      instance_id: inst_id,
      launch_id: "launch-A",
      peer_principal: "uid:2001",
      tenant_id: "crypto",
      enrollment_challenge: c1,
      approved_template: s1_cap,
      expires_utc_s: t0 + 120L,
      consumed: false,
    })
    .unwrap()
  let eb1 : EnrollmentBody = {
    instance_id: inst_id,
    ticket_id: t1_id,
    enrollment_challenge: c1,
    candidate_spki_der: build_ed25519_spki_der(s1_pk).unwrap(),
    requested_scope_sha256: sha256(encode_cap_payload_cbor(s1_cap).unwrap()),
    expires_utc_s: t0 + 120L,
  }
  let sig1 = sign_enrollment_proof_with_seed(s1_seed, eb1).unwrap()
  let (cert1, rec1) = registry
    .enroll_session(
      issuer,
      vault,
      tenant_h,
      SignerPurpose::TenantIssueLeaf,
      [tenant_der, anchor.anchor_der],
      verifier,
      "uid:2001",
      eb1,
      sig1,
      s1_cap,
      make_bytes16(630),
      t0 + 20L,
      600L,
    )
    .unwrap()
  assert_true(registry.has_active_issuance(rec1.cert_sha256_hex))
  assert_true(
    verifier.verify_chain([cert1, tenant_der, anchor.anchor_der], t0 + 25L)
    is Ok(_),
  )

  // Session 2 independently
  let s2_seed = make_bytes32(611)
  let s2_pk = ed25519_public_key_from_seed(s2_seed).unwrap()
  let s2_id = make_bytes16(611)
  let s2_cap = build_pfm_reader_seat_cap(
    inst_id,
    "crypto",
    Some("ws-selune-crypto"),
    s2_id,
    default_seat_quotas(),
  ).unwrap()
  let t2_id = make_bytes32(622)
  let c2 = make_bytes32(623)
  registry
    .register_ticket({
      ticket_id: t2_id,
      instance_id: inst_id,
      launch_id: "launch-B",
      peer_principal: "uid:2002",
      tenant_id: "crypto",
      enrollment_challenge: c2,
      approved_template: s2_cap,
      expires_utc_s: t0 + 120L,
      consumed: false,
    })
    .unwrap()
  let eb2 : EnrollmentBody = {
    instance_id: inst_id,
    ticket_id: t2_id,
    enrollment_challenge: c2,
    candidate_spki_der: build_ed25519_spki_der(s2_pk).unwrap(),
    requested_scope_sha256: sha256(encode_cap_payload_cbor(s2_cap).unwrap()),
    expires_utc_s: t0 + 120L,
  }
  let sig2 = sign_enrollment_proof_with_seed(s2_seed, eb2).unwrap()
  let (_cert2, rec2) = registry
    .enroll_session(
      issuer,
      vault,
      tenant_h,
      SignerPurpose::TenantIssueLeaf,
      [tenant_der, anchor.anchor_der],
      verifier,
      "uid:2002",
      eb2,
      sig2,
      s2_cap,
      make_bytes16(631),
      t0 + 20L,
      600L,
    )
    .unwrap()
  assert_not_eq(rec1.public_key_hex, rec2.public_key_hex)
  assert_eq(vault.sign_count_for_role(KeyRole::Master), master_signs_before)

  // Negative 1: Replayed launch ticket (`t1_id`) rejected!
  match
    registry.enroll_session(
      issuer,
      vault,
      tenant_h,
      SignerPurpose::TenantIssueLeaf,
      [tenant_der, anchor.anchor_der],
      verifier,
      "uid:2001",
      eb1,
      sig1,
      s1_cap,
      make_bytes16(632),
      t0 + 25L,
      600L,
    ) {
    Err(PkiError::TicketReplayed(_)) => ()
    _ => abort("expected replayed ticket rejection")
  }

  // Negative 2: Different public key (ticket 3 signed by s1_seed, but candidate_spki is s2_pk) rejected!
  let t3_id = make_bytes32(624)
  let c3 = make_bytes32(625)
  registry
    .register_ticket({
      ticket_id: t3_id,
      instance_id: inst_id,
      launch_id: "launch-C",
      peer_principal: "uid:2003",
      tenant_id: "crypto",
      enrollment_challenge: c3,
      approved_template: s2_cap,
      expires_utc_s: t0 + 120L,
      consumed: false,
    })
    .unwrap()
  let eb3_mismatch : EnrollmentBody = {
    instance_id: inst_id,
    ticket_id: t3_id,
    enrollment_challenge: c3,
    candidate_spki_der: build_ed25519_spki_der(s2_pk).unwrap(),
    requested_scope_sha256: sha256(encode_cap_payload_cbor(s2_cap).unwrap()),
    expires_utc_s: t0 + 120L,
  }
  let bad_sig3 = sign_enrollment_proof_with_seed(s1_seed, eb3_mismatch).unwrap()
  match
    registry.enroll_session(
      issuer,
      vault,
      tenant_h,
      SignerPurpose::TenantIssueLeaf,
      [tenant_der, anchor.anchor_der],
      verifier,
      "uid:2003",
      eb3_mismatch,
      bad_sig3,
      s2_cap,
      make_bytes16(633),
      t0 + 25L,
      600L,
    ) {
    Err(PkiError::KeyMismatch(_)) => ()
    _ => abort("expected mismatched candidate public key rejection")
  }

  // Negative 3: Revoked parent launch rejected!
  registry.revoke_launch("launch-C")
  let good_sig3 = sign_enrollment_proof_with_seed(s2_seed, eb3_mismatch).unwrap()
  match
    registry.enroll_session(
      issuer,
      vault,
      tenant_h,
      SignerPurpose::TenantIssueLeaf,
      [tenant_der, anchor.anchor_der],
      verifier,
      "uid:2003",
      eb3_mismatch,
      good_sig3,
      s2_cap,
      make_bytes16(634),
      t0 + 25L,
      600L,
    ) {
    Err(PkiError::LaunchRevoked(_)) => ()
    _ => abort("expected revoked parent launch rejection")
  }

  // Renewal with fresh ephemeral key & DOMAIN_RENEW_V1 proof of possession succeeds and deactivates prior record!
  let s1_fresh_seed = make_bytes32(619)
  let s1_fresh_pk = ed25519_public_key_from_seed(s1_fresh_seed).unwrap()
  let rb1 : RenewalBody = {
    instance_id: inst_id,
    prev_cert_sha256: must_hex(rec1.cert_sha256_hex),
    new_spki_der: build_ed25519_spki_der(s1_fresh_pk).unwrap(),
    requested_scope_sha256: sha256(encode_cap_payload_cbor(s1_cap).unwrap()),
    expires_utc_s: t0 + 360L,
  }
  let rsig1 = sign_renewal_proof_with_seed(s1_fresh_seed, rb1).unwrap()
  let (_renewed_der, renewed_rec) = registry
    .renew_session(
      issuer,
      vault,
      tenant_h,
      SignerPurpose::TenantIssueLeaf,
      [tenant_der, anchor.anchor_der],
      verifier,
      rec1.cert_sha256_hex,
      "uid:2001",
      rb1,
      rsig1,
      make_bytes16(635),
      s1_cap,
      t0 + 300L,
      600L,
    )
    .unwrap()
  assert_not_eq(renewed_rec.public_key_hex, rec1.public_key_hex)
  assert_false(registry.has_active_issuance(rec1.cert_sha256_hex))
  assert_true(registry.has_active_issuance(renewed_rec.cert_sha256_hex))

  // Close session 1 -> further renewal MUST fail!
  registry.close_or_revoke_session(rec1.session_id_hex)
  let s1_next_seed = make_bytes32(699)
  let s1_next_pk = ed25519_public_key_from_seed(s1_next_seed).unwrap()
  let rb2 : RenewalBody = {
    instance_id: inst_id,
    prev_cert_sha256: must_hex(renewed_rec.cert_sha256_hex),
    new_spki_der: build_ed25519_spki_der(s1_next_pk).unwrap(),
    requested_scope_sha256: sha256(encode_cap_payload_cbor(s1_cap).unwrap()),
    expires_utc_s: t0 + 420L,
  }
  let rsig2 = sign_renewal_proof_with_seed(s1_next_seed, rb2).unwrap()
  match
    registry.renew_session(
      issuer,
      vault,
      tenant_h,
      SignerPurpose::TenantIssueLeaf,
      [tenant_der, anchor.anchor_der],
      verifier,
      renewed_rec.cert_sha256_hex,
      "uid:2001",
      rb2,
      rsig2,
      make_bytes16(636),
      s1_cap,
      t0 + 350L,
      600L,
    ) {
    Err(PkiError::SessionRevokedOrClosed(_)) => ()
    _ => abort("expected closed session renewal rejection")
  }
}

///|
test "DMT-023: Coordinator CA (pathLen=0) 6-seat PFM-MUSE M1..M6 batch, zero Master sign calls, strict reader caps & mid-batch holder fence" {
  let owner = CallerIdentity::Owner("uid:1000:owner")
  let vault = InMemoryVaultAdapter::new(
    VaultBackendKind::LocalVaultCli,
    "pfm-muse-vault",
    make_bytes32(700),
    owner_principal=Some("uid:1000:owner"),
  )
  let admin_pk = ed25519_public_key_from_seed(make_bytes32(701)).unwrap()
  let policy : OwnerPolicy = {
    owner_principal: "uid:1000:owner",
    deployment_mode: @authority_contracts.DeploymentMode::IsolatedDaemon,
    team_admin_pks: [admin_pk],
    team_quorum_m: 1,
    recovery_authority_pk: None,
  }
  let inst_id = make_bytes16(70)
  let inst_hex = bytes_to_hex(inst_id)
  let t0 = 1796000000L
  let store = TrustStore::new()
  let anchor = store
    .bootstrap_or_resume_master(
      owner,
      policy,
      vault,
      inst_id,
      make_bytes16(71),
      make_bytes16(72),
      t0,
      t0 + MAX_LIFETIME_MASTER_S,
      t0 + 10L,
      default_master_quotas(),
      full_master_rules(),
    )
    .unwrap()
  let master_cert = parse_dreamscape_cert(anchor.anchor_der).unwrap()
  let master_h = vault
    .create_or_resume(owner, "dreamscape-master-" + inst_hex, KeyRole::Master)
    .unwrap()

  // Provision Coordinator CA at Tenant CA tier (`CA=TRUE, pathLen=0`, Name Constraint `pfm.<inst>.dreamscape.invalid`, `tenant:pfm/*`)
  let coord_h = vault
    .create_or_resume(owner, "coordinator-pfm-ca", KeyRole::Coordinator)
    .unwrap()
  let coord_ca_der = mint_cert_via_vault(
    owner,
    vault,
    master_h,
    SignerPurpose::MasterIssueSubCa,
    {
      serial: make_bytes16(73),
      subject_id: make_bytes16(74),
      issuer_cn: master_cert.subject_cn,
      issuer_ski: master_cert.ski,
      subject_public_key: coord_h.public_key,
      not_before_s: t0,
      not_after_s: t0 + MAX_LIFETIME_TENANT_S,
      capabilities: {
        role: PkiRole::Tenant,
        instance_id: inst_id,
        tenant: Some("pfm"),
        namespace_str: Some("tenant:pfm/*"),
        session_id: None,
        quotas: default_tenant_quotas(),
        rules: [
          {
            tenant: Some("pfm"),
            workspace: None,
            kind: ResourceKind::Workspace,
            resource_id: None,
            mask: PFM_READER_PROFILE_MASK | PKI_CAP_CERT_ISSUE,
          },
        ],
      },
      permitted_uri_hosts: [format_uri_host(inst_hex, Some("pfm"))],
    },
  ).unwrap()

  let verifier = store.to_verifier_context().unwrap()
  let registry = EnrollmentRegistry::new()
  let coord_ctx : CoordinatorCaContext = {
    tenant_id: "pfm",
    workspace_id: Some("ws-pfm-muse"),
    coordinator_chain_ders: [coord_ca_der, anchor.anchor_der],
    coordinator_handle: coord_h,
    live_holder_id: "pfm-muse-coord",
    live_holder_epoch: 1L,
    launch_id: "pfm-muse-batch-1",
  }

  // Prepare 6 seats M1..M6 with IDENTICAL initial recall payload bytes to prove delivery digests remain distinct!
  let shared_recall_payload = @utf8.encode(
    "{\"workspace\":\"ws-pfm-muse\",\"generation\":7,\"facts\":[\"F1\",\"F2\"]}",
  )
  let seat_names = ["M1", "M2", "M3", "M4", "M5", "M6"]
  let seat_inputs : Array[SeatLaunchInput] = []
  for i = 0; i < 6; i = i + 1 {
    let seat_seed = make_bytes32(720 + i)
    let seat_pk = ed25519_public_key_from_seed(seat_seed).unwrap()
    let sid = make_bytes16(730 + i)
    let ser = make_bytes16(740 + i)
    let tid = make_bytes32(750 + i)
    let chal = make_bytes32(760 + i)
    let seat_cap = build_pfm_reader_seat_cap(
      inst_id,
      "pfm",
      Some("ws-pfm-muse"),
      sid,
      default_seat_quotas(),
    ).unwrap()
    let eb : EnrollmentBody = {
      instance_id: inst_id,
      ticket_id: tid,
      enrollment_challenge: chal,
      candidate_spki_der: build_ed25519_spki_der(seat_pk).unwrap(),
      requested_scope_sha256: sha256(encode_cap_payload_cbor(seat_cap).unwrap()),
      expires_utc_s: t0 + 80L,
    }
    let sig = sign_enrollment_proof_with_seed(seat_seed, eb).unwrap()
    seat_inputs.push({
      seat_id: seat_names[i],
      peer_principal: "uid:300" + i.to_string(),
      session_id: sid,
      serial: ser,
      ticket_id: tid,
      enrollment_challenge: chal,
      candidate_public_key: seat_pk,
      enrollment_signature: sig,
      initial_recall_payload: shared_recall_payload,
    })
  }

  let master_signs_before = vault.sign_count_for_role(KeyRole::Master)
  let bundles = issue_coordinator_seat_batch(
    coord_ctx,
    registry,
    vault,
    verifier,
    "pfm-muse-coord",
    1L,
    default_seat_quotas(),
    seat_inputs,
    t0 + 20L,
    900L,
  ).unwrap()

  // ZERO Master sign calls during the 6-seat batch!
  assert_eq(vault.sign_count_for_role(KeyRole::Master), master_signs_before)
  assert_eq(vault.sign_count_for_role(KeyRole::Coordinator), 6)
  assert_eq(bundles.length(), 6)

  // Verify 6 distinct keys, certs, leases, delivery digests, active records, and strict reader-only caps!
  vault.lock() // Lock vault to prove every seat verifies offline against pinned anchor!
  for i = 0; i < 6; i = i + 1 {
    let b = bundles[i]
    assert_eq(b.recall_exit_code, 0)
    assert_true(registry.has_active_issuance(b.cert_sha256_hex))
    let verified = verifier
      .verify_chain(
        [b.cert_der, coord_ca_der, anchor.anchor_der],
        t0 + 30L,
        expected_target_role=Some(PkiRole::Session),
      )
      .unwrap()
    let cap = verified.leaf.capabilities
    // Reader operations ALLOWED:
    assert_true(
      cap_authorizes_concrete(
        cap,
        "pfm",
        Some("ws-pfm-muse"),
        ResourceKind::Workspace,
        None,
        PKI_CAP_CONTEXT_RECALL,
      ),
    )
    assert_true(
      cap_authorizes_concrete(
        cap,
        "pfm",
        Some("ws-pfm-muse"),
        ResourceKind::Workspace,
        None,
        PKI_CAP_CONTEXT_HYDRATE,
      ),
    )
    assert_true(
      cap_authorizes_concrete(
        cap,
        "pfm",
        Some("ws-pfm-muse"),
        ResourceKind::Workspace,
        None,
        PKI_CAP_KG_QUERY,
      ),
    )
    // Forbidden seat operations DENIED (`DMT-023` acceptance control):
    let denied_ops = [
      PKI_CAP_CHECKPOINT_WRITE,
      PKI_CAP_CONTEXT_FENCE,
      PKI_CAP_KG_INGEST,
      PKI_CAP_CONTEXT_HANDOFF,
      PKI_CAP_HOLDER_TRANSFER,
      PKI_CAP_CERT_ISSUE,
    ]
    for op in denied_ops {
      assert_false(
        cap_authorizes_concrete(
          cap,
          "pfm",
          Some("ws-pfm-muse"),
          ResourceKind::Workspace,
          None,
          op,
        ),
      )
    }
    // Pairwise uniqueness across all 6 seats!
    for j = 0; j < i; j = j + 1 {
      assert_not_eq(b.public_key_hex, bundles[j].public_key_hex)
      assert_not_eq(b.session_id_hex, bundles[j].session_id_hex)
      assert_not_eq(b.serial_hex, bundles[j].serial_hex)
      assert_not_eq(b.cert_sha256_hex, bundles[j].cert_sha256_hex)
      assert_not_eq(b.lease_id_hex, bundles[j].lease_id_hex)
      assert_not_eq(b.delivery_digest_hex, bundles[j].delivery_digest_hex)
    }
  }

  // Negative control: holder changes mid-batch -> certificate release rejected with HolderChanged!
  vault.unlock()
  let s7_seed = make_bytes32(790)
  let s7_pk = ed25519_public_key_from_seed(s7_seed).unwrap()
  let s7_sid = make_bytes16(791)
  let s7_cap = build_pfm_reader_seat_cap(
    inst_id,
    "pfm",
    Some("ws-pfm-muse"),
    s7_sid,
    default_seat_quotas(),
  ).unwrap()
  let eb7 : EnrollmentBody = {
    instance_id: inst_id,
    ticket_id: make_bytes32(792),
    enrollment_challenge: make_bytes32(793),
    candidate_spki_der: build_ed25519_spki_der(s7_pk).unwrap(),
    requested_scope_sha256: sha256(encode_cap_payload_cbor(s7_cap).unwrap()),
    expires_utc_s: t0 + 80L,
  }
  let sig7 = sign_enrollment_proof_with_seed(s7_seed, eb7).unwrap()
  let mut call_num = 0
  match
    issue_coordinator_seat_batch(
      coord_ctx,
      registry,
      vault,
      verifier,
      "pfm-muse-coord",
      1L,
      default_seat_quotas(),
      [
        {
          seat_id: "M7",
          peer_principal: "uid:3007",
          session_id: s7_sid,
          serial: make_bytes16(794),
          ticket_id: make_bytes32(792),
          enrollment_challenge: make_bytes32(793),
          candidate_public_key: s7_pk,
          enrollment_signature: sig7,
          initial_recall_payload: shared_recall_payload,
        },
      ],
      t0 + 20L,
      900L,
      check_live_holder=fn() {
        call_num = call_num + 1
        if call_num >= 2 {
          // Holder changed between signing and commit!
          Some(("pfm-new-holder", 2L))
        } else {
          Some(("pfm-muse-coord", 1L))
        }
      },
    ) {
    Err(PkiError::HolderChanged(_)) => ()
    _ => abort("expected mid-batch holder change rejection")
  }
}

///|
test "DMT-019: planned dual-signed trust rotation overlap & retirement, backup rollback protection, and independent disaster recovery" {
  let owner = CallerIdentity::Owner("uid:1000:owner")
  let rec_seed = make_bytes32(801)
  let rec_pk = ed25519_public_key_from_seed(rec_seed).unwrap()
  let admin_pk = ed25519_public_key_from_seed(make_bytes32(802)).unwrap()
  let policy : OwnerPolicy = {
    owner_principal: "uid:1000:owner",
    deployment_mode: @authority_contracts.DeploymentMode::IsolatedDaemon,
    team_admin_pks: [admin_pk],
    team_quorum_m: 1,
    recovery_authority_pk: Some(rec_pk),
  }
  let vault = InMemoryVaultAdapter::new(
    VaultBackendKind::LocalVaultCli,
    "dmt019-vault",
    make_bytes32(800),
    owner_principal=Some("uid:1000:owner"),
  )
  let inst_id = make_bytes16(80)
  let inst_hex = bytes_to_hex(inst_id)
  let t0 = 1796000000L
  let store = TrustStore::new()
  let anchor1 = store
    .bootstrap_or_resume_master(
      owner,
      policy,
      vault,
      inst_id,
      make_bytes16(81),
      make_bytes16(82),
      t0,
      t0 + MAX_LIFETIME_MASTER_S,
      t0 + 10L,
      default_master_quotas(),
      full_master_rules(),
    )
    .unwrap()
  assert_eq(store.current_trust_epoch(), 1L)
  let m1_h = vault
    .create_or_resume(owner, "dreamscape-master-" + inst_hex, KeyRole::Master)
    .unwrap()

  // Prepare Replacement Master #2 (planned rotation)
  let m2_h = vault
    .create_or_resume(owner, "dreamscape-master-v2-" + inst_hex, KeyRole::Master)
    .unwrap()
  let m2_spki = build_ed25519_spki_der(m2_h.public_key).unwrap()
  let m2_id = make_bytes16(83)
  let m2_cn = format_subject_cn(PkiRole::Master, bytes_to_hex(m2_id))
  let m2_der = mint_cert_via_vault(
    owner,
    vault,
    m2_h,
    SignerPurpose::MasterSelfSign,
    {
      serial: make_bytes16(84),
      subject_id: m2_id,
      issuer_cn: m2_cn,
      issuer_ski: sha256(m2_spki),
      subject_public_key: m2_h.public_key,
      not_before_s: t0 + 100L,
      not_after_s: t0 + 100L + MAX_LIFETIME_MASTER_S,
      capabilities: {
        role: PkiRole::Master,
        instance_id: inst_id,
        tenant: None,
        namespace_str: None,
        session_id: None,
        quotas: default_master_quotas(),
        rules: full_master_rules(),
      },
      permitted_uri_hosts: [],
    },
  ).unwrap()

  let tr1 : TrustTransitionBody = {
    instance_id: inst_id,
    old_anchor_sha256: sha256(anchor1.anchor_der),
    new_anchor_sha256: sha256(m2_der),
    next_trust_epoch: 2L,
    activate_utc_s: t0 + 100L,
    retire_utc_s: t0 + 1000L,
    policy_sha256: must_hex(policy.digest_hex()),
  }
  let tr1_pre = build_domain_preimage(
    DOMAIN_TRUST_TRANSITION_V1,
    encode_trust_transition_cbor(tr1).unwrap(),
  ).unwrap()
  let sig_old = vault
    .sign(owner, m1_h, SignerPurpose::MasterTrustTransition, tr1_pre)
    .unwrap()
  let sig_new = vault
    .sign(owner, m2_h, SignerPurpose::MasterTrustTransition, tr1_pre)
    .unwrap()
  let _anchor2 = store
    .apply_planned_rotation(owner, tr1, m2_der, sig_old, sig_new, t0 + 100L)
    .unwrap()
  assert_eq(store.current_trust_epoch(), 2L)
  assert_eq(store.active_anchor_fingerprints().length(), 2)

  // During overlap [t0+100, t0+1000): BOTH pinned anchors accepted, unpinned 3rd root REJECTED!
  let v_overlap = store.to_verifier_context().unwrap()
  assert_true(v_overlap.verify_chain([anchor1.anchor_der], t0 + 200L) is Ok(_))
  assert_true(v_overlap.verify_chain([m2_der], t0 + 200L) is Ok(_))
  let unpinned_h = vault
    .create_or_resume(owner, "unpinned-root", KeyRole::Master)
    .unwrap()
  let unpinned_id = make_bytes16(85)
  let unpinned_der = mint_cert_via_vault(
    owner,
    vault,
    unpinned_h,
    SignerPurpose::MasterSelfSign,
    {
      serial: make_bytes16(86),
      subject_id: unpinned_id,
      issuer_cn: format_subject_cn(PkiRole::Master, bytes_to_hex(unpinned_id)),
      issuer_ski: sha256(build_ed25519_spki_der(unpinned_h.public_key).unwrap()),
      subject_public_key: unpinned_h.public_key,
      not_before_s: t0,
      not_after_s: t0 + MAX_LIFETIME_MASTER_S,
      capabilities: {
        role: PkiRole::Master,
        instance_id: inst_id,
        tenant: None,
        namespace_str: None,
        session_id: None,
        quotas: default_master_quotas(),
        rules: full_master_rules(),
      },
      permitted_uri_hosts: [],
    },
  ).unwrap()
  match v_overlap.verify_chain([unpinned_der], t0 + 200L) {
    Err(PkiError::UnpinnedAnchor(_)) => ()
    _ => abort("expected unpinned root rejection during overlap")
  }

  // Durable retirement at t0 + 1000: old anchor1 is removed and REJECTED!
  assert_eq(store.retire_expired_anchors(t0 + 1000L).unwrap(), 1)
  let v_post = store.to_verifier_context().unwrap()
  match v_post.verify_chain([anchor1.anchor_der], t0 + 1010L) {
    Err(PkiError::UnpinnedAnchor(_)) => ()
    _ => abort("expected retired anchor rejection")
  }
  assert_true(v_post.verify_chain([m2_der], t0 + 1010L) is Ok(_))

  // Backup restore rollback protection (`DMT-019`)!
  match store.verify_backup_restore(1L, true) {
    Err(PkiError::TrustEpochRollback(_)) => ()
    _ => abort("expected backup rollback rejection")
  }
  match store.verify_backup_restore(2L, false) {
    Err(PkiError::RuntimeUnavailable(_)) => ()
    _ => abort("expected fail-closed when high-water record unavailable")
  }
  assert_true(store.verify_backup_restore(2L, true) is Ok(_))

  // Lost/compromised Master disaster recovery:
  // Prepare recovery Master #3
  let m3_h = vault
    .create_or_resume(owner, "dreamscape-master-v3-rec", KeyRole::Master)
    .unwrap()
  let m3_id = make_bytes16(87)
  let m3_der = mint_cert_via_vault(
    owner,
    vault,
    m3_h,
    SignerPurpose::MasterSelfSign,
    {
      serial: make_bytes16(88),
      subject_id: m3_id,
      issuer_cn: format_subject_cn(PkiRole::Master, bytes_to_hex(m3_id)),
      issuer_ski: sha256(build_ed25519_spki_der(m3_h.public_key).unwrap()),
      subject_public_key: m3_h.public_key,
      not_before_s: t0 + 1100L,
      not_after_s: t0 + 1100L + MAX_LIFETIME_MASTER_S,
      capabilities: {
        role: PkiRole::Master,
        instance_id: inst_id,
        tenant: None,
        namespace_str: None,
        session_id: None,
        quotas: default_master_quotas(),
        rules: full_master_rules(),
      },
      permitted_uri_hosts: [],
    },
  ).unwrap()
  let tr_rec : TrustTransitionBody = {
    instance_id: inst_id,
    old_anchor_sha256: sha256(m2_der),
    new_anchor_sha256: sha256(m3_der),
    next_trust_epoch: 3L,
    activate_utc_s: t0 + 1100L,
    retire_utc_s: t0 + 1200L,
    policy_sha256: must_hex(policy.digest_hex()),
  }
  let tr_rec_pre = build_domain_preimage(
    DOMAIN_TRUST_TRANSITION_V1,
    encode_trust_transition_cbor(tr_rec).unwrap(),
  ).unwrap()
  let sig_m3 = vault
    .sign(owner, m3_h, SignerPurpose::MasterTrustTransition, tr_rec_pre)
    .unwrap()

  // Compromised old Master #2 CANNOT approve its own replacement!
  let sig_m2_self = vault
    .sign(owner, m2_h, SignerPurpose::MasterTrustTransition, tr_rec_pre)
    .unwrap()
  match
    store.apply_disaster_recovery(
      owner,
      tr_rec,
      m3_der,
      sig_m2_self,
      sig_m3,
      t0 + 1100L,
    ) {
    Err(PkiError::SignatureInvalid(_)) => ()
    _ => abort("expected compromised Master self-recovery rejection")
  }

  // Independent pre-enrolled recovery authority succeeds, advances epoch 2->3, and bumps live_sessions_epoch!
  let sessions_epoch_before = store.live_sessions_epoch()
  let sig_rec = ed25519_sign(rec_seed, tr_rec_pre).unwrap()
  let _anchor3 = store
    .apply_disaster_recovery(
      owner,
      tr_rec,
      m3_der,
      sig_rec,
      sig_m3,
      t0 + 1100L,
    )
    .unwrap()
  assert_eq(store.current_trust_epoch(), 3L)
  assert_eq(store.high_water_epoch(), 3L)
  assert_eq(store.live_sessions_epoch(), sessions_epoch_before + 1L)
  let v_rec = store.to_verifier_context().unwrap()
  match v_rec.verify_chain([m2_der], t0 + 1110L) {
    Err(PkiError::UnpinnedAnchor(_)) => ()
    _ => abort("expected compromised anchor2 immediate eviction")
  }
  assert_true(v_rec.verify_chain([m3_der], t0 + 1110L) is Ok(_))
}

///|
fn bigint_from_le_bytes(b : Bytes) -> BigInt {
  let mut acc = BigInt::from_int(0)
  for i = b.length() - 1; i >= 0; i = i - 1 {
    acc = acc * BigInt::from_int(256) + BigInt::from_int(b[i].to_int())
  }
  acc
}

///|
test "ed25519: mod_l exact canonical reduction differential test against BigInt on extreme boundaries" {
  let l_bytes : FixedArray[Byte] = FixedArray::make(32, b'\x00')
  for i = 0; i < 32; i = i + 1 {
    l_bytes[i] = ed25519_l_bytes[i].to_byte()
  }
  let big_l = bigint_from_le_bytes(Bytes::from_array(l_bytes))
  let cases : Array[Bytes] = [
    Bytes::from_array(FixedArray::make(64, b'\x00')), // 0
    concat_bytes([Bytes::from_array(l_bytes), Bytes::from_array(FixedArray::make(32, b'\x00'))]), // exact L
    Bytes::from_array(FixedArray::make(64, b'\xff')), // 2^512 - 1
    sha512(@utf8.encode("boundary-check-1")),
    sha512(@utf8.encode("boundary-check-2")),
    sha512(@utf8.encode("boundary-check-3")),
  ]
  // Also test L - 1 and L + 1 explicitly!
  let l_minus1 = FixedArray::make(64, b'\x00')
  let l_plus1 = FixedArray::make(64, b'\x00')
  for i = 0; i < 32; i = i + 1 {
    l_minus1[i] = l_bytes[i]
    l_plus1[i] = l_bytes[i]
  }
  l_minus1[0] = (l_minus1[0].to_int() - 1).to_byte()
  l_plus1[0] = (l_plus1[0].to_int() + 1).to_byte()
  cases.push(Bytes::from_array(l_minus1))
  cases.push(Bytes::from_array(l_plus1))

  for c in cases {
    let reduced = scalar_reduce64(c)
    assert_true(scalar_is_canonical(reduced))
    let got_big = bigint_from_le_bytes(reduced)
    let exp_big = bigint_from_le_bytes(c) % big_l
    assert_eq(got_big, exp_big)
  }
}

///|
test "cbor: domain-separated signed envelopes and cross-domain replay rejection" {
  let seed = make_bytes32(901)
  let pk = ed25519_public_key_from_seed(seed).unwrap()
  let body = cbor_encode(
    CborVal::Arr([
      CborVal::Uint(1UL),
      CborVal::ByteStr(make_bytes16(901)),
      CborVal::Text("context:recall"),
    ]),
  )
  let pre = build_domain_preimage(DOMAIN_REQUEST_V1, body).unwrap()
  let sig = ed25519_sign(seed, pre).unwrap()
  let env = encode_signed_envelope(body, sig).unwrap()

  // Correct domain verifies cleanly!
  let (decoded_body, _val) = verify_signed_envelope(env, DOMAIN_REQUEST_V1, pk).unwrap()
  assert_eq(decoded_body, body)

  // Cross-domain replay MUST fail!
  match verify_signed_envelope(env, DOMAIN_APPROVAL_V1, pk) {
    Err(PkiError::SignatureInvalid(_)) => ()
    _ => abort("expected cross-domain replay rejection")
  }
  match verify_signed_envelope(env, DOMAIN_HOLDER_TRANSFER_V1, pk) {
    Err(PkiError::SignatureInvalid(_)) => ()
    _ => abort("expected cross-domain holder-transfer replay rejection")
  }
  // Over-ceiling preimage (>4096 bytes) rejected BEFORE signing/verification!
  let huge = Bytes::from_array(FixedArray::make(4096, b'\x41'))
  match build_domain_preimage(DOMAIN_REQUEST_V1, huge) {
    Err(PkiError::SizeLimitExceeded(_)) => ()
    _ => abort("expected >4096 preimage size rejection")
  }
}

///|
test "der & uri: post-2050 GeneralizedTime, leap-year validation, and strict Dreamscape URI SAN negative controls" {
  // Year 2055-06-15T12:30:45Z MUST encode as GeneralizedTime and round-trip!
  let t2055 = 2696675445L
  let der_t = der_x509_time(t2055).unwrap()
  let elem = DerReader::new(der_t).unwrap().read_tlv().unwrap()
  assert_eq(elem.tag, TAG_GENERALIZED_TIME)
  assert_eq(parse_der_x509_time(elem).unwrap(), t2055)

  // Leap year 2028-02-29 passes; non-leap 2027-02-29 rejected!
  let leap_ok = DerReader::new(
    der_tlv(TAG_UTC_TIME, @utf8.encode("280229000000Z")),
  )
    .unwrap()
    .read_tlv()
    .unwrap()
  assert_true(parse_der_x509_time(leap_ok) is Ok(_))
  let leap_bad = DerReader::new(
    der_tlv(TAG_UTC_TIME, @utf8.encode("270229000000Z")),
  )
    .unwrap()
    .read_tlv()
    .unwrap()
  match parse_der_x509_time(leap_bad) {
    Err(PkiError::DerMalformed(_)) => ()
    _ => abort("expected invalid non-leap Feb 29 rejection")
  }

  // Strict Dreamscape URI SAN negative controls:
  let inst = "0123456789abcdef0123456789abcdef"
  let id = "fedcba9876543210fedcba9876543210"
  let good = "dreamscape://pfm." + inst + ".dreamscape.invalid/session/" + id
  assert_true(parse_dreamscape_uri(good) is Ok(_))
  let bad_uris = [
    "dreamscape://user@pfm." + inst + ".dreamscape.invalid/session/" + id, // userinfo
    "dreamscape://pfm." + inst + ".dreamscape.invalid:443/session/" + id, // port
    "dreamscape://pfm." + inst + ".dreamscape.invalid/session/" + id + "?a=1", // query
    "dreamscape://pfm." + inst + ".dreamscape.invalid/session/" + id + "#frag", // fragment
    "dreamscape://pfm." + inst + ".dreamscape.invalid/session/%61" + id, // percent escape
    "dreamscape://pfm." + inst + ".dreamscape.invalid//session/" + id, // double slash
    "dreamscape://PFM." + inst + ".dreamscape.invalid/session/" + id, // uppercase tenant
    "dreamscape://pfm." + inst + ".dreamscape.invalid/session/FEDCBA9876543210FEDCBA9876543210", // uppercase hex
    "dreamscape://" + inst + ".dreamscape.invalid/session/" + id, // session missing tenant
  ]
  for u in bad_uris {
    match parse_dreamscape_uri(u) {
      Err(PkiError::InvalidInput(_)) => ()
      _ => abort("expected bad Dreamscape URI rejection: " + u)
    }
  }
}

///|
test "RB-07 regression: 6-byte DER 30 84 7f ff ff ff never aborts across verify_certificate_chain, parse_ed25519_spki_der, apply_planned_rotation, and slice_bytes" {
  let crash_vecs : Array[Bytes] = [
    must_hex("30847fffffff"), // exact RB-07 PoC (INT_MAX wraparound)
    must_hex("308480000000"), // 4-byte negative Int wraparound
    must_hex("30837fffff"), // 3-byte length > 2-octet cap
    must_hex("3082ffff"), // 2-byte length > remaining bytes
  ]
  // 1. Direct DER, SPKI, and slice_bytes bounds checks
  for vec in crash_vecs {
    match parse_dreamscape_cert(vec) {
      Err(PkiError::DerMalformed(_)) => ()
      _ => abort("expected clean DerMalformed for hostile DER length vector")
    }
    match parse_ed25519_spki_der(vec) {
      Err(PkiError::DerMalformed(_)) => ()
      _ => abort("expected clean DerMalformed from parse_ed25519_spki_der")
    }
  }
  let sample = must_hex("01020304")
  assert_eq(slice_bytes(sample, -1, 2).length(), 0)
  assert_eq(slice_bytes(sample, 0, -5).length(), 0)
  assert_eq(slice_bytes(sample, 2, 0x7fffffff).length(), 0)
  assert_eq(slice_bytes(sample, 10, 1).length(), 0)
  assert_true(checked_slice_bytes(sample, 2, 0x7fffffff) is Err(_))
  assert_true(checked_slice_bytes(sample, 0, -1) is Err(_))

  // 2. Through verify_certificate_chain and apply_planned_rotation!
  let owner = CallerIdentity::Owner("uid:1000:owner")
  let vault = InMemoryVaultAdapter::new(
    VaultBackendKind::LocalVaultCli,
    "rb07-vault",
    make_bytes32(950),
    owner_principal=Some("uid:1000:owner"),
  )
  let admin_pk = ed25519_public_key_from_seed(make_bytes32(951)).unwrap()
  let policy : OwnerPolicy = {
    owner_principal: "uid:1000:owner",
    deployment_mode: @authority_contracts.DeploymentMode::IsolatedDaemon,
    team_admin_pks: [admin_pk],
    team_quorum_m: 1,
    recovery_authority_pk: None,
  }
  let inst_id = make_bytes16(95)
  let t0 = 1796000000L
  let store = TrustStore::new()
  let anchor = store
    .bootstrap_or_resume_master(
      owner,
      policy,
      vault,
      inst_id,
      make_bytes16(96),
      make_bytes16(97),
      t0,
      t0 + MAX_LIFETIME_MASTER_S,
      t0 + 10L,
      default_master_quotas(),
      full_master_rules(),
    )
    .unwrap()
  let verifier = store.to_verifier_context().unwrap()
  for vec in crash_vecs {
    match verifier.verify_chain([vec, anchor.anchor_der], t0 + 20L) {
      Err(PkiError::DerMalformed(_)) => ()
      _ => abort("expected clean DerMalformed from verify_certificate_chain")
    }
    let tr : TrustTransitionBody = {
      instance_id: inst_id,
      old_anchor_sha256: sha256(anchor.anchor_der),
      new_anchor_sha256: sha256(vec),
      next_trust_epoch: 2L,
      activate_utc_s: t0 + 50L,
      retire_utc_s: t0 + 500L,
      policy_sha256: must_hex(policy.digest_hex()),
    }
    let zero_sig = Bytes::from_array(FixedArray::make(64, b'\x00'))
    match
      store.apply_planned_rotation(
        owner,
        tr,
        vec,
        zero_sig,
        zero_sig,
        t0 + 50L,
      ) {
      Err(PkiError::DerMalformed(_)) => ()
      _ => abort("expected clean DerMalformed from apply_planned_rotation")
    }
  }
}

///|
test "RB-08 regression: renew_session blocks scope/workspace/quota escalation, blocks unproven key, and deactivates prior record" {
  let owner = CallerIdentity::Owner("uid:1000:owner")
  let issuer = CallerIdentity::IssuerService("pfm-issuer")
  let vault = InMemoryVaultAdapter::new(
    VaultBackendKind::LocalVaultCli,
    "rb08-vault",
    make_bytes32(960),
    owner_principal=Some("uid:1000:owner"),
  )
  let admin_pk = ed25519_public_key_from_seed(make_bytes32(961)).unwrap()
  let policy : OwnerPolicy = {
    owner_principal: "uid:1000:owner",
    deployment_mode: @authority_contracts.DeploymentMode::IsolatedDaemon,
    team_admin_pks: [admin_pk],
    team_quorum_m: 1,
    recovery_authority_pk: None,
  }
  let inst_id = make_bytes16(98)
  let inst_hex = bytes_to_hex(inst_id)
  let t0 = 1796000000L
  let store = TrustStore::new()
  let anchor = store
    .bootstrap_or_resume_master(
      owner,
      policy,
      vault,
      inst_id,
      make_bytes16(99),
      make_bytes16(100),
      t0,
      t0 + MAX_LIFETIME_MASTER_S,
      t0 + 10L,
      default_master_quotas(),
      full_master_rules(),
    )
    .unwrap()
  let master_cert = parse_dreamscape_cert(anchor.anchor_der).unwrap()
  let master_h = vault
    .create_or_resume(owner, "dreamscape-master-" + inst_hex, KeyRole::Master)
    .unwrap()
  // Tenant CA holds BROAD coordinator + writer authority across tenant:pfm/* with high tenant quotas!
  let tenant_h = vault.create_or_resume(owner, "pfm-broad-ca", KeyRole::Tenant).unwrap()
  let tenant_der = mint_cert_via_vault(
    owner,
    vault,
    master_h,
    SignerPurpose::MasterIssueSubCa,
    {
      serial: make_bytes16(101),
      subject_id: make_bytes16(102),
      issuer_cn: master_cert.subject_cn,
      issuer_ski: master_cert.ski,
      subject_public_key: tenant_h.public_key,
      not_before_s: t0,
      not_after_s: t0 + MAX_LIFETIME_TENANT_S,
      capabilities: {
        role: PkiRole::Tenant,
        instance_id: inst_id,
        tenant: Some("pfm"),
        namespace_str: Some("tenant:pfm/*"),
        session_id: None,
        quotas: default_tenant_quotas(),
        rules: [
          {
            tenant: Some("pfm"),
            workspace: None,
            kind: ResourceKind::Workspace,
            resource_id: None,
            mask: COORDINATOR_LEAF_MASK | PKI_CAP_CERT_ISSUE,
          },
        ],
      },
      permitted_uri_hosts: [format_uri_host(inst_hex, Some("pfm"))],
    },
  ).unwrap()
  let verifier = store.to_verifier_context().unwrap()
  let reg = EnrollmentRegistry::new()

  // Enroll a narrow reader seat strictly on `ws-alpha` with `PFM_READER_PROFILE_MASK` and `default_seat_quotas()`.
  let seat_seed = make_bytes32(962)
  let seat_pk = ed25519_public_key_from_seed(seat_seed).unwrap()
  let seat_sid = make_bytes16(103)
  let reader_cap = build_pfm_reader_seat_cap(
    inst_id,
    "pfm",
    Some("ws-alpha"),
    seat_sid,
    default_seat_quotas(),
  ).unwrap()
  let tid = make_bytes32(963)
  let chal = make_bytes32(964)
  reg
    .register_ticket({
      ticket_id: tid,
      instance_id: inst_id,
      launch_id: "launch-rb08",
      peer_principal: "uid:2500",
      tenant_id: "pfm",
      enrollment_challenge: chal,
      approved_template: reader_cap,
      expires_utc_s: t0 + 120L,
      consumed: false,
    })
    .unwrap()
  let eb : EnrollmentBody = {
    instance_id: inst_id,
    ticket_id: tid,
    enrollment_challenge: chal,
    candidate_spki_der: build_ed25519_spki_der(seat_pk).unwrap(),
    requested_scope_sha256: sha256(encode_cap_payload_cbor(reader_cap).unwrap()),
    expires_utc_s: t0 + 120L,
  }
  let (_, rec0) = reg
    .enroll_session(
      issuer,
      vault,
      tenant_h,
      SignerPurpose::TenantIssueLeaf,
      [tenant_der, anchor.anchor_der],
      verifier,
      "uid:2500",
      eb,
      sign_enrollment_proof_with_seed(seat_seed, eb).unwrap(),
      reader_cap,
      make_bytes16(104),
      t0 + 20L,
      600L,
    )
    .unwrap()

  let fresh_seed = make_bytes32(965)
  let fresh_pk = ed25519_public_key_from_seed(fresh_seed).unwrap()
  let fresh_spki = build_ed25519_spki_der(fresh_pk).unwrap()

  // (i-a) Escalating reader seat into checkpoint + holder-transfer MUST BE DENIED!
  let escalated_ops_cap : CapPayload = {
    ..reader_cap,
    rules: [
      {
        tenant: Some("pfm"),
        workspace: Some("ws-alpha"),
        kind: ResourceKind::Workspace,
        resource_id: None,
        mask: PFM_READER_PROFILE_MASK |
        PKI_CAP_CHECKPOINT_WRITE |
        PKI_CAP_HOLDER_TRANSFER,
      },
    ],
  }
  let rb_ops : RenewalBody = {
    instance_id: inst_id,
    prev_cert_sha256: must_hex(rec0.cert_sha256_hex),
    new_spki_der: fresh_spki,
    requested_scope_sha256: sha256(encode_cap_payload_cbor(escalated_ops_cap).unwrap()),
    expires_utc_s: t0 + 400L,
  }
  match
    reg.renew_session(
      issuer,
      vault,
      tenant_h,
      SignerPurpose::TenantIssueLeaf,
      [tenant_der, anchor.anchor_der],
      verifier,
      rec0.cert_sha256_hex,
      "uid:2500",
      rb_ops,
      sign_renewal_proof_with_seed(fresh_seed, rb_ops).unwrap(),
      make_bytes16(105),
      escalated_ops_cap,
      t0 + 100L,
      600L,
    ) {
    Err(PkiError::AttenuationViolation(_)) => ()
    _ => abort("expected renewal operation escalation denial")
  }

  // (i-b) Switching workspace `ws-alpha` -> `ws-beta` MUST BE DENIED!
  let other_ws_cap = build_pfm_reader_seat_cap(
    inst_id,
    "pfm",
    Some("ws-beta"),
    seat_sid,
    default_seat_quotas(),
  ).unwrap()
  let rb_ws : RenewalBody = {
    instance_id: inst_id,
    prev_cert_sha256: must_hex(rec0.cert_sha256_hex),
    new_spki_der: fresh_spki,
    requested_scope_sha256: sha256(encode_cap_payload_cbor(other_ws_cap).unwrap()),
    expires_utc_s: t0 + 400L,
  }
  match
    reg.renew_session(
      issuer,
      vault,
      tenant_h,
      SignerPurpose::TenantIssueLeaf,
      [tenant_der, anchor.anchor_der],
      verifier,
      rec0.cert_sha256_hex,
      "uid:2500",
      rb_ws,
      sign_renewal_proof_with_seed(fresh_seed, rb_ws).unwrap(),
      make_bytes16(106),
      other_ws_cap,
      t0 + 100L,
      600L,
    ) {
    Err(PkiError::AttenuationViolation(_)) => ()
    _ => abort("expected renewal workspace escalation denial")
  }

  // (i-c) Raising quotas from seat quota -> tenant quota MUST BE DENIED!
  let higher_q_cap = build_pfm_reader_seat_cap(
    inst_id,
    "pfm",
    Some("ws-alpha"),
    seat_sid,
    default_tenant_quotas(),
  ).unwrap()
  let rb_q : RenewalBody = {
    instance_id: inst_id,
    prev_cert_sha256: must_hex(rec0.cert_sha256_hex),
    new_spki_der: fresh_spki,
    requested_scope_sha256: sha256(encode_cap_payload_cbor(higher_q_cap).unwrap()),
    expires_utc_s: t0 + 400L,
  }
  match
    reg.renew_session(
      issuer,
      vault,
      tenant_h,
      SignerPurpose::TenantIssueLeaf,
      [tenant_der, anchor.anchor_der],
      verifier,
      rec0.cert_sha256_hex,
      "uid:2500",
      rb_q,
      sign_renewal_proof_with_seed(fresh_seed, rb_q).unwrap(),
      make_bytes16(107),
      higher_q_cap,
      t0 + 100L,
      600L,
    ) {
    Err(PkiError::AttenuationViolation(_)) => ()
    _ => abort("expected renewal quota escalation denial")
  }

  // (ii) Unproven candidate key (signed by wrong key `seat_seed` instead of `fresh_seed`) MUST BE DENIED!
  let rb_good : RenewalBody = {
    instance_id: inst_id,
    prev_cert_sha256: must_hex(rec0.cert_sha256_hex),
    new_spki_der: fresh_spki,
    requested_scope_sha256: sha256(encode_cap_payload_cbor(reader_cap).unwrap()),
    expires_utc_s: t0 + 400L,
  }
  let bad_pop = sign_renewal_proof_with_seed(seat_seed, rb_good).unwrap()
  match
    reg.renew_session(
      issuer,
      vault,
      tenant_h,
      SignerPurpose::TenantIssueLeaf,
      [tenant_der, anchor.anchor_der],
      verifier,
      rec0.cert_sha256_hex,
      "uid:2500",
      rb_good,
      bad_pop,
      make_bytes16(108),
      reader_cap,
      t0 + 100L,
      600L,
    ) {
    Err(PkiError::KeyMismatch(_)) => ()
    _ => abort("expected unproven candidate renewal key denial")
  }

  // (iii) Legitimate renewal with valid fresh-key PoP & attenuated scope succeeds AND deactivates prior record!
  let good_pop = sign_renewal_proof_with_seed(fresh_seed, rb_good).unwrap()
  let (_, rec1) = reg
    .renew_session(
      issuer,
      vault,
      tenant_h,
      SignerPurpose::TenantIssueLeaf,
      [tenant_der, anchor.anchor_der],
      verifier,
      rec0.cert_sha256_hex,
      "uid:2500",
      rb_good,
      good_pop,
      make_bytes16(109),
      reader_cap,
      t0 + 100L,
      600L,
    )
    .unwrap()
  assert_false(reg.has_active_issuance(rec0.cert_sha256_hex))
  assert_true(reg.has_active_issuance(rec1.cert_sha256_hex))
  // Re-renewing using the now-inactive prior record MUST BE DENIED!
  let third_seed = make_bytes32(966)
  let rb_replay : RenewalBody = {
    instance_id: inst_id,
    prev_cert_sha256: must_hex(rec0.cert_sha256_hex),
    new_spki_der: build_ed25519_spki_der(
      ed25519_public_key_from_seed(third_seed).unwrap(),
    ).unwrap(),
    requested_scope_sha256: sha256(encode_cap_payload_cbor(reader_cap).unwrap()),
    expires_utc_s: t0 + 400L,
  }
  match
    reg.renew_session(
      issuer,
      vault,
      tenant_h,
      SignerPurpose::TenantIssueLeaf,
      [tenant_der, anchor.anchor_der],
      verifier,
      rec0.cert_sha256_hex,
      "uid:2500",
      rb_replay,
      sign_renewal_proof_with_seed(third_seed, rb_replay).unwrap(),
      make_bytes16(110),
      reader_cap,
      t0 + 120L,
      600L,
    ) {
    Err(PkiError::SessionRevokedOrClosed(_)) => ()
    _ => abort("expected superseded prior record renewal denial")
  }
}

///|
test "RB-09 regression: vault owner auth blocks mallory/forged handles/wrong UID, plus real atomic disk persistence & reopen" {
  let real_uid = pki_os_geteuid()
  let owner = CallerIdentity::Owner("uid:1000:real-owner")
  let mallory = CallerIdentity::Owner("mallory-not-the-owner")
  let salt = make_bytes32(970)
  let vault = InMemoryVaultAdapter::new(
    VaultBackendKind::LocalVaultCli,
    "rb09-vault",
    salt,
    owner_principal=Some("uid:1000:real-owner"),
    required_owner_uid=Some(real_uid),
  )
  let admin_pk = ed25519_public_key_from_seed(make_bytes32(971)).unwrap()
  let policy : OwnerPolicy = {
    owner_principal: "uid:1000:real-owner",
    deployment_mode: @authority_contracts.DeploymentMode::IsolatedDaemon,
    team_admin_pks: [admin_pk],
    team_quorum_m: 1,
    recovery_authority_pk: None,
  }
  let inst_id = make_bytes16(111)
  let inst_hex = bytes_to_hex(inst_id)
  let t0 = 1796000000L

  // 1. Real OS flock + crash after key creation & pending intent persistence + REAL reopen from `/tmp/selune-v030-pki-persist-*`!
  let persist_dir = "/tmp/selune-v030-pki-persist-r1-" +
    pki_os_getpid().to_string()
  cleanup_pki_persist_test_dir(persist_dir)

  let lock_fd = TrustStore::try_acquire_dir_lock(persist_dir).unwrap()
  // Competing opener MUST hit OS EWOULDBLOCK (`BootstrapConflict`)!
  match TrustStore::try_acquire_dir_lock(persist_dir) {
    Err(PkiError::BootstrapConflict(_)) => ()
    _ => abort("expected competing POSIX bootstrap.lock conflict")
  }

  let store1 = TrustStore::new()
  let master_h = store1
    .begin_master_bootstrap(
      owner,
      policy,
      vault,
      inst_id,
      make_bytes16(112),
      make_bytes16(113),
      t0,
      t0 + MAX_LIFETIME_MASTER_S,
      default_master_quotas(),
      full_master_rules(),
    )
    .unwrap()
  // Persist pending intent to disk BEFORE anchor publication, then simulate crash (drop store1 + release OS lock)!
  store1.save_to_dir(persist_dir).unwrap()
  TrustStore::release_dir_lock(lock_fd)

  // Vault caller authentication negative controls (`RB-09`):
  // (a) `Owner("mallory-not-the-owner")` is DENIED on both `create_or_resume` and `sign`!
  match
    vault.create_or_resume(
      mallory,
      "dreamscape-master-" + inst_hex,
      KeyRole::Master,
    ) {
    Err(PkiError::UnauthorizedCaller(_)) => ()
    _ => abort("expected mallory create_or_resume denial")
  }
  match
    vault.sign(
      mallory,
      master_h,
      SignerPurpose::MasterIssueSubCa,
      @utf8.encode("forged-subca-tbs"),
    ) {
    Err(PkiError::UnauthorizedCaller(_)) => ()
    _ => abort("expected mallory sign denial")
  }
  // (b) Forged `OpaqueKeyHandle` constructed from public metadata is DENIED!
  let forged_h : OpaqueKeyHandle = {
    handle_id: "vk-rb09-vault-" +
    bytes_to_hex(slice_bytes(sha256(@utf8.encode(master_h.label)), 0, 8)),
    label: master_h.label,
    backend: master_h.backend,
    key_role: master_h.key_role,
    key_version: master_h.key_version,
    public_key: master_h.public_key,
    spki_sha256_hex: master_h.spki_sha256_hex,
    custody_tag: Bytes::from_array(FixedArray::make(32, b'\x00')),
  }
  match
    vault.sign(
      owner,
      forged_h,
      SignerPurpose::MasterIssueSubCa,
      @utf8.encode("forged-handle-tbs"),
    ) {
    Err(PkiError::UnauthorizedCaller(_)) => ()
    _ => abort("expected forged OpaqueKeyHandle denial")
  }
  // (c) Wrong OS UID pinned on vault is DENIED!
  let wrong_uid_vault = InMemoryVaultAdapter::new(
    VaultBackendKind::LocalVaultCli,
    "rb09-wrong-uid",
    salt,
    owner_principal=Some("uid:1000:real-owner"),
    required_owner_uid=Some(real_uid + 999L),
  )
  match wrong_uid_vault.create_or_resume(owner, "k1", KeyRole::Master) {
    Err(PkiError::UnauthorizedCaller(_)) => ()
    _ => abort("expected OS UID mismatch denial")
  }
  // (d) Vault-side owner auth token gating!
  let tok = make_bytes32(972)
  vault.require_owner_auth_token(tok).unwrap()
  match
    vault.sign(
      owner,
      master_h,
      SignerPurpose::MasterIssueSubCa,
      @utf8.encode("unauthed-tbs"),
    ) {
    Err(PkiError::UnauthorizedCaller(_)) => ()
    _ => abort("expected unauthenticated owner session denial")
  }
  assert_true(vault.authenticate_owner_session(make_bytes32(999)) is Err(_))
  vault.authenticate_owner_session(tok).unwrap()

  // 2. REAL REOPEN after crash: fresh `TrustStore` loaded from disk + fresh `vault2` resumes pending intent!
  let lock_fd2 = TrustStore::try_acquire_dir_lock(persist_dir).unwrap()
  let store2 = TrustStore::load_from_dir(persist_dir).unwrap()
  let vault2 = InMemoryVaultAdapter::new(
    VaultBackendKind::LocalVaultCli,
    "rb09-vault",
    salt,
    owner_principal=Some("uid:1000:real-owner"),
    required_owner_uid=Some(real_uid),
  )
  let anchor = store2
    .bootstrap_or_resume_master(
      owner,
      policy,
      vault2,
      make_bytes16(999), // ignored: durable pending intent wins!
      make_bytes16(998),
      make_bytes16(997),
      t0,
      t0 + MAX_LIFETIME_MASTER_S,
      t0 + 10L,
      default_master_quotas(),
      full_master_rules(),
    )
    .unwrap()
  assert_eq(anchor.instance_id, inst_id)
  assert_eq(
    parse_dreamscape_cert(anchor.anchor_der).unwrap().public_key,
    master_h.public_key,
  )
  store2.save_to_dir(persist_dir).unwrap()
  TrustStore::release_dir_lock(lock_fd2)

  // Reopen fresh `store3` from disk and verify persisted anchor + epoch!
  let store3 = TrustStore::load_from_dir(persist_dir).unwrap()
  assert_eq(store3.current_trust_epoch(), 1L)
  assert_eq(store3.active_anchor_fingerprints()[0], anchor.der_sha256_hex)
  let verifier3 = store3.to_verifier_context().unwrap()
  assert_true(verifier3.verify_chain([anchor.anchor_der], t0 + 20L) is Ok(_))

  // 3. Real `EnrollmentRegistry` persistence across reopen: consumed tickets, used serials, & issued_scope survive restart!
  let m2_h = vault2
    .create_or_resume(owner, "dreamscape-master-" + inst_hex, KeyRole::Master)
    .unwrap()
  let tenant_h = vault2
    .create_or_resume(owner, "rb09-tenant-ca", KeyRole::Tenant)
    .unwrap()
  let master_cert = parse_dreamscape_cert(anchor.anchor_der).unwrap()
  let tenant_der = mint_cert_via_vault(
    owner,
    vault2,
    m2_h,
    SignerPurpose::MasterIssueSubCa,
    {
      serial: make_bytes16(114),
      subject_id: make_bytes16(115),
      issuer_cn: master_cert.subject_cn,
      issuer_ski: master_cert.ski,
      subject_public_key: tenant_h.public_key,
      not_before_s: t0,
      not_after_s: t0 + MAX_LIFETIME_TENANT_S,
      capabilities: {
        role: PkiRole::Tenant,
        instance_id: inst_id,
        tenant: Some("pfm"),
        namespace_str: Some("tenant:pfm/*"),
        session_id: None,
        quotas: default_tenant_quotas(),
        rules: [
          {
            tenant: Some("pfm"),
            workspace: None,
            kind: ResourceKind::Workspace,
            resource_id: None,
            mask: COORDINATOR_LEAF_MASK | PKI_CAP_CERT_ISSUE,
          },
        ],
      },
      permitted_uri_hosts: [format_uri_host(inst_hex, Some("pfm"))],
    },
  ).unwrap()

  let reg1 = EnrollmentRegistry::new()
  let s_seed = make_bytes32(973)
  let s_pk = ed25519_public_key_from_seed(s_seed).unwrap()
  let s_sid = make_bytes16(116)
  let s_cap = build_pfm_reader_seat_cap(
    inst_id,
    "pfm",
    Some("ws-persist"),
    s_sid,
    default_seat_quotas(),
  ).unwrap()
  let tid = make_bytes32(974)
  let chal = make_bytes32(975)
  reg1
    .register_ticket({
      ticket_id: tid,
      instance_id: inst_id,
      launch_id: "launch-persist",
      peer_principal: "uid:4001",
      tenant_id: "pfm",
      enrollment_challenge: chal,
      approved_template: s_cap,
      expires_utc_s: t0 + 120L,
      consumed: false,
    })
    .unwrap()
  let eb : EnrollmentBody = {
    instance_id: inst_id,
    ticket_id: tid,
    enrollment_challenge: chal,
    candidate_spki_der: build_ed25519_spki_der(s_pk).unwrap(),
    requested_scope_sha256: sha256(encode_cap_payload_cbor(s_cap).unwrap()),
    expires_utc_s: t0 + 120L,
  }
  let esig = sign_enrollment_proof_with_seed(s_seed, eb).unwrap()
  let issuer = CallerIdentity::IssuerService("persist-issuer")
  let used_serial = make_bytes16(117)
  let (_, rec_persisted) = reg1
    .enroll_session(
      issuer,
      vault2,
      tenant_h,
      SignerPurpose::TenantIssueLeaf,
      [tenant_der, anchor.anchor_der],
      verifier3,
      "uid:4001",
      eb,
      esig,
      s_cap,
      used_serial,
      t0 + 20L,
      600L,
    )
    .unwrap()
  reg1.save_to_dir(persist_dir).unwrap()

  // Reopen fresh `reg2` from disk!
  let reg2 = EnrollmentRegistry::load_from_dir(persist_dir).unwrap()
  assert_true(reg2.has_active_issuance(rec_persisted.cert_sha256_hex))
  // Consumed ticket replay MUST STILL FAIL after restart!
  match
    reg2.enroll_session(
      issuer,
      vault2,
      tenant_h,
      SignerPurpose::TenantIssueLeaf,
      [tenant_der, anchor.anchor_der],
      verifier3,
      "uid:4001",
      eb,
      esig,
      s_cap,
      make_bytes16(118),
      t0 + 25L,
      600L,
    ) {
    Err(PkiError::TicketReplayed(_)) => ()
    _ => abort("expected persisted consumed ticket replay denial after reopen")
  }
  // Used serial reuse MUST STILL FAIL after restart!
  let fresh2_seed = make_bytes32(976)
  let fresh2_pk = ed25519_public_key_from_seed(fresh2_seed).unwrap()
  let rb_dup_ser : RenewalBody = {
    instance_id: inst_id,
    prev_cert_sha256: must_hex(rec_persisted.cert_sha256_hex),
    new_spki_der: build_ed25519_spki_der(fresh2_pk).unwrap(),
    requested_scope_sha256: sha256(encode_cap_payload_cbor(s_cap).unwrap()),
    expires_utc_s: t0 + 300L,
  }
  match
    reg2.renew_session(
      issuer,
      vault2,
      tenant_h,
      SignerPurpose::TenantIssueLeaf,
      [tenant_der, anchor.anchor_der],
      verifier3,
      rec_persisted.cert_sha256_hex,
      "uid:4001",
      rb_dup_ser,
      sign_renewal_proof_with_seed(fresh2_seed, rb_dup_ser).unwrap(),
      used_serial, // duplicate serial from before restart!
      s_cap,
      t0 + 40L,
      600L,
    ) {
    Err(PkiError::InvalidInput(_)) => ()
    _ => abort("expected persisted used serial rejection after reopen")
  }

  // Test independent `high_water.cbor` rollback protection + bitflip integrity check on disk reload!
  let ep1_bytes = pki_read_file_bounded(
    persist_dir + "/trust_store.cbor",
    MAX_PERSIST_STATE_BYTES,
  )
    .unwrap()
    .unwrap()
  // Advance store3 via planned rotation to epoch 2 and save (advancing high_water.cbor to epoch 2!)
  let m2_rot_h = vault2
    .create_or_resume(owner, "dreamscape-master-rot2-" + inst_hex, KeyRole::Master)
    .unwrap()
  let m2_rot_id = make_bytes16(119)
  let m2_rot_der = mint_cert_via_vault(
    owner,
    vault2,
    m2_rot_h,
    SignerPurpose::MasterSelfSign,
    {
      serial: make_bytes16(118),
      subject_id: m2_rot_id,
      issuer_cn: format_subject_cn(PkiRole::Master, bytes_to_hex(m2_rot_id)),
      issuer_ski: sha256(build_ed25519_spki_der(m2_rot_h.public_key).unwrap()),
      subject_public_key: m2_rot_h.public_key,
      not_before_s: t0 + 100L,
      not_after_s: t0 + 100L + MAX_LIFETIME_MASTER_S,
      capabilities: {
        role: PkiRole::Master,
        instance_id: inst_id,
        tenant: None,
        namespace_str: None,
        session_id: None,
        quotas: default_master_quotas(),
        rules: full_master_rules(),
      },
      permitted_uri_hosts: [],
    },
  ).unwrap()
  let tr_rot : TrustTransitionBody = {
    instance_id: inst_id,
    old_anchor_sha256: sha256(anchor.anchor_der),
    new_anchor_sha256: sha256(m2_rot_der),
    next_trust_epoch: 2L,
    activate_utc_s: t0 + 100L,
    retire_utc_s: t0 + 1000L,
    policy_sha256: must_hex(policy.digest_hex()),
  }
  let tr_pre = build_domain_preimage(
    DOMAIN_TRUST_TRANSITION_V1,
    encode_trust_transition_cbor(tr_rot).unwrap(),
  ).unwrap()
  let _ = store3
    .apply_planned_rotation(
      owner,
      tr_rot,
      m2_rot_der,
      vault2.sign(owner, m2_h, SignerPurpose::MasterTrustTransition, tr_pre).unwrap(),
      vault2
        .sign(owner, m2_rot_h, SignerPurpose::MasterTrustTransition, tr_pre)
        .unwrap(),
      t0 + 100L,
    )
    .unwrap()
  store3.save_to_dir(persist_dir).unwrap()
  // Overwrite trust_store.cbor with old epoch-1 snapshot while high_water.cbor stays at epoch 2 -> TrustEpochRollback!
  pki_atomic_write(persist_dir + "/trust_store.cbor", ep1_bytes).unwrap()
  match TrustStore::load_from_dir(persist_dir) {
    Err(PkiError::TrustEpochRollback(_)) => ()
    _ => abort("expected disk reload rollback rejection against high_water.cbor")
  }
  // Flip one byte in trust_store.cbor -> SHA-256 envelope integrity failure!
  let corrupted : FixedArray[Byte] = FixedArray::make(ep1_bytes.length(), b'\x00')
  for i = 0; i < ep1_bytes.length(); i = i + 1 {
    corrupted[i] = ep1_bytes[i]
  }
  corrupted[ep1_bytes.length() - 1] = (corrupted[ep1_bytes.length() - 1].to_int() ^
    0x01).to_byte()
  pki_atomic_write(persist_dir + "/trust_store.cbor", Bytes::from_array(corrupted)).unwrap()
  match TrustStore::load_from_dir(persist_dir) {
    Err(PkiError::RuntimeUnavailable(_)) => ()
    _ => abort("expected corrupt trust_store.cbor SHA-256 integrity rejection")
  }

  // Verify self-pinning loophole (`pki/vault.mbt:458-459`) is CLOSED:
  // an unpinned vault MUST reject `Owner(...)` mutations instead of letting the first caller pin itself!
  let unpinned_vault = InMemoryVaultAdapter::new(
    VaultBackendKind::LocalVaultCli,
    "rb09-unpinned",
    salt,
  )
  match unpinned_vault.create_or_resume(mallory, "ap-master", KeyRole::Master) {
    Err(PkiError::UnauthorizedCaller(_)) => ()
    _ => abort("expected mallory self-pinning denial on unpinned vault")
  }
  match unpinned_vault.create_or_resume(owner, "ap-master", KeyRole::Master) {
    Err(PkiError::UnauthorizedCaller(_)) => ()
    _ => abort("expected unpinned vault to reject Owner before explicit pin")
  }
  // Only after explicit `pin_owner_policy` can the pinned owner proceed, and mallory stays denied!
  unpinned_vault.pin_owner_policy("uid:1000:real-owner").unwrap()
  let ap_h = unpinned_vault.create_or_resume(owner, "ap-master", KeyRole::Master).unwrap()
  match
    unpinned_vault.sign(
      mallory,
      ap_h,
      SignerPurpose::MasterSelfSign,
      @utf8.encode("tbs"),
    ) {
    Err(PkiError::UnauthorizedCaller(_)) => ()
    _ => abort("expected mallory denial on explicitly pinned vault")
  }

  cleanup_pki_persist_test_dir(persist_dir)
}

///|
test "RB-04 & Note 10 regression: 1-to-1 20-bit projection, flush:delete separation, multi-workspace anti-union, and honest recall_exit_code" {
  // 1. Total 1-to-1 reachability of all 20 frozen service bits (0..19)!
  assert_eq(
    pki_mask_to_contract_mask(VALID_PKI_CAP_MASK),
    @authority_contracts.CAP_ALL_KNOWN_MASK,
  )
  // `flush:delete`-only cert MUST NOT project to `CAP_FLUSH` (`flush:write`)!
  let del_only = pki_mask_to_contract_mask(PKI_CAP_FLUSH_DELETE)
  assert_eq(del_only, @authority_contracts.CAP_FLUSH_DELETE)
  assert_eq(del_only & @authority_contracts.CAP_FLUSH, 0UL)
  let write_only = pki_mask_to_contract_mask(PKI_CAP_FLUSH_WRITE)
  assert_eq(write_only, @authority_contracts.CAP_FLUSH)
  assert_eq(write_only & @authority_contracts.CAP_FLUSH_DELETE, 0UL)
  // Previously unreachable bits 2 and 13..19 are now uniquely reachable!
  assert_eq(
    pki_mask_to_contract_mask(PKI_CAP_CONTEXT_HYDRATE_PUBLISH),
    @authority_contracts.CAP_CONTEXT_HYDRATE_PUBLISH,
  )
  assert_eq(
    pki_mask_to_contract_mask(PKI_CAP_CONTEXT_PIN),
    @authority_contracts.CAP_CONTEXT_PIN,
  )
  assert_eq(
    pki_mask_to_contract_mask(PKI_CAP_KG_RESET),
    @authority_contracts.CAP_KG_RESET,
  )
  assert_eq(
    pki_mask_to_contract_mask(PKI_CAP_PURGE_CACHES),
    @authority_contracts.CAP_PURGE_CACHES,
  )
  assert_eq(
    pki_mask_to_contract_mask(PKI_CAP_MOUNT_REGISTER),
    @authority_contracts.CAP_MOUNT_REGISTER,
  )
  assert_eq(
    pki_mask_to_contract_mask(PKI_CAP_PLAN_APPROVE),
    @authority_contracts.CAP_PLAN_APPROVE,
  )
  assert_eq(
    pki_mask_to_contract_mask(PKI_CAP_PROVIDER_RECOVER),
    @authority_contracts.CAP_PROVIDER_RECOVER,
  )

  // 2. Multi-workspace leaf (`recall` on ws-A, `checkpoint` on ws-B): ZERO cross-workspace leakage!
  let owner = CallerIdentity::Owner("uid:1000:owner")
  let vault = InMemoryVaultAdapter::new(
    VaultBackendKind::LocalVaultCli,
    "rb04-vault",
    make_bytes32(980),
    owner_principal=Some("uid:1000:owner"),
  )
  let admin_pk = ed25519_public_key_from_seed(make_bytes32(981)).unwrap()
  let policy : OwnerPolicy = {
    owner_principal: "uid:1000:owner",
    deployment_mode: @authority_contracts.DeploymentMode::IsolatedDaemon,
    team_admin_pks: [admin_pk],
    team_quorum_m: 1,
    recovery_authority_pk: None,
  }
  let inst_id = make_bytes16(120)
  let inst_hex = bytes_to_hex(inst_id)
  let t0 = 1796000000L
  let store = TrustStore::new()
  let anchor = store
    .bootstrap_or_resume_master(
      owner,
      policy,
      vault,
      inst_id,
      make_bytes16(121),
      make_bytes16(122),
      t0,
      t0 + MAX_LIFETIME_MASTER_S,
      t0 + 10L,
      default_master_quotas(),
      full_master_rules(),
    )
    .unwrap()
  let master_cert = parse_dreamscape_cert(anchor.anchor_der).unwrap()
  let master_h = vault
    .create_or_resume(owner, "dreamscape-master-" + inst_hex, KeyRole::Master)
    .unwrap()
  let tenant_h = vault.create_or_resume(owner, "rb04-tenant", KeyRole::Tenant).unwrap()
  let tenant_der = mint_cert_via_vault(
    owner,
    vault,
    master_h,
    SignerPurpose::MasterIssueSubCa,
    {
      serial: make_bytes16(123),
      subject_id: make_bytes16(124),
      issuer_cn: master_cert.subject_cn,
      issuer_ski: master_cert.ski,
      subject_public_key: tenant_h.public_key,
      not_before_s: t0,
      not_after_s: t0 + MAX_LIFETIME_TENANT_S,
      capabilities: {
        role: PkiRole::Tenant,
        instance_id: inst_id,
        tenant: Some("pfm"),
        namespace_str: Some("tenant:pfm/*"),
        session_id: None,
        quotas: default_tenant_quotas(),
        rules: [
          {
            tenant: Some("pfm"),
            workspace: None,
            kind: ResourceKind::Workspace,
            resource_id: None,
            mask: COORDINATOR_LEAF_MASK | PKI_CAP_CERT_ISSUE,
          },
        ],
      },
      permitted_uri_hosts: [format_uri_host(inst_hex, Some("pfm"))],
    },
  ).unwrap()
  let tenant_cert = parse_dreamscape_cert(tenant_der).unwrap()
  let multi_rules = sort_cap_rules_canonical([
    {
      tenant: Some("pfm"),
      workspace: Some("ws-A"),
      kind: ResourceKind::Workspace,
      resource_id: None,
      mask: PKI_CAP_CONTEXT_RECALL,
    },
    {
      tenant: Some("pfm"),
      workspace: Some("ws-B"),
      kind: ResourceKind::Workspace,
      resource_id: None,
      mask: PKI_CAP_CHECKPOINT_WRITE,
    },
  ]).unwrap()
  let leaf_sid = make_bytes16(125)
  let leaf_pk = ed25519_public_key_from_seed(make_bytes32(982)).unwrap()
  let leaf_der = mint_cert_via_vault(
    CallerIdentity::IssuerService("rb04-issuer"),
    vault,
    tenant_h,
    SignerPurpose::TenantIssueLeaf,
    {
      serial: make_bytes16(126),
      subject_id: leaf_sid,
      issuer_cn: tenant_cert.subject_cn,
      issuer_ski: tenant_cert.ski,
      subject_public_key: leaf_pk,
      not_before_s: t0 + 10L,
      not_after_s: t0 + 610L,
      capabilities: {
        role: PkiRole::Session,
        instance_id: inst_id,
        tenant: Some("pfm"),
        namespace_str: Some("tenant:pfm/*"),
        session_id: Some(leaf_sid),
        quotas: default_seat_quotas(),
        rules: multi_rules,
      },
      permitted_uri_hosts: [],
    },
  ).unwrap()
  let verifier = store.to_verifier_context().unwrap()
  let verified = verifier
    .verify_chain([leaf_der, tenant_der, anchor.anchor_der], t0 + 20L)
    .unwrap()

  // Ambient `to_contract_scope` MUST NOT union ws-A and ws-B!
  assert_eq(verified.to_contract_scope().capability_mask, 0UL)
  // Per-target projection for ws-A gives ONLY `CAP_CONTEXT_RECALL` (NO `CAP_CHECKPOINT`!)
  let scope_a = verified.to_contract_scope_for_target(
    "pfm",
    Some("ws-A"),
    ResourceKind::Workspace,
  )
  assert_eq(scope_a.namespace_prefix, "tenant:pfm/ws-A")
  assert_eq(scope_a.capability_mask, @authority_contracts.CAP_CONTEXT_RECALL)
  assert_eq(scope_a.capability_mask & @authority_contracts.CAP_CHECKPOINT, 0UL)
  assert_false(
    verified.authorizes_concrete(
      "pfm",
      Some("ws-A"),
      ResourceKind::Workspace,
      None,
      PKI_CAP_CHECKPOINT_WRITE,
    ),
  )
  // Per-target projection for ws-B gives ONLY `CAP_CHECKPOINT` (NO `CAP_CONTEXT_RECALL`!)
  let scope_b = verified.to_contract_scope_for_target(
    "pfm",
    Some("ws-B"),
    ResourceKind::Workspace,
  )
  assert_eq(scope_b.namespace_prefix, "tenant:pfm/ws-B")
  assert_eq(scope_b.capability_mask, @authority_contracts.CAP_CHECKPOINT)
  assert_eq(
    scope_b.capability_mask & @authority_contracts.CAP_CONTEXT_RECALL,
    0UL,
  )
  // Unmentioned ws-C gets 0!
  let scope_c = verified.to_contract_scope_for_target(
    "pfm",
    Some("ws-C"),
    ResourceKind::Workspace,
  )
  assert_eq(scope_c.capability_mask, 0UL)

  // 3. Note 10: `verify_seat_initial_recall_delivery` honestly returns non-zero on empty payload or unissued cert!
  let reg_empty = EnrollmentRegistry::new()
  let fake_lease = sha256_hex(@utf8.encode("lease-note10"))
  let empty_payload = Bytes::from_array([])
  assert_eq(
    verify_seat_initial_recall_delivery(
      verifier,
      [leaf_der, tenant_der, anchor.anchor_der],
      reg_empty,
      "M1",
      "pfm",
      Some("ws-A"),
      fake_lease,
      compute_seat_delivery_digest("M1", fake_lease, empty_payload),
      empty_payload,
      t0 + 20L,
    ),
    2, // InvalidInput for empty payload
  )
  let non_empty = @utf8.encode("{\"ok\":true}")
  assert_eq(
    verify_seat_initial_recall_delivery(
      verifier,
      [leaf_der, tenant_der, anchor.anchor_der],
      reg_empty, // cert has NO active issuance record!
      "M1",
      "pfm",
      Some("ws-A"),
      fake_lease,
      compute_seat_delivery_digest("M1", fake_lease, non_empty),
      non_empty,
      t0 + 20L,
    ),
    3, // AuthorizationDenied when issuance record is missing/inactive!
  )
}

///|
test "Note 8 mutation-killer: small-order R=identity with algebraically valid S=k*a mod L rejected by ed25519_verify_strict" {
  // Craft a signature (R, S) where R = identity (0, 1) (order 1, small-order) and
  // S = (k * a) mod L using the true clamped private scalar `a` so the exact cofactorless
  // equation `[S]B == R + [k]A` holds algebraically. Only `point_is_small_order(pt_r)`
  // rejects this signature — killing `if point_is_small_order(pt_r) -> if false` in ed25519_verify_strict.
  let seed = make_bytes32(995)
  let h = sha512(seed)
  let a = clamp_scalar(h)
  let pk = point_encode(point_scalar_mult(point_base(), a))
  let msg = @utf8.encode("note8-small-order-r-killer")
  // Canonical identity point encoding (y = 1, x = 0, sign = 0)
  let r_id = must_hex(
    "0100000000000000000000000000000000000000000000000000000000000000",
  )
  let k_digest = sha512(concat_bytes([r_id, pk, msg]))
  let k = scalar_reduce64(k_digest)
  let acc = FixedArray::make(64, 0L)
  for i = 0; i < 32; i = i + 1 {
    let ki = k[i].to_int64()
    for j = 0; j < 32; j = j + 1 {
      acc[i + j] = acc[i + j] + ki * a[j].to_int64()
    }
  }
  let s = mod_l(acc)
  assert_true(scalar_is_canonical(s))
  // Confirm algebraically that [S]B == R + [k]A holds!
  let pt_r = point_decode_strict(r_id).unwrap()
  let pt_a = point_decode_strict(pk).unwrap()
  assert_true(point_is_small_order(pt_r))
  assert_true(
    point_eq(
      point_scalar_mult(point_base(), s),
      point_add(pt_r, point_scalar_mult(pt_a, k)),
    ),
  )
  let crafted_sig = concat_bytes([r_id, s])
  // Production strict verifier MUST reject small-order R!
  match ed25519_verify_strict(pk, msg, crafted_sig) {
    Err(PkiError::SignatureInvalid(_)) => ()
    _ => abort("expected small-order R=identity rejection in ed25519_verify_strict")
  }
  // Control: honest PureEdDSA signature under same key & message passes!
  let honest_sig = ed25519_sign(seed, msg).unwrap()
  assert_true(ed25519_verify_strict(pk, msg, honest_sig) is Ok(_))
}

///|
test "verify_certificate_chain mutation-killer: forged non-root child cert signature with exact issuer DN & AKI rejected with SignatureInvalid" {
  // Construct Tenant CA & Session leaf whose issuer DN, AKI, Name Constraints, validity, and
  // attenuation ALL match their real parent, ONLY signed by an attacker key.
  // Kills mutating `ed25519_verify_strict(parent.public_key, child.tbs_der, child.signature)` -> `Ok(())` at x509.mbt!
  let owner = CallerIdentity::Owner("uid:1000:owner")
  let vault = InMemoryVaultAdapter::new(
    VaultBackendKind::LocalVaultCli,
    "chainsig-killer-vault",
    make_bytes32(996),
    owner_principal=Some("uid:1000:owner"),
  )
  let admin_pk = ed25519_public_key_from_seed(make_bytes32(997)).unwrap()
  let policy : OwnerPolicy = {
    owner_principal: "uid:1000:owner",
    deployment_mode: @authority_contracts.DeploymentMode::IsolatedDaemon,
    team_admin_pks: [admin_pk],
    team_quorum_m: 1,
    recovery_authority_pk: None,
  }
  let inst_id = make_bytes16(130)
  let inst_hex = bytes_to_hex(inst_id)
  let t0 = 1796000000L
  let store = TrustStore::new()
  let anchor = store
    .bootstrap_or_resume_master(
      owner,
      policy,
      vault,
      inst_id,
      make_bytes16(131),
      make_bytes16(132),
      t0,
      t0 + MAX_LIFETIME_MASTER_S,
      t0 + 10L,
      default_master_quotas(),
      full_master_rules(),
    )
    .unwrap()
  let master_cert = parse_dreamscape_cert(anchor.anchor_der).unwrap()
  let master_h = vault
    .create_or_resume(owner, "dreamscape-master-" + inst_hex, KeyRole::Master)
    .unwrap()
  let verifier = store.to_verifier_context().unwrap()

  // 1. Forged Tenant CA: exact Master issuer_cn & ski, valid profile & attenuation, signed by attacker_seed!
  let attacker_seed = make_bytes32(998)
  let tenant_h = vault.create_or_resume(owner, "real-tenant-ca", KeyRole::Tenant).unwrap()
  let tenant_tpl : CertTemplate = {
    serial: make_bytes16(133),
    subject_id: make_bytes16(134),
    issuer_cn: master_cert.subject_cn,
    issuer_ski: master_cert.ski,
    subject_public_key: tenant_h.public_key,
    not_before_s: t0,
    not_after_s: t0 + MAX_LIFETIME_TENANT_S,
    capabilities: {
      role: PkiRole::Tenant,
      instance_id: inst_id,
      tenant: Some("pfm"),
      namespace_str: Some("tenant:pfm/*"),
      session_id: None,
      quotas: default_tenant_quotas(),
      rules: [
        {
          tenant: Some("pfm"),
          workspace: None,
          kind: ResourceKind::Workspace,
          resource_id: None,
          mask: PFM_READER_PROFILE_MASK | PKI_CAP_CERT_ISSUE,
        },
      ],
    },
    permitted_uri_hosts: [format_uri_host(inst_hex, Some("pfm"))],
  }
  let tenant_tbs = build_dreamscape_tbs(tenant_tpl).unwrap()
  let forged_tenant_sig = ed25519_sign(attacker_seed, tenant_tbs).unwrap()
  let forged_tenant_der = assemble_dreamscape_cert(tenant_tbs, forged_tenant_sig).unwrap()
  match verifier.verify_chain([forged_tenant_der, anchor.anchor_der], t0 + 20L) {
    Err(PkiError::SignatureInvalid(_)) => ()
    _ => abort("expected SignatureInvalid on forged non-root Tenant CA signature")
  }

  // 2. Real Tenant CA + Forged Session leaf: exact Tenant issuer_cn & ski, signed by attacker_seed!
  let real_tenant_der = mint_cert_via_vault(
    owner,
    vault,
    master_h,
    SignerPurpose::MasterIssueSubCa,
    tenant_tpl,
  ).unwrap()
  let real_tenant_cert = parse_dreamscape_cert(real_tenant_der).unwrap()
  let leaf_sid = make_bytes16(135)
  let leaf_pk = ed25519_public_key_from_seed(make_bytes32(999)).unwrap()
  let leaf_tpl : CertTemplate = {
    serial: make_bytes16(136),
    subject_id: leaf_sid,
    issuer_cn: real_tenant_cert.subject_cn,
    issuer_ski: real_tenant_cert.ski,
    subject_public_key: leaf_pk,
    not_before_s: t0 + 10L,
    not_after_s: t0 + 610L,
    capabilities: build_pfm_reader_seat_cap(
      inst_id,
      "pfm",
      Some("ws-pfm"),
      leaf_sid,
      default_seat_quotas(),
    ).unwrap(),
    permitted_uri_hosts: [],
  }
  let leaf_tbs = build_dreamscape_tbs(leaf_tpl).unwrap()
  let forged_leaf_sig = ed25519_sign(attacker_seed, leaf_tbs).unwrap()
  let forged_leaf_der = assemble_dreamscape_cert(leaf_tbs, forged_leaf_sig).unwrap()
  match
    verifier.verify_chain(
      [forged_leaf_der, real_tenant_der, anchor.anchor_der],
      t0 + 20L,
    ) {
    Err(PkiError::SignatureInvalid(_)) => ()
    _ => abort("expected SignatureInvalid on forged Session leaf signature")
  }
}

///|
test "Note 10 mutation-killer & RB-08 expiry: seat-batch empty payload sets recall_exit_code != 0 and renew_session denies expired prior leaf" {
  let owner = CallerIdentity::Owner("uid:1000:owner")
  let vault = InMemoryVaultAdapter::new(
    VaultBackendKind::LocalVaultCli,
    "note10-rb08exp-vault",
    make_bytes32(1010),
    owner_principal=Some("uid:1000:owner"),
  )
  let admin_pk = ed25519_public_key_from_seed(make_bytes32(1011)).unwrap()
  let policy : OwnerPolicy = {
    owner_principal: "uid:1000:owner",
    deployment_mode: @authority_contracts.DeploymentMode::IsolatedDaemon,
    team_admin_pks: [admin_pk],
    team_quorum_m: 1,
    recovery_authority_pk: None,
  }
  let inst_id = make_bytes16(140)
  let inst_hex = bytes_to_hex(inst_id)
  let t0 = 1796000000L
  let store = TrustStore::new()
  let anchor = store
    .bootstrap_or_resume_master(
      owner,
      policy,
      vault,
      inst_id,
      make_bytes16(141),
      make_bytes16(142),
      t0,
      t0 + MAX_LIFETIME_MASTER_S,
      t0 + 10L,
      default_master_quotas(),
      full_master_rules(),
    )
    .unwrap()
  let master_cert = parse_dreamscape_cert(anchor.anchor_der).unwrap()
  let master_h = vault
    .create_or_resume(owner, "dreamscape-master-" + inst_hex, KeyRole::Master)
    .unwrap()
  let coord_h = vault
    .create_or_resume(owner, "coord-note10-ca", KeyRole::Coordinator)
    .unwrap()
  let coord_ca_der = mint_cert_via_vault(
    owner,
    vault,
    master_h,
    SignerPurpose::MasterIssueSubCa,
    {
      serial: make_bytes16(143),
      subject_id: make_bytes16(144),
      issuer_cn: master_cert.subject_cn,
      issuer_ski: master_cert.ski,
      subject_public_key: coord_h.public_key,
      not_before_s: t0,
      not_after_s: t0 + MAX_LIFETIME_TENANT_S,
      capabilities: {
        role: PkiRole::Tenant,
        instance_id: inst_id,
        tenant: Some("pfm"),
        namespace_str: Some("tenant:pfm/*"),
        session_id: None,
        quotas: default_tenant_quotas(),
        rules: [
          {
            tenant: Some("pfm"),
            workspace: None,
            kind: ResourceKind::Workspace,
            resource_id: None,
            mask: PFM_READER_PROFILE_MASK | PKI_CAP_CERT_ISSUE,
          },
        ],
      },
      permitted_uri_hosts: [format_uri_host(inst_hex, Some("pfm"))],
    },
  ).unwrap()
  let verifier = store.to_verifier_context().unwrap()
  let reg = EnrollmentRegistry::new()
  let coord_ctx : CoordinatorCaContext = {
    tenant_id: "pfm",
    workspace_id: Some("ws-note10"),
    coordinator_chain_ders: [coord_ca_der, anchor.anchor_der],
    coordinator_handle: coord_h,
    live_holder_id: "coord-1",
    live_holder_epoch: 1L,
    launch_id: "launch-note10",
  }

  // 1. Note 10 bundle-level mutation killer: seat with empty initial recall payload MUST yield recall_exit_code != 0!
  let s_seed = make_bytes32(1012)
  let s_pk = ed25519_public_key_from_seed(s_seed).unwrap()
  let s_sid = make_bytes16(145)
  let s_cap = build_pfm_reader_seat_cap(
    inst_id,
    "pfm",
    Some("ws-note10"),
    s_sid,
    default_seat_quotas(),
  ).unwrap()
  let tid = make_bytes32(1013)
  let chal = make_bytes32(1014)
  let eb : EnrollmentBody = {
    instance_id: inst_id,
    ticket_id: tid,
    enrollment_challenge: chal,
    candidate_spki_der: build_ed25519_spki_der(s_pk).unwrap(),
    requested_scope_sha256: sha256(encode_cap_payload_cbor(s_cap).unwrap()),
    expires_utc_s: t0 + 80L,
  }
  let bundles = issue_coordinator_seat_batch(
    coord_ctx,
    reg,
    vault,
    verifier,
    "coord-1",
    1L,
    default_seat_quotas(),
    [
      {
        seat_id: "M-empty",
        peer_principal: "uid:5001",
        session_id: s_sid,
        serial: make_bytes16(146),
        ticket_id: tid,
        enrollment_challenge: chal,
        candidate_public_key: s_pk,
        enrollment_signature: sign_enrollment_proof_with_seed(s_seed, eb).unwrap(),
        initial_recall_payload: Bytes::from_array([]), // empty recall payload!
      },
    ],
    t0 + 20L,
    300L, // leaf expires at t0 + 320L
  ).unwrap()
  assert_eq(bundles.length(), 1)
  assert_not_eq(bundles[0].recall_exit_code, 0)
  assert_eq(bundles[0].recall_exit_code, 2)

  // 2. RB-08 renewal expiry check: attempting to renew the leaf at or after prior.not_after_s (t0 + 320L) MUST fail with CertificateExpired!
  let prior_rec = bundles[0].issuance_record
  let fresh_seed = make_bytes32(1015)
  let fresh_pk = ed25519_public_key_from_seed(fresh_seed).unwrap()
  let rb_exp : RenewalBody = {
    instance_id: inst_id,
    prev_cert_sha256: must_hex(prior_rec.cert_sha256_hex),
    new_spki_der: build_ed25519_spki_der(fresh_pk).unwrap(),
    requested_scope_sha256: sha256(encode_cap_payload_cbor(s_cap).unwrap()),
    expires_utc_s: t0 + 900L, // renewal proof itself is NOT expired, ONLY the prior leaf is!
  }
  let rsig_exp = sign_renewal_proof_with_seed(fresh_seed, rb_exp).unwrap()
  // Exactly at prior.not_after_s (t0 + 320L) -> CertificateExpired!
  match
    reg.renew_session(
      CallerIdentity::CoordinatorHolder("coord-1"),
      vault,
      coord_h,
      SignerPurpose::CoordinatorIssueSeat,
      [coord_ca_der, anchor.anchor_der],
      verifier,
      prior_rec.cert_sha256_hex,
      "uid:5001",
      rb_exp,
      rsig_exp,
      make_bytes16(147),
      s_cap,
      t0 + 320L,
      300L,
    ) {
    Err(PkiError::CertificateExpired(_)) => ()
    _ => abort("expected CertificateExpired when renewing at prior.not_after_s")
  }
  // Strictly after prior.not_after_s (t0 + 500L) -> CertificateExpired!
  match
    reg.renew_session(
      CallerIdentity::CoordinatorHolder("coord-1"),
      vault,
      coord_h,
      SignerPurpose::CoordinatorIssueSeat,
      [coord_ca_der, anchor.anchor_der],
      verifier,
      prior_rec.cert_sha256_hex,
      "uid:5001",
      rb_exp,
      rsig_exp,
      make_bytes16(148),
      s_cap,
      t0 + 500L,
      300L,
    ) {
    Err(PkiError::CertificateExpired(_)) => ()
    _ => abort("expected CertificateExpired when renewing after prior.not_after_s")
  }
}

///|
#borrow(path_buf, data)
extern "c" fn wbtest_pki_write_test_script(
  path_buf : Bytes,
  path_len : Int,
  data : Bytes,
  data_len : Int,
) -> Int = "ds_pki_write_test_script"

///|
#borrow(path_buf)
extern "c" fn wbtest_pki_unlink_test_file(path_buf : Bytes, path_len : Int) -> Int = "ds_pki_unlink_test_file"

///|
fn write_pki_test_script(path : String, content : String) -> Result[Unit, PkiError] {
  let pb = @utf8.encode(path)
  let data = @utf8.encode(content)
  if wbtest_pki_write_test_script(pb, pb.length(), data, data.length()) != 0 {
    Err(PkiError::RuntimeUnavailable("failed to write test vault helper script"))
  } else {
    Ok(())
  }
}

///|
fn unlink_pki_test_file(path : String) -> Unit {
  let pb = @utf8.encode(path)
  ignore(wbtest_pki_unlink_test_file(pb, pb.length()))
}

///|
test "SOL-V030-01 & RB-09: ExternalVaultCliAdapter live signing, PureEdDSA check, locked exit-75 fail-closed, restart pubkey persistence, and acquire_dir_lock_blocking" {
  let pid_str = pki_os_getpid().to_string()
  let vault_dir = "/tmp/selune-v030-pki-vault-r3-" + pid_str
  cleanup_pki_persist_test_dir(vault_dir)
  pki_mkdir_p_0700(vault_dir).unwrap()
  let script_path = vault_dir + "/mock_vault.sh"
  let lock_flag_path = vault_dir + "/LOCKED"
  let script_body =
    "#!/bin/sh\n" +
    "set -eu\n" +
    "STATE_DIR=\"$1\"\n" +
    "shift\n" +
    "SUBCMD=\"$1\"\n" +
    "shift\n" +
    "if [ -f \"$STATE_DIR/LOCKED\" ]; then\n" +
    "  exit 75\n" +
    "fi\n" +
    "case \"$SUBCMD\" in\n" +
    "  status)\n" +
    "    exit 0\n" +
    "    ;;\n" +
    "  pubkey)\n" +
    "    LABEL=\"\"\n" +
    "    while [ \"$#\" -gt 0 ]; do\n" +
    "      case \"$1\" in\n" +
    "        --label) LABEL=\"$2\"; shift 2 ;;\n" +
    "        --role) shift 2 ;;\n" +
    "        *) shift ;;\n" +
    "      esac\n" +
    "    done\n" +
    "    KEY_FILE=\"$STATE_DIR/key-${LABEL}.der\"\n" +
    "    if [ ! -f \"$KEY_FILE\" ]; then\n" +
    "      openssl genpkey -algorithm ED25519 -outform DER -out \"$KEY_FILE\" 2>/dev/null\n" +
    "    fi\n" +
    "    openssl pkey -inform DER -in \"$KEY_FILE\" -pubout -outform DER 2>/dev/null | tail -c 32 | od -An -tx1 | tr -d ' \\n'\n" +
    "    printf '\\n'\n" +
    "    ;;\n" +
    "  sign)\n" +
    "    LABEL=\"\"\n" +
    "    while [ \"$#\" -gt 0 ]; do\n" +
    "      case \"$1\" in\n" +
    "        --label) LABEL=\"$2\"; shift 2 ;;\n" +
    "        --role|--purpose) shift 2 ;;\n" +
    "        *) shift ;;\n" +
    "      esac\n" +
    "    done\n" +
    "    KEY_FILE=\"$STATE_DIR/key-${LABEL}.der\"\n" +
    "    [ -f \"$KEY_FILE\" ] || exit 2\n" +
    "    TMP_IN=\"$STATE_DIR/in-$$.bin\"\n" +
    "    cat > \"$TMP_IN\"\n" +
    "    openssl pkeyutl -sign -inkey \"$KEY_FILE\" -keyform DER -rawin -in \"$TMP_IN\" 2>/dev/null | od -An -tx1 | tr -d ' \\n'\n" +
    "    rm -f \"${TMP_IN:?}\"\n" +
    "    printf '\\n'\n" +
    "    ;;\n" +
    "  *)\n" +
    "    exit 2\n" +
    "    ;;\n" +
    "esac\n"
  write_pki_test_script(script_path, script_body).unwrap()

  let real_uid = pki_os_geteuid()
  let owner_str = "uid:" + real_uid.to_string() + ":ext-owner"
  let owner = CallerIdentity::Owner(owner_str)
  let mallory = CallerIdentity::Owner("mallory-not-the-owner")
  let ext_vault = ExternalVaultCliAdapter::new(
    script_path,
    [vault_dir],
    owner_str,
    real_uid,
    [75],
  ).unwrap()

  // 1. Live unlocked status + owner-authorized Master CA bootstrap through external subprocess!
  assert_true(ext_vault.check_status() is Ok(_))
  assert_false(ext_vault.is_locked())
  let admin_pk = ed25519_public_key_from_seed(make_bytes32(1020)).unwrap()
  let policy : OwnerPolicy = {
    owner_principal: owner_str,
    deployment_mode: @authority_contracts.DeploymentMode::IsolatedDaemon,
    team_admin_pks: [admin_pk],
    team_quorum_m: 1,
    recovery_authority_pk: None,
  }
  let inst_id = make_bytes16(150)
  let inst_hex = bytes_to_hex(inst_id)
  let t0 = 1796000000L
  let store = TrustStore::new()
  let anchor = store
    .bootstrap_or_resume_master(
      owner,
      policy,
      ext_vault,
      inst_id,
      make_bytes16(151),
      make_bytes16(152),
      t0,
      t0 + MAX_LIFETIME_MASTER_S,
      t0 + 10L,
      default_master_quotas(),
      full_master_rules(),
    )
    .unwrap()
  let master_cert = parse_dreamscape_cert(anchor.anchor_der).unwrap()
  let master_label = "dreamscape-master-" + inst_hex
  let master_h = ext_vault
    .create_or_resume(owner, master_label, KeyRole::Master)
    .unwrap()
  assert_eq(master_cert.public_key, master_h.public_key)
  assert_eq(ext_vault.sign_count_for_role(KeyRole::Master), 1)
  let verifier = store.to_verifier_context().unwrap()
  assert_true(verifier.verify_chain([anchor.anchor_der], t0 + 15L) is Ok(_))

  // 2. Caller & OS UID enforcement on ExternalVaultCliAdapter:
  match ext_vault.sign(mallory, master_h, SignerPurpose::MasterIssueSubCa, @utf8.encode("tbs")) {
    Err(PkiError::UnauthorizedCaller(_)) => ()
    _ => abort("expected mallory denial on ExternalVaultCliAdapter")
  }
  let wrong_uid_ext = ExternalVaultCliAdapter::new(
    script_path,
    [vault_dir],
    owner_str,
    real_uid + 999L,
    [75],
  ).unwrap()
  match wrong_uid_ext.create_or_resume(owner, master_label, KeyRole::Master) {
    Err(PkiError::UnauthorizedCaller(_)) => ()
    _ => abort("expected wrong OS euid denial on ExternalVaultCliAdapter")
  }

  // 3. Locked external vault (exit 75) MUST fail closed with VaultLocked (exit 1)!
  pki_atomic_write(lock_flag_path, @utf8.encode("locked\n")).unwrap()
  assert_true(ext_vault.is_locked())
  match ext_vault.check_status() {
    Err(PkiError::VaultLocked(_)) => ()
    _ => abort("expected VaultLocked from check_status when exit 75")
  }
  match
    ext_vault.sign(
      owner,
      master_h,
      SignerPurpose::MasterIssueSubCa,
      @utf8.encode("blocked-tbs"),
    ) {
    Err(e) => {
      assert_true(e is PkiError::VaultLocked(_))
      assert_eq(e.exit_code(), 1)
    }
    Ok(_) => abort("expected locked external vault sign denial")
  }
  // Isolated verifier STILL verifies pinned anchor while external vault is locked!
  assert_true(verifier.verify_chain([anchor.anchor_der], t0 + 20L) is Ok(_))

  // 4. Unlock + fresh ExternalVaultCliAdapter (simulating process restart!):
  //    MUST recover the EXACT same persisted public key & sign a valid Tenant CA!
  unlink_pki_test_file(lock_flag_path)
  let ext_vault_restarted = ExternalVaultCliAdapter::new(
    script_path,
    [vault_dir],
    owner_str,
    real_uid,
    [75],
  ).unwrap()
  let resumed_pk = ext_vault_restarted
    .get_public_key(owner, master_label, KeyRole::Master)
    .unwrap()
  assert_eq(resumed_pk, master_h.public_key)
  let resumed_master_h = ext_vault_restarted
    .create_or_resume(owner, master_label, KeyRole::Master)
    .unwrap()
  let tenant_h = ext_vault_restarted
    .create_or_resume(owner, "ext-tenant-pfm", KeyRole::Tenant)
    .unwrap()
  let tenant_der = mint_cert_via_vault(
    owner,
    ext_vault_restarted,
    resumed_master_h,
    SignerPurpose::MasterIssueSubCa,
    {
      serial: make_bytes16(153),
      subject_id: make_bytes16(154),
      issuer_cn: master_cert.subject_cn,
      issuer_ski: master_cert.ski,
      subject_public_key: tenant_h.public_key,
      not_before_s: t0,
      not_after_s: t0 + MAX_LIFETIME_TENANT_S,
      capabilities: {
        role: PkiRole::Tenant,
        instance_id: inst_id,
        tenant: Some("pfm"),
        namespace_str: Some("tenant:pfm/*"),
        session_id: None,
        quotas: default_tenant_quotas(),
        rules: [
          {
            tenant: Some("pfm"),
            workspace: None,
            kind: ResourceKind::Workspace,
            resource_id: None,
            mask: PFM_READER_PROFILE_MASK | PKI_CAP_CERT_ISSUE,
          },
        ],
      },
      permitted_uri_hosts: [format_uri_host(inst_hex, Some("pfm"))],
    },
  ).unwrap()
  assert_true(
    verifier.verify_chain([tenant_der, anchor.anchor_der], t0 + 25L) is Ok(_),
  )

  // 5. Blocking OS flock helper (`TrustStore::acquire_dir_lock_blocking`):
  let lfd1 = TrustStore::acquire_dir_lock_blocking(vault_dir, 500).unwrap()
  // Competing acquisition with short timeout times out cleanly with BootstrapConflict!
  match TrustStore::acquire_dir_lock_blocking(vault_dir, 40) {
    Err(PkiError::BootstrapConflict(_)) => ()
    _ => abort("expected acquire_dir_lock_blocking timeout while lock held")
  }
  TrustStore::release_dir_lock(lfd1)
  // After release, blocking acquisition immediately succeeds!
  let lfd2 = TrustStore::acquire_dir_lock_blocking(vault_dir, 500).unwrap()
  TrustStore::release_dir_lock(lfd2)

  cleanup_pki_persist_test_dir(vault_dir)
}
