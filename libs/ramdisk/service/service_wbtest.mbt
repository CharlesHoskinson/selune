///|
/// Comprehensive positive and adversarial whitebox test suite for `libs/ramdisk/service/`.
/// Covers `DMT-007..009`, `DMT-014..015`, `DMT-017..018`, `DMT-020`, `DMT-024`, `DMT-031`,
/// RFC 8032 PureEdDSA vectors, real Linux AF_UNIX + SO_PEERCRED, and SQLite3 WAL crash recovery.

///|
let test_scratch_dir : String = "/tmp/selune-v030-service-wbtest"

///|
fn ensure_test_dir() -> Unit {
  let _ = fs_mkdir_p(test_scratch_dir, 0o700)
}

///|
fn cleanup_test_files(db_path : String, hw_path : String) -> Unit {
  fs_remove_sqlite_files(db_path)
  fs_unlink(hw_path)
}

///|
fn make_fixed_bytes(len : Int, fill : Byte) -> Bytes {
  Bytes::makei(len, fn(i) { ((fill.to_int() + i) & 0xFF).to_byte() })
}

///|
fn make_test_seed(tag : Int) -> Bytes {
  sha256_bytes(str_to_utf8("selune-v030-service-seed-" + tag.to_string()))
}

///|
fn default_test_limits() -> @contracts.TenantLimits {
  {
    max_bytes: 1_048_576L,
    max_inodes: 1024L,
    max_pinned_generations: 8,
    max_lease_turns: 20,
    max_lease_tokens: 100_000L,
    max_lease_ttl_ms: 900_000L,
  }
}

///|
/// Whitebox-test-only fixture helper for legacy DMT unit tests (removed from production `service.mbt`, `RB-01`).
fn DreamscapeService::enroll_cert(
  self : DreamscapeService,
  cert : EnrolledCert,
) -> Result[Unit, ServiceDenial] {
  if cert.public_key.length() != 32 {
    return Err(
      make_denial(
        @contracts.DenialCode::InvalidInput,
        "INVALID_PUBLIC_KEY",
        "enrolled Ed25519 public key must be 32 bytes",
      ),
    )
  }
  if (cert.scope.capability_mask & @contracts.CAP_ALL_KNOWN_MASK.lnot()) != 0UL {
    return Err(
      make_denial(
        @contracts.DenialCode::InvalidInput,
        "UNKNOWN_CAPABILITY_BIT",
        "certificate contains unknown capability bits",
      ),
    )
  }
  if cert.issuer_ca_sha256_hex.length() > 0 {
    match self.lookup_cert(cert.issuer_ca_sha256_hex) {
      Some(parent) =>
        if self.is_cert_or_chain_revoked(parent) {
          return Err(
            make_denial(
              @contracts.DenialCode::AuthorizationDenied,
              "ISSUER_CA_REVOKED",
              "issuing CA is revoked",
            ),
          )
        }
      None =>
        return Err(
          make_denial(
            @contracts.DenialCode::AuthorizationDenied,
            "ISSUER_CA_NOT_ENROLLED",
            "non-root certificate issuer CA must be enrolled first",
          ),
        )
    }
  }
  match self.insert_enrolled_cert_tx(cert) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  if cert.scope.role == @contracts.CertRole::SessionLeaf &&
    !cert.is_approval_leaf &&
    cert.session_id_hex.length() > 0 {
    let ws = extract_workspace_from_namespace(cert.scope.namespace_prefix)
    match
      self.ensure_session_row(
        cert.session_id_hex,
        cert.scope.tenant_id,
        ws,
        cert.launch_id,
      ) {
      Ok(_) => ()
      Err(e) => return Err(e)
    }
  }
  Ok(())
}

///|
/// Whitebox-test-only fixture helper for legacy DMT unit tests (removed from production `service.mbt`, `RB-13`).
fn DreamscapeService::issue_recall_lease(
  self : DreamscapeService,
  cert_sha256_hex : String,
  peer : PeerCredentials,
  launch_id : String,
  workspace_id : String,
  packet_digest_hex : String,
  now_utc_s : Int64,
  now_mono_ms : Int64,
) -> Result[FreshnessLeaseRecord, ServiceDenial] {
  match self.check_authority_available(now_utc_s) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  let cert = match self.lookup_cert(cert_sha256_hex) {
    Some(c) => c
    None =>
      return Err(
        make_denial(
          @contracts.DenialCode::AuthorizationDenied,
          "CERT_UNKNOWN",
          "certificate not enrolled",
        ),
      )
  }
  if cert.scope.role != @contracts.CertRole::SessionLeaf || cert.is_approval_leaf {
    return Err(
      make_denial(
        @contracts.DenialCode::AuthorizationDenied,
        "CERT_ROLE_INVALID",
        "only session leaves can obtain freshness leases",
      ),
    )
  }
  if cert.bound_uid != peer.uid || cert.bound_gid != peer.gid {
    return Err(
      make_denial(
        @contracts.DenialCode::AuthorizationDenied,
        "PEER_CREDENTIAL_MISMATCH",
        "SO_PEERCRED mismatch on recall lease issuance",
      ),
    )
  }
  if cert.launch_id != launch_id {
    return Err(
      make_denial(
        @contracts.DenialCode::AuthorizationDenied,
        "LAUNCH_MISMATCH",
        "launch identity mismatch on recall lease issuance",
      ),
    )
  }
  let target : ConcreteTarget = {
    tenant: cert.scope.tenant_id,
    workspace: Some(workspace_id),
    kind: TARGET_KIND_WORKSPACE,
    resource_id: None,
  }
  match validate_concrete_target(target) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  let chain = match
    self.verify_chain_revocation_and_freshness(
      cert,
      now_utc_s,
      "CREDENTIAL_REVOKED",
    ) {
    Ok(c) => c
    Err(e) => return Err(e)
  }
  match
    self.authorize_chain_for_target_op(
      chain,
      target,
      { capability_bit: 0, command_verb: "context:recall" },
      "SCOPE_DENIED",
    ) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  let now_utc_ms = now_utc_s * 1000L
  if now_utc_ms < cert.scope.not_before_ms ||
    now_utc_ms >= cert.scope.not_after_ms {
    return Err(
      make_denial(
        @contracts.DenialCode::AuthorizationDenied,
        "CERT_EXPIRED_OR_NOT_YET_VALID",
        "certificate outside validity interval",
      ),
    )
  }
  match
    self.ensure_session_row(
      cert.session_id_hex,
      cert.scope.tenant_id,
      workspace_id,
      launch_id,
    ) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  let sess = match self.load_session(cert.session_id_hex) {
    Some(s) => s
    None =>
      return Err(
        make_denial(
          @contracts.DenialCode::RuntimeUnavailable,
          "SESSION_LOAD_FAILED",
          "failed to load session state",
        ),
      )
  }
  if sess.closed {
    return Err(
      make_denial(
        @contracts.DenialCode::AuthorizationDenied,
        "SESSION_CLOSED",
        "closed session cannot renew or obtain recall lease",
      ),
    )
  }
  if sess.compaction_pending {
    return Err(
      make_denial(
        @contracts.DenialCode::LeaseFreshnessDenied,
        "COMPACTION_IN_PROGRESS",
        "recall blocked until matching post_compact completes",
      ),
    )
  }
  let ws = match self.load_workspace(cert.scope.tenant_id, workspace_id) {
    Some(w) => w
    None =>
      return Err(
        make_denial(
          @contracts.DenialCode::InvalidInput,
          "WORKSPACE_NOT_FOUND",
          "workspace not registered",
        ),
      )
  }
  self.persist_new_lease_tx(
    cert,
    peer,
    launch_id,
    workspace_id,
    packet_digest_hex,
    sess,
    ws,
    now_utc_s,
    now_mono_ms,
    None,
  )
}

///|
struct TestFixture {
  db_path : String
  hw_path : String
  instance_id : Bytes
  boot_id : String
  policy_digest : String
  now_s : Int64
  now_mono : Int64
  peer : PeerCredentials
  ca_kp : Ed25519Keypair
  ca_cert_bytes : Bytes
  ca_cert_hex : String
  approval_kp : Ed25519Keypair
  approval_cert_bytes : Bytes
  approval_cert_hex : String
  codex_kp : Ed25519Keypair
  codex_cert_bytes : Bytes
  codex_cert_hex : String
  codex_session_id : Bytes
  codex_session_hex : String
  muse_kp : Ed25519Keypair
  muse_cert_bytes : Bytes
  muse_cert_hex : String
  muse_spki_hex : String
  muse_session_id : Bytes
  reader_kp : Ed25519Keypair
  reader_cert_bytes : Bytes
  reader_cert_hex : String
  reader_session_id : Bytes
  reader_session_hex : String
  init_k15_head : Bytes
  init_plan : Bytes
  init_rev : Bytes
  svc : DreamscapeService
}

///|
fn build_fixture(name : String) -> TestFixture {
  ensure_test_dir()
  let db_path = test_scratch_dir + "/" + name + ".sqlite"
  let hw_path = test_scratch_dir + "/" + name + ".hwm"
  cleanup_test_files(db_path, hw_path)

  let instance_id = make_fixed_bytes(16, b'\x11')
  let boot_id = os_boot_id()
  let policy_digest = sha256_hex("policy-v0.3.0")
  let now_s = 1_795_000_000L
  let now_mono = 500_000L
  let peer = os_current_peer()

  let svc = match
    DreamscapeService::open(
      db_path,
      hw_path,
      instance_id,
      boot_id,
      policy_digest,
      now_s,
      DEFAULT_MAX_REVOCATION_SYNC_AGE_S,
    ) {
    Ok(s) => s
    Err(e) => abort("fixture open failed: " + e.error_code + " " + e.redacted_message)
  }

  let ca_kp = match ed25519_keypair_from_seed(make_test_seed(1)) {
    Ok(k) => k
    Err(e) => abort(e)
  }
  let ca_spki = match ed25519_spki_der(ca_kp.public_key) {
    Ok(b) => b
    Err(e) => abort(e)
  }
  let ca_cert_bytes = sha256_bytes(concat_bytes([str_to_utf8("cert:pfm-tenant-ca"), ca_spki]))
  let ca_cert_hex = bytes_to_hex(ca_cert_bytes)

  let approval_kp = match ed25519_keypair_from_seed(make_test_seed(2)) {
    Ok(k) => k
    Err(e) => abort(e)
  }
  let approval_spki = match ed25519_spki_der(approval_kp.public_key) {
    Ok(b) => b
    Err(e) => abort(e)
  }
  let approval_cert_bytes = sha256_bytes(concat_bytes([str_to_utf8("cert:owner-approval"), approval_spki]))
  let approval_cert_hex = bytes_to_hex(approval_cert_bytes)

  let codex_kp = match ed25519_keypair_from_seed(make_test_seed(3)) {
    Ok(k) => k
    Err(e) => abort(e)
  }
  let codex_spki = match ed25519_spki_der(codex_kp.public_key) {
    Ok(b) => b
    Err(e) => abort(e)
  }
  let codex_spki_hex = sha256_bytes_hex(codex_spki)
  let codex_cert_bytes = sha256_bytes(concat_bytes([str_to_utf8("cert:pfm-codex"), codex_spki]))
  let codex_cert_hex = bytes_to_hex(codex_cert_bytes)
  let codex_session_id = make_fixed_bytes(16, b'\x21')
  let codex_session_hex = bytes_to_hex(codex_session_id)

  let muse_kp = match ed25519_keypair_from_seed(make_test_seed(4)) {
    Ok(k) => k
    Err(e) => abort(e)
  }
  let muse_spki = match ed25519_spki_der(muse_kp.public_key) {
    Ok(b) => b
    Err(e) => abort(e)
  }
  let muse_spki_hex = sha256_bytes_hex(muse_spki)
  let muse_cert_bytes = sha256_bytes(concat_bytes([str_to_utf8("cert:pfm-muse"), muse_spki]))
  let muse_cert_hex = bytes_to_hex(muse_cert_bytes)
  let muse_session_id = make_fixed_bytes(16, b'\x31')
  let muse_session_hex = bytes_to_hex(muse_session_id)

  let reader_kp = match ed25519_keypair_from_seed(make_test_seed(5)) {
    Ok(k) => k
    Err(e) => abort(e)
  }
  let reader_spki = match ed25519_spki_der(reader_kp.public_key) {
    Ok(b) => b
    Err(e) => abort(e)
  }
  let reader_cert_bytes = sha256_bytes(concat_bytes([str_to_utf8("cert:pfm-seat-m1"), reader_spki]))
  let reader_cert_hex = bytes_to_hex(reader_cert_bytes)
  let reader_session_id = make_fixed_bytes(16, b'\x41')
  let reader_session_hex = bytes_to_hex(reader_session_id)

  let nb_ms = (now_s - 600L) * 1000L
  let na_ms = (now_s + 3600L) * 1000L
  let lims = default_test_limits()
  let writer_caps = @contracts.CAP_CONTEXT_RECALL |
    @contracts.CAP_CONTEXT_HYDRATE_READ |
    @contracts.CAP_CONTEXT_HYDRATE_PUBLISH |
    @contracts.CAP_KG_QUERY |
    @contracts.CAP_KG_INGEST |
    @contracts.CAP_CHECKPOINT |
    @contracts.CAP_FENCE |
    @contracts.CAP_HANDOFF |
    @contracts.CAP_FLUSH |
    @contracts.CAP_ISSUE_SEAT |
    @contracts.CAP_HOLDER_TRANSFER |
    @contracts.CAP_REVOKE |
    CAP_CONTEXT_PIN |
    CAP_KG_RESET |
    CAP_FLUSH_DELETE |
    CAP_PURGE_CACHES |
    CAP_MOUNT_REGISTER |
    CAP_PROVIDER_RECOVER

  let _ = svc.enroll_cert({
    cert_sha256_hex: ca_cert_hex,
    spki_sha256_hex: sha256_bytes_hex(ca_spki),
    public_key: ca_kp.public_key,
    issuer_ca_sha256_hex: "",
    issuer_ski_serial: "ca-ski:0001",
    scope: {
      instance_id_hex: bytes_to_hex(instance_id),
      tenant_id: "pfm",
      namespace_prefix: "tenant:pfm/*",
      role: @contracts.CertRole::TenantCa,
      path_len: 0,
      capability_mask: writer_caps,
      limits: lims,
      not_before_ms: nb_ms,
      not_after_ms: na_ms,
    },
    bound_uid: peer.uid,
    bound_gid: peer.gid,
    launch_id: "launch-ca",
    session_id_hex: "",
    is_approval_leaf: false,
    is_revoker: true,
  })
  let _ = svc.enroll_cert({
    cert_sha256_hex: approval_cert_hex,
    spki_sha256_hex: sha256_bytes_hex(approval_spki),
    public_key: approval_kp.public_key,
    issuer_ca_sha256_hex: ca_cert_hex,
    issuer_ski_serial: "ca-ski:0002",
    scope: {
      instance_id_hex: bytes_to_hex(instance_id),
      tenant_id: "pfm",
      namespace_prefix: "tenant:pfm/*",
      role: @contracts.CertRole::SessionLeaf,
      path_len: 0,
      capability_mask: CAP_PLAN_APPROVE,
      limits: lims,
      not_before_ms: nb_ms,
      not_after_ms: na_ms,
    },
    bound_uid: peer.uid,
    bound_gid: peer.gid,
    launch_id: "launch-owner",
    session_id_hex: "",
    is_approval_leaf: true,
    is_revoker: true,
  })
  let _ = svc.enroll_cert({
    cert_sha256_hex: codex_cert_hex,
    spki_sha256_hex: codex_spki_hex,
    public_key: codex_kp.public_key,
    issuer_ca_sha256_hex: ca_cert_hex,
    issuer_ski_serial: "ca-ski:0010",
    scope: {
      instance_id_hex: bytes_to_hex(instance_id),
      tenant_id: "pfm",
      namespace_prefix: "tenant:pfm/pfm",
      role: @contracts.CertRole::SessionLeaf,
      path_len: 0,
      capability_mask: writer_caps,
      limits: lims,
      not_before_ms: nb_ms,
      not_after_ms: na_ms,
    },
    bound_uid: peer.uid,
    bound_gid: peer.gid,
    launch_id: "launch-codex-0",
    session_id_hex: codex_session_hex,
    is_approval_leaf: false,
    is_revoker: true,
  })
  let _ = svc.enroll_cert({
    cert_sha256_hex: muse_cert_hex,
    spki_sha256_hex: muse_spki_hex,
    public_key: muse_kp.public_key,
    issuer_ca_sha256_hex: ca_cert_hex,
    issuer_ski_serial: "ca-ski:0011",
    scope: {
      instance_id_hex: bytes_to_hex(instance_id),
      tenant_id: "pfm",
      namespace_prefix: "tenant:pfm/pfm",
      role: @contracts.CertRole::SessionLeaf,
      path_len: 0,
      capability_mask: writer_caps,
      limits: lims,
      not_before_ms: nb_ms,
      not_after_ms: na_ms,
    },
    bound_uid: peer.uid,
    bound_gid: peer.gid,
    launch_id: "launch-muse-1",
    session_id_hex: muse_session_hex,
    is_approval_leaf: false,
    is_revoker: false,
  })
  let _ = svc.enroll_cert({
    cert_sha256_hex: reader_cert_hex,
    spki_sha256_hex: sha256_bytes_hex(reader_spki),
    public_key: reader_kp.public_key,
    issuer_ca_sha256_hex: ca_cert_hex,
    issuer_ski_serial: "ca-ski:0020",
    scope: {
      instance_id_hex: bytes_to_hex(instance_id),
      tenant_id: "pfm",
      namespace_prefix: "tenant:pfm/pfm",
      role: @contracts.CertRole::SessionLeaf,
      path_len: 0,
      capability_mask: @contracts.CAP_READER_PROFILE_MASK,
      limits: lims,
      not_before_ms: nb_ms,
      not_after_ms: na_ms,
    },
    bound_uid: peer.uid,
    bound_gid: peer.gid,
    launch_id: "launch-seat-m1",
    session_id_hex: reader_session_hex,
    is_approval_leaf: false,
    is_revoker: false,
  })

  let init_k15_head = sha256_bytes(str_to_utf8("k15-genesis-pfm"))
  let init_plan = sha256_bytes(str_to_utf8("reviewed-plan-v1"))
  let init_rev = sha256_bytes(str_to_utf8("target-rev-v1"))
  let _ = svc.register_workspace({
    tenant_id: "pfm",
    workspace_id: "pfm",
    active_holder_id: "pfm-codex",
    holder_epoch: 0L,
    k15_head_sha256_hex: bytes_to_hex(init_k15_head),
    active_writer_cert_hex: codex_cert_hex,
    active_writer_spki_hex: codex_spki_hex,
    signing_delegation_active: true,
    generation: 1L,
    target_revision_hex: bytes_to_hex(init_rev),
    live_plan_hex: bytes_to_hex(init_plan),
    used_bytes: 0L,
    used_inodes: 0L,
    effect_count: 0L,
  })

  {
    db_path,
    hw_path,
    instance_id,
    boot_id,
    policy_digest,
    now_s,
    now_mono,
    peer,
    ca_kp,
    ca_cert_bytes,
    ca_cert_hex,
    approval_kp,
    approval_cert_bytes,
    approval_cert_hex,
    codex_kp,
    codex_cert_bytes,
    codex_cert_hex,
    codex_session_id,
    codex_session_hex,
    muse_kp,
    muse_cert_bytes,
    muse_cert_hex,
    muse_spki_hex,
    muse_session_id,
    reader_kp,
    reader_cert_bytes,
    reader_cert_hex,
    reader_session_id,
    reader_session_hex,
    init_k15_head,
    init_plan,
    init_rev,
    svc,
  }
}

