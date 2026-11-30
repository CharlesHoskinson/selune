///|
/// Dreamscape v0.3.0 frozen OIDs, roles, capability masks, typed selectors,
/// quotas, URI SAN / Subject DN grammar, deterministic CBOR capabilities payload,
/// strict parent->child attenuation (`DMT-005`), and `@authority_contracts` bridge.

///|
pub const OID_ED25519 : String = "1.3.101.112"

///|
pub const OID_COMMON_NAME : String = "2.5.4.3"

///|
pub const OID_SKI : String = "2.5.29.14"

///|
pub const OID_KEY_USAGE : String = "2.5.29.15"

///|
pub const OID_SAN : String = "2.5.29.17"

///|
pub const OID_BASIC_CONSTRAINTS : String = "2.5.29.19"

///|
pub const OID_NAME_CONSTRAINTS : String = "2.5.29.30"

///|
pub const OID_AKI : String = "2.5.29.35"

///|
pub const OID_EKU : String = "2.5.29.37"

///|
pub const OID_DREAMSCAPE_CAPABILITIES : String = "2.25.290601597065443059144398305514487621363"

///|
pub const OID_EKU_SESSION : String = "2.25.33864149296759060962847417945913343695"

///|
pub const OID_EKU_APPROVAL : String = "2.25.234610354163111520848377863554533343250"

///|
pub const KU_DIGITAL_SIGNATURE : Int = 1 << 0

///|
pub const KU_KEY_CERT_SIGN : Int = 1 << 5

///|
pub const KU_CRL_SIGN : Int = 1 << 6

///|
pub const KU_CA_MASK : Int = KU_DIGITAL_SIGNATURE | KU_KEY_CERT_SIGN | KU_CRL_SIGN

///|
pub const MAX_CAP_RULES : Int = 24

///|
pub const MAX_TENANT_LABEL_LEN : Int = 32

///|
pub const MAX_RESOURCE_ID_LEN : Int = 64

///|
/// Spec Section 2 capability bit assignments (bits 0..24).
pub const PKI_CAP_CONTEXT_RECALL : UInt64 = 1UL << 0

///|
pub const PKI_CAP_CONTEXT_HYDRATE : UInt64 = 1UL << 1

///|
pub const PKI_CAP_CONTEXT_FENCE : UInt64 = 1UL << 2

///|
pub const PKI_CAP_CONTEXT_PIN : UInt64 = 1UL << 3

///|
pub const PKI_CAP_KG_INGEST : UInt64 = 1UL << 4

///|
pub const PKI_CAP_KG_QUERY : UInt64 = 1UL << 5

///|
pub const PKI_CAP_KG_RESET : UInt64 = 1UL << 6

///|
pub const PKI_CAP_FLUSH_WRITE : UInt64 = 1UL << 7

///|
pub const PKI_CAP_FLUSH_DELETE : UInt64 = 1UL << 8

///|
pub const PKI_CAP_PURGE_CACHES : UInt64 = 1UL << 9

///|
pub const PKI_CAP_MOUNT_REGISTER : UInt64 = 1UL << 10

///|
pub const PKI_CAP_CERT_ISSUE : UInt64 = 1UL << 11

///|
pub const PKI_CAP_SESSION_SPAWN : UInt64 = 1UL << 12

///|
pub const PKI_CAP_SHARE_GRANT : UInt64 = 1UL << 13

///|
pub const PKI_CAP_SHARE_READ : UInt64 = 1UL << 14

///|
pub const PKI_CAP_PLAN_APPROVE : UInt64 = 1UL << 15

///|
pub const PKI_CAP_CERT_REVOKE : UInt64 = 1UL << 16

///|
pub const PKI_CAP_WORKTREE_MANAGE : UInt64 = 1UL << 17

///|
pub const PKI_CAP_WORKTREE_COMMIT : UInt64 = 1UL << 18

///|
pub const PKI_CAP_CHECKPOINT_WRITE : UInt64 = 1UL << 19

///|
pub const PKI_CAP_WORKSPACE_STAGE : UInt64 = 1UL << 20

///|
pub const PKI_CAP_WORKSPACE_READ : UInt64 = 1UL << 21

///|
pub const PKI_CAP_HOLDER_TRANSFER : UInt64 = 1UL << 22

///|
pub const PKI_CAP_CONTEXT_HANDOFF : UInt64 = 1UL << 23

///|
pub const PKI_CAP_TENANT_BOOTSTRAP : UInt64 = 1UL << 24

///|
pub const PKI_CAP_CONTEXT_HYDRATE_PUBLISH : UInt64 = 1UL << 25

///|
pub const PKI_CAP_PROVIDER_RECOVER : UInt64 = 1UL << 26

///|
pub const VALID_PKI_CAP_MASK : UInt64 = (1UL << 27) - 1UL

///|
/// Approved PFM-MUSE reader seat profile mask (`DMT-023`): recall, hydrate-read, kg:query ONLY.
pub const PFM_READER_PROFILE_MASK : UInt64 = PKI_CAP_CONTEXT_RECALL |
  PKI_CAP_CONTEXT_HYDRATE |
  PKI_CAP_KG_QUERY

///|
/// Coordinator leaf operational mask (scoped checkpoint, fence, ingest, hydrate-publish,
/// handoff, holder-transfer, provider-recover, recall, hydrate-read, query, session-spawn).
pub const COORDINATOR_LEAF_MASK : UInt64 = PFM_READER_PROFILE_MASK |
  PKI_CAP_CONTEXT_HYDRATE_PUBLISH |
  PKI_CAP_CONTEXT_FENCE |
  PKI_CAP_KG_INGEST |
  PKI_CAP_CHECKPOINT_WRITE |
  PKI_CAP_CONTEXT_HANDOFF |
  PKI_CAP_HOLDER_TRANSFER |
  PKI_CAP_PROVIDER_RECOVER |
  PKI_CAP_SESSION_SPAWN

///|
/// Initial certificate lifetime ceilings (seconds) per SOL-MULTITENANT-CA-DESIGN.md Section 2.
pub const MAX_LIFETIME_MASTER_S : Int64 = 315619200L // 10 years (incl. 3 leap days)

///|
pub const MAX_LIFETIME_TEAM_S : Int64 = 31622400L // 1 year (366 days)

///|
pub const MAX_LIFETIME_TENANT_S : Int64 = 7776000L // 90 days

///|
pub const MAX_LIFETIME_LEAF_S : Int64 = 900L // 15 minutes

