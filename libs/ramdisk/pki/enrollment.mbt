///|
/// One-use session enrollment (`DMT-006`) and Tenant-tier Coordinator CA (`pathLen=0`)
/// 6-seat PFM-MUSE batch issuance (`DMT-023`).
/// Zero Master sign calls during routine session enrollment and seat batches.

///|
/// Server-side single-use enrollment ticket issued by the launcher (`DMT-006`).
#derive(Eq, Debug)
pub(all) struct LaunchTicket {
  ticket_id : Bytes // 32 bytes
  instance_id : Bytes // 16 bytes
  launch_id : String
  peer_principal : String
  tenant_id : String
  enrollment_challenge : Bytes // 32 bytes
  approved_template : CapPayload // owner-approved template ceiling for this session
  expires_utc_s : Int64
  mut consumed : Bool
}

///|
/// Canonical CBOR enrollment proof body (`SOL-MULTITENANT-CA-DESIGN.md` Section 2):
/// `enroll = [1, instance, ticket_id, enrollment_challenge, candidate_spki_der, requested_scope_sha256, expires_utc_s]`
#derive(Eq, Debug)
pub(all) struct EnrollmentBody {
  instance_id : Bytes // 16 bytes
  ticket_id : Bytes // 32 bytes
  enrollment_challenge : Bytes // 32 bytes
  candidate_spki_der : Bytes // 44-byte strict RFC 8410 Ed25519 SPKI DER
  requested_scope_sha256 : Bytes // 32-byte SHA-256 of canonical CBOR requested CapPayload
  expires_utc_s : Int64
}

///|
pub fn encode_enrollment_body_cbor(
  e : EnrollmentBody,
) -> Result[Bytes, PkiError] {
  if e.instance_id.length() != 16 ||
    e.ticket_id.length() != 32 ||
    e.enrollment_challenge.length() != 32 ||
    e.requested_scope_sha256.length() != 32 ||
    e.expires_utc_s < 0L {
    return Err(PkiError::InvalidInput("invalid enrollment body field lengths"))
  }
  match parse_ed25519_spki_der(e.candidate_spki_der) {
    Err(err) => return Err(err)
    Ok(_) => ()
  }
  let v = CborVal::Arr([
    CborVal::Uint(1UL),
    CborVal::ByteStr(e.instance_id),
    CborVal::ByteStr(e.ticket_id),
    CborVal::ByteStr(e.enrollment_challenge),
    CborVal::ByteStr(e.candidate_spki_der),
    CborVal::ByteStr(e.requested_scope_sha256),
    CborVal::Uint(e.expires_utc_s.reinterpret_as_uint64()),
  ])
  Ok(cbor_encode(v))
}

///|
/// Sign an `EnrollmentBody` using the candidate session's ephemeral Ed25519 seed (`DMT-006`).
pub fn sign_enrollment_proof_with_seed(
  session_seed : Bytes,
  body : EnrollmentBody,
) -> Result[Bytes, PkiError] {
  let cbor = match encode_enrollment_body_cbor(body) {
    Ok(b) => b
    Err(e) => return Err(e)
  }
  let preimage = match build_domain_preimage(DOMAIN_ENROLL_V1, cbor) {
    Ok(p) => p
    Err(e) => return Err(e)
  }
  ed25519_sign(session_seed, preimage)
}

///|
/// Active committed issuance record binding a minted leaf to launch, peer, holder epoch,
/// serial, and the exact issued `CapPayload` (used to enforce renewal attenuation, `RB-08`).
#derive(Eq, Debug)
pub(all) struct IssuanceRecord {
  issuer_ski_hex : String
  serial_hex : String
  session_id_hex : String
  launch_id : String
  peer_principal : String
  public_key_hex : String
  cert_sha256_hex : String
  holder_epoch : Int64
  issued_utc_s : Int64
  not_after_s : Int64
  issued_scope : CapPayload
  mut active : Bool
}

///|
/// Canonical CBOR session renewal proof body (`RB-08`, `DMT-006`):
/// `renew = [1, instance_id, prev_cert_sha256, new_spki_der, requested_scope_sha256, expires_utc_s]`
#derive(Eq, Debug)
pub(all) struct RenewalBody {
  instance_id : Bytes // 16 bytes
  prev_cert_sha256 : Bytes // 32 bytes (SHA-256 of the prior leaf cert DER)
  new_spki_der : Bytes // 44-byte strict RFC 8410 Ed25519 SPKI DER for the fresh candidate key
  requested_scope_sha256 : Bytes // 32-byte SHA-256 of canonical CBOR renewed CapPayload
  expires_utc_s : Int64
}

///|
pub fn encode_renewal_body_cbor(r : RenewalBody) -> Result[Bytes, PkiError] {
  if r.instance_id.length() != 16 ||
    r.prev_cert_sha256.length() != 32 ||
    r.requested_scope_sha256.length() != 32 ||
    r.expires_utc_s < 0L {
    return Err(PkiError::InvalidInput("invalid renewal body field lengths"))
  }
  match parse_ed25519_spki_der(r.new_spki_der) {
    Err(err) => return Err(err)
    Ok(_) => ()
  }
  let v = CborVal::Arr([
    CborVal::Uint(1UL),
    CborVal::ByteStr(r.instance_id),
    CborVal::ByteStr(r.prev_cert_sha256),
    CborVal::ByteStr(r.new_spki_der),
    CborVal::ByteStr(r.requested_scope_sha256),
    CborVal::Uint(r.expires_utc_s.reinterpret_as_uint64()),
  ])
  Ok(cbor_encode(v))
}