///|
fn make_canonical_args(tag : String) -> Bytes {
  match cbor_encode(CborValue::CArray([CborValue::CText(tag)])) {
    Ok(b) => b
    Err(e) => abort(e)
  }
}

///|
fn issue_conn_challenge(
  svc : DreamscapeService,
  peer : PeerCredentials,
  conn_id : String,
  profile : String,
  now_s : Int64,
  now_mono : Int64,
) -> Bytes {
  match
    svc.challenges.issue(
      peer,
      svc.instance_id,
      svc.boot_id,
      conn_id,
      profile,
      now_s,
      now_mono,
      60L,
    ) {
    Ok(rec) => rec.challenge_bytes
    Err(e) => abort("challenge issue failed: " + e.error_code)
  }
}

///|
fn sign_req(body : RequestBody, seed : Bytes) -> SignedEnvelope {
  let encoded = match encode_request_body(body) {
    Ok(b) => b
    Err(e) => abort(e.error_code)
  }
  match sign_canonical_envelope(DOMAIN_REQUEST_V1, encoded, seed) {
    Ok(env) => env
    Err(e) => abort(e.error_code)
  }
}

///|
fn wb_add_ed25519_order_l(s : Bytes) -> Bytes {
  let l_le : FixedArray[Int] = [
    0xed, 0xd3, 0xf5, 0x5c, 0x1a, 0x63, 0x12, 0x58,
    0xd6, 0x9c, 0xf7, 0xa2, 0xde, 0xf9, 0xde, 0x14,
    0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00,
    0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x10,
  ]
  let out : FixedArray[Byte] = FixedArray::make(32, b'\x00')
  let mut carry = 0
  for i = 0; i < 32; i = i + 1 {
    let sum = s[i].to_int() + l_le[i] + carry
    out[i] = (sum & 0xFF).to_byte()
    carry = sum >> 8
  }
  Bytes::makei(32, fn(i) { out[i] })
}

// ============================================================================
// Test 1: NIST SHA-256/SHA-512 & RFC 8032 PureEdDSA Vectors + Strict Rejection
// ============================================================================

///|
test "crypto: SHA-256, SHA-512, RFC 8032 PureEdDSA vectors and strict canonical rejection" {
  // NIST SHA-256("abc")
  assert_eq(
    sha256_hex("abc"),
    "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad",
  )
  // NIST SHA-512("abc")
  assert_eq(
    bytes_to_hex(sha512_bytes(str_to_utf8("abc"))),
    "ddaf35a193617abacc417349ae20413112e6fa4e89a97ea20a9eeee64b55d39a2192992a274fc1a836ba3c23a3feebbd454d4423643ce80e2a9ac94fa54ca49f",
  )
  // RFC 8032 Section 7.1 TEST 1 (empty message)
  let seed1 = match
    hex_to_bytes(
      "9d61b19deffd5a60ba844af492ec2cc44449c5697b326919703bac031cae7f60",
    ) {
    Ok(b) => b
    Err(e) => abort(e)
  }
  let kp1 = match ed25519_keypair_from_seed(seed1) {
    Ok(k) => k
    Err(e) => abort(e)
  }
  assert_eq(
    bytes_to_hex(kp1.public_key),
    "d75a980182b10ab7d54bfed3c964073a0ee172f3daa62325af021a68f707511a",
  )
  let sig1 = match ed25519_sign(seed1, Bytes::make(0, b'\x00')) {
    Ok(s) => s
    Err(e) => abort(e)
  }
  assert_eq(
    bytes_to_hex(sig1),
    "e5564300c360ac729086e2cc806e828a84877f1eb8e5d974d873e065224901555fb8821590a33bacc61e39701cf9b46bd25bf5f0595bbe24655141438e7a100b",
  )
  assert_true(ed25519_verify_strict(kp1.public_key, Bytes::make(0, b'\x00'), sig1))

  // RFC 8032 Section 7.1 TEST 2 (1-byte message 0x72)
  let seed2 = match
    hex_to_bytes(
      "4ccd089b28ff96da9db6c346ec114e0f5b8a319f35aba624da8cf6ed4fb8a6fb",
    ) {
    Ok(b) => b
    Err(e) => abort(e)
  }
  let kp2 = match ed25519_keypair_from_seed(seed2) {
    Ok(k) => k
    Err(e) => abort(e)
  }
  assert_eq(
    bytes_to_hex(kp2.public_key),
    "3d4017c3e843895a92b70aa74d1b7ebc9c982ccf2ec4968cc0cd55f12af4660c",
  )
  let sig2 = match ed25519_sign(seed2, b"\x72") {
    Ok(s) => s
    Err(e) => abort(e)
  }
  assert_eq(
    bytes_to_hex(sig2),
    "92a009a9f0d4cab8720e820b5f642540a2b27b5416503f8fb3762223ebdb69da085ac1e43e15996e458f3613d0f11d8c387b2eaeb4302aeeb00d291612bb0c00",
  )
  assert_true(ed25519_verify_strict(kp2.public_key, b"\x72", sig2))

  // Negative 1: tampered signature byte rejected
  let bad_sig = Bytes::makei(64, fn(i) {
    if i == 10 {
      (sig2[i].to_int() ^ 0x01).to_byte()
    } else {
      sig2[i]
    }
  })
  assert_false(ed25519_verify_strict(kp2.public_key, b"\x72", bad_sig))

  // Negative 2: malleable scalar S' = S + L (S >= L) rejected!
  let s_malleable = wb_add_ed25519_order_l(slice_bytes(sig2, 32, 32))
  let mal_sig = concat_bytes([slice_bytes(sig2, 0, 32), s_malleable])
  assert_false(ed25519_verify_strict(kp2.public_key, b"\x72", mal_sig))

  // Negative 3: small-order identity public key A rejected!
  let identity_pub = match
    hex_to_bytes(
      "0100000000000000000000000000000000000000000000000000000000000000",
    ) {
    Ok(b) => b
    Err(e) => abort(e)
  }
  assert_false(ed25519_verify_strict(identity_pub, b"\x72", sig2))

  // Negative 4: small-order signature point R rejected identically to @pki (Note 8)!
  let small_r_sig = concat_bytes([identity_pub, slice_bytes(sig2, 32, 32)])
  assert_false(ed25519_verify_strict(kp2.public_key, b"\x72", small_r_sig))

  // Negative 5: non-canonical public key encoding (y = 2^255 - 1 >= p) rejected!
  let noncanon_pub = match
    hex_to_bytes(
      "ffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff7f",
    ) {
    Ok(b) => b
    Err(e) => abort(e)
  }
  assert_false(ed25519_verify_strict(noncanon_pub, b"\x72", sig2))
}

// ============================================================================
// Test 2: Wire-Version Negotiation, Oversized/Unsupported Frames, Real AF_UNIX + SO_PEERCRED & MCP (`DMT-031`)
// ============================================================================