///|
#derive(Eq, Debug)
pub(all) enum PkiRole {
  Master // CBOR 0
  Team // CBOR 1
  Tenant // CBOR 2 (includes Tenant-tier Coordinator CA with pathLen=0)
  Session // CBOR 3
  Approval // CBOR 4
}

///|
pub fn PkiRole::to_cbor_uint(self : PkiRole) -> UInt64 {
  match self {
    Master => 0UL
    Team => 1UL
    Tenant => 2UL
    Session => 3UL
    Approval => 4UL
  }
}

///|
pub fn PkiRole::from_cbor_uint(v : UInt64) -> Result[PkiRole, PkiError] {
  match v {
    0UL => Ok(Master)
    1UL => Ok(Team)
    2UL => Ok(Tenant)
    3UL => Ok(Session)
    4UL => Ok(Approval)
    _ => Err(PkiError::InvalidInput("unknown PkiRole code"))
  }
}

///|
pub fn PkiRole::uri_segment(self : PkiRole) -> String {
  match self {
    Master => "master"
    Team => "team"
    Tenant => "tenant"
    Session => "session"
    Approval => "approval"
  }
}

///|
pub fn PkiRole::is_ca(self : PkiRole) -> Bool {
  match self {
    Master | Team | Tenant => true
    Session | Approval => false
  }
}

///|
pub fn PkiRole::expected_path_len(self : PkiRole) -> Int? {
  match self {
    Master => Some(2)
    Team => Some(1)
    Tenant => Some(0)
    Session | Approval => None
  }
}

///|
pub fn PkiRole::max_lifetime_s(self : PkiRole) -> Int64 {
  match self {
    Master => MAX_LIFETIME_MASTER_S
    Team => MAX_LIFETIME_TEAM_S
    Tenant => MAX_LIFETIME_TENANT_S
    Session | Approval => MAX_LIFETIME_LEAF_S
  }
}

///|
/// Convert `PkiRole` to frozen `@authority_contracts.CertRole` (`is_coordinator` maps Tenant -> CoordinatorCa).
pub fn PkiRole::to_contract_role(
  self : PkiRole,
  is_coordinator? : Bool = false,
) -> @authority_contracts.CertRole {
  match self {
    Master => @authority_contracts.CertRole::MasterCa
    Team => @authority_contracts.CertRole::TeamCa
    Tenant =>
      if is_coordinator {
        @authority_contracts.CertRole::CoordinatorCa
      } else {
        @authority_contracts.CertRole::TenantCa
      }
    Session | Approval => @authority_contracts.CertRole::SessionLeaf
  }
}

///|
/// Permitted parent -> child role transitions per `DMT-004`.
/// Enforces ONLY `Master -> Tenant -> Leaf` or `Master -> Team -> Tenant -> Leaf`.
pub fn role_transition_allowed(parent : PkiRole, child : PkiRole) -> Bool {
  match (parent, child) {
    (Master, Team) => true
    (Master, Tenant) => true
    (Team, Tenant) => true
    (Tenant, Session) => true
    (Tenant, Approval) => true
    _ => false
  }
}

///|
#derive(Eq, Debug)
pub(all) enum ResourceKind {
  Tenant // 0
  Workspace // 1
  Mount // 2
  Worktree // 3
  PublishedView // 4
  Host // 5
}

///|
pub fn ResourceKind::to_cbor_uint(self : ResourceKind) -> UInt64 {
  match self {
    Tenant => 0UL
    Workspace => 1UL
    Mount => 2UL
    Worktree => 3UL
    PublishedView => 4UL
    Host => 5UL
  }
}

///|
pub fn ResourceKind::from_cbor_uint(
  v : UInt64,
) -> Result[ResourceKind, PkiError] {
  match v {
    0UL => Ok(Tenant)
    1UL => Ok(Workspace)
    2UL => Ok(Mount)
    3UL => Ok(Worktree)
    4UL => Ok(PublishedView)
    5UL => Ok(Host)
    _ => Err(PkiError::InvalidInput("unknown ResourceKind code"))
  }
}

///|
/// Six nonnegative 63-bit quota dimensions from capabilities CBOR array.
#derive(Eq, Debug)
pub(all) struct CapQuotas {
  tmpfs_bytes : Int64
  tmpfs_inodes : Int64
  ssd_bytes : Int64
  kg_nodes : Int64
  rag_nodes : Int64
  lease_ms : Int64
}

///|
pub fn CapQuotas::is_nonneg(self : CapQuotas) -> Bool {
  self.tmpfs_bytes >= 0L &&
  self.tmpfs_inodes >= 0L &&
  self.ssd_bytes >= 0L &&
  self.kg_nodes >= 0L &&
  self.rag_nodes >= 0L &&
  self.lease_ms >= 0L
}

///|
pub fn CapQuotas::attenuates_within(
  child : CapQuotas,
  parent : CapQuotas,
) -> Bool {
  child.is_nonneg() &&
  child.tmpfs_bytes <= parent.tmpfs_bytes &&
  child.tmpfs_inodes <= parent.tmpfs_inodes &&
  child.ssd_bytes <= parent.ssd_bytes &&
  child.kg_nodes <= parent.kg_nodes &&
  child.rag_nodes <= parent.rag_nodes &&
  child.lease_ms <= parent.lease_ms
}

///|
fn min_i64(a : Int64, b : Int64) -> Int64 {
  if a < b {
    a
  } else {
    b
  }
}

///|
pub fn CapQuotas::intersect(a : CapQuotas, b : CapQuotas) -> CapQuotas {
  {
    tmpfs_bytes: min_i64(a.tmpfs_bytes, b.tmpfs_bytes),
    tmpfs_inodes: min_i64(a.tmpfs_inodes, b.tmpfs_inodes),
    ssd_bytes: min_i64(a.ssd_bytes, b.ssd_bytes),
    kg_nodes: min_i64(a.kg_nodes, b.kg_nodes),
    rag_nodes: min_i64(a.rag_nodes, b.rag_nodes),
    lease_ms: min_i64(a.lease_ms, b.lease_ms),
  }
}

///|
/// Bridge `CapQuotas` to frozen `@authority_contracts.TenantLimits`.
pub fn CapQuotas::to_tenant_limits(
  self : CapQuotas,
  max_pinned_generations? : Int = 10,
  max_lease_turns? : Int = 50,
  max_lease_tokens? : Int64 = 200000L,
) -> @authority_contracts.TenantLimits {
  {
    max_bytes: self.tmpfs_bytes,
    max_inodes: self.tmpfs_inodes,
    max_pinned_generations,
    max_lease_turns,
    max_lease_tokens,
    max_lease_ttl_ms: self.lease_ms,
  }
}

