///|
/// Owner-authorized Master CA bootstrap (`DMT-001`), Team CA M-of-N approval quorum (`DMT-003`),
/// and Trust Anchor planned rotation, backup rollback protection, and disaster recovery (`DMT-019`).

///|
/// Ownership & quorum policy pinned at instance bootstrap.
#derive(Eq, Debug)
pub(all) struct OwnerPolicy {
  owner_principal : String
  deployment_mode : @authority_contracts.DeploymentMode
  team_admin_pks : Array[Bytes] // N distinct 32-byte Ed25519 admin public keys
  team_quorum_m : Int // 1 for single-owner mode, M (1..N) for fleet quorum
  recovery_authority_pk : Bytes? // optional independent pre-enrolled offline recovery key
}

///|
fn deployment_mode_code(m : @authority_contracts.DeploymentMode) -> UInt64 {
  match m {
    DirectCli => 0UL
    IsolatedDaemon => 1UL
    Fleet => 2UL
  }
}

///|
/// Validate `OwnerPolicy` invariants (distinct valid Ed25519 admin keys, `1 <= M <= N`).
pub fn validate_owner_policy(policy : OwnerPolicy) -> Result[Unit, PkiError] {
  if policy.owner_principal.length() == 0 {
    return Err(PkiError::InvalidInput("owner_principal cannot be empty"))
  }
  if policy.team_admin_pks.length() == 0 {
    return Err(PkiError::InvalidInput("policy must configure at least 1 admin key"))
  }
  if policy.team_quorum_m < 1 ||
    policy.team_quorum_m > policy.team_admin_pks.length() {
    return Err(PkiError::InvalidInput("team_quorum_m must satisfy 1 <= M <= N"))
  }
  for i = 0; i < policy.team_admin_pks.length(); i = i + 1 {
    match ed25519_validate_public_key(policy.team_admin_pks[i]) {
      Err(e) => return Err(e)
      Ok(_) => ()
    }
    for j = 0; j < i; j = j + 1 {
      if ct_bytes_eq(policy.team_admin_pks[i], policy.team_admin_pks[j]) {
        return Err(PkiError::InvalidInput("duplicate admin key in OwnerPolicy"))
      }
    }
  }
  match policy.recovery_authority_pk {
    Some(rpk) =>
      match ed25519_validate_public_key(rpk) {
        Err(e) => return Err(e)
        Ok(_) => ()
      }
    None => ()
  }
  Ok(())
}

///|
/// Deterministic SHA-256 hex digest of canonical CBOR-encoded `OwnerPolicy`.
pub fn OwnerPolicy::digest_hex(self : OwnerPolicy) -> String {
  let admins : Array[CborVal] = []
  for pk in self.team_admin_pks {
    admins.push(CborVal::ByteStr(pk))
  }
  let rec = match self.recovery_authority_pk {
    Some(pk) => CborVal::ByteStr(pk)
    None => CborVal::Null
  }
  let body = CborVal::Arr([
    CborVal::Uint(1UL),
    CborVal::Text(self.owner_principal),
    CborVal::Uint(deployment_mode_code(self.deployment_mode)),
    CborVal::Uint(self.team_quorum_m.to_uint64()),
    CborVal::Arr(admins),
    rec,
  ])
  sha256_hex(cbor_encode(body))
}

///|
/// Durable pending bootstrap intent written BEFORE anchor publication so crash recovery
/// resumes the exact same idempotent vault key label (`DMT-001`).
#derive(Eq, Debug)
pub(all) struct PendingBootstrapIntent {
  instance_id : Bytes // 16 bytes
  vault_key_label : String
  master_subject_id : Bytes // 16 bytes
  master_serial : Bytes // 16 bytes
  policy_digest_hex : String
  not_before_s : Int64
  not_after_s : Int64
  master_quotas : CapQuotas
  master_rules : Array[CapRule]
  key_handle : OpaqueKeyHandle?
}

///|
/// Owner-protected trust registry tracking pinned Master anchor(s), ownership policy,
/// exclusive bootstrap guard, monotonic trust epoch, protected high-water record,
/// clock high-water mark, and live session epoch (`DMT-001`, `DMT-019`).
pub struct TrustStore {
  mut instance_id : Bytes?
  mut owner_policy : OwnerPolicy?
  mut policy_digest_hex : String?
  mut pending_intent : PendingBootstrapIntent?
  mut bootstrap_lock_holder : String?
  mut trust_epoch : Int64
  mut high_water_trust_epoch : Int64
  mut clock_high_water_s : Int64
  mut active_anchors : Array[PinnedAnchor]
  retired_anchor_digests : Array[String]
  mut live_sessions_epoch : Int64
  mut established : Bool
}

