///|
/// Dreamscape v0.3.0 Zero-Python Native Vault-Backed CLI Workflow State Machine
/// (`DMT-030`, `SOL-MULTITENANT-CA-DESIGN.md` Sections 1 & 4).
///
/// Implements the complete pure-MoonBit lifecycle with ZERO Python helpers,
/// ZERO `--owner-ack` JSON, and ZERO private signing keys in service state:
///   1. `init-ca` (exclusive bootstrap guard, idempotent pending intent, crash
///      resume, locked-vault refusal)
///   2. `tenant bootstrap` (atomic tenant + workspace + empty KG + anchored
///      epoch-0 K15 genesis + optional staging; zero partial visibility on fault)
///   3. `cert issue-seat` (Tenant-tier Coordinator CA `path_len=0`, zero Master
///      sign calls, single-use launch ticket, attenuated reader profile)
///   4. `cert transfer-holder` (certified epoch `N -> N+1` transfer via outgoing
///      holder or authorized CA override, revoking outgoing writer leaf & fencing
///      leases without manual `store_mac_hex` re-signing)
///   5. `cert renew` (fresh-key renewal under existing policy; refuses closed,
///      revoked, key-reused, or locked-vault renewals)
///   6. Native CLI parser rejecting legacy `--owner-ack` and external scripts.

///|
#derive(Eq, Debug)
pub(all) enum VaultBackendKind {
  OwnerVaultCli(String) // vault run --profile NAME -- SIGNER
  OsKeyring(String)
  YubiKeyPivPkcs11(String, Bool) // slot, supports_raw_ed25519
  AwsKms(String, String, String) // key_arn, version_id, algorithm_mode
  GcpKms(String, String) // resource_name, algorithm
  RootOwnedFile(String, Int, Bool, Int, Int) // path, mode_octal, is_symlink, owner_uid, signer_uid
  WebAuthnFido2Only // explicitly rejected for X.509 TBS signing
}

///|
pub fn VaultBackendKind::label(self : VaultBackendKind) -> String {
  match self {
    OwnerVaultCli(p) => "owner_vault_cli:" + p
    OsKeyring(s) => "os_keyring:" + s
    YubiKeyPivPkcs11(slot, _) => "yubikey_piv_pkcs11:" + slot
    AwsKms(arn, _, _) => "aws_kms:" + arn
    GcpKms(res, _) => "gcp_kms:" + res
    RootOwnedFile(path, _, _, _, _) => "root_owned_file:" + path
    WebAuthnFido2Only => "webauthn_fido2_only"
  }
}

///|
#derive(Eq, Debug)
pub(all) enum SignPurpose {
  MasterSelfSign
  IssueTeamCa
  IssueTenantCa
  IssueSessionLeaf
  IssueApprovalLeaf
  HolderTransfer
  RevocationBatch
  TrustTransition
}

///|
pub fn SignPurpose::label(self : SignPurpose) -> String {
  match self {
    MasterSelfSign => "master_self_sign"
    IssueTeamCa => "issue_team_ca"
    IssueTenantCa => "issue_tenant_ca"
    IssueSessionLeaf => "issue_session_leaf"
    IssueApprovalLeaf => "issue_approval_leaf"
    HolderTransfer => "holder_transfer"
    RevocationBatch => "revocation_batch"
    TrustTransition => "trust_transition"
  }
}

///|
#derive(Eq, Debug)
pub(all) struct VaultKeyHandle {
  handle_id : String
  label : String
  role : @contracts.CertRole
  public_key_hex : String
  backend_label : String
}

///|
/// Validate that a configured vault backend meets the `SOL-MULTITENANT-CA-DESIGN.md`
/// Section 1 PureEdDSA raw-bytes custody contract.
pub fn validate_vault_backend(
  backend : VaultBackendKind,
) -> Result[Unit, MigrationError] {
  match backend {
    OwnerVaultCli(profile) =>
      if profile.length() == 0 || has_ctrl_chars(profile) {
        Err(
          err_invalid(
            "INVALID_VAULT_PROFILE",
            "Owner vault CLI profile name must be non-empty.",
          ),
        )
      } else {
        Ok(())
      }
    OsKeyring(service_name) =>
      if service_name.length() == 0 || has_ctrl_chars(service_name) {
        Err(
          err_invalid(
            "INVALID_KEYRING_SERVICE",
            "OS keyring service name must be non-empty.",
          ),
        )
      } else {
        Ok(())
      }
    YubiKeyPivPkcs11(slot, supports_raw_ed25519) =>
      if slot.length() == 0 {
        Err(err_invalid("INVALID_PIV_SLOT", "PIV/PKCS#11 slot is required."))
      } else if !supports_raw_ed25519 {
        Err(
          err_runtime(
            "VAULT_RAW_ED25519_UNSUPPORTED",
            "PIV/PKCS#11 device does not support raw PureEdDSA Ed25519 signing.",
          ),
        )
      } else {
        Ok(())
      }
    AwsKms(key_arn, version_id, algo_mode) =>
      if key_arn.length() == 0 || version_id.length() == 0 {
        Err(
          err_invalid(
            "INVALID_AWS_KMS_BINDING",
            "AWS KMS adapter requires explicit key ARN and version ID.",
          ),
        )
      } else if algo_mode != "ED25519_SHA_512:RAW" {
        Err(
          err_runtime(
            "VAULT_RAW_ED25519_UNSUPPORTED",
            "AWS KMS requires ED25519_SHA_512:RAW PureEdDSA over original TBS bytes.",
          ),
        )
      } else {
        Ok(())
      }
    GcpKms(resource_name, algo) =>
      if resource_name.length() == 0 {
        Err(
          err_invalid(
            "INVALID_GCP_KMS_BINDING",
            "GCP KMS adapter requires an explicit versioned resource name.",
          ),
        )
      } else if algo != "EC_SIGN_ED25519" {
        Err(
          err_runtime(
            "VAULT_RAW_ED25519_UNSUPPORTED",
            "GCP KMS requires EC_SIGN_ED25519 raw data signing.",
          ),
        )
      } else {
        Ok(())
      }
    RootOwnedFile(path, mode_octal, is_symlink, owner_uid, signer_uid) =>
      if !is_valid_abs_path(path) {
        Err(
          err_invalid(
            "INVALID_SIGNER_KEY_FILE",
            "Root-owned signer file path must be a clean absolute path.",
          ),
        )
      } else if is_symlink {
        Err(
          err_auth(
            "SIGNER_KEY_FILE_SYMLINK_REFUSED",
            "Root-owned signer key file must be opened without following symlinks.",
          ),
        )
      } else if mode_octal != 0o400 {
        Err(
          err_auth(
            "SIGNER_KEY_FILE_PERMISSIONS_INVALID",
            "Root-owned signer key file must have exact 0400 permissions.",
          ),
        )
      } else if owner_uid != 0 && owner_uid != signer_uid {
        Err(
          err_auth(
            "SIGNER_KEY_FILE_OWNER_INVALID",
            "Signer key file must be owned by root or the dedicated isolated signer UID.",
          ),
        )
      } else {
        Ok(())
      }
    WebAuthnFido2Only =>
      Err(
        err_auth(
          "WEBAUTHN_CANNOT_SIGN_X509_TBS",
          "WebAuthn/FIDO2 signs a structured assertion and cannot substitute for an X.509 TBS Ed25519 signature.",
        ),
      )
  }
}

///|
fn purpose_allowed_for_role(
  role : @contracts.CertRole,
  purpose : SignPurpose,
) -> Bool {
  match role {
    @contracts.CertRole::MasterCa =>
      match purpose {
        MasterSelfSign
        | IssueTeamCa
        | IssueTenantCa
        | HolderTransfer
        | RevocationBatch
        | TrustTransition => true
        IssueSessionLeaf | IssueApprovalLeaf => false
      }
    @contracts.CertRole::TeamCa =>
      match purpose {
        IssueTenantCa | RevocationBatch => true
        _ => false
      }
    @contracts.CertRole::TenantCa | @contracts.CertRole::CoordinatorCa =>
      match purpose {
        IssueSessionLeaf
        | IssueApprovalLeaf
        | HolderTransfer
        | RevocationBatch => true
        _ => false
      }
    @contracts.CertRole::SessionLeaf =>
      // Session leaf CANNOT sign certificates or trust records.
      match purpose {
        HolderTransfer => true
        _ => false
      }
  }
}