///|
#derive(Eq, Debug)
pub(all) struct CapRule {
  tenant : String?
  workspace : String?
  kind : ResourceKind
  resource_id : String?
  mask : UInt64
}

///|
/// Capabilities extension payload `[1, role, instance_id, tenant, namespace, session_id, quotas, rules]`.
#derive(Eq, Debug)
pub(all) struct CapPayload {
  role : PkiRole
  instance_id : Bytes // 16 bytes
  tenant : String?
  namespace_str : String?
  session_id : Bytes? // 16 bytes for Session, None otherwise
  quotas : CapQuotas
  rules : Array[CapRule]
}

///|
/// Validate lowercase DNS label (1..32 chars, `[a-z0-9-]`, no leading/trailing `-`).
pub fn is_valid_tenant_label(s : String) -> Bool {
  let n = s.length()
  if n == 0 || n > MAX_TENANT_LABEL_LEN {
    return false
  }
  for i = 0; i < n; i = i + 1 {
    let c = s[i].to_int()
    let is_alnum = (c >= 97 && c <= 122) || (c >= 48 && c <= 57)
    let is_hyphen = c == 45
    if !is_alnum && !is_hyphen {
      return false
    }
    if is_hyphen && (i == 0 || i == n - 1) {
      return false
    }
  }
  true
}

///|
/// Validate ASCII workspace/resource ID: `[A-Za-z0-9_-][A-Za-z0-9_.-]{0,63}`.
pub fn is_valid_resource_id(s : String) -> Bool {
  let n = s.length()
  if n == 0 || n > MAX_RESOURCE_ID_LEN {
    return false
  }
  let c0 = s[0].to_int()
  let first_ok = (c0 >= 65 && c0 <= 90) ||
    (c0 >= 97 && c0 <= 122) ||
    (c0 >= 48 && c0 <= 57) ||
    c0 == 95 ||
    c0 == 45
  if !first_ok {
    return false
  }
  for i = 1; i < n; i = i + 1 {
    let c = s[i].to_int()
    let ok = (c >= 65 && c <= 90) ||
      (c >= 97 && c <= 122) ||
      (c >= 48 && c <= 57) ||
      c == 95 ||
      c == 45 ||
      c == 46
    if !ok {
      return false
    }
  }
  true
}

///|
/// Parse namespace `"tenant:<tenant>/*"` or `"tenant:<tenant>/<workspace>"` -> `(tenant, workspace_opt)`.
pub fn parse_namespace(ns : String) -> Result[(String, String?), PkiError] {
  if ns.length() > @authority_contracts.MAX_NAMESPACE_LEN {
    return Err(PkiError::SizeLimitExceeded("namespace exceeds 128 chars"))
  }
  if ns.length() < 10 {
    return Err(PkiError::InvalidInput("namespace too short"))
  }
  let prefix = "tenant:"
  for i = 0; i < 7; i = i + 1 {
    if ns[i] != prefix[i] {
      return Err(PkiError::InvalidInput("namespace must start with tenant:"))
    }
  }
  let mut slash_idx = -1
  for i = 7; i < ns.length(); i = i + 1 {
    if ns[i].to_int() == 47 {
      if slash_idx >= 0 {
        return Err(PkiError::InvalidInput("namespace has multiple slashes"))
      }
      slash_idx = i
    }
  }
  if slash_idx <= 7 || slash_idx == ns.length() - 1 {
    return Err(PkiError::InvalidInput("malformed tenant/workspace namespace"))
  }
  let t_sb = StringBuilder()
  for i = 7; i < slash_idx; i = i + 1 {
    t_sb.write_char(Int::unsafe_to_char(ns[i].to_int()))
  }
  let tenant = t_sb.to_string()
  if !is_valid_tenant_label(tenant) {
    return Err(PkiError::InvalidInput("invalid tenant label in namespace"))
  }
  let w_sb = StringBuilder()
  for i = slash_idx + 1; i < ns.length(); i = i + 1 {
    w_sb.write_char(Int::unsafe_to_char(ns[i].to_int()))
  }
  let rest = w_sb.to_string()
  if rest == "*" {
    Ok((tenant, None))
  } else if is_valid_resource_id(rest) {
    Ok((tenant, Some(rest)))
  } else {
    Err(PkiError::InvalidInput("invalid workspace segment in namespace"))
  }
}

///|
/// Format exact Subject DN Common Name: `dmt-<role>-<id-hex>`.
pub fn format_subject_cn(role : PkiRole, id_hex : String) -> String {
  "dmt-" + role.uri_segment() + "-" + id_hex
}

///|
/// Format exact Dreamscape URI host for Name Constraints & SAN.
pub fn format_uri_host(instance_hex : String, tenant : String?) -> String {
  match tenant {
    None => instance_hex + ".dreamscape.invalid"
    Some(t) => t + "." + instance_hex + ".dreamscape.invalid"
  }
}

///|
/// Format exact Dreamscape URI SAN:
/// `dreamscape://<host>/<role>/<id-hex>`
pub fn format_dreamscape_uri(
  instance_hex : String,
  tenant : String?,
  role : PkiRole,
  id_hex : String,
) -> String {
  "dreamscape://" +
  format_uri_host(instance_hex, tenant) +
  "/" +
  role.uri_segment() +
  "/" +
  id_hex
}