///|
pub fn TrustStore::new() -> TrustStore {
  {
    instance_id: None,
    owner_policy: None,
    policy_digest_hex: None,
    pending_intent: None,
    bootstrap_lock_holder: None,
    trust_epoch: 0L,
    high_water_trust_epoch: 0L,
    clock_high_water_s: 0L,
    active_anchors: [],
    retired_anchor_digests: [],
    live_sessions_epoch: 0L,
    established: false,
  }
}

///|
pub fn TrustStore::current_trust_epoch(self : TrustStore) -> Int64 {
  self.trust_epoch
}

///|
pub fn TrustStore::high_water_epoch(self : TrustStore) -> Int64 {
  self.high_water_trust_epoch
}

///|
pub fn TrustStore::live_sessions_epoch(self : TrustStore) -> Int64 {
  self.live_sessions_epoch
}

///|
pub fn TrustStore::active_anchor_fingerprints(
  self : TrustStore,
) -> Array[String] {
  let out : Array[String] = []
  for a in self.active_anchors {
    out.push(a.der_sha256_hex)
  }
  out
}

///|
/// Advance persistent monotonic UTC clock high-water mark; fail closed on rollback.
pub fn TrustStore::advance_clock(
  self : TrustStore,
  trusted_utc_s : Int64,
) -> Result[Unit, PkiError] {
  if trusted_utc_s < self.clock_high_water_s {
    return Err(
      PkiError::ClockRollback("trusted UTC regressed below high-water mark"),
    )
  }
  self.clock_high_water_s = trusted_utc_s
  Ok(())
}

///|
fn check_owner_caller(
  caller : CallerIdentity,
  expected_owner : String,
) -> Result[String, PkiError] {
  match caller {
    Owner(principal) =>
      if principal == expected_owner {
        Ok(principal)
      } else {
        Err(
          PkiError::UnauthorizedCaller(
            "caller principal does not match configured owner policy",
          ),
        )
      }
    _ =>
      Err(
        PkiError::UnauthorizedCaller(
          "unregistered or non-owner principal denied authority",
        ),
      )
  }
}

///|
/// Phase 1 of owner-authorized Master CA bootstrap (`DMT-001`):
/// Acquires exclusive bootstrap guard, records durable pending intent with idempotent
/// vault key label, and creates/resumes the Master signing key in the vault BEFORE anchor publication.
pub fn[V : VaultSigner] TrustStore::begin_master_bootstrap(
  self : TrustStore,
  caller : CallerIdentity,
  policy : OwnerPolicy,
  vault : V,
  instance_id : Bytes,
  master_subject_id : Bytes,
  master_serial : Bytes,
  not_before_s : Int64,
  not_after_s : Int64,
  master_quotas : CapQuotas,
  master_rules : Array[CapRule],
) -> Result[OpaqueKeyHandle, PkiError] {
  match validate_owner_policy(policy) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let owner_id = match check_owner_caller(caller, policy.owner_principal) {
    Ok(p) => p
    Err(e) => return Err(e)
  }
  // If already established, enforce fail-closed integrity check and refuse duplicate pending init.
  if self.established {
    if self.active_anchors.length() == 0 {
      return Err(
        PkiError::RuntimeUnavailable(
          "established trust registry missing pinned anchor (fail-closed)",
        ),
      )
    }
    return Err(
      PkiError::BootstrapConflict("Master CA already initialized; use resume/read"),
    )
  }
  // Exclusive bootstrap guard prevents two competing initializations from racing!
  match self.bootstrap_lock_holder {
    Some(_) =>
      return Err(
        PkiError::BootstrapConflict(
          "exclusive bootstrap guard already held by competing initialization",
        ),
      )
    None => self.bootstrap_lock_holder = Some(owner_id)
  }

  // If a pending intent already exists from a prior crash, resume THAT exact intent!
  match self.pending_intent {
    Some(existing) => {
      if existing.policy_digest_hex != policy.digest_hex() {
        self.bootstrap_lock_holder = None
        return Err(
          PkiError::BootstrapConflict(
            "pending bootstrap intent policy digest mismatch",
          ),
        )
      }
      let handle = match
        vault.create_or_resume(caller, existing.vault_key_label, KeyRole::Master) {
        Ok(h) => h
        Err(e) => {
          self.bootstrap_lock_holder = None
          return Err(e)
        }
      }
      self.pending_intent = Some({ ..existing, key_handle: Some(handle) })
      return Ok(handle)
    }
    None => ()
  }

  if instance_id.length() != 16 ||
    master_subject_id.length() != 16 ||
    master_serial.length() != 16 {
    self.bootstrap_lock_holder = None
    return Err(
      PkiError::InvalidInput("instance_id, subject_id, and serial must be 16 bytes"),
    )
  }
  let sorted_rules = match sort_cap_rules_canonical(master_rules) {
    Ok(r) => r
    Err(e) => {
      self.bootstrap_lock_holder = None
      return Err(e)
    }
  }
  let label = "dreamscape-master-" + bytes_to_hex(instance_id)
  let pol_digest = policy.digest_hex()
  // Persist pending intent BEFORE requesting key creation.
  let intent : PendingBootstrapIntent = {
    instance_id,
    vault_key_label: label,
    master_subject_id,
    master_serial,
    policy_digest_hex: pol_digest,
    not_before_s,
    not_after_s,
    master_quotas,
    master_rules: sorted_rules,
    key_handle: None,
  }
  self.pending_intent = Some(intent)
  self.owner_policy = Some(policy)
  self.policy_digest_hex = Some(pol_digest)

  let handle = match vault.create_or_resume(caller, label, KeyRole::Master) {
    Ok(h) => h
    Err(e) => {
      self.bootstrap_lock_holder = None
      return Err(e)
    }
  }
  self.pending_intent = Some({ ..intent, key_handle: Some(handle) })
  Ok(handle)
}