///|
test "DMT-031: wire negotiation v1/v2, oversized/malformed frames, unknown tags/fields, AF_UNIX SO_PEERCRED & MCP profiles" {
  // 1. Strict deterministic CBOR rejections
  assert_true(cbor_decode_canonical_exact(b"\xa0", 1024) is Err(_)) // map forbidden
  assert_true(cbor_decode_canonical_exact(b"\xc0\x60", 1024) is Err(_)) // tag forbidden
  assert_true(cbor_decode_canonical_exact(b"\xf9\x3c\x00", 1024) is Err(_)) // float16 forbidden
  assert_true(cbor_decode_canonical_exact(b"\x9f\xff", 1024) is Err(_)) // indefinite array forbidden
  assert_true(cbor_decode_canonical_exact(b"\x18\x05", 1024) is Err(_)) // non-minimal uint 5 forbidden
  assert_true(cbor_decode_canonical_exact(b"\x01\x02", 1024) is Err(_)) // trailing byte forbidden

  // 2. Bounded nonzero frame length enforcement
  assert_true(validate_frame_length(0, 4096) is Err(_))
  assert_true(validate_frame_length(-1, 4096) is Err(_))
  assert_true(validate_frame_length(4097, 4096) is Err(_))
  assert_true(validate_frame_length(@contracts.MAX_WIRE_FRAME_BYTES + 1, @contracts.MAX_WIRE_FRAME_BYTES) is Err(_))
  assert_true(decode_wire_frame(b"\x00\x00\x00\x00", 4096) is Err(_)) // zero-len frame
  assert_true(decode_wire_frame(b"\x00\x20\x00\x00\x01", 4096) is Err(_)) // >1MiB length prefix
  assert_true(decode_wire_frame(b"\x00\x00\x00\x01\x01\x99", 4096) is Err(_)) // trailing byte

  let f = build_fixture("dmt031_wire")
  let conn_bad = WireConnection::new("conn-bad", f.peer, 4096)

  // 3. Command frame BEFORE WireHello rejected!
  let pre_req = match
    encode_wire_request(@contracts.DREAMSCAPE_WIRE_V1, {
      request_id: make_fixed_bytes(16, b'\xaa'),
      envelope_cbor: b"\x80",
      args_cbor: b"\x80",
      trace_id: None,
    }) {
    Ok(b) => b
    Err(e) => abort(e.error_code)
  }
  let pre_frame = match encode_wire_frame(pre_req, 4096) {
    Ok(b) => b
    Err(e) => abort(e.error_code)
  }
  match conn_bad.decode_command_frame(pre_frame) {
    Err(d) => {
      assert_eq(d.exit_code(), 2)
      assert_eq(d.error_code, "HANDSHAKE_REQUIRED")
    }
    Ok(_) => abort("expected HANDSHAKE_REQUIRED")
  }

  // 4. Unsupported wire version [99] rejected!
  let bad_hello_bytes = match
    encode_wire_hello({
      client_versions: [99],
      max_frame_bytes: 4096,
      profile_id: WIRE_PROFILE_NATIVE_V2,
    }) {
    Ok(b) => b
    Err(e) => abort(e.error_code)
  }
  let bad_hello_frame = match encode_wire_frame(bad_hello_bytes, 4096) {
    Ok(b) => b
    Err(e) => abort(e.error_code)
  }
  let ch0 = make_fixed_bytes(32, b'\x55')
  match conn_bad.negotiate_hello_frame(bad_hello_frame, ch0, f.boot_id) {
    Err(d) => {
      assert_eq(d.exit_code(), 2)
      assert_eq(d.error_code, "UNSUPPORTED_WIRE_VERSION")
    }
    Ok(_) => abort("expected UNSUPPORTED_WIRE_VERSION")
  }

  // 5. Unknown message tag (99) & unknown extra field rejected!
  let unknown_tag_payload = match
    cbor_encode(CborValue::CArray([CborValue::CInt(99L), CborValue::CInt(1L)])) {
    Ok(b) => b
    Err(e) => abort(e)
  }
  match decode_wire_message(unknown_tag_payload, Some(1), 4096) {
    Err(d) => assert_eq(d.error_code, "WIRE_UNKNOWN_TAG")
    Ok(_) => abort("expected WIRE_UNKNOWN_TAG")
  }
  // Negotiate v1, then send v2 5-field request -> rejected!
  let conn_v1 = WireConnection::new("conn-v1", f.peer, 4096)
  let h_v1 = match
    encode_wire_hello({
      client_versions: [@contracts.DREAMSCAPE_WIRE_V1],
      max_frame_bytes: 2048,
      profile_id: WIRE_PROFILE_NATIVE_V1,
    }) {
    Ok(b) => b
    Err(e) => abort(e.error_code)
  }
  let h_v1_frame = match encode_wire_frame(h_v1, 4096) {
    Ok(b) => b
    Err(e) => abort(e.error_code)
  }
  assert_true(conn_v1.negotiate_hello_frame(h_v1_frame, ch0, f.boot_id) is Ok(_))
  assert_eq(conn_v1.selected_version, Some(1))
  assert_eq(conn_v1.negotiated_max_frame, 2048)

  let v2_req_bytes = match
    encode_wire_request(@contracts.DREAMSCAPE_WIRE_V2, {
      request_id: make_fixed_bytes(16, b'\xab'),
      envelope_cbor: b"\x80",
      args_cbor: b"\x80",
      trace_id: Some("trace-1"),
    }) {
    Ok(b) => b
    Err(e) => abort(e.error_code)
  }
  let v2_req_frame = match encode_wire_frame(v2_req_bytes, 2048) {
    Ok(b) => b
    Err(e) => abort(e.error_code)
  }
  match conn_v1.decode_command_frame(v2_req_frame) {
    Err(d) => assert_eq(d.error_code, "WIRE_UNKNOWN_FIELD")
    Ok(_) => abort("v2 5-field request must be rejected on v1 connection")
  }

  // 6. Real Linux AF_UNIX socketpair + real kernel SO_PEERCRED + framed v2 round-trip!
  let (client_fd, server_fd) = match unix_socketpair() {
    Ok(p) => p
    Err(e) => abort(e)
  }
  let kern_peer = match unix_peercred(server_fd) {
    Ok(p) => p
    Err(e) => abort(e)
  }
  assert_eq(kern_peer.uid, f.peer.uid)
  assert_eq(kern_peer.gid, f.peer.gid)
  assert_eq(kern_peer.pid, f.peer.pid)

  let conn_v2 = WireConnection::new("conn-unix-v2", kern_peer, 8192)
  let h_v2 = match
    encode_wire_hello({
      client_versions: [@contracts.DREAMSCAPE_WIRE_V1, @contracts.DREAMSCAPE_WIRE_V2],
      max_frame_bytes: 8192,
      profile_id: WIRE_PROFILE_NATIVE_V2,
    }) {
    Ok(b) => b
    Err(e) => abort(e.error_code)
  }
  assert_true(socket_send_frame(client_fd, h_v2, 8192) is Ok(_))
  let srv_got_hello = match socket_recv_frame(server_fd, 8192, 2000) {
    Ok(b) => b
    Err(e) => abort(e.error_code)
  }
  let srv_hello_raw = match encode_wire_frame(srv_got_hello, 8192) {
    Ok(b) => b
    Err(e) => abort(e.error_code)
  }
  let ch_v2 = issue_conn_challenge(
    f.svc,
    kern_peer,
    "conn-unix-v2",
    WIRE_PROFILE_NATIVE_V2,
    f.now_s,
    f.now_mono,
  )
  let hello_ok_framed = match
    conn_v2.negotiate_hello_frame(srv_hello_raw, ch_v2, f.boot_id) {
    Ok(b) => b
    Err(e) => abort(e.error_code)
  }
  let hello_ok_body = match decode_wire_frame(hello_ok_framed, 8192) {
    Ok(b) => b
    Err(e) => abort(e.error_code)
  }
  assert_true(socket_send_frame(server_fd, hello_ok_body, 8192) is Ok(_))
  let cli_got_ok = match socket_recv_frame(client_fd, 8192, 2000) {
    Ok(b) => b
    Err(e) => abort(e.error_code)
  }
  match decode_wire_message(cli_got_ok, Some(2), 8192) {
    Ok(HelloOk(ok)) => {
      assert_eq(ok.selected_version, 2)
      assert_eq(ok.challenge, ch_v2)
    }
    _ => abort("expected WireHelloOk over AF_UNIX")
  }

  // Dispatch an authenticated v2 request over the real AF_UNIX connection!
  let lease = match
    f.svc.issue_recall_lease(
      f.codex_cert_hex,
      kern_peer,
      "launch-codex-0",
      "pfm",
      sha256_hex("pkt-unix"),
      f.now_s,
      f.now_mono,
    ) {
    Ok(l) => l
    Err(e) => abort(e.error_code)
  }
  let lease_bytes = match hex_to_bytes(lease.lease_id_hex) {
    Ok(b) => b
    Err(e) => abort(e)
  }
  let args_cbor = make_canonical_args("flush-over-unix")
  let req_id = make_fixed_bytes(16, b'\x77')
  let env = sign_req(
    {
      instance_id: f.instance_id,
      cert_der_sha256: f.codex_cert_bytes,
      session_id: f.codex_session_id,
      connection_challenge: ch_v2,
      request_id: req_id,
      operation: { capability_bit: 8, command_verb: "flush:write" },
      target: {
        tenant: "pfm",
        workspace: Some("pfm"),
        kind: TARGET_KIND_WORKSPACE,
        resource_id: None,
      },
      args_sha256: sha256_bytes(args_cbor),
      expires_utc_s: f.now_s + 30L,
      lease_id: Some(lease_bytes),
      approval_sha256: None,
      share_sha256: None,
    },
    f.codex_kp.seed,
  )
  let env_bytes = match encode_signed_envelope(env) {
    Ok(b) => b
    Err(e) => abort(e.error_code)
  }
  let req_wire = match
    encode_wire_request(@contracts.DREAMSCAPE_WIRE_V2, {
      request_id: req_id,
      envelope_cbor: env_bytes,
      args_cbor,
      trace_id: Some("unix-trace-01"),
    }) {
    Ok(b) => b
    Err(e) => abort(e.error_code)
  }
  assert_true(socket_send_frame(client_fd, req_wire, 8192) is Ok(_))
  let srv_req_body = match socket_recv_frame(server_fd, 8192, 2000) {
    Ok(b) => b
    Err(e) => abort(e.error_code)
  }
  let srv_req_framed = match encode_wire_frame(srv_req_body, 8192) {
    Ok(b) => b
    Err(e) => abort(e.error_code)
  }
  let res_framed = match
    f.svc.dispatch_wire_request_frame(
      conn_v2,
      srv_req_framed,
      "launch-codex-0",
      None,
      f.now_s,
      f.now_mono,
    ) {
    Ok(b) => b
    Err(e) => abort(e.error_code)
  }
  let res_body = match decode_wire_frame(res_framed, 8192) {
    Ok(b) => b
    Err(e) => abort(e.error_code)
  }
  match decode_wire_message(res_body, Some(2), 8192) {
    Ok(ResultMsg(r)) => {
      assert_eq(r.request_id, req_id)
      assert_eq(r.outcome_code, 0)
      assert_true(r.receipt_digest_hex is Some(_))
    }
    _ => abort("expected v2 WireResultMsg")
  }
  unix_close(client_fd)
  unix_close(server_fd)

  // 7. MCP adapter negotiation: Codex & Muse accepted, draft 2026-07-28 rejected, schema strictly enforced
  let codex_mcp = McpAdapterSession::new("mcp-codex-1", f.peer)
  let codex_ch = issue_conn_challenge(
    f.svc,
    f.peer,
    "mcp-codex-1",
    McpClientProfile::CodexV20251125.challenge_profile_id(),
    f.now_s,
    f.now_mono,
  )
  let codex_init =
    #|{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-11-25","clientInfo":{"name":"codex"}}}
  let codex_resp = match
    codex_mcp.initialize_json(codex_init, bytes_to_hex(codex_ch)) {
    Ok(r) => r
    Err(e) => abort(e.error_code)
  }
  assert_true(
    mcp_validate_negotiated_response(McpClientProfile::CodexV20251125, codex_resp)
    is Ok(_),
  )
  let codex_tool = match
    codex_mcp.encode_tool_result("req-1", 0, "ok", sha256_hex("r1")) {
    Ok(s) => s
    Err(e) => abort(e.error_code)
  }
  assert_true(
    mcp_validate_negotiated_response(McpClientProfile::CodexV20251125, codex_tool)
    is Ok(_),
  )

  let muse_mcp = McpAdapterSession::new("mcp-muse-1", f.peer)
  let muse_init =
    #|{"jsonrpc":"2.0","id":2,"method":"initialize","params":{"protocolVersion":"2025-06-18","clientInfo":{"name":"muse"}}}
  let muse_resp = match
    muse_mcp.initialize_json(muse_init, bytes_to_hex(make_fixed_bytes(32, b'\x99'))) {
    Ok(r) => r
    Err(e) => abort(e.error_code)
  }
  assert_true(
    mcp_validate_negotiated_response(McpClientProfile::MuseV20250618, muse_resp)
    is Ok(_),
  )
  let muse_tool = match
    muse_mcp.encode_tool_result("req-2", 0, "ok", sha256_hex("r2")) {
    Ok(s) => s
    Err(e) => abort(e.error_code)
  }
  assert_true(
    mcp_validate_negotiated_response(McpClientProfile::MuseV20250618, muse_tool)
    is Ok(_),
  )
  // Codex `_meta` shape MUST be rejected for Muse!
  assert_true(
    mcp_validate_negotiated_response(McpClientProfile::MuseV20250618, codex_tool)
    is Err(_),
  )
  // Draft 2026-07-28 initialize & response shape MUST be rejected!
  let draft_mcp = McpAdapterSession::new("mcp-draft", f.peer)
  let draft_init =
    #|{"jsonrpc":"2.0","id":3,"method":"initialize","params":{"protocolVersion":"2026-07-28"}}
  match draft_mcp.initialize_json(draft_init, bytes_to_hex(ch0)) {
    Err(d) => assert_eq(d.error_code, "MCP_UNSUPPORTED_VERSION")
    Ok(_) => abort("draft 2026-07-28 must be rejected")
  }
  let draft_shape =
    #|{"jsonrpc":"2.0","id":"3","result":{"protocolVersion":"2026-07-28","structuredDraftOutput":{}}}
  assert_true(
    mcp_validate_negotiated_response(McpClientProfile::CodexV20251125, draft_shape)
    is Err(_),
  )
  // Profile-bound challenge replay: Codex MCP challenge replayed under Muse MCP profile rejected!
  match
    f.svc.challenges.validate_and_consume(
      codex_ch,
      f.peer,
      f.instance_id,
      f.boot_id,
      "mcp-codex-1",
      McpClientProfile::MuseV20250618.challenge_profile_id(),
      f.now_s,
      f.now_mono,
    ) {
    Err(d) => assert_eq(d.error_code, "CHALLENGE_PROFILE_MISMATCH")
    Ok(_) => abort("profile-bound challenge replay must fail")
  }

  f.svc.close()
  cleanup_test_files(f.db_path, f.hw_path)
}

// ============================================================================
// Test 3: Single-Field PoP Tampering, Wrong Peer/Launch/Connection (`DMT-007`)
// ============================================================================

///|
test "DMT-007: single-field PoP tampering across all signed fields, wrong peer/launch/connection, and zero state mutation" {
  let f = build_fixture("dmt007_pop")
  let lease = match
    f.svc.issue_recall_lease(
      f.codex_cert_hex,
      f.peer,
      "launch-codex-0",
      "pfm",
      sha256_hex("pkt-pop"),
      f.now_s,
      f.now_mono,
    ) {
    Ok(l) => l
    Err(e) => abort(e.error_code)
  }
  let lease_bytes = match hex_to_bytes(lease.lease_id_hex) {
    Ok(b) => b
    Err(e) => abort(e)
  }
  let args_cbor = make_canonical_args("pop-op")
  let ch = issue_conn_challenge(
    f.svc,
    f.peer,
    "conn-a",
    WIRE_PROFILE_NATIVE_V2,
    f.now_s,
    f.now_mono,
  )
  let base_req : RequestBody = {
    instance_id: f.instance_id,
    cert_der_sha256: f.codex_cert_bytes,
    session_id: f.codex_session_id,
    connection_challenge: ch,
    request_id: make_fixed_bytes(16, b'\x10'),
    operation: { capability_bit: 8, command_verb: "flush:write" },
    target: {
      tenant: "pfm",
      workspace: Some("pfm"),
      kind: TARGET_KIND_WORKSPACE,
      resource_id: None,
    },
    args_sha256: sha256_bytes(args_cbor),
    expires_utc_s: f.now_s + 30L,
    lease_id: Some(lease_bytes),
    approval_sha256: None,
    share_sha256: None,
  }
  let valid_env = sign_req(base_req, f.codex_kp.seed)

  // Tamper ONE signed field at a time while keeping the original signature!
  let tampered_variants : Array[RequestBody] = [
    { ..base_req, instance_id: make_fixed_bytes(16, b'\x99') },
    { ..base_req, cert_der_sha256: f.muse_cert_bytes },
    { ..base_req, session_id: f.muse_session_id },
    { ..base_req, connection_challenge: make_fixed_bytes(32, b'\x88') },
    { ..base_req, request_id: make_fixed_bytes(16, b'\x98') },
    { ..base_req, operation: { capability_bit: 5, command_verb: "checkpoint:write" } },
    {
      ..base_req,
      target: {
        tenant: "pfm",
        workspace: Some("other"),
        kind: TARGET_KIND_WORKSPACE,
        resource_id: None,
      },
    },
    { ..base_req, args_sha256: sha256_bytes(make_canonical_args("tampered")) },
    { ..base_req, expires_utc_s: f.now_s + 31L },
    { ..base_req, lease_id: Some(make_fixed_bytes(32, b'\x77')) },
    { ..base_req, approval_sha256: Some(make_fixed_bytes(32, b'\x66')) },
    { ..base_req, share_sha256: Some(make_fixed_bytes(32, b'\x55')) },
  ]
  for tv in tampered_variants {
    let tampered_body = match encode_request_body(tv) {
      Ok(b) => b
      Err(e) => abort(e.error_code)
    }
    let tampered_env : SignedEnvelope = {
      body_bytes: tampered_body,
      signature_bytes: valid_env.signature_bytes,
    }
    match
      f.svc.execute_request({
        connection_id: "conn-a",
        peer: f.peer,
        profile_id: WIRE_PROFILE_NATIVE_V2,
        launch_id: "launch-codex-0",
        envelope: tampered_env,
        args_cbor,
        approval_envelope: None,
        now_utc_s: f.now_s,
        now_mono_ms: f.now_mono,
        requested_bytes: 0L,
        requested_inodes: 0L,
        turn_cost: 1,
        token_cost: 10L,
        fault: WriteBoundaryFault::NoFault,
      }) {
      Err(d) => assert_eq(d.exit_code(), 3)
      Ok(_) => abort("tampered signed field MUST be rejected")
    }
  }

  // Wrong OS peer (SO_PEERCRED mismatch) -> exit 3
  match
    f.svc.execute_request({
      connection_id: "conn-a",
      peer: { pid: f.peer.pid, uid: f.peer.uid + 1L, gid: f.peer.gid },
      profile_id: WIRE_PROFILE_NATIVE_V2,
      launch_id: "launch-codex-0",
      envelope: valid_env,
      args_cbor,
      approval_envelope: None,
      now_utc_s: f.now_s,
      now_mono_ms: f.now_mono,
      requested_bytes: 0L,
      requested_inodes: 0L,
      turn_cost: 1,
      token_cost: 10L,
      fault: WriteBoundaryFault::NoFault,
    }) {
    Err(d) => {
      assert_eq(d.exit_code(), 3)
      assert_eq(d.error_code, "PEER_CREDENTIAL_MISMATCH")
    }
    Ok(_) => abort("wrong peer UID must be denied")
  }

  // Wrong launch identity -> exit 3
  match
    f.svc.execute_request({
      connection_id: "conn-a",
      peer: f.peer,
      profile_id: WIRE_PROFILE_NATIVE_V2,
      launch_id: "launch-hijacked",
      envelope: valid_env,
      args_cbor,
      approval_envelope: None,
      now_utc_s: f.now_s,
      now_mono_ms: f.now_mono,
      requested_bytes: 0L,
      requested_inodes: 0L,
      turn_cost: 1,
      token_cost: 10L,
      fault: WriteBoundaryFault::NoFault,
    }) {
    Err(d) => {
      assert_eq(d.exit_code(), 3)
      assert_eq(d.error_code, "LAUNCH_MISMATCH")
    }
    Ok(_) => abort("wrong launch must be denied")
  }

  // Different connection ("conn-b" presenting "conn-a" challenge) -> exit 3
  match
    f.svc.execute_request({
      connection_id: "conn-b",
      peer: f.peer,
      profile_id: WIRE_PROFILE_NATIVE_V2,
      launch_id: "launch-codex-0",
      envelope: valid_env,
      args_cbor,
      approval_envelope: None,
      now_utc_s: f.now_s,
      now_mono_ms: f.now_mono,
      requested_bytes: 0L,
      requested_inodes: 0L,
      turn_cost: 1,
      token_cost: 10L,
      fault: WriteBoundaryFault::NoFault,
    }) {
    Err(d) => {
      assert_eq(d.exit_code(), 3)
      assert_eq(d.error_code, "CHALLENGE_CONNECTION_MISMATCH")
    }
    Ok(_) => abort("different connection must be denied")
  }

  // Verb/capability bit mismatch -> exit 3
  let ch_verb = issue_conn_challenge(
    f.svc,
    f.peer,
    "conn-a",
    WIRE_PROFILE_NATIVE_V2,
    f.now_s,
    f.now_mono,
  )
  let bad_verb_env = sign_req(
    {
      ..base_req,
      connection_challenge: ch_verb,
      operation: { capability_bit: 0, command_verb: "flush:write" },
    },
    f.codex_kp.seed,
  )
  match
    f.svc.execute_request({
      connection_id: "conn-a",
      peer: f.peer,
      profile_id: WIRE_PROFILE_NATIVE_V2,
      launch_id: "launch-codex-0",
      envelope: bad_verb_env,
      args_cbor,
      approval_envelope: None,
      now_utc_s: f.now_s,
      now_mono_ms: f.now_mono,
      requested_bytes: 0L,
      requested_inodes: 0L,
      turn_cost: 1,
      token_cost: 10L,
      fault: WriteBoundaryFault::NoFault,
    }) {
    Err(d) => assert_eq(d.error_code, "OPERATION_VERB_BIT_MISMATCH")
    Ok(_) => abort("verb/bit mismatch must fail")
  }

  // Verify ZERO state mutation after all 16 negative attempts!
  let ws_before = match f.svc.load_workspace("pfm", "pfm") {
    Some(w) => w
    None => abort("missing workspace")
  }
  assert_eq(ws_before.effect_count, 0L)
  assert_eq(ws_before.generation, 1L)

  // Now valid request on conn-a succeeds ONCE, and replaying it fails on consumed challenge!
  assert_true(
    f.svc.execute_request({
      connection_id: "conn-a",
      peer: f.peer,
      profile_id: WIRE_PROFILE_NATIVE_V2,
      launch_id: "launch-codex-0",
      envelope: valid_env,
      args_cbor,
      approval_envelope: None,
      now_utc_s: f.now_s,
      now_mono_ms: f.now_mono,
      requested_bytes: 0L,
      requested_inodes: 0L,
      turn_cost: 1,
      token_cost: 10L,
      fault: WriteBoundaryFault::NoFault,
    })
    is Ok(Executed(_, _, 2L)),
  )
  match
    f.svc.execute_request({
      connection_id: "conn-a",
      peer: f.peer,
      profile_id: WIRE_PROFILE_NATIVE_V2,
      launch_id: "launch-codex-0",
      envelope: valid_env,
      args_cbor,
      approval_envelope: None,
      now_utc_s: f.now_s,
      now_mono_ms: f.now_mono,
      requested_bytes: 0L,
      requested_inodes: 0L,
      turn_cost: 1,
      token_cost: 10L,
      fault: WriteBoundaryFault::NoFault,
    }) {
    Err(d) => assert_eq(d.error_code, "CHALLENGE_REPLAYED")
    Ok(_) => abort("replayed challenge must be denied")
  }

  f.svc.close()
  cleanup_test_files(f.db_path, f.hw_path)
}

