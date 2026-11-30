///|
/// Native MoonBit Vault Signer Adapter boundary (`DMT-002`, `DMT-030`).
/// Enforces key-role / signing-purpose isolation, Master signer isolation from runtime
/// and agent principals, locked-vault fail-closed behavior, local signature verification
/// of every returned vault signature, and provider capability validation (raw PureEdDSA
/// requirement for LocalVaultCli, OS keyring, PKCS#11/PIV, AWS/GCP KMS, ProtectedRootFile).

///|
#derive(Eq, Debug)
pub(all) enum KeyRole {
  Master
  Team
  Tenant
  Coordinator
  Session
  Approval
}

///|
#derive(Eq, Debug)
pub(all) enum SignerPurpose {
  MasterSelfSign
  MasterIssueSubCa
  MasterTrustTransition
  TeamIssueTenantCa
  TeamRevocation
  TenantIssueLeaf
  TenantRevocation
  CoordinatorIssueSeat
  SessionPop
  ApprovalSign
}

///|
#derive(Eq, Debug)
pub(all) enum VaultBackendKind {
  LocalVaultCli // `vault run --profile NAME -- SIGNER`
  OsKeyring
  Pkcs11Piv
  AwsKms // ED25519_SHA_512 + RAW
  GcpKms // EC_SIGN_ED25519 raw
  ProtectedRootFile // 0400 regular file opened by fd without following symlinks
}

///|
/// Capabilities advertised by a custody provider backend (validated before enrollment/signing).
#derive(Eq, Debug)
pub(all) struct ProviderCapabilities {
  supports_raw_ed25519 : Bool
  prehashed_only : Bool
  webauthn_only : Bool
  max_input_bytes : Int
  exportable_backup : Bool
}

///|
/// Validate that a custody provider meets Dreamscape PureEdDSA raw-input requirements.
/// Rejects prehashed-only Ed25519 providers, WebAuthn-only devices as X.509 TBS signers,
/// and inputs exceeding provider limits.
pub fn validate_provider_capabilities(
  backend : VaultBackendKind,
  caps : ProviderCapabilities,
  input_bytes_len : Int,
) -> Result[Unit, PkiError] {
  if caps.webauthn_only {
    return Err(
      PkiError::UnsupportedProvider(
        "WebAuthn signs structured assertions and cannot substitute for X.509 TBS PureEdDSA",
      ),
    )
  }
  if caps.prehashed_only {
    return Err(
      PkiError::UnsupportedProvider(
        "prehashed Ed25519 providers are rejected; raw PureEdDSA required",
      ),
    )
  }
  if !caps.supports_raw_ed25519 {
    return Err(
      PkiError::UnsupportedProvider("provider does not support raw PureEdDSA"),
    )
  }
  if input_bytes_len > caps.max_input_bytes {
    return Err(
      PkiError::SizeLimitExceeded("signing input exceeds custody provider limit"),
    )
  }
  match backend {
    AwsKms | GcpKms | Pkcs11Piv | LocalVaultCli | OsKeyring | ProtectedRootFile =>
      Ok(())
  }
}

///|
/// Opaque public-only vault key handle stored in issuer configuration.
/// Carries ZERO private key bytes or vault credentials.
#derive(Eq, Debug)
pub(all) struct OpaqueKeyHandle {
  handle_id : String
  label : String
  backend : VaultBackendKind
  key_role : KeyRole
  key_version : Int
  public_key : Bytes // 32-byte Ed25519 public key
  spki_sha256_hex : String
}

///|
/// Caller identity enforcing vault custody isolation (`DMT-002`).
#derive(Eq, Debug)
pub(all) enum CallerIdentity {
  Owner(String)
  IssuerService(String)
  CoordinatorHolder(String)
  RuntimeVerifier(String)
  AgentSession(String)
}