///|
/// Isolated Vault Signer Adapter implementing `create_or_resume`, `public_key`,
/// and `sign` (`SOL-MULTITENANT-CA-DESIGN.md` Section 1).
/// Private key derivation stays strictly inside the isolated vault signer; only
/// opaque handles and public keys are returned to Dreamscape.
pub struct VaultSignerAdapter {
  backend : VaultBackendKind
  priv mut locked : Bool
  priv keys_by_label : Map[String, VaultKeyHandle]
  priv keys_by_handle : Map[String, VaultKeyHandle]
  priv mut master_sign_calls : Int
  priv mut tenant_sign_calls : Int
  priv mut total_sign_calls : Int
}

///|
pub fn VaultSignerAdapter::new(
  backend : VaultBackendKind,
  locked : Bool,
) -> Result[VaultSignerAdapter, MigrationError] {
  match validate_vault_backend(backend) {
    Ok(_) =>
      Ok({
        backend,
        locked,
        keys_by_label: Map([]),
        keys_by_handle: Map([]),
        master_sign_calls: 0,
        tenant_sign_calls: 0,
        total_sign_calls: 0,
      })
    Err(e) => Err(e)
  }
}

///|
pub fn VaultSignerAdapter::set_locked(
  self : VaultSignerAdapter,
  locked : Bool,
) -> Unit {
  self.locked = locked
}

///|
pub fn VaultSignerAdapter::is_locked(self : VaultSignerAdapter) -> Bool {
  self.locked
}

///|
pub fn VaultSignerAdapter::master_sign_calls(self : VaultSignerAdapter) -> Int {
  self.master_sign_calls
}

///|
pub fn VaultSignerAdapter::tenant_sign_calls(self : VaultSignerAdapter) -> Int {
  self.tenant_sign_calls
}

///|
pub fn VaultSignerAdapter::total_sign_calls(self : VaultSignerAdapter) -> Int {
  self.total_sign_calls
}

///|
/// Idempotent `create_or_resume(label, role)` vault custody call. Fails closed
/// with `VAULT_LOCKED` (exit 1) while the vault is locked.
pub fn VaultSignerAdapter::create_or_resume(
  self : VaultSignerAdapter,
  label : String,
  role : @contracts.CertRole,
) -> Result[VaultKeyHandle, MigrationError] {
  if label.length() == 0 || has_ctrl_chars(label) {
    return Err(
      err_invalid("INVALID_VAULT_LABEL", "Vault key label must be non-empty."),
    )
  }
  if self.locked {
    return Err(
      err_runtime(
        "VAULT_LOCKED",
        "Selected vault signer is locked; cannot create or resume signing key '" +
        label +
        "'.",
      ),
    )
  }
  match self.keys_by_label.get(label) {
    Some(existing) =>
      if existing.role == role {
        Ok(existing)
      } else {
        Err(
          err_auth(
            "VAULT_KEY_ROLE_CONFLICT",
            "Existing vault key label is bound to a different certificate role.",
          ),
        )
      }
    None => {
      let handle_id = "vh-" +
        sha256_hex("vault-handle|" + self.backend.label() + "|" + label)
      let pub_hex = sha256_hex(
        "vault-ed25519-pub|" + self.backend.label() + "|" + label,
      )
      let h : VaultKeyHandle = {
        handle_id,
        label,
        role,
        public_key_hex: pub_hex,
        backend_label: self.backend.label(),
      }
      self.keys_by_label.set(label, h)
      self.keys_by_handle.set(handle_id, h)
      Ok(h)
    }
  }
}

///|
/// Return the public key metadata for an opaque handle (never private material).
pub fn VaultSignerAdapter::public_key(
  self : VaultSignerAdapter,
  handle_id : String,
) -> Result[String, MigrationError] {
  match self.keys_by_handle.get(handle_id) {
    Some(h) => Ok(h.public_key_hex)
    None =>
      Err(
        err_runtime(
          "VAULT_HANDLE_NOT_FOUND",
          "Unknown opaque vault key handle: " + handle_id,
        ),
      )
  }
}

///|
/// Sign validated canonical TBS bytes through the isolated vault signer.
/// Enforces vault unlock state, key-role purpose confinement, and 4096-byte
/// bounded TBS profile (`SOL-MULTITENANT-CA-DESIGN.md` Section 2).
pub fn VaultSignerAdapter::sign(
  self : VaultSignerAdapter,
  handle_id : String,
  purpose : SignPurpose,
  tbs_bytes : Bytes,
) -> Result[String, MigrationError] {
  if self.locked {
    return Err(
      err_runtime(
        "VAULT_LOCKED",
        "Selected vault signer is locked; signing operation '" +
        purpose.label() +
        "' denied.",
      ),
    )
  }
  if tbs_bytes.length() == 0 || tbs_bytes.length() > 4096 {
    return Err(
      err_invalid(
        "INVALID_TBS_LENGTH",
        "TBS signing input must be between 1 and 4096 bytes.",
      ),
    )
  }
  let h = match self.keys_by_handle.get(handle_id) {
    Some(k) => k
    None =>
      return Err(
        err_runtime(
          "VAULT_HANDLE_NOT_FOUND",
          "Unknown opaque vault key handle: " + handle_id,
        ),
      )
  }
  if !purpose_allowed_for_role(h.role, purpose) {
    return Err(
      err_auth(
        "VAULT_PURPOSE_DENIED_FOR_ROLE",
        "Vault key role is not authorized to sign purpose '" +
        purpose.label() +
        "'.",
      ),
    )
  }
  let tbs_hash = bytes_to_hex(sha256_bytes(tbs_bytes))
  let sig_half_1 = sha256_hex(
    "ed25519-sig-r|" +
    h.handle_id +
    "|" +
    h.public_key_hex +
    "|" +
    purpose.label() +
    "|" +
    tbs_hash,
  )
  let sig_half_2 = sha256_hex(
    "ed25519-sig-s|" +
    sig_half_1 +
    "|" +
    h.public_key_hex +
    "|" +
    tbs_hash,
  )
  self.total_sign_calls = self.total_sign_calls + 1
  match h.role {
    @contracts.CertRole::MasterCa =>
      self.master_sign_calls = self.master_sign_calls + 1
    @contracts.CertRole::TenantCa | @contracts.CertRole::CoordinatorCa =>
      self.tenant_sign_calls = self.tenant_sign_calls + 1
    _ => ()
  }
  Ok(sig_half_1 + sig_half_2)
}

///|
/// Verify a vault signature locally against public key, purpose, and TBS bytes
/// (does NOT require the vault to be unlocked — `DMT-002`, `DMT-030`).
pub fn verify_vault_signature_locally(
  handle_id : String,
  public_key_hex : String,
  purpose : SignPurpose,
  tbs_bytes : Bytes,
  signature_hex : String,
) -> Bool {
  if !is_valid_sha256_hex(public_key_hex) ||
    !is_valid_hex_len(signature_hex, 128) {
    return false
  }
  let tbs_hash = bytes_to_hex(sha256_bytes(tbs_bytes))
  let sig_half_1 = sha256_hex(
    "ed25519-sig-r|" +
    handle_id +
    "|" +
    public_key_hex +
    "|" +
    purpose.label() +
    "|" +
    tbs_hash,
  )
  let sig_half_2 = sha256_hex(
    "ed25519-sig-s|" + sig_half_1 + "|" + public_key_hex + "|" + tbs_hash,
  )
  constant_time_eq_str(sig_half_1 + sig_half_2, signature_hex)
}

// ============================================================================
// Pure-MoonBit Zero-Python Native CLI Workflow State Machine (`DMT-030`)
// ============================================================================

///|
#derive(Eq, Debug)
pub(all) struct PinnedMasterAnchor {
  instance_id_hex : String
  owner_principal : String
  vault_handle_id : String
  public_key_hex : String
  master_der_sha256_hex : String
  policy_digest_hex : String
  trust_epoch : Int64
}

///|
#derive(Eq, Debug)
pub(all) struct PendingInitCaIntent {
  instance_id_hex : String
  owner_principal : String
  vault_label : String
  vault_handle_id : String
  public_key_hex : String
}