///|
/// Validate Dreamscape URI SAN strictly (no userinfo, port, query, fragment, percent escapes,
/// or alternate slash conventions). Returns `(host, tenant_opt, instance_hex, role_seg, id_hex)`.
pub fn parse_dreamscape_uri(
  uri : String,
) -> Result[(String, String?, String, String, String), PkiError] {
  // Reject forbidden URI punctuation upfront.
  for i = 0; i < uri.length(); i = i + 1 {
    let c = uri[i].to_int()
    if c <= 0x20 || c >= 0x7f || c == 64 || c == 63 || c == 35 || c == 37 {
      return Err(
        PkiError::InvalidInput("forbidden character/escape in Dreamscape URI"),
      )
    }
  }
  let scheme = "dreamscape://"
  if uri.length() <= scheme.length() {
    return Err(PkiError::InvalidInput("URI too short"))
  }
  for i = 0; i < scheme.length(); i = i + 1 {
    if uri[i] != scheme[i] {
      return Err(PkiError::InvalidInput("URI must use dreamscape:// scheme"))
    }
  }
  let rest_start = scheme.length()
  // Reject any ':' after scheme (port forbidden!).
  for i = rest_start; i < uri.length(); i = i + 1 {
    if uri[i].to_int() == 58 {
      return Err(PkiError::InvalidInput("port forbidden in Dreamscape URI"))
    }
  }
  // Split remaining by '/' into exact 3 parts: [host, role, id_hex].
  let segs : Array[String] = []
  let mut cur = StringBuilder()
  for i = rest_start; i < uri.length(); i = i + 1 {
    if uri[i].to_int() == 47 {
      segs.push(cur.to_string())
      cur = StringBuilder()
    } else {
      cur.write_char(Int::unsafe_to_char(uri[i].to_int()))
    }
  }
  segs.push(cur.to_string())
  if segs.length() != 3 {
    return Err(
      PkiError::InvalidInput("Dreamscape URI must have exact /host/role/id shape"),
    )
  }
  let host = segs[0]
  let role_seg = segs[1]
  let id_hex = segs[2]
  if !is_exact_lower_hex(id_hex, 32) {
    return Err(PkiError::InvalidInput("Dreamscape URI id must be 32 lowercase hex"))
  }
  let suffix = ".dreamscape.invalid"
  if host.length() <= suffix.length() {
    return Err(PkiError::InvalidInput("invalid Dreamscape URI host"))
  }
  let host_prefix_len = host.length() - suffix.length()
  for i = 0; i < suffix.length(); i = i + 1 {
    if host[host_prefix_len + i] != suffix[i] {
      return Err(
        PkiError::InvalidInput("Dreamscape URI host must end with .dreamscape.invalid"),
      )
    }
  }
  // Split host prefix by '.'
  let labels : Array[String] = []
  let mut lcur = StringBuilder()
  for i = 0; i < host_prefix_len; i = i + 1 {
    if host[i].to_int() == 46 {
      labels.push(lcur.to_string())
      lcur = StringBuilder()
    } else {
      lcur.write_char(Int::unsafe_to_char(host[i].to_int()))
    }
  }
  labels.push(lcur.to_string())
  if labels.length() == 1 {
    let inst = labels[0]
    if !is_exact_lower_hex(inst, 32) {
      return Err(PkiError::InvalidInput("invalid instance-hex in URI host"))
    }
    if role_seg != "master" && role_seg != "team" {
      return Err(
        PkiError::InvalidInput("non-tenant URI host only allowed for master/team"),
      )
    }
    Ok((host, None, inst, role_seg, id_hex))
  } else if labels.length() == 2 {
    let tenant = labels[0]
    let inst = labels[1]
    if !is_valid_tenant_label(tenant) || !is_exact_lower_hex(inst, 32) {
      return Err(PkiError::InvalidInput("invalid tenant.instance-hex in URI host"))
    }
    if role_seg != "tenant" && role_seg != "session" && role_seg != "approval" {
      return Err(
        PkiError::InvalidInput("tenant URI host only allowed for tenant/session/approval"),
      )
    }
    Ok((host, Some(tenant), inst, role_seg, id_hex))
  } else {
    Err(PkiError::InvalidInput("too many host labels in Dreamscape URI"))
  }
}

///|
/// Encode one `CapRule` into canonical CBOR `[tenant, workspace, kind, resource_id, mask]`.
pub fn encode_cap_rule_cbor(r : CapRule) -> CborVal {
  let t_val = match r.tenant {
    Some(s) => CborVal::Text(s)
    None => CborVal::Null
  }
  let w_val = match r.workspace {
    Some(s) => CborVal::Text(s)
    None => CborVal::Null
  }
  let rid_val = match r.resource_id {
    Some(s) => CborVal::Text(s)
    None => CborVal::Null
  }
  CborVal::Arr([
    t_val,
    w_val,
    CborVal::Uint(r.kind.to_cbor_uint()),
    rid_val,
    CborVal::Uint(r.mask),
  ])
}

///|
/// Sort a rule list into canonical byte order (deterministic CBOR bytes), rejecting duplicates.
pub fn sort_cap_rules_canonical(
  rules : Array[CapRule],
) -> Result[Array[CapRule], PkiError] {
  if rules.length() > MAX_CAP_RULES {
    return Err(PkiError::SizeLimitExceeded("rules exceed max 24"))
  }
  let pairs : Array[(Bytes, CapRule)] = []
  for r in rules {
    pairs.push((cbor_encode(encode_cap_rule_cbor(r)), r))
  }
  // Insertion sort (at most 24 elements, deterministic and zero alloc overhead).
  for i = 1; i < pairs.length(); i = i + 1 {
    let key = pairs[i]
    let mut j = i - 1
    while j >= 0 && compare_bytes(pairs[j].0, key.0) > 0 {
      pairs[j + 1] = pairs[j]
      j = j - 1
    }
    pairs[j + 1] = key
  }
  let out : Array[CapRule] = []
  for i = 0; i < pairs.length(); i = i + 1 {
    if i > 0 && ct_bytes_eq(pairs[i - 1].0, pairs[i].0) {
      return Err(PkiError::InvalidInput("duplicate capability rule"))
    }
    out.push(pairs[i].1)
  }
  Ok(out)
}