///|
/// Enforce strict key-role to signing-purpose binding.
pub fn purpose_allowed_for_role(role : KeyRole, purpose : SignerPurpose) -> Bool {
  match (role, purpose) {
    (Master, MasterSelfSign) => true
    (Master, MasterIssueSubCa) => true
    (Master, MasterTrustTransition) => true
    (Team, TeamIssueTenantCa) => true
    (Team, TeamRevocation) => true
    (Tenant, TenantIssueLeaf) => true
    (Tenant, TenantRevocation) => true
    (Coordinator, CoordinatorIssueSeat) => true
    (Coordinator, TenantRevocation) => true
    (Session, SessionPop) => true
    (Approval, ApprovalSign) => true
    _ => false
  }
}

///|
/// Enforce Master and CA signer isolation (`DMT-002`).
/// `RuntimeVerifier` and `AgentSession` can NEVER invoke Master/Team/Tenant/Coordinator signers.
pub fn caller_allowed_for_role(
  caller : CallerIdentity,
  role : KeyRole,
) -> Bool {
  match (caller, role) {
    (Owner(_), Master) => true
    (Owner(_), Team) => true
    (Owner(_), Tenant) => true
    (Owner(_), Coordinator) => true
    (Owner(_), Approval) => true
    (IssuerService(_), Tenant) => true
    (IssuerService(_), Team) => true
    (CoordinatorHolder(_), Coordinator) => true
    (AgentSession(_), Session) => true
    _ => false
  }
}

///|
/// Native MoonBit vault signer adapter interface (`create_or_resume`, `public_key`, `sign`).
pub(open) trait VaultSigner {
  create_or_resume(
    Self,
    caller : CallerIdentity,
    label : String,
    role : KeyRole,
  ) -> Result[OpaqueKeyHandle, PkiError]
  public_key(Self, handle : OpaqueKeyHandle) -> Result[Bytes, PkiError]
  sign(
    Self,
    caller : CallerIdentity,
    handle : OpaqueKeyHandle,
    purpose : SignerPurpose,
    bytes : Bytes,
  ) -> Result[Bytes, PkiError]
  is_locked(Self) -> Bool
  backend_kind(Self) -> VaultBackendKind
  sign_count_for_role(Self, role : KeyRole) -> Int
}

///|
/// Native MoonBit vault signer adapter implementing strict custody isolation, idempotent
/// `create_or_resume(label)`, locked-vault fail-closed, local verification of returned
/// signatures, provider capability checks, and per-role invocation auditing.
pub struct InMemoryVaultAdapter {
  backend : VaultBackendKind
  profile_name : String
  capabilities : ProviderCapabilities
  vault_salt : Bytes
  mut locked : Bool
  handles : Array[OpaqueKeyHandle]
  seeds : Array[Bytes] // Private to vault custody; never exposed in OpaqueKeyHandle or runtime state
  mut master_signs : Int
  mut team_signs : Int
  mut tenant_signs : Int
  mut coordinator_signs : Int
  mut session_signs : Int
  mut approval_signs : Int
}

///|
pub fn InMemoryVaultAdapter::new(
  backend : VaultBackendKind,
  profile_name : String,
  vault_salt : Bytes,
  capabilities? : ProviderCapabilities = {
    supports_raw_ed25519: true,
    prehashed_only: false,
    webauthn_only: false,
    max_input_bytes: MAX_TBS_DER_BYTES,
    exportable_backup: false,
  },
) -> InMemoryVaultAdapter {
  {
    backend,
    profile_name,
    capabilities,
    vault_salt,
    locked: false,
    handles: [],
    seeds: [],
    master_signs: 0,
    team_signs: 0,
    tenant_signs: 0,
    coordinator_signs: 0,
    session_signs: 0,
    approval_signs: 0,
  }
}

///|
pub fn InMemoryVaultAdapter::lock(self : InMemoryVaultAdapter) -> Unit {
  self.locked = true
}

///|
pub fn InMemoryVaultAdapter::unlock(self : InMemoryVaultAdapter) -> Unit {
  self.locked = false
}