///|
/// Sign a `RenewalBody` using the fresh candidate session key's Ed25519 seed over `DOMAIN_RENEW_V1`.
pub fn sign_renewal_proof_with_seed(
  fresh_session_seed : Bytes,
  body : RenewalBody,
) -> Result[Bytes, PkiError] {
  let cbor = match encode_renewal_body_cbor(body) {
    Ok(b) => b
    Err(e) => return Err(e)
  }
  let preimage = match build_domain_preimage(DOMAIN_RENEW_V1, cbor) {
    Ok(p) => p
    Err(e) => return Err(e)
  }
  ed25519_sign(fresh_session_seed, preimage)
}

///|
/// Issuer-side registry enforcing one-use tickets, revoked launches, closed/revoked sessions,
/// and per-issuer unique serial tracking (`DMT-006`, `DMT-023`).
pub struct EnrollmentRegistry {
  tickets : Array[LaunchTicket]
  revoked_launches : Array[String]
  closed_or_revoked_sessions : Array[String]
  issuance_records : Array[IssuanceRecord]
  used_issuer_serials : Array[String] // "<issuer_ski_hex>:<serial_hex>"
}

///|
pub fn EnrollmentRegistry::new() -> EnrollmentRegistry {
  {
    tickets: [],
    revoked_launches: [],
    closed_or_revoked_sessions: [],
    issuance_records: [],
    used_issuer_serials: [],
  }
}

///|
pub fn EnrollmentRegistry::register_ticket(
  self : EnrollmentRegistry,
  ticket : LaunchTicket,
) -> Result[Unit, PkiError] {
  if ticket.ticket_id.length() != 32 ||
    ticket.instance_id.length() != 16 ||
    ticket.enrollment_challenge.length() != 32 {
    return Err(PkiError::InvalidInput("invalid launch ticket dimensions"))
  }
  match validate_cap_payload(ticket.approved_template) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  for prev in self.tickets {
    if ct_bytes_eq(prev.ticket_id, ticket.ticket_id) {
      return Err(PkiError::TicketReplayed("duplicate launch ticket ID"))
    }
  }
  self.tickets.push(ticket)
  Ok(())
}

///|
pub fn EnrollmentRegistry::revoke_launch(
  self : EnrollmentRegistry,
  launch_id : String,
) -> Unit {
  for prev in self.revoked_launches {
    if prev == launch_id {
      return
    }
  }
  self.revoked_launches.push(launch_id)
  for rec in self.issuance_records {
    if rec.launch_id == launch_id {
      rec.active = false
    }
  }
}

///|
pub fn EnrollmentRegistry::close_or_revoke_session(
  self : EnrollmentRegistry,
  session_id_hex : String,
) -> Unit {
  for prev in self.closed_or_revoked_sessions {
    if prev == session_id_hex {
      return
    }
  }
  self.closed_or_revoked_sessions.push(session_id_hex)
  for rec in self.issuance_records {
    if rec.session_id_hex == session_id_hex {
      rec.active = false
    }
  }
}

///|
fn EnrollmentRegistry::is_launch_revoked(
  self : EnrollmentRegistry,
  launch_id : String,
) -> Bool {
  for r in self.revoked_launches {
    if r == launch_id {
      return true
    }
  }
  false
}

///|
fn EnrollmentRegistry::is_session_closed_or_revoked(
  self : EnrollmentRegistry,
  session_id_hex : String,
) -> Bool {
  for s in self.closed_or_revoked_sessions {
    if s == session_id_hex {
      return true
    }
  }
  false
}

///|
fn EnrollmentRegistry::reserve_unique_serial(
  self : EnrollmentRegistry,
  issuer_ski_hex : String,
  serial : Bytes,
) -> Result[String, PkiError] {
  if serial.length() != 16 {
    return Err(PkiError::InvalidInput("serial must be 16 bytes"))
  }
  let ser_hex = bytes_to_hex(serial)
  let key = issuer_ski_hex + ":" + ser_hex
  for prev in self.used_issuer_serials {
    if prev == key {
      return Err(
        PkiError::InvalidInput("duplicate serial number for issuer key"),
      )
    }
  }
  self.used_issuer_serials.push(key)
  Ok(ser_hex)
}

///|
/// Check whether an active, verified issuance record exists for `cert_sha256_hex` (`DMT-023`).
pub fn EnrollmentRegistry::has_active_issuance(
  self : EnrollmentRegistry,
  cert_sha256_hex : String,
) -> Bool {
  for rec in self.issuance_records {
    if rec.cert_sha256_hex == cert_sha256_hex && rec.active {
      return true
    }
  }
  false
}