///|
/// Simulate a crash after vault key creation & pending intent write, BEFORE anchor publication.
/// Releases the in-memory exclusive lock while keeping the durable `pending_intent` intact.
pub fn TrustStore::simulate_crash_before_anchor_publish(
  self : TrustStore,
) -> Unit {
  self.bootstrap_lock_holder = None
}

///|
/// Phase 2 of Master CA bootstrap (`DMT-001`):
/// Resumes the pending intent, mints and locally verifies the self-signed Master X.509 v3 cert,
/// pins exact DER SHA-256 and policy digest, clears pending intent, and releases exclusive guard.
pub fn[V : VaultSigner] TrustStore::complete_master_bootstrap(
  self : TrustStore,
  caller : CallerIdentity,
  vault : V,
  trusted_utc_s : Int64,
) -> Result[PinnedAnchor, PkiError] {
  let policy = match self.owner_policy {
    Some(p) => p
    None => return Err(PkiError::RuntimeUnavailable("no pending owner policy"))
  }
  match check_owner_caller(caller, policy.owner_principal) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let intent = match self.pending_intent {
    Some(i) => i
    None =>
      return Err(
        PkiError::RuntimeUnavailable("no pending bootstrap intent to complete"),
      )
  }
  let handle = match
    vault.create_or_resume(caller, intent.vault_key_label, KeyRole::Master) {
    Ok(h) => h
    Err(e) => {
      self.bootstrap_lock_holder = None
      return Err(e)
    }
  }
  let pk = match vault.public_key(handle) {
    Ok(p) => p
    Err(e) => {
      self.bootstrap_lock_holder = None
      return Err(e)
    }
  }
  let spki = match build_ed25519_spki_der(pk) {
    Ok(s) => s
    Err(e) => {
      self.bootstrap_lock_holder = None
      return Err(e)
    }
  }
  let ski = sha256(spki)
  let subject_cn = format_subject_cn(
    PkiRole::Master,
    bytes_to_hex(intent.master_subject_id),
  )
  let cap : CapPayload = {
    role: PkiRole::Master,
    instance_id: intent.instance_id,
    tenant: None,
    namespace_str: None,
    session_id: None,
    quotas: intent.master_quotas,
    rules: intent.master_rules,
  }
  let tpl : CertTemplate = {
    serial: intent.master_serial,
    subject_id: intent.master_subject_id,
    issuer_cn: subject_cn,
    issuer_ski: ski,
    subject_public_key: pk,
    not_before_s: intent.not_before_s,
    not_after_s: intent.not_after_s,
    capabilities: cap,
    permitted_uri_hosts: [],
  }
  let tbs = match build_dreamscape_tbs(tpl) {
    Ok(b) => b
    Err(e) => {
      self.bootstrap_lock_holder = None
      return Err(e)
    }
  }
  let sig = match
    vault.sign(caller, handle, SignerPurpose::MasterSelfSign, tbs) {
    Ok(s) => s
    Err(e) => {
      self.bootstrap_lock_holder = None
      return Err(e)
    }
  }
  let cert_der = match assemble_dreamscape_cert(tbs, sig) {
    Ok(d) => d
    Err(e) => {
      self.bootstrap_lock_holder = None
      return Err(e)
    }
  }
  // Strictly parse and self-verify before pinning!
  let parsed = match parse_dreamscape_cert(cert_der) {
    Ok(c) => c
    Err(e) => {
      self.bootstrap_lock_holder = None
      return Err(e)
    }
  }
  match ed25519_verify_strict(parsed.public_key, parsed.tbs_der, parsed.signature) {
    Err(e) => {
      self.bootstrap_lock_holder = None
      return Err(e)
    }
    Ok(_) => ()
  }
  match self.advance_clock(trusted_utc_s) {
    Err(e) => {
      self.bootstrap_lock_holder = None
      return Err(e)
    }
    Ok(_) => ()
  }
  let next_epoch = if self.high_water_trust_epoch >= 1L {
    self.high_water_trust_epoch + 1L
  } else {
    1L
  }
  let anchor : PinnedAnchor = {
    anchor_der: cert_der,
    der_sha256_hex: parsed.der_sha256_hex,
    instance_id: intent.instance_id,
    trust_epoch: next_epoch,
    activate_utc_s: intent.not_before_s,
    retire_utc_s: None,
  }
  // Verify self-chain against candidate anchor before committing!
  match
    verify_certificate_chain(
      [cert_der],
      [anchor],
      trusted_utc_s,
      self.clock_high_water_s,
      expected_target_role=Some(PkiRole::Master),
    ) {
    Err(e) => {
      self.bootstrap_lock_holder = None
      return Err(e)
    }
    Ok(_) => ()
  }
  self.instance_id = Some(intent.instance_id)
  self.trust_epoch = next_epoch
  self.high_water_trust_epoch = next_epoch
  self.live_sessions_epoch = 1L
  self.active_anchors = [anchor]
  self.pending_intent = None
  self.bootstrap_lock_holder = None
  self.established = true
  Ok(anchor)
}