// ============================================================================
// Test 4: Durable Mutation Retry Across All 4 Write Boundaries + Restart (`DMT-008`)
// ============================================================================

///|
test "DMT-008: durable mutation retry across every write boundary, SQLite restart reconciliation, uncertainty & intent mismatch" {
  let f = build_fixture("dmt008_retry")
  let lease = match
    f.svc.issue_recall_lease(
      f.codex_cert_hex,
      f.peer,
      "launch-codex-0",
      "pfm",
      sha256_hex("pkt-retry"),
      f.now_s,
      f.now_mono,
    ) {
    Ok(l) => l
    Err(e) => abort(e.error_code)
  }
  let lease_bytes = match hex_to_bytes(lease.lease_id_hex) {
    Ok(b) => b
    Err(e) => abort(e)
  }
  let mut svc = f.svc

  let run_with_fault = fn(
    s : DreamscapeService,
    req_id : Bytes,
    args_tag : String,
    fault : WriteBoundaryFault,
  ) -> Result[MutationOutcome, ServiceDenial] {
    let args = make_canonical_args(args_tag)
    let ch = issue_conn_challenge(
      s,
      f.peer,
      "conn-retry",
      WIRE_PROFILE_NATIVE_V2,
      f.now_s,
      f.now_mono,
    )
    let env = sign_req(
      {
        instance_id: f.instance_id,
        cert_der_sha256: f.codex_cert_bytes,
        session_id: f.codex_session_id,
        connection_challenge: ch,
        request_id: req_id,
        operation: { capability_bit: 8, command_verb: "flush:write" },
        target: {
          tenant: "pfm",
          workspace: Some("pfm"),
          kind: TARGET_KIND_WORKSPACE,
          resource_id: None,
        },
        args_sha256: sha256_bytes(args),
        expires_utc_s: f.now_s + 30L,
        lease_id: Some(lease_bytes),
        approval_sha256: None,
        share_sha256: None,
      },
      f.codex_kp.seed,
    )
    s.execute_request({
      connection_id: "conn-retry",
      peer: f.peer,
      profile_id: WIRE_PROFILE_NATIVE_V2,
      launch_id: "launch-codex-0",
      envelope: env,
      args_cbor: args,
      approval_envelope: None,
      now_utc_s: f.now_s,
      now_mono_ms: f.now_mono,
      requested_bytes: 0L,
      requested_inodes: 0L,
      turn_cost: 1,
      token_cost: 10L,
      fault,
    })
  }

  let restart = fn(old : DreamscapeService) -> DreamscapeService {
    old.close()
    match
      DreamscapeService::open(
        f.db_path,
        f.hw_path,
        f.instance_id,
        f.boot_id,
        f.policy_digest,
        f.now_s,
        DEFAULT_MAX_REVOCATION_SYNC_AGE_S,
      ) {
      Ok(s2) => s2
      Err(e) => abort("restart failed: " + e.error_code)
    }
  }

  // Boundary 1: Crash before intent persist -> restart -> retry executes ONCE
  let rid1 = make_fixed_bytes(16, b'\x01')
  assert_true(
    run_with_fault(svc, rid1, "b1", WriteBoundaryFault::FailBeforeIntentPersist)
    is Err(_),
  )
  svc = restart(svc)
  assert_true(
    run_with_fault(svc, rid1, "b1", WriteBoundaryFault::NoFault)
    is Ok(Executed(_, _, 2L)),
  )
  assert_eq(svc.load_workspace("pfm", "pfm").unwrap().effect_count, 1L)

  // Boundary 2: Crash after intent persisted before effect -> restart -> retry executes ONCE
  let rid2 = make_fixed_bytes(16, b'\x02')
  assert_true(
    run_with_fault(
      svc,
      rid2,
      "b2",
      WriteBoundaryFault::FailAfterIntentBeforeEffect,
    )
    is Err(_),
  )
  assert_eq(svc.load_workspace("pfm", "pfm").unwrap().effect_count, 1L)
  svc = restart(svc)
  assert_true(
    run_with_fault(svc, rid2, "b2", WriteBoundaryFault::NoFault)
    is Ok(Executed(_, _, 3L)),
  )
  assert_eq(svc.load_workspace("pfm", "pfm").unwrap().effect_count, 2L)

  // Boundary 3A: Crash after effect applied with durable evidence -> restart -> reconciles to ReplayedFromReceipt (at-most-once!)
  let rid3a = make_fixed_bytes(16, b'\x03')
  assert_true(
    run_with_fault(
      svc,
      rid3a,
      "b3a",
      WriteBoundaryFault::FailAfterEffectBeforeReceiptWithEvidence,
    )
    is Err(_),
  )
  assert_eq(svc.load_workspace("pfm", "pfm").unwrap().effect_count, 3L)
  svc = restart(svc)
  match run_with_fault(svc, rid3a, "b3a", WriteBoundaryFault::NoFault) {
    Ok(ReplayedFromReceipt(_, _, 4L)) => ()
    _ => abort("expected ReplayedFromReceipt after Boundary 3A reconciliation")
  }
  assert_eq(svc.load_workspace("pfm", "pfm").unwrap().effect_count, 3L)

  // Boundary 3B: Crash after entering effect with NO durable evidence -> restart -> returns OUTCOME_UNCERTAIN (exit 1) and refuses replay!
  let rid3b = make_fixed_bytes(16, b'\x04')
  assert_true(
    run_with_fault(
      svc,
      rid3b,
      "b3b",
      WriteBoundaryFault::FailAfterEffectBeforeReceiptNoEvidence,
    )
    is Err(_),
  )
  svc = restart(svc)
  match run_with_fault(svc, rid3b, "b3b", WriteBoundaryFault::NoFault) {
    Err(d) => {
      assert_eq(d.exit_code(), 1)
      assert_eq(d.error_code, "OUTCOME_UNCERTAIN")
    }
    Ok(_) => abort("unestablished outcome MUST return OUTCOME_UNCERTAIN")
  }
  // Subsequent retry also remains OUTCOME_UNCERTAIN and NEVER executes!
  match run_with_fault(svc, rid3b, "b3b", WriteBoundaryFault::NoFault) {
    Err(d) => {
      assert_eq(d.exit_code(), 1)
      assert_eq(d.error_code, "OUTCOME_UNCERTAIN")
    }
    Ok(_) => abort("uncertain intent must stay uncertain")
  }
  assert_eq(svc.load_workspace("pfm", "pfm").unwrap().effect_count, 3L)

  // Boundary 4: Crash after receipt commit -> restart -> retry returns ReplayedFromReceipt with ZERO duplicate effect
  let rid4 = make_fixed_bytes(16, b'\x05')
  assert_true(
    run_with_fault(svc, rid4, "b4", WriteBoundaryFault::FailAfterReceiptCommit)
    is Err(_),
  )
  assert_eq(svc.load_workspace("pfm", "pfm").unwrap().effect_count, 4L)
  svc = restart(svc)
  match run_with_fault(svc, rid4, "b4", WriteBoundaryFault::NoFault) {
    Ok(ReplayedFromReceipt(_, _, 5L)) => ()
    _ => abort("expected ReplayedFromReceipt on Boundary 4 retry")
  }
  assert_eq(svc.load_workspace("pfm", "pfm").unwrap().effect_count, 4L)

  // Negative: Retrying existing request_id with DIFFERENT intent MUST be rejected!
  match run_with_fault(svc, rid4, "b4-DIFFERENT-INTENT", WriteBoundaryFault::NoFault) {
    Err(d) => {
      assert_eq(d.exit_code(), 3)
      assert_eq(d.error_code, "RETRY_INTENT_MISMATCH")
    }
    Ok(_) => abort("changed intent on existing request_id must fail")
  }
  assert_eq(svc.load_workspace("pfm", "pfm").unwrap().effect_count, 4L)

  svc.close()
  cleanup_test_files(f.db_path, f.hw_path)
}

// ============================================================================
// Test 5: Single-Use Owner Approval & 2-Request Race (`DMT-009`)
// ============================================================================

///|
test "DMT-009: exact owner approval validation, changed plan/revision/leaf/TTL denial, and 2-request race" {
  let f = build_fixture("dmt009_approval")
  let lease = match
    f.svc.issue_recall_lease(
      f.codex_cert_hex,
      f.peer,
      "launch-codex-0",
      "pfm",
      sha256_hex("pkt-appr"),
      f.now_s,
      f.now_mono,
    ) {
    Ok(l) => l
    Err(e) => abort(e.error_code)
  }
  let lease_bytes = match hex_to_bytes(lease.lease_id_hex) {
    Ok(b) => b
    Err(e) => abort(e)
  }
  let op : OperationSpec = { capability_bit: 14, command_verb: "kg:reset" }
  let target : ConcreteTarget = {
    tenant: "pfm",
    workspace: Some("pfm"),
    kind: TARGET_KIND_WORKSPACE,
    resource_id: None,
  }
  let args = make_canonical_args("reset-graph-v1")
  let args_sha = sha256_bytes(args)

  let make_approval = fn(
    appr_id : Bytes,
    session_cert : Bytes,
    plan : Bytes,
    rev : Bytes,
    exp_s : Int64,
  ) -> SignedEnvelope {
    let ab = match
      encode_approval_body({
        instance_id: f.instance_id,
        approval_id: appr_id,
        approval_cert_der_sha256: f.approval_cert_bytes,
        session_cert_der_sha256: session_cert,
        operation: op,
        target,
        args_sha256: args_sha,
        reviewed_plan_sha256: plan,
        target_revision_sha256: rev,
        expires_utc_s: exp_s,
      }) {
      Ok(b) => b
      Err(e) => abort(e.error_code)
    }
    match sign_canonical_envelope(DOMAIN_APPROVAL_V1, ab, f.approval_kp.seed) {
      Ok(e) => e
      Err(e) => abort(e.error_code)
    }
  }

  let build_reset_input = fn(
    req_id : Bytes,
    aenv_opt : SignedEnvelope?,
  ) -> RequestExecutionInput {
    let ch = issue_conn_challenge(
      f.svc,
      f.peer,
      "conn-appr",
      WIRE_PROFILE_NATIVE_V2,
      f.now_s,
      f.now_mono,
    )
    let appr_sha = match aenv_opt {
      Some(a) => Some(sha256_bytes(a.body_bytes))
      None => None
    }
    let env = sign_req(
      {
        instance_id: f.instance_id,
        cert_der_sha256: f.codex_cert_bytes,
        session_id: f.codex_session_id,
        connection_challenge: ch,
        request_id: req_id,
        operation: op,
        target,
        args_sha256: args_sha,
        expires_utc_s: f.now_s + 30L,
        lease_id: Some(lease_bytes),
        approval_sha256: appr_sha,
        share_sha256: None,
      },
      f.codex_kp.seed,
    )
    {
      connection_id: "conn-appr",
      peer: f.peer,
      profile_id: WIRE_PROFILE_NATIVE_V2,
      launch_id: "launch-codex-0",
      envelope: env,
      args_cbor: args,
      approval_envelope: aenv_opt,
      now_utc_s: f.now_s,
      now_mono_ms: f.now_mono,
      requested_bytes: 0L,
      requested_inodes: 0L,
      turn_cost: 1,
      token_cost: 10L,
      fault: WriteBoundaryFault::NoFault,
    }
  }

  // Negative 1: Missing approval -> exit 3
  match f.svc.execute_request(build_reset_input(make_fixed_bytes(16, b'\x11'), None)) {
    Err(d) => {
      assert_eq(d.exit_code(), 3)
      assert_eq(d.error_code, "APPROVAL_REQUIRED")
    }
    Ok(_) => abort("missing approval must fail")
  }
  // Negative 2: TTL > 5 minutes -> exit 3
  let long_ttl = make_approval(
    make_fixed_bytes(16, b'\xa1'),
    f.codex_cert_bytes,
    f.init_plan,
    f.init_rev,
    f.now_s + 600L,
  )
  match
    f.svc.execute_request(
      build_reset_input(make_fixed_bytes(16, b'\x12'), Some(long_ttl)),
    ) {
    Err(d) => assert_eq(d.error_code, "APPROVAL_TTL_EXCEEDS_MAX")
    Ok(_) => abort("approval >5min must fail")
  }
  // Negative 3: Wrong requesting leaf -> exit 3
  let wrong_leaf = make_approval(
    make_fixed_bytes(16, b'\xa2'),
    f.muse_cert_bytes,
    f.init_plan,
    f.init_rev,
    f.now_s + 120L,
  )
  match
    f.svc.execute_request(
      build_reset_input(make_fixed_bytes(16, b'\x13'), Some(wrong_leaf)),
    ) {
    Err(d) => assert_eq(d.error_code, "APPROVAL_LEAF_MISMATCH")
    Ok(_) => abort("wrong leaf approval must fail")
  }
  // Negative 4: Changed live reviewed plan -> exit 3
  let stale_plan = make_approval(
    make_fixed_bytes(16, b'\xa3'),
    f.codex_cert_bytes,
    sha256_bytes(str_to_utf8("old-plan")),
    f.init_rev,
    f.now_s + 120L,
  )
  match
    f.svc.execute_request(
      build_reset_input(make_fixed_bytes(16, b'\x14'), Some(stale_plan)),
    ) {
    Err(d) => assert_eq(d.error_code, "APPROVAL_PLAN_CHANGED")
    Ok(_) => abort("changed plan must fail")
  }
  // Negative 5: Changed live target revision -> exit 3
  let stale_rev = make_approval(
    make_fixed_bytes(16, b'\xa4'),
    f.codex_cert_bytes,
    f.init_plan,
    sha256_bytes(str_to_utf8("old-rev")),
    f.now_s + 120L,
  )
  match
    f.svc.execute_request(
      build_reset_input(make_fixed_bytes(16, b'\x15'), Some(stale_rev)),
    ) {
    Err(d) => assert_eq(d.error_code, "APPROVAL_TARGET_REVISION_CHANGED")
    Ok(_) => abort("changed target rev must fail")
  }

  // Negative 6: RACE TWO REQUESTS AGAINST ONE SINGLE-USE APPROVAL!
  let shared_appr = make_approval(
    make_fixed_bytes(16, b'\xaa'),
    f.codex_cert_bytes,
    f.init_plan,
    f.init_rev,
    f.now_s + 120L,
  )
  let staged_a = match
    f.svc.admit_and_stage_request(
      build_reset_input(make_fixed_bytes(16, b'\x21'), Some(shared_appr)),
    ) {
    Ok(s) => s
    Err(e) => abort("stage A failed: " + e.error_code)
  }
  let staged_b = match
    f.svc.admit_and_stage_request(
      build_reset_input(make_fixed_bytes(16, b'\x22'), Some(shared_appr)),
    ) {
    Ok(s) => s
    Err(e) => abort("stage B failed: " + e.error_code)
  }
  // Winner A commits and consumes approval_id
  assert_true(
    f.svc.commit_staged_publication(
      staged_a,
      f.now_s,
      f.now_mono,
      WriteBoundaryFault::NoFault,
    )
    is Ok(Executed(_, _, 2L)),
  )
  // Even if live target revision matched, loser B MUST STILL BE DENIED on single-use consumption!
  let _ = f.svc.update_live_plan_and_revision(
    "pfm",
    "pfm",
    bytes_to_hex(f.init_plan),
    bytes_to_hex(f.init_rev),
  )
  match
    f.svc.commit_staged_publication(
      staged_b,
      f.now_s,
      f.now_mono,
      WriteBoundaryFault::NoFault,
    ) {
    Err(d) => {
      assert_eq(d.exit_code(), 3)
      assert_eq(d.error_code, "APPROVAL_ALREADY_CONSUMED")
    }
    Ok(_) => abort("second racing request MUST fail on consumed approval")
  }
  assert_eq(f.svc.load_workspace("pfm", "pfm").unwrap().effect_count, 1L)

  f.svc.close()
  cleanup_test_files(f.db_path, f.hw_path)
}

