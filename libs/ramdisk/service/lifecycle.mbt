///|
/// Leaf-Bound Authoritative Freshness Leases and Lifecycle Lease Fencing
/// (`PreCompact`, `PostCompact`, `Disconnect`, `Close`) (`DMT-016`, `DMT-017`).

///|
pub const DEFAULT_POLICY_LEASE_TTL_MS : Int64 = 900_000L // 15 minutes

///|
#derive(Eq, Debug)
pub(all) struct SessionState {
  session_id_hex : String
  tenant_id : String
  workspace_id : String
  launch_id : String
  mut lifecycle_epoch : Int64
  mut compaction_pending : Bool
  mut compaction_token : String
  mut last_checkpoint_hex : String
  mut closed : Bool
}

///|
#derive(Eq, Debug)
pub(all) struct FreshnessLeaseRecord {
  lease_id_hex : String
  tenant_id : String
  workspace_id : String
  launch_id : String
  session_id_hex : String
  cert_sha256_hex : String
  boot_id : String
  policy_digest_hex : String
  authority_rev : Int64
  packet_digest_hex : String
  lifecycle_epoch : Int64
  revocation_epoch : Int64
  holder_epoch : Int64
  issued_mono_ms : Int64
  issued_utc_ms : Int64
  expires_utc_ms : Int64
  max_turns : Int
  max_tokens : Int64
  mut used_turns : Int
  mut used_tokens : Int64
  mut active : Bool
}

///|
#derive(Eq, Debug)
pub(all) struct PendingDeliveryRecord {
  delivery_id : String
  session_id_hex : String
  connection_id : String
  packet_digest_hex : String
  mut active : Bool
}

///|
#derive(Eq, Debug)
pub(all) struct LifecycleFenceOutcome {
  event : @contracts.LifecycleEvent
  session_id_hex : String
  new_lifecycle_epoch : Int64
  invalidated_leases : Int
  cancelled_deliveries : Int
  compaction_token : String
  session_closed : Bool
}

///|
/// Compute the effective lease expiry as the lesser of certificate remaining lifetime,
/// tenant quota TTL, and policy lease window (`SOL-MULTITENANT-CA-DESIGN.md` line 183).
pub fn compute_effective_lease_expiry_ms(
  now_utc_ms : Int64,
  cert_not_after_ms : Int64,
  quota_ttl_ms : Int64,
  policy_ttl_ms : Int64,
) -> Result[Int64, ServiceDenial] {
  if quota_ttl_ms <= 0L || policy_ttl_ms <= 0L {
    return Err(
      make_denial(
        @contracts.DenialCode::QuotaExceeded,
        "ZERO_LEASE_TTL_QUOTA",
        "lease TTL quota is zero",
      ),
    )
  }
  if cert_not_after_ms <= now_utc_ms {
    return Err(
      make_denial(
        @contracts.DenialCode::AuthorizationDenied,
        "CERT_EXPIRED",
        "session certificate expired before lease issuance",
      ),
    )
  }
  let mut effective = now_utc_ms + policy_ttl_ms
  let quota_end = now_utc_ms + quota_ttl_ms
  if quota_end < effective {
    effective = quota_end
  }
  if cert_not_after_ms < effective {
    effective = cert_not_after_ms
  }
  if effective <= now_utc_ms {
    return Err(
      make_denial(
        @contracts.DenialCode::LeaseFreshnessDenied,
        "LEASE_WINDOW_EXHAUSTED",
        "effective lease window is empty",
      ),
    )
  }
  Ok(effective)
}