///|
/// Enroll one new session leaf via a Tenant CA signer using a single-use launch ticket
/// and proven ephemeral session public key — ZERO owner tokens required (`DMT-006`).
pub fn[V : VaultSigner] EnrollmentRegistry::enroll_session(
  self : EnrollmentRegistry,
  issuer_caller : CallerIdentity,
  vault : V,
  issuer_handle : OpaqueKeyHandle,
  issuer_purpose : SignerPurpose,
  issuer_chain_ders : Array[Bytes], // [tenant_ca_der, ..., master_der]
  verifier_ctx : VerifierTrustContext,
  caller_peer : String,
  enroll_body : EnrollmentBody,
  enroll_signature : Bytes,
  requested_scope : CapPayload,
  serial : Bytes,
  trusted_utc_s : Int64,
  leaf_ttl_s : Int64,
  holder_epoch? : Int64 = 0L,
) -> Result[(Bytes, IssuanceRecord), PkiError] {
  if leaf_ttl_s <= 0L || leaf_ttl_s > MAX_LIFETIME_LEAF_S {
    return Err(
      PkiError::AttenuationViolation(
        "session leaf TTL must be within 1..900 seconds",
      ),
    )
  }
  // 1. Locate ticket & check one-use / revocation / peer / expiry / challenge.
  let mut ticket_idx = -1
  for i = 0; i < self.tickets.length(); i = i + 1 {
    if ct_bytes_eq(self.tickets[i].ticket_id, enroll_body.ticket_id) {
      ticket_idx = i
      break
    }
  }
  if ticket_idx < 0 {
    return Err(PkiError::TicketReplayed("unknown enrollment launch ticket"))
  }
  let ticket = self.tickets[ticket_idx]
  if ticket.consumed {
    return Err(
      PkiError::TicketReplayed("launch enrollment ticket already consumed"),
    )
  }
  if self.is_launch_revoked(ticket.launch_id) {
    return Err(PkiError::LaunchRevoked("parent launch has been revoked"))
  }
  if caller_peer != ticket.peer_principal {
    return Err(
      PkiError::PeerMismatch("caller peer does not match ticket peer binding"),
    )
  }
  if trusted_utc_s >= ticket.expires_utc_s ||
    trusted_utc_s >= enroll_body.expires_utc_s {
    return Err(PkiError::CertificateExpired("enrollment ticket or record expired"))
  }
  if !ct_bytes_eq(enroll_body.instance_id, ticket.instance_id) ||
    !ct_bytes_eq(enroll_body.enrollment_challenge, ticket.enrollment_challenge) {
    return Err(
      PkiError::InvalidInput("enrollment instance_id or challenge mismatch"),
    )
  }

  // 2. Verify candidate public key PoP over canonical enrollment record!
  let candidate_pk = match parse_ed25519_spki_der(enroll_body.candidate_spki_der) {
    Ok(pk) => pk
    Err(e) => return Err(e)
  }
  let enroll_cbor = match encode_enrollment_body_cbor(enroll_body) {
    Ok(b) => b
    Err(e) => return Err(e)
  }
  let enroll_preimage = match build_domain_preimage(DOMAIN_ENROLL_V1, enroll_cbor) {
    Ok(p) => p
    Err(e) => return Err(e)
  }
  match ed25519_verify_strict(candidate_pk, enroll_preimage, enroll_signature) {
    Err(_) =>
      return Err(
        PkiError::KeyMismatch(
          "enrollment proof signature failed for candidate public key",
        ),
      )
    Ok(_) => ()
  }

  // 3. Verify requested scope matches signed digest AND attenuates within template AND issuer CA!
  let req_scope_cbor = match encode_cap_payload_cbor(requested_scope) {
    Ok(b) => b
    Err(e) => return Err(e)
  }
  if !ct_bytes_eq(sha256(req_scope_cbor), enroll_body.requested_scope_sha256) {
    return Err(
      PkiError::KeyMismatch("requested scope digest mismatches signed enrollment"),
    )
  }
  if requested_scope.role != PkiRole::Session {
    return Err(
      PkiError::InvalidRoleOrder("session enrollment must request Session role"),
    )
  }
  let session_id = match requested_scope.session_id {
    Some(sid) => sid
    None => return Err(PkiError::InvalidInput("Session scope missing session_id"))
  }
  let session_id_hex = bytes_to_hex(session_id)
  if self.is_session_closed_or_revoked(session_id_hex) {
    return Err(
      PkiError::SessionRevokedOrClosed("session_id is already closed or revoked"),
    )
  }
  // Check requested scope attenuates within the owner-approved template ceiling!
  if !ct_bytes_eq(requested_scope.instance_id, ticket.approved_template.instance_id) ||
    requested_scope.tenant != ticket.approved_template.tenant {
    return Err(
      PkiError::AttenuationViolation("requested scope exceeds ticket tenant/instance"),
    )
  }
  let tpl_ns_ok = match
    namespace_attenuates(
      requested_scope.namespace_str,
      ticket.approved_template.namespace_str,
    ) {
    Ok(b) => b
    Err(e) => return Err(e)
  }
  if !tpl_ns_ok ||
    !CapQuotas::attenuates_within(
      requested_scope.quotas,
      ticket.approved_template.quotas,
    ) ||
    !rules_attenuate(requested_scope.rules, ticket.approved_template.rules) {
    return Err(
      PkiError::AttenuationViolation(
        "requested session scope exceeds approved launch template",
      ),
    )
  }

  // 4. Verify issuer CA chain (must be Tenant CA with pathLen=0) & attenuate against issuer CA!
  let verified_issuer = match
    verifier_ctx.verify_chain(
      issuer_chain_ders,
      trusted_utc_s,
      expected_target_role=Some(PkiRole::Tenant),
    ) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let issuer_cert = verified_issuer.leaf
  if !ct_bytes_eq(issuer_cert.public_key, issuer_handle.public_key) {
    return Err(
      PkiError::WrongIssuer(
        "issuer vault handle public key does not match issuer certificate",
      ),
    )
  }
  match check_cap_attenuation(requested_scope, issuer_cert.capabilities) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let leaf_not_after = trusted_utc_s + leaf_ttl_s
  if leaf_not_after > issuer_cert.not_after_s {
    return Err(
      PkiError::AttenuationViolation("session leaf validity exceeds issuer CA"),
    )
  }

  if vault.is_locked() {
    return Err(PkiError::VaultLocked("vault is locked; enrollment denied"))
  }
  // 5. Consume single-use ticket atomically BEFORE releasing certificate.
  ticket.consumed = true
  let issuer_ski_hex = bytes_to_hex(issuer_cert.ski)
  let ser_hex = match self.reserve_unique_serial(issuer_ski_hex, serial) {
    Ok(s) => s
    Err(e) => return Err(e)
  }

  // 6. Build TBS, sign through Tenant/Coordinator vault handle, verify resulting full chain!
  let tpl : CertTemplate = {
    serial,
    subject_id: session_id,
    issuer_cn: issuer_cert.subject_cn,
    issuer_ski: issuer_cert.ski,
    subject_public_key: candidate_pk,
    not_before_s: trusted_utc_s,
    not_after_s: leaf_not_after,
    capabilities: requested_scope,
    permitted_uri_hosts: [],
  }
  let tbs = match build_dreamscape_tbs(tpl) {
    Ok(b) => b
    Err(e) => return Err(e)
  }
  let sig = match vault.sign(issuer_caller, issuer_handle, issuer_purpose, tbs) {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  let leaf_der = match assemble_dreamscape_cert(tbs, sig) {
    Ok(d) => d
    Err(e) => return Err(e)
  }
  let full_chain : Array[Bytes] = [leaf_der]
  for c in issuer_chain_ders {
    full_chain.push(c)
  }
  let verified_leaf = match
    verifier_ctx.verify_chain(
      full_chain,
      trusted_utc_s,
      expected_target_role=Some(PkiRole::Session),
    ) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let rec : IssuanceRecord = {
    issuer_ski_hex,
    serial_hex: ser_hex,
    session_id_hex,
    launch_id: ticket.launch_id,
    peer_principal: caller_peer,
    public_key_hex: bytes_to_hex(candidate_pk),
    cert_sha256_hex: verified_leaf.leaf.der_sha256_hex,
    holder_epoch,
    issued_utc_s: trusted_utc_s,
    not_after_s: leaf_not_after,
    issued_scope: requested_scope,
    active: true,
  }
  self.issuance_records.push(rec)
  Ok((leaf_der, rec))
}

///|
/// Check that a renewed Session leaf `CapPayload` strictly attenuates within the prior leaf's
/// `issued_scope` (same instance/tenant/session, attenuated namespace, quotas, and rules, `RB-08`).
fn check_renewal_scope_attenuation(
  renewed : CapPayload,
  prior_scope : CapPayload,
) -> Result[Unit, PkiError] {
  match validate_cap_payload(renewed) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  if renewed.role != PkiRole::Session || prior_scope.role != PkiRole::Session {
    return Err(
      PkiError::InvalidRoleOrder("session renewal requires Session role"),
    )
  }
  if !ct_bytes_eq(renewed.instance_id, prior_scope.instance_id) {
    return Err(
      PkiError::AttenuationViolation("renewed instance_id differs from prior leaf"),
    )
  }
  if renewed.tenant != prior_scope.tenant {
    return Err(
      PkiError::AttenuationViolation("renewed tenant differs from prior leaf"),
    )
  }
  let ns_ok = match
    namespace_attenuates(renewed.namespace_str, prior_scope.namespace_str) {
    Ok(b) => b
    Err(e) => return Err(e)
  }
  if !ns_ok {
    return Err(
      PkiError::AttenuationViolation(
        "renewed namespace exceeds prior leaf namespace",
      ),
    )
  }
  if !CapQuotas::attenuates_within(renewed.quotas, prior_scope.quotas) {
    return Err(
      PkiError::AttenuationViolation("renewed quotas exceed prior leaf quotas"),
    )
  }
  if !rules_attenuate(renewed.rules, prior_scope.rules) {
    return Err(
      PkiError::AttenuationViolation(
        "renewed capability rules/masks exceed prior leaf scope",
      ),
    )
  }
  Ok(())
}

///|
/// Renew an existing active session using a fresh, proof-of-possession-verified ephemeral key (`DMT-006`, `RB-08`).
/// Enforces:
/// (a) renewed scope strictly attenuates within BOTH the prior leaf's `issued_scope` AND the issuer CA,
/// (b) valid PureEdDSA signature over `DOMAIN_RENEW_V1 || 0x00 || cbor(renewal_body)` by the fresh candidate key,
/// (c) prior `IssuanceRecord` is marked inactive/superseded upon renewal.
/// Rejects closed/revoked sessions, revoked launches, reused keys, unproven keys, and scope escalation.
pub fn[V : VaultSigner] EnrollmentRegistry::renew_session(
  self : EnrollmentRegistry,
  issuer_caller : CallerIdentity,
  vault : V,
  issuer_handle : OpaqueKeyHandle,
  issuer_purpose : SignerPurpose,
  issuer_chain_ders : Array[Bytes],
  verifier_ctx : VerifierTrustContext,
  prior_cert_sha256_hex : String,
  caller_peer : String,
  renewal_body : RenewalBody,
  renewal_signature : Bytes,
  new_serial : Bytes,
  renewed_scope : CapPayload,
  trusted_utc_s : Int64,
  leaf_ttl_s : Int64,
) -> Result[(Bytes, IssuanceRecord), PkiError] {
  if leaf_ttl_s <= 0L || leaf_ttl_s > MAX_LIFETIME_LEAF_S {
    return Err(PkiError::AttenuationViolation("renewal leaf TTL out of bounds"))
  }
  if trusted_utc_s >= renewal_body.expires_utc_s {
    return Err(PkiError::CertificateExpired("renewal proof expired"))
  }
  if bytes_to_hex(renewal_body.prev_cert_sha256) != prior_cert_sha256_hex {
    return Err(
      PkiError::KeyMismatch(
        "renewal prev_cert_sha256 does not match prior certificate",
      ),
    )
  }
  // 1. Parse fresh SPKI and verify PureEdDSA proof of possession over DOMAIN_RENEW_V1!
  let fresh_public_key = match parse_ed25519_spki_der(renewal_body.new_spki_der) {
    Ok(pk) => pk
    Err(e) => return Err(e)
  }
  let renewal_cbor = match encode_renewal_body_cbor(renewal_body) {
    Ok(b) => b
    Err(e) => return Err(e)
  }
  let renewal_preimage = match build_domain_preimage(DOMAIN_RENEW_V1, renewal_cbor) {
    Ok(p) => p
    Err(e) => return Err(e)
  }
  match
    ed25519_verify_strict(fresh_public_key, renewal_preimage, renewal_signature) {
    Err(_) =>
      return Err(
        PkiError::KeyMismatch(
          "renewal proof-of-possession signature failed for candidate fresh key",
        ),
      )
    Ok(_) => ()
  }
  // 2. Locate prior active issuance record and enforce session/launch/peer/key-freshness bindings.
  let mut prior_idx = -1
  for i = 0; i < self.issuance_records.length(); i = i + 1 {
    if self.issuance_records[i].cert_sha256_hex == prior_cert_sha256_hex {
      prior_idx = i
      break
    }
  }
  if prior_idx < 0 {
    return Err(PkiError::InvalidInput("prior session issuance record not found"))
  }
  let prior = self.issuance_records[prior_idx]
  if !prior.active || self.is_session_closed_or_revoked(prior.session_id_hex) {
    return Err(
      PkiError::SessionRevokedOrClosed(
        "cannot renew a closed, revoked, or already superseded session",
      ),
    )
  }
  if trusted_utc_s >= prior.not_after_s {
    return Err(
      PkiError::CertificateExpired(
        "cannot renew an already-expired prior session leaf",
      ),
    )
  }
  if self.is_launch_revoked(prior.launch_id) {
    return Err(PkiError::LaunchRevoked("cannot renew under a revoked launch"))
  }
  if prior.peer_principal != caller_peer {
    return Err(PkiError::PeerMismatch("renewal caller peer mismatch"))
  }
  let fresh_pk_hex = bytes_to_hex(fresh_public_key)
  if fresh_pk_hex == prior.public_key_hex {
    return Err(PkiError::KeyMismatch("session renewal requires a fresh ephemeral key"))
  }
  if !ct_bytes_eq(renewal_body.instance_id, prior.issued_scope.instance_id) {
    return Err(PkiError::InvalidInput("renewal instance_id mismatch"))
  }
  let sid = match renewed_scope.session_id {
    Some(b) => b
    None => return Err(PkiError::InvalidInput("missing session_id in renewed scope"))
  }
  if bytes_to_hex(sid) != prior.session_id_hex {
    return Err(PkiError::InvalidInput("renewal must preserve session_id"))
  }
  // 3. Verify renewed_scope digest matches signed renewal_body AND attenuates within PRIOR LEAF scope!
  let renewed_cbor = match encode_cap_payload_cbor(renewed_scope) {
    Ok(b) => b
    Err(e) => return Err(e)
  }
  if !ct_bytes_eq(sha256(renewed_cbor), renewal_body.requested_scope_sha256) {
    return Err(
      PkiError::KeyMismatch("renewed scope digest mismatches signed renewal body"),
    )
  }
  match check_renewal_scope_attenuation(renewed_scope, prior.issued_scope) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  // 4. Verify issuer CA chain & attenuate within issuer CA as well.
  let verified_issuer = match
    verifier_ctx.verify_chain(
      issuer_chain_ders,
      trusted_utc_s,
      expected_target_role=Some(PkiRole::Tenant),
    ) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let issuer_cert = verified_issuer.leaf
  if !ct_bytes_eq(issuer_cert.public_key, issuer_handle.public_key) {
    return Err(
      PkiError::WrongIssuer(
        "issuer vault handle public key does not match issuer certificate",
      ),
    )
  }
  match check_cap_attenuation(renewed_scope, issuer_cert.capabilities) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let leaf_not_after = trusted_utc_s + leaf_ttl_s
  if leaf_not_after > issuer_cert.not_after_s {
    return Err(
      PkiError::AttenuationViolation("renewed leaf validity exceeds issuer CA"),
    )
  }
  if vault.is_locked() {
    return Err(PkiError::VaultLocked("vault is locked; renewal denied"))
  }
  let issuer_ski_hex = bytes_to_hex(issuer_cert.ski)
  let ser_hex = match self.reserve_unique_serial(issuer_ski_hex, new_serial) {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  let tpl : CertTemplate = {
    serial: new_serial,
    subject_id: sid,
    issuer_cn: issuer_cert.subject_cn,
    issuer_ski: issuer_cert.ski,
    subject_public_key: fresh_public_key,
    not_before_s: trusted_utc_s,
    not_after_s: leaf_not_after,
    capabilities: renewed_scope,
    permitted_uri_hosts: [],
  }
  let tbs = match build_dreamscape_tbs(tpl) {
    Ok(b) => b
    Err(e) => return Err(e)
  }
  let sig = match vault.sign(issuer_caller, issuer_handle, issuer_purpose, tbs) {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  let leaf_der = match assemble_dreamscape_cert(tbs, sig) {
    Ok(d) => d
    Err(e) => return Err(e)
  }
  let full_chain : Array[Bytes] = [leaf_der]
  for c in issuer_chain_ders {
    full_chain.push(c)
  }
  let verified_leaf = match
    verifier_ctx.verify_chain(
      full_chain,
      trusted_utc_s,
      expected_target_role=Some(PkiRole::Session),
    ) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  // 5. Mark prior issuance record inactive/superseded and commit replacement record!
  prior.active = false
  let rec : IssuanceRecord = {
    issuer_ski_hex,
    serial_hex: ser_hex,
    session_id_hex: prior.session_id_hex,
    launch_id: prior.launch_id,
    peer_principal: caller_peer,
    public_key_hex: fresh_pk_hex,
    cert_sha256_hex: verified_leaf.leaf.der_sha256_hex,
    holder_epoch: prior.holder_epoch,
    issued_utc_s: trusted_utc_s,
    not_after_s: leaf_not_after,
    issued_scope: renewed_scope,
    active: true,
  }
  self.issuance_records.push(rec)
  Ok((leaf_der, rec))
}

///|
/// Tenant-tier Coordinator CA (`pathLen=0`) state for per-seat batch issuance (`DMT-023`).
pub(all) struct CoordinatorCaContext {
  tenant_id : String
  workspace_id : String?
  coordinator_chain_ders : Array[Bytes] // [coordinator_ca_der, ..., master_der]
  coordinator_handle : OpaqueKeyHandle // KeyRole::Coordinator ONLY (never Master!)
  mut live_holder_id : String
  mut live_holder_epoch : Int64
  launch_id : String
}

///|
/// Per-seat input for a Coordinator CA batch issuance (`M1`..`M6` for PFM-MUSE, `DMT-023`).
#derive(Eq, Debug)
pub(all) struct SeatLaunchInput {
  seat_id : String
  peer_principal : String
  session_id : Bytes // 16 bytes
  serial : Bytes // 16 bytes
  ticket_id : Bytes // 32 bytes
  enrollment_challenge : Bytes // 32 bytes
  candidate_public_key : Bytes // 32 bytes
  enrollment_signature : Bytes // 64 bytes
  initial_recall_payload : Bytes
}

///|
/// Delivered per-seat credential, lease, and seat+delivery-bound packet receipt (`DMT-023`).
#derive(Eq, Debug)
pub(all) struct SeatCredentialBundle {
  seat_id : String
  session_id_hex : String
  serial_hex : String
  public_key_hex : String
  cert_der : Bytes
  cert_sha256_hex : String
  lease_id_hex : String
  delivery_digest_hex : String
  recall_exit_code : Int
  issuance_record : IssuanceRecord
}

///|
/// Build the approved PFM reader seat `CapPayload` (`context:recall`, `context:hydrate`, `kg:query` ONLY).
/// Explicitly excludes `checkpoint:write`, `context:fence`, `kg:ingest`, `context:handoff`,
/// `holder:transfer`, and `cert:issue` (`DMT-023`).
pub fn build_pfm_reader_seat_cap(
  instance_id : Bytes,
  tenant_id : String,
  workspace_id : String?,
  session_id : Bytes,
  quotas : CapQuotas,
) -> Result[CapPayload, PkiError] {
  let ns = match workspace_id {
    Some(ws) => "tenant:" + tenant_id + "/" + ws
    None => "tenant:" + tenant_id + "/*"
  }
  let rules : Array[CapRule] = [
    {
      tenant: Some(tenant_id),
      workspace: workspace_id,
      kind: ResourceKind::Workspace,
      resource_id: None,
      mask: PFM_READER_PROFILE_MASK,
    },
  ]
  let cap : CapPayload = {
    role: PkiRole::Session,
    instance_id,
    tenant: Some(tenant_id),
    namespace_str: Some(ns),
    session_id: Some(session_id),
    quotas,
    rules,
  }
  match validate_cap_payload(cap) {
    Err(e) => Err(e)
    Ok(_) => Ok(cap)
  }
}

///|
/// Compute seat+delivery-bound packet digest (`DMT-023`):
/// Identical recall payload bytes across two seats still yield distinct delivery digests
/// because the digest binds `seat_id` and `delivery_id` (`lease_id`).
pub fn compute_seat_delivery_digest(
  seat_id : String,
  lease_id_hex : String,
  payload : Bytes,
) -> String {
  sha256_hex(
    concat_bytes([
      @utf8.encode("dreamscape.delivery.v1"),
      Bytes::from_array([b'\x00']),
      @utf8.encode(seat_id),
      Bytes::from_array([b'\x00']),
      @utf8.encode(lease_id_hex),
      Bytes::from_array([b'\x00']),
      payload,
    ]),
  )
}

///|
/// Verify a seat's initial recall delivery against its minted chain, active issuance record,
/// concrete `context:recall` authorization, non-empty payload, and delivery digest (`Note 10`).
/// Returns structured exit code: `0` on full verification, or the exact `DenialCode::exit_code()`.
pub fn verify_seat_initial_recall_delivery(
  verifier_ctx : VerifierTrustContext,
  seat_chain_ders : Array[Bytes],
  registry : EnrollmentRegistry,
  seat_id : String,
  tenant_id : String,
  workspace_id : String?,
  lease_id_hex : String,
  delivery_digest_hex : String,
  initial_recall_payload : Bytes,
  trusted_utc_s : Int64,
) -> Int {
  if seat_id.length() == 0 ||
    lease_id_hex.length() != 64 ||
    initial_recall_payload.length() == 0 {
    return @authority_contracts.DenialCode::InvalidInput.exit_code()
  }
  let verified = match
    verifier_ctx.verify_chain(
      seat_chain_ders,
      trusted_utc_s,
      expected_target_role=Some(PkiRole::Session),
    ) {
    Ok(v) => v
    Err(e) => return e.exit_code()
  }
  if !registry.has_active_issuance(verified.leaf.der_sha256_hex) {
    return @authority_contracts.DenialCode::AuthorizationDenied.exit_code()
  }
  let check_ws : String? = match workspace_id {
    Some(ws) => Some(ws)
    None => Some("__default__")
  }
  if !verified.authorizes_concrete(
      tenant_id,
      check_ws,
      ResourceKind::Workspace,
      None,
      PKI_CAP_CONTEXT_RECALL,
    ) {
    return @authority_contracts.DenialCode::AuthorizationDenied.exit_code()
  }
  let recomputed = compute_seat_delivery_digest(
    seat_id, lease_id_hex, initial_recall_payload,
  )
  if recomputed != delivery_digest_hex {
    return @authority_contracts.DenialCode::InvalidInput.exit_code()
  }
  0
}

///|
/// Issue a batch of short-lived reader seat credentials (e.g. PFM-MUSE `M1`..`M6`) under a
/// Tenant-tier Coordinator CA (`CA=TRUE, pathLen=0`, exact tenant Name Constraints) with
/// ZERO Master sign calls and live-holder epoch verification before every commit (`DMT-023`).
pub fn[V : VaultSigner] issue_coordinator_seat_batch(
  ctx : CoordinatorCaContext,
  registry : EnrollmentRegistry,
  vault : V,
  verifier_ctx : VerifierTrustContext,
  expected_holder_id : String,
  expected_holder_epoch : Int64,
  seat_quotas : CapQuotas,
  seats : Array[SeatLaunchInput],
  trusted_utc_s : Int64,
  leaf_ttl_s : Int64,
  check_live_holder? : () -> (String, Int64)? = fn() { None },
) -> Result[Array[SeatCredentialBundle], PkiError] {
  if ctx.coordinator_handle.key_role != KeyRole::Coordinator {
    return Err(
      PkiError::UnauthorizedCaller(
        "Coordinator seat batch requires KeyRole::Coordinator handle",
      ),
    )
  }
  // Verify Coordinator CA chain: MUST be Tenant tier, CA=TRUE, pathLen=0, matching tenant & Name Constraints!
  let verified_ca = match
    verifier_ctx.verify_chain(
      ctx.coordinator_chain_ders,
      trusted_utc_s,
      expected_target_role=Some(PkiRole::Tenant),
    ) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let ca_cert = verified_ca.leaf
  if ca_cert.path_len != Some(0) {
    return Err(
      PkiError::ExcessPathLen("Coordinator CA must enforce pathLen=0"),
    )
  }
  if ca_cert.capabilities.tenant != Some(ctx.tenant_id) {
    return Err(
      PkiError::NameConstraintViolation("Coordinator CA tenant mismatch"),
    )
  }
  let expected_host = format_uri_host(
    bytes_to_hex(ca_cert.capabilities.instance_id),
    Some(ctx.tenant_id),
  )
  if ca_cert.permitted_uri_hosts.length() != 1 ||
    ca_cert.permitted_uri_hosts[0] != expected_host {
    return Err(
      PkiError::NameConstraintViolation(
        "Coordinator CA missing exact tenant Name Constraints",
      ),
    )
  }
  if ctx.live_holder_id != expected_holder_id ||
    ctx.live_holder_epoch != expected_holder_epoch {
    return Err(
      PkiError::HolderChanged("coordinator holder changed before batch issuance"),
    )
  }

  let master_signs_before = vault.sign_count_for_role(KeyRole::Master)
  let bundles : Array[SeatCredentialBundle] = []
  let seen_pks : Array[String] = []
  let seen_sids : Array[String] = []
  let seen_serials : Array[String] = []
  let seen_leases : Array[String] = []
  let seen_digests : Array[String] = []

  for seat in seats {
    // Re-check live holder BEFORE signing each seat!
    match check_live_holder() {
      Some((h_id, h_ep)) => {
        ctx.live_holder_id = h_id
        ctx.live_holder_epoch = h_ep
      }
      None => ()
    }
    if ctx.live_holder_id != expected_holder_id ||
      ctx.live_holder_epoch != expected_holder_epoch {
      return Err(
        PkiError::HolderChanged(
          "coordinator holder changed during seat batch; rejecting certificate release",
        ),
      )
    }

    let seat_cap = match
      build_pfm_reader_seat_cap(
        ca_cert.capabilities.instance_id,
        ctx.tenant_id,
        ctx.workspace_id,
        seat.session_id,
        seat_quotas,
      ) {
      Ok(c) => c
      Err(e) => return Err(e)
    }
    let seat_cap_cbor = match encode_cap_payload_cbor(seat_cap) {
      Ok(b) => b
      Err(e) => return Err(e)
    }
    let spki = match build_ed25519_spki_der(seat.candidate_public_key) {
      Ok(s) => s
      Err(e) => return Err(e)
    }
    let ticket : LaunchTicket = {
      ticket_id: seat.ticket_id,
      instance_id: ca_cert.capabilities.instance_id,
      launch_id: ctx.launch_id,
      peer_principal: seat.peer_principal,
      tenant_id: ctx.tenant_id,
      enrollment_challenge: seat.enrollment_challenge,
      approved_template: seat_cap,
      expires_utc_s: trusted_utc_s + 60L,
      consumed: false,
    }
    match registry.register_ticket(ticket) {
      Err(e) => return Err(e)
      Ok(_) => ()
    }
    let enroll_body : EnrollmentBody = {
      instance_id: ca_cert.capabilities.instance_id,
      ticket_id: seat.ticket_id,
      enrollment_challenge: seat.enrollment_challenge,
      candidate_spki_der: spki,
      requested_scope_sha256: sha256(seat_cap_cbor),
      expires_utc_s: trusted_utc_s + 60L,
    }
    let (cert_der, rec) = match
      registry.enroll_session(
        CallerIdentity::CoordinatorHolder(expected_holder_id),
        vault,
        ctx.coordinator_handle,
        SignerPurpose::CoordinatorIssueSeat,
        ctx.coordinator_chain_ders,
        verifier_ctx,
        seat.peer_principal,
        enroll_body,
        seat.enrollment_signature,
        seat_cap,
        seat.serial,
        trusted_utc_s,
        leaf_ttl_s,
        holder_epoch=expected_holder_epoch,
      ) {
      Ok(pair) => pair
      Err(e) => return Err(e)
    }
    // Re-check live holder right before releasing the certificate!
    match check_live_holder() {
      Some((h_id, h_ep)) => {
        ctx.live_holder_id = h_id
        ctx.live_holder_epoch = h_ep
      }
      None => ()
    }
    if ctx.live_holder_id != expected_holder_id ||
      ctx.live_holder_epoch != expected_holder_epoch {
      rec.active = false
      return Err(
        PkiError::HolderChanged(
          "coordinator holder changed before commit; certificate withheld",
        ),
      )
    }
    let lease_id_hex = sha256_hex(
      concat_bytes([
        @utf8.encode("dreamscape.lease.v1"),
        Bytes::from_array([b'\x00']),
        @utf8.encode(seat.seat_id),
        Bytes::from_array([b'\x00']),
        @utf8.encode(rec.cert_sha256_hex),
        Bytes::from_array([b'\x00']),
        @utf8.encode(rec.session_id_hex),
      ]),
    )
    let delivery_digest_hex = compute_seat_delivery_digest(
      seat.seat_id,
      lease_id_hex,
      seat.initial_recall_payload,
    )
    // Enforce per-seat distinctness across keys, sessions, serials, leases, and delivery digests!
    for prev in seen_pks {
      if prev == rec.public_key_hex {
        return Err(
          PkiError::KeyMismatch("duplicate seat public key in coordinator batch"),
        )
      }
    }
    for prev in seen_sids {
      if prev == rec.session_id_hex {
        return Err(
          PkiError::InvalidInput("duplicate seat session_id in coordinator batch"),
        )
      }
    }
    for prev in seen_serials {
      if prev == rec.serial_hex {
        return Err(
          PkiError::InvalidInput("duplicate seat serial in coordinator batch"),
        )
      }
    }
    for prev in seen_leases {
      if prev == lease_id_hex {
        return Err(
          PkiError::InvalidInput("duplicate seat lease_id in coordinator batch"),
        )
      }
    }
    for prev in seen_digests {
      if prev == delivery_digest_hex {
        return Err(
          PkiError::InvalidInput("duplicate seat delivery digest in batch"),
        )
      }
    }
    seen_pks.push(rec.public_key_hex)
    seen_sids.push(rec.session_id_hex)
    seen_serials.push(rec.serial_hex)
    seen_leases.push(lease_id_hex)
    seen_digests.push(delivery_digest_hex)

    let seat_full_chain : Array[Bytes] = [cert_der]
    for c in ctx.coordinator_chain_ders {
      seat_full_chain.push(c)
    }
    let recall_exit_code = verify_seat_initial_recall_delivery(
      verifier_ctx,
      seat_full_chain,
      registry,
      seat.seat_id,
      ctx.tenant_id,
      ctx.workspace_id,
      lease_id_hex,
      delivery_digest_hex,
      seat.initial_recall_payload,
      trusted_utc_s,
    )
    bundles.push({
      seat_id: seat.seat_id,
      session_id_hex: rec.session_id_hex,
      serial_hex: rec.serial_hex,
      public_key_hex: rec.public_key_hex,
      cert_der,
      cert_sha256_hex: rec.cert_sha256_hex,
      lease_id_hex,
      delivery_digest_hex,
      recall_exit_code,
      issuance_record: rec,
    })
  }

  // Enforce zero Master sign calls during the entire batch!
  if vault.sign_count_for_role(KeyRole::Master) != master_signs_before {
    return Err(
      PkiError::UnauthorizedCaller(
        "Master signer was unexpectedly invoked during Coordinator seat batch",
      ),
    )
  }
  Ok(bundles)
}