// ============================================================================
// Test 6: Revocation vs Flush Interleaving + Restart + CA Chain Revocation (`DMT-014`)
// ============================================================================

///|
test "DMT-014: revocation-vs-flush interleaving on both sides of publication guard, restart persistence & CA chain revocation" {
  let f = build_fixture("dmt014_revoke_race")
  let lease = match
    f.svc.issue_recall_lease(
      f.codex_cert_hex,
      f.peer,
      "launch-codex-0",
      "pfm",
      sha256_hex("pkt-rev"),
      f.now_s,
      f.now_mono,
    ) {
    Ok(l) => l
    Err(e) => abort(e.error_code)
  }
  let lease_bytes = match hex_to_bytes(lease.lease_id_hex) {
    Ok(b) => b
    Err(e) => abort(e)
  }
  let stage_flush = fn(
    s : DreamscapeService,
    rid : Bytes,
    ts : Int64,
  ) -> Result[StagedPublication, ServiceDenial] {
    let args = make_canonical_args("flush-race")
    let ch = issue_conn_challenge(
      s,
      f.peer,
      "conn-race",
      WIRE_PROFILE_NATIVE_V2,
      ts,
      f.now_mono,
    )
    let env = sign_req(
      {
        instance_id: f.instance_id,
        cert_der_sha256: f.codex_cert_bytes,
        session_id: f.codex_session_id,
        connection_challenge: ch,
        request_id: rid,
        operation: { capability_bit: 8, command_verb: "flush:write" },
        target: {
          tenant: "pfm",
          workspace: Some("pfm"),
          kind: TARGET_KIND_WORKSPACE,
          resource_id: None,
        },
        args_sha256: sha256_bytes(args),
        expires_utc_s: ts + 30L,
        lease_id: Some(lease_bytes),
        approval_sha256: None,
        share_sha256: None,
      },
      f.codex_kp.seed,
    )
    s.admit_and_stage_request({
      connection_id: "conn-race",
      peer: f.peer,
      profile_id: WIRE_PROFILE_NATIVE_V2,
      launch_id: "launch-codex-0",
      envelope: env,
      args_cbor: args,
      approval_envelope: None,
      now_utc_s: ts,
      now_mono_ms: f.now_mono,
      requested_bytes: 0L,
      requested_inodes: 0L,
      turn_cost: 1,
      token_cost: 10L,
      fault: WriteBoundaryFault::NoFault,
    })
  }

  // Side B: Flush stages and wins guard BEFORE revocation -> commits cleanly!
  let staged_before = match stage_flush(f.svc, make_fixed_bytes(16, b'\x01'), f.now_s) {
    Ok(s) => s
    Err(e) => abort(e.error_code)
  }
  assert_true(
    f.svc.commit_staged_publication(
      staged_before,
      f.now_s,
      f.now_mono,
      WriteBoundaryFault::NoFault,
    )
    is Ok(Executed(_, _, 2L)),
  )

  // Side A: Flush stages BEFORE revocation, then revocation wins guard BEFORE publication!
  let staged_raced = match stage_flush(f.svc, make_fixed_bytes(16, b'\x02'), f.now_s) {
    Ok(s) => s
    Err(e) => abort(e.error_code)
  }
  // Local immediate revocation commits while Master signer is offline!
  // First verify an approval leaf without CAP_REVOKE is rejected as revoker:
  match
    f.svc.commit_local_revocation(
      f.approval_cert_hex,
      REVOKE_KIND_SESSION,
      f.codex_session_id,
      1,
      None,
      f.now_s,
    ) {
    Err(d) => assert_eq(d.error_code, "REVOKER_UNAUTHORIZED")
    Ok(_) => abort("cert without CAP_REVOKE must not revoke")
  }
  // Authorized local revoker (Tenant CA / local revoker with CAP_REVOKE) commits:
  assert_true(
    f.svc.commit_local_revocation(
      f.ca_cert_hex,
      REVOKE_KIND_SESSION,
      f.codex_session_id,
      1,
      None,
      f.now_s,
    )
    is Ok(1L),
  )
  // Now staged_raced attempts publication -> MUST BE DENIED at publication guard!
  match
    f.svc.commit_staged_publication(
      staged_raced,
      f.now_s,
      f.now_mono,
      WriteBoundaryFault::NoFault,
    ) {
    Err(d) => {
      assert_eq(d.exit_code(), 3)
      assert_eq(d.error_code, "REVOKED_AT_PUBLICATION_BOUNDARY")
    }
    Ok(_) => abort("raced flush after revocation MUST fail")
  }
  // Committed pre-revocation flush stays at 1; raced flush added 0!
  assert_eq(f.svc.load_workspace("pfm", "pfm").unwrap().effect_count, 1L)

  // Restart service -> revoked session STILL rejected without relying on expiry!
  f.svc.close()
  let svc2 = match
    DreamscapeService::open(
      f.db_path,
      f.hw_path,
      f.instance_id,
      f.boot_id,
      f.policy_digest,
      f.now_s + 5L,
      DEFAULT_MAX_REVOCATION_SYNC_AGE_S,
    ) {
    Ok(s) => s
    Err(e) => abort(e.error_code)
  }
  match stage_flush(svc2, make_fixed_bytes(16, b'\x03'), f.now_s + 5L) {
    Err(d) => {
      assert_eq(d.exit_code(), 3)
      assert_eq(d.error_code, "CREDENTIAL_REVOKED")
    }
    Ok(_) => abort("revoked session must remain denied after restart")
  }

  // Revoke Tenant CA version (REVOKE_KIND_TENANT_CA_VERSION) -> invalidates dependent reader seat chain!
  // Use a separate local revoker leaf (non-CA) or CA itself to record CA-version revocation:
  assert_true(
    svc2.commit_local_revocation(
      f.ca_cert_hex,
      REVOKE_KIND_TENANT_CA_VERSION,
      f.ca_cert_bytes,
      2,
      Some("launch-seat-m1"),
      f.now_s + 6L,
    )
    is Ok(2L),
  )
  match
    svc2.issue_recall_lease(
      f.reader_cert_hex,
      f.peer,
      "launch-seat-m1",
      "pfm",
      sha256_hex("pkt-reader"),
      f.now_s + 6L,
      f.now_mono + 6000L,
    ) {
    Err(d) => {
      assert_eq(d.exit_code(), 3)
      assert_eq(d.error_code, "CREDENTIAL_REVOKED")
    }
    Ok(_) => abort("leaf under revoked Tenant CA must be denied")
  }

  svc2.close()
  cleanup_test_files(f.db_path, f.hw_path)
}

// ============================================================================
// Test 7: Monotonic Revocation View, Omission Protection & Rollback Replay (`DMT-015`)
// ============================================================================

///|
test "DMT-015: monotonic revocation batches, duplicate receipt, old/gapped/bad-prev rejection, omission retention & high-water rollback fail-closed" {
  let f = build_fixture("dmt015_monotonic_rev")
  let sign_batch = fn(
    seq : Int64,
    prev_hash : Bytes,
    next_up : Int64,
    entries : Array[RevocationEntry],
  ) -> SignedEnvelope {
    let body = match
      encode_revocation_batch_body({
        instance_id: f.instance_id,
        issuer_cert_der_sha256: f.ca_cert_bytes,
        sequence: seq,
        previous_sha256: prev_hash,
        issued_utc_s: f.now_s,
        next_update_utc_s: next_up,
        entries,
      }) {
      Ok(b) => b
      Err(e) => abort(e.error_code)
    }
    match sign_canonical_envelope(DOMAIN_REVOCATION_V1, body, f.ca_kp.seed) {
      Ok(e) => e
      Err(e) => abort(e.error_code)
    }
  }

  let genesis_prev = match hex_to_bytes(REVOCATION_GENESIS_PREV_HEX) {
    Ok(b) => b
    Err(e) => abort(e)
  }
  // Batch seq=1 revokes codex session
  let b1 = sign_batch(1L, genesis_prev, f.now_s + 600L, [
    { kind: REVOKE_KIND_SESSION, target_id: f.codex_session_id, reason: 1 },
  ])
  let b1_hash = sha256_bytes(b1.body_bytes)
  assert_eq(
    f.svc.import_revocation_batch(b1, f.now_s),
    Ok(RevocationImportOutcome::Applied(1L, 1)),
  )
  // Exact duplicate seq=1 -> idempotent DuplicateReceipt(1)
  assert_eq(
    f.svc.import_revocation_batch(b1, f.now_s),
    Ok(RevocationImportOutcome::DuplicateReceipt(1L)),
  )
  // Conflicting seq=1 (different entries) -> rejected!
  let b1_conflict = sign_batch(1L, genesis_prev, f.now_s + 600L, [])
  match f.svc.import_revocation_batch(b1_conflict, f.now_s) {
    Err(d) => assert_eq(d.error_code, "REVOCATION_STALE_OR_CONFLICTING_SEQ")
    Ok(_) => abort("conflicting seq=1 must fail")
  }
  // Reordered / gapped seq=3 before seq=2 -> rejected!
  let b3_gap = sign_batch(3L, b1_hash, f.now_s + 600L, [])
  match f.svc.import_revocation_batch(b3_gap, f.now_s) {
    Err(d) => assert_eq(d.error_code, "REVOCATION_SEQUENCE_GAP")
    Ok(_) => abort("sequence gap must fail")
  }
  // seq=2 with wrong previous_sha256 -> rejected!
  let b2_bad_prev = sign_batch(2L, genesis_prev, f.now_s + 600L, [])
  match f.svc.import_revocation_batch(b2_bad_prev, f.now_s) {
    Err(d) => assert_eq(d.error_code, "REVOCATION_PREV_HASH_MISMATCH")
    Ok(_) => abort("wrong previous_sha256 must fail")
  }
  // Valid seq=2 that OMITS codex_session_id and revokes reader_session_id ->
  // codex_session_id MUST REMAIN REVOKED (omission cannot restore a denial!)
  let b2_omit = sign_batch(2L, b1_hash, f.now_s + 600L, [
    { kind: REVOKE_KIND_SESSION, target_id: f.reader_session_id, reason: 2 },
  ])
  assert_eq(
    f.svc.import_revocation_batch(b2_omit, f.now_s),
    Ok(RevocationImportOutcome::Applied(2L, 1)),
  )
  assert_true(
    f.svc.is_revoked_entry(REVOKE_KIND_SESSION, f.codex_session_hex),
  )
  assert_true(
    f.svc.is_revoked_entry(REVOKE_KIND_SESSION, f.reader_session_hex),
  )
  // Replaying older seq=1 after seq=2 -> rejected!
  match f.svc.import_revocation_batch(b1, f.now_s) {
    Err(d) => assert_eq(d.error_code, "REVOCATION_STALE_OR_CONFLICTING_SEQ")
    Ok(_) => abort("old seq=1 replay must fail")
  }
  // Expired revocation view (now > next_update_utc_s) -> fails closed with exit 1 while keeping denials!
  match
    f.svc.issue_recall_lease(
      f.muse_cert_hex,
      f.peer,
      "launch-muse-1",
      "pfm",
      sha256_hex("pkt-stale"),
      f.now_s + 601L,
      f.now_mono + 601_000L,
    ) {
    Err(d) => {
      assert_eq(d.exit_code(), 1)
      assert_eq(d.error_code, "REVOCATION_VIEW_STALE")
    }
    Ok(_) => abort("stale revocation view must fail closed")
  }
  // Protected external high-water witness rollback simulation (restoring lower control epoch snapshot!)
  let higher_hw = ProtectedHighWater::new(f.instance_id, f.now_s + 10L)
  higher_hw.control_epoch = f.svc.control_epoch + 50L
  higher_hw.revocation_epoch = f.svc.revocation_epoch + 5L
  higher_hw.trust_epoch = f.svc.trust_epoch
  higher_hw.issuer_sequences.set(f.ca_cert_hex, 9L)
  assert_true(save_protected_high_water(f.hw_path, higher_hw) is Ok(_))

  f.svc.close()
  let svc_rb = match
    DreamscapeService::open(
      f.db_path,
      f.hw_path,
      f.instance_id,
      f.boot_id,
      f.policy_digest,
      f.now_s + 10L,
      DEFAULT_MAX_REVOCATION_SYNC_AGE_S,
    ) {
    Ok(s) => s
    Err(e) => abort(e.error_code)
  }
  assert_true(svc_rb.rollback_detected)
  match
    svc_rb.issue_recall_lease(
      f.muse_cert_hex,
      f.peer,
      "launch-muse-1",
      "pfm",
      sha256_hex("pkt-rb"),
      f.now_s + 10L,
      f.now_mono + 10_000L,
    ) {
    Err(d) => {
      assert_eq(d.exit_code(), 1)
      assert_eq(d.error_code, "HIGH_WATER_ROLLBACK_DETECTED")
    }
    Ok(_) => abort("restored lower control epoch MUST fail closed")
  }
  // Even after rollback detection, recorded denials remain intact!
  assert_true(svc_rb.is_revoked_entry(REVOKE_KIND_SESSION, f.codex_session_hex))

  svc_rb.close()
  cleanup_test_files(f.db_path, f.hw_path)
}

// ============================================================================
// Test 8: All 4 Lifecycle Lease-Fencing Events + Restart (`DMT-017`)
// ============================================================================