///|
/// Validate a presented freshness lease against live session, leaf, workspace,
/// boot ID, policy, epochs, turns, tokens, and time boundaries (`DMT-016`, `DMT-017`).
pub fn validate_lease_freshness(
  lease : FreshnessLeaseRecord,
  tenant_id : String,
  workspace_id : String,
  launch_id : String,
  session_id_hex : String,
  cert_sha256_hex : String,
  boot_id : String,
  policy_digest_hex : String,
  current_lifecycle_epoch : Int64,
  current_revocation_epoch : Int64,
  current_holder_epoch : Int64,
  require_holder_epoch_match : Bool,
  now_utc_ms : Int64,
  now_mono_ms : Int64,
  delta_turns : Int,
  delta_tokens : Int64,
) -> Result[Unit, ServiceDenial] {
  if !lease.active {
    return Err(
      make_denial(
        @contracts.DenialCode::LeaseFreshnessDenied,
        "LEASE_FENCED_OR_INACTIVE",
        "freshness lease has been fenced or invalidated",
      ),
    )
  }
  if lease.tenant_id != tenant_id || lease.workspace_id != workspace_id {
    return Err(
      make_denial(
        @contracts.DenialCode::LeaseFreshnessDenied,
        "LEASE_SCOPE_MISMATCH",
        "freshness lease presented for different tenant or workspace",
      ),
    )
  }
  if lease.launch_id != launch_id || lease.session_id_hex != session_id_hex {
    return Err(
      make_denial(
        @contracts.DenialCode::LeaseFreshnessDenied,
        "LEASE_SESSION_MISMATCH",
        "freshness lease bound to different session or launch",
      ),
    )
  }
  if !constant_time_eq_str(lease.cert_sha256_hex, cert_sha256_hex) {
    return Err(
      make_denial(
        @contracts.DenialCode::LeaseFreshnessDenied,
        "LEASE_LEAF_MISMATCH",
        "freshness lease bound to a different session leaf certificate",
      ),
    )
  }
  if lease.boot_id != boot_id {
    return Err(
      make_denial(
        @contracts.DenialCode::LeaseFreshnessDenied,
        "LEASE_BOOT_MISMATCH",
        "freshness lease bound to a previous host boot",
      ),
    )
  }
  if !constant_time_eq_str(lease.policy_digest_hex, policy_digest_hex) {
    return Err(
      make_denial(
        @contracts.DenialCode::LeaseFreshnessDenied,
        "LEASE_POLICY_STALE",
        "freshness lease issued under an older policy digest",
      ),
    )
  }
  if lease.lifecycle_epoch != current_lifecycle_epoch {
    return Err(
      make_denial(
        @contracts.DenialCode::LeaseFreshnessDenied,
        "LEASE_LIFECYCLE_FENCED",
        "freshness lease superseded by lifecycle fence event",
      ),
    )
  }
  if lease.revocation_epoch > current_revocation_epoch {
    return Err(
      make_denial(
        @contracts.DenialCode::LeaseFreshnessDenied,
        "LEASE_REVOCATION_ROLLBACK",
        "freshness lease references a future revocation epoch",
      ),
    )
  }
  if require_holder_epoch_match && lease.holder_epoch != current_holder_epoch {
    return Err(
      make_denial(
        @contracts.DenialCode::LeaseFreshnessDenied,
        "LEASE_HOLDER_EPOCH_STALE",
        "freshness lease predates current workspace holder epoch",
      ),
    )
  }
  if now_utc_ms < lease.issued_utc_ms || now_utc_ms >= lease.expires_utc_ms {
    return Err(
      make_denial(
        @contracts.DenialCode::LeaseFreshnessDenied,
        "LEASE_EXPIRED",
        "freshness lease expired or clock rolled back",
      ),
    )
  }
  let max_mono_window = lease.expires_utc_ms - lease.issued_utc_ms
  if now_mono_ms < lease.issued_mono_ms ||
    now_mono_ms - lease.issued_mono_ms >= max_mono_window {
    return Err(
      make_denial(
        @contracts.DenialCode::LeaseFreshnessDenied,
        "LEASE_MONO_EXPIRED",
        "freshness lease monotonic window exceeded",
      ),
    )
  }
  if delta_turns < 0 || delta_tokens < 0L {
    return Err(
      make_denial(
        @contracts.DenialCode::InvalidInput,
        "NEGATIVE_LEASE_USAGE",
        "negative lease turn or token delta",
      ),
    )
  }
  if lease.used_turns < 0 ||
    lease.max_turns < 0 ||
    lease.used_turns > lease.max_turns ||
    delta_turns > lease.max_turns - lease.used_turns {
    return Err(
      make_denial(
        @contracts.DenialCode::LeaseFreshnessDenied,
        "LEASE_TURN_LIMIT_EXCEEDED",
        "freshness lease turn ceiling exceeded",
      ),
    )
  }
  if lease.used_tokens < 0L ||
    lease.max_tokens < 0L ||
    lease.used_tokens > lease.max_tokens ||
    delta_tokens > lease.max_tokens - lease.used_tokens {
    return Err(
      make_denial(
        @contracts.DenialCode::LeaseFreshnessDenied,
        "LEASE_TOKEN_LIMIT_EXCEEDED",
        "freshness lease token ceiling exceeded",
      ),
    )
  }
  Ok(())
}