///|
/// Idempotent owner-authorized Master CA init or crash-recovery resume (`DMT-001`).
/// On repeat call after commit, returns the existing pinned anchor fingerprint.
/// On interrupted init, resumes the pending intent with the same idempotent vault key.
/// Rejects unregistered/non-owner peers and fails closed if established state is corrupted.
pub fn[V : VaultSigner] TrustStore::bootstrap_or_resume_master(
  self : TrustStore,
  caller : CallerIdentity,
  policy : OwnerPolicy,
  vault : V,
  instance_id : Bytes,
  master_subject_id : Bytes,
  master_serial : Bytes,
  not_before_s : Int64,
  not_after_s : Int64,
  trusted_utc_s : Int64,
  master_quotas : CapQuotas,
  master_rules : Array[CapRule],
) -> Result[PinnedAnchor, PkiError] {
  match validate_owner_policy(policy) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match check_owner_caller(caller, policy.owner_principal) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  if self.established {
    if self.active_anchors.length() == 0 {
      return Err(
        PkiError::RuntimeUnavailable(
          "established trust registry missing anchor (fail-closed)",
        ),
      )
    }
    match self.policy_digest_hex {
      Some(d) =>
        if d != policy.digest_hex() {
          return Err(
            PkiError::UnauthorizedCaller(
              "established ownership policy digest mismatch",
            ),
          )
        }
      None =>
        return Err(
          PkiError::RuntimeUnavailable(
            "established trust registry missing policy digest",
          ),
        )
    }
    return Ok(self.active_anchors[0])
  }
  match
    self.begin_master_bootstrap(
      caller, policy, vault, instance_id, master_subject_id, master_serial,
      not_before_s, not_after_s, master_quotas, master_rules,
    ) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  self.complete_master_bootstrap(caller, vault, trusted_utc_s)
}

///|
/// Export a public-only `VerifierTrustContext` for the isolated runtime (`DMT-002`).
/// Contains ZERO vault handles and ZERO private signing material.
pub fn TrustStore::to_verifier_context(
  self : TrustStore,
) -> Result[VerifierTrustContext, PkiError] {
  if !self.established || self.active_anchors.length() == 0 {
    return Err(
      PkiError::RuntimeUnavailable("trust store not established or missing anchor"),
    )
  }
  let inst = match self.instance_id {
    Some(b) => b
    None => return Err(PkiError::RuntimeUnavailable("missing instance_id"))
  }
  let pol = match self.policy_digest_hex {
    Some(d) => d
    None => return Err(PkiError::RuntimeUnavailable("missing policy digest"))
  }
  let anchors : Array[PinnedAnchor] = []
  for a in self.active_anchors {
    anchors.push(a)
  }
  Ok({
    instance_id: inst,
    policy_digest_hex: pol,
    trust_epoch: self.trust_epoch,
    pinned_anchors: anchors,
    clock_high_water_s: self.clock_high_water_s,
  })
}

///|
/// Protected Team CA action kinds requiring M-of-N approval quorum (`DMT-003`).
#derive(Eq, Debug)
pub(all) enum TeamApprovalAction {
  IssueTenantCa
  RevokeTenantCa
  UpdateTeamPolicy
}