///|
test "DMT-017: PreCompact, PostCompact, Disconnect, Close lease fencing, restart durability & post-compaction recall" {
  let f = build_fixture("dmt017_lifecycle")
  let lease1 = match
    f.svc.issue_recall_lease(
      f.codex_cert_hex,
      f.peer,
      "launch-codex-0",
      "pfm",
      sha256_hex("pkt-lc-1"),
      f.now_s,
      f.now_mono,
    ) {
    Ok(l) => l
    Err(e) => abort(e.error_code)
  }
  assert_true(
    f.svc.register_pending_delivery(
      "deliv-1",
      f.codex_session_hex,
      "conn-lc",
      sha256_hex("pkt-lc-1"),
    )
    is Ok(_),
  )

  // Spurious PostCompact without PreCompact rejected!
  match
    f.svc.handle_lifecycle_event(
      @contracts.LifecycleEvent::PostCompact,
      f.codex_session_hex,
      "conn-lc",
      "bogus-tok",
      sha256_hex("ckpt-0"),
      f.now_s,
    ) {
    Err(d) => assert_eq(d.error_code, "POST_COMPACT_NO_MATCHING_PRE_COMPACT")
    Ok(_) => abort("spurious post_compact must fail")
  }

  // Event 1: PreCompact -> invalidates lease1 & cancels pending delivery
  let pre_out = match
    f.svc.handle_lifecycle_event(
      @contracts.LifecycleEvent::PreCompact,
      f.codex_session_hex,
      "conn-lc",
      "compact-tok-1",
      "",
      f.now_s + 1L,
    ) {
    Ok(o) => o
    Err(e) => abort(e.error_code)
  }
  assert_eq(pre_out.invalidated_leases, 1)
  assert_eq(pre_out.cancelled_deliveries, 1)
  assert_false(f.svc.is_pending_delivery_active("deliv-1"))
  assert_false(f.svc.load_lease(lease1.lease_id_hex).unwrap().active)

  // Recall blocked while compaction pending!
  match
    f.svc.issue_recall_lease(
      f.codex_cert_hex,
      f.peer,
      "launch-codex-0",
      "pfm",
      sha256_hex("pkt-during-compact"),
      f.now_s + 2L,
      f.now_mono + 2000L,
    ) {
    Err(d) => assert_eq(d.exit_code(), 5)
    Ok(_) => abort("recall during compaction must be denied")
  }

  // Restart daemon -> PreCompact fence & compaction_pending survive restart!
  f.svc.close()
  let svc2 = match
    DreamscapeService::open(
      f.db_path,
      f.hw_path,
      f.instance_id,
      f.boot_id,
      f.policy_digest,
      f.now_s + 3L,
      DEFAULT_MAX_REVOCATION_SYNC_AGE_S,
    ) {
    Ok(s) => s
    Err(e) => abort(e.error_code)
  }
  assert_true(svc2.load_session(f.codex_session_hex).unwrap().compaction_pending)

  // Event 2: PostCompact with wrong token rejected; with matching token succeeds and NEVER revives lease1!
  assert_true(
    svc2.handle_lifecycle_event(
      @contracts.LifecycleEvent::PostCompact,
      f.codex_session_hex,
      "conn-lc",
      "wrong-tok",
      sha256_hex("ckpt-1"),
      f.now_s + 3L,
    )
    is Err(_),
  )
  let post_out = match
    svc2.handle_lifecycle_event(
      @contracts.LifecycleEvent::PostCompact,
      f.codex_session_hex,
      "conn-lc",
      "compact-tok-1",
      sha256_hex("ckpt-1"),
      f.now_s + 3L,
    ) {
    Ok(o) => o
    Err(e) => abort(e.error_code)
  }
  assert_eq(post_out.new_lifecycle_epoch, 2L)
  assert_false(svc2.load_lease(lease1.lease_id_hex).unwrap().active)

  // Authorized post-compaction recall creates a brand-new lease bound to epoch 2!
  let lease2 = match
    svc2.issue_recall_lease(
      f.codex_cert_hex,
      f.peer,
      "launch-codex-0",
      "pfm",
      sha256_hex("pkt-lc-2"),
      f.now_s + 4L,
      f.now_mono + 4000L,
    ) {
    Ok(l) => l
    Err(e) => abort(e.error_code)
  }
  assert_eq(lease2.lifecycle_epoch, 2L)
  assert_true(lease2.lease_id_hex != lease1.lease_id_hex)

  // Event 3: Disconnect fences connection challenge, lease2, and pending delivery
  let ch_disc = issue_conn_challenge(
    svc2,
    f.peer,
    "conn-disc",
    WIRE_PROFILE_NATIVE_V2,
    f.now_s + 4L,
    f.now_mono + 4000L,
  )
  let _ = svc2.register_pending_delivery(
    "deliv-2",
    f.codex_session_hex,
    "conn-disc",
    sha256_hex("pkt-lc-2"),
  )
  let disc_out = match
    svc2.handle_lifecycle_event(
      @contracts.LifecycleEvent::Disconnect,
      f.codex_session_hex,
      "conn-disc",
      "",
      "",
      f.now_s + 5L,
    ) {
    Ok(o) => o
    Err(e) => abort(e.error_code)
  }
  assert_eq(disc_out.invalidated_leases, 1)
  assert_eq(disc_out.cancelled_deliveries, 1)
  // Fenced connection challenge cannot be used!
  assert_true(
    svc2.challenges.validate_and_consume(
      ch_disc,
      f.peer,
      f.instance_id,
      f.boot_id,
      "conn-disc",
      WIRE_PROFILE_NATIVE_V2,
      f.now_s + 5L,
      f.now_mono + 5000L,
    )
    is Err(_),
  )

  // Reconnect + fresh recall succeeds -> lease3
  let lease3 = match
    svc2.issue_recall_lease(
      f.codex_cert_hex,
      f.peer,
      "launch-codex-0",
      "pfm",
      sha256_hex("pkt-lc-3"),
      f.now_s + 6L,
      f.now_mono + 6000L,
    ) {
    Ok(l) => l
    Err(e) => abort(e.error_code)
  }
  assert_eq(lease3.lifecycle_epoch, 3L)

  // Event 4: Close permanently closes session and disables renewal/recall even across restart!
  let close_out = match
    svc2.handle_lifecycle_event(
      @contracts.LifecycleEvent::Close,
      f.codex_session_hex,
      "conn-reconn",
      "",
      "",
      f.now_s + 7L,
    ) {
    Ok(o) => o
    Err(e) => abort(e.error_code)
  }
  assert_true(close_out.session_closed)
  assert_eq(close_out.invalidated_leases, 1)
  svc2.close()

  let svc3 = match
    DreamscapeService::open(
      f.db_path,
      f.hw_path,
      f.instance_id,
      f.boot_id,
      f.policy_digest,
      f.now_s + 8L,
      DEFAULT_MAX_REVOCATION_SYNC_AGE_S,
    ) {
    Ok(s) => s
    Err(e) => abort(e.error_code)
  }
  match
    svc3.issue_recall_lease(
      f.codex_cert_hex,
      f.peer,
      "launch-codex-0",
      "pfm",
      sha256_hex("pkt-after-close"),
      f.now_s + 8L,
      f.now_mono + 8000L,
    ) {
    Err(d) => {
      assert_eq(d.exit_code(), 3)
      assert_eq(d.error_code, "SESSION_CLOSED")
    }
    Ok(_) => abort("closed session MUST NOT renew or recall")
  }

  svc3.close()
  cleanup_test_files(f.db_path, f.hw_path)
}

// ============================================================================
// Test 9: Certified Holder Transfer (`epoch 0 -> 1 -> 2`) & Pending Provider Work (`DMT-024`)
// ============================================================================