///|
/// Validate a single `CapRule` against resource-kind grammar and certificate role/namespace.
pub fn validate_cap_rule(
  role : PkiRole,
  cert_tenant : String?,
  cert_ns_ws : String?,
  r : CapRule,
) -> Result[Unit, PkiError] {
  if (r.mask & VALID_PKI_CAP_MASK.lnot()) != 0UL {
    return Err(PkiError::InvalidInput("unknown capability bit in rule mask"))
  }
  // `cert:issue` applies ONLY to CA roles.
  if !role.is_ca() && (r.mask & PKI_CAP_CERT_ISSUE) != 0UL {
    return Err(
      PkiError::AttenuationViolation("cert:issue forbidden on non-CA leaf"),
    )
  }
  // Approval leaf may only carry plan:approve.
  if role == PkiRole::Approval && (r.mask & PKI_CAP_PLAN_APPROVE.lnot()) != 0UL {
    return Err(
      PkiError::AttenuationViolation(
        "Approval leaf cannot hold non-approval capability bits",
      ),
    )
  }
  // Validate selector strings.
  match r.tenant {
    Some(t) =>
      if !is_valid_tenant_label(t) {
        return Err(PkiError::InvalidInput("invalid tenant label in rule"))
      }
    None =>
      if role != PkiRole::Master {
        return Err(
          PkiError::AttenuationViolation(
            "null tenant wildcard only permitted on Master",
          ),
        )
      }
  }
  match r.workspace {
    Some(w) =>
      if !is_valid_resource_id(w) {
        return Err(PkiError::InvalidInput("invalid workspace id in rule"))
      }
    None => ()
  }
  match r.resource_id {
    Some(rid) =>
      if !is_valid_resource_id(rid) {
        return Err(PkiError::InvalidInput("invalid resource id in rule"))
      }
    None => ()
  }
  // Enforce field presence by ResourceKind.
  match r.kind {
    Tenant =>
      if r.workspace != None || r.resource_id != None {
        return Err(
          PkiError::InvalidInput("Tenant rule forbids workspace/resource_id"),
        )
      }
    Workspace =>
      if r.resource_id != None {
        return Err(
          PkiError::InvalidInput("Workspace rule forbids resource_id"),
        )
      }
    Mount =>
      if r.workspace != None {
        return Err(PkiError::InvalidInput("Mount rule forbids workspace"))
      }
    Host => {
      if r.workspace != None {
        return Err(PkiError::InvalidInput("Host rule forbids workspace"))
      }
      if !role.is_ca() {
        return Err(
          PkiError::AttenuationViolation("Host rules reserved to host/CA policy"),
        )
      }
    }
    Worktree | PublishedView => ()
  }
  // Validate rule against cert tenant and namespace.
  match cert_tenant {
    Some(ct) =>
      match r.tenant {
        Some(rt) =>
          if rt != ct {
            return Err(
              PkiError::AttenuationViolation(
                "rule tenant mismatches certificate tenant",
              ),
            )
          }
        None =>
          return Err(
            PkiError::AttenuationViolation(
              "tenant-scoped certificate cannot hold wildcard tenant rule",
            ),
          )
      }
    None => ()
  }
  match cert_ns_ws {
    Some(cws) =>
      match r.kind {
        Workspace | Worktree | PublishedView =>
          match r.workspace {
            Some(rws) =>
              if rws != cws {
                return Err(
                  PkiError::AttenuationViolation(
                    "rule workspace mismatches certificate namespace workspace",
                  ),
                )
              }
            None =>
              return Err(
                PkiError::AttenuationViolation(
                  "workspace-scoped certificate cannot hold wildcard workspace rule",
                ),
              )
          }
        Tenant | Mount | Host => ()
      }
    None => ()
  }
  Ok(())
}

///|
/// Validate full `CapPayload` structure, role invariants, quotas, namespace, and canonical rule sorting.
pub fn validate_cap_payload(cap : CapPayload) -> Result[Unit, PkiError] {
  if cap.instance_id.length() != 16 {
    return Err(PkiError::InvalidInput("instance_id must be 16 bytes"))
  }
  if !cap.quotas.is_nonneg() {
    return Err(PkiError::InvalidInput("quotas must be non-negative 63-bit ints"))
  }
  if cap.rules.length() > MAX_CAP_RULES {
    return Err(PkiError::SizeLimitExceeded("rules exceed max 24"))
  }
  let mut cert_ns_ws : String? = None
  match cap.role {
    Master | Team => {
      if cap.tenant != None || cap.namespace_str != None || cap.session_id != None {
        return Err(
          PkiError::InvalidInput(
            "Master/Team cert must have null tenant, namespace, and session_id",
          ),
        )
      }
    }
    Tenant => {
      if cap.session_id != None {
        return Err(PkiError::InvalidInput("Tenant CA must have null session_id"))
      }
      let t = match cap.tenant {
        Some(v) => v
        None =>
          return Err(PkiError::InvalidInput("Tenant CA requires tenant label"))
      }
      if !is_valid_tenant_label(t) {
        return Err(PkiError::InvalidInput("invalid tenant label"))
      }
      let ns = match cap.namespace_str {
        Some(v) => v
        None => return Err(PkiError::InvalidInput("Tenant CA requires namespace"))
      }
      let (ns_t, ns_ws) = match parse_namespace(ns) {
        Ok(p) => p
        Err(e) => return Err(e)
      }
      if ns_t != t {
        return Err(PkiError::InvalidInput("namespace tenant mismatch"))
      }
      cert_ns_ws = ns_ws
    }
    Session => {
      let sid = match cap.session_id {
        Some(v) => v
        None => return Err(PkiError::InvalidInput("Session leaf requires session_id"))
      }
      if sid.length() != 16 {
        return Err(PkiError::InvalidInput("session_id must be 16 bytes"))
      }
      let t = match cap.tenant {
        Some(v) => v
        None => return Err(PkiError::InvalidInput("Session leaf requires tenant"))
      }
      if !is_valid_tenant_label(t) {
        return Err(PkiError::InvalidInput("invalid tenant label"))
      }
      let ns = match cap.namespace_str {
        Some(v) => v
        None => return Err(PkiError::InvalidInput("Session leaf requires namespace"))
      }
      let (ns_t, ns_ws) = match parse_namespace(ns) {
        Ok(p) => p
        Err(e) => return Err(e)
      }
      if ns_t != t {
        return Err(PkiError::InvalidInput("namespace tenant mismatch"))
      }
      cert_ns_ws = ns_ws
    }
    Approval => {
      if cap.session_id != None {
        return Err(
          PkiError::InvalidInput("Approval leaf must have null session_id"),
        )
      }
      let t = match cap.tenant {
        Some(v) => v
        None => return Err(PkiError::InvalidInput("Approval leaf requires tenant"))
      }
      if !is_valid_tenant_label(t) {
        return Err(PkiError::InvalidInput("invalid tenant label"))
      }
      let ns = match cap.namespace_str {
        Some(v) => v
        None =>
          return Err(PkiError::InvalidInput("Approval leaf requires namespace"))
      }
      let (ns_t, ns_ws) = match parse_namespace(ns) {
        Ok(p) => p
        Err(e) => return Err(e)
      }
      if ns_t != t {
        return Err(PkiError::InvalidInput("namespace tenant mismatch"))
      }
      cert_ns_ws = ns_ws
      // Approval leaf MUST carry plan:approve in at least one rule.
      let mut has_approve = false
      for r in cap.rules {
        if (r.mask & PKI_CAP_PLAN_APPROVE) != 0UL {
          has_approve = true
        }
      }
      if !has_approve {
        return Err(
          PkiError::AttenuationViolation("Approval leaf must grant plan:approve"),
        )
      }
    }
  }
  let mut prev_enc : Bytes? = None
  for r in cap.rules {
    match validate_cap_rule(cap.role, cap.tenant, cert_ns_ws, r) {
      Err(e) => return Err(e)
      Ok(_) => ()
    }
    let enc = cbor_encode(encode_cap_rule_cbor(r))
    match prev_enc {
      Some(p) =>
        if compare_bytes(p, enc) >= 0 {
          return Err(
            PkiError::CborNonCanonical(
              "capability rules must be strictly sorted by deterministic CBOR bytes",
            ),
          )
        }
      None => ()
    }
    prev_enc = Some(enc)
  }
  Ok(())
}

