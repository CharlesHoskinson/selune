///|
/// Cross-capability Dreamscape v0.3.0 integration bridge connecting:
/// - `hoskinson/agentic_ramdisk/pki` (X.509 v3 DER / PureEdDSA / VaultSigner)
/// - `hoskinson/agentic_ramdisk/service` (PoP / SO_PEERCRED / holder transfer / provider reservations)
/// - `hoskinson/agentic_ramdisk/tenant_store` (confined workspaces / pinned KG generations / SSD fallback)
/// - `hoskinson/agentic_ramdisk/migration` (4-workspace shadow migration / DirectCli guard)
/// - `hoskinson/agentic_ramdisk/proofs` (SMT-proved attenuation, epoch fencing, generation publication)

///|
/// Bridge a cryptographically verified X.509 v3 Ed25519 certificate chain from `@pki`
/// into a `@service.EnrolledCert` record using the exact DER SHA-256 fingerprint,
/// SPKI SHA-256 digest, Ed25519 public key, and projected `@contracts.CertScope`.
pub fn enrolled_cert_from_verified_pki(
  verified : @pki.VerifiedChain,
  issuer_ca_sha256_hex : String,
  peer : @service.PeerCredentials,
  launch_id : String,
  session_id_hex : String,
  extra_service_caps? : UInt64 = 0UL,
  is_approval_leaf? : Bool = false,
  is_revoker? : Bool = false,
) -> Result[@service.EnrolledCert, String] {
  let leaf = verified.leaf
  let base_scope = verified.to_contract_scope()
  let scope : @contracts.CertScope = {
    instance_id_hex: base_scope.instance_id_hex,
    tenant_id: base_scope.tenant_id,
    namespace_prefix: base_scope.namespace_prefix,
    role: base_scope.role,
    path_len: base_scope.path_len,
    capability_mask: base_scope.capability_mask | extra_service_caps,
    limits: base_scope.limits,
    not_before_ms: base_scope.not_before_ms,
    not_after_ms: base_scope.not_after_ms,
  }
  let cert_sha256_hex = leaf.der_sha256_hex
  let spki_sha256_hex = @pki.sha256_hex(leaf.spki_der)
  let issuer_ski_serial = @pki.bytes_to_hex(leaf.ski) +
    ":" +
    @pki.bytes_to_hex(leaf.serial_magnitude)
  Ok({
    cert_sha256_hex,
    spki_sha256_hex,
    public_key: leaf.public_key,
    issuer_ca_sha256_hex,
    issuer_ski_serial,
    scope,
    bound_uid: peer.uid,
    bound_gid: peer.gid,
    launch_id,
    session_id_hex,
    is_approval_leaf,
    is_revoker,
  })
}

///|
/// Bridge a cryptographically verified X.509 v3 certificate chain from `@pki`
/// into a `@tenant_store.CallerIdentity` bound to the caller's OS UID and session.
pub fn tenant_caller_from_verified_pki(
  verified : @pki.VerifiedChain,
  principal_uid : Int,
  session_id : String,
  launch_id : String,
  namespace_override? : String? = None,
  extra_caps? : UInt64 = 0UL,
) -> Result[@tenant_store.CallerIdentity, String] {
  let leaf = verified.leaf
  let base_scope = verified.to_contract_scope()
  let ns = match namespace_override {
    Some(s) => s
    None => base_scope.namespace_prefix
  }
  let scope : @contracts.CertScope = {
    instance_id_hex: base_scope.instance_id_hex,
    tenant_id: base_scope.tenant_id,
    namespace_prefix: ns,
    role: base_scope.role,
    path_len: base_scope.path_len,
    capability_mask: base_scope.capability_mask | extra_caps,
    limits: base_scope.limits,
    not_before_ms: base_scope.not_before_ms,
    not_after_ms: base_scope.not_after_ms,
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