///|
test "DMT-024: certified holder transfer (old holder & CA override), fencing pending old writes & unresolved provider reservations" {
  let f = build_fixture("dmt024_transfer")
  let codex_lease = match
    f.svc.issue_recall_lease(
      f.codex_cert_hex,
      f.peer,
      "launch-codex-0",
      "pfm",
      sha256_hex("pkt-codex"),
      f.now_s,
      f.now_mono,
    ) {
    Ok(l) => l
    Err(e) => abort(e.error_code)
  }
  let codex_lease_b = match hex_to_bytes(codex_lease.lease_id_hex) {
    Ok(b) => b
    Err(e) => abort(e)
  }
  // Prepare Muse incoming writer lease at epoch 0 (cannot write BEFORE transfer!)
  let muse_pre_lease = match
    f.svc.issue_recall_lease(
      f.muse_cert_hex,
      f.peer,
      "launch-muse-1",
      "pfm",
      sha256_hex("pkt-muse-pre"),
      f.now_s,
      f.now_mono,
    ) {
    Ok(l) => l
    Err(e) => abort(e.error_code)
  }
  let muse_pre_lease_b = match hex_to_bytes(muse_pre_lease.lease_id_hex) {
    Ok(b) => b
    Err(e) => abort(e)
  }
  // Independent PFM reader seat M1 obtains read lease
  let m1_lease = match
    f.svc.issue_recall_lease(
      f.reader_cert_hex,
      f.peer,
      "launch-seat-m1",
      "pfm",
      sha256_hex("pkt-m1"),
      f.now_s,
      f.now_mono,
    ) {
    Ok(l) => l
    Err(e) => abort(e.error_code)
  }
  let m1_lease_b = match hex_to_bytes(m1_lease.lease_id_hex) {
    Ok(b) => b
    Err(e) => abort(e)
  }

  // Muse CANNOT act as writer before activation at epoch 0!
  let pre_args = make_canonical_args("muse-early-write")
  let ch_early = issue_conn_challenge(
    f.svc,
    f.peer,
    "conn-muse",
    WIRE_PROFILE_NATIVE_V2,
    f.now_s,
    f.now_mono,
  )
  let early_env = sign_req(
    {
      instance_id: f.instance_id,
      cert_der_sha256: f.muse_cert_bytes,
      session_id: f.muse_session_id,
      connection_challenge: ch_early,
      request_id: make_fixed_bytes(16, b'\x10'),
      operation: { capability_bit: 8, command_verb: "flush:write" },
      target: {
        tenant: "pfm",
        workspace: Some("pfm"),
        kind: TARGET_KIND_WORKSPACE,
        resource_id: None,
      },
      args_sha256: sha256_bytes(pre_args),
      expires_utc_s: f.now_s + 30L,
      lease_id: Some(muse_pre_lease_b),
      approval_sha256: None,
      share_sha256: None,
    },
    f.muse_kp.seed,
  )
  match
    f.svc.execute_request({
      connection_id: "conn-muse",
      peer: f.peer,
      profile_id: WIRE_PROFILE_NATIVE_V2,
      launch_id: "launch-muse-1",
      envelope: early_env,
      args_cbor: pre_args,
      approval_envelope: None,
      now_utc_s: f.now_s,
      now_mono_ms: f.now_mono,
      requested_bytes: 0L,
      requested_inodes: 0L,
      turn_cost: 1,
      token_cost: 10L,
      fault: WriteBoundaryFault::NoFault,
    }) {
    Err(d) => assert_eq(d.error_code, "WRITER_FENCED_OR_NOT_HOLDER")
    Ok(_) => abort("incoming writer must not write before activation")
  }

  // Stage an in-flight write from Codex AND register an unresolved native provider reservation!
  let old_write_args = make_canonical_args("codex-inflight-write")
  let ch_codex = issue_conn_challenge(
    f.svc,
    f.peer,
    "conn-codex",
    WIRE_PROFILE_NATIVE_V2,
    f.now_s,
    f.now_mono,
  )
  let codex_inflight_env = sign_req(
    {
      instance_id: f.instance_id,
      cert_der_sha256: f.codex_cert_bytes,
      session_id: f.codex_session_id,
      connection_challenge: ch_codex,
      request_id: make_fixed_bytes(16, b'\x11'),
      operation: { capability_bit: 8, command_verb: "flush:write" },
      target: {
        tenant: "pfm",
        workspace: Some("pfm"),
        kind: TARGET_KIND_WORKSPACE,
        resource_id: None,
      },
      args_sha256: sha256_bytes(old_write_args),
      expires_utc_s: f.now_s + 30L,
      lease_id: Some(codex_lease_b),
      approval_sha256: None,
      share_sha256: None,
    },
    f.codex_kp.seed,
  )
  let staged_old_write = match
    f.svc.admit_and_stage_request({
      connection_id: "conn-codex",
      peer: f.peer,
      profile_id: WIRE_PROFILE_NATIVE_V2,
      launch_id: "launch-codex-0",
      envelope: codex_inflight_env,
      args_cbor: old_write_args,
      approval_envelope: None,
      now_utc_s: f.now_s,
      now_mono_ms: f.now_mono,
      requested_bytes: 0L,
      requested_inodes: 0L,
      turn_cost: 1,
      token_cost: 10L,
      fault: WriteBoundaryFault::NoFault,
    }) {
    Ok(s) => s
    Err(e) => abort(e.error_code)
  }
  assert_true(
    f.svc.create_provider_reservation({
      reservation_id: "res-codex-sign-001",
      tenant_id: "pfm",
      workspace_id: "pfm",
      intent_digest_hex: staged_old_write.intent_digest_hex,
      owner_holder_epoch: 0L,
      owner_cert_hex: f.codex_cert_hex,
      status: ProviderReservationStatus::Reserved,
      cost_units: 250L,
      recovered_by_cert_hex: "",
    })
    is Ok(_),
  )

  let muse_spki_bytes = match hex_to_bytes(f.muse_spki_hex) {
    Ok(b) => b
    Err(e) => abort(e)
  }
  let inc_ch = make_fixed_bytes(32, b'\xcc')

  let build_transfer_pair = fn(
    tid : Bytes,
    exp_ep : Int64,
    nxt_ep : Int64,
    head : Bytes,
    out_cert : Bytes,
    in_cert : Bytes,
    in_spki : Bytes,
    auth_cert : Bytes,
    auth_seed : Bytes,
    in_seed : Bytes,
  ) -> (SignedEnvelope, SignedEnvelope) {
    let tb = match
      encode_holder_transfer_body({
        instance_id: f.instance_id,
        tenant: "pfm",
        workspace: "pfm",
        transfer_id: tid,
        expected_epoch: exp_ep,
        next_epoch: nxt_ep,
        expected_k15_head_sha256: head,
        outgoing_writer_cert_sha256: out_cert,
        incoming_writer_cert_sha256: in_cert,
        incoming_spki_sha256: in_spki,
        authorizing_cert_sha256: auth_cert,
        expires_utc_s: f.now_s + 120L,
      }) {
      Ok(b) => b
      Err(e) => abort(e.error_code)
    }
    let t_env = match
      sign_canonical_envelope(DOMAIN_HOLDER_TRANSFER_V1, tb, auth_seed) {
      Ok(e) => e
      Err(e) => abort(e.error_code)
    }
    let ab = match
      encode_holder_accept_body({
        instance_id: f.instance_id,
        transfer_body_sha256: sha256_bytes(tb),
        incoming_challenge: inc_ch,
      }) {
      Ok(b) => b
      Err(e) => abort(e.error_code)
    }
    let a_env = match
      sign_canonical_envelope(DOMAIN_HOLDER_ACCEPT_V1, ab, in_seed) {
      Ok(e) => e
      Err(e) => abort(e.error_code)
    }
    (t_env, a_env)
  }

  // Negative transfers: stale head, wrong incoming key, skipped next_epoch
  let (t_stale_head, a_stale_head) = build_transfer_pair(
    make_fixed_bytes(16, b'\xd1'),
    0L,
    1L,
    sha256_bytes(str_to_utf8("stale-head")),
    f.codex_cert_bytes,
    f.muse_cert_bytes,
    muse_spki_bytes,
    f.codex_cert_bytes,
    f.codex_kp.seed,
    f.muse_kp.seed,
  )
  match
    f.svc.commit_holder_transfer(
      t_stale_head,
      a_stale_head,
      inc_ch,
      "pfm-muse",
      f.now_s,
    ) {
    Err(d) => assert_eq(d.error_code, "TRANSFER_STALE_K15_HEAD")
    Ok(_) => abort("stale K15 head must fail")
  }
  let (t_bad_key, a_bad_key) = build_transfer_pair(
    make_fixed_bytes(16, b'\xd2'),
    0L,
    1L,
    f.init_k15_head,
    f.codex_cert_bytes,
    f.muse_cert_bytes,
    make_fixed_bytes(32, b'\xee'),
    f.codex_cert_bytes,
    f.codex_kp.seed,
    f.muse_kp.seed,
  )
  match
    f.svc.commit_holder_transfer(t_bad_key, a_bad_key, inc_ch, "pfm-muse", f.now_s) {
    Err(d) => assert_eq(d.error_code, "TRANSFER_INCOMING_KEY_MISMATCH")
    Ok(_) => abort("wrong incoming key must fail")
  }

  // Valid transfer 0 -> 1 signed by outgoing holder (Codex) + accepted by Muse!
  let tid01 = make_fixed_bytes(16, b'\xd9')
  let (t01, a01) = build_transfer_pair(
    tid01,
    0L,
    1L,
    f.init_k15_head,
    f.codex_cert_bytes,
    f.muse_cert_bytes,
    muse_spki_bytes,
    f.codex_cert_bytes,
    f.codex_kp.seed,
    f.muse_kp.seed,
  )
  let ev01 = match
    f.svc.commit_holder_transfer(t01, a01, inc_ch, "pfm-muse", f.now_s + 1L) {
    Ok(ev) => ev
    Err(e) => abort("transfer 0->1 failed: " + e.error_code)
  }
  assert_eq(ev01.from_epoch, 0L)
  assert_eq(ev01.to_epoch, 1L)

  // Reject second commit / replay of same transfer (outgoing holder cert is now revoked)!
  match f.svc.commit_holder_transfer(t01, a01, inc_ch, "pfm-muse", f.now_s + 1L) {
    Err(d) => {
      assert_eq(d.exit_code(), 3)
      assert_true(
        d.error_code == "TRANSFER_ALREADY_COMMITTED" ||
        d.error_code == "TRANSFER_CERT_REVOKED",
      )
    }
    Ok(_) => abort("second commit of transfer MUST be rejected")
  }

  // Staged pre-transfer write from Codex is FENCED at publication guard!
  match
    f.svc.commit_staged_publication(
      staged_old_write,
      f.now_s + 1L,
      f.now_mono + 1000L,
      WriteBoundaryFault::NoFault,
    ) {
    Err(d) => {
      assert_eq(d.exit_code(), 3)
      assert_eq(d.error_code, "REVOKED_AT_PUBLICATION_BOUNDARY")
    }
    Ok(_) => abort("pending old-holder write MUST be fenced after transfer")
  }
  // Old writer CANNOT issue seat credentials after transfer!
  let issue_args = make_canonical_args("issue-seat-m7")
  let ch_iss = issue_conn_challenge(
    f.svc,
    f.peer,
    "conn-codex",
    WIRE_PROFILE_NATIVE_V2,
    f.now_s + 2L,
    f.now_mono + 2000L,
  )
  let old_issue_env = sign_req(
    {
      instance_id: f.instance_id,
      cert_der_sha256: f.codex_cert_bytes,
      session_id: f.codex_session_id,
      connection_challenge: ch_iss,
      request_id: make_fixed_bytes(16, b'\x12'),
      operation: { capability_bit: 9, command_verb: "cert:issue_seat" },
      target: {
        tenant: "pfm",
        workspace: Some("pfm"),
        kind: TARGET_KIND_WORKSPACE,
        resource_id: None,
      },
      args_sha256: sha256_bytes(issue_args),
      expires_utc_s: f.now_s + 30L,
      lease_id: None,
      approval_sha256: None,
      share_sha256: None,
    },
    f.codex_kp.seed,
  )
  match
    f.svc.execute_request({
      connection_id: "conn-codex",
      peer: f.peer,
      profile_id: WIRE_PROFILE_NATIVE_V2,
      launch_id: "launch-codex-0",
      envelope: old_issue_env,
      args_cbor: issue_args,
      approval_envelope: None,
      now_utc_s: f.now_s + 2L,
      now_mono_ms: f.now_mono + 2000L,
      requested_bytes: 0L,
      requested_inodes: 0L,
      turn_cost: 0,
      token_cost: 0L,
      fault: WriteBoundaryFault::NoFault,
    }) {
    Err(d) => assert_eq(d.exit_code(), 3)
    Ok(_) => abort("old holder seat issuance MUST be denied")
  }

  // Independent reader seat M1 KEEPS its read leaf & lease unaffected!
  let q_args = make_canonical_args("kg-query-m1")
  let ch_m1 = issue_conn_challenge(
    f.svc,
    f.peer,
    "conn-m1",
    WIRE_PROFILE_NATIVE_V2,
    f.now_s + 2L,
    f.now_mono + 2000L,
  )
  let m1_env = sign_req(
    {
      instance_id: f.instance_id,
      cert_der_sha256: f.reader_cert_bytes,
      session_id: f.reader_session_id,
      connection_challenge: ch_m1,
      request_id: make_fixed_bytes(16, b'\x13'),
      operation: { capability_bit: 3, command_verb: "kg:query" },
      target: {
        tenant: "pfm",
        workspace: Some("pfm"),
        kind: TARGET_KIND_WORKSPACE,
        resource_id: None,
      },
      args_sha256: sha256_bytes(q_args),
      expires_utc_s: f.now_s + 30L,
      lease_id: Some(m1_lease_b),
      approval_sha256: None,
      share_sha256: None,
    },
    f.reader_kp.seed,
  )
  assert_true(
    f.svc.execute_request({
      connection_id: "conn-m1",
      peer: f.peer,
      profile_id: WIRE_PROFILE_NATIVE_V2,
      launch_id: "launch-seat-m1",
      envelope: m1_env,
      args_cbor: q_args,
      approval_envelope: None,
      now_utc_s: f.now_s + 2L,
      now_mono_ms: f.now_mono + 2000L,
      requested_bytes: 0L,
      requested_inodes: 0L,
      turn_cost: 1,
      token_cost: 10L,
      fault: WriteBoundaryFault::NoFault,
    })
    is Ok(_),
  )

  // Provider reservation is RETAINED (`Reserved`, still charged) until incoming holder has fresh recall + sign:recover!
  assert_eq(
    f.svc.load_provider_reservation("res-codex-sign-001").unwrap().status,
    ProviderReservationStatus::Reserved,
  )
  // Muse tries to recover BEFORE fresh recall (using pre-transfer lease) -> DENIED exit 5!
  // RB-05: canonical args_cbor explicitly binds BOTH reservation_id AND stored intent_digest_hex!
  let rec_args = match
    cbor_encode(
      CborValue::CArray([
        CborValue::CText("res-codex-sign-001"),
        CborValue::CText(staged_old_write.intent_digest_hex),
      ]),
    ) {
    Ok(b) => b
    Err(e) => abort(e)
  }
  let ch_rec1 = issue_conn_challenge(
    f.svc,
    f.peer,
    "conn-muse",
    WIRE_PROFILE_NATIVE_V2,
    f.now_s + 2L,
    f.now_mono + 2000L,
  )
  let rec_env1 = sign_req(
    {
      instance_id: f.instance_id,
      cert_der_sha256: f.muse_cert_bytes,
      session_id: f.muse_session_id,
      connection_challenge: ch_rec1,
      request_id: make_fixed_bytes(16, b'\x14'),
      operation: { capability_bit: 19, command_verb: "sign:recover" },
      target: {
        tenant: "pfm",
        workspace: Some("pfm"),
        kind: TARGET_KIND_WORKSPACE,
        resource_id: None,
      },
      args_sha256: sha256_bytes(rec_args),
      expires_utc_s: f.now_s + 30L,
      lease_id: Some(muse_pre_lease_b),
      approval_sha256: None,
      share_sha256: None,
    },
    f.muse_kp.seed,
  )
  match
    f.svc.recover_provider_reservation("res-codex-sign-001", {
      connection_id: "conn-muse",
      peer: f.peer,
      profile_id: WIRE_PROFILE_NATIVE_V2,
      launch_id: "launch-muse-1",
      envelope: rec_env1,
      args_cbor: rec_args,
      approval_envelope: None,
      now_utc_s: f.now_s + 2L,
      now_mono_ms: f.now_mono + 2000L,
      requested_bytes: 0L,
      requested_inodes: 0L,
      turn_cost: 1,
      token_cost: 10L,
      fault: WriteBoundaryFault::NoFault,
    }) {
    Err(d) => assert_eq(d.exit_code(), 5)
    Ok(_) => abort("incoming holder MUST obtain fresh recall before recovery")
  }
  assert_eq(
    f.svc.load_provider_reservation("res-codex-sign-001").unwrap().status,
    ProviderReservationStatus::Reserved,
  )

  // Muse obtains fresh recall lease at epoch 1 -> now BOTH write AND sign:recover succeed!
  let muse_fresh_lease = match
    f.svc.issue_recall_lease(
      f.muse_cert_hex,
      f.peer,
      "launch-muse-1",
      "pfm",
      sha256_hex("pkt-muse-epoch1"),
      f.now_s + 3L,
      f.now_mono + 3000L,
    ) {
    Ok(l) => l
    Err(e) => abort(e.error_code)
  }
  assert_eq(muse_fresh_lease.holder_epoch, 1L)
  let muse_fresh_b = match hex_to_bytes(muse_fresh_lease.lease_id_hex) {
    Ok(b) => b
    Err(e) => abort(e)
  }
  let ch_rec2 = issue_conn_challenge(
    f.svc,
    f.peer,
    "conn-muse",
    WIRE_PROFILE_NATIVE_V2,
    f.now_s + 3L,
    f.now_mono + 3000L,
  )
  let rec_env2 = sign_req(
    {
      instance_id: f.instance_id,
      cert_der_sha256: f.muse_cert_bytes,
      session_id: f.muse_session_id,
      connection_challenge: ch_rec2,
      request_id: make_fixed_bytes(16, b'\x15'),
      operation: { capability_bit: 19, command_verb: "sign:recover" },
      target: {
        tenant: "pfm",
        workspace: Some("pfm"),
        kind: TARGET_KIND_WORKSPACE,
        resource_id: None,
      },
      args_sha256: sha256_bytes(rec_args),
      expires_utc_s: f.now_s + 30L,
      lease_id: Some(muse_fresh_b),
      approval_sha256: None,
      share_sha256: None,
    },
    f.muse_kp.seed,
  )
  let recovered = match
    f.svc.recover_provider_reservation("res-codex-sign-001", {
      connection_id: "conn-muse",
      peer: f.peer,
      profile_id: WIRE_PROFILE_NATIVE_V2,
      launch_id: "launch-muse-1",
      envelope: rec_env2,
      args_cbor: rec_args,
      approval_envelope: None,
      now_utc_s: f.now_s + 3L,
      now_mono_ms: f.now_mono + 3000L,
      requested_bytes: 0L,
      requested_inodes: 0L,
      turn_cost: 1,
      token_cost: 10L,
      fault: WriteBoundaryFault::NoFault,
    }) {
    Ok(r) => r
    Err(e) => abort("sign:recover failed: " + e.error_code)
  }
  assert_eq(recovered.status, ProviderReservationStatus::Reconciled)
  assert_eq(recovered.recovered_by_cert_hex, f.muse_cert_hex)

  // Repeat transfer 1 -> 2 using AUTHORIZED TENANT CA override directly!
  let w2_kp = match ed25519_keypair_from_seed(make_test_seed(99)) {
    Ok(k) => k
    Err(e) => abort(e)
  }
  let w2_spki = match ed25519_spki_der(w2_kp.public_key) {
    Ok(b) => b
    Err(e) => abort(e)
  }
  let w2_spki_sha = sha256_bytes(w2_spki)
  let w2_cert = sha256_bytes(concat_bytes([str_to_utf8("cert:pfm-writer-2"), w2_spki]))
  let w2_sess = make_fixed_bytes(16, b'\x99')
  let _ = f.svc.enroll_cert({
    cert_sha256_hex: bytes_to_hex(w2_cert),
    spki_sha256_hex: bytes_to_hex(w2_spki_sha),
    public_key: w2_kp.public_key,
    issuer_ca_sha256_hex: f.ca_cert_hex,
    issuer_ski_serial: "ca-ski:0099",
    scope: {
      instance_id_hex: bytes_to_hex(f.instance_id),
      tenant_id: "pfm",
      namespace_prefix: "tenant:pfm/pfm",
      role: @contracts.CertRole::SessionLeaf,
      path_len: 0,
      capability_mask: @contracts.CAP_CONTEXT_RECALL | @contracts.CAP_FLUSH,
      limits: default_test_limits(),
      not_before_ms: (f.now_s - 600L) * 1000L,
      not_after_ms: (f.now_s + 3600L) * 1000L,
    },
    bound_uid: f.peer.uid,
    bound_gid: f.peer.gid,
    launch_id: "launch-w2",
    session_id_hex: bytes_to_hex(w2_sess),
    is_approval_leaf: false,
    is_revoker: false,
  })
  let head1_bytes = match hex_to_bytes(ev01.new_k15_head_hex) {
    Ok(b) => b
    Err(e) => abort(e)
  }
  let (t12_ca, a12_ca) = build_transfer_pair(
    make_fixed_bytes(16, b'\xda'),
    1L,
    2L,
    head1_bytes,
    f.muse_cert_bytes,
    w2_cert,
    w2_spki_sha,
    f.ca_cert_bytes, // Authorized Tenant CA override!
    f.ca_kp.seed,
    w2_kp.seed,
  )
  let ev12 = match
    f.svc.commit_holder_transfer(t12_ca, a12_ca, inc_ch, "pfm-writer-2", f.now_s + 4L) {
    Ok(e) => e
    Err(e) => abort("CA override transfer failed: " + e.error_code)
  }
  assert_eq(ev12.to_epoch, 2L)

  // Replay of CA-signed transfer (CA cert is still active!) MUST specifically fail on TRANSFER_ALREADY_COMMITTED!
  match
    f.svc.commit_holder_transfer(
      t12_ca,
      a12_ca,
      inc_ch,
      "pfm-writer-2",
      f.now_s + 4L,
    ) {
    Err(d) => {
      assert_eq(d.exit_code(), 3)
      assert_eq(d.error_code, "TRANSFER_ALREADY_COMMITTED")
    }
    Ok(_) => abort("second commit of CA transfer MUST fail")
  }

  // Restart & verify epoch 2 and K15 head persist!
  f.svc.close()
  let svc2 = match
    DreamscapeService::open(
      f.db_path,
      f.hw_path,
      f.instance_id,
      f.boot_id,
      f.policy_digest,
      f.now_s + 5L,
      DEFAULT_MAX_REVOCATION_SYNC_AGE_S,
    ) {
    Ok(s) => s
    Err(e) => abort(e.error_code)
  }
  let ws_after = svc2.load_workspace("pfm", "pfm").unwrap()
  assert_eq(ws_after.holder_epoch, 2L)
  assert_eq(ws_after.k15_head_sha256_hex, ev12.new_k15_head_hex)
  assert_eq(ws_after.active_holder_id, "pfm-writer-2")

  svc2.close()
  cleanup_test_files(f.db_path, f.hw_path)
}

// ============================================================================
// Test 10: Structured Denials (exit 1..5, 3+5 -> 3, zero mutation) & Scoped Audit Receipts (`DMT-018`, `DMT-020`)
// ============================================================================

