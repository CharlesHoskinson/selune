///|
/// Dreamscape v0.3.0 Zero-Python Native Vault-Backed CLI Workflow (`DMT-030`,
/// `SOL-V030-01`, `RB-03`).
///
/// Routes EVERY cryptographic custody, certificate issuance, chain verification,
/// enrollment, certified holder transfer, and renewal operation through the real
/// PureEdDSA & X.509 v3 DER implementation in `hoskinson/agentic_ramdisk/pki`:
///   - Real vault custody: `@pki.InMemoryVaultAdapter` / `@pki.VaultSigner`
///     (private 32-byte Ed25519 seeds remain strictly inside vault custody,
///     protected by pinned owner identity and unforgeable custody tags).
///   - Real X.509 v3 DER certificates: `@pki.build_dreamscape_tbs` +
///     `vault.sign` (RFC 8032 PureEdDSA) + `@pki.assemble_dreamscape_cert` +
///     `@pki.ed25519_verify_strict` + `@pki.verify_certificate_chain`.
///   - Real Master CA bootstrap & disk persistence: `@pki.TrustStore`
///     (`begin_master_bootstrap`, `complete_master_bootstrap`, `save_to_dir`,
///     `load_from_dir`, `to_verifier_context`).
///   - Real single-use enrollment & attenuated renewal (`RB-08`):
///     `@pki.EnrollmentRegistry` (`register_ticket`, `enroll_session`,
///     `renew_session`, `close_or_revoke_session`, `save_to_dir`, `load_from_dir`).
///   - Zero fake public-hash signatures, zero Python helpers, zero legacy
///     `--owner-ack` JSON, and zero private signing keys in persisted service state.

///|
#derive(Eq, Debug)
pub(all) enum VaultProviderConfig {
  OwnerVaultCli(String) // `vault run --profile NAME -- SIGNER`
  OsKeyring(String)
  YubiKeyPivPkcs11(String, Bool) // slot, supports_raw_ed25519
  AwsKms(String, String, String) // key_arn, version_id, algorithm_mode
  GcpKms(String, String) // resource_name, algorithm
  RootOwnedFile(String, Int, Bool, Int, Int) // path, mode_octal, is_symlink, owner_uid, signer_uid
  WebAuthnFido2Only // explicitly rejected for X.509 TBS signing
}