///|
pub fn InMemoryVaultAdapter::profile_name(self : InMemoryVaultAdapter) -> String {
  self.profile_name
}

///|
fn InMemoryVaultAdapter::bump_sign_count(
  self : InMemoryVaultAdapter,
  role : KeyRole,
) -> Unit {
  match role {
    Master => self.master_signs = self.master_signs + 1
    Team => self.team_signs = self.team_signs + 1
    Tenant => self.tenant_signs = self.tenant_signs + 1
    Coordinator => self.coordinator_signs = self.coordinator_signs + 1
    Session => self.session_signs = self.session_signs + 1
    Approval => self.approval_signs = self.approval_signs + 1
  }
}

///|
pub fn InMemoryVaultAdapter::is_locked(self : InMemoryVaultAdapter) -> Bool {
  self.locked
}

///|
pub fn InMemoryVaultAdapter::backend_kind(
  self : InMemoryVaultAdapter,
) -> VaultBackendKind {
  self.backend
}

///|
pub fn InMemoryVaultAdapter::sign_count_for_role(
  self : InMemoryVaultAdapter,
  role : KeyRole,
) -> Int {
  match role {
    Master => self.master_signs
    Team => self.team_signs
    Tenant => self.tenant_signs
    Coordinator => self.coordinator_signs
    Session => self.session_signs
    Approval => self.approval_signs
  }
}

///|
pub fn InMemoryVaultAdapter::create_or_resume(
  self : InMemoryVaultAdapter,
  caller : CallerIdentity,
  label : String,
  role : KeyRole,
) -> Result[OpaqueKeyHandle, PkiError] {
  VaultSigner::create_or_resume(self, caller, label, role)
}

///|
pub fn InMemoryVaultAdapter::public_key(
  self : InMemoryVaultAdapter,
  handle : OpaqueKeyHandle,
) -> Result[Bytes, PkiError] {
  VaultSigner::public_key(self, handle)
}

///|
pub fn InMemoryVaultAdapter::sign(
  self : InMemoryVaultAdapter,
  caller : CallerIdentity,
  handle : OpaqueKeyHandle,
  purpose : SignerPurpose,
  bytes : Bytes,
) -> Result[Bytes, PkiError] {
  VaultSigner::sign(self, caller, handle, purpose, bytes)
}

///|
pub impl VaultSigner for InMemoryVaultAdapter with is_locked(self) {
  self.locked
}

///|
pub impl VaultSigner for InMemoryVaultAdapter with backend_kind(self) {
  self.backend
}

///|
pub impl VaultSigner for InMemoryVaultAdapter with sign_count_for_role(
  self,
  role,
) {
  match role {
    Master => self.master_signs
    Team => self.team_signs
    Tenant => self.tenant_signs
    Coordinator => self.coordinator_signs
    Session => self.session_signs
    Approval => self.approval_signs
  }
}