///|
fn team_action_code(a : TeamApprovalAction) -> UInt64 {
  match a {
    IssueTenantCa => 1UL
    RevokeTenantCa => 2UL
    UpdateTeamPolicy => 3UL
  }
}

///|
/// Exact intent bound to each Team CA administrator approval (`DMT-003`).
#derive(Eq, Debug)
pub(all) struct TeamApprovalIntent {
  instance_id : Bytes // 16 bytes
  action : TeamApprovalAction
  deployment_id : String
  target_digest : Bytes // 32 bytes
  expires_utc_s : Int64
}

///|
pub fn encode_team_approval_intent_cbor(
  intent : TeamApprovalIntent,
) -> Result[Bytes, PkiError] {
  if intent.instance_id.length() != 16 || intent.target_digest.length() != 32 {
    return Err(
      PkiError::InvalidInput("approval intent requires 16B instance and 32B digest"),
    )
  }
  if intent.deployment_id.length() == 0 || intent.expires_utc_s < 0L {
    return Err(PkiError::InvalidInput("invalid deployment_id or expires_utc_s"))
  }
  let v = CborVal::Arr([
    CborVal::Uint(1UL),
    CborVal::ByteStr(intent.instance_id),
    CborVal::Uint(team_action_code(intent.action)),
    CborVal::Text(intent.deployment_id),
    CborVal::ByteStr(intent.target_digest),
    CborVal::Uint(intent.expires_utc_s.reinterpret_as_uint64()),
  ])
  Ok(cbor_encode(v))
}

///|
#derive(Eq, Debug)
pub(all) struct SignedTeamApproval {
  approver_pk : Bytes // 32-byte Ed25519 public key
  intent : TeamApprovalIntent
  signature : Bytes // 64-byte PureEdDSA signature over DOMAIN_TEAM_APPROVAL_V1 || 0x00 || cbor(intent)
}

