///|
/// Frozen Dreamscape v0.3.0 multi-tenant X.509 authority, tenant, wire, and audit contracts
/// (`Tasks 1.1 & 1.2`, `SOL-MULTITENANT-CA-DESIGN.md`).
/// Shared read-only across Cells 01..05 (`pki/`, `tenant_store/`, `service/`, `cmd/`, `proofs/`).

///|
pub const DREAMSCAPE_WIRE_V1 : Int = 1

///|
pub const DREAMSCAPE_WIRE_V2 : Int = 2

///|
pub const MAX_WIRE_FRAME_BYTES : Int = 1048576

///|
pub const MAX_NAMESPACE_LEN : Int = 128

///|
pub const CAP_CONTEXT_RECALL : UInt64 = 1UL << 0

///|
pub const CAP_CONTEXT_HYDRATE_READ : UInt64 = 1UL << 1

///|
pub const CAP_CONTEXT_HYDRATE_PUBLISH : UInt64 = 1UL << 2

///|
pub const CAP_KG_QUERY : UInt64 = 1UL << 3

///|
pub const CAP_KG_INGEST : UInt64 = 1UL << 4

///|
pub const CAP_CHECKPOINT : UInt64 = 1UL << 5

///|
pub const CAP_FENCE : UInt64 = 1UL << 6

///|
pub const CAP_HANDOFF : UInt64 = 1UL << 7

///|
pub const CAP_FLUSH : UInt64 = 1UL << 8

///|
pub const CAP_ISSUE_SEAT : UInt64 = 1UL << 9

///|
pub const CAP_HOLDER_TRANSFER : UInt64 = 1UL << 10

///|
pub const CAP_REVOKE : UInt64 = 1UL << 11

///|
pub const CAP_TENANT_BOOTSTRAP : UInt64 = 1UL << 12

///|
pub const CAP_CONTEXT_PIN : UInt64 = 1UL << 13

///|
pub const CAP_KG_RESET : UInt64 = 1UL << 14

///|
pub const CAP_FLUSH_DELETE : UInt64 = 1UL << 15

///|
pub const CAP_PURGE_CACHES : UInt64 = 1UL << 16

///|
pub const CAP_MOUNT_REGISTER : UInt64 = 1UL << 17

///|
pub const CAP_PLAN_APPROVE : UInt64 = 1UL << 18

///|
pub const CAP_PROVIDER_RECOVER : UInt64 = 1UL << 19

///|
pub const CAP_ALL_KNOWN_MASK : UInt64 = (1UL << 20) - 1UL

///|
pub const INSTANCE_ID_HEX_LEN : Int = 32

///|
pub fn canonical_tenant_namespace(
  tenant_id : String,
  workspace_id : String?,
) -> String {
  match workspace_id {
    Some(ws) if ws.length() > 0 => "tenant:" + tenant_id + "/" + ws
    _ => "tenant:" + tenant_id + "/*"
  }
}

///|
pub const CAP_READER_PROFILE_MASK : UInt64 = CAP_CONTEXT_RECALL |
  CAP_CONTEXT_HYDRATE_READ |
  CAP_KG_QUERY

///|
#derive(Eq, Debug)
pub(all) enum CertRole {
  MasterCa
  TeamCa
  TenantCa
  CoordinatorCa
  SessionLeaf
}

///|
#derive(Eq, Debug)
pub(all) enum DeploymentMode {
  DirectCli
  IsolatedDaemon
  Fleet
}

///|
/// Structured exit-code contract (`DMT-018`):
/// 0=ok, 1=runtime/unavailable, 2=invalid_input, 3=auth_denied, 4=quota_denied, 5=lease_freshness_denied.
#derive(Eq, Debug)
pub(all) enum DenialCode {
  RuntimeUnavailable // exit 1
  InvalidInput // exit 2
  AuthorizationDenied // exit 3
  QuotaExceeded // exit 4
  LeaseFreshnessDenied // exit 5
}

///|
pub fn DenialCode::exit_code(self : DenialCode) -> Int {
  match self {
    RuntimeUnavailable => 1
    InvalidInput => 2
    AuthorizationDenied => 3
    QuotaExceeded => 4
    LeaseFreshnessDenied => 5
  }
}

///|
#derive(Eq, Debug)
pub(all) struct TenantLimits {
  max_bytes : Int64
  max_inodes : Int64
  max_pinned_generations : Int
  max_lease_turns : Int
  max_lease_tokens : Int64
  max_lease_ttl_ms : Int64
}

///|
pub fn TenantLimits::attenuates_within(
  child : TenantLimits,
  parent : TenantLimits,
) -> Bool {
  child.max_bytes >= 0L &&
  child.max_inodes >= 0L &&
  child.max_pinned_generations >= 0 &&
  child.max_lease_turns >= 0 &&
  child.max_lease_tokens >= 0L &&
  child.max_lease_ttl_ms >= 0L &&
  child.max_bytes <= parent.max_bytes &&
  child.max_inodes <= parent.max_inodes &&
  child.max_pinned_generations <= parent.max_pinned_generations &&
  child.max_lease_turns <= parent.max_lease_turns &&
  child.max_lease_tokens <= parent.max_lease_tokens &&
  child.max_lease_ttl_ms <= parent.max_lease_ttl_ms
}

///|
#derive(Eq, Debug)
pub(all) struct CertScope {
  instance_id_hex : String
  tenant_id : String
  namespace_prefix : String
  role : CertRole
  path_len : Int
  capability_mask : UInt64
  limits : TenantLimits
  not_before_ms : Int64
  not_after_ms : Int64
}

///|
#derive(Eq, Debug)
pub(all) struct ScopedAuditReceipt {
  receipt_id : String
  tenant_id : String
  workspace_id : String
  sequence : Int64
  trust_epoch : Int64
  holder_epoch : Int64
  revocation_epoch : Int64
  action : String
  request_digest_hex : String
  outcome_code : Int
}

///|
#derive(Eq, Debug)
pub(all) enum LifecycleEvent {
  PreCompact
  PostCompact
  Disconnect
  Close
}