///|
test "DMT-018 & DMT-020: structured denials exit 1..5 (and 3+5->3) with zero mutation, secret redaction & cross-tenant audit isolation across restart" {
  let f = build_fixture("dmt018_020_denials_audit")
  let lease = match
    f.svc.issue_recall_lease(
      f.codex_cert_hex,
      f.peer,
      "launch-codex-0",
      "pfm",
      sha256_hex("pkt-d18"),
      f.now_s,
      f.now_mono,
    ) {
    Ok(l) => l
    Err(e) => abort(e.error_code)
  }
  let lease_b = match hex_to_bytes(lease.lease_id_hex) {
    Ok(b) => b
    Err(e) => abort(e)
  }
  let args = make_canonical_args("denial-check")

  // Exit 2: InvalidInput (wildcard workspace target)
  let ch2 = issue_conn_challenge(
    f.svc,
    f.peer,
    "conn-d",
    WIRE_PROFILE_NATIVE_V2,
    f.now_s,
    f.now_mono,
  )
  let env_bad_target = sign_req(
    {
      instance_id: f.instance_id,
      cert_der_sha256: f.codex_cert_bytes,
      session_id: f.codex_session_id,
      connection_challenge: ch2,
      request_id: make_fixed_bytes(16, b'\x02'),
      operation: { capability_bit: 8, command_verb: "flush:write" },
      target: {
        tenant: "pfm",
        workspace: Some("*"),
        kind: TARGET_KIND_WORKSPACE,
        resource_id: None,
      },
      args_sha256: sha256_bytes(args),
      expires_utc_s: f.now_s + 30L,
      lease_id: Some(lease_b),
      approval_sha256: None,
      share_sha256: None,
    },
    f.codex_kp.seed,
  )
  match
    f.svc.execute_request({
      connection_id: "conn-d",
      peer: f.peer,
      profile_id: WIRE_PROFILE_NATIVE_V2,
      launch_id: "launch-codex-0",
      envelope: env_bad_target,
      args_cbor: args,
      approval_envelope: None,
      now_utc_s: f.now_s,
      now_mono_ms: f.now_mono,
      requested_bytes: 0L,
      requested_inodes: 0L,
      turn_cost: 1,
      token_cost: 10L,
      fault: WriteBoundaryFault::NoFault,
    }) {
    Err(d) => assert_eq(d.exit_code(), 2)
    Ok(_) => abort("expected exit 2")
  }

  // Exit 3 + Exit 5 COMBINED (reader leaf lacks CAP_FLUSH AND presents NO lease) -> MUST return exit 3!
  let ch35 = issue_conn_challenge(
    f.svc,
    f.peer,
    "conn-d",
    WIRE_PROFILE_NATIVE_V2,
    f.now_s,
    f.now_mono,
  )
  let env_35 = sign_req(
    {
      instance_id: f.instance_id,
      cert_der_sha256: f.reader_cert_bytes,
      session_id: f.reader_session_id,
      connection_challenge: ch35,
      request_id: make_fixed_bytes(16, b'\x35'),
      operation: { capability_bit: 8, command_verb: "flush:write" },
      target: {
        tenant: "pfm",
        workspace: Some("pfm"),
        kind: TARGET_KIND_WORKSPACE,
        resource_id: None,
      },
      args_sha256: sha256_bytes(args),
      expires_utc_s: f.now_s + 30L,
      lease_id: None, // ALSO missing lease (exit 5)!
      approval_sha256: None,
      share_sha256: None,
    },
    f.reader_kp.seed,
  )
  match
    f.svc.execute_request({
      connection_id: "conn-d",
      peer: f.peer,
      profile_id: WIRE_PROFILE_NATIVE_V2,
      launch_id: "launch-seat-m1",
      envelope: env_35,
      args_cbor: args,
      approval_envelope: None,
      now_utc_s: f.now_s,
      now_mono_ms: f.now_mono,
      requested_bytes: 0L,
      requested_inodes: 0L,
      turn_cost: 1,
      token_cost: 10L,
      fault: WriteBoundaryFault::NoFault,
    }) {
    Err(d) => assert_eq(d.exit_code(), 3) // precedence: exit 3 beats exit 5!
    Ok(_) => abort("combined 3+5 MUST return exit 3")
  }

  // Exit 4: QuotaExceeded (authorized request exceeding max_bytes ceiling)
  let ch4 = issue_conn_challenge(
    f.svc,
    f.peer,
    "conn-d",
    WIRE_PROFILE_NATIVE_V2,
    f.now_s,
    f.now_mono,
  )
  let env_4 = sign_req(
    {
      instance_id: f.instance_id,
      cert_der_sha256: f.codex_cert_bytes,
      session_id: f.codex_session_id,
      connection_challenge: ch4,
      request_id: make_fixed_bytes(16, b'\x04'),
      operation: { capability_bit: 8, command_verb: "flush:write" },
      target: {
        tenant: "pfm",
        workspace: Some("pfm"),
        kind: TARGET_KIND_WORKSPACE,
        resource_id: None,
      },
      args_sha256: sha256_bytes(args),
      expires_utc_s: f.now_s + 30L,
      lease_id: Some(lease_b),
      approval_sha256: None,
      share_sha256: None,
    },
    f.codex_kp.seed,
  )
  match
    f.svc.execute_request({
      connection_id: "conn-d",
      peer: f.peer,
      profile_id: WIRE_PROFILE_NATIVE_V2,
      launch_id: "launch-codex-0",
      envelope: env_4,
      args_cbor: args,
      approval_envelope: None,
      now_utc_s: f.now_s,
      now_mono_ms: f.now_mono,
      requested_bytes: 99_999_999L, // exceeds 1 MiB ceiling!
      requested_inodes: 0L,
      turn_cost: 1,
      token_cost: 10L,
      fault: WriteBoundaryFault::NoFault,
    }) {
    Err(d) => assert_eq(d.exit_code(), 4)
    Ok(_) => abort("expected exit 4 QuotaExceeded")
  }

  // Exit 5: LeaseFreshnessDenied (authorized request missing lease)
  let ch5 = issue_conn_challenge(
    f.svc,
    f.peer,
    "conn-d",
    WIRE_PROFILE_NATIVE_V2,
    f.now_s,
    f.now_mono,
  )
  let env_5 = sign_req(
    {
      instance_id: f.instance_id,
      cert_der_sha256: f.codex_cert_bytes,
      session_id: f.codex_session_id,
      connection_challenge: ch5,
      request_id: make_fixed_bytes(16, b'\x05'),
      operation: { capability_bit: 8, command_verb: "flush:write" },
      target: {
        tenant: "pfm",
        workspace: Some("pfm"),
        kind: TARGET_KIND_WORKSPACE,
        resource_id: None,
      },
      args_sha256: sha256_bytes(args),
      expires_utc_s: f.now_s + 30L,
      lease_id: None,
      approval_sha256: None,
      share_sha256: None,
    },
    f.codex_kp.seed,
  )
  match
    f.svc.execute_request({
      connection_id: "conn-d",
      peer: f.peer,
      profile_id: WIRE_PROFILE_NATIVE_V2,
      launch_id: "launch-codex-0",
      envelope: env_5,
      args_cbor: args,
      approval_envelope: None,
      now_utc_s: f.now_s,
      now_mono_ms: f.now_mono,
      requested_bytes: 0L,
      requested_inodes: 0L,
      turn_cost: 1,
      token_cost: 10L,
      fault: WriteBoundaryFault::NoFault,
    }) {
    Err(d) => assert_eq(d.exit_code(), 5)
    Ok(_) => abort("expected exit 5 LeaseFreshnessDenied")
  }

  // Exit 1: RuntimeUnavailable (clock rollback below protected high-water)
  match
    f.svc.execute_request({
      connection_id: "conn-d",
      peer: f.peer,
      profile_id: WIRE_PROFILE_NATIVE_V2,
      launch_id: "launch-codex-0",
      envelope: env_5,
      args_cbor: args,
      approval_envelope: None,
      now_utc_s: f.now_s - 500L,
      now_mono_ms: f.now_mono,
      requested_bytes: 0L,
      requested_inodes: 0L,
      turn_cost: 1,
      token_cost: 10L,
      fault: WriteBoundaryFault::NoFault,
    }) {
    Err(d) => assert_eq(d.exit_code(), 1)
    Ok(_) => abort("expected exit 1 RuntimeUnavailable on clock rollback")
  }

  // Verify ZERO mutation on workspace durable state after ALL exit 1..5 denials!
  let ws_zero = f.svc.load_workspace("pfm", "pfm").unwrap()
  assert_eq(ws_zero.effect_count, 0L)
  assert_eq(ws_zero.generation, 1L)
  assert_eq(ws_zero.used_bytes, 0L)
  assert_eq(ws_zero.used_inodes, 0L)

  // Verify secret redaction in structured denials!
  let secret_denial = make_denial(
    @contracts.DenialCode::AuthorizationDenied,
    "SECRET_TEST",
    "leaked -----BEGIN PRIVATE KEY----- vault://secret/foo",
  )
  assert_false(contains_forbidden_secret_material(secret_denial.redacted_message))
  assert_eq(secret_denial.redacted_message, "[REDACTED_SENSITIVE_MATERIAL]")

  // Restart service and reconcile hash-chained scoped audit receipts (`DMT-020`)
  f.svc.close()
  let svc2 = match
    DreamscapeService::open(
      f.db_path,
      f.hw_path,
      f.instance_id,
      f.boot_id,
      f.policy_digest,
      f.now_s + 1L,
      DEFAULT_MAX_REVOCATION_SYNC_AGE_S,
    ) {
    Ok(s) => s
    Err(e) => abort(e.error_code)
  }
  let pfm_receipts = match svc2.query_audit_receipts("pfm", "pfm") {
    Ok(r) => r
    Err(e) => abort(e.error_code)
  }
  assert_true(pfm_receipts.length() >= 4) // 1 recall + 3 recorded denials (exit 3, 4, 5)
  assert_true(verify_tenant_audit_chain(pfm_receipts) is Ok(_))

  // Unrelated tenant CANNOT inspect pfm's audit receipts!
  match svc2.query_audit_receipts("crypto", "pfm") {
    Err(d) => {
      assert_eq(d.exit_code(), 3)
      assert_eq(d.error_code, "CROSS_TENANT_AUDIT_DENIED")
    }
    Ok(_) => abort("unrelated tenant MUST be denied audit inspection")
  }

  svc2.close()
  cleanup_test_files(f.db_path, f.hw_path)
}

// ============================================================================
// Test 11: Named AF_UNIX Listen/Connect/Accept + SO_PEERCRED, Approval Retry & Monotonic Boundaries
// ============================================================================

///|
test "integration: named AF_UNIX socket + SO_PEERCRED, approval-gated crash retry & monotonic challenge/lease boundaries" {
  let f = build_fixture("integration_named_unix")
  let sock_path = test_scratch_dir + "/dreamscape-svc-test.sock"
  fs_unlink(sock_path)

  // 1. Named AF_UNIX listen -> connect -> accept -> real kernel SO_PEERCRED
  let listen_fd = match unix_listen(sock_path) {
    Ok(fd) => fd
    Err(e) => abort(e)
  }
  let cli_fd = match unix_connect(sock_path) {
    Ok(fd) => fd
    Err(e) => {
      unix_close(listen_fd)
      fs_unlink(sock_path)
      abort(e)
    }
  }
  let srv_fd = match unix_accept(listen_fd, 2000) {
    Ok(fd) => fd
    Err(e) => {
      unix_close(cli_fd)
      unix_close(listen_fd)
      fs_unlink(sock_path)
      abort(e)
    }
  }
  let accepted_peer = match unix_peercred(srv_fd) {
    Ok(p) => p
    Err(e) => abort(e)
  }
  assert_eq(accepted_peer.uid, f.peer.uid)
  assert_eq(accepted_peer.gid, f.peer.gid)
  assert_eq(accepted_peer.pid, f.peer.pid)
  let probe = match
    encode_wire_hello({
      client_versions: [@contracts.DREAMSCAPE_WIRE_V2],
      max_frame_bytes: 4096,
      profile_id: WIRE_PROFILE_NATIVE_V2,
    }) {
    Ok(b) => b
    Err(e) => abort(e.error_code)
  }
  assert_true(socket_send_frame(cli_fd, probe, 4096) is Ok(_))
  let got = match socket_recv_frame(srv_fd, 4096, 2000) {
    Ok(b) => b
    Err(e) => abort(e.error_code)
  }
  assert_eq(got, probe)
  unix_close(cli_fd)
  unix_close(srv_fd)
  unix_close(listen_fd)
  fs_unlink(sock_path)

  // 2. Monotonic challenge expiration (> 60s even when UTC has not moved!)
  let ch_mono = issue_conn_challenge(
    f.svc,
    f.peer,
    "conn-mono",
    WIRE_PROFILE_NATIVE_V2,
    f.now_s,
    f.now_mono,
  )
  match
    f.svc.challenges.validate_and_consume(
      ch_mono,
      f.peer,
      f.instance_id,
      f.boot_id,
      "conn-mono",
      WIRE_PROFILE_NATIVE_V2,
      f.now_s, // UTC unchanged!
      f.now_mono + 60_001L, // monotonic clock passed 60s cap!
    ) {
    Err(d) => {
      assert_eq(d.exit_code(), 3)
      assert_eq(d.error_code, "CHALLENGE_EXPIRED_MONO")
    }
    Ok(_) => abort("monotonic >60s challenge must expire")
  }

  // 3. Approval-gated mutation crashes AFTER receipt commit -> restart -> retry returns ReplayedFromReceipt!
  let lease = match
    f.svc.issue_recall_lease(
      f.codex_cert_hex,
      f.peer,
      "launch-codex-0",
      "pfm",
      sha256_hex("pkt-appr-retry"),
      f.now_s,
      f.now_mono,
    ) {
    Ok(l) => l
    Err(e) => abort(e.error_code)
  }
  let lease_b = match hex_to_bytes(lease.lease_id_hex) {
    Ok(b) => b
    Err(e) => abort(e)
  }
  let op : OperationSpec = { capability_bit: 15, command_verb: "flush:delete" }
  let target : ConcreteTarget = {
    tenant: "pfm",
    workspace: Some("pfm"),
    kind: TARGET_KIND_WORKSPACE,
    resource_id: None,
  }
  let args = make_canonical_args("destructive-flush-retry")
  let appr_body = match
    encode_approval_body({
      instance_id: f.instance_id,
      approval_id: make_fixed_bytes(16, b'\xbb'),
      approval_cert_der_sha256: f.approval_cert_bytes,
      session_cert_der_sha256: f.codex_cert_bytes,
      operation: op,
      target,
      args_sha256: sha256_bytes(args),
      reviewed_plan_sha256: f.init_plan,
      target_revision_sha256: f.init_rev,
      expires_utc_s: f.now_s + 180L,
    }) {
    Ok(b) => b
    Err(e) => abort(e.error_code)
  }
  let appr_env = match
    sign_canonical_envelope(DOMAIN_APPROVAL_V1, appr_body, f.approval_kp.seed) {
    Ok(e) => e
    Err(e) => abort(e.error_code)
  }
  let rid = make_fixed_bytes(16, b'\xbc')
  let ch_first = issue_conn_challenge(
    f.svc,
    f.peer,
    "conn-ar",
    WIRE_PROFILE_NATIVE_V2,
    f.now_s,
    f.now_mono,
  )
  let env_first = sign_req(
    {
      instance_id: f.instance_id,
      cert_der_sha256: f.codex_cert_bytes,
      session_id: f.codex_session_id,
      connection_challenge: ch_first,
      request_id: rid,
      operation: op,
      target,
      args_sha256: sha256_bytes(args),
      expires_utc_s: f.now_s + 30L,
      lease_id: Some(lease_b),
      approval_sha256: Some(sha256_bytes(appr_body)),
      share_sha256: None,
    },
    f.codex_kp.seed,
  )
  // Crash after commit (reply dropped)
  assert_true(
    f.svc.execute_request({
      connection_id: "conn-ar",
      peer: f.peer,
      profile_id: WIRE_PROFILE_NATIVE_V2,
      launch_id: "launch-codex-0",
      envelope: env_first,
      args_cbor: args,
      approval_envelope: Some(appr_env),
      now_utc_s: f.now_s,
      now_mono_ms: f.now_mono,
      requested_bytes: 0L,
      requested_inodes: 0L,
      turn_cost: 1,
      token_cost: 10L,
      fault: WriteBoundaryFault::FailAfterReceiptCommit,
    })
    is Err(_),
  )
  // Restart and retry with SAME request_id + FRESH challenge -> resolves from durable receipt!
  f.svc.close()
  let svc2 = match
    DreamscapeService::open(
      f.db_path,
      f.hw_path,
      f.instance_id,
      f.boot_id,
      f.policy_digest,
      f.now_s + 1L,
      DEFAULT_MAX_REVOCATION_SYNC_AGE_S,
    ) {
    Ok(s) => s
    Err(e) => abort(e.error_code)
  }
  let ch_retry = issue_conn_challenge(
    svc2,
    f.peer,
    "conn-ar2",
    WIRE_PROFILE_NATIVE_V2,
    f.now_s + 1L,
    f.now_mono + 1000L,
  )
  let env_retry = sign_req(
    {
      instance_id: f.instance_id,
      cert_der_sha256: f.codex_cert_bytes,
      session_id: f.codex_session_id,
      connection_challenge: ch_retry,
      request_id: rid,
      operation: op,
      target,
      args_sha256: sha256_bytes(args),
      expires_utc_s: f.now_s + 30L,
      lease_id: Some(lease_b),
      approval_sha256: Some(sha256_bytes(appr_body)),
      share_sha256: None,
    },
    f.codex_kp.seed,
  )
  match
    svc2.execute_request({
      connection_id: "conn-ar2",
      peer: f.peer,
      profile_id: WIRE_PROFILE_NATIVE_V2,
      launch_id: "launch-codex-0",
      envelope: env_retry,
      args_cbor: args,
      approval_envelope: Some(appr_env),
      now_utc_s: f.now_s + 1L,
      now_mono_ms: f.now_mono + 1000L,
      requested_bytes: 0L,
      requested_inodes: 0L,
      turn_cost: 1,
      token_cost: 10L,
      fault: WriteBoundaryFault::NoFault,
    }) {
    Ok(ReplayedFromReceipt(_, _, 2L)) => ()
    _ => abort("approval-gated retry after commit must return ReplayedFromReceipt")
  }
  assert_eq(svc2.load_workspace("pfm", "pfm").unwrap().effect_count, 1L)

  // 4. Lease token ceiling boundary exceeded -> exit 5 LeaseFreshnessDenied
  let ch_tok = issue_conn_challenge(
    svc2,
    f.peer,
    "conn-ar2",
    WIRE_PROFILE_NATIVE_V2,
    f.now_s + 2L,
    f.now_mono + 2000L,
  )
  let env_tok = sign_req(
    {
      instance_id: f.instance_id,
      cert_der_sha256: f.codex_cert_bytes,
      session_id: f.codex_session_id,
      connection_challenge: ch_tok,
      request_id: make_fixed_bytes(16, b'\xbd'),
      operation: { capability_bit: 8, command_verb: "flush:write" },
      target,
      args_sha256: sha256_bytes(args),
      expires_utc_s: f.now_s + 30L,
      lease_id: Some(lease_b),
      approval_sha256: None,
      share_sha256: None,
    },
    f.codex_kp.seed,
  )
  match
    svc2.execute_request({
      connection_id: "conn-ar2",
      peer: f.peer,
      profile_id: WIRE_PROFILE_NATIVE_V2,
      launch_id: "launch-codex-0",
      envelope: env_tok,
      args_cbor: args,
      approval_envelope: None,
      now_utc_s: f.now_s + 2L,
      now_mono_ms: f.now_mono + 2000L,
      requested_bytes: 0L,
      requested_inodes: 0L,
      turn_cost: 1,
      token_cost: 500_000L, // exceeds 100,000 token lease ceiling!
      fault: WriteBoundaryFault::NoFault,
    }) {
    Err(d) => {
      assert_eq(d.exit_code(), 5)
      assert_eq(d.error_code, "LEASE_TOKEN_LIMIT_EXCEEDED")
    }
    Ok(_) => abort("exceeding lease token ceiling must fail with exit 5")
  }

  svc2.close()
  cleanup_test_files(f.db_path, f.hw_path)
}