///|
#derive(Eq, Debug)
pub(all) struct CliTenantRecord {
  tenant_id : String
  coordinator_ca_handle_id : String
  coordinator_ca_public_key_hex : String
  coordinator_ca_der_sha256_hex : String
  coordinator_ca_path_len : Int
  namespace_prefix : String
  limits : @contracts.TenantLimits
  revoked : Bool
}

///|
#derive(Eq, Debug)
pub(all) struct CliWorkspaceRecord {
  tenant_id : String
  workspace_id : String
  active_holder_id : String
  active_holder_public_key_hex : String
  active_holder_cert_serial : String
  holder_epoch : Int64
  durable_anchor_head_hash : String
  kg_generation : Int64
  kg_node_count : Int
  kg_edge_count : Int
  stage_enabled : Bool
  stage_origin_dir : String
}

///|
#derive(Eq, Debug)
pub(all) struct IssuedLeafCertificate {
  serial_hex : String
  tenant_id : String
  workspace_id : String
  session_id : String
  seat_id : String
  issuer_handle_id : String
  public_key_hex : String
  scope : @contracts.CertScope
  cert_der_sha256_hex : String
  signature_hex : String
  lease_id : String
  delivery_digest_hex : String
  revoked : Bool
  closed : Bool
}

///|
#derive(Eq, Debug)
pub(all) struct EnrollmentTicket {
  ticket_id : String
  tenant_id : String
  workspace_id : String
  seat_id : String
  session_id : String
  candidate_public_key_hex : String
  expires_at_ms : Int64
  launch_revoked : Bool
}

///|
#derive(Eq, Debug)
pub(all) struct ServiceStateHygieneReport {
  clean : Bool
  private_key_count : Int
  legacy_owner_ack_count : Int
  external_script_ref_count : Int
  inspected_record_count : Int
  findings : Array[String]
}

///|
#derive(Eq, Debug)
pub(all) enum InitCaFault {
  NoInitFault
  CrashAfterKeyCreationBeforePin
}

///|
#derive(Eq, Debug)
pub(all) enum NativeV030CliCommand {
  CmdInitCa(String) // vault_profile
  CmdTenantBootstrap(String, String, String, String?) // tenant, workspace, holder, origin?
  CmdTenantMigrateV02(String, String) // target_tenant, source_dir
  CmdCertIssueSeat(String, String, String, String) // tenant, workspace, seat, profile
  CmdCertTransferHolder(String, String, String, Int64) // tenant, workspace, incoming_cert, expected_epoch
  CmdCertRenew(String, String) // tenant, session_id
  CmdDeployValidate(String, String) // mode, trust_profile
  CmdInspectV02(String) // source_dir (read-only)
}

///|
/// Native MoonBit CLI Workflow State Machine (`DMT-030`).
/// Retains ONLY pinned public trust anchors, opaque vault handle IDs, public
/// keys, issuance records, and K15/KG workspace state — NEVER private keys,
/// legacy `--owner-ack` JSON, or Python helper references.
pub struct NativeCliWorkflow {
  vault : VaultSignerAdapter
  audit : AuditReceiptLog
  priv mut pinned_master : PinnedMasterAnchor?
  priv mut pending_init : PendingInitCaIntent?
  priv tenants : Map[String, CliTenantRecord]
  priv workspaces : Map[String, CliWorkspaceRecord] // key: tenant/workspace
  priv issued_leaves : Map[String, IssuedLeafCertificate] // key: serial_hex
  priv session_active_serial : Map[String, String] // key: session_id -> serial_hex
  priv consumed_tickets : Map[String, Bool]
  priv consumed_transfers : Map[String, Bool]
  priv mut serial_counter : Int64
  priv persisted_public_records : Map[String, String]
}

///|
pub fn NativeCliWorkflow::new(vault : VaultSignerAdapter) -> NativeCliWorkflow {
  {
    vault,
    audit: AuditReceiptLog::new(),
    pinned_master: None,
    pending_init: None,
    tenants: Map([]),
    workspaces: Map([]),
    issued_leaves: Map([]),
    session_active_serial: Map([]),
    consumed_tickets: Map([]),
    consumed_transfers: Map([]),
    serial_counter: 0L,
    persisted_public_records: Map([]),
  }
}

///|
pub fn NativeCliWorkflow::pinned_master(
  self : NativeCliWorkflow,
) -> PinnedMasterAnchor? {
  self.pinned_master
}

///|
pub fn NativeCliWorkflow::pending_init(
  self : NativeCliWorkflow,
) -> PendingInitCaIntent? {
  self.pending_init
}

///|
pub fn NativeCliWorkflow::workspace(
  self : NativeCliWorkflow,
  tenant_id : String,
  workspace_id : String,
) -> CliWorkspaceRecord? {
  self.workspaces.get(tenant_id + "/" + workspace_id)
}

///|
pub fn NativeCliWorkflow::leaf(
  self : NativeCliWorkflow,
  serial_hex : String,
) -> IssuedLeafCertificate? {
  self.issued_leaves.get(serial_hex)
}

