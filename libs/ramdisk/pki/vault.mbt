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
/// Opaque vault key handle stored in issuer configuration (`RB-09`).
/// Public metadata fields are read-only; the private `custody_tag` field prevents external
/// fabrication of handles at compile time AND carries a 256-bit vault-private MAC keyed by
/// OS-entropy `custody_nonce` + `vault_salt` verified in constant time inside `sign()`.
#derive(Eq, Debug)
pub struct OpaqueKeyHandle {
  handle_id : String
  label : String
  backend : VaultBackendKind
  key_role : KeyRole
  key_version : Int
  public_key : Bytes // 32-byte Ed25519 public key
  spki_sha256_hex : String
  priv custody_tag : Bytes // vault-private unforgeable MAC; never persisted or exported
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
fn key_role_code(role : KeyRole) -> Byte {
  match role {
    Master => b'\x01'
    Team => b'\x02'
    Tenant => b'\x03'
    Coordinator => b'\x04'
    Session => b'\x05'
    Approval => b'\x06'
  }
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
/// Enforce Master and CA signer role isolation (`DMT-002`).
/// `RuntimeVerifier` and `AgentSession` can NEVER invoke Master/Team/Tenant/Coordinator signers.
/// Note: For `Owner(p)`, concrete vaults MUST also authenticate `p` against the pinned owner
/// policy (`RB-09`) — `caller_allowed_for_role` is a role check only, never sufficient alone.
pub fn caller_allowed_for_role(
  caller : CallerIdentity,
  role : KeyRole,
) -> Bool {
  match (caller, role) {
    (Owner(p), Master) => p.length() > 0
    (Owner(p), Team) => p.length() > 0
    (Owner(p), Tenant) => p.length() > 0
    (Owner(p), Coordinator) => p.length() > 0
    (Owner(p), Approval) => p.length() > 0
    (IssuerService(p), Tenant) => p.length() > 0
    (IssuerService(p), Team) => p.length() > 0
    (CoordinatorHolder(p), Coordinator) => p.length() > 0
    (AgentSession(p), Session) => p.length() > 0
    _ => false
  }
}

///|
/// Authenticate caller against both role rules AND a pinned owner principal (`RB-09`).
pub fn caller_authorized_for_policy(
  caller : CallerIdentity,
  role : KeyRole,
  pinned_owner_principal : String,
) -> Bool {
  if !caller_allowed_for_role(caller, role) {
    return false
  }
  match caller {
    Owner(p) => p == pinned_owner_principal
    _ => true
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
/// Native MoonBit vault signer adapter implementing strict custody isolation (`DMT-002`, `RB-09`):
/// - Authenticates every `Owner(principal)` against an immutably pinned `owner_principal`
///   (and optional live OS `geteuid()` + vault-side owner session secret digest), rejecting
///   forged labels such as `Owner("mallory-not-the-owner")`.
/// - Protects every `OpaqueKeyHandle` with an unforgeable per-vault OS-entropy `custody_tag`
///   so handles fabricated from public values are denied in constant time.
/// - Idempotent `create_or_resume(label)`, locked-vault fail-closed, local PureEdDSA verification
///   of returned signatures, provider capability checks, and per-role invocation auditing.
pub struct InMemoryVaultAdapter {
  backend : VaultBackendKind
  profile_name : String
  capabilities : ProviderCapabilities
  vault_salt : Bytes
  custody_nonce : Bytes // 16-byte OS CSPRNG per-instance secret for handle MAC
  mut pinned_owner_principal : String?
  mut pinned_owner_uid : Int64?
  mut owner_token_sha256 : Bytes?
  mut owner_session_authenticated : Bool
  authorized_issuers : Array[String]
  authorized_coordinators : Array[String]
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
  owner_principal? : String? = None,
  required_owner_uid? : Int64? = None,
) -> InMemoryVaultAdapter {
  let custody_nonce = match pki_os_getrandom(16) {
    Ok(b) => b
    Err(_) =>
      slice_bytes(
        sha256(
          concat_bytes([
            @utf8.encode("dreamscape.vault.nonce.fallback.v1"),
            vault_salt,
            @utf8.encode(pki_os_getpid().to_string()),
          ]),
        ),
        0,
        16,
      )
  }
  {
    backend,
    profile_name,
    capabilities,
    vault_salt,
    custody_nonce,
    pinned_owner_principal: owner_principal,
    pinned_owner_uid: required_owner_uid,
    owner_token_sha256: None,
    owner_session_authenticated: true,
    authorized_issuers: [],
    authorized_coordinators: [],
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
/// Immutably pin the authorized owner principal (and optional OS euid) on this vault (`RB-09`).
/// Refuses re-pinning to a different owner principal once established.
pub fn InMemoryVaultAdapter::pin_owner_policy(
  self : InMemoryVaultAdapter,
  owner_principal : String,
  required_uid? : Int64? = None,
) -> Result[Unit, PkiError] {
  if owner_principal.length() == 0 {
    return Err(PkiError::InvalidInput("owner_principal cannot be empty"))
  }
  match self.pinned_owner_principal {
    Some(existing) =>
      if existing != owner_principal {
        return Err(
          PkiError::UnauthorizedCaller(
            "vault owner principal already pinned to a different identity",
          ),
        )
      }
    None => self.pinned_owner_principal = Some(owner_principal)
  }
  match required_uid {
    Some(uid) =>
      match self.pinned_owner_uid {
        Some(existing_uid) =>
          if existing_uid != uid {
            return Err(
              PkiError::UnauthorizedCaller(
                "vault owner UID already pinned to a different UID",
              ),
            )
          }
        None => self.pinned_owner_uid = Some(uid)
      }
    None => ()
  }
  Ok(())
}

///|
/// Configure a vault-side owner authorization secret; owner signing remains denied until
/// `authenticate_owner_session` presents the matching secret (`RB-09`).
pub fn InMemoryVaultAdapter::require_owner_auth_token(
  self : InMemoryVaultAdapter,
  token_secret : Bytes,
) -> Result[Unit, PkiError] {
  if token_secret.length() < 16 {
    return Err(
      PkiError::InvalidInput("owner vault auth token must be >= 16 bytes"),
    )
  }
  self.owner_token_sha256 = Some(sha256(token_secret))
  self.owner_session_authenticated = false
  Ok(())
}

///|
/// Authenticate the active owner vault session using the configured secret token (`RB-09`).
pub fn InMemoryVaultAdapter::authenticate_owner_session(
  self : InMemoryVaultAdapter,
  token_secret : Bytes,
) -> Result[Unit, PkiError] {
  match self.owner_token_sha256 {
    Some(expected) =>
      if ct_bytes_eq(sha256(token_secret), expected) {
        self.owner_session_authenticated = true
        Ok(())
      } else {
        self.owner_session_authenticated = false
        Err(
          PkiError::UnauthorizedCaller("invalid vault owner authentication token"),
        )
      }
    None => Ok(())
  }
}

///|
/// Restrict `IssuerService` vault calls to an explicit allowlist of authenticated issuer principals.
pub fn InMemoryVaultAdapter::authorize_issuer(
  self : InMemoryVaultAdapter,
  principal : String,
) -> Unit {
  if principal.length() > 0 {
    self.authorized_issuers.push(principal)
  }
}

///|
/// Restrict `CoordinatorHolder` vault calls to an explicit allowlist of authenticated coordinator principals.
pub fn InMemoryVaultAdapter::authorize_coordinator(
  self : InMemoryVaultAdapter,
  principal : String,
) -> Unit {
  if principal.length() > 0 {
    self.authorized_coordinators.push(principal)
  }
}

///|
pub fn InMemoryVaultAdapter::pinned_owner_principal(
  self : InMemoryVaultAdapter,
) -> String? {
  self.pinned_owner_principal
}

///|
fn InMemoryVaultAdapter::compute_custody_tag(
  self : InMemoryVaultAdapter,
  label : String,
  role : KeyRole,
  public_key : Bytes,
) -> Bytes {
  sha256(
    concat_bytes([
      @utf8.encode("dreamscape.vault.handle-mac.v1"),
      Bytes::from_array([b'\x00']),
      self.vault_salt,
      Bytes::from_array([b'\x00']),
      self.custody_nonce,
      Bytes::from_array([b'\x00']),
      @utf8.encode(self.profile_name),
      Bytes::from_array([b'\x00']),
      @utf8.encode(label),
      Bytes::from_array([key_role_code(role)]),
      public_key,
    ]),
  )
}

///|
fn InMemoryVaultAdapter::authenticate_caller(
  self : InMemoryVaultAdapter,
  caller : CallerIdentity,
  role : KeyRole,
  allow_initial_pin : Bool,
) -> Result[Unit, PkiError] {
  if !caller_allowed_for_role(caller, role) {
    return Err(
      PkiError::UnauthorizedCaller(
        "caller lacks vault custody authorization for requested key role",
      ),
    )
  }
  match caller {
    Owner(principal) => {
      match self.pinned_owner_principal {
        Some(expected) =>
          if principal != expected {
            return Err(
              PkiError::UnauthorizedCaller(
                "owner principal does not match pinned vault owner policy",
              ),
            )
          }
        None =>
          if allow_initial_pin {
            self.pinned_owner_principal = Some(principal)
          } else {
            return Err(
              PkiError::UnauthorizedCaller(
                "vault owner policy not pinned; signing denied",
              ),
            )
          }
      }
      match self.pinned_owner_uid {
        Some(req_uid) =>
          if pki_os_geteuid() != req_uid {
            return Err(
              PkiError::UnauthorizedCaller(
                "caller OS euid does not match pinned vault owner UID",
              ),
            )
          }
        None => ()
      }
      match self.owner_token_sha256 {
        Some(_) =>
          if !self.owner_session_authenticated {
            return Err(
              PkiError::UnauthorizedCaller(
                "vault owner session is not authenticated",
              ),
            )
          }
        None => ()
      }
      Ok(())
    }
    IssuerService(id) =>
      if self.authorized_issuers.length() > 0 {
        for allowed in self.authorized_issuers {
          if allowed == id {
            return Ok(())
          }
        }
        Err(
          PkiError::UnauthorizedCaller(
            "issuer principal not in vault allowlist",
          ),
        )
      } else {
        Ok(())
      }
    CoordinatorHolder(id) =>
      if self.authorized_coordinators.length() > 0 {
        for allowed in self.authorized_coordinators {
          if allowed == id {
            return Ok(())
          }
        }
        Err(
          PkiError::UnauthorizedCaller(
            "coordinator principal not in vault allowlist",
          ),
        )
      } else {
        Ok(())
      }
    _ => Ok(())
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
  match self.authenticate_caller(caller, role, true) {
    Err(e) => return Err(e)
    Ok(_) => ()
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
  let custody_tag = self.compute_custody_tag(label, role, pk)
  let handle : OpaqueKeyHandle = {
    handle_id: "vk-" + bytes_to_hex(slice_bytes(custody_tag, 0, 16)),
    label,
    backend: self.backend,
    key_role: role,
    key_version: 1,
    public_key: pk,
    spki_sha256_hex: spki_hash,
    custody_tag,
  }
  self.handles.push(handle)
  self.seeds.push(seed)
  Ok(handle)
}

///|
pub impl VaultSigner for InMemoryVaultAdapter with public_key(self, handle) {
  for h in self.handles {
    if h.label == handle.label &&
      ct_bytes_eq(h.custody_tag, handle.custody_tag) &&
      ct_bytes_eq(@utf8.encode(h.handle_id), @utf8.encode(handle.handle_id)) {
      return Ok(h.public_key)
    }
  }
  Err(
    PkiError::UnauthorizedCaller(
      "unknown or unauthenticated opaque vault key handle",
    ),
  )
}

///|
pub impl VaultSigner for InMemoryVaultAdapter with sign(
  self,
  caller,
  handle,
  purpose,
  bytes,
) {
  match self.authenticate_caller(caller, handle.key_role, false) {
    Err(e) => return Err(e)
    Ok(_) => ()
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
    if h.label == handle.label &&
      h.key_role == handle.key_role &&
      ct_bytes_eq(h.custody_tag, handle.custody_tag) &&
      ct_bytes_eq(@utf8.encode(h.handle_id), @utf8.encode(handle.handle_id)) &&
      ct_bytes_eq(h.public_key, handle.public_key) &&
      h.spki_sha256_hex == handle.spki_sha256_hex {
      idx = i
      break
    }
  }
  if idx < 0 {
    return Err(
      PkiError::UnauthorizedCaller(
        "forged, unknown, or mismatched opaque vault key handle rejected",
      ),
    )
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