///|
pub impl VaultSigner for InMemoryVaultAdapter with create_or_resume(
  self,
  caller,
  label,
  role,
) {
  if !caller_allowed_for_role(caller, role) {
    return Err(
      PkiError::UnauthorizedCaller(
        "caller lacks vault custody authorization for requested key role",
      ),
    )
  }
  if self.locked {
    return Err(
      PkiError::VaultLocked("vault is locked; key creation/resume denied"),
    )
  }
  if label.length() == 0 {
    return Err(PkiError::InvalidInput("vault key label cannot be empty"))
  }
  match validate_provider_capabilities(self.backend, self.capabilities, 0) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  // Idempotent resume if label already exists!
  for i = 0; i < self.handles.length(); i = i + 1 {
    let h = self.handles[i]
    if h.label == label {
      if h.key_role != role {
        return Err(
          PkiError::UnauthorizedCaller(
            "existing vault key label bound to a different KeyRole",
          ),
        )
      }
      return Ok(h)
    }
  }
  // Deterministically derive 32-byte seed inside isolated vault boundary from salt + profile + label.
  let seed = sha256(
    concat_bytes([
      @utf8.encode("dreamscape.vault.seed.v1"),
      Bytes::from_array([b'\x00']),
      self.vault_salt,
      Bytes::from_array([b'\x00']),
      @utf8.encode(self.profile_name),
      Bytes::from_array([b'\x00']),
      @utf8.encode(label),
    ]),
  )
  let pk = match ed25519_public_key_from_seed(seed) {
    Ok(p) => p
    Err(e) => return Err(e)
  }
  let spki = match build_ed25519_spki_der(pk) {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  let spki_hash = sha256_hex(spki)
  let handle : OpaqueKeyHandle = {
    handle_id: "vk-" + self.profile_name + "-" + bytes_to_hex(slice_bytes(sha256(@utf8.encode(label)), 0, 8)),
    label,
    backend: self.backend,
    key_role: role,
    key_version: 1,
    public_key: pk,
    spki_sha256_hex: spki_hash,
  }
  self.handles.push(handle)
  self.seeds.push(seed)
  Ok(handle)
}

///|
pub impl VaultSigner for InMemoryVaultAdapter with public_key(self, handle) {
  for h in self.handles {
    if h.handle_id == handle.handle_id && h.label == handle.label {
      return Ok(h.public_key)
    }
  }
  Err(PkiError::InvalidInput("unknown opaque vault key handle"))
}

///|
pub impl VaultSigner for InMemoryVaultAdapter with sign(
  self,
  caller,
  handle,
  purpose,
  bytes,
) {
  if !caller_allowed_for_role(caller, handle.key_role) {
    return Err(
      PkiError::UnauthorizedCaller(
        "caller denied access to vault signer for this key role",
      ),
    )
  }
  if !purpose_allowed_for_role(handle.key_role, purpose) {
    return Err(
      PkiError::UnauthorizedCaller("signing purpose disallowed for key role"),
    )
  }
  if self.locked {
    return Err(PkiError::VaultLocked("vault is locked; signing denied"))
  }
  match
    validate_provider_capabilities(self.backend, self.capabilities, bytes.length()) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let mut idx = -1
  for i = 0; i < self.handles.length(); i = i + 1 {
    let h = self.handles[i]
    if h.handle_id == handle.handle_id &&
      h.label == handle.label &&
      h.key_role == handle.key_role {
      idx = i
      break
    }
  }
  if idx < 0 {
    return Err(PkiError::InvalidInput("opaque vault key handle not found"))
  }
  let entry_handle = self.handles[idx]
  let entry_seed = self.seeds[idx]
  let sig = match ed25519_sign(entry_seed, bytes) {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  // Always verify returned vault signature locally before returning!
  match ed25519_verify_strict(entry_handle.public_key, bytes, sig) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  self.bump_sign_count(handle.key_role)
  Ok(sig)
}

///|
/// Isolated public-only runtime verifier context (`DMT-002`).
/// Holds ONLY pinned public trust anchors, policy digest, trust epoch, and clock high-water.
/// Possesses ZERO vault signer handles and ZERO private material; operates fully while vault is locked.
#derive(Eq, Debug)
pub(all) struct VerifierTrustContext {
  instance_id : Bytes
  policy_digest_hex : String
  trust_epoch : Int64
  pinned_anchors : Array[PinnedAnchor]
  clock_high_water_s : Int64
}

///|
/// Verify a certificate chain strictly using ONLY public pinned anchors (zero vault dependency).
pub fn VerifierTrustContext::verify_chain(
  self : VerifierTrustContext,
  chain_ders : Array[Bytes],
  trusted_utc_s : Int64,
  expected_target_role? : PkiRole? = None,
) -> Result[VerifiedChain, PkiError] {
  verify_certificate_chain(
    chain_ders,
    self.pinned_anchors,
    trusted_utc_s,
    self.clock_high_water_s,
    expected_target_role~,
  )
}