///|
/// Create a signed Team CA approval using an administrator Ed25519 seed.
pub fn sign_team_approval_with_seed(
  admin_seed : Bytes,
  intent : TeamApprovalIntent,
) -> Result[SignedTeamApproval, PkiError] {
  let pk = match ed25519_public_key_from_seed(admin_seed) {
    Ok(p) => p
    Err(e) => return Err(e)
  }
  let body = match encode_team_approval_intent_cbor(intent) {
    Ok(b) => b
    Err(e) => return Err(e)
  }
  let preimage = match build_domain_preimage(DOMAIN_TEAM_APPROVAL_V1, body) {
    Ok(p) => p
    Err(e) => return Err(e)
  }
  let sig = match ed25519_sign(admin_seed, preimage) {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  Ok({ approver_pk: pk, intent, signature: sig })
}

///|
/// Verify a Team CA approval set against `policy.team_quorum_m` (`DMT-003`).
/// Rejects duplicate approvers, expired approvals, wrong-intent / wrong-deployment approvals,
/// unconfigured approvers, and invalid signatures. Returns exact distinct valid approval count.
pub fn verify_team_approval_quorum(
  policy : OwnerPolicy,
  expected_intent : TeamApprovalIntent,
  approvals : Array[SignedTeamApproval],
  trusted_utc_s : Int64,
) -> Result[Int, PkiError] {
  match validate_owner_policy(policy) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  if trusted_utc_s >= expected_intent.expires_utc_s {
    return Err(PkiError::CertificateExpired("expected Team CA intent is expired"))
  }
  let expected_body = match encode_team_approval_intent_cbor(expected_intent) {
    Ok(b) => b
    Err(e) => return Err(e)
  }
  let expected_preimage = match
    build_domain_preimage(DOMAIN_TEAM_APPROVAL_V1, expected_body) {
    Ok(p) => p
    Err(e) => return Err(e)
  }

  let accepted_pks : Array[Bytes] = []
  for ap in approvals {
    // Reject expired approval explicitly.
    if trusted_utc_s >= ap.intent.expires_utc_s {
      return Err(PkiError::CertificateExpired("Team CA approval is expired"))
    }
    // Reject wrong-intent / wrong-deployment / wrong-target approval.
    if ap.intent != expected_intent {
      return Err(
        PkiError::QuorumInsufficient(
          "Team CA approval intent does not match protected action",
        ),
      )
    }
    // Approver MUST be in configured admin key set.
    let mut configured = false
    for admin_pk in policy.team_admin_pks {
      if ct_bytes_eq(admin_pk, ap.approver_pk) {
        configured = true
        break
      }
    }
    if !configured {
      return Err(
        PkiError::UnauthorizedCaller(
          "Team CA approver key is not in configured admin set",
        ),
      )
    }
    // Reject duplicate approvers so one admin cannot count twice!
    for prev in accepted_pks {
      if ct_bytes_eq(prev, ap.approver_pk) {
        return Err(
          PkiError::QuorumInsufficient("duplicate Team CA approver rejected"),
        )
      }
    }
    // Verify PureEdDSA signature strictly.
    match ed25519_verify_strict(ap.approver_pk, expected_preimage, ap.signature) {
      Err(e) => return Err(e)
      Ok(_) => ()
    }
    accepted_pks.push(ap.approver_pk)
  }
  if accepted_pks.length() < policy.team_quorum_m {
    return Err(
      PkiError::QuorumInsufficient(
        "distinct valid Team CA approvals below configured threshold M",
      ),
    )
  }
  Ok(accepted_pks.length())
}

///|
/// Canonical Trust Transition body (`SOL-MULTITENANT-CA-DESIGN.md` Section 2 & 4, `DMT-019`):
/// `rotate = [1, instance, old_anchor_sha256, new_anchor_sha256, next_trust_epoch, activate_utc_s, retire_utc_s, policy_sha256]`
#derive(Eq, Debug)
pub(all) struct TrustTransitionBody {
  instance_id : Bytes // 16 bytes
  old_anchor_sha256 : Bytes // 32 bytes
  new_anchor_sha256 : Bytes // 32 bytes
  next_trust_epoch : Int64
  activate_utc_s : Int64
  retire_utc_s : Int64
  policy_sha256 : Bytes // 32 bytes
}

///|
pub fn encode_trust_transition_cbor(
  t : TrustTransitionBody,
) -> Result[Bytes, PkiError] {
  if t.instance_id.length() != 16 ||
    t.old_anchor_sha256.length() != 32 ||
    t.new_anchor_sha256.length() != 32 ||
    t.policy_sha256.length() != 32 {
    return Err(
      PkiError::InvalidInput("trust transition requires 16B instance and 32B hashes"),
    )
  }
  if t.next_trust_epoch <= 0L ||
    t.activate_utc_s < 0L ||
    t.retire_utc_s <= t.activate_utc_s {
    return Err(
      PkiError::InvalidInput("invalid trust epoch or activation/retirement window"),
    )
  }
  let v = CborVal::Arr([
    CborVal::Uint(1UL),
    CborVal::ByteStr(t.instance_id),
    CborVal::ByteStr(t.old_anchor_sha256),
    CborVal::ByteStr(t.new_anchor_sha256),
    CborVal::Uint(t.next_trust_epoch.reinterpret_as_uint64()),
    CborVal::Uint(t.activate_utc_s.reinterpret_as_uint64()),
    CborVal::Uint(t.retire_utc_s.reinterpret_as_uint64()),
    CborVal::ByteStr(t.policy_sha256),
  ])
  Ok(cbor_encode(v))
}

///|
/// Apply a planned dual-signed Master trust anchor rotation (`DMT-019`).
/// Requires valid PureEdDSA signatures from BOTH old Master and new Master over
/// `dreamscape.trust-transition.v1 || 0x00 || canonical_cbor(transition)`, owner authorization,
/// and strictly increasing `next_trust_epoch`. Enables explicit overlap window `[activate, retire)`.
pub fn TrustStore::apply_planned_rotation(
  self : TrustStore,
  caller : CallerIdentity,
  transition : TrustTransitionBody,
  new_anchor_der : Bytes,
  old_master_sig : Bytes,
  new_master_sig : Bytes,
  trusted_utc_s : Int64,
) -> Result[PinnedAnchor, PkiError] {
  if !self.established || self.active_anchors.length() == 0 {
    return Err(PkiError::RuntimeUnavailable("trust store not established"))
  }
  let policy = match self.owner_policy {
    Some(p) => p
    None => return Err(PkiError::RuntimeUnavailable("missing owner policy"))
  }
  match check_owner_caller(caller, policy.owner_principal) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match self.advance_clock(trusted_utc_s) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  if transition.next_trust_epoch <= self.trust_epoch ||
    transition.next_trust_epoch <= self.high_water_trust_epoch {
    return Err(
      PkiError::TrustEpochRollback(
        "trust transition epoch must strictly exceed current and high-water epoch",
      ),
    )
  }
  let inst = match self.instance_id {
    Some(b) => b
    None => return Err(PkiError::RuntimeUnavailable("missing instance_id"))
  }
  if !ct_bytes_eq(transition.instance_id, inst) {
    return Err(PkiError::InvalidInput("transition instance_id mismatch"))
  }
  let pol_hex = match self.policy_digest_hex {
    Some(d) => d
    None => return Err(PkiError::RuntimeUnavailable("missing policy digest"))
  }
  if bytes_to_hex(transition.policy_sha256) != pol_hex {
    return Err(PkiError::UnauthorizedCaller("transition policy digest mismatch"))
  }
  // Find current active anchor matching old_anchor_sha256.
  let old_hex = bytes_to_hex(transition.old_anchor_sha256)
  let mut old_anchor_opt : PinnedAnchor? = None
  for a in self.active_anchors {
    if a.der_sha256_hex == old_hex {
      old_anchor_opt = Some(a)
      break
    }
  }
  let old_anchor = match old_anchor_opt {
    Some(a) => a
    None =>
      return Err(
        PkiError::UnpinnedAnchor(
          "transition old_anchor_sha256 is not an active pinned anchor",
        ),
      )
  }
  let old_parsed = match parse_dreamscape_cert(old_anchor.anchor_der) {
    Ok(c) => c
    Err(e) => return Err(e)
  }
  let new_parsed = match parse_dreamscape_cert(new_anchor_der) {
    Ok(c) => c
    Err(e) => return Err(e)
  }
  if new_parsed.capabilities.role != PkiRole::Master ||
    !ct_bytes_eq(new_parsed.capabilities.instance_id, inst) {
    return Err(
      PkiError::InvalidRoleOrder(
        "replacement anchor must be Master cert for same instance",
      ),
    )
  }
  if new_parsed.der_sha256_hex != bytes_to_hex(transition.new_anchor_sha256) {
    return Err(
      PkiError::InvalidInput("new_anchor_der digest mismatches transition record"),
    )
  }
  if new_parsed.der_sha256_hex == old_hex {
    return Err(PkiError::InvalidInput("rotation requires a distinct new anchor"))
  }
  // Verify self-signature of new Master cert!
  match
    ed25519_verify_strict(
      new_parsed.public_key,
      new_parsed.tbs_der,
      new_parsed.signature,
    ) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  // Verify BOTH old and new Master signatures over canonical domain-separated transition!
  let body = match encode_trust_transition_cbor(transition) {
    Ok(b) => b
    Err(e) => return Err(e)
  }
  let preimage = match build_domain_preimage(DOMAIN_TRUST_TRANSITION_V1, body) {
    Ok(p) => p
    Err(e) => return Err(e)
  }
  match ed25519_verify_strict(old_parsed.public_key, preimage, old_master_sig) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match ed25519_verify_strict(new_parsed.public_key, preimage, new_master_sig) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }

  let updated_old : PinnedAnchor = {
    ..old_anchor,
    retire_utc_s: Some(transition.retire_utc_s),
  }
  let new_anchor : PinnedAnchor = {
    anchor_der: new_anchor_der,
    der_sha256_hex: new_parsed.der_sha256_hex,
    instance_id: inst,
    trust_epoch: transition.next_trust_epoch,
    activate_utc_s: transition.activate_utc_s,
    retire_utc_s: None,
  }
  self.active_anchors = [updated_old, new_anchor]
  self.trust_epoch = transition.next_trust_epoch
  self.high_water_trust_epoch = transition.next_trust_epoch
  Ok(new_anchor)
}