///|
pub fn VaultProviderConfig::label(self : VaultProviderConfig) -> String {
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
/// Validate a vault provider configuration against both host custody constraints
/// and `@pki.validate_provider_capabilities` (`SOL-MULTITENANT-CA-DESIGN.md` Section 1).
pub fn validate_vault_provider_config(
  cfg : VaultProviderConfig,
) -> Result[(@pki.VaultBackendKind, String, @pki.ProviderCapabilities), MigrationError] {
  match cfg {
    OwnerVaultCli(profile) =>
      if profile.length() == 0 || has_ctrl_chars(profile) {
        Err(
          err_invalid(
            "INVALID_VAULT_PROFILE",
            "Owner vault CLI profile name must be non-empty.",
          ),
        )
      } else {
        let caps : @pki.ProviderCapabilities = {
          supports_raw_ed25519: true,
          prehashed_only: false,
          webauthn_only: false,
          max_input_bytes: 4096,
          exportable_backup: false,
        }
        match
          @pki.validate_provider_capabilities(
            @pki.VaultBackendKind::LocalVaultCli,
            caps,
            4096,
          ) {
          Ok(_) => Ok((@pki.VaultBackendKind::LocalVaultCli, profile, caps))
          Err(e) => Err(pki_err_to_migration(e))
        }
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
        let caps : @pki.ProviderCapabilities = {
          supports_raw_ed25519: true,
          prehashed_only: false,
          webauthn_only: false,
          max_input_bytes: 4096,
          exportable_backup: false,
        }
        match
          @pki.validate_provider_capabilities(
            @pki.VaultBackendKind::OsKeyring,
            caps,
            4096,
          ) {
          Ok(_) => Ok((@pki.VaultBackendKind::OsKeyring, service_name, caps))
          Err(e) => Err(pki_err_to_migration(e))
        }
      }
    YubiKeyPivPkcs11(slot, supports_raw_ed25519) =>
      if slot.length() == 0 {
        Err(err_invalid("INVALID_PIV_SLOT", "PIV/PKCS#11 slot is required."))
      } else {
        let caps : @pki.ProviderCapabilities = {
          supports_raw_ed25519,
          prehashed_only: !supports_raw_ed25519,
          webauthn_only: false,
          max_input_bytes: 4096,
          exportable_backup: false,
        }
        match
          @pki.validate_provider_capabilities(
            @pki.VaultBackendKind::Pkcs11Piv,
            caps,
            4096,
          ) {
          Ok(_) => Ok((@pki.VaultBackendKind::Pkcs11Piv, "piv-" + slot, caps))
          Err(_) =>
            Err(
              err_runtime(
                "VAULT_RAW_ED25519_UNSUPPORTED",
                "PIV/PKCS#11 device does not support raw PureEdDSA Ed25519 signing.",
              ),
            )
        }
      }
    AwsKms(key_arn, version_id, algo_mode) =>
      if key_arn.length() == 0 || version_id.length() == 0 {
        Err(
          err_invalid(
            "INVALID_AWS_KMS_BINDING",
            "AWS KMS adapter requires explicit key ARN and version ID.",
          ),
        )
      } else {
        let raw_ok = algo_mode == "ED25519_SHA_512:RAW"
        let caps : @pki.ProviderCapabilities = {
          supports_raw_ed25519: raw_ok,
          prehashed_only: !raw_ok,
          webauthn_only: false,
          max_input_bytes: 4096,
          exportable_backup: false,
        }
        match
          @pki.validate_provider_capabilities(
            @pki.VaultBackendKind::AwsKms,
            caps,
            4096,
          ) {
          Ok(_) =>
            Ok((@pki.VaultBackendKind::AwsKms, key_arn + ":" + version_id, caps))
          Err(_) =>
            Err(
              err_runtime(
                "VAULT_RAW_ED25519_UNSUPPORTED",
                "AWS KMS requires ED25519_SHA_512:RAW PureEdDSA over original TBS bytes.",
              ),
            )
        }
      }
    GcpKms(resource_name, algo) =>
      if resource_name.length() == 0 {
        Err(
          err_invalid(
            "INVALID_GCP_KMS_BINDING",
            "GCP KMS adapter requires an explicit versioned resource name.",
          ),
        )
      } else {
        let raw_ok = algo == "EC_SIGN_ED25519"
        let caps : @pki.ProviderCapabilities = {
          supports_raw_ed25519: raw_ok,
          prehashed_only: !raw_ok,
          webauthn_only: false,
          max_input_bytes: 4096,
          exportable_backup: false,
        }
        match
          @pki.validate_provider_capabilities(
            @pki.VaultBackendKind::GcpKms,
            caps,
            4096,
          ) {
          Ok(_) => Ok((@pki.VaultBackendKind::GcpKms, resource_name, caps))
          Err(_) =>
            Err(
              err_runtime(
                "VAULT_RAW_ED25519_UNSUPPORTED",
                "GCP KMS requires EC_SIGN_ED25519 raw data signing.",
              ),
            )
        }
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
        let caps : @pki.ProviderCapabilities = {
          supports_raw_ed25519: true,
          prehashed_only: false,
          webauthn_only: false,
          max_input_bytes: 4096,
          exportable_backup: false,
        }
        match
          @pki.validate_provider_capabilities(
            @pki.VaultBackendKind::ProtectedRootFile,
            caps,
            4096,
          ) {
          Ok(_) =>
            Ok((@pki.VaultBackendKind::ProtectedRootFile, path, caps))
          Err(e) => Err(pki_err_to_migration(e))
        }
      }
    WebAuthnFido2Only => {
      let caps : @pki.ProviderCapabilities = {
        supports_raw_ed25519: false,
        prehashed_only: false,
        webauthn_only: true,
        max_input_bytes: 4096,
        exportable_backup: false,
      }
      ignore(
        @pki.validate_provider_capabilities(
          @pki.VaultBackendKind::Pkcs11Piv,
          caps,
          4096,
        ),
      )
      Err(
        err_auth(
          "WEBAUTHN_CANNOT_SIGN_X509_TBS",
          "WebAuthn/FIDO2 signs a structured assertion and cannot substitute for an X.509 TBS Ed25519 signature.",
        ),
      )
    }
  }
}

///|
/// Construct a real PureEdDSA `@pki.InMemoryVaultAdapter` validated against
/// `cfg` and pinned to `owner_principal` (`DMT-002`, `DMT-030`, `RB-03`).
pub fn create_native_vault_adapter(
  cfg : VaultProviderConfig,
  owner_principal : String,
  vault_salt : Bytes,
  initially_locked : Bool,
) -> Result[@pki.InMemoryVaultAdapter, MigrationError] {
  if owner_principal.length() == 0 {
    return Err(
      err_invalid(
        "INVALID_OWNER_PRINCIPAL",
        "Vault adapter requires a non-empty owner principal.",
      ),
    )
  }
  if vault_salt.length() < 16 {
    return Err(
      err_invalid(
        "INVALID_VAULT_SALT",
        "Vault custody salt must be at least 16 bytes.",
      ),
    )
  }
  let (backend, profile_name, caps) = match
    validate_vault_provider_config(cfg) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let vault = @pki.InMemoryVaultAdapter::new(
    backend,
    profile_name,
    vault_salt,
    capabilities=caps,
    owner_principal=Some(owner_principal),
  )
  if initially_locked {
    vault.lock()
  }
  Ok(vault)
}

///|
/// Derive a deterministic positive nonzero 16-byte ASN.1 serial/subject ID from
/// a canonical domain tag (MSB bit 0 cleared & bit 0 set so DER positive integer
/// encoding is always minimal and nonzero).
fn derive_positive_id16(tag : String) -> Bytes {
  let h = @pki.sha256(str_to_utf8(tag))
  Bytes::makei(16, fn(i) {
    if i == 0 {
      ((h[0].to_int() & 0x7F) | 0x01).to_byte()
    } else {
      h[i]
    }
  })
}

///|
fn default_cli_master_quotas() -> @pki.CapQuotas {
  {
    tmpfs_bytes: 536_870_912L,
    tmpfs_inodes: 32_768L,
    ssd_bytes: 4_294_967_296L,
    kg_nodes: 100_000L,
    rag_nodes: 100_000L,
    lease_ms: 1_800_000L,
  }
}

///|
pub fn default_cli_tenant_quotas() -> @pki.CapQuotas {
  {
    tmpfs_bytes: 67_108_864L,
    tmpfs_inodes: 4_096L,
    ssd_bytes: 536_870_912L,
    kg_nodes: 20_000L,
    rag_nodes: 20_000L,
    lease_ms: 900_000L,
  }
}

///|
fn default_cli_master_rules() -> Array[@pki.CapRule] {
  let all_caps = @pki.PFM_READER_PROFILE_MASK |
    @pki.COORDINATOR_LEAF_MASK |
    @pki.PKI_CAP_FLUSH_WRITE |
    @pki.PKI_CAP_FLUSH_DELETE |
    @pki.PKI_CAP_PURGE_CACHES |
    @pki.PKI_CAP_CONTEXT_PIN |
    @pki.PKI_CAP_KG_RESET |
    @pki.PKI_CAP_MOUNT_REGISTER |
    @pki.PKI_CAP_HOLDER_TRANSFER |
    @pki.PKI_CAP_CERT_ISSUE |
    @pki.PKI_CAP_CERT_REVOKE |
    @pki.PKI_CAP_PLAN_APPROVE |
    @pki.PKI_CAP_TENANT_BOOTSTRAP
  @pki.sort_cap_rules_canonical([
    {
      tenant: None,
      workspace: None,
      kind: @pki.ResourceKind::Tenant,
      resource_id: None,
      mask: all_caps,
    },
    {
      tenant: None,
      workspace: None,
      kind: @pki.ResourceKind::Workspace,
      resource_id: None,
      mask: all_caps,
    },
  ]).unwrap()
}

///|
/// Cryptographically verify a single Dreamscape X.509 v3 DER certificate's
/// PureEdDSA signature against `issuer_public_key` via `@pki.ed25519_verify_strict`.
pub fn verify_cert_der_signature_strict(
  cert_der : Bytes,
  issuer_public_key : Bytes,
) -> Result[@pki.ParsedDreamscapeCert, MigrationError] {
  let parsed = match @pki.parse_dreamscape_cert(cert_der) {
    Ok(p) => p
    Err(e) => return Err(pki_err_to_migration(e))
  }
  match
    @pki.ed25519_verify_strict(
      issuer_public_key,
      parsed.tbs_der,
      parsed.signature,
    ) {
    Ok(_) => Ok(parsed)
    Err(e) => Err(pki_err_to_migration(e))
  }
}

///|
/// Build canonical CBOR payload for certified holder transfer authorization
/// (`DOMAIN_HOLDER_TRANSFER_V1`, `DMT-024`, `DMT-030`).
pub fn encode_holder_transfer_cbor(
  instance_id : Bytes,
  tenant_id : String,
  workspace_id : String,
  expected_epoch : Int64,
  expected_head_hash : String,
  incoming_holder_id : String,
  incoming_public_key : Bytes,
  transfer_nonce : String,
) -> Bytes {
  @pki.cbor_encode(
    @pki.CborVal::Arr([
      @pki.CborVal::Uint(1UL),
      @pki.CborVal::ByteStr(instance_id),
      @pki.CborVal::Text(tenant_id),
      @pki.CborVal::Text(workspace_id),
      @pki.CborVal::Uint(expected_epoch.reinterpret_as_uint64()),
      @pki.CborVal::Text(expected_head_hash),
      @pki.CborVal::Text(incoming_holder_id),
      @pki.CborVal::ByteStr(incoming_public_key),
      @pki.CborVal::Text(transfer_nonce),
    ]),
  )
}

///|
/// Build canonical CBOR payload for incoming holder acceptance proof of
/// possession (`DOMAIN_HOLDER_ACCEPT_V1`, `DMT-024`).
pub fn encode_holder_accept_cbor(
  instance_id : Bytes,
  tenant_id : String,
  workspace_id : String,
  next_epoch : Int64,
  expected_head_hash : String,
  incoming_holder_id : String,
  transfer_nonce : String,
) -> Bytes {
  @pki.cbor_encode(
    @pki.CborVal::Arr([
      @pki.CborVal::Uint(1UL),
      @pki.CborVal::ByteStr(instance_id),
      @pki.CborVal::Text(tenant_id),
      @pki.CborVal::Text(workspace_id),
      @pki.CborVal::Uint(next_epoch.reinterpret_as_uint64()),
      @pki.CborVal::Text(expected_head_hash),
      @pki.CborVal::Text(incoming_holder_id),
      @pki.CborVal::Text(transfer_nonce),
    ]),
  )
}

///|
/// Sign a canonical holder-transfer CBOR body with the outgoing holder's real
/// Ed25519 seed over `@pki.DOMAIN_HOLDER_TRANSFER_V1`.
pub fn sign_holder_transfer_with_seed(
  outgoing_seed : Bytes,
  transfer_cbor : Bytes,
) -> Result[Bytes, MigrationError] {
  let preimage = match
    @pki.build_domain_preimage(@pki.DOMAIN_HOLDER_TRANSFER_V1, transfer_cbor) {
    Ok(p) => p
    Err(e) => return Err(pki_err_to_migration(e))
  }
  match @pki.ed25519_sign(outgoing_seed, preimage) {
    Ok(sig) => Ok(sig)
    Err(e) => Err(pki_err_to_migration(e))
  }
}

///|
/// Sign a canonical holder-acceptance CBOR body with the incoming holder's real
/// Ed25519 seed over `@pki.DOMAIN_HOLDER_ACCEPT_V1`.
pub fn sign_holder_accept_with_seed(
  incoming_seed : Bytes,
  accept_cbor : Bytes,
) -> Result[Bytes, MigrationError] {
  let preimage = match
    @pki.build_domain_preimage(@pki.DOMAIN_HOLDER_ACCEPT_V1, accept_cbor) {
    Ok(p) => p
    Err(e) => return Err(pki_err_to_migration(e))
  }
  match @pki.ed25519_sign(incoming_seed, preimage) {
    Ok(sig) => Ok(sig)
    Err(e) => Err(pki_err_to_migration(e))
  }
}

// ============================================================================
// Pure-MoonBit Real-PKI Native CLI Workflow State Machine (`DMT-030`)
// ============================================================================

///|
#derive(Eq, Debug)
pub(all) struct CliTenantRecord {
  tenant_id : String
  coordinator_ca_handle : @pki.OpaqueKeyHandle
  coordinator_ca_der : Bytes
  coordinator_ca_chain_ders : Array[Bytes]
  coordinator_ca_der_sha256_hex : String
  coordinator_ca_path_len : Int
  namespace_prefix : String
  quotas : @pki.CapQuotas
  revoked : Bool
}

///|
#derive(Eq, Debug)
pub(all) struct CliWorkspaceRecord {
  tenant_id : String
  workspace_id : String
  active_holder_id : String
  active_holder_public_key : Bytes
  active_holder_public_key_hex : String
  active_holder_cert_sha256_hex : String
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
  session_id_hex : String
  seat_id : String
  peer_principal : String
  public_key : Bytes
  public_key_hex : String
  cert_der : Bytes
  chain_ders : Array[Bytes]
  cert_der_sha256_hex : String
  scope : @contracts.CertScope
  issuance_record : @pki.IssuanceRecord
  lease_id : String
  delivery_digest_hex : String
  revoked : Bool
  closed : Bool
}

///|
#derive(Eq, Debug)
pub(all) struct SeatEnrollmentRequest {
  ticket_id : Bytes // 32 bytes
  launch_id : String
  peer_principal : String
  seat_id : String
  session_id : Bytes // 16 bytes
  enrollment_challenge : Bytes // 32 bytes
  candidate_public_key : Bytes // 32 bytes
  enroll_body : @pki.EnrollmentBody
  enroll_signature : Bytes // 64-byte PureEdDSA signature over DOMAIN_ENROLL_V1
  requested_scope : @pki.CapPayload
  initial_recall_payload : Bytes
  ticket_expires_utc_s : Int64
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
/// Native MoonBit CLI Workflow State Machine (`DMT-030`, `SOL-V030-01`, `RB-03`).
/// Uses real `@pki.InMemoryVaultAdapter` + `@pki.TrustStore` + `@pki.EnrollmentRegistry`
/// with real X.509 v3 DER certificates and strict RFC 8032 PureEdDSA signatures.
/// Retains ONLY pinned public X.509 DER anchors, opaque vault handles, public keys,
/// and issuance metadata — NEVER private signing seeds, legacy `--owner-ack` JSON,
/// or Python helper references.
pub struct NativeCliWorkflow {
  vault : @pki.InMemoryVaultAdapter
  trust_store : @pki.TrustStore
  enrollment_registry : @pki.EnrollmentRegistry
  audit : AuditReceiptLog
  priv mut owner_principal : String
  priv mut instance_id : Bytes?
  priv mut pinned_anchor : @pki.PinnedAnchor?
  priv mut owner_policy : @pki.OwnerPolicy?
  priv tenants : Map[String, CliTenantRecord]
  priv workspaces : Map[String, CliWorkspaceRecord] // key: tenant/workspace
  priv issued_leaves : Map[String, IssuedLeafCertificate] // key: cert_der_sha256_hex
  priv session_active_cert : Map[String, String] // key: session_id_hex -> cert_der_sha256_hex
  priv consumed_transfers : Map[String, Bool]
  priv mut serial_counter : Int64
  priv persisted_public_records : Map[String, String]
}

///|
pub fn NativeCliWorkflow::new(
  vault : @pki.InMemoryVaultAdapter,
) -> NativeCliWorkflow {
  {
    vault,
    trust_store: @pki.TrustStore::new(),
    enrollment_registry: @pki.EnrollmentRegistry::new(),
    audit: AuditReceiptLog::new(),
    owner_principal: "",
    instance_id: None,
    pinned_anchor: None,
    owner_policy: None,
    tenants: Map([]),
    workspaces: Map([]),
    issued_leaves: Map([]),
    session_active_cert: Map([]),
    consumed_transfers: Map([]),
    serial_counter: 0L,
    persisted_public_records: Map([]),
  }
}

///|
pub fn NativeCliWorkflow::pinned_master(
  self : NativeCliWorkflow,
) -> @pki.PinnedAnchor? {
  self.pinned_anchor
}

///|
pub fn NativeCliWorkflow::owner_policy(
  self : NativeCliWorkflow,
) -> @pki.OwnerPolicy? {
  self.owner_policy
}

///|
pub fn NativeCliWorkflow::verifier_context(
  self : NativeCliWorkflow,
) -> Result[@pki.VerifierTrustContext, MigrationError] {
  match self.trust_store.to_verifier_context() {
    Ok(ctx) => Ok(ctx)
    Err(e) => Err(pki_err_to_migration(e))
  }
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
pub fn NativeCliWorkflow::tenant(
  self : NativeCliWorkflow,
  tenant_id : String,
) -> CliTenantRecord? {
  self.tenants.get(tenant_id)
}

///|
pub fn NativeCliWorkflow::leaf_by_sha256(
  self : NativeCliWorkflow,
  cert_sha256_hex : String,
) -> IssuedLeafCertificate? {
  self.issued_leaves.get(cert_sha256_hex)
}

///|
/// Persist real X.509 `TrustStore` and `EnrollmentRegistry` atomically to
/// `authority_dir` on disk (`RB-09`, `SOL-V030-01`). Contains ZERO private keys.
pub fn NativeCliWorkflow::persist_authority_to_dir(
  self : NativeCliWorkflow,
  authority_dir : String,
) -> Result[Unit, MigrationError] {
  if !is_valid_abs_path(authority_dir) {
    return Err(
      err_invalid(
        "INVALID_AUTHORITY_DIR",
        "Authority persistence directory must be a clean absolute path.",
      ),
    )
  }
  match self.trust_store.save_to_dir(authority_dir) {
    Ok(_) => ()
    Err(e) => return Err(pki_err_to_migration(e))
  }
  match self.enrollment_registry.save_to_dir(authority_dir) {
    Ok(_) => Ok(())
    Err(e) => Err(pki_err_to_migration(e))
  }
}

///|
/// Reload persisted X.509 `TrustStore` and `EnrollmentRegistry` from disk across
/// process restart and verify pinned anchor integrity (`SOL-V030-01`).
pub fn load_persisted_authority_from_dir(
  authority_dir : String,
) -> Result[(@pki.TrustStore, @pki.EnrollmentRegistry, @pki.VerifierTrustContext), MigrationError] {
  let ts = match @pki.TrustStore::load_from_dir(authority_dir) {
    Ok(s) => s
    Err(e) => return Err(pki_err_to_migration(e))
  }
  let reg = match @pki.EnrollmentRegistry::load_from_dir(authority_dir) {
    Ok(r) => r
    Err(e) => return Err(pki_err_to_migration(e))
  }
  let vctx = match ts.to_verifier_context() {
    Ok(v) => v
    Err(e) => return Err(pki_err_to_migration(e))
  }
  Ok((ts, reg, vctx))
}

///|
/// Flow 1: `selune dreamscape init-ca` (`DMT-001`, `DMT-030`, `RB-03`).
/// Produces a REAL self-signed X.509 v3 DER Master CA certificate signed via
/// `@pki.VaultSigner` (PureEdDSA), locally verified via `@pki.ed25519_verify_strict`
/// and `@pki.verify_certificate_chain`, and pinned in `@pki.TrustStore`.
/// - Idempotent on repeat invocation (returns exact pinned `PinnedAnchor`).
/// - Resumes pending intent after crash between vault key creation and pin.
/// - Fails closed (`VAULT_LOCKED`) with zero pinned anchor when vault is locked.
pub fn NativeCliWorkflow::run_init_ca(
  self : NativeCliWorkflow,
  owner_principal : String,
  instance_id_hex : String,
  admin_public_key : Bytes,
  trusted_utc_s : Int64,
  fault : InitCaFault,
) -> Result[@pki.PinnedAnchor, MigrationError] {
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
  let inst_bytes = match @pki.hex_to_bytes(instance_id_hex) {
    Ok(b) => b
    Err(e) => return Err(pki_err_to_migration(e))
  }
  match @pki.ed25519_validate_public_key(admin_public_key) {
    Ok(_) => ()
    Err(e) => return Err(pki_err_to_migration(e))
  }
  match self.vault.pin_owner_policy(owner_principal) {
    Ok(_) => ()
    Err(e) => return Err(pki_err_to_migration(e))
  }

  let policy : @pki.OwnerPolicy = {
    owner_principal,
    deployment_mode: @contracts.DeploymentMode::IsolatedDaemon,
    team_admin_pks: [admin_public_key],
    team_quorum_m: 1,
    recovery_authority_pk: None,
  }
  let owner_caller = @pki.CallerIdentity::Owner(owner_principal)
  let master_subj_id = derive_positive_id16("master-subj|" + instance_id_hex)
  let master_serial = derive_positive_id16("master-serial|" + instance_id_hex)
  let not_before_s = trusted_utc_s - 60L
  let not_after_s = not_before_s + @pki.MAX_LIFETIME_MASTER_S

  // Repeat invocation after commit returns existing pinned X.509 DER anchor idempotently.
  match self.pinned_anchor {
    Some(_) => {
      let anc = match
        self.trust_store.bootstrap_or_resume_master(
          owner_caller,
          policy,
          self.vault,
          inst_bytes,
          master_subj_id,
          master_serial,
          not_before_s,
          not_after_s,
          trusted_utc_s,
          default_cli_master_quotas(),
          default_cli_master_rules(),
        ) {
        Ok(a) => a
        Err(e) => return Err(pki_err_to_migration(e))
      }
      return Ok(anc)
    }
    None => ()
  }

  // Phase 1: Acquire exclusive guard, persist pending intent, create/resume Master key in vault.
  let _ = match
    self.trust_store.begin_master_bootstrap(
      owner_caller,
      policy,
      self.vault,
      inst_bytes,
      master_subj_id,
      master_serial,
      not_before_s,
      not_after_s,
      default_cli_master_quotas(),
      default_cli_master_rules(),
    ) {
    Ok(h) => h
    Err(e) => return Err(pki_err_to_migration(e))
  }

  if fault == CrashAfterKeyCreationBeforePin {
    self.trust_store.simulate_crash_before_anchor_publish()
    return Err(
      err_runtime(
        "INIT_CA_CRASH_BEFORE_PIN",
        "Simulated crash after vault key creation before anchor publication; zero anchor pinned.",
      ),
    )
  }

  // Phase 2: Build real X.509 v3 Master TBS, PureEdDSA sign via vault, strictly verify & pin!
  let anchor = match
    self.trust_store.complete_master_bootstrap(
      owner_caller,
      self.vault,
      trusted_utc_s,
    ) {
    Ok(a) => a
    Err(e) => return Err(pki_err_to_migration(e))
  }

  self.owner_principal = owner_principal
  self.instance_id = Some(inst_bytes)
  self.pinned_anchor = Some(anchor)
  self.owner_policy = Some(policy)
  self.persisted_public_records.set(
    "trust_registry/master_anchor.json",
    json_kv_obj([
      ("instance_id_hex", json_quote(instance_id_hex)),
      ("master_der_sha256_hex", json_quote(anchor.der_sha256_hex)),
      ("policy_digest_hex", json_quote(policy.digest_hex())),
      ("trust_epoch", anchor.trust_epoch.to_string()),
    ]),
  )
  let _ = self.audit.emit(
    "system",
    "*",
    anchor.trust_epoch,
    0L,
    0L,
    "cli.init_ca",
    anchor.der_sha256_hex,
    0,
  )
  Ok(anchor)
}

///|
/// Flow 2: `selune dreamscape tenant bootstrap` (`DMT-025`, `DMT-026`, `DMT-030`).
/// Atomically mints a REAL X.509 v3 DER Tenant-tier Coordinator CA (`pathLen=0`,
/// exact tenant URI Name Constraints) signed by the Master CA via `vault.sign`,
/// mints the initial holder's REAL X.509 v3 DER writer leaf signed by the
/// Coordinator CA, verifies EVERY chain through `@pki.VerifierTrustContext::verify_chain`,
/// and initializes empty KG + anchored epoch-0 K15 genesis. Leaves ZERO partial
/// visibility if the vault is locked or any check fails.
pub fn NativeCliWorkflow::run_tenant_bootstrap(
  self : NativeCliWorkflow,
  tenant_id : String,
  workspace_id : String,
  holder_id : String,
  holder_public_key : Bytes,
  origin_dir : String?,
  quotas : @pki.CapQuotas,
  trusted_utc_s : Int64,
) -> Result[(CliTenantRecord, CliWorkspaceRecord, IssuedLeafCertificate), MigrationError] {
  let master_anchor = match self.pinned_anchor {
    Some(a) => a
    None =>
      return Err(
        err_runtime(
          "MASTER_ANCHOR_NOT_PINNED",
          "Run init-ca before tenant bootstrap.",
        ),
      )
  }
  let inst_bytes = match self.instance_id {
    Some(b) => b
    None =>
      return Err(
        err_runtime("MASTER_ANCHOR_NOT_PINNED", "Instance ID not initialized."),
      )
  }
  let inst_hex = @pki.bytes_to_hex(inst_bytes)
  if !is_valid_tenant_label(tenant_id) || !is_valid_workspace_id(workspace_id) {
    return Err(
      err_invalid(
        "INVALID_BOOTSTRAP_IDENTIFIER",
        "Bootstrap requires valid tenant label and workspace ID.",
      ),
    )
  }
  if holder_id.length() == 0 {
    return Err(
      err_invalid(
        "INVALID_HOLDER_CREDENTIALS",
        "Bootstrap requires a non-empty initial holder ID.",
      ),
    )
  }
  match @pki.ed25519_validate_public_key(holder_public_key) {
    Ok(_) => ()
    Err(e) => return Err(pki_err_to_migration(e))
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
      let leaf = self.issued_leaves
        .get(existing_ws.active_holder_cert_sha256_hex)
        .unwrap()
      return Ok((t, existing_ws, leaf))
    }
    None => ()
  }

  let owner_caller = @pki.CallerIdentity::Owner(self.owner_principal)
  let master_cert = match @pki.parse_dreamscape_cert(master_anchor.anchor_der) {
    Ok(c) => c
    Err(e) => return Err(pki_err_to_migration(e))
  }
  let vctx = match self.verifier_context() {
    Ok(v) => v
    Err(e) => return Err(e)
  }

  // 1. Prepare or reuse real Tenant-tier Coordinator CA (`CA=TRUE, pathLen=0`).
  let tenant_rec : CliTenantRecord = match self.tenants.get(tenant_id) {
    Some(existing_t) => existing_t
    None => {
      let master_handle = match
        self.vault.create_or_resume(
          owner_caller,
          "dreamscape-master-" + inst_hex,
          @pki.KeyRole::Master,
        ) {
        Ok(h) => h
        Err(e) => return Err(pki_err_to_migration(e))
      }
      let coord_label = "dmt-coord-ca-" + inst_hex + "-" + tenant_id
      let coord_handle = match
        self.vault.create_or_resume(
          owner_caller,
          coord_label,
          @pki.KeyRole::Coordinator,
        ) {
        Ok(h) => h
        Err(e) => return Err(pki_err_to_migration(e))
      }
      let coord_pk = match self.vault.public_key(coord_handle) {
        Ok(pk) => pk
        Err(e) => return Err(pki_err_to_migration(e))
      }
      let tenant_caps = @pki.PFM_READER_PROFILE_MASK |
        @pki.COORDINATOR_LEAF_MASK |
        @pki.PKI_CAP_FLUSH_WRITE |
        @pki.PKI_CAP_HOLDER_TRANSFER |
        @pki.PKI_CAP_CERT_ISSUE |
        @pki.PKI_CAP_CERT_REVOKE |
        @pki.PKI_CAP_CONTEXT_PIN |
        @pki.PKI_CAP_TENANT_BOOTSTRAP
      let ns_prefix = @contracts.canonical_tenant_namespace(tenant_id, None)
      let ca_tpl : @pki.CertTemplate = {
        serial: derive_positive_id16("tenant-ca-ser|" + inst_hex + "|" + tenant_id),
        subject_id: derive_positive_id16(
          "tenant-ca-sub|" + inst_hex + "|" + tenant_id,
        ),
        issuer_cn: master_cert.subject_cn,
        issuer_ski: master_cert.ski,
        subject_public_key: coord_pk,
        not_before_s: trusted_utc_s - 30L,
        not_after_s: trusted_utc_s - 30L + @pki.MAX_LIFETIME_TENANT_S,
        capabilities: {
          role: @pki.PkiRole::Tenant,
          instance_id: inst_bytes,
          tenant: Some(tenant_id),
          namespace_str: Some(ns_prefix),
          session_id: None,
          quotas,
          rules: [
            {
              tenant: Some(tenant_id),
              workspace: None,
              kind: @pki.ResourceKind::Workspace,
              resource_id: None,
              mask: tenant_caps,
            },
          ],
        },
        permitted_uri_hosts: [@pki.format_uri_host(inst_hex, Some(tenant_id))],
      }
      let ca_tbs = match @pki.build_dreamscape_tbs(ca_tpl) {
        Ok(b) => b
        Err(e) => return Err(pki_err_to_migration(e))
      }
      let ca_sig = match
        self.vault.sign(
          owner_caller,
          master_handle,
          @pki.SignerPurpose::MasterIssueSubCa,
          ca_tbs,
        ) {
        Ok(s) => s
        Err(e) => return Err(pki_err_to_migration(e))
      }
      let ca_der = match @pki.assemble_dreamscape_cert(ca_tbs, ca_sig) {
        Ok(d) => d
        Err(e) => return Err(pki_err_to_migration(e))
      }
      let ca_chain = [ca_der, master_anchor.anchor_der]
      let verified_ca = match
        vctx.verify_chain(
          ca_chain,
          trusted_utc_s,
          expected_target_role=Some(@pki.PkiRole::Tenant),
        ) {
        Ok(v) => v
        Err(e) => return Err(pki_err_to_migration(e))
      }
      {
        tenant_id,
        coordinator_ca_handle: coord_handle,
        coordinator_ca_der: ca_der,
        coordinator_ca_chain_ders: ca_chain,
        coordinator_ca_der_sha256_hex: verified_ca.leaf.der_sha256_hex,
        coordinator_ca_path_len: match verified_ca.leaf.path_len {
          Some(p) => p
          None => -1
        },
        namespace_prefix: ns_prefix,
        quotas,
        revoked: false,
      }
    }
  }

  // 2. Mint real X.509 v3 DER initial holder writer leaf through Tenant-tier Coordinator CA.
  self.vault.authorize_coordinator(holder_id)
  let ca_cert = match @pki.parse_dreamscape_cert(tenant_rec.coordinator_ca_der) {
    Ok(c) => c
    Err(e) => return Err(pki_err_to_migration(e))
  }
  let next_serial_n = self.serial_counter + 1L
  let serial_16 = derive_positive_id16(
    "holder-ser|" + inst_hex + "|" + tenant_id + "|" + next_serial_n.to_string(),
  )
  let session_16 = derive_positive_id16(
    "holder-sid|" + inst_hex + "|" + holder_id + "|ep0",
  )
  let holder_mask = @pki.COORDINATOR_LEAF_MASK | @pki.PKI_CAP_FLUSH_WRITE
  let holder_ns = @contracts.canonical_tenant_namespace(
    tenant_id,
    Some(workspace_id),
  )
  let holder_cap : @pki.CapPayload = {
    role: @pki.PkiRole::Session,
    instance_id: inst_bytes,
    tenant: Some(tenant_id),
    namespace_str: Some(holder_ns),
    session_id: Some(session_16),
    quotas,
    rules: [
      {
        tenant: Some(tenant_id),
        workspace: Some(workspace_id),
        kind: @pki.ResourceKind::Workspace,
        resource_id: None,
        mask: holder_mask,
      },
    ],
  }
  let holder_tpl : @pki.CertTemplate = {
    serial: serial_16,
    subject_id: session_16,
    issuer_cn: ca_cert.subject_cn,
    issuer_ski: ca_cert.ski,
    subject_public_key: holder_public_key,
    not_before_s: trusted_utc_s,
    not_after_s: trusted_utc_s + @pki.MAX_LIFETIME_LEAF_S,
    capabilities: holder_cap,
    permitted_uri_hosts: [],
  }
  let leaf_tbs = match @pki.build_dreamscape_tbs(holder_tpl) {
    Ok(b) => b
    Err(e) => return Err(pki_err_to_migration(e))
  }
  let leaf_sig = match
    self.vault.sign(
      owner_caller,
      tenant_rec.coordinator_ca_handle,
      @pki.SignerPurpose::CoordinatorIssueSeat,
      leaf_tbs,
    ) {
    Ok(s) => s
    Err(e) => return Err(pki_err_to_migration(e))
  }
  let leaf_der = match @pki.assemble_dreamscape_cert(leaf_tbs, leaf_sig) {
    Ok(d) => d
    Err(e) => return Err(pki_err_to_migration(e))
  }
  let leaf_chain : Array[Bytes] = [leaf_der]
  for c in tenant_rec.coordinator_ca_chain_ders {
    leaf_chain.push(c)
  }
  let verified_leaf = match
    vctx.verify_chain(
      leaf_chain,
      trusted_utc_s,
      expected_target_role=Some(@pki.PkiRole::Session),
    ) {
    Ok(v) => v
    Err(e) => return Err(pki_err_to_migration(e))
  }
  let holder_scope = verified_leaf.to_contract_scope_for_target(
    tenant_id,
    Some(workspace_id),
    @pki.ResourceKind::Workspace,
  )
  let genesis_anchor = compute_k15_genesis_anchor(
    inst_hex, tenant_id, workspace_id, holder_id,
  )
  let serial_hex = @pki.bytes_to_hex(serial_16)
  let session_hex = @pki.bytes_to_hex(session_16)
  let holder_pk_hex = @pki.bytes_to_hex(holder_public_key)
  let cert_sha = verified_leaf.leaf.der_sha256_hex
  let rec : @pki.IssuanceRecord = {
    issuer_ski_hex: @pki.bytes_to_hex(ca_cert.ski),
    serial_hex,
    session_id_hex: session_hex,
    launch_id: "bootstrap-" + tenant_id + "-" + workspace_id,
    peer_principal: "coord:" + holder_id,
    public_key_hex: holder_pk_hex,
    cert_sha256_hex: cert_sha,
    holder_epoch: 0L,
    issued_utc_s: trusted_utc_s,
    not_after_s: trusted_utc_s + @pki.MAX_LIFETIME_LEAF_S,
    issued_scope: holder_cap,
    active: true,
  }
  let lease_id = sha256_hex("lease|" + tenant_id + "|" + workspace_id + "|0|" + cert_sha)
  let delivery_digest = @pki.compute_seat_delivery_digest(
    holder_id,
    lease_id,
    str_to_utf8("genesis|" + genesis_anchor),
  )
  let holder_leaf : IssuedLeafCertificate = {
    serial_hex,
    tenant_id,
    workspace_id,
    session_id_hex: session_hex,
    seat_id: holder_id,
    peer_principal: "coord:" + holder_id,
    public_key: holder_public_key,
    public_key_hex: holder_pk_hex,
    cert_der: leaf_der,
    chain_ders: leaf_chain,
    cert_der_sha256_hex: cert_sha,
    scope: holder_scope,
    issuance_record: rec,
    lease_id,
    delivery_digest_hex: delivery_digest,
    revoked: false,
    closed: false,
  }
  let ws_rec : CliWorkspaceRecord = {
    tenant_id,
    workspace_id,
    active_holder_id: holder_id,
    active_holder_public_key: holder_public_key,
    active_holder_public_key_hex: holder_pk_hex,
    active_holder_cert_sha256_hex: cert_sha,
    holder_epoch: 0L,
    durable_anchor_head_hash: genesis_anchor,
    kg_generation: 0L,
    kg_node_count: 0,
    kg_edge_count: 0,
    stage_enabled,
    stage_origin_dir: stage_origin,
  }

  // Single atomic publication boundary (zero partial visibility on locked vault or error).
  self.serial_counter = next_serial_n
  self.tenants.set(tenant_id, tenant_rec)
  self.workspaces.set(ws_key, ws_rec)
  self.issued_leaves.set(cert_sha, holder_leaf)
  self.session_active_cert.set(session_hex, cert_sha)
  self.persisted_public_records.set(
    "tenants/" + tenant_id + "/ca_public.json",
    json_kv_obj([
      ("tenant_id", json_quote(tenant_id)),
      ("ca_der_sha256_hex", json_quote(tenant_rec.coordinator_ca_der_sha256_hex)),
      ("path_len", tenant_rec.coordinator_ca_path_len.to_string()),
      ("namespace_prefix", json_quote(tenant_rec.namespace_prefix)),
    ]),
  )
  let _ = self.audit.emit(
    tenant_id,
    workspace_id,
    master_anchor.trust_epoch,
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
/// Mints a REAL X.509 v3 DER reader-profile leaf directly from the Tenant-tier
/// Coordinator CA (`pathLen=0`) through `@pki.EnrollmentRegistry::enroll_session`
/// with:
/// - ZERO Master CA sign calls (`vault.sign_count_for_role(Master)` unchanged!)
/// - Single-use enrollment ticket enforcement
/// - Real PureEdDSA candidate key PoP verification (`DOMAIN_ENROLL_V1`)
/// - Strict reader-profile capability & quota attenuation (`PFM_READER_PROFILE_MASK`)
/// - Full X.509 v3 DER chain verification against the pinned Master anchor.
pub fn NativeCliWorkflow::run_issue_seat(
  self : NativeCliWorkflow,
  tenant_id : String,
  workspace_id : String,
  req : SeatEnrollmentRequest,
  seat_quotas : @pki.CapQuotas,
  trusted_utc_s : Int64,
) -> Result[IssuedLeafCertificate, MigrationError] {
  let master_anchor = match self.pinned_anchor {
    Some(a) => a
    None =>
      return Err(
        err_runtime("MASTER_ANCHOR_NOT_PINNED", "Master anchor is not pinned."),
      )
  }
  let inst_bytes = match self.instance_id {
    Some(b) => b
    None =>
      return Err(
        err_runtime("MASTER_ANCHOR_NOT_PINNED", "Instance ID missing."),
      )
  }
  let tenant_rec = match self.tenants.get(tenant_id) {
    Some(t) => t
    None =>
      return Err(
        err_auth("TENANT_NOT_FOUND", "Tenant CA not provisioned: " + tenant_id),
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
  let ws_rec = match self.workspaces.get(tenant_id + "/" + workspace_id) {
    Some(w) => w
    None =>
      return Err(
        err_invalid(
          "WORKSPACE_NOT_FOUND",
          "Workspace not bootstrapped: " + workspace_id,
        ),
      )
  }
  let vctx = match self.verifier_context() {
    Ok(v) => v
    Err(e) => return Err(e)
  }

  // Enforce strict reader-profile capability ceiling on seat template (`DMT-023`).
  let approved_template = match
    @pki.build_pfm_reader_seat_cap(
      inst_bytes,
      tenant_id,
      Some(workspace_id),
      req.session_id,
      seat_quotas,
    ) {
    Ok(c) => c
    Err(e) => return Err(pki_err_to_migration(e))
  }
  if !@pki.CapQuotas::attenuates_within(seat_quotas, tenant_rec.quotas) {
    return Err(
      err_quota(
        "SEAT_LIMIT_ATTENUATION_VIOLATION",
        "Requested seat resource limits exceed parent Tenant CA ceilings.",
      ),
    )
  }

  let ticket : @pki.LaunchTicket = {
    ticket_id: req.ticket_id,
    instance_id: inst_bytes,
    launch_id: req.launch_id,
    peer_principal: req.peer_principal,
    tenant_id,
    enrollment_challenge: req.enrollment_challenge,
    approved_template,
    expires_utc_s: req.ticket_expires_utc_s,
    consumed: false,
  }
  // Register ticket (idempotent check: if already registered/consumed, enroll_session rejects replay!).
  let _ = self.enrollment_registry.register_ticket(ticket)
  if req.launch_revoked {
    self.enrollment_registry.revoke_launch(req.launch_id)
  }

  let next_serial_n = self.serial_counter + 1L
  let serial_16 = derive_positive_id16(
    "seat-ser|" +
    @pki.bytes_to_hex(inst_bytes) +
    "|" +
    req.seat_id +
    "|" +
    next_serial_n.to_string(),
  )
  let coord_caller = @pki.CallerIdentity::CoordinatorHolder(
    ws_rec.active_holder_id,
  )
  let (leaf_der, rec) = match
    self.enrollment_registry.enroll_session(
      coord_caller,
      self.vault,
      tenant_rec.coordinator_ca_handle,
      @pki.SignerPurpose::CoordinatorIssueSeat,
      tenant_rec.coordinator_ca_chain_ders,
      vctx,
      req.peer_principal,
      req.enroll_body,
      req.enroll_signature,
      req.requested_scope,
      serial_16,
      trusted_utc_s,
      @pki.MAX_LIFETIME_LEAF_S,
      holder_epoch=ws_rec.holder_epoch,
    ) {
    Ok(pair) => pair
    Err(e) => return Err(pki_err_to_migration(e))
  }

  let full_chain : Array[Bytes] = [leaf_der]
  for c in tenant_rec.coordinator_ca_chain_ders {
    full_chain.push(c)
  }
  let verified_leaf = match
    vctx.verify_chain(
      full_chain,
      trusted_utc_s,
      expected_target_role=Some(@pki.PkiRole::Session),
    ) {
    Ok(v) => v
    Err(e) => return Err(pki_err_to_migration(e))
  }
  let seat_scope = verified_leaf.to_contract_scope_for_target(
    tenant_id,
    Some(workspace_id),
    @pki.ResourceKind::Workspace,
  )
  let lease_id = sha256_hex(
    "seat-lease|" +
    tenant_id +
    "|" +
    req.seat_id +
    "|" +
    rec.cert_sha256_hex,
  )
  let delivery_digest = @pki.compute_seat_delivery_digest(
    req.seat_id,
    lease_id,
    req.initial_recall_payload,
  )
  let recall_rc = @pki.verify_seat_initial_recall_delivery(
    vctx,
    full_chain,
    self.enrollment_registry,
    req.seat_id,
    tenant_id,
    Some(workspace_id),
    lease_id,
    delivery_digest,
    req.initial_recall_payload,
    trusted_utc_s,
  )
  if recall_rc != 0 {
    return Err(
      err_auth(
        "SEAT_INITIAL_RECALL_VERIFY_FAILED",
        "Initial recall delivery verification failed with exit " +
        recall_rc.to_string(),
      ),
    )
  }

  let leaf : IssuedLeafCertificate = {
    serial_hex: rec.serial_hex,
    tenant_id,
    workspace_id,
    session_id_hex: rec.session_id_hex,
    seat_id: req.seat_id,
    peer_principal: req.peer_principal,
    public_key: req.candidate_public_key,
    public_key_hex: rec.public_key_hex,
    cert_der: leaf_der,
    chain_ders: full_chain,
    cert_der_sha256_hex: rec.cert_sha256_hex,
    scope: seat_scope,
    issuance_record: rec,
    lease_id,
    delivery_digest_hex: delivery_digest,
    revoked: false,
    closed: false,
  }
  self.serial_counter = next_serial_n
  self.issued_leaves.set(rec.cert_sha256_hex, leaf)
  self.session_active_cert.set(rec.session_id_hex, rec.cert_sha256_hex)
  self.persisted_public_records.set(
    "issuance/" + rec.cert_sha256_hex + ".json",
    json_kv_obj([
      ("serial_hex", json_quote(rec.serial_hex)),
      ("tenant_id", json_quote(tenant_id)),
      ("workspace_id", json_quote(workspace_id)),
      ("seat_id", json_quote(req.seat_id)),
      ("public_key_hex", json_quote(rec.public_key_hex)),
      ("cert_der_sha256_hex", json_quote(rec.cert_sha256_hex)),
    ]),
  )
  let _ = self.audit.emit(
    tenant_id,
    workspace_id,
    master_anchor.trust_epoch,
    ws_rec.holder_epoch,
    0L,
    "cli.cert_issue_seat",
    rec.cert_sha256_hex,
    0,
  )
  Ok(leaf)
}

///|
/// Flow 4: `selune dreamscape cert transfer-holder` (`DMT-024`, `DMT-030`).
/// Certified epoch `expected_epoch -> expected_epoch + 1` transfer verified
/// strictly by real PureEdDSA signatures:
/// - Incoming coordinator MUST prove possession of `incoming_public_key` via
///   `incoming_accept_sig` over `@pki.DOMAIN_HOLDER_ACCEPT_V1` (`ed25519_verify_strict`).
/// - When `use_ca_override == false`, outgoing holder MUST sign
///   `DOMAIN_HOLDER_TRANSFER_V1` with its certified writer leaf key AND its
///   verified X.509 chain must hold `PKI_CAP_HOLDER_TRANSFER` and be active.
/// - When `use_ca_override == true`, the Tenant/Coordinator CA vault handle signs
///   the override revocation record (`SignerPurpose::TenantRevocation`).
/// - Mints a REAL X.509 v3 DER writer leaf for the incoming holder, revokes the
///   outgoing writer leaf, and advances `holder_epoch` & `durable_anchor_head_hash`.
pub fn NativeCliWorkflow::run_transfer_holder(
  self : NativeCliWorkflow,
  tenant_id : String,
  workspace_id : String,
  expected_epoch : Int64,
  expected_head_hash : String,
  incoming_holder_id : String,
  incoming_public_key : Bytes,
  incoming_accept_sig : Bytes,
  outgoing_transfer_sig : Bytes?,
  use_ca_override : Bool,
  transfer_nonce : String,
  trusted_utc_s : Int64,
) -> Result[(CliWorkspaceRecord, IssuedLeafCertificate), MigrationError] {
  let master_anchor = match self.pinned_anchor {
    Some(a) => a
    None =>
      return Err(
        err_runtime("MASTER_ANCHOR_NOT_PINNED", "Master anchor is not pinned."),
      )
  }
  let inst_bytes = match self.instance_id {
    Some(b) => b
    None =>
      return Err(
        err_runtime("MASTER_ANCHOR_NOT_PINNED", "Instance ID missing."),
      )
  }
  let inst_hex = @pki.bytes_to_hex(inst_bytes)
  if transfer_nonce.length() == 0 ||
    incoming_holder_id.length() == 0 ||
    !is_valid_sha256_hex(expected_head_hash) {
    return Err(
      err_invalid(
        "INVALID_TRANSFER_INPUT",
        "Transfer requires non-empty nonce, incoming holder ID, and 64-hex head hash.",
      ),
    )
  }
  match @pki.ed25519_validate_public_key(incoming_public_key) {
    Ok(_) => ()
    Err(e) => return Err(pki_err_to_migration(e))
  }
  if self.consumed_transfers.get(transfer_nonce) is Some(_) {
    return Err(
      err_auth(
        "TRANSFER_RECORD_REPLAYED",
        "Certified holder transfer records are strictly single-use.",
      ),
    )
  }
  let tenant_rec = match self.tenants.get(tenant_id) {
    Some(t) => t
    None =>
      return Err(err_auth("TENANT_NOT_FOUND", "Unknown tenant: " + tenant_id))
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
  if @pki.ct_bytes_eq(ws_rec.active_holder_public_key, incoming_public_key) {
    return Err(
      err_invalid(
        "TRANSFER_SAME_PUBLIC_KEY",
        "Incoming holder must present a distinct writer key.",
      ),
    )
  }

  let next_epoch = expected_epoch + 1L
  // 1. Cryptographically verify incoming holder PureEdDSA PoP (`ed25519_verify_strict`)!
  let accept_cbor = encode_holder_accept_cbor(
    inst_bytes,
    tenant_id,
    workspace_id,
    next_epoch,
    expected_head_hash,
    incoming_holder_id,
    transfer_nonce,
  )
  let accept_preimage = match
    @pki.build_domain_preimage(@pki.DOMAIN_HOLDER_ACCEPT_V1, accept_cbor) {
    Ok(p) => p
    Err(e) => return Err(pki_err_to_migration(e))
  }
  match
    @pki.ed25519_verify_strict(
      incoming_public_key,
      accept_preimage,
      incoming_accept_sig,
    ) {
    Ok(_) => ()
    Err(_) =>
      return Err(
        err_auth(
          "INCOMING_HOLDER_POP_FAILED",
          "Incoming coordinator PureEdDSA acceptance signature failed strict verification.",
        ),
      )
  }

  let outgoing_leaf = match
    self.issued_leaves.get(ws_rec.active_holder_cert_sha256_hex) {
    Some(l) => l
    None =>
      return Err(
        err_runtime(
          "OUTGOING_HOLDER_CERT_MISSING",
          "Active outgoing holder leaf record missing.",
        ),
      )
  }
  let vctx = match self.verifier_context() {
    Ok(v) => v
    Err(e) => return Err(e)
  }

  // 2. Verify authorization: outgoing holder PureEdDSA signature OR authorized CA override.
  let transfer_cbor = encode_holder_transfer_cbor(
    inst_bytes,
    tenant_id,
    workspace_id,
    expected_epoch,
    expected_head_hash,
    incoming_holder_id,
    incoming_public_key,
    transfer_nonce,
  )
  let transfer_preimage = match
    @pki.build_domain_preimage(@pki.DOMAIN_HOLDER_TRANSFER_V1, transfer_cbor) {
    Ok(p) => p
    Err(e) => return Err(pki_err_to_migration(e))
  }

  let auth_sig : Bytes = if !use_ca_override {
    if outgoing_leaf.revoked || outgoing_leaf.closed {
      return Err(
        err_auth(
          "OUTGOING_HOLDER_TRANSFER_DENIED",
          "Outgoing holder leaf is revoked or closed.",
        ),
      )
    }
    let verified_out = match
      vctx.verify_chain(
        outgoing_leaf.chain_ders,
        trusted_utc_s,
        expected_target_role=Some(@pki.PkiRole::Session),
      ) {
      Ok(v) => v
      Err(e) => return Err(pki_err_to_migration(e))
    }
    if !verified_out.authorizes_concrete(
        tenant_id,
        Some(workspace_id),
        @pki.ResourceKind::Workspace,
        None,
        @pki.PKI_CAP_HOLDER_TRANSFER,
      ) {
      return Err(
        err_auth(
          "OUTGOING_HOLDER_TRANSFER_DENIED",
          "Outgoing holder X.509 chain lacks holder:transfer capability.",
        ),
      )
    }
    match outgoing_transfer_sig {
      Some(osig) =>
        match
          @pki.ed25519_verify_strict(
            verified_out.leaf.public_key,
            transfer_preimage,
            osig,
          ) {
          Ok(_) => osig
          Err(_) =>
            return Err(
              err_auth(
                "OUTGOING_HOLDER_SIGNATURE_INVALID",
                "Outgoing holder PureEdDSA transfer signature failed strict verification.",
              ),
            )
        }
      None =>
        return Err(
          err_auth(
            "OUTGOING_HOLDER_SIGNATURE_REQUIRED",
            "Transfer without CA override requires outgoing holder PureEdDSA signature.",
          ),
        )
    }
  } else {
    let owner_caller = @pki.CallerIdentity::Owner(self.owner_principal)
    let ca_sig = match
      self.vault.sign(
        owner_caller,
        tenant_rec.coordinator_ca_handle,
        @pki.SignerPurpose::TenantRevocation,
        transfer_preimage,
      ) {
      Ok(s) => s
      Err(e) => return Err(pki_err_to_migration(e))
    }
    let ca_pk = match self.vault.public_key(tenant_rec.coordinator_ca_handle) {
      Ok(p) => p
      Err(e) => return Err(pki_err_to_migration(e))
    }
    match @pki.ed25519_verify_strict(ca_pk, transfer_preimage, ca_sig) {
      Ok(_) => ca_sig
      Err(e) => return Err(pki_err_to_migration(e))
    }
  }

  // 3. Mint REAL X.509 v3 DER writer leaf for incoming holder at epoch+1.
  self.vault.authorize_coordinator(incoming_holder_id)
  let ca_cert = match @pki.parse_dreamscape_cert(tenant_rec.coordinator_ca_der) {
    Ok(c) => c
    Err(e) => return Err(pki_err_to_migration(e))
  }
  let next_serial_n = self.serial_counter + 1L
  let serial_16 = derive_positive_id16(
    "xfer-ser|" +
    inst_hex +
    "|" +
    incoming_holder_id +
    "|" +
    next_epoch.to_string() +
    "|" +
    next_serial_n.to_string(),
  )
  let session_16 = derive_positive_id16(
    "xfer-sid|" + inst_hex + "|" + incoming_holder_id + "|" + next_epoch.to_string(),
  )
  let incoming_cap : @pki.CapPayload = {
    ..outgoing_leaf.issuance_record.issued_scope,
    session_id: Some(session_16),
  }
  let incoming_tpl : @pki.CertTemplate = {
    serial: serial_16,
    subject_id: session_16,
    issuer_cn: ca_cert.subject_cn,
    issuer_ski: ca_cert.ski,
    subject_public_key: incoming_public_key,
    not_before_s: trusted_utc_s,
    not_after_s: trusted_utc_s + @pki.MAX_LIFETIME_LEAF_S,
    capabilities: incoming_cap,
    permitted_uri_hosts: [],
  }
  let incoming_tbs = match @pki.build_dreamscape_tbs(incoming_tpl) {
    Ok(b) => b
    Err(e) => return Err(pki_err_to_migration(e))
  }
  let owner_caller = @pki.CallerIdentity::Owner(self.owner_principal)
  let incoming_sig = match
    self.vault.sign(
      owner_caller,
      tenant_rec.coordinator_ca_handle,
      @pki.SignerPurpose::CoordinatorIssueSeat,
      incoming_tbs,
    ) {
    Ok(s) => s
    Err(e) => return Err(pki_err_to_migration(e))
  }
  let incoming_der = match
    @pki.assemble_dreamscape_cert(incoming_tbs, incoming_sig) {
    Ok(d) => d
    Err(e) => return Err(pki_err_to_migration(e))
  }
  let incoming_chain : Array[Bytes] = [incoming_der]
  for c in tenant_rec.coordinator_ca_chain_ders {
    incoming_chain.push(c)
  }
  let verified_in = match
    vctx.verify_chain(
      incoming_chain,
      trusted_utc_s,
      expected_target_role=Some(@pki.PkiRole::Session),
    ) {
    Ok(v) => v
    Err(e) => return Err(pki_err_to_migration(e))
  }
  let new_head = sha256_hex(
    "k15-transfer|" +
    expected_head_hash +
    "|" +
    next_epoch.to_string() +
    "|" +
    incoming_holder_id +
    "|" +
    @pki.bytes_to_hex(auth_sig),
  )
  let serial_hex = @pki.bytes_to_hex(serial_16)
  let session_hex = @pki.bytes_to_hex(session_16)
  let incoming_pk_hex = @pki.bytes_to_hex(incoming_public_key)
  let cert_sha = verified_in.leaf.der_sha256_hex
  let rec : @pki.IssuanceRecord = {
    issuer_ski_hex: @pki.bytes_to_hex(ca_cert.ski),
    serial_hex,
    session_id_hex: session_hex,
    launch_id: "transfer-" + tenant_id + "-" + workspace_id + "-ep" + next_epoch.to_string(),
    peer_principal: "coord:" + incoming_holder_id,
    public_key_hex: incoming_pk_hex,
    cert_sha256_hex: cert_sha,
    holder_epoch: next_epoch,
    issued_utc_s: trusted_utc_s,
    not_after_s: trusted_utc_s + @pki.MAX_LIFETIME_LEAF_S,
    issued_scope: incoming_cap,
    active: true,
  }
  let lease_id = sha256_hex(
    "lease|" +
    tenant_id +
    "|" +
    workspace_id +
    "|" +
    next_epoch.to_string() +
    "|" +
    cert_sha,
  )
  let incoming_leaf : IssuedLeafCertificate = {
    serial_hex,
    tenant_id,
    workspace_id,
    session_id_hex: session_hex,
    seat_id: incoming_holder_id,
    peer_principal: "coord:" + incoming_holder_id,
    public_key: incoming_public_key,
    public_key_hex: incoming_pk_hex,
    cert_der: incoming_der,
    chain_ders: incoming_chain,
    cert_der_sha256_hex: cert_sha,
    scope: verified_in.to_contract_scope_for_target(
      tenant_id,
      Some(workspace_id),
      @pki.ResourceKind::Workspace,
    ),
    issuance_record: rec,
    lease_id,
    delivery_digest_hex: @pki.compute_seat_delivery_digest(
      incoming_holder_id,
      lease_id,
      str_to_utf8("transfer|" + new_head),
    ),
    revoked: false,
    closed: false,
  }

  // 4. Atomic commit: revoke outgoing writer leaf, advance epoch & head, consume nonce.
  self.serial_counter = next_serial_n
  self.consumed_transfers.set(transfer_nonce, true)
  self.enrollment_registry.close_or_revoke_session(outgoing_leaf.session_id_hex)
  self.issued_leaves.set(outgoing_leaf.cert_der_sha256_hex, {
    ..outgoing_leaf,
    revoked: true,
  })
  self.issued_leaves.set(cert_sha, incoming_leaf)
  self.session_active_cert.set(session_hex, cert_sha)
  let updated_ws : CliWorkspaceRecord = {
    ..ws_rec,
    active_holder_id: incoming_holder_id,
    active_holder_public_key: incoming_public_key,
    active_holder_public_key_hex: incoming_pk_hex,
    active_holder_cert_sha256_hex: cert_sha,
    holder_epoch: next_epoch,
    durable_anchor_head_hash: new_head,
  }
  self.workspaces.set(ws_key, updated_ws)
  let _ = self.audit.emit(
    tenant_id,
    workspace_id,
    master_anchor.trust_epoch,
    next_epoch,
    1L,
    "cli.cert_transfer_holder",
    new_head,
    0,
  )
  Ok((updated_ws, incoming_leaf))
}

///|
/// Close a session (mirrors `LifecycleEvent::Close`), permanently disabling renewal.
pub fn NativeCliWorkflow::close_session(
  self : NativeCliWorkflow,
  session_id_hex : String,
) -> Result[Unit, MigrationError] {
  match self.session_active_cert.get(session_id_hex) {
    Some(cert_sha) =>
      match self.issued_leaves.get(cert_sha) {
        Some(leaf) => {
          self.enrollment_registry.close_or_revoke_session(session_id_hex)
          self.issued_leaves.set(cert_sha, { ..leaf, closed: true })
          Ok(())
        }
        None =>
          Err(err_invalid("SESSION_CERT_NOT_FOUND", "Session cert missing."))
      }
    None =>
      Err(
        err_invalid("SESSION_NOT_FOUND", "Unknown session: " + session_id_hex),
      )
  }
}

///|
/// Flow 5: `selune dreamscape cert renew` (`DMT-006`, `DMT-030`, `RB-08`).
/// Routes strictly through `@pki.EnrollmentRegistry::renew_session`, verifying
/// fresh-key PureEdDSA PoP over `DOMAIN_RENEW_V1`, strict scope attenuation
/// within BOTH prior leaf and parent CA, deactivating the prior issuance record,
/// and minting a REAL X.509 v3 DER renewed leaf verified against the pinned anchor.
pub fn NativeCliWorkflow::run_renew_leaf(
  self : NativeCliWorkflow,
  prior_cert_sha256_hex : String,
  renewal_body : @pki.RenewalBody,
  renewal_signature : Bytes,
  renewed_scope : @pki.CapPayload,
  trusted_utc_s : Int64,
) -> Result[IssuedLeafCertificate, MigrationError] {
  let master_anchor = match self.pinned_anchor {
    Some(a) => a
    None =>
      return Err(
        err_runtime("MASTER_ANCHOR_NOT_PINNED", "Master anchor is not pinned."),
      )
  }
  let current = match self.issued_leaves.get(prior_cert_sha256_hex) {
    Some(l) => l
    None =>
      return Err(
        err_auth(
          "UNKNOWN_LEAF_CERT",
          "Cannot renew unrecognized certificate SHA-256.",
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
  let ws_rec = match
    self.workspaces.get(current.tenant_id + "/" + current.workspace_id) {
    Some(w) => w
    None =>
      return Err(
        err_invalid("WORKSPACE_NOT_FOUND", "Unknown workspace."),
      )
  }
  let vctx = match self.verifier_context() {
    Ok(v) => v
    Err(e) => return Err(e)
  }

  let next_serial_n = self.serial_counter + 1L
  let new_serial = derive_positive_id16(
    "renew-ser|" + prior_cert_sha256_hex + "|" + next_serial_n.to_string(),
  )
  let coord_caller = @pki.CallerIdentity::CoordinatorHolder(
    ws_rec.active_holder_id,
  )
  let (renewed_der, rec) = match
    self.enrollment_registry.renew_session(
      coord_caller,
      self.vault,
      tenant_rec.coordinator_ca_handle,
      @pki.SignerPurpose::CoordinatorIssueSeat,
      tenant_rec.coordinator_ca_chain_ders,
      vctx,
      prior_cert_sha256_hex,
      current.peer_principal,
      renewal_body,
      renewal_signature,
      new_serial,
      renewed_scope,
      trusted_utc_s,
      @pki.MAX_LIFETIME_LEAF_S,
    ) {
    Ok(pair) => pair
    Err(e) => return Err(pki_err_to_migration(e))
  }
  let full_chain : Array[Bytes] = [renewed_der]
  for c in tenant_rec.coordinator_ca_chain_ders {
    full_chain.push(c)
  }
  let verified = match
    vctx.verify_chain(
      full_chain,
      trusted_utc_s,
      expected_target_role=Some(@pki.PkiRole::Session),
    ) {
    Ok(v) => v
    Err(e) => return Err(pki_err_to_migration(e))
  }
  let fresh_pk = verified.leaf.public_key
  let renewed : IssuedLeafCertificate = {
    serial_hex: rec.serial_hex,
    tenant_id: current.tenant_id,
    workspace_id: current.workspace_id,
    session_id_hex: rec.session_id_hex,
    seat_id: current.seat_id,
    peer_principal: current.peer_principal,
    public_key: fresh_pk,
    public_key_hex: rec.public_key_hex,
    cert_der: renewed_der,
    chain_ders: full_chain,
    cert_der_sha256_hex: rec.cert_sha256_hex,
    scope: verified.to_contract_scope_for_target(
      current.tenant_id,
      Some(current.workspace_id),
      @pki.ResourceKind::Workspace,
    ),
    issuance_record: rec,
    lease_id: "", // replacement cert requires fresh recall for lease-gated effects
    delivery_digest_hex: "",
    revoked: false,
    closed: false,
  }
  self.serial_counter = next_serial_n
  self.issued_leaves.set(rec.cert_sha256_hex, renewed)
  self.session_active_cert.set(rec.session_id_hex, rec.cert_sha256_hex)
  let _ = self.audit.emit(
    current.tenant_id,
    current.workspace_id,
    master_anchor.trust_epoch,
    ws_rec.holder_epoch,
    0L,
    "cli.cert_renew",
    rec.cert_sha256_hex,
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
/// Immediately rejects legacy `--owner-ack` JSON flags (exit 3), legacy
/// `--legacy-lease` flags (exit 5), and external Python/script signer flags (exit 2).
pub fn parse_v030_cli_command(
  argv : Array[String],
) -> Result[NativeV030CliCommand, MigrationError] {
  if argv.length() == 0 {
    return Err(
      err_invalid("MISSING_SUBCOMMAND", "Expected a Dreamscape v0.3.0 command."),
    )
  }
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