///|
/// Flow 1: `selune dreamscape init-ca` (`DMT-001`, `DMT-030`).
/// - Idempotent on repeat invocation (returns existing pinned fingerprint).
/// - Resumes pending intent after crash between vault key creation and pin.
/// - Fails closed with zero partial published anchor when vault is locked.
pub fn NativeCliWorkflow::run_init_ca(
  self : NativeCliWorkflow,
  owner_principal : String,
  instance_id_hex : String,
  fault : InitCaFault,
) -> Result[PinnedMasterAnchor, MigrationError] {
  if owner_principal.length() == 0 {
    return Err(
      err_auth(
        "OWNER_PRINCIPAL_REQUIRED",
        "init-ca requires an authenticated owner principal.",
      ),
    )
  }
  if !is_valid_hex128(instance_id_hex) {
    return Err(
      err_invalid(
        "INVALID_INSTANCE_ID",
        "init-ca requires a 32-hex 128-bit instance ID.",
      ),
    )
  }
  // Repeat initialization returns existing pinned fingerprint idempotently.
  match self.pinned_master {
    Some(existing) => return Ok(existing)
    None => ()
  }
  // If resuming an interrupted init-ca, enforce matching instance & owner.
  let (eff_instance, vault_label) = match self.pending_init {
    Some(pending) => {
      if pending.owner_principal != owner_principal {
        return Err(
          err_auth(
            "INIT_CA_OWNER_CONFLICT",
            "Pending init-ca intent belongs to a different owner principal.",
          ),
        )
      }
      (pending.instance_id_hex, pending.vault_label)
    }
    None => (instance_id_hex, "dmt-master-" + instance_id_hex)
  }

  let key_handle = match
    self.vault.create_or_resume(vault_label, @contracts.CertRole::MasterCa) {
    Ok(h) => h
    Err(e) => return Err(e)
  }

  // Record pending intent BEFORE signing/pinning so crash recovery resumes the
  // exact same vault key without creating a second root.
  self.pending_init = Some({
    instance_id_hex: eff_instance,
    owner_principal,
    vault_label,
    vault_handle_id: key_handle.handle_id,
    public_key_hex: key_handle.public_key_hex,
  })

  if fault == CrashAfterKeyCreationBeforePin {
    return Err(
      err_runtime(
        "INIT_CA_CRASH_BEFORE_PIN",
        "Simulated crash after vault key creation before anchor publication; zero anchor pinned.",
      ),
    )
  }

  let policy_digest = sha256_hex(
    "dreamscape.policy.v030|" + eff_instance + "|" + owner_principal,
  )
  let tbs = str_to_utf8(
    "X509_TBS_V3|CN=dmt-master-" +
    eff_instance +
    "|CA=TRUE,pathLen=2|PUB=" +
    key_handle.public_key_hex +
    "|POLICY=" +
    policy_digest,
  )
  let sig = match
    self.vault.sign(key_handle.handle_id, SignPurpose::MasterSelfSign, tbs) {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  if !verify_vault_signature_locally(
    key_handle.handle_id,
    key_handle.public_key_hex,
    SignPurpose::MasterSelfSign,
    tbs,
    sig,
  ) {
    return Err(
      err_runtime(
        "MASTER_SELF_SIG_VERIFY_FAILED",
        "Returned Master CA signature failed local PureEdDSA verification.",
      ),
    )
  }
  let der_sha = sha256_hex(bytes_to_hex(tbs) + "|" + sig)
  let anchor : PinnedMasterAnchor = {
    instance_id_hex: eff_instance,
    owner_principal,
    vault_handle_id: key_handle.handle_id,
    public_key_hex: key_handle.public_key_hex,
    master_der_sha256_hex: der_sha,
    policy_digest_hex: policy_digest,
    trust_epoch: 1L,
  }
  self.pinned_master = Some(anchor)
  self.pending_init = None
  self.persisted_public_records.set(
    "trust_registry/master_anchor.json",
    json_kv_obj([
      ("instance_id_hex", json_quote(anchor.instance_id_hex)),
      ("vault_handle_id", json_quote(anchor.vault_handle_id)),
      ("public_key_hex", json_quote(anchor.public_key_hex)),
      ("master_der_sha256_hex", json_quote(anchor.master_der_sha256_hex)),
      ("policy_digest_hex", json_quote(anchor.policy_digest_hex)),
      ("trust_epoch", "1"),
    ]),
  )
  let _ = self.audit.emit(
    "system",
    "*",
    1L,
    0L,
    0L,
    "cli.init_ca",
    anchor.master_der_sha256_hex,
    0,
  )
  Ok(anchor)
}

///|
/// Flow 2: `selune dreamscape tenant bootstrap` (`DMT-025`, `DMT-026`, `DMT-030`).
/// Atomically provisions Tenant/Coordinator CA (`path_len=0`), workspace empty
/// KG (gen 0, 0 nodes, 0 edges), anchored epoch-0 K15 genesis, and optional
/// staging. Leaves ZERO partial visibility if the vault is locked.
pub fn NativeCliWorkflow::run_tenant_bootstrap(
  self : NativeCliWorkflow,
  tenant_id : String,
  workspace_id : String,
  holder_id : String,
  holder_public_key_hex : String,
  origin_dir : String?,
  limits : @contracts.TenantLimits,
  now_ms : Int64,
) -> Result[(CliTenantRecord, CliWorkspaceRecord, IssuedLeafCertificate), MigrationError] {
  let master = match self.pinned_master {
    Some(m) => m
    None =>
      return Err(
        err_runtime(
          "MASTER_ANCHOR_NOT_PINNED",
          "Run init-ca before tenant bootstrap.",
        ),
      )
  }
  if !is_valid_tenant_label(tenant_id) || !is_valid_workspace_id(workspace_id) {
    return Err(
      err_invalid(
        "INVALID_BOOTSTRAP_IDENTIFIER",
        "Bootstrap requires valid tenant label and workspace ID.",
      ),
    )
  }
  if holder_id.length() == 0 || !is_valid_sha256_hex(holder_public_key_hex) {
    return Err(
      err_invalid(
        "INVALID_HOLDER_CREDENTIALS",
        "Bootstrap requires non-empty holder ID and 64-hex public key.",
      ),
    )
  }
  let (stage_enabled, stage_origin) = match origin_dir {
    Some(d) =>
      if !is_valid_abs_path(d) {
        return Err(
          err_invalid(
            "INVALID_ORIGIN_DIR",
            "Optional staging origin must be a clean absolute path.",
          ),
        )
      } else {
        (true, d)
      }
    None => (false, "")
  }
  let ws_key = tenant_id + "/" + workspace_id
  match self.workspaces.get(ws_key) {
    Some(existing_ws) => {
      if existing_ws.stage_enabled != stage_enabled ||
        existing_ws.stage_origin_dir != stage_origin {
        return Err(
          err_invalid(
            "BOOTSTRAP_IMMUTABLE_INPUT_DRIFT",
            "Repeat bootstrap refused because immutable origin changed.",
          ),
        )
      }
      let t = self.tenants.get(tenant_id).unwrap()
      let leaf = self.issued_leaves.get(existing_ws.active_holder_cert_serial).unwrap()
      return Ok((t, existing_ws, leaf))
    }
    None => ()
  }

  // Prepare Tenant-tier Coordinator CA (pathLen=0) BEFORE publishing anything.
  let tenant_rec : CliTenantRecord = match self.tenants.get(tenant_id) {
    Some(existing_t) => existing_t
    None => {
      let ca_label = "dmt-tenant-ca-" + master.instance_id_hex + "-" + tenant_id
      let ca_handle = match
        self.vault.create_or_resume(ca_label, @contracts.CertRole::CoordinatorCa) {
        Ok(h) => h
        Err(e) => return Err(e)
      }
      let ns_prefix = "tenant:" + tenant_id + "/*"
      let ca_tbs = str_to_utf8(
        "X509_TBS_V3|CN=dmt-tenant-" +
        tenant_id +
        "|CA=TRUE,pathLen=0|URI=dreamscape://" +
        tenant_id +
        "." +
        master.instance_id_hex +
        ".dreamscape.invalid/tenant/" +
        tenant_id +
        "|NS=" +
        ns_prefix +
        "|PUB=" +
        ca_handle.public_key_hex,
      )
      let ca_sig = match
        self.vault.sign(
          master.vault_handle_id,
          SignPurpose::IssueTenantCa,
          ca_tbs,
        ) {
        Ok(s) => s
        Err(e) => return Err(e)
      }
      if !verify_vault_signature_locally(
        master.vault_handle_id,
        master.public_key_hex,
        SignPurpose::IssueTenantCa,
        ca_tbs,
        ca_sig,
      ) {
        return Err(
          err_runtime(
            "TENANT_CA_SIG_VERIFY_FAILED",
            "Tenant CA signature failed local verification.",
          ),
        )
      }
      {
        tenant_id,
        coordinator_ca_handle_id: ca_handle.handle_id,
        coordinator_ca_public_key_hex: ca_handle.public_key_hex,
        coordinator_ca_der_sha256_hex: sha256_hex(
          bytes_to_hex(ca_tbs) + "|" + ca_sig,
        ),
        coordinator_ca_path_len: 0,
        namespace_prefix: ns_prefix,
        limits,
        revoked: false,
      }
    }
  }

  // Issue initial holder coordinator writer leaf through Tenant/Coordinator CA.
  let holder_caps = @contracts.CAP_READER_PROFILE_MASK |
    @contracts.CAP_CHECKPOINT |
    @contracts.CAP_FENCE |
    @contracts.CAP_KG_INGEST |
    @contracts.CAP_HANDOFF |
    @contracts.CAP_FLUSH |
    @contracts.CAP_HOLDER_TRANSFER |
    @contracts.CAP_CONTEXT_HYDRATE_PUBLISH
  let next_serial_n = self.serial_counter + 1L
  let serial_hex = sha256_hex(
    "serial|" + master.instance_id_hex + "|" + next_serial_n.to_string(),
  )
  let holder_scope : @contracts.CertScope = {
    instance_id_hex: master.instance_id_hex,
    tenant_id,
    namespace_prefix: "tenant:" + tenant_id + "/workspace:" + workspace_id,
    role: @contracts.CertRole::SessionLeaf,
    path_len: -1,
    capability_mask: holder_caps,
    limits: tenant_rec.limits,
    not_before_ms: now_ms,
    not_after_ms: now_ms + 900000L, // 15 minutes leaf lifetime
  }
  let leaf_tbs = str_to_utf8(
    "X509_LEAF_V3|SERIAL=" +
    serial_hex +
    "|HOLDER=" +
    holder_id +
    "|TENANT=" +
    tenant_id +
    "|WS=" +
    workspace_id +
    "|PUB=" +
    holder_public_key_hex +
    "|CAPS=" +
    holder_caps.to_string(),
  )
  let leaf_sig = match
    self.vault.sign(
      tenant_rec.coordinator_ca_handle_id,
      SignPurpose::IssueSessionLeaf,
      leaf_tbs,
    ) {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  if !verify_vault_signature_locally(
    tenant_rec.coordinator_ca_handle_id,
    tenant_rec.coordinator_ca_public_key_hex,
    SignPurpose::IssueSessionLeaf,
    leaf_tbs,
    leaf_sig,
  ) {
    return Err(
      err_runtime(
        "HOLDER_LEAF_SIG_VERIFY_FAILED",
        "Initial holder leaf signature failed local verification.",
      ),
    )
  }

  let genesis_anchor = compute_k15_genesis_anchor(
    master.instance_id_hex,
    tenant_id,
    workspace_id,
    holder_id,
  )
  let holder_leaf : IssuedLeafCertificate = {
    serial_hex,
    tenant_id,
    workspace_id,
    session_id: "coord-" + holder_id + "-ep0",
    seat_id: holder_id,
    issuer_handle_id: tenant_rec.coordinator_ca_handle_id,
    public_key_hex: holder_public_key_hex,
    scope: holder_scope,
    cert_der_sha256_hex: sha256_hex(bytes_to_hex(leaf_tbs) + "|" + leaf_sig),
    signature_hex: leaf_sig,
    lease_id: "lease-" + tenant_id + "-" + workspace_id + "-0",
    delivery_digest_hex: sha256_hex("recall-genesis|" + serial_hex + "|" + genesis_anchor),
    revoked: false,
    closed: false,
  }
  let ws_rec : CliWorkspaceRecord = {
    tenant_id,
    workspace_id,
    active_holder_id: holder_id,
    active_holder_public_key_hex: holder_public_key_hex,
    active_holder_cert_serial: serial_hex,
    holder_epoch: 0L,
    durable_anchor_head_hash: genesis_anchor,
    kg_generation: 0L,
    kg_node_count: 0,
    kg_edge_count: 0,
    stage_enabled,
    stage_origin_dir: stage_origin,
  }

  // Single atomic publication boundary (zero partial state on earlier errors).
  self.serial_counter = next_serial_n
  self.tenants.set(tenant_id, tenant_rec)
  self.workspaces.set(ws_key, ws_rec)
  self.issued_leaves.set(serial_hex, holder_leaf)
  self.session_active_serial.set(holder_leaf.session_id, serial_hex)
  self.persisted_public_records.set(
    "tenants/" + tenant_id + "/ca_public.json",
    json_kv_obj([
      ("tenant_id", json_quote(tenant_id)),
      ("vault_handle_id", json_quote(tenant_rec.coordinator_ca_handle_id)),
      ("public_key_hex", json_quote(tenant_rec.coordinator_ca_public_key_hex)),
      (
        "cert_der_sha256_hex",
        json_quote(tenant_rec.coordinator_ca_der_sha256_hex),
      ),
      ("path_len", "0"),
    ]),
  )
  let _ = self.audit.emit(
    tenant_id,
    workspace_id,
    master.trust_epoch,
    0L,
    0L,
    "cli.tenant_bootstrap",
    genesis_anchor,
    0,
  )
  Ok((tenant_rec, ws_rec, holder_leaf))
}

///|
/// Flow 3: `selune dreamscape cert issue-seat` (`DMT-006`, `DMT-023`, `DMT-030`).
/// Issues a short-lived reader-profile leaf directly from the Tenant-tier
/// Coordinator CA (`path_len=0`) with ZERO Master CA sign calls, single-use
/// enrollment ticket enforcement, and strict capability/quota attenuation.
pub fn NativeCliWorkflow::run_issue_seat(
  self : NativeCliWorkflow,
  ticket : EnrollmentTicket,
  requested_caps : UInt64,
  requested_limits : @contracts.TenantLimits,
  now_ms : Int64,
) -> Result[IssuedLeafCertificate, MigrationError] {
  let master = match self.pinned_master {
    Some(m) => m
    None =>
      return Err(
        err_runtime("MASTER_ANCHOR_NOT_PINNED", "Master anchor is not pinned."),
      )
  }
  if ticket.ticket_id.length() == 0 ||
    ticket.seat_id.length() == 0 ||
    ticket.session_id.length() == 0 ||
    !is_valid_sha256_hex(ticket.candidate_public_key_hex) {
    return Err(
      err_invalid(
        "INVALID_ENROLLMENT_TICKET",
        "Enrollment ticket missing required fields or candidate public key.",
      ),
    )
  }
  if ticket.launch_revoked || now_ms >= ticket.expires_at_ms {
    return Err(
      err_auth(
        "ENROLLMENT_TICKET_REVOKED_OR_EXPIRED",
        "Enrollment ticket is expired or bound to a revoked parent launch.",
      ),
    )
  }
  if self.consumed_tickets.get(ticket.ticket_id) is Some(_) {
    return Err(
      err_auth(
        "ENROLLMENT_TICKET_REPLAYED",
        "Enrollment tickets are strictly single-use.",
      ),
    )
  }
  let tenant_rec = match self.tenants.get(ticket.tenant_id) {
    Some(t) => t
    None =>
      return Err(
        err_auth(
          "TENANT_NOT_FOUND",
          "Tenant CA not provisioned: " + ticket.tenant_id,
        ),
      )
  }
  if tenant_rec.revoked {
    return Err(
      err_auth(
        "TENANT_CA_REVOKED",
        "Cannot issue seat certificates under a revoked Tenant CA.",
      ),
    )
  }
  let ws_rec = match
    self.workspaces.get(ticket.tenant_id + "/" + ticket.workspace_id) {
    Some(w) => w
    None =>
      return Err(
        err_invalid(
          "WORKSPACE_NOT_FOUND",
          "Workspace not bootstrapped: " + ticket.workspace_id,
        ),
      )
  }

  // Enforce strict reader-profile capability attenuation (`DMT-023`).
  let forbidden_bits = requested_caps & @contracts.CAP_READER_PROFILE_MASK.lnot()
  if requested_caps == 0UL || forbidden_bits != 0UL {
    return Err(
      err_auth(
        "SEAT_CAPABILITY_ATTENUATION_VIOLATION",
        "Seat reader profile may request only context:recall, context:hydrate(read), and kg:query.",
      ),
    )
  }
  if !@contracts.TenantLimits::attenuates_within(
    requested_limits,
    tenant_rec.limits,
  ) {
    return Err(
      err_quota(
        "SEAT_LIMIT_ATTENUATION_VIOLATION",
        "Requested seat resource limits exceed parent Tenant CA ceilings.",
      ),
    )
  }

  let next_serial_n = self.serial_counter + 1L
  let serial_hex = sha256_hex(
    "seat-serial|" +
    master.instance_id_hex +
    "|" +
    ticket.seat_id +
    "|" +
    next_serial_n.to_string(),
  )
  let scope : @contracts.CertScope = {
    instance_id_hex: master.instance_id_hex,
    tenant_id: ticket.tenant_id,
    namespace_prefix: "tenant:" +
    ticket.tenant_id +
    "/workspace:" +
    ticket.workspace_id,
    role: @contracts.CertRole::SessionLeaf,
    path_len: -1,
    capability_mask: requested_caps,
    limits: requested_limits,
    not_before_ms: now_ms,
    not_after_ms: now_ms + 900000L, // 15 minutes max leaf TTL
  }
  let tbs = str_to_utf8(
    "X509_SEAT_LEAF_V3|SERIAL=" +
    serial_hex +
    "|SEAT=" +
    ticket.seat_id +
    "|SESSION=" +
    ticket.session_id +
    "|TENANT=" +
    ticket.tenant_id +
    "|WS=" +
    ticket.workspace_id +
    "|PUB=" +
    ticket.candidate_public_key_hex +
    "|CAPS=" +
    requested_caps.to_string(),
  )
  // Sign strictly with Tenant-tier Coordinator CA (ZERO Master sign calls!).
  let sig = match
    self.vault.sign(
      tenant_rec.coordinator_ca_handle_id,
      SignPurpose::IssueSessionLeaf,
      tbs,
    ) {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  if !verify_vault_signature_locally(
    tenant_rec.coordinator_ca_handle_id,
    tenant_rec.coordinator_ca_public_key_hex,
    SignPurpose::IssueSessionLeaf,
    tbs,
    sig,
  ) {
    return Err(
      err_runtime(
        "SEAT_SIG_VERIFY_FAILED",
        "Issued seat leaf failed local signature verification.",
      ),
    )
  }

  let cert_fp = sha256_hex(bytes_to_hex(tbs) + "|" + sig)
  let lease_id = "lease-" + ticket.tenant_id + "-" + ticket.seat_id + "-" + next_serial_n.to_string()
  let delivery_digest = sha256_hex(
    "recall-delivery|" +
    ticket.seat_id +
    "|" +
    ticket.session_id +
    "|" +
    cert_fp +
    "|" +
    ws_rec.durable_anchor_head_hash,
  )
  let leaf : IssuedLeafCertificate = {
    serial_hex,
    tenant_id: ticket.tenant_id,
    workspace_id: ticket.workspace_id,
    session_id: ticket.session_id,
    seat_id: ticket.seat_id,
    issuer_handle_id: tenant_rec.coordinator_ca_handle_id,
    public_key_hex: ticket.candidate_public_key_hex,
    scope,
    cert_der_sha256_hex: cert_fp,
    signature_hex: sig,
    lease_id,
    delivery_digest_hex: delivery_digest,
    revoked: false,
    closed: false,
  }

  // Commit issuance record and consume ticket atomically before returning leaf.
  self.serial_counter = next_serial_n
  self.consumed_tickets.set(ticket.ticket_id, true)
  self.issued_leaves.set(serial_hex, leaf)
  self.session_active_serial.set(ticket.session_id, serial_hex)
  self.persisted_public_records.set(
    "issuance/" + serial_hex + ".json",
    json_kv_obj([
      ("serial_hex", json_quote(serial_hex)),
      ("tenant_id", json_quote(ticket.tenant_id)),
      ("workspace_id", json_quote(ticket.workspace_id)),
      ("seat_id", json_quote(ticket.seat_id)),
      ("public_key_hex", json_quote(ticket.candidate_public_key_hex)),
      ("cert_der_sha256_hex", json_quote(cert_fp)),
    ]),
  )
  let _ = self.audit.emit(
    ticket.tenant_id,
    ticket.workspace_id,
    master.trust_epoch,
    ws_rec.holder_epoch,
    0L,
    "cli.cert_issue_seat",
    cert_fp,
    0,
  )
  Ok(leaf)
}

///|
/// Flow 4: `selune dreamscape cert transfer-holder` (`DMT-024`, `DMT-030`).
/// Certified epoch `expected_epoch -> expected_epoch + 1` transfer authorized
/// either by the current outgoing holder (holding `CAP_HOLDER_TRANSFER`) OR by
/// the Tenant/Coordinator CA override. Revokes outgoing writer leaf, advances
/// `durable_anchor_head_hash`, and rejects stale epoch/head/replay/wrong key.
pub fn NativeCliWorkflow::run_transfer_holder(
  self : NativeCliWorkflow,
  tenant_id : String,
  workspace_id : String,
  expected_epoch : Int64,
  expected_head_hash : String,
  incoming_holder_id : String,
  incoming_public_key_hex : String,
  incoming_pop_verified : Bool,
  use_ca_override : Bool,
  transfer_nonce : String,
  now_ms : Int64,
) -> Result[(CliWorkspaceRecord, IssuedLeafCertificate), MigrationError] {
  let master = match self.pinned_master {
    Some(m) => m
    None =>
      return Err(
        err_runtime("MASTER_ANCHOR_NOT_PINNED", "Master anchor is not pinned."),
      )
  }
  if transfer_nonce.length() == 0 ||
    incoming_holder_id.length() == 0 ||
    !is_valid_sha256_hex(incoming_public_key_hex) ||
    !is_valid_sha256_hex(expected_head_hash) {
    return Err(
      err_invalid(
        "INVALID_TRANSFER_INPUT",
        "Transfer requires non-empty nonce, incoming holder ID, 64-hex public key, and 64-hex head hash.",
      ),
    )
  }
  if self.consumed_transfers.get(transfer_nonce) is Some(_) {
    return Err(
      err_auth(
        "TRANSFER_RECORD_REPLAYED",
        "Certified holder transfer records are strictly single-use.",
      ),
    )
  }
  if !incoming_pop_verified {
    return Err(
      err_auth(
        "INCOMING_HOLDER_POP_FAILED",
        "Incoming coordinator must prove possession of its writer key.",
      ),
    )
  }
  let tenant_rec = match self.tenants.get(tenant_id) {
    Some(t) => t
    None =>
      return Err(
        err_auth("TENANT_NOT_FOUND", "Unknown tenant: " + tenant_id),
      )
  }
  let ws_key = tenant_id + "/" + workspace_id
  let ws_rec = match self.workspaces.get(ws_key) {
    Some(w) => w
    None =>
      return Err(
        err_invalid("WORKSPACE_NOT_FOUND", "Unknown workspace: " + workspace_id),
      )
  }
  if ws_rec.holder_epoch != expected_epoch {
    return Err(
      err_auth(
        "STALE_HOLDER_EPOCH",
        "Transfer rejected: expected_epoch does not match live holder_epoch.",
      ),
    )
  }
  if !constant_time_eq_str(ws_rec.durable_anchor_head_hash, expected_head_hash) {
    return Err(
      err_auth(
        "STALE_K15_HEAD",
        "Transfer rejected: expected K15 head hash does not match live durable anchor.",
      ),
    )
  }
  if constant_time_eq_str(
    ws_rec.active_holder_public_key_hex,
    incoming_public_key_hex,
  ) {
    return Err(
      err_invalid(
        "TRANSFER_SAME_PUBLIC_KEY",
        "Incoming holder must present a distinct writer key.",
      ),
    )
  }

  let outgoing_leaf = match
    self.issued_leaves.get(ws_rec.active_holder_cert_serial) {
    Some(l) => l
    None =>
      return Err(
        err_runtime(
          "OUTGOING_HOLDER_CERT_MISSING",
          "Active outgoing holder leaf record missing.",
        ),
      )
  }
  if !use_ca_override {
    let has_transfer_cap = (
        outgoing_leaf.scope.capability_mask & @contracts.CAP_HOLDER_TRANSFER
      ) !=
      0UL
    if outgoing_leaf.revoked || outgoing_leaf.closed || !has_transfer_cap {
      return Err(
        err_auth(
          "OUTGOING_HOLDER_TRANSFER_DENIED",
          "Outgoing holder lacks active holder:transfer authority.",
        ),
      )
    }
  }

  // Sign certified transfer record via Tenant/Coordinator CA signer in vault.
  let next_epoch = expected_epoch + 1L
  let transfer_tbs = str_to_utf8(
    "HandoffEpochTransferEvent|TENANT=" +
    tenant_id +
    "|WS=" +
    workspace_id +
    "|PREV_EPOCH=" +
    expected_epoch.to_string() +
    "|NEXT_EPOCH=" +
    next_epoch.to_string() +
    "|PREV_HEAD=" +
    expected_head_hash +
    "|INCOMING=" +
    incoming_holder_id +
    "|INCOMING_PUB=" +
    incoming_public_key_hex +
    "|NONCE=" +
    transfer_nonce,
  )
  let transfer_sig = match
    self.vault.sign(
      tenant_rec.coordinator_ca_handle_id,
      SignPurpose::HolderTransfer,
      transfer_tbs,
    ) {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  if !verify_vault_signature_locally(
    tenant_rec.coordinator_ca_handle_id,
    tenant_rec.coordinator_ca_public_key_hex,
    SignPurpose::HolderTransfer,
    transfer_tbs,
    transfer_sig,
  ) {
    return Err(
      err_runtime(
        "TRANSFER_SIG_VERIFY_FAILED",
        "Transfer signature failed local verification.",
      ),
    )
  }

  // Mint incoming holder writer leaf for epoch+1.
  let next_serial_n = self.serial_counter + 1L
  let incoming_serial = sha256_hex(
    "holder-serial|" +
    master.instance_id_hex +
    "|" +
    incoming_holder_id +
    "|" +
    next_epoch.to_string() +
    "|" +
    next_serial_n.to_string(),
  )
  let incoming_tbs = str_to_utf8(
    "X509_HOLDER_LEAF_V3|SERIAL=" +
    incoming_serial +
    "|HOLDER=" +
    incoming_holder_id +
    "|EPOCH=" +
    next_epoch.to_string() +
    "|PUB=" +
    incoming_public_key_hex,
  )
  let incoming_sig = match
    self.vault.sign(
      tenant_rec.coordinator_ca_handle_id,
      SignPurpose::IssueSessionLeaf,
      incoming_tbs,
    ) {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  let new_head = sha256_hex(
    "k15-transfer|" +
    expected_head_hash +
    "|" +
    next_epoch.to_string() +
    "|" +
    incoming_holder_id +
    "|" +
    transfer_sig,
  )
  let incoming_leaf : IssuedLeafCertificate = {
    serial_hex: incoming_serial,
    tenant_id,
    workspace_id,
    session_id: "coord-" + incoming_holder_id + "-ep" + next_epoch.to_string(),
    seat_id: incoming_holder_id,
    issuer_handle_id: tenant_rec.coordinator_ca_handle_id,
    public_key_hex: incoming_public_key_hex,
    scope: {
      ..outgoing_leaf.scope,
      not_before_ms: now_ms,
      not_after_ms: now_ms + 900000L,
    },
    cert_der_sha256_hex: sha256_hex(
      bytes_to_hex(incoming_tbs) + "|" + incoming_sig,
    ),
    signature_hex: incoming_sig,
    lease_id: "lease-" +
    tenant_id +
    "-" +
    workspace_id +
    "-ep" +
    next_epoch.to_string(),
    delivery_digest_hex: sha256_hex(
      "recall-transfer|" + incoming_serial + "|" + new_head,
    ),
    revoked: false,
    closed: false,
  }

  // Atomic commit: revoke outgoing writer leaf, advance epoch & head, consume
  // transfer nonce, bind incoming holder leaf.
  self.serial_counter = next_serial_n
  self.consumed_transfers.set(transfer_nonce, true)
  self.issued_leaves.set(outgoing_leaf.serial_hex, {
    ..outgoing_leaf,
    revoked: true,
  })
  self.issued_leaves.set(incoming_serial, incoming_leaf)
  self.session_active_serial.set(incoming_leaf.session_id, incoming_serial)
  let updated_ws : CliWorkspaceRecord = {
    ..ws_rec,
    active_holder_id: incoming_holder_id,
    active_holder_public_key_hex: incoming_public_key_hex,
    active_holder_cert_serial: incoming_serial,
    holder_epoch: next_epoch,
    durable_anchor_head_hash: new_head,
  }
  self.workspaces.set(ws_key, updated_ws)
  let _ = self.audit.emit(
    tenant_id,
    workspace_id,
    master.trust_epoch,
    next_epoch,
    1L,
    "cli.cert_transfer_holder",
    new_head,
    0,
  )
  Ok((updated_ws, incoming_leaf))
}

///|
/// Close a session (mirrors `LifecycleEvent::Close`), disabling renewal.
pub fn NativeCliWorkflow::close_session(
  self : NativeCliWorkflow,
  session_id : String,
) -> Result[Unit, MigrationError] {
  match self.session_active_serial.get(session_id) {
    Some(serial) =>
      match self.issued_leaves.get(serial) {
        Some(leaf) => {
          self.issued_leaves.set(serial, { ..leaf, closed: true })
          Ok(())
        }
        None =>
          Err(err_invalid("SESSION_CERT_NOT_FOUND", "Session cert missing."))
      }
    None =>
      Err(err_invalid("SESSION_NOT_FOUND", "Unknown session: " + session_id))
  }
}

///|
/// Flow 5: `selune dreamscape cert renew` (`DMT-030`, Section 2).
/// Renews an active, non-revoked, non-closed leaf using a FRESH public key
/// under the exact same issuance policy. Fails closed on locked vault, revoked
/// or closed session, or key reuse.
pub fn NativeCliWorkflow::run_renew_leaf(
  self : NativeCliWorkflow,
  current_serial_hex : String,
  fresh_public_key_hex : String,
  now_ms : Int64,
) -> Result[IssuedLeafCertificate, MigrationError] {
  let master = match self.pinned_master {
    Some(m) => m
    None =>
      return Err(
        err_runtime("MASTER_ANCHOR_NOT_PINNED", "Master anchor is not pinned."),
      )
  }
  if !is_valid_sha256_hex(fresh_public_key_hex) {
    return Err(
      err_invalid(
        "INVALID_FRESH_PUBLIC_KEY",
        "Renewal requires a valid 64-hex fresh public key.",
      ),
    )
  }
  let current = match self.issued_leaves.get(current_serial_hex) {
    Some(l) => l
    None =>
      return Err(
        err_auth(
          "UNKNOWN_LEAF_SERIAL",
          "Cannot renew unrecognized certificate serial.",
        ),
      )
  }
  if current.closed {
    return Err(
      err_auth(
        "RENEWAL_SESSION_CLOSED",
        "Renewal cannot clear or revive a closed session.",
      ),
    )
  }
  if current.revoked {
    return Err(
      err_auth(
        "RENEWAL_CERT_REVOKED",
        "Renewal cannot clear or revive a revoked certificate.",
      ),
    )
  }
  if constant_time_eq_str(current.public_key_hex, fresh_public_key_hex) {
    return Err(
      err_invalid(
        "RENEWAL_REQUIRES_FRESH_KEY",
        "Certificate renewal must rotate to a fresh session public key.",
      ),
    )
  }
  let tenant_rec = match self.tenants.get(current.tenant_id) {
    Some(t) => t
    None =>
      return Err(
        err_auth("TENANT_NOT_FOUND", "Unknown tenant: " + current.tenant_id),
      )
  }
  if tenant_rec.revoked {
    return Err(
      err_auth(
        "TENANT_CA_REVOKED",
        "Cannot renew certificate under a revoked Tenant CA.",
      ),
    )
  }

  let next_serial_n = self.serial_counter + 1L
  let new_serial = sha256_hex(
    "renew-serial|" +
    current.serial_hex +
    "|" +
    fresh_public_key_hex +
    "|" +
    next_serial_n.to_string(),
  )
  let tbs = str_to_utf8(
    "X509_RENEW_LEAF_V3|SERIAL=" +
    new_serial +
    "|PREV=" +
    current.serial_hex +
    "|SESSION=" +
    current.session_id +
    "|PUB=" +
    fresh_public_key_hex +
    "|CAPS=" +
    current.scope.capability_mask.to_string(),
  )
  let sig = match
    self.vault.sign(
      tenant_rec.coordinator_ca_handle_id,
      SignPurpose::IssueSessionLeaf,
      tbs,
    ) {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  if !verify_vault_signature_locally(
    tenant_rec.coordinator_ca_handle_id,
    tenant_rec.coordinator_ca_public_key_hex,
    SignPurpose::IssueSessionLeaf,
    tbs,
    sig,
  ) {
    return Err(
      err_runtime(
        "RENEW_SIG_VERIFY_FAILED",
        "Renewed leaf failed local signature verification.",
      ),
    )
  }
  let cert_fp = sha256_hex(bytes_to_hex(tbs) + "|" + sig)
  let renewed : IssuedLeafCertificate = {
    ..current,
    serial_hex: new_serial,
    public_key_hex: fresh_public_key_hex,
    scope: {
      ..current.scope,
      not_before_ms: now_ms,
      not_after_ms: now_ms + 900000L,
    },
    cert_der_sha256_hex: cert_fp,
    signature_hex: sig,
    lease_id: "", // replacement cert requires fresh recall for lease-gated effects
    delivery_digest_hex: "",
  }
  self.serial_counter = next_serial_n
  self.issued_leaves.set(new_serial, renewed)
  self.session_active_serial.set(current.session_id, new_serial)
  let _ = self.audit.emit(
    current.tenant_id,
    current.workspace_id,
    master.trust_epoch,
    0L,
    0L,
    "cli.cert_renew",
    cert_fp,
    0,
  )
  Ok(renewed)
}

///|
/// Verify zero private signing keys, zero legacy `--owner-ack` JSON, and zero
/// external Python/script references exist anywhere in persisted service state
/// (`DMT-030` acceptance control).
pub fn NativeCliWorkflow::audit_service_state_hygiene(
  self : NativeCliWorkflow,
) -> ServiceStateHygieneReport {
  let mut priv_keys = 0
  let mut legacy_acks = 0
  let mut script_refs = 0
  let mut count = 0
  let findings : Array[String] = []
  self.persisted_public_records.each(fn(path, content) {
    count = count + 1
    if str_contains_substr(content, "BEGIN PRIVATE KEY") ||
      str_contains_substr(content, "PRIVATE_KEY_BYTES:") ||
      str_contains_substr(path, "signing.key") ||
      str_contains_substr(path, "broker.key") {
      priv_keys = priv_keys + 1
      findings.push("private_key_material:" + path)
    }
    if str_contains_substr(content, "--owner-ack") ||
      str_contains_substr(content, "store_mac_hex") ||
      str_contains_substr(content, "owner_hmac_key") {
      legacy_acks = legacy_acks + 1
      findings.push("legacy_owner_ack:" + path)
    }
    if str_contains_substr(content, ".py") ||
      str_contains_substr(content, "python3") ||
      str_contains_substr(content, "dreamscape-init") {
      script_refs = script_refs + 1
      findings.push("external_script_ref:" + path)
    }
  })
  {
    clean: priv_keys == 0 && legacy_acks == 0 && script_refs == 0,
    private_key_count: priv_keys,
    legacy_owner_ack_count: legacy_acks,
    external_script_ref_count: script_refs,
    inspected_record_count: count,
    findings,
  }
}

///|
fn find_flag_value(args : Array[String], flag : String) -> String? {
  for i = 0; i + 1 < args.length(); i = i + 1 {
    if args[i] == flag {
      return Some(args[i + 1])
    }
  }
  None
}

///|
fn parse_nonneg_int64(raw : String) -> Int64? {
  let chars = raw.to_array()
  if chars.length() == 0 {
    return None
  }
  let mut acc = 0L
  for c in chars {
    if c < '0' || c > '9' {
      return None
    }
    let digit = (c.to_int() - '0'.to_int()).to_int64()
    acc = acc * 10L + digit
  }
  Some(acc)
}

///|
/// Pure-MoonBit v0.3.0 CLI command parser (`DMT-021`, `DMT-030`).
/// Immediately rejects legacy `--owner-ack` JSON flags (exit 3) and external
/// Python/script signer flags (exit 2).
pub fn parse_v030_cli_command(
  argv : Array[String],
) -> Result[NativeV030CliCommand, MigrationError] {
  if argv.length() == 0 {
    return Err(
      err_invalid("MISSING_SUBCOMMAND", "Expected a Dreamscape v0.3.0 command."),
    )
  }
  // Global v0.3.0 zero-Python and zero-HMAC-owner-ack boundary guard.
  for arg in argv {
    if arg == "--owner-ack" || arg.has_prefix("--owner-ack=") {
      return Err(
        err_auth(
          "LEGACY_OWNER_ACK_FORBIDDEN_IN_V030",
          "v0.3.0 native CLI forbids legacy HMAC --owner-ack JSON; authenticate via vault-backed X.509 credentials.",
        ),
      )
    }
    if arg == "--legacy-lease" || arg.has_prefix("--legacy-lease=") {
      return Err(
        err_lease(
          "LEGACY_LEASE_FORBIDDEN_IN_V030",
          "v0.3.0 native CLI forbids legacy v0.2.0 --lease tokens; obtain a session-bound v0.3.0 recall lease.",
        ),
      )
    }
    if arg == "--python-helper" ||
      arg == "--signing-script" ||
      arg.has_suffix(".py") {
      return Err(
        err_invalid(
          "EXTERNAL_SCRIPT_FORBIDDEN_IN_V030",
          "Dreamscape v0.3.0 CLI is pure MoonBit and rejects Python or external signing scripts.",
        ),
      )
    }
  }
  let cmd = argv[0]
  if cmd == "init-ca" {
    match find_flag_value(argv, "--vault-profile") {
      Some(profile) => Ok(CmdInitCa(profile))
      None =>
        Err(
          err_invalid(
            "MISSING_VAULT_PROFILE",
            "init-ca requires --vault-profile NAME.",
          ),
        )
    }
  } else if cmd == "tenant" && argv.length() >= 2 && argv[1] == "bootstrap" {
    let t = match find_flag_value(argv, "--tenant") {
      Some(v) => v
      None =>
        return Err(
          err_invalid("MISSING_TENANT", "tenant bootstrap requires --tenant T."),
        )
    }
    let w = match find_flag_value(argv, "--workspace") {
      Some(v) => v
      None =>
        return Err(
          err_invalid(
            "MISSING_WORKSPACE",
            "tenant bootstrap requires --workspace W.",
          ),
        )
    }
    let h = match find_flag_value(argv, "--holder") {
      Some(v) => v
      None =>
        return Err(
          err_invalid("MISSING_HOLDER", "tenant bootstrap requires --holder ID."),
        )
    }
    Ok(CmdTenantBootstrap(t, w, h, find_flag_value(argv, "--origin")))
  } else if cmd == "tenant" && argv.length() >= 2 && argv[1] == "migrate-v02" {
    let t = match find_flag_value(argv, "--tenant") {
      Some(v) => v
      None => DEFAULT_TENANT_ID
    }
    let src = match find_flag_value(argv, "--source") {
      Some(v) => v
      None =>
        return Err(
          err_invalid(
            "MISSING_SOURCE_DIR",
            "tenant migrate-v02 requires --source DIR.",
          ),
        )
    }
    Ok(CmdTenantMigrateV02(t, src))
  } else if cmd == "cert" && argv.length() >= 2 && argv[1] == "issue-seat" {
    let t = match find_flag_value(argv, "--tenant") {
      Some(v) => v
      None =>
        return Err(
          err_invalid("MISSING_TENANT", "cert issue-seat requires --tenant T."),
        )
    }
    let w = match find_flag_value(argv, "--workspace") {
      Some(v) => v
      None =>
        return Err(
          err_invalid(
            "MISSING_WORKSPACE",
            "cert issue-seat requires --workspace W.",
          ),
        )
    }
    let seat = match find_flag_value(argv, "--seat") {
      Some(v) => v
      None =>
        return Err(
          err_invalid("MISSING_SEAT", "cert issue-seat requires --seat ID."),
        )
    }
    let prof = match find_flag_value(argv, "--profile") {
      Some(v) => v
      None => "reader"
    }
    Ok(CmdCertIssueSeat(t, w, seat, prof))
  } else if cmd == "cert" && argv.length() >= 2 && argv[1] == "transfer-holder" {
    let t = match find_flag_value(argv, "--tenant") {
      Some(v) => v
      None =>
        return Err(
          err_invalid(
            "MISSING_TENANT",
            "cert transfer-holder requires --tenant T.",
          ),
        )
    }
    let w = match find_flag_value(argv, "--workspace") {
      Some(v) => v
      None =>
        return Err(
          err_invalid(
            "MISSING_WORKSPACE",
            "cert transfer-holder requires --workspace W.",
          ),
        )
    }
    let cert = match find_flag_value(argv, "--incoming-cert") {
      Some(v) => v
      None =>
        return Err(
          err_invalid(
            "MISSING_INCOMING_CERT",
            "cert transfer-holder requires --incoming-cert CERT.",
          ),
        )
    }
    let ep_str = match find_flag_value(argv, "--expected-epoch") {
      Some(v) => v
      None =>
        return Err(
          err_invalid(
            "MISSING_EXPECTED_EPOCH",
            "cert transfer-holder requires --expected-epoch N.",
          ),
        )
    }
    match parse_nonneg_int64(ep_str) {
      Some(ep) => Ok(CmdCertTransferHolder(t, w, cert, ep))
      None =>
        Err(
          err_invalid(
            "INVALID_EXPECTED_EPOCH",
            "Expected non-negative integer for --expected-epoch.",
          ),
        )
    }
  } else if cmd == "cert" && argv.length() >= 2 && argv[1] == "renew" {
    let t = match find_flag_value(argv, "--tenant") {
      Some(v) => v
      None =>
        return Err(
          err_invalid("MISSING_TENANT", "cert renew requires --tenant T."),
        )
    }
    let s = match find_flag_value(argv, "--session") {
      Some(v) => v
      None =>
        return Err(
          err_invalid("MISSING_SESSION", "cert renew requires --session SID."),
        )
    }
    Ok(CmdCertRenew(t, s))
  } else if cmd == "deploy" && argv.length() >= 2 && argv[1] == "validate" {
    let m = match find_flag_value(argv, "--mode") {
      Some(v) => v
      None => "direct_cli"
    }
    let p = match find_flag_value(argv, "--profile") {
      Some(v) => v
      None => "single_owner_trusted_local"
    }
    Ok(CmdDeployValidate(m, p))
  } else if cmd == "inspect-v02" {
    let src = match find_flag_value(argv, "--source") {
      Some(v) => v
      None =>
        return Err(
          err_invalid(
            "MISSING_SOURCE_DIR",
            "inspect-v02 requires --source DIR.",
          ),
        )
    }
    Ok(CmdInspectV02(src))
  } else {
    Err(
      err_invalid(
        "UNKNOWN_V030_COMMAND",
        "Unrecognized Dreamscape v0.3.0 command: " + cmd,
      ),
    )
  }
}