///|
/// Encode validated `CapPayload` to deterministic CBOR bytes.
pub fn encode_cap_payload_cbor(cap : CapPayload) -> Result[Bytes, PkiError] {
  match validate_cap_payload(cap) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let t_val = match cap.tenant {
    Some(s) => CborVal::Text(s)
    None => CborVal::Null
  }
  let ns_val = match cap.namespace_str {
    Some(s) => CborVal::Text(s)
    None => CborVal::Null
  }
  let sid_val = match cap.session_id {
    Some(b) => CborVal::ByteStr(b)
    None => CborVal::Null
  }
  let q_val = CborVal::Arr([
    CborVal::Uint(cap.quotas.tmpfs_bytes.reinterpret_as_uint64()),
    CborVal::Uint(cap.quotas.tmpfs_inodes.reinterpret_as_uint64()),
    CborVal::Uint(cap.quotas.ssd_bytes.reinterpret_as_uint64()),
    CborVal::Uint(cap.quotas.kg_nodes.reinterpret_as_uint64()),
    CborVal::Uint(cap.quotas.rag_nodes.reinterpret_as_uint64()),
    CborVal::Uint(cap.quotas.lease_ms.reinterpret_as_uint64()),
  ])
  let rules_arr : Array[CborVal] = []
  for r in cap.rules {
    rules_arr.push(encode_cap_rule_cbor(r))
  }
  let root = CborVal::Arr([
    CborVal::Uint(1UL),
    CborVal::Uint(cap.role.to_cbor_uint()),
    CborVal::ByteStr(cap.instance_id),
    t_val,
    ns_val,
    sid_val,
    q_val,
    CborVal::Arr(rules_arr),
  ])
  Ok(cbor_encode(root))
}

///|
fn cbor_as_nonneg_i64(v : CborVal) -> Result[Int64, PkiError] {
  match v {
    CborVal::Uint(u) =>
      if u > 0x7fffffffffffffffUL {
        Err(PkiError::InvalidInput("quota exceeds 63-bit integer ceiling"))
      } else {
        Ok(u.reinterpret_as_int64())
      }
    _ => Err(PkiError::CborNonCanonical("expected unsigned integer in CBOR"))
  }
}

///|
fn cbor_as_opt_text(v : CborVal) -> Result[String?, PkiError] {
  match v {
    CborVal::Null => Ok(None)
    CborVal::Text(s) => Ok(Some(s))
    _ => Err(PkiError::CborNonCanonical("expected text or null in CBOR"))
  }
}

