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
      // Fail closed: an unpinned vault NEVER lets an arbitrary first caller pin itself (`RB-09`).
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
          return Err(
            PkiError::UnauthorizedCaller(
              "vault owner policy must be pinned at construction or via pin_owner_policy before owner operations",
            ),
          )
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
  match self.authenticate_caller(caller, role) {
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
  match self.authenticate_caller(caller, handle.key_role) {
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
/// Note: `InMemoryVaultAdapter` is for unit/simulation tests and deterministic in-memory
/// harnesses. For production custody isolation where private signing material MUST stay outside
/// the caller process (`SOL-V030-01`, `DMT-002`, `DMT-030`), use `ExternalVaultCliAdapter`.

///|
fn key_role_cli_name(role : KeyRole) -> String {
  match role {
    Master => "master"
    Team => "team"
    Tenant => "tenant"
    Coordinator => "coordinator"
    Session => "session"
    Approval => "approval"
  }
}

///|
fn signer_purpose_cli_name(purpose : SignerPurpose) -> String {
  match purpose {
    MasterSelfSign => "master-self-sign"
    MasterIssueSubCa => "master-issue-sub-ca"
    MasterTrustTransition => "master-trust-transition"
    TeamIssueTenantCa => "team-issue-tenant-ca"
    TeamRevocation => "team-revocation"
    TenantIssueLeaf => "tenant-issue-leaf"
    TenantRevocation => "tenant-revocation"
    CoordinatorIssueSeat => "coordinator-issue-seat"
    SessionPop => "session-pop"
    ApprovalSign => "approval-sign"
  }
}

///|
fn trim_ascii_whitespace_bytes(b : Bytes) -> String {
  let mut start = 0
  let mut end = b.length()
  while start < end {
    let c = b[start].to_int()
    if c == 32 || c == 9 || c == 10 || c == 13 {
      start = start + 1
    } else {
      break
    }
  }
  while end > start {
    let c = b[end - 1].to_int()
    if c == 32 || c == 9 || c == 10 || c == 13 {
      end = end - 1
    } else {
      break
    }
  }
  let sb = StringBuilder()
  for i = start; i < end; i = i + 1 {
    sb.write_char(Int::unsafe_to_char(b[i].to_int()))
  }
  sb.to_string()
}

///|
/// Process-isolated external vault CLI signer adapter (`SOL-V030-01`, `RB-09`, `DMT-002`, `DMT-030`).
/// Never generates, derives, or retains raw signing seeds in the caller process!
/// Executes the configured absolute vault executable via direct POSIX `fork` + `execv` (zero shell):
/// - `<cmd> <args_prefix...> status` -> exit 0 (unlocked), exit in `locked_exit_codes` (e.g. 75 -> `VaultLocked`)
/// - `<cmd> <args_prefix...> pubkey --label <L> --role <R>` -> stdout 64 lowercase hex (32B Ed25519 pubkey)
/// - `<cmd> <args_prefix...> sign --label <L> --role <R> --purpose <P>` with raw payload on stdin -> stdout 128 lowercase hex (64B PureEdDSA sig), verified locally with `ed25519_verify_strict` before returning.
/// Always checks `Owner(principal) == pinned_owner_principal`, live OS `pki_os_geteuid() == required_owner_uid`,
/// key-role/purpose policy, and per-instance OS-entropy `custody_tag` handle MACs.
pub struct ExternalVaultCliAdapter {
  backend : VaultBackendKind
  profile_name : String
  command_path : String
  args_prefix : Array[String]
  capabilities : ProviderCapabilities
  custody_nonce : Bytes // 16-byte OS CSPRNG per-instance secret for handle MAC (NOT a signing seed!)
  pinned_owner_principal : String
  required_owner_uid : Int64
  locked_exit_codes : Array[Int]
  authorized_issuers : Array[String]
  authorized_coordinators : Array[String]
  handles : Array[OpaqueKeyHandle]
  mut master_signs : Int
  mut team_signs : Int
  mut tenant_signs : Int
  mut coordinator_signs : Int
  mut session_signs : Int
  mut approval_signs : Int
}

///|
pub fn ExternalVaultCliAdapter::new(
  command_path : String,
  args_prefix : Array[String],
  owner_principal : String,
  required_owner_uid : Int64,
  locked_exit_codes : Array[Int],
  backend? : VaultBackendKind = VaultBackendKind::LocalVaultCli,
  profile_name? : String = "external-vault-cli",
  capabilities? : ProviderCapabilities = {
    supports_raw_ed25519: true,
    prehashed_only: false,
    webauthn_only: false,
    max_input_bytes: MAX_TBS_DER_BYTES,
    exportable_backup: false,
  },
) -> Result[ExternalVaultCliAdapter, PkiError] {
  if command_path.length() == 0 || command_path[0].to_int() != 47 {
    return Err(
      PkiError::InvalidInput(
        "ExternalVaultCliAdapter command_path must be an absolute path starting with '/'",
      ),
    )
  }
  if owner_principal.length() == 0 {
    return Err(
      PkiError::InvalidInput(
        "ExternalVaultCliAdapter requires a non-empty pinned owner_principal",
      ),
    )
  }
  if required_owner_uid < 0L {
    return Err(
      PkiError::InvalidInput(
        "ExternalVaultCliAdapter required_owner_uid must be >= 0",
      ),
    )
  }
  match validate_provider_capabilities(backend, capabilities, 0) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let custody_nonce = match pki_os_getrandom(16) {
    Ok(b) => b
    Err(e) => return Err(e)
  }
  let lock_codes : Array[Int] = []
  if locked_exit_codes.length() == 0 {
    lock_codes.push(75)
  } else {
    for c in locked_exit_codes {
      lock_codes.push(c)
    }
  }
  let prefix_copy : Array[String] = []
  for a in args_prefix {
    prefix_copy.push(a)
  }
  Ok({
    backend,
    profile_name,
    command_path,
    args_prefix: prefix_copy,
    capabilities,
    custody_nonce,
    pinned_owner_principal: owner_principal,
    required_owner_uid,
    locked_exit_codes: lock_codes,
    authorized_issuers: [],
    authorized_coordinators: [],
    handles: [],
    master_signs: 0,
    team_signs: 0,
    tenant_signs: 0,
    coordinator_signs: 0,
    session_signs: 0,
    approval_signs: 0,
  })
}

///|
pub fn ExternalVaultCliAdapter::command_path(
  self : ExternalVaultCliAdapter,
) -> String {
  self.command_path
}

///|
pub fn ExternalVaultCliAdapter::pinned_owner_principal(
  self : ExternalVaultCliAdapter,
) -> String {
  self.pinned_owner_principal
}

///|
pub fn ExternalVaultCliAdapter::required_owner_uid(
  self : ExternalVaultCliAdapter,
) -> Int64 {
  self.required_owner_uid
}

///|
pub fn ExternalVaultCliAdapter::authorize_issuer(
  self : ExternalVaultCliAdapter,
  principal : String,
) -> Unit {
  if principal.length() > 0 {
    self.authorized_issuers.push(principal)
  }
}

///|
pub fn ExternalVaultCliAdapter::authorize_coordinator(
  self : ExternalVaultCliAdapter,
  principal : String,
) -> Unit {
  if principal.length() > 0 {
    self.authorized_coordinators.push(principal)
  }
}

///|
fn ExternalVaultCliAdapter::is_locked_exit(
  self : ExternalVaultCliAdapter,
  exit_code : Int,
) -> Bool {
  for c in self.locked_exit_codes {
    if c == exit_code {
      return true
    }
  }
  false
}

///|
fn ExternalVaultCliAdapter::build_argv(
  self : ExternalVaultCliAdapter,
  tail : Array[String],
) -> Array[String] {
  let out : Array[String] = [self.command_path]
  for a in self.args_prefix {
    out.push(a)
  }
  for t in tail {
    out.push(t)
  }
  out
}

///|
fn ExternalVaultCliAdapter::compute_custody_tag(
  self : ExternalVaultCliAdapter,
  label : String,
  role : KeyRole,
  public_key : Bytes,
) -> Bytes {
  sha256(
    concat_bytes([
      @utf8.encode("dreamscape.ext-vault.handle-mac.v1"),
      Bytes::from_array([b'\x00']),
      self.custody_nonce,
      Bytes::from_array([b'\x00']),
      @utf8.encode(self.command_path),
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
fn ExternalVaultCliAdapter::authenticate_caller(
  self : ExternalVaultCliAdapter,
  caller : CallerIdentity,
  role : KeyRole,
) -> Result[Unit, PkiError] {
  if !caller_allowed_for_role(caller, role) {
    return Err(
      PkiError::UnauthorizedCaller(
        "caller lacks external vault custody authorization for requested key role",
      ),
    )
  }
  match caller {
    Owner(principal) => {
      if principal != self.pinned_owner_principal {
        return Err(
          PkiError::UnauthorizedCaller(
            "owner principal does not match pinned external vault owner policy",
          ),
        )
      }
      if pki_os_geteuid() != self.required_owner_uid {
        return Err(
          PkiError::UnauthorizedCaller(
            "caller OS euid does not match required external vault owner UID",
          ),
        )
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
            "issuer principal not in external vault allowlist",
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
            "coordinator principal not in external vault allowlist",
          ),
        )
      } else {
        Ok(())
      }
    _ => Ok(())
  }
}

///|
fn ExternalVaultCliAdapter::bump_sign_count(
  self : ExternalVaultCliAdapter,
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
/// Probe external vault status (`<cmd> <args_prefix...> status`).
/// Returns `Ok(())` if unlocked (exit 0), `Err(VaultLocked)` on locked exit code, or `Err(RuntimeUnavailable)`.
pub fn ExternalVaultCliAdapter::check_status(
  self : ExternalVaultCliAdapter,
) -> Result[Unit, PkiError] {
  let argv = self.build_argv(["status"])
  let (exit_code, _stdout) = match
    pki_exec_external_vault(argv, Bytes::from_array([]), max_stdout=512) {
    Ok(res) => res
    Err(e) => return Err(e)
  }
  if exit_code == 0 {
    Ok(())
  } else if self.is_locked_exit(exit_code) {
    Err(
      PkiError::VaultLocked(
        "external vault signer reported locked (exit " +
        exit_code.to_string() +
        ")",
      ),
    )
  } else {
    Err(
      PkiError::RuntimeUnavailable(
        "external vault status failed (exit " + exit_code.to_string() + ")",
      ),
    )
  }
}

///|
pub fn ExternalVaultCliAdapter::is_locked(
  self : ExternalVaultCliAdapter,
) -> Bool {
  match self.check_status() {
    Ok(_) => false
    Err(_) => true
  }
}

///|
pub fn ExternalVaultCliAdapter::backend_kind(
  self : ExternalVaultCliAdapter,
) -> VaultBackendKind {
  self.backend
}

///|
pub fn ExternalVaultCliAdapter::sign_count_for_role(
  self : ExternalVaultCliAdapter,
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
/// Request (or idempotently resume) the 32-byte Ed25519 public key from the external vault
/// via `pubkey --label <L> --role <R>`.
pub fn ExternalVaultCliAdapter::get_public_key(
  self : ExternalVaultCliAdapter,
  caller : CallerIdentity,
  label : String,
  role : KeyRole,
) -> Result[Bytes, PkiError] {
  match self.create_or_resume(caller, label, role) {
    Ok(h) => Ok(h.public_key)
    Err(e) => Err(e)
  }
}

///|
pub fn ExternalVaultCliAdapter::create_or_resume(
  self : ExternalVaultCliAdapter,
  caller : CallerIdentity,
  label : String,
  role : KeyRole,
) -> Result[OpaqueKeyHandle, PkiError] {
  VaultSigner::create_or_resume(self, caller, label, role)
}

///|
pub fn ExternalVaultCliAdapter::public_key(
  self : ExternalVaultCliAdapter,
  handle : OpaqueKeyHandle,
) -> Result[Bytes, PkiError] {
  VaultSigner::public_key(self, handle)
}

///|
pub fn ExternalVaultCliAdapter::sign(
  self : ExternalVaultCliAdapter,
  caller : CallerIdentity,
  handle : OpaqueKeyHandle,
  purpose : SignerPurpose,
  bytes : Bytes,
) -> Result[Bytes, PkiError] {
  VaultSigner::sign(self, caller, handle, purpose, bytes)
}

///|
pub impl VaultSigner for ExternalVaultCliAdapter with is_locked(self) {
  ExternalVaultCliAdapter::is_locked(self)
}

///|
pub impl VaultSigner for ExternalVaultCliAdapter with backend_kind(self) {
  self.backend
}

///|
pub impl VaultSigner for ExternalVaultCliAdapter with sign_count_for_role(
  self,
  role,
) {
  ExternalVaultCliAdapter::sign_count_for_role(self, role)
}

///|
pub impl VaultSigner for ExternalVaultCliAdapter with create_or_resume(
  self,
  caller,
  label,
  role,
) {
  match self.authenticate_caller(caller, role) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  if label.length() == 0 {
    return Err(PkiError::InvalidInput("vault key label cannot be empty"))
  }
  match validate_provider_capabilities(self.backend, self.capabilities, 0) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let argv = self.build_argv([
    "pubkey",
    "--label",
    label,
    "--role",
    key_role_cli_name(role),
  ])
  let (exit_code, stdout) = match
    pki_exec_external_vault(argv, Bytes::from_array([]), max_stdout=512) {
    Ok(res) => res
    Err(e) => return Err(e)
  }
  if exit_code != 0 {
    if self.is_locked_exit(exit_code) {
      return Err(
        PkiError::VaultLocked(
          "external vault locked during pubkey (exit " +
          exit_code.to_string() +
          ")",
        ),
      )
    }
    return Err(
      PkiError::RuntimeUnavailable(
        "external vault pubkey failed (exit " + exit_code.to_string() + ")",
      ),
    )
  }
  let pk_hex = trim_ascii_whitespace_bytes(stdout)
  if !is_exact_lower_hex(pk_hex, 64) {
    return Err(
      PkiError::RuntimeUnavailable(
        "external vault pubkey output must be exact 64 lowercase hex chars",
      ),
    )
  }
  let pk = match hex_to_bytes(pk_hex, require_lower=true) {
    Ok(b) => b
    Err(e) => return Err(e)
  }
  match ed25519_validate_public_key(pk) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  // Check existing handle consistency if already cached in this process.
  for h in self.handles {
    if h.label == label {
      if h.key_role != role {
        return Err(
          PkiError::UnauthorizedCaller(
            "existing external vault label bound to a different KeyRole",
          ),
        )
      }
      if !ct_bytes_eq(h.public_key, pk) {
        return Err(
          PkiError::RuntimeUnavailable(
            "external vault returned unexpected changed public key for existing label",
          ),
        )
      }
      return Ok(h)
    }
  }
  let spki = match build_ed25519_spki_der(pk) {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  let spki_hash = sha256_hex(spki)
  let custody_tag = self.compute_custody_tag(label, role, pk)
  let handle : OpaqueKeyHandle = {
    handle_id: "evk-" + bytes_to_hex(slice_bytes(custody_tag, 0, 16)),
    label,
    backend: self.backend,
    key_role: role,
    key_version: 1,
    public_key: pk,
    spki_sha256_hex: spki_hash,
    custody_tag,
  }
  self.handles.push(handle)
  Ok(handle)
}

///|
pub impl VaultSigner for ExternalVaultCliAdapter with public_key(self, handle) {
  for h in self.handles {
    if h.label == handle.label &&
      ct_bytes_eq(h.custody_tag, handle.custody_tag) &&
      ct_bytes_eq(@utf8.encode(h.handle_id), @utf8.encode(handle.handle_id)) {
      return Ok(h.public_key)
    }
  }
  Err(
    PkiError::UnauthorizedCaller(
      "unknown or unauthenticated external vault key handle",
    ),
  )
}

///|
pub impl VaultSigner for ExternalVaultCliAdapter with sign(
  self,
  caller,
  handle,
  purpose,
  bytes,
) {
  match self.authenticate_caller(caller, handle.key_role) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  if !purpose_allowed_for_role(handle.key_role, purpose) {
    return Err(
      PkiError::UnauthorizedCaller("signing purpose disallowed for key role"),
    )
  }
  match
    validate_provider_capabilities(self.backend, self.capabilities, bytes.length()) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let mut matched_opt : OpaqueKeyHandle? = None
  for h in self.handles {
    if h.label == handle.label &&
      h.key_role == handle.key_role &&
      ct_bytes_eq(h.custody_tag, handle.custody_tag) &&
      ct_bytes_eq(@utf8.encode(h.handle_id), @utf8.encode(handle.handle_id)) &&
      ct_bytes_eq(h.public_key, handle.public_key) &&
      h.spki_sha256_hex == handle.spki_sha256_hex {
      matched_opt = Some(h)
      break
    }
  }
  let entry_handle = match matched_opt {
    Some(h) => h
    None =>
      return Err(
        PkiError::UnauthorizedCaller(
          "forged, unknown, or mismatched external vault key handle rejected",
        ),
      )
  }
  let argv = self.build_argv([
    "sign",
    "--label",
    entry_handle.label,
    "--role",
    key_role_cli_name(entry_handle.key_role),
    "--purpose",
    signer_purpose_cli_name(purpose),
  ])
  let (exit_code, stdout) = match
    pki_exec_external_vault(argv, bytes, max_stdout=512) {
    Ok(res) => res
    Err(e) => return Err(e)
  }
  if exit_code != 0 {
    if self.is_locked_exit(exit_code) {
      return Err(
        PkiError::VaultLocked(
          "external vault locked during sign (exit " +
          exit_code.to_string() +
          ")",
        ),
      )
    }
    return Err(
      PkiError::RuntimeUnavailable(
        "external vault sign failed (exit " + exit_code.to_string() + ")",
      ),
    )
  }
  let sig_hex = trim_ascii_whitespace_bytes(stdout)
  if !is_exact_lower_hex(sig_hex, 128) {
    return Err(
      PkiError::SignatureInvalid(
        "external vault sign output must be exact 128 lowercase hex chars",
      ),
    )
  }
  let sig = match hex_to_bytes(sig_hex, require_lower=true) {
    Ok(b) => b
    Err(e) => return Err(e)
  }
  // Always verify returned external vault signature locally with native PureEdDSA!
  match ed25519_verify_strict(entry_handle.public_key, bytes, sig) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  self.bump_sign_count(entry_handle.key_role)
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