///|
/// Durably retire anchors whose `retire_utc_s <= trusted_utc_s` (`DMT-019`).
pub fn TrustStore::retire_expired_anchors(
  self : TrustStore,
  trusted_utc_s : Int64,
) -> Result[Int, PkiError] {
  match self.advance_clock(trusted_utc_s) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let kept : Array[PinnedAnchor] = []
  let mut retired_count = 0
  for a in self.active_anchors {
    match a.retire_utc_s {
      Some(ret) =>
        if trusted_utc_s >= ret {
          self.retired_anchor_digests.push(a.der_sha256_hex)
          retired_count = retired_count + 1
        } else {
          kept.push(a)
        }
      None => kept.push(a)
    }
  }
  if kept.length() == 0 {
    return Err(
      PkiError::RuntimeUnavailable("cannot retire final remaining trust anchor"),
    )
  }
  self.active_anchors = kept
  Ok(retired_count)
}

///|
/// Verify restored SSD backup trust epoch against independent protected high-water record (`DMT-019`).
/// Fails closed if backup attempts to roll back to an older trust epoch!
pub fn TrustStore::verify_backup_restore(
  self : TrustStore,
  restored_trust_epoch : Int64,
  high_water_available : Bool,
) -> Result[Unit, PkiError] {
  if !high_water_available {
    return Err(
      PkiError::RuntimeUnavailable(
        "independent high-water record unavailable; failing closed on restore",
      ),
    )
  }
  if restored_trust_epoch < self.high_water_trust_epoch {
    return Err(
      PkiError::TrustEpochRollback(
        "restored backup trust epoch is below protected high-water mark",
      ),
    )
  }
  Ok(())
}

