///|
/// Cross-capability Dreamscape v0.3.0 integration bridge connecting:
/// - `hoskinson/agentic_ramdisk/pki` (X.509 v3 DER / PureEdDSA / VaultSigner)
/// - `hoskinson/agentic_ramdisk/service` (PoP / SO_PEERCRED / holder transfer / provider reservations)
/// - `hoskinson/agentic_ramdisk/tenant_store` (confined workspaces / pinned KG generations / SSD fallback)
/// - `hoskinson/agentic_ramdisk/migration` (on-disk 4-workspace shadow cutover / DirectCli guard)
/// - `hoskinson/agentic_ramdisk/proofs` (SMT-proved attenuation, epoch fencing, generation publication)
///
/// Security invariant (`RB-04`, `N-2`): EVERY scope, capability bit, limit, namespace, role,
/// and `session_id` is derived strictly from `@pki.VerifiedChain` / `@service.DreamscapeService::enroll_verified_cert_chain(...)`
/// with ZERO caller-supplied widening parameters or caller-chosen session strings.

///|
/// Enroll a real DER certificate chain into `@service.DreamscapeService` strictly via
/// `@service.DreamscapeService::enroll_verified_cert_chain` (zero caller-built `EnrolledCert`,
/// zero injected capability bits, zero caller-supplied `is_revoker` or `is_approval_leaf`).
pub fn enroll_verified_chain_in_service(
  svc : @service.DreamscapeService,
  chain_ders : Array[Bytes],
  verifier_ctx : @pki.VerifierTrustContext,
  peer : @service.PeerCredentials,
  launch_id : String,
  now_utc_s : Int64,
  is_coordinator? : Bool = false,
) -> Result[@service.EnrolledCert, @service.ServiceDenial] {
  svc.enroll_verified_cert_chain(
    chain_ders,
    verifier_ctx,
    peer,
    launch_id,
    now_utc_s,
    is_coordinator~,
  )
}

///|
/// Project a cryptographically verified X.509 v3 Ed25519 certificate chain into a
/// `@contracts.CertScope` for ONE concrete target `(tenant, workspace, kind, resource_id)`
/// using per-rule intersection across the full verified chain (`RB-04`).
pub fn verified_scope_for_target(
  verified : @pki.VerifiedChain,
  tenant : String,
  workspace : String?,
  kind : @pki.ResourceKind,
  resource_id? : String? = None,
  is_coordinator? : Bool = false,
) -> @contracts.CertScope {
  verified.to_contract_scope_for_target(
    tenant,
    workspace,
    kind,
    resource_id~,
    is_coordinator~,
  )
}

///|
/// Bridge a cryptographically verified X.509 v3 Ed25519 certificate chain from `@pki`
/// into a `@tenant_store.CallerIdentity` for ONE concrete target `(tenant, workspace, kind)`
/// bound to the caller's OS UID (`RB-04`, `RB-06`, `N-2`):
/// - Zero caller-supplied `session_id`, zero `namespace_override`, zero `extra_caps`.
/// - For `PkiRole::Session` leaves: requires a non-empty certified `capabilities.session_id`
///   and derives `session_id` strictly as its canonical lowercase hex encoding.
/// - For CA / Approval certificates: derives a deterministic certified identity
///   `"ca:" + leaf.der_sha256_hex` from the verified certificate's DER SHA-256 digest.
pub fn tenant_caller_from_verified_pki(
  verified : @pki.VerifiedChain,
  tenant : String,
  workspace : String?,
  kind : @pki.ResourceKind,
  principal_uid : Int,
  launch_id : String,
  resource_id? : String? = None,
  is_coordinator? : Bool = false,
) -> Result[@tenant_store.CallerIdentity, String] {
  if launch_id.length() == 0 {
    return Err("launch_id must not be empty")
  }
  let leaf = verified.leaf
  let certified_session_id = match leaf.capabilities.role {
    @pki.PkiRole::Session =>
      match leaf.capabilities.session_id {
        Some(sid) =>
          if sid.length() == 0 {
            return Err(
              "verified Session leaf has empty certified capabilities.session_id",
            )
          } else {
            @pki.bytes_to_hex(sid)
          }
        None =>
          return Err(
            "verified Session leaf is missing certified capabilities.session_id",
          )
      }
    _ => "ca:" + leaf.der_sha256_hex
  }
  let scope = verified.to_contract_scope_for_target(
    tenant,
    workspace,
    kind,
    resource_id~,
    is_coordinator~,
  )
  if scope.instance_id_hex.length() != @contracts.INSTANCE_ID_HEX_LEN {
    return Err(
      "verified certificate instance_id_hex must be canonical 32-hex",
    )
  }
  Ok({
    principal_uid,
    scope,
    cert_der_sha256: leaf.der_sha256_hex,
    spki_sha256: @pki.sha256_hex(leaf.spki_der),
    session_id: certified_session_id,
    launch_id,
  })
}
