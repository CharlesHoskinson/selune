///|
/// Cross-capability Dreamscape v0.3.0 integration bridge connecting:
/// - `hoskinson/agentic_ramdisk/pki` (X.509 v3 DER / PureEdDSA / VaultSigner)
/// - `hoskinson/agentic_ramdisk/service` (PoP / SO_PEERCRED / holder transfer / provider reservations)
/// - `hoskinson/agentic_ramdisk/tenant_store` (confined workspaces / pinned KG generations / SSD fallback)
/// - `hoskinson/agentic_ramdisk/migration` (on-disk 4-workspace shadow cutover / DirectCli guard)
/// - `hoskinson/agentic_ramdisk/proofs` (SMT-proved attenuation, epoch fencing, generation publication)
///
/// Security invariant (`RB-04`): EVERY scope, capability bit, limit, namespace, and role
/// is derived strictly from `@pki.VerifiedChain::to_contract_scope_for_target(...)` or
/// `@service.DreamscapeService::enroll_verified_cert_chain(...)` with ZERO caller-supplied
/// widening parameters.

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
/// bound to the caller's OS UID and session, with ZERO namespace overrides and ZERO extra caps (`RB-04`, `RB-06`).
pub fn tenant_caller_from_verified_pki(
  verified : @pki.VerifiedChain,
  tenant : String,
  workspace : String?,
  kind : @pki.ResourceKind,
  principal_uid : Int,
  session_id : String,
  launch_id : String,
  resource_id? : String? = None,
  is_coordinator? : Bool = false,
) -> Result[@tenant_store.CallerIdentity, String] {
  if session_id.length() == 0 {
    return Err("session_id must not be empty")
  }
  if launch_id.length() == 0 {
    return Err("launch_id must not be empty")
  }
  let leaf = verified.leaf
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
    session_id,
    launch_id,
  })
}