///|
/// Decode and validate deterministic CBOR `CapPayload`.
pub fn decode_cap_payload_cbor(raw : Bytes) -> Result[CapPayload, PkiError] {
  let root = match cbor_decode_canonical(raw) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let arr = match root {
    CborVal::Arr(a) => a
    _ =>
      return Err(
        PkiError::CborNonCanonical("capabilities payload must be CBOR array"),
      )
  }
  if arr.length() != 8 {
    return Err(
      PkiError::CborNonCanonical("capabilities payload must have 8 elements"),
    )
  }
  match arr[0] {
    CborVal::Uint(1UL) => ()
    _ => return Err(PkiError::CborNonCanonical("unsupported capabilities version"))
  }
  let role = match arr[1] {
    CborVal::Uint(r) =>
      match PkiRole::from_cbor_uint(r) {
        Ok(v) => v
        Err(e) => return Err(e)
      }
    _ => return Err(PkiError::CborNonCanonical("role must be uint"))
  }
  let instance_id = match arr[2] {
    CborVal::ByteStr(b) => b
    _ => return Err(PkiError::CborNonCanonical("instance_id must be bytes"))
  }
  let tenant = match cbor_as_opt_text(arr[3]) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let namespace_str = match cbor_as_opt_text(arr[4]) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let session_id = match arr[5] {
    CborVal::Null => None
    CborVal::ByteStr(b) => Some(b)
    _ => return Err(PkiError::CborNonCanonical("session_id must be bytes or null"))
  }
  let q_arr = match arr[6] {
    CborVal::Arr(a) => a
    _ => return Err(PkiError::CborNonCanonical("quotas must be 6-element array"))
  }
  if q_arr.length() != 6 {
    return Err(PkiError::CborNonCanonical("quotas must have 6 elements"))
  }
  let tmpfs_bytes = match cbor_as_nonneg_i64(q_arr[0]) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let tmpfs_inodes = match cbor_as_nonneg_i64(q_arr[1]) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let ssd_bytes = match cbor_as_nonneg_i64(q_arr[2]) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let kg_nodes = match cbor_as_nonneg_i64(q_arr[3]) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let rag_nodes = match cbor_as_nonneg_i64(q_arr[4]) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let lease_ms = match cbor_as_nonneg_i64(q_arr[5]) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let r_arr = match arr[7] {
    CborVal::Arr(a) => a
    _ => return Err(PkiError::CborNonCanonical("rules must be array"))
  }
  if r_arr.length() > MAX_CAP_RULES {
    return Err(PkiError::SizeLimitExceeded("rules exceed max 24"))
  }
  let rules : Array[CapRule] = []
  for item in r_arr {
    let ra = match item {
      CborVal::Arr(a) => a
      _ => return Err(PkiError::CborNonCanonical("rule must be 5-element array"))
    }
    if ra.length() != 5 {
      return Err(PkiError::CborNonCanonical("rule must have 5 elements"))
    }
    let rt = match cbor_as_opt_text(ra[0]) {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    let rw = match cbor_as_opt_text(ra[1]) {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    let rk = match ra[2] {
      CborVal::Uint(k) =>
        match ResourceKind::from_cbor_uint(k) {
          Ok(v) => v
          Err(e) => return Err(e)
        }
      _ => return Err(PkiError::CborNonCanonical("rule kind must be uint"))
    }
    let rrid = match cbor_as_opt_text(ra[3]) {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    let rmask = match ra[4] {
      CborVal::Uint(m) => m
      _ => return Err(PkiError::CborNonCanonical("rule mask must be uint"))
    }
    rules.push({ tenant: rt, workspace: rw, kind: rk, resource_id: rrid, mask: rmask })
  }
  let payload : CapPayload = {
    role,
    instance_id,
    tenant,
    namespace_str,
    session_id,
    quotas: {
      tmpfs_bytes,
      tmpfs_inodes,
      ssd_bytes,
      kg_nodes,
      rag_nodes,
      lease_ms,
    },
    rules,
  }
  match validate_cap_payload(payload) {
    Err(e) => return Err(e)
    Ok(_) => Ok(payload)
  }
}

///|
/// Check whether child namespace fits inside parent namespace (`DMT-005`).
pub fn namespace_attenuates(
  child_ns : String?,
  parent_ns : String?,
) -> Result[Bool, PkiError] {
  match (parent_ns, child_ns) {
    (None, _) => Ok(true) // Master/Team parent (Team further bounded by Name Constraints)
    (Some(_), None) => Ok(false) // Tenant-scoped parent cannot authorize unscoped child
    (Some(p_str), Some(c_str)) => {
      let (pt, pws) = match parse_namespace(p_str) {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      let (ct, cws) = match parse_namespace(c_str) {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      if pt != ct {
        return Ok(false)
      }
      match (pws, cws) {
        (None, _) => Ok(true) // parent `tenant:t/*` permits `tenant:t/*` or `tenant:t/ws`
        (Some(pw), Some(cw)) => Ok(pw == cw)
        (Some(_), None) => Ok(false) // child `/*` exceeds parent `/ws`
      }
    }
  }
}

///|
fn opt_selector_subsumes(parent : String?, child : String?) -> Bool {
  match (parent, child) {
    (None, _) => true
    (Some(p), Some(c)) => p == c
    (Some(_), None) => false
  }
}

///|
/// Return true iff `parent` rule's resource scope completely subsumes `child` rule's scope.
pub fn cap_rule_scope_subsumes(parent : CapRule, child : CapRule) -> Bool {
  parent.kind == child.kind &&
  opt_selector_subsumes(parent.tenant, child.tenant) &&
  opt_selector_subsumes(parent.workspace, child.workspace) &&
  opt_selector_subsumes(parent.resource_id, child.resource_id)
}

///|
/// Verify every child rule fits within parent rules of the same `ResourceKind`,
/// scope, and capability mask (`DMT-005`).
pub fn rules_attenuate(
  child_rules : Array[CapRule],
  parent_rules : Array[CapRule],
) -> Bool {
  for cr in child_rules {
    let mut covered_mask : UInt64 = 0UL
    let mut has_subsuming_scope = false
    for pr in parent_rules {
      if cap_rule_scope_subsumes(pr, cr) {
        has_subsuming_scope = true
        covered_mask = covered_mask | pr.mask
      }
    }
    if !has_subsuming_scope {
      return false
    }
    if (cr.mask & covered_mask) != cr.mask {
      return false
    }
  }
  true
}

///|
/// Full parent -> child capability payload attenuation check (`DMT-005`).
pub fn check_cap_attenuation(
  child : CapPayload,
  parent : CapPayload,
) -> Result[Unit, PkiError] {
  if !ct_bytes_eq(child.instance_id, parent.instance_id) {
    return Err(
      PkiError::AttenuationViolation("child instance_id differs from parent"),
    )
  }
  if !role_transition_allowed(parent.role, child.role) {
    return Err(PkiError::InvalidRoleOrder("disallowed parent->child role order"))
  }
  match (parent.tenant, child.tenant) {
    (Some(pt), Some(ct)) =>
      if pt != ct {
        return Err(
          PkiError::AttenuationViolation("child tenant exceeds parent tenant"),
        )
      }
    (Some(_), None) =>
      return Err(
        PkiError::AttenuationViolation("child missing tenant bound by parent"),
      )
    (None, _) => ()
  }
  let ns_ok = match namespace_attenuates(child.namespace_str, parent.namespace_str) {
    Ok(b) => b
    Err(e) => return Err(e)
  }
  if !ns_ok {
    return Err(
      PkiError::AttenuationViolation("child namespace exceeds parent namespace"),
    )
  }
  if !CapQuotas::attenuates_within(child.quotas, parent.quotas) {
    return Err(
      PkiError::AttenuationViolation("child quotas exceed parent quotas"),
    )
  }
  if !rules_attenuate(child.rules, parent.rules) {
    return Err(
      PkiError::AttenuationViolation(
        "child capability rules or masks exceed parent authority",
      ),
    )
  }
  Ok(())
}

///|
/// Compute the exact effective PKI capability mask authorized by `cap` for one concrete
/// `(tenant, workspace, kind, resource_id)` target using per-rule subsumption (`RB-04`).
/// Returns `0UL` when the target falls outside `cap`'s tenant/namespace or lacks a matching rule.
pub fn cap_effective_mask_for_target(
  cap : CapPayload,
  tenant : String,
  workspace : String?,
  kind : ResourceKind,
  resource_id : String?,
) -> UInt64 {
  // Check concrete target presence by kind.
  match kind {
    Tenant => if workspace != None || resource_id != None { return 0UL }
    Workspace => if workspace == None || resource_id != None { return 0UL }
    Mount | Host => if workspace != None || resource_id == None { return 0UL }
    Worktree | PublishedView =>
      if workspace == None || resource_id == None {
        return 0UL
      }
  }
  // Enforce certificate-level tenant and namespace confinement.
  match cap.tenant {
    Some(ct) => if ct != tenant { return 0UL }
    None => ()
  }
  match cap.namespace_str {
    Some(ns) =>
      match parse_namespace(ns) {
        Ok((ns_t, ns_ws)) => {
          if ns_t != tenant {
            return 0UL
          }
          match (ns_ws, workspace) {
            (Some(cws), Some(tws)) => if cws != tws { return 0UL }
            (Some(_), None) =>
              match kind {
                Workspace | Worktree | PublishedView => return 0UL
                Tenant | Mount | Host => ()
              }
            (None, _) => ()
          }
        }
        Err(_) => return 0UL
      }
    None => ()
  }
  let probe : CapRule = {
    tenant: Some(tenant),
    workspace,
    kind,
    resource_id,
    mask: 0UL,
  }
  let mut effective : UInt64 = 0UL
  for r in cap.rules {
    if cap_rule_scope_subsumes(r, probe) {
      effective = effective | r.mask
    }
  }
  effective & VALID_PKI_CAP_MASK
}

///|
/// Check whether a verified `CapPayload` authorizes a concrete operation bit on a concrete target.
pub fn cap_authorizes_concrete(
  cap : CapPayload,
  tenant : String,
  workspace : String?,
  kind : ResourceKind,
  resource_id : String?,
  required_bit : UInt64,
) -> Bool {
  if (required_bit & VALID_PKI_CAP_MASK.lnot()) != 0UL || required_bit == 0UL {
    return false
  }
  let effective = cap_effective_mask_for_target(
    cap, tenant, workspace, kind, resource_id,
  )
  (effective & required_bit) == required_bit
}

///|
/// Compute the sound ambient mask valid across the certificate's ENTIRE declared namespace (`RB-04`).
/// Never unions masks across distinct workspaces: only rules whose scope covers the certificate's
/// full namespace participate, and multiple such rules are combined by intersection (`&`).
/// For multi-workspace or per-resource authorization, callers MUST use `to_contract_scope_for_target`
/// or `cap_authorizes_concrete`.
pub fn cap_safe_scope_mask(cap : CapPayload) -> UInt64 {
  if cap.rules.length() == 0 {
    return 0UL
  }
  let cert_ns_ws : String? = match cap.namespace_str {
    Some(ns) =>
      match parse_namespace(ns) {
        Ok((_, ws)) => ws
        Err(_) => return 0UL
      }
    None => None
  }
  let mut has_covering = false
  let mut acc : UInt64 = VALID_PKI_CAP_MASK
  for r in cap.rules {
    let tenant_covers = match (cap.tenant, r.tenant) {
      (Some(ct), Some(rt)) => ct == rt
      (Some(_), None) => true
      (None, None) => true
      (None, Some(_)) => false
    }
    let ws_covers = match (cert_ns_ws, r.workspace) {
      (None, None) => true
      (None, Some(_)) => false
      (Some(cws), Some(rws)) => cws == rws
      (Some(_), None) => true
    }
    let res_covers = r.resource_id == None
    if tenant_covers && ws_covers && res_covers {
      has_covering = true
      acc = acc & r.mask
    }
  }
  if has_covering {
    acc & VALID_PKI_CAP_MASK
  } else {
    0UL
  }
}

///|
/// Total 1-to-1 projection from PKI capability bits (`0..26`) to all 20 frozen
/// `@authority_contracts.CAP_*` service bits (`0..19`, `RB-04`).
/// `PKI_CAP_FLUSH_WRITE` projects ONLY to `CAP_FLUSH`; `PKI_CAP_FLUSH_DELETE` projects ONLY
/// to `CAP_FLUSH_DELETE`; every bit in `CAP_ALL_KNOWN_MASK` is uniquely reachable.
pub fn pki_mask_to_contract_mask(pki_mask : UInt64) -> UInt64 {
  let mut out = 0UL
  if (pki_mask & PKI_CAP_CONTEXT_RECALL) != 0UL {
    out = out | @authority_contracts.CAP_CONTEXT_RECALL
  }
  if (pki_mask & PKI_CAP_CONTEXT_HYDRATE) != 0UL {
    out = out | @authority_contracts.CAP_CONTEXT_HYDRATE_READ
  }
  if (pki_mask & PKI_CAP_CONTEXT_HYDRATE_PUBLISH) != 0UL {
    out = out | @authority_contracts.CAP_CONTEXT_HYDRATE_PUBLISH
  }
  if (pki_mask & PKI_CAP_KG_QUERY) != 0UL {
    out = out | @authority_contracts.CAP_KG_QUERY
  }
  if (pki_mask & PKI_CAP_KG_INGEST) != 0UL {
    out = out | @authority_contracts.CAP_KG_INGEST
  }
  if (pki_mask & PKI_CAP_CHECKPOINT_WRITE) != 0UL {
    out = out | @authority_contracts.CAP_CHECKPOINT
  }
  if (pki_mask & PKI_CAP_CONTEXT_FENCE) != 0UL {
    out = out | @authority_contracts.CAP_FENCE
  }
  if (pki_mask & PKI_CAP_CONTEXT_HANDOFF) != 0UL {
    out = out | @authority_contracts.CAP_HANDOFF
  }
  if (pki_mask & PKI_CAP_FLUSH_WRITE) != 0UL {
    out = out | @authority_contracts.CAP_FLUSH
  }
  if (pki_mask & PKI_CAP_CERT_ISSUE) != 0UL {
    out = out | @authority_contracts.CAP_ISSUE_SEAT
  }
  if (pki_mask & PKI_CAP_HOLDER_TRANSFER) != 0UL {
    out = out | @authority_contracts.CAP_HOLDER_TRANSFER
  }
  if (pki_mask & PKI_CAP_CERT_REVOKE) != 0UL {
    out = out | @authority_contracts.CAP_REVOKE
  }
  if (pki_mask & PKI_CAP_TENANT_BOOTSTRAP) != 0UL {
    out = out | @authority_contracts.CAP_TENANT_BOOTSTRAP
  }
  if (pki_mask & PKI_CAP_CONTEXT_PIN) != 0UL {
    out = out | @authority_contracts.CAP_CONTEXT_PIN
  }
  if (pki_mask & PKI_CAP_KG_RESET) != 0UL {
    out = out | @authority_contracts.CAP_KG_RESET
  }
  if (pki_mask & PKI_CAP_FLUSH_DELETE) != 0UL {
    out = out | @authority_contracts.CAP_FLUSH_DELETE
  }
  if (pki_mask & PKI_CAP_PURGE_CACHES) != 0UL {
    out = out | @authority_contracts.CAP_PURGE_CACHES
  }
  if (pki_mask & PKI_CAP_MOUNT_REGISTER) != 0UL {
    out = out | @authority_contracts.CAP_MOUNT_REGISTER
  }
  if (pki_mask & PKI_CAP_PLAN_APPROVE) != 0UL {
    out = out | @authority_contracts.CAP_PLAN_APPROVE
  }
  if (pki_mask & PKI_CAP_PROVIDER_RECOVER) != 0UL {
    out = out | @authority_contracts.CAP_PROVIDER_RECOVER
  }
  out
}