///|
/// Disaster recovery / lost-or-compromised Master re-pin (`DMT-019`).
/// Authorized ONLY by independent pre-enrolled `recovery_authority_pk` (compromised old Master
/// CANNOT approve its own replacement!). Advances trust epoch strictly above high-water,
/// removes compromised anchor immediately, and bumps `live_sessions_epoch` to invalidate all live leases.
pub fn TrustStore::apply_disaster_recovery(
  self : TrustStore,
  caller : CallerIdentity,
  transition : TrustTransitionBody,
  new_anchor_der : Bytes,
  recovery_authority_sig : Bytes,
  new_master_sig : Bytes,
  trusted_utc_s : Int64,
) -> Result[PinnedAnchor, PkiError] {
  if !self.established || self.active_anchors.length() == 0 {
    return Err(PkiError::RuntimeUnavailable("trust store not established"))
  }
  let policy = match self.owner_policy {
    Some(p) => p
    None => return Err(PkiError::RuntimeUnavailable("missing owner policy"))
  }
  match check_owner_caller(caller, policy.owner_principal) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let rec_pk = match policy.recovery_authority_pk {
    Some(pk) => pk
    None =>
      return Err(
        PkiError::UnauthorizedCaller(
          "no pre-enrolled independent recovery authority key configured",
        ),
      )
  }
  match self.advance_clock(trusted_utc_s) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  if transition.next_trust_epoch <= self.high_water_trust_epoch {
    return Err(
      PkiError::TrustEpochRollback(
        "recovery trust epoch must strictly exceed high-water epoch",
      ),
    )
  }
  // Ensure recovery authority is genuinely independent from compromised old Master!
  for a in self.active_anchors {
    let old_c = match parse_dreamscape_cert(a.anchor_der) {
      Ok(c) => c
      Err(e) => return Err(e)
    }
    if ct_bytes_eq(old_c.public_key, rec_pk) {
      return Err(
        PkiError::UnauthorizedCaller(
          "compromised Master key cannot serve as its own recovery authority",
        ),
      )
    }
  }
  let inst = match self.instance_id {
    Some(b) => b
    None => return Err(PkiError::RuntimeUnavailable("missing instance_id"))
  }
  if !ct_bytes_eq(transition.instance_id, inst) {
    return Err(PkiError::InvalidInput("recovery transition instance_id mismatch"))
  }
  let pol_hex = match self.policy_digest_hex {
    Some(d) => d
    None => return Err(PkiError::RuntimeUnavailable("missing policy digest"))
  }
  if bytes_to_hex(transition.policy_sha256) != pol_hex {
    return Err(
      PkiError::UnauthorizedCaller("recovery transition policy digest mismatch"),
    )
  }
  let new_parsed = match parse_dreamscape_cert(new_anchor_der) {
    Ok(c) => c
    Err(e) => return Err(e)
  }
  if new_parsed.capabilities.role != PkiRole::Master ||
    !ct_bytes_eq(new_parsed.capabilities.instance_id, inst) {
    return Err(
      PkiError::InvalidRoleOrder(
        "recovery anchor must be Master cert for same instance",
      ),
    )
  }
  if new_parsed.der_sha256_hex != bytes_to_hex(transition.new_anchor_sha256) {
    return Err(
      PkiError::InvalidInput("recovery new_anchor_der mismatches transition digest"),
    )
  }
  match
    ed25519_verify_strict(
      new_parsed.public_key,
      new_parsed.tbs_der,
      new_parsed.signature,
    ) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let body = match encode_trust_transition_cbor(transition) {
    Ok(b) => b
    Err(e) => return Err(e)
  }
  let preimage = match build_domain_preimage(DOMAIN_TRUST_TRANSITION_V1, body) {
    Ok(p) => p
    Err(e) => return Err(e)
  }
  match ed25519_verify_strict(rec_pk, preimage, recovery_authority_sig) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match ed25519_verify_strict(new_parsed.public_key, preimage, new_master_sig) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }

  for a in self.active_anchors {
    self.retired_anchor_digests.push(a.der_sha256_hex)
  }
  let replacement : PinnedAnchor = {
    anchor_der: new_anchor_der,
    der_sha256_hex: new_parsed.der_sha256_hex,
    instance_id: inst,
    trust_epoch: transition.next_trust_epoch,
    activate_utc_s: transition.activate_utc_s,
    retire_utc_s: None,
  }
  self.active_anchors = [replacement]
  self.trust_epoch = transition.next_trust_epoch
  self.high_water_trust_epoch = transition.next_trust_epoch
  // Invalidate ALL live sessions and freshness leases after disaster recovery!
  self.live_sessions_epoch = self.live_sessions_epoch + 1L
  Ok(replacement)
}
