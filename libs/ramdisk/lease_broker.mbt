///|
/// Anti-Rot Enforcement Broker & HMAC-SHA-256 Freshness Leases (`SRC-028`–`SRC-037`).
///
/// Enforces mediated prompt and tool admission, pre-compaction fencing and checkpointing,
/// deterministic lifecycle rehydration, domain-separated HMAC-SHA-256 freshness leases,
/// exact age/turn/token drift bounds via `@proofs.freshness_window`, serialized single-use
/// tool dispatch authorization, loop-free recovery allowlisting, adapter disconnect fencing,
/// and Stop vs SessionClose accounting without recursive retry loops.

///|
pub const LEASE_HMAC_DOMAIN : String = "selune.dreamscape.freshness-lease.v1"

///|
pub const DEFAULT_BROKER_POLICY_VERSION : String = "dreamscape-anti-rot-v1"

///|
pub const DEFAULT_MAX_COMPACTION_EPOCH : Int64 = 1_000_000_000L

///|
pub const DEFAULT_MAX_CHECKPOINT_RETRIES : Int = 1

///|
pub const CANONICAL_RECALL_COMMAND : String = "selune context recall"

///|
let broker_instance_counter : Ref[Int64] = { val: 0L }

// ============================================================================
// Public Domain Types (`SRC-028`–`SRC-037`)
// ============================================================================

///|
#derive(Eq, Debug)
pub(all) enum EnforcementMode {
  Enforced
  Advisory(Array[String])
}

///|
pub fn EnforcementMode::is_enforced(self : EnforcementMode) -> Bool {
  match self {
    Enforced => true
    Advisory(_) => false
  }
}

///|
pub fn EnforcementMode::missing_guarantees(
  self : EnforcementMode,
) -> Array[String] {
  match self {
    Enforced => []
    Advisory(missing) => broker_clone_strings(missing)
  }
}

///|
pub fn EnforcementMode::label(self : EnforcementMode) -> String {
  match self {
    Enforced => "enforced"
    Advisory(_) => "advisory"
  }
}

///|
#derive(Eq, Debug)
pub(all) struct BrokerConfig {
  max_age_ms : Int64
  max_turns : Int64
  max_tokens : Int64
  max_compaction_epoch : Int64
  max_checkpoint_retries : Int
  policy_version : String
  require_os_authority : Bool
}

///|
pub fn BrokerConfig::default() -> BrokerConfig {
  {
    max_age_ms: DEFAULT_LEASE_MAX_AGE_MS,
    max_turns: DEFAULT_LEASE_MAX_TURNS,
    max_tokens: DEFAULT_LEASE_MAX_TOKENS,
    max_compaction_epoch: DEFAULT_MAX_COMPACTION_EPOCH,
    max_checkpoint_retries: DEFAULT_MAX_CHECKPOINT_RETRIES,
    policy_version: DEFAULT_BROKER_POLICY_VERSION,
    require_os_authority: true,
  }
}

///|
#derive(Eq, Debug)
pub(all) enum SessionStartReason {
  Startup
  Resume
  Clear
  Compact
  Fork
}

///|
pub fn SessionStartReason::label(self : SessionStartReason) -> String {
  match self {
    Startup => "startup"
    Resume => "resume"
    Clear => "clear"
    Compact => "compact"
    Fork => "fork"
  }
}

///|
pub fn SessionStartReason::from_str(raw : String) -> SessionStartReason? {
  let norm = broker_ascii_lower(broker_trim_ws(raw))
  match norm {
    "startup" => Some(Startup)
    "resume" => Some(Resume)
    "clear" => Some(Clear)
    "compact" => Some(Compact)
    "fork" => Some(Fork)
    _ => None
  }
}

///|
#derive(Eq, Debug)
pub(all) enum RecallReason {
  NoActiveLease
  PreCompactFenced
  SessionStartFenced(SessionStartReason)
  SessionClosed
  AdapterDisconnected
  BrokerRestarted
  LeaseSignatureInvalid
  LeaseFieldMismatch(String)
  CompactionEpochStale
  CompactionEpochSaturated
  AuthorityRevisionChanged
  AgeLimitReached
  TurnLimitReached
  TokenLimitReached
  CounterUnknown(String)
  CounterRegression(String)
  ScopeChanged
  ScopeUnknown
  DispatchReplayed
  DispatchStaleGeneration
  AdvisoryModeOnly(Array[String])
  CheckpointIncomplete(String)
  CompoundOrUnsafeRecoveryCommand
  SessionNotRegistered
}

///|
pub fn RecallReason::code(self : RecallReason) -> String {
  match self {
    NoActiveLease => "NO_ACTIVE_LEASE"
    PreCompactFenced => "PRE_COMPACT_FENCED"
    SessionStartFenced(r) => "SESSION_START_FENCED:" + r.label()
    SessionClosed => "SESSION_CLOSED"
    AdapterDisconnected => "ADAPTER_DISCONNECTED"
    BrokerRestarted => "BROKER_RESTARTED"
    LeaseSignatureInvalid => "LEASE_SIGNATURE_INVALID"
    LeaseFieldMismatch(f) => "LEASE_FIELD_MISMATCH:" + f
    CompactionEpochStale => "COMPACTION_EPOCH_STALE"
    CompactionEpochSaturated => "COMPACTION_EPOCH_SATURATED"
    AuthorityRevisionChanged => "AUTHORITY_REVISION_CHANGED"
    AgeLimitReached => "AGE_LIMIT_REACHED"
    TurnLimitReached => "TURN_LIMIT_REACHED"
    TokenLimitReached => "TOKEN_LIMIT_REACHED"
    CounterUnknown(c) => "COUNTER_UNKNOWN:" + c
    CounterRegression(c) => "COUNTER_REGRESSION:" + c
    ScopeChanged => "SCOPE_CHANGED"
    ScopeUnknown => "SCOPE_UNKNOWN"
    DispatchReplayed => "DISPATCH_REPLAYED"
    DispatchStaleGeneration => "DISPATCH_STALE_GENERATION"
    AdvisoryModeOnly(_) => "ADVISORY_MODE_ONLY"
    CheckpointIncomplete(_) => "CHECKPOINT_INCOMPLETE"
    CompoundOrUnsafeRecoveryCommand => "COMPOUND_OR_UNSAFE_RECOVERY_COMMAND"
    SessionNotRegistered => "SESSION_NOT_REGISTERED"
  }
}

///|
pub fn RecallReason::to_error(
  self : RecallReason,
  detail : String,
) -> DreamscapeError {
  match self {
    LeaseSignatureInvalid | LeaseFieldMismatch(_) | BrokerRestarted =>
      DreamscapeError::LeaseTampered(detail)
    AgeLimitReached
    | TurnLimitReached
    | TokenLimitReached
    | NoActiveLease
    | PreCompactFenced
    | SessionStartFenced(_)
    | SessionClosed
    | AdapterDisconnected
    | CompactionEpochStale
    | CompactionEpochSaturated => DreamscapeError::LeaseExpired(detail)
    AuthorityRevisionChanged | DispatchStaleGeneration =>
      DreamscapeError::StaleGeneration(detail)
    ScopeChanged | ScopeUnknown | SessionNotRegistered =>
      DreamscapeError::WorkspaceScopeError(detail)
    AdvisoryModeOnly(_) => DreamscapeError::UnsupportedOperation(detail)
    DispatchReplayed | CompoundOrUnsafeRecoveryCommand =>
      DreamscapeError::AuthorizationDenied(detail)
    CounterUnknown(_) | CounterRegression(_) | CheckpointIncomplete(_) =>
      DreamscapeError::AdmissionDenied(detail)
  }
}

///|
#derive(Eq, Debug)
pub(all) struct RecallDenial {
  reason : RecallReason
  message : String
  recall_command : String
  recovery_available : Bool
  missing_guarantees : Array[String]
}

///|
pub fn RecallDenial::to_json(self : RecallDenial) -> String {
  json_kv_obj([
    ("reason_code", json_quote(self.reason.code())),
    ("message", json_quote(self.message)),
    ("recall_command", json_quote(self.recall_command)),
    (
      "recovery_available",
      if self.recovery_available { "true" } else { "false" },
    ),
    ("missing_guarantees", json_str_array(self.missing_guarantees)),
  ])
}

///|
#derive(Eq, Debug)
pub(all) enum CheckpointStatus {
  NoCheckpointYet
  Committed(Int64)
  MissingPreCompact(Int64, String)
  IncompleteStop(String, Int)
}

///|
pub fn CheckpointStatus::label(self : CheckpointStatus) -> String {
  match self {
    NoCheckpointYet => "none"
    Committed(_) => "committed"
    MissingPreCompact(_, _) => "missing_pre_compact"
    IncompleteStop(_, _) => "incomplete_stop"
  }
}

///|
#derive(Eq, Debug)
pub(all) enum SessionLifecycleState {
  AwaitingRecall
  Fresh
  Fenced(RecallReason)
  Closed
}

///|
pub fn SessionLifecycleState::label(self : SessionLifecycleState) -> String {
  match self {
    AwaitingRecall => "awaiting_recall"
    Fresh => "fresh"
    Fenced(r) => "fenced:" + r.code()
    Closed => "closed"
  }
}

///|
/// Domain-separated canonical freshness lease payload (`SRC-031`).
#derive(Eq, Debug)
pub(all) struct LeasePayload {
  broker_instance_id : String
  launch_id : String
  workspace_id : String
  cell_id : String
  session_id : String
  authenticated_scope : String
  compaction_epoch : Int64
  authority_view_rev : Int64
  pin_digest : String
  packet_digest : String
  policy_version : String
  issued_boottime_ms : Int64
  issued_turns : Int64
  issued_tokens : Int64
}

///|
/// Length-prefixed canonical tuple serialization preventing delimiter smuggling.
pub fn LeasePayload::canonical_tuple(self : LeasePayload) -> String {
  let sb = StringBuilder()
  sb.write_string(LEASE_HMAC_DOMAIN)
  sb.write_char('\n')
  broker_write_lp_str(sb, "broker_instance_id", self.broker_instance_id)
  broker_write_lp_str(sb, "launch_id", self.launch_id)
  broker_write_lp_str(sb, "workspace_id", self.workspace_id)
  broker_write_lp_str(sb, "cell_id", self.cell_id)
  broker_write_lp_str(sb, "session_id", self.session_id)
  broker_write_lp_str(sb, "authenticated_scope", self.authenticated_scope)
  broker_write_lp_i64(sb, "compaction_epoch", self.compaction_epoch)
  broker_write_lp_i64(sb, "authority_view_rev", self.authority_view_rev)
  broker_write_lp_str(sb, "pin_digest", self.pin_digest)
  broker_write_lp_str(sb, "packet_digest", self.packet_digest)
  broker_write_lp_str(sb, "policy_version", self.policy_version)
  broker_write_lp_i64(sb, "issued_boottime_ms", self.issued_boottime_ms)
  broker_write_lp_i64(sb, "issued_turns", self.issued_turns)
  broker_write_lp_i64(sb, "issued_tokens", self.issued_tokens)
  sb.to_string()
}

///|
/// Signed freshness lease (`SRC-031`). Never render `signature_hex` into agent-visible output.
#derive(Eq, Debug)
pub(all) struct FreshnessLease {
  payload : LeasePayload
  signature_hex : String
}

///|
/// Agent-safe redacted metadata view of a lease (omits signing key and HMAC signature material).
pub fn FreshnessLease::redacted_summary(self : FreshnessLease) -> String {
  json_kv_obj([
    ("workspace_id", json_quote(self.payload.workspace_id)),
    ("cell_id", json_quote(self.payload.cell_id)),
    ("session_id", json_quote(self.payload.session_id)),
    ("authenticated_scope", json_quote(self.payload.authenticated_scope)),
    ("compaction_epoch", self.payload.compaction_epoch.to_string()),
    ("authority_view_rev", self.payload.authority_view_rev.to_string()),
    ("policy_version", json_quote(self.payload.policy_version)),
    ("signature", json_quote("[REDACTED]")),
  ])
}

///|
#derive(Eq, Debug)
pub(all) struct FreshnessCheckOk {
  session_id : String
  workspace_id : String
  authenticated_scope : String
  compaction_epoch : Int64
  authority_view_rev : Int64
  generation_seq : Int64
  remaining_age_ms : Int64
  remaining_turns : Int64
  remaining_tokens : Int64
}

///|
/// Public read-only snapshot of a session (contains no broker key or raw lease signature).
#derive(Eq, Debug)
pub(all) struct SessionState {
  session_id : String
  launch_id : String
  workspace_id : String
  cell_id : String
  adapter_kind : AdapterKind
  enforcement_mode : EnforcementMode
  os_uid : Int
  authenticated_scope : String
  compaction_epoch : Int64
  authority_view_rev : Int64
  lifecycle_state : SessionLifecycleState
  has_active_lease : Bool
  current_turns : Int64
  current_tokens : Int64
  last_boottime_ms : Int64
  generation_seq : Int64
  last_event_seq : Int64
  checkpoint_status : CheckpointStatus
  checkpoint_failure_count : Int
  disconnected : Bool
  closed : Bool
  active_compaction_cycle_id : String?
}

///|
#derive(Eq, Debug)
pub(all) struct PreCompactOutcome {
  session_id : String
  event_id : String
  deduplicated : Bool
  ignored_late_event : Bool
  lease_revoked_first : Bool
  compaction_epoch : Int64
  epoch_saturated : Bool
  checkpoint_acknowledged : Bool
  checkpoint_status : CheckpointStatus
  fence_retained : Bool
  generation_seq : Int64
}

///|
#derive(Eq, Debug)
pub(all) struct PostCompactOutcome {
  session_id : String
  event_id : String
  deduplicated : Bool
  correlated_with_pre_compact : Bool
  compaction_epoch : Int64
  fence_retained : Bool
  generation_seq : Int64
}

///|
#derive(Eq, Debug)
pub(all) struct SessionStartOutcome {
  session_id : String
  event_id : String
  reason : SessionStartReason
  deduplicated : Bool
  ignored_late_event : Bool
  old_lease_fenced : Bool
  lease_granted : Bool
  compaction_epoch : Int64
  authority_view_rev : Int64
  deterministic_preview : String
  recall_command : String
  generation_seq : Int64
}

///|
#derive(Eq, Debug)
pub(all) enum PromptAdmission {
  Admitted(FreshnessCheckOk)
  Denied(RecallDenial)
}

///|
#derive(Eq, Debug)
pub(all) struct DispatchAuthorization {
  dispatch_id : String
  op_digest : String
  tool_name : String
  session_id : String
  workspace_id : String
  authenticated_scope : String
  compaction_epoch : Int64
  authority_view_rev : Int64
  generation_seq : Int64
  broker_instance_id : String
  auth_fingerprint : String
}

///|
#derive(Eq, Debug)
pub(all) enum ToolDispatchAdmission {
  Admitted(DispatchAuthorization)
  Denied(RecallDenial)
}

///|
#derive(Eq, Debug)
pub(all) enum RecoveryHandler {
  FixedContextRecall
  ScopedReadOnlyStatus
}

///|
pub fn RecoveryHandler::label(self : RecoveryHandler) -> String {
  match self {
    FixedContextRecall => "fixed_context_recall"
    ScopedReadOnlyStatus => "scoped_read_only_status"
  }
}

///|
#derive(Eq, Debug)
pub(all) enum RecoveryDecision {
  Allowed(RecoveryHandler, Array[String])
  Denied(RecallDenial)
}

///|
#derive(Eq, Debug)
pub(all) struct DisconnectOutcome {
  session_id : String
  event_id : String
  deduplicated : Bool
  compaction_epoch : Int64
  generation_seq : Int64
  fenced : Bool
}

///|
#derive(Eq, Debug)
pub(all) struct ReconnectOutcome {
  session_id : String
  event_id : String
  deduplicated : Bool
  enforcement_mode : EnforcementMode
  requires_recall : Bool
  generation_seq : Int64
}

///|
#derive(Eq, Debug)
pub(all) struct StopOutcome {
  session_id : String
  event_id : String
  deduplicated : Bool
  turn_counted : Bool
  completed_turns : Int64
  session_closed : Bool
  lease_revoked_on_drift : Bool
  checkpoint_status : CheckpointStatus
  checkpoint_incomplete : Bool
  attempts : Int
  max_retries : Int
  retry_budget_exhausted : Bool
  recursive_retry_triggered : Bool
  grants_authority : Bool
}

///|
#derive(Eq, Debug)
pub(all) struct FinalSessionRecord {
  session_id : String
  launch_id : String
  workspace_id : String
  cell_id : String
  final_scope : String
  final_epoch : Int64
  final_authority_rev : Int64
  total_completed_turns : Int64
  total_observed_tokens : Int64
  checkpoint_status : CheckpointStatus
  closed : Bool
}

///|
#derive(Eq, Debug)
pub(all) struct SessionCloseOutcome {
  session_id : String
  event_id : String
  deduplicated : Bool
  lease_invalidated : Bool
  final_record : FinalSessionRecord
  recursive_retry_triggered : Bool
  grants_authority : Bool
}

///|
/// Broker-owned, single-use recall delivery record (`SRC-031`, Sol High #2).
/// Bound at recall delivery start to `(broker_instance_id, session_id, authenticated_scope,
/// compaction_epoch, authority_view_rev, pin_digest, packet_digest, created_generation_seq)`.
/// Consumed ONCE by `complete_recall_delivery_and_issue_lease` / `complete_recall_and_issue_lease`.
#derive(Eq, Debug)
pub(all) struct RecallDeliveryRecord {
  delivery_id : String
  broker_instance_id : String
  session_id : String
  workspace_id : String
  authenticated_scope : String
  session_scope_at_begin : String
  compaction_epoch : Int64
  authority_view_rev : Int64
  pin_digest : String
  packet_digest : String
  created_generation_seq : Int64
  consumed : Bool
}

// ============================================================================
// Private Broker Internals (`broker_` prefix)
// ============================================================================

///|
priv struct BrokerWorkspaceAuthority {
  mut authority_view_rev : Int64
  mut pin_digest : String
  mut pin_summary : String
}

///|
priv struct BrokerSessionRecord {
  session_id : String
  launch_id : String
  workspace_id : String
  cell_id : String
  adapter_kind : AdapterKind
  mut enforcement_mode : EnforcementMode
  os_uid : Int
  mut authenticated_scope : String
  mut compaction_epoch : Int64
  mut authority_view_rev : Int64
  mut lifecycle_state : SessionLifecycleState
  mut last_fence_reason : RecallReason?
  mut active_lease_fingerprint : String?
  mut active_lease_issued_turns : Int64
  mut active_lease_issued_tokens : Int64
  mut current_turns : Int64
  mut current_tokens : Int64
  mut last_boottime_ms : Int64
  mut generation_seq : Int64
  mut last_event_seq : Int64
  mut checkpoint_status : CheckpointStatus
  mut checkpoint_failure_count : Int
  mut disconnected : Bool
  mut closed : Bool
  mut active_compaction_cycle_id : String?
  seen_event_ids : Map[String, Bool]
  consumed_dispatch_ids : Map[String, Bool]
  published_dispatch_ids : Map[String, Bool]
}

///|
/// Trusted anti-rot enforcement broker.
/// `signing_key` is strictly private and NEVER rendered into leases, status, previews, or errors.
pub struct LeaseBroker {
  broker_instance_id : String
  priv signing_key : String
  config : BrokerConfig
  priv workspaces : Map[String, BrokerWorkspaceAuthority]
  priv sessions : Map[String, BrokerSessionRecord]
  priv final_records : Map[String, FinalSessionRecord]
  priv pending_deliveries : Map[String, RecallDeliveryRecord]
  priv mut delivery_seq : Int64
  priv lifecycle_transitions : Array[LifecycleFenceTransition]
}

///|
fn broker_clone_strings(items : Array[String]) -> Array[String] {
  let out : Array[String] = []
  for item in items {
    out.push(item)
  }
  out
}

///|
fn broker_ascii_lower(s : String) -> String {
  let sb = StringBuilder()
  for c in s.to_array() {
    let code = c.to_int()
    if code >= 65 && code <= 90 {
      sb.write_char(Int::unsafe_to_char(code + 32))
    } else {
      sb.write_char(c)
    }
  }
  sb.to_string()
}

///|
fn broker_trim_ws(s : String) -> String {
  let chars = s.to_array()
  let mut start = 0
  let mut end = chars.length()
  while start < end && broker_is_ascii_ws(chars[start]) {
    start = start + 1
  }
  while end > start && broker_is_ascii_ws(chars[end - 1]) {
    end = end - 1
  }
  let sb = StringBuilder()
  for i = start; i < end; i = i + 1 {
    sb.write_char(chars[i])
  }
  sb.to_string()
}

///|
fn broker_is_ascii_ws(c : Char) -> Bool {
  c == ' ' || c == '\t' || c == '\n' || c == '\r'
}

///|
fn broker_write_lp_str(sb : StringBuilder, label : String, value : String) -> Unit {
  let byte_len = str_to_utf8(value).length()
  sb.write_string(label)
  sb.write_char('=')
  sb.write_string(byte_len.to_string())
  sb.write_char(':')
  sb.write_string(value)
  sb.write_char('\n')
}

///|
fn broker_write_lp_i64(sb : StringBuilder, label : String, value : Int64) -> Unit {
  sb.write_string(label)
  sb.write_string("=i64:")
  sb.write_string(value.to_string())
  sb.write_char('\n')
}

///|
fn broker_is_lower_hex_char(c : Char) -> Bool {
  (c >= '0' && c <= '9') || (c >= 'a' && c <= 'f')
}

///|
/// Reads `num_bytes` bytes of real OS CSPRNG entropy via the native kernel `getrandom(2)`
/// FFI (`os_random_hex`, zero subprocess spawn), validates exact lowercase hex length
/// (`num_bytes * 2`) and non-zero output, and FAILS CLOSED on any failure or unsupported source.
pub fn broker_read_os_csprng_hex(
  num_bytes? : Int = 32,
  device_path? : String = "/dev/urandom",
) -> Result[String, DreamscapeError] {
  if num_bytes <= 0 || num_bytes > 1024 {
    return Err(
      DreamscapeError::InvalidInput(
        "OS CSPRNG request size out of bounds: " + num_bytes.to_string(),
      ),
    )
  }
  if device_path.length() == 0 {
    return Err(
      DreamscapeError::InvalidInput("OS CSPRNG device_path must be non-empty"),
    )
  }
  if device_path != "/dev/urandom" && device_path != "getrandom" {
    return Err(
      DreamscapeError::HostCommandError(
        "OS CSPRNG entropy source unsupported or unavailable: " + device_path,
      ),
    )
  }
  let raw_hex = match os_random_hex(num_bytes) {
    Ok(h) => h
    Err(e) =>
      return Err(
        DreamscapeError::HostCommandError(
          "OS CSPRNG getrandom FFI failed (" + device_path + "): " + e.message(),
        ),
      )
  }
  let expected_len = num_bytes * 2
  let mut count = 0
  let mut any_nonzero = false
  for c in raw_hex.to_array() {
    if !broker_is_lower_hex_char(c) {
      return Err(
        DreamscapeError::HostCommandError(
          "OS CSPRNG entropy stream returned non-hex character from " +
          device_path,
        ),
      )
    }
    if c != '0' {
      any_nonzero = true
    }
    count = count + 1
  }
  if count != expected_len {
    return Err(
      DreamscapeError::HostCommandError(
        "OS CSPRNG entropy short read from " +
        device_path +
        ": expected " +
        expected_len.to_string() +
        " hex chars, got " +
        count.to_string(),
      ),
    )
  }
  if !any_nonzero {
    return Err(
      DreamscapeError::HostCommandError(
        "OS CSPRNG entropy returned all-zero output from " + device_path,
      ),
    )
  }
  Ok(raw_hex)
}

///|
fn broker_try_next_instance_material(
  entropy_seed : String,
  entropy_device : String,
) -> Result[(String, String), DreamscapeError] {
  // Always seed from 32 bytes of real OS CSPRNG entropy; fail closed if unavailable.
  let os_entropy_hex = match
    broker_read_os_csprng_hex(num_bytes=32, device_path=entropy_device) {
    Ok(h) => h
    Err(e) => return Err(e)
  }
  let seq = broker_instance_counter.val + 1L
  broker_instance_counter.val = seq
  let pid = getpid().to_string()
  let mono1 = clock_monotonic_ns().to_string()
  let boot = clock_boottime_ms().to_string()
  let real = clock_realtime_ms().to_string()
  let context_material = "selune-broker|" +
    seq.to_string() +
    "|" +
    pid +
    "|" +
    mono1 +
    "|" +
    boot +
    "|" +
    real +
    "|" +
    entropy_seed
  let inst_hash = sha256_hex(
    "instance-id|" + os_entropy_hex + "|" + context_material,
  )
  let broker_instance_id = "brk-" + broker_slice_prefix(inst_hash, 24)
  let mono2 = clock_monotonic_ns().to_string()
  let key_material = hmac_sha256_hex(
    os_entropy_hex,
    LEASE_HMAC_DOMAIN +
    "|signing-key|" +
    context_material +
    "|k2|" +
    mono2,
  )
  Ok((broker_instance_id, key_material))
}

///|
fn broker_slice_prefix(s : String, n : Int) -> String {
  let chars = s.to_array()
  let limit = if n < chars.length() { n } else { chars.length() }
  let sb = StringBuilder()
  for i = 0; i < limit; i = i + 1 {
    sb.write_char(chars[i])
  }
  sb.to_string()
}

///|
fn broker_lease_fingerprint(signature_hex : String) -> String {
  sha256_hex("selune.lease.fp.v1|" + signature_hex)
}

///|
fn broker_dispatch_fingerprint(
  signing_key : String,
  broker_instance_id : String,
  session_id : String,
  dispatch_id : String,
  op_digest : String,
  generation_seq : Int64,
  compaction_epoch : Int64,
  authority_view_rev : Int64,
) -> String {
  let sb = StringBuilder()
  sb.write_string("selune.dispatch.auth.v1\n")
  broker_write_lp_str(sb, "broker_instance_id", broker_instance_id)
  broker_write_lp_str(sb, "session_id", session_id)
  broker_write_lp_str(sb, "dispatch_id", dispatch_id)
  broker_write_lp_str(sb, "op_digest", op_digest)
  broker_write_lp_i64(sb, "generation_seq", generation_seq)
  broker_write_lp_i64(sb, "compaction_epoch", compaction_epoch)
  broker_write_lp_i64(sb, "authority_view_rev", authority_view_rev)
  hmac_sha256_hex(signing_key, sb.to_string())
}

///|
fn broker_make_denial(
  reason : RecallReason,
  message : String,
  recovery_available? : Bool = true,
) -> RecallDenial {
  let missing = match reason {
    AdvisoryModeOnly(items) => broker_clone_strings(items)
    _ => []
  }
  {
    reason,
    message,
    recall_command: CANONICAL_RECALL_COMMAND,
    recovery_available,
    missing_guarantees: missing,
  }
}

///|
fn broker_snapshot_session(rec : BrokerSessionRecord) -> SessionState {
  {
    session_id: rec.session_id,
    launch_id: rec.launch_id,
    workspace_id: rec.workspace_id,
    cell_id: rec.cell_id,
    adapter_kind: rec.adapter_kind,
    enforcement_mode: rec.enforcement_mode,
    os_uid: rec.os_uid,
    authenticated_scope: rec.authenticated_scope,
    compaction_epoch: rec.compaction_epoch,
    authority_view_rev: rec.authority_view_rev,
    lifecycle_state: rec.lifecycle_state,
    has_active_lease: rec.active_lease_fingerprint is Some(_),
    current_turns: rec.current_turns,
    current_tokens: rec.current_tokens,
    last_boottime_ms: rec.last_boottime_ms,
    generation_seq: rec.generation_seq,
    last_event_seq: rec.last_event_seq,
    checkpoint_status: rec.checkpoint_status,
    checkpoint_failure_count: rec.checkpoint_failure_count,
    disconnected: rec.disconnected,
    closed: rec.closed,
    active_compaction_cycle_id: rec.active_compaction_cycle_id,
  }
}

///|
fn broker_fence_session(rec : BrokerSessionRecord, reason : RecallReason) -> Unit {
  rec.active_lease_fingerprint = None
  rec.lifecycle_state = SessionLifecycleState::Fenced(reason)
  rec.last_fence_reason = Some(reason)
  rec.generation_seq = rec.generation_seq + 1L
}

///|
fn broker_sanitize_config(cfg : BrokerConfig) -> BrokerConfig {
  let max_age_ms = if cfg.max_age_ms > 0L {
    cfg.max_age_ms
  } else {
    DEFAULT_LEASE_MAX_AGE_MS
  }
  let max_turns = if cfg.max_turns > 0L {
    cfg.max_turns
  } else {
    DEFAULT_LEASE_MAX_TURNS
  }
  let max_tokens = if cfg.max_tokens > 0L {
    cfg.max_tokens
  } else {
    DEFAULT_LEASE_MAX_TOKENS
  }
  let max_compaction_epoch = if cfg.max_compaction_epoch >= 1L {
    cfg.max_compaction_epoch
  } else {
    DEFAULT_MAX_COMPACTION_EPOCH
  }
  let max_checkpoint_retries = if cfg.max_checkpoint_retries < 0 {
    0
  } else if cfg.max_checkpoint_retries > 3 {
    3
  } else {
    cfg.max_checkpoint_retries
  }
  let policy_version = if cfg.policy_version.length() > 0 {
    cfg.policy_version
  } else {
    DEFAULT_BROKER_POLICY_VERSION
  }
  {
    max_age_ms,
    max_turns,
    max_tokens,
    max_compaction_epoch,
    max_checkpoint_retries,
    policy_version,
    require_os_authority: cfg.require_os_authority,
  }
}

///|
fn broker_get_or_init_workspace(
  broker : LeaseBroker,
  workspace_id : String,
) -> BrokerWorkspaceAuthority {
  match broker.workspaces.get(workspace_id) {
    Some(ws) => ws
    None => {
      let ws : BrokerWorkspaceAuthority = {
        authority_view_rev: 1L,
        pin_digest: sha256_hex("default-pins|" + workspace_id),
        pin_summary: "authoritative-tier0-pins",
      }
      broker.workspaces.set(workspace_id, ws)
      ws
    }
  }
}

///|
fn broker_render_deterministic_preview(
  rec : BrokerSessionRecord,
  ws : BrokerWorkspaceAuthority,
  reason : SessionStartReason,
) -> String {
  json_kv_obj([
    ("kind", json_quote("selune.lifecycle.preview.v1")),
    ("workspace_id", json_quote(rec.workspace_id)),
    ("cell_id", json_quote(rec.cell_id)),
    ("session_id", json_quote(rec.session_id)),
    ("start_reason", json_quote(reason.label())),
    ("authenticated_scope", json_quote(rec.authenticated_scope)),
    ("compaction_epoch", rec.compaction_epoch.to_string()),
    ("authority_view_rev", ws.authority_view_rev.to_string()),
    ("pin_digest", json_quote(ws.pin_digest)),
    ("pin_summary", json_quote(ws.pin_summary)),
    ("lease_granted", "false"),
    ("recall_command", json_quote(CANONICAL_RECALL_COMMAND)),
  ])
}

///|
fn broker_has_shell_metachar(s : String) -> Bool {
  let chars = s.to_array()
  for c in chars {
    let code = c.to_int()
    if code == 0 ||
      code < 0x20 ||
      c == ';' ||
      c == '&' ||
      c == '|' ||
      c == '>' ||
      c == '<' ||
      c == '`' ||
      c == '$' ||
      c == '(' ||
      c == ')' ||
      c == '{' ||
      c == '}' ||
      c == '\'' ||
      c == '"' ||
      c == '\\' ||
      c == '*' ||
      c == '?' ||
      c == '[' ||
      c == ']' ||
      c == '!' ||
      c == '#' ||
      c == '~' {
      return true
    }
  }
  false
}

///|
fn broker_is_safe_flag_value(s : String) -> Bool {
  if s.length() == 0 || s.length() > 128 {
    return false
  }
  if s == "." || s == ".." {
    return false
  }
  let chars = s.to_array()
  for i = 0; i < chars.length(); i = i + 1 {
    let c = chars[i]
    let ok = (c >= 'a' && c <= 'z') ||
      (c >= 'A' && c <= 'Z') ||
      (c >= '0' && c <= '9') ||
      c == '-' ||
      c == '_' ||
      c == '.' ||
      c == ':' ||
      c == '/'
    if !ok {
      return false
    }
    if i + 1 < chars.length() && c == '.' && chars[i + 1] == '.' {
      return false
    }
  }
  true
}

///|
fn broker_split_simple_argv(raw : String) -> Array[String]? {
  if raw.length() == 0 || raw.length() > 512 {
    return None
  }
  if broker_has_shell_metachar(raw) {
    return None
  }
  let tokens : Array[String] = []
  let chars = raw.to_array()
  let mut i = 0
  let n = chars.length()
  while i < n {
    while i < n && chars[i] == ' ' {
      i = i + 1
    }
    if i >= n {
      break
    }
    let sb = StringBuilder()
    while i < n && chars[i] != ' ' {
      if chars[i] == '\t' || chars[i] == '\n' || chars[i] == '\r' {
        return None
      }
      sb.write_char(chars[i])
      i = i + 1
    }
    tokens.push(sb.to_string())
  }
  if tokens.length() == 0 {
    None
  } else {
    Some(tokens)
  }
}

///|
fn broker_validate_recovery_flags(
  tokens : Array[String],
  start_idx : Int,
  expected_workspace : String,
  expected_session : String,
) -> Bool {
  let mut i = start_idx
  while i < tokens.length() {
    let tok = tokens[i]
    if tok == "--json" {
      i = i + 1
    } else if tok == "--workspace" {
      if i + 1 >= tokens.length() {
        return false
      }
      let val = tokens[i + 1]
      if !broker_is_safe_flag_value(val) || val != expected_workspace {
        return false
      }
      i = i + 2
    } else if tok == "--session" {
      if i + 1 >= tokens.length() {
        return false
      }
      let val = tokens[i + 1]
      if !broker_is_safe_flag_value(val) || val != expected_session {
        return false
      }
      i = i + 2
    } else if tok == "--scope" {
      if i + 1 >= tokens.length() {
        return false
      }
      if !broker_is_safe_flag_value(tokens[i + 1]) {
        return false
      }
      i = i + 2
    } else {
      return false
    }
  }
  true
}

///|
fn broker_classify_recovery_argv(
  tokens : Array[String],
  expected_workspace : String,
  expected_session : String,
) -> RecoveryHandler? {
  if tokens.length() < 3 {
    return None
  }
  if tokens[0] != "selune" {
    return None
  }
  if tokens[1] == "context" && tokens[2] == "recall" {
    if broker_validate_recovery_flags(
        tokens, 3, expected_workspace, expected_session,
      ) {
      return Some(RecoveryHandler::FixedContextRecall)
    }
    return None
  }
  if tokens[1] == "context" && tokens[2] == "status" {
    if broker_validate_recovery_flags(
        tokens, 3, expected_workspace, expected_session,
      ) {
      return Some(RecoveryHandler::ScopedReadOnlyStatus)
    }
    return None
  }
  if tokens[1] == "ramdisk" && tokens[2] == "status" {
    if broker_validate_recovery_flags(
        tokens, 3, expected_workspace, expected_session,
      ) {
      return Some(RecoveryHandler::ScopedReadOnlyStatus)
    }
    return None
  }
  None
}

// ============================================================================
// LeaseBroker Construction, Restart & Authority Management (`SRC-028`, `SRC-031`, `SRC-036`)
// ============================================================================

///|
/// Creates a new broker instance with a fresh `broker_instance_id` and private signing key
/// seeded from 32 bytes of real OS CSPRNG entropy (`/dev/urandom`). Fails closed on entropy failure.
pub fn LeaseBroker::try_new(
  config? : BrokerConfig = BrokerConfig::default(),
  entropy_seed? : String = "",
  entropy_device? : String = "/dev/urandom",
) -> Result[LeaseBroker, DreamscapeError] {
  let clean_cfg = broker_sanitize_config(config)
  let (inst_id, key) = match
    broker_try_next_instance_material(entropy_seed, entropy_device) {
    Ok(pair) => pair
    Err(e) => return Err(e)
  }
  Ok({
    broker_instance_id: inst_id,
    signing_key: key,
    config: clean_cfg,
    workspaces: Map([]),
    sessions: Map([]),
    final_records: Map([]),
    pending_deliveries: Map([]),
    delivery_seq: 0L,
    lifecycle_transitions: [],
  })
}

///|
/// Creates a new broker instance with a fresh `broker_instance_id` and private signing key
/// seeded from 32 bytes of real OS CSPRNG entropy (`/dev/urandom`). Fails closed if kernel entropy fails.
pub fn LeaseBroker::new(
  config? : BrokerConfig = BrokerConfig::default(),
  entropy_seed? : String = "",
) -> LeaseBroker {
  match LeaseBroker::try_new(config~, entropy_seed~) {
    Ok(b) => b
    Err(e) =>
      abort(
        "LeaseBroker::new failed closed: OS CSPRNG entropy unavailable: " +
        e.message(),
      )
  }
}

///|
/// Restarts the broker with a brand-new `broker_instance_id` and private signing key
/// seeded from real OS CSPRNG entropy, fencing all existing non-closed sessions and invalidating
/// all pre-restart pending recall deliveries (`SRC-031`, `SRC-036`).
pub fn LeaseBroker::try_restart(
  self : LeaseBroker,
  entropy_seed? : String = "",
  entropy_device? : String = "/dev/urandom",
) -> Result[LeaseBroker, DreamscapeError] {
  let (inst_id, key) = match
    broker_try_next_instance_material(
      "restart|" + self.broker_instance_id + "|" + entropy_seed,
      entropy_device,
    ) {
    Ok(pair) => pair
    Err(e) => return Err(e)
  }
  let next_workspaces : Map[String, BrokerWorkspaceAuthority] = Map([])
  self.workspaces.each(fn(ws_id, ws) {
    next_workspaces.set(ws_id, {
      authority_view_rev: ws.authority_view_rev,
      pin_digest: ws.pin_digest,
      pin_summary: ws.pin_summary,
    })
  })
  let next_sessions : Map[String, BrokerSessionRecord] = Map([])
  self.sessions.each(fn(sid, rec) {
    let seen_copy : Map[String, Bool] = Map([])
    rec.seen_event_ids.each(fn(k, v) { seen_copy.set(k, v) })
    let consumed_copy : Map[String, Bool] = Map([])
    rec.consumed_dispatch_ids.each(fn(k, v) { consumed_copy.set(k, v) })
    let published_copy : Map[String, Bool] = Map([])
    rec.published_dispatch_ids.each(fn(k, v) { published_copy.set(k, v) })
    let (next_epoch, saturated) = @proofs.advance_compaction_epoch(
      rec.compaction_epoch,
      self.config.max_compaction_epoch,
    )
    let next_state = if rec.closed {
      SessionLifecycleState::Closed
    } else if saturated {
      SessionLifecycleState::Fenced(RecallReason::CompactionEpochSaturated)
    } else {
      SessionLifecycleState::Fenced(RecallReason::BrokerRestarted)
    }
    let next_reason = if rec.closed {
      Some(RecallReason::SessionClosed)
    } else if saturated {
      Some(RecallReason::CompactionEpochSaturated)
    } else {
      Some(RecallReason::BrokerRestarted)
    }
    next_sessions.set(sid, {
      session_id: rec.session_id,
      launch_id: rec.launch_id,
      workspace_id: rec.workspace_id,
      cell_id: rec.cell_id,
      adapter_kind: rec.adapter_kind,
      enforcement_mode: rec.enforcement_mode,
      os_uid: rec.os_uid,
      authenticated_scope: rec.authenticated_scope,
      compaction_epoch: next_epoch,
      authority_view_rev: rec.authority_view_rev,
      lifecycle_state: next_state,
      last_fence_reason: next_reason,
      active_lease_fingerprint: None,
      active_lease_issued_turns: rec.active_lease_issued_turns,
      active_lease_issued_tokens: rec.active_lease_issued_tokens,
      current_turns: rec.current_turns,
      current_tokens: rec.current_tokens,
      last_boottime_ms: rec.last_boottime_ms,
      generation_seq: rec.generation_seq + 1L,
      last_event_seq: rec.last_event_seq,
      checkpoint_status: rec.checkpoint_status,
      checkpoint_failure_count: rec.checkpoint_failure_count,
      disconnected: rec.disconnected,
      closed: rec.closed,
      active_compaction_cycle_id: None,
      seen_event_ids: seen_copy,
      consumed_dispatch_ids: consumed_copy,
      published_dispatch_ids: published_copy,
    })
  })
  let next_finals : Map[String, FinalSessionRecord] = Map([])
  self.final_records.each(fn(k, v) { next_finals.set(k, v) })
  Ok({
    broker_instance_id: inst_id,
    signing_key: key,
    config: self.config,
    workspaces: next_workspaces,
    sessions: next_sessions,
    final_records: next_finals,
    pending_deliveries: Map([]),
    delivery_seq: 0L,
    lifecycle_transitions: [],
  })
}

///|
/// Restarts the broker with a brand-new `broker_instance_id` and private signing key,
/// fencing all existing non-closed sessions so every pre-restart lease is automatically rejected (`SRC-031`, `SRC-036`).
pub fn LeaseBroker::restart(
  self : LeaseBroker,
  entropy_seed? : String = "",
) -> LeaseBroker {
  match self.try_restart(entropy_seed~) {
    Ok(b) => b
    Err(e) =>
      abort(
        "LeaseBroker::restart failed closed: OS CSPRNG entropy unavailable: " +
        e.message(),
      )
  }
}

///|
/// Reads the trusted OS boot-time clock in milliseconds at the broker boundary.
/// Returns `None` (failing closed) if the OS clock returns a negative value.
pub fn LeaseBroker::observe_boot_clock_ms(self : LeaseBroker) -> Int64? {
  let _ = self.broker_instance_id
  let ms = clock_boottime_ms()
  if ms < 0L {
    None
  } else {
    Some(ms)
  }
}

///|
pub fn LeaseBroker::broker_instance_id(self : LeaseBroker) -> String {
  self.broker_instance_id
}

///|
pub fn LeaseBroker::config(self : LeaseBroker) -> BrokerConfig {
  self.config
}

///|
/// Sets or updates a workspace's authoritative view revision and pin digest.
/// Whenever the revision changes, all non-closed sessions in that workspace are fenced immediately.
pub fn LeaseBroker::set_workspace_authority(
  self : LeaseBroker,
  workspace_id : String,
  authority_view_rev : Int64,
  pin_digest : String,
  pin_summary? : String = "authoritative-tier0-pins",
) -> Result[Int64, DreamscapeError] {
  if workspace_id.length() == 0 || pin_digest.length() == 0 {
    return Err(
      DreamscapeError::InvalidInput(
        "workspace_id and pin_digest must be non-empty",
      ),
    )
  }
  if authority_view_rev < 0L {
    return Err(
      DreamscapeError::InvalidInput("authority_view_rev must be non-negative"),
    )
  }
  let changed = match self.workspaces.get(workspace_id) {
    Some(existing) => {
      if authority_view_rev < existing.authority_view_rev {
        return Err(
          DreamscapeError::StaleGeneration(
            "authority_view_rev cannot regress from " +
            existing.authority_view_rev.to_string() +
            " to " +
            authority_view_rev.to_string(),
          ),
        )
      }
      let rev_changed = authority_view_rev != existing.authority_view_rev ||
        pin_digest != existing.pin_digest
      existing.authority_view_rev = authority_view_rev
      existing.pin_digest = pin_digest
      existing.pin_summary = pin_summary
      rev_changed
    }
    None => {
      self.workspaces.set(workspace_id, {
        authority_view_rev,
        pin_digest,
        pin_summary,
      })
      false
    }
  }
  if changed {
    self.sessions.each(fn(_sid, rec) {
      if rec.workspace_id == workspace_id && !rec.closed {
        broker_fence_session(rec, RecallReason::AuthorityRevisionChanged)
      }
    })
  }
  Ok(authority_view_rev)
}

///|
/// Advances a workspace's authority revision strictly monotonically and fences all active sessions in that workspace.
pub fn LeaseBroker::advance_authority_rev(
  self : LeaseBroker,
  workspace_id : String,
  new_pin_digest? : String = "",
  new_pin_summary? : String = "",
) -> Result[Int64, DreamscapeError] {
  if workspace_id.length() == 0 {
    return Err(DreamscapeError::InvalidInput("workspace_id must be non-empty"))
  }
  let ws = broker_get_or_init_workspace(self, workspace_id)
  let (accepted, next_rev) = @proofs.next_generation_if_current(
    ws.authority_view_rev,
    ws.authority_view_rev,
  )
  if !accepted {
    return Err(
      DreamscapeError::StaleGeneration("authority_view_rev overflowed Int64"),
    )
  }
  ws.authority_view_rev = next_rev
  if new_pin_digest.length() > 0 {
    ws.pin_digest = new_pin_digest
  } else {
    ws.pin_digest = sha256_hex(
      "pins|" + workspace_id + "|rev:" + next_rev.to_string(),
    )
  }
  if new_pin_summary.length() > 0 {
    ws.pin_summary = new_pin_summary
  }
  self.sessions.each(fn(_sid, rec) {
    if rec.workspace_id == workspace_id && !rec.closed {
      broker_fence_session(rec, RecallReason::AuthorityRevisionChanged)
    }
  })
  Ok(next_rev)
}

///|
pub fn LeaseBroker::current_authority_rev(
  self : LeaseBroker,
  workspace_id : String,
) -> Int64 {
  match self.workspaces.get(workspace_id) {
    Some(ws) => ws.authority_view_rev
    None => 1L
  }
}

// ============================================================================
// Session Registration (`SRC-028`, `SRC-030`)
// ============================================================================

///|
/// Registers a supervised CLI session and evaluates its `EnforcementMode` from adapter capabilities (`SRC-028`).
pub fn LeaseBroker::register_session(
  self : LeaseBroker,
  session_id : String,
  launch_id : String,
  workspace_id : String,
  cell_id : String,
  authenticated_scope : String,
  capabilities : AdapterCapabilities,
  os_uid? : Int = getuid(),
) -> Result[SessionState, DreamscapeError] {
  if session_id.length() == 0 ||
    launch_id.length() == 0 ||
    workspace_id.length() == 0 ||
    cell_id.length() == 0 {
    return Err(
      DreamscapeError::InvalidInput(
        "session_id, launch_id, workspace_id, and cell_id must be non-empty",
      ),
    )
  }
  if self.sessions.contains(session_id) {
    return Err(
      DreamscapeError::InvalidInput(
        "session already registered: " + session_id,
      ),
    )
  }
  if self.config.require_os_authority && os_uid < 0 {
    return Err(
      DreamscapeError::AuthorizationDenied(
        "invalid OS authority uid for session registration",
      ),
    )
  }
  let ws = broker_get_or_init_workspace(self, workspace_id)
  let mode = evaluate_enforcement_mode(capabilities)
  let rec : BrokerSessionRecord = {
    session_id,
    launch_id,
    workspace_id,
    cell_id,
    adapter_kind: capabilities.adapter_kind,
    enforcement_mode: mode,
    os_uid,
    authenticated_scope,
    compaction_epoch: 0L,
    authority_view_rev: ws.authority_view_rev,
    lifecycle_state: SessionLifecycleState::AwaitingRecall,
    last_fence_reason: Some(RecallReason::NoActiveLease),
    active_lease_fingerprint: None,
    active_lease_issued_turns: 0L,
    active_lease_issued_tokens: 0L,
    current_turns: 0L,
    current_tokens: 0L,
    last_boottime_ms: 0L,
    generation_seq: 1L,
    last_event_seq: 0L,
    checkpoint_status: CheckpointStatus::NoCheckpointYet,
    checkpoint_failure_count: 0,
    disconnected: false,
    closed: false,
    active_compaction_cycle_id: None,
    seen_event_ids: Map([]),
    consumed_dispatch_ids: Map([]),
    published_dispatch_ids: Map([]),
  }
  self.sessions.set(session_id, rec)
  Ok(broker_snapshot_session(rec))
}

///|
/// Registers an independently tracked forked session (`SRC-030`).
/// Never inherits the parent's active lease; starts fenced and requires its own recall.
pub fn LeaseBroker::register_fork_session(
  self : LeaseBroker,
  parent_session_id : String,
  fork_session_id : String,
  fork_launch_id : String,
  event_id : String,
  capabilities : AdapterCapabilities,
  fork_scope? : String = "",
  os_uid? : Int = getuid(),
) -> Result[SessionStartOutcome, RecallDenial] {
  let parent = match self.sessions.get(parent_session_id) {
    Some(p) => p
    None =>
      return Err(
        broker_make_denial(
          RecallReason::SessionNotRegistered,
          "parent session not registered: " + parent_session_id,
          recovery_available=false,
        ),
      )
  }
  let scope = if fork_scope.length() > 0 {
    fork_scope
  } else {
    parent.authenticated_scope
  }
  match
    self.register_session(
      fork_session_id,
      fork_launch_id,
      parent.workspace_id,
      parent.cell_id,
      scope,
      capabilities,
      os_uid~,
    ) {
    Ok(_) => ()
    Err(e) =>
      return Err(
        broker_make_denial(
          RecallReason::LeaseFieldMismatch("fork_registration"),
          e.message(),
          recovery_available=false,
        ),
      )
  }
  self.handle_session_start(
    fork_session_id,
    event_id,
    SessionStartReason::Fork,
  )
}

///|
pub fn LeaseBroker::session_state(
  self : LeaseBroker,
  session_id : String,
) -> SessionState? {
  match self.sessions.get(session_id) {
    Some(rec) => Some(broker_snapshot_session(rec))
    None => None
  }
}

///|
/// Returns the current workspace authority view revision registered on this broker, if any.
pub fn LeaseBroker::workspace_authority_rev(
  self : LeaseBroker,
  workspace_id : String,
) -> Int64? {
  match self.workspaces.get(workspace_id) {
    Some(ws) => Some(ws.authority_view_rev)
    None => None
  }
}

///|
/// Appends a normalized lifecycle fence transition record to the broker's ordered log (`Sol High #1`).
fn LeaseBroker::record_lifecycle_transition(
  self : LeaseBroker,
  transition : LifecycleFenceTransition,
) -> Unit {
  self.lifecycle_transitions.push(transition)
}

///|
/// Returns a copy of all recorded adapter lifecycle/fence transitions in order (`Sol High #1`),
/// allowing callers/CLI to persist adapter fences into durable broker state.
pub fn LeaseBroker::recorded_lifecycle_transitions(
  self : LeaseBroker,
) -> Array[LifecycleFenceTransition] {
  let out : Array[LifecycleFenceTransition] = []
  for tr in self.lifecycle_transitions {
    out.push(tr)
  }
  out
}

///|
/// Returns the most recent recorded lifecycle/fence transition for `session_id`, if any (`Sol High #1`).
pub fn LeaseBroker::last_lifecycle_transition(
  self : LeaseBroker,
  session_id : String,
) -> LifecycleFenceTransition? {
  let mut i = self.lifecycle_transitions.length() - 1
  while i >= 0 {
    if self.lifecycle_transitions[i].session_id == session_id {
      return Some(self.lifecycle_transitions[i])
    }
    i = i - 1
  }
  None
}

///|
pub fn LeaseBroker::final_session_record(
  self : LeaseBroker,
  session_id : String,
) -> FinalSessionRecord? {
  self.final_records.get(session_id)
}

// ============================================================================
// Lifecycle Handlers (`SRC-029`, `SRC-030`, `SRC-036`, `SRC-037`)
// ============================================================================

///|
/// Handles PreCompact (`SRC-029`):
/// 1. Deduplicates duplicate or late older events (never reopens an expired epoch).
/// 2. Revokes active lease FIRST before any context mutation or checkpoint write.
/// 3. Advances compaction epoch via `@proofs.advance_compaction_epoch`.
/// 4. Synchronizes checkpoint status; on commit failure records missing checkpoint while retaining stale fence.
pub fn LeaseBroker::handle_pre_compact(
  self : LeaseBroker,
  session_id : String,
  event_id : String,
  checkpoint_commit_ok : Bool,
  cycle_id? : String = "",
  event_seq? : Int64 = -1L,
  checkpoint_error? : String = "ssd_checkpoint_commit_failed",
  checkpoint_commit? : (() -> Result[Unit, DreamscapeError])? = None,
) -> Result[PreCompactOutcome, RecallDenial] {
  if event_id.length() == 0 {
    return Err(
      broker_make_denial(
        RecallReason::LeaseFieldMismatch("event_id"),
        "PreCompact event_id must be non-empty",
      ),
    )
  }
  let rec = match self.sessions.get(session_id) {
    Some(r) => r
    None =>
      return Err(
        broker_make_denial(
          RecallReason::SessionNotRegistered,
          "session not registered: " + session_id,
          recovery_available=false,
        ),
      )
  }
  if rec.closed {
    return Err(
      broker_make_denial(
        RecallReason::SessionClosed,
        "cannot apply PreCompact to closed session: " + session_id,
        recovery_available=false,
      ),
    )
  }
  if rec.seen_event_ids.contains(event_id) {
    return Ok({
      session_id,
      event_id,
      deduplicated: true,
      ignored_late_event: false,
      lease_revoked_first: rec.active_lease_fingerprint is None,
      compaction_epoch: rec.compaction_epoch,
      epoch_saturated: rec.last_fence_reason ==
      Some(RecallReason::CompactionEpochSaturated),
      checkpoint_acknowledged: match rec.checkpoint_status {
        CheckpointStatus::Committed(_) => true
        _ => false
      },
      checkpoint_status: rec.checkpoint_status,
      fence_retained: rec.active_lease_fingerprint is None,
      generation_seq: rec.generation_seq,
    })
  }
  if event_seq >= 0L && event_seq < rec.last_event_seq {
    rec.seen_event_ids.set(event_id, true)
    return Ok({
      session_id,
      event_id,
      deduplicated: false,
      ignored_late_event: true,
      lease_revoked_first: rec.active_lease_fingerprint is None,
      compaction_epoch: rec.compaction_epoch,
      epoch_saturated: rec.last_fence_reason ==
      Some(RecallReason::CompactionEpochSaturated),
      checkpoint_acknowledged: false,
      checkpoint_status: rec.checkpoint_status,
      fence_retained: rec.active_lease_fingerprint is None,
      generation_seq: rec.generation_seq,
    })
  }

  // Step 1: Revoke active lease FIRST before changing context or syncing checkpoint.
  broker_fence_session(rec, RecallReason::PreCompactFenced)
  rec.seen_event_ids.set(event_id, true)
  if event_seq >= 0L {
    rec.last_event_seq = event_seq
  }

  // Step 2: Advance compaction epoch via formal kernel.
  let (next_epoch, saturated) = @proofs.advance_compaction_epoch(
    rec.compaction_epoch,
    self.config.max_compaction_epoch,
  )
  rec.compaction_epoch = next_epoch
  if saturated {
    rec.lifecycle_state = SessionLifecycleState::Fenced(
      RecallReason::CompactionEpochSaturated,
    )
    rec.last_fence_reason = Some(RecallReason::CompactionEpochSaturated)
  }

  // Step 3: Track cycle correlation identity if supplied.
  if cycle_id.length() > 0 {
    rec.active_compaction_cycle_id = Some(cycle_id)
  } else {
    rec.active_compaction_cycle_id = Some("cycle-epoch-" + next_epoch.to_string())
  }

  // Step 4: Record SSD checkpoint result while ALWAYS keeping the stale fence.
  let (committed, error) = match checkpoint_commit {
    Some(commit) =>
      match commit() {
        Ok(_) => (true, "")
        Err(e) => (false, e.message())
      }
    None => (checkpoint_commit_ok, checkpoint_error)
  }
  let ack = if committed {
    rec.checkpoint_status = CheckpointStatus::Committed(next_epoch)
    true
  } else {
    let err_msg = if error.length() > 0 {
      error
    } else {
      "ssd_checkpoint_commit_failed"
    }
    rec.checkpoint_status = CheckpointStatus::MissingPreCompact(
      next_epoch,
      err_msg,
    )
    false
  }

  Ok({
    session_id,
    event_id,
    deduplicated: false,
    ignored_late_event: false,
    lease_revoked_first: true,
    compaction_epoch: next_epoch,
    epoch_saturated: saturated,
    checkpoint_acknowledged: ack,
    checkpoint_status: rec.checkpoint_status,
    fence_retained: true,
    generation_seq: rec.generation_seq,
  })
}

///|
/// Handles PostCompact (`SRC-029`, `SRC-036`): correlates with PreCompact cycle or fences conservatively.
pub fn LeaseBroker::handle_post_compact(
  self : LeaseBroker,
  session_id : String,
  event_id : String,
  cycle_id? : String = "",
  event_seq? : Int64 = -1L,
) -> Result[PostCompactOutcome, RecallDenial] {
  if event_id.length() == 0 {
    return Err(
      broker_make_denial(
        RecallReason::LeaseFieldMismatch("event_id"),
        "PostCompact event_id must be non-empty",
      ),
    )
  }
  let rec = match self.sessions.get(session_id) {
    Some(r) => r
    None =>
      return Err(
        broker_make_denial(
          RecallReason::SessionNotRegistered,
          "session not registered: " + session_id,
          recovery_available=false,
        ),
      )
  }
  if rec.closed {
    return Err(
      broker_make_denial(
        RecallReason::SessionClosed,
        "cannot apply PostCompact to closed session: " + session_id,
        recovery_available=false,
      ),
    )
  }
  if rec.seen_event_ids.contains(event_id) {
    return Ok({
      session_id,
      event_id,
      deduplicated: true,
      correlated_with_pre_compact: rec.active_compaction_cycle_id is Some(_),
      compaction_epoch: rec.compaction_epoch,
      fence_retained: rec.active_lease_fingerprint is None,
      generation_seq: rec.generation_seq,
    })
  }
  rec.seen_event_ids.set(event_id, true)
  if event_seq >= 0L && event_seq > rec.last_event_seq {
    rec.last_event_seq = event_seq
  }
  let correlated = match rec.active_compaction_cycle_id {
    Some(active_cid) =>
      if cycle_id.length() > 0 {
        active_cid == cycle_id
      } else {
        true
      }
    None => false
  }
  if !correlated {
    // Uncorrelated or missed PreCompact: fence conservatively and advance epoch.
    broker_fence_session(rec, RecallReason::PreCompactFenced)
    let (next_epoch, saturated) = @proofs.advance_compaction_epoch(
      rec.compaction_epoch,
      self.config.max_compaction_epoch,
    )
    rec.compaction_epoch = next_epoch
    if saturated {
      rec.lifecycle_state = SessionLifecycleState::Fenced(
        RecallReason::CompactionEpochSaturated,
      )
      rec.last_fence_reason = Some(RecallReason::CompactionEpochSaturated)
    }
    rec.checkpoint_status = CheckpointStatus::MissingPreCompact(
      next_epoch,
      "uncorrelated_post_compact_without_pre_compact",
    )
  } else {
    // Keep fenced until recall completes.
    rec.active_lease_fingerprint = None
  }
  Ok({
    session_id,
    event_id,
    deduplicated: false,
    correlated_with_pre_compact: correlated,
    compaction_epoch: rec.compaction_epoch,
    fence_retained: true,
    generation_seq: rec.generation_seq,
  })
}

///|
/// Handles SessionStart (`SRC-030`) for Startup, Resume, Clear, Compact, and Fork.
/// Deduplicates duplicate/late event IDs (never reopens an expired epoch),
/// fences any old lease, and emits a deterministic authoritative preview WITHOUT granting a lease.
pub fn LeaseBroker::handle_session_start(
  self : LeaseBroker,
  session_id : String,
  event_id : String,
  reason : SessionStartReason,
  cycle_id? : String = "",
  event_seq? : Int64 = -1L,
) -> Result[SessionStartOutcome, RecallDenial] {
  if event_id.length() == 0 {
    return Err(
      broker_make_denial(
        RecallReason::LeaseFieldMismatch("event_id"),
        "SessionStart event_id must be non-empty",
      ),
    )
  }
  let rec = match self.sessions.get(session_id) {
    Some(r) => r
    None =>
      return Err(
        broker_make_denial(
          RecallReason::SessionNotRegistered,
          "session not registered: " + session_id,
          recovery_available=false,
        ),
      )
  }
  if rec.closed {
    return Err(
      broker_make_denial(
        RecallReason::SessionClosed,
        "closed session cannot be restarted; register a new session: " +
        session_id,
        recovery_available=false,
      ),
    )
  }
  let ws = broker_get_or_init_workspace(self, rec.workspace_id)

  // Duplicate event delivery from multiple adapters -> single ordered transition.
  if rec.seen_event_ids.contains(event_id) {
    return Ok({
      session_id,
      event_id,
      reason,
      deduplicated: true,
      ignored_late_event: false,
      old_lease_fenced: rec.active_lease_fingerprint is None,
      lease_granted: false,
      compaction_epoch: rec.compaction_epoch,
      authority_view_rev: ws.authority_view_rev,
      deterministic_preview: broker_render_deterministic_preview(
        rec,
        ws,
        reason,
      ),
      recall_command: CANONICAL_RECALL_COMMAND,
      generation_seq: rec.generation_seq,
    })
  }

  // Late older event -> ignore without reopening expired epoch or mutating state.
  if event_seq >= 0L && event_seq < rec.last_event_seq {
    rec.seen_event_ids.set(event_id, true)
    return Ok({
      session_id,
      event_id,
      reason,
      deduplicated: false,
      ignored_late_event: true,
      old_lease_fenced: rec.active_lease_fingerprint is None,
      lease_granted: false,
      compaction_epoch: rec.compaction_epoch,
      authority_view_rev: ws.authority_view_rev,
      deterministic_preview: broker_render_deterministic_preview(
        rec,
        ws,
        reason,
      ),
      recall_command: CANONICAL_RECALL_COMMAND,
      generation_seq: rec.generation_seq,
    })
  }

  let had_active_lease = rec.active_lease_fingerprint is Some(_)
  rec.seen_event_ids.set(event_id, true)
  if event_seq >= 0L {
    rec.last_event_seq = event_seq
  }

  // Always fence any old lease before preview.
  broker_fence_session(rec, RecallReason::SessionStartFenced(reason))

  // Correlate compact SessionStart with an already-advanced PreCompact cycle.
  let correlated_compact = match (reason, rec.active_compaction_cycle_id) {
    (SessionStartReason::Compact, Some(active_cid)) =>
      if cycle_id.length() > 0 {
        active_cid == cycle_id
      } else {
        true
      }
    _ => false
  }
  if correlated_compact {
    rec.active_compaction_cycle_id = None
  } else {
    // Advance epoch monotonically so any prior lease can never be replayed.
    let should_advance = match reason {
      SessionStartReason::Clear
      | SessionStartReason::Compact
      | SessionStartReason::Fork
      | SessionStartReason::Resume => true
      SessionStartReason::Startup => had_active_lease || rec.compaction_epoch > 0L
    }
    if should_advance {
      let (next_epoch, saturated) = @proofs.advance_compaction_epoch(
        rec.compaction_epoch,
        self.config.max_compaction_epoch,
      )
      rec.compaction_epoch = next_epoch
      if saturated {
        rec.lifecycle_state = SessionLifecycleState::Fenced(
          RecallReason::CompactionEpochSaturated,
        )
        rec.last_fence_reason = Some(RecallReason::CompactionEpochSaturated)
      }
    }
    rec.active_compaction_cycle_id = None
  }

  rec.authority_view_rev = ws.authority_view_rev
  let preview = broker_render_deterministic_preview(rec, ws, reason)

  Ok({
    session_id,
    event_id,
    reason,
    deduplicated: false,
    ignored_late_event: false,
    old_lease_fenced: true,
    lease_granted: false,
    compaction_epoch: rec.compaction_epoch,
    authority_view_rev: ws.authority_view_rev,
    deterministic_preview: preview,
    recall_command: CANONICAL_RECALL_COMMAND,
    generation_seq: rec.generation_seq,
  })
}

// ============================================================================
// Recall Completion & Freshness Lease Issuance (`SRC-031`)
// ============================================================================

///|
/// Creates a broker-owned, single-use `RecallDeliveryRecord` bound to the session's current
/// `(scope, compaction_epoch, authority_view_rev, pin_digest, packet_digest, generation_seq)`.
/// Must be consumed ONCE by `complete_recall_delivery_and_issue_lease` or
/// `complete_recall_and_issue_lease(..., delivery_id=Some(record.delivery_id))` (`Sol High #2`).
pub fn LeaseBroker::begin_recall_delivery(
  self : LeaseBroker,
  session_id : String,
  authenticated_scope : String,
  compaction_epoch : Int64,
  authority_view_rev : Int64,
  pin_digest : String,
  packet_digest : String,
) -> Result[RecallDeliveryRecord, RecallDenial] {
  let rec = match self.sessions.get(session_id) {
    Some(r) => r
    None =>
      return Err(
        broker_make_denial(
          RecallReason::SessionNotRegistered,
          "session not registered: " + session_id,
          recovery_available=false,
        ),
      )
  }
  if rec.closed {
    return Err(
      broker_make_denial(
        RecallReason::SessionClosed,
        "cannot begin recall delivery for closed session: " + session_id,
        recovery_available=false,
      ),
    )
  }
  if rec.disconnected {
    return Err(
      broker_make_denial(
        RecallReason::AdapterDisconnected,
        "adapter is disconnected; reconnect before recall delivery",
      ),
    )
  }
  match rec.enforcement_mode {
    EnforcementMode::Advisory(missing) =>
      return Err(
        broker_make_denial(
          RecallReason::AdvisoryModeOnly(missing),
          "session is in advisory mode and cannot hold an enforced freshness lease",
        ),
      )
    EnforcementMode::Enforced => ()
  }
  if rec.last_fence_reason == Some(RecallReason::CompactionEpochSaturated) {
    return Err(
      broker_make_denial(
        RecallReason::CompactionEpochSaturated,
        "compaction epoch limit reached; start a fresh session",
        recovery_available=false,
      ),
    )
  }
  if authenticated_scope.length() == 0 {
    broker_fence_session(rec, RecallReason::ScopeUnknown)
    return Err(
      broker_make_denial(
        RecallReason::ScopeUnknown,
        "authenticated_scope must be non-empty for recall delivery",
      ),
    )
  }
  if pin_digest.length() == 0 || packet_digest.length() == 0 {
    return Err(
      broker_make_denial(
        RecallReason::LeaseFieldMismatch("digests"),
        "pin_digest and packet_digest must be non-empty",
      ),
    )
  }
  if compaction_epoch != rec.compaction_epoch {
    broker_fence_session(rec, RecallReason::CompactionEpochStale)
    return Err(
      broker_make_denial(
        RecallReason::CompactionEpochStale,
        "recall delivery compaction_epoch (" +
        compaction_epoch.to_string() +
        ") does not match session epoch (" +
        rec.compaction_epoch.to_string() +
        ")",
      ),
    )
  }
  let ws = broker_get_or_init_workspace(self, rec.workspace_id)
  if authority_view_rev != ws.authority_view_rev {
    broker_fence_session(rec, RecallReason::AuthorityRevisionChanged)
    return Err(
      broker_make_denial(
        RecallReason::AuthorityRevisionChanged,
        "authority changed before recall delivery began (requested rev=" +
        authority_view_rev.to_string() +
        ", current rev=" +
        ws.authority_view_rev.to_string() +
        "); run recall again",
      ),
    )
  }
  let seq = self.delivery_seq + 1L
  self.delivery_seq = seq
  let id_mac = hmac_sha256_hex(
    self.signing_key,
    "selune.recall.delivery.v1|" +
    self.broker_instance_id +
    "|" +
    session_id +
    "|" +
    seq.to_string() +
    "|" +
    authenticated_scope +
    "|" +
    compaction_epoch.to_string() +
    "|" +
    ws.authority_view_rev.to_string() +
    "|" +
    pin_digest +
    "|" +
    packet_digest,
  )
  let delivery_id = "rcd-" +
    seq.to_string() +
    "-" +
    broker_slice_prefix(id_mac, 24)
  let record : RecallDeliveryRecord = {
    delivery_id,
    broker_instance_id: self.broker_instance_id,
    session_id: rec.session_id,
    workspace_id: rec.workspace_id,
    authenticated_scope,
    session_scope_at_begin: rec.authenticated_scope,
    compaction_epoch: rec.compaction_epoch,
    authority_view_rev: ws.authority_view_rev,
    pin_digest,
    packet_digest,
    created_generation_seq: rec.generation_seq,
    consumed: false,
  }
  self.pending_deliveries.set(delivery_id, record)
  Ok(record)
}

///|
/// Inspects a broker-owned `RecallDeliveryRecord` by `delivery_id`.
pub fn LeaseBroker::recall_delivery_record(
  self : LeaseBroker,
  delivery_id : String,
) -> RecallDeliveryRecord? {
  self.pending_deliveries.get(delivery_id)
}

///|
/// Consumes a broker-owned single-use `RecallDeliveryRecord` ONCE and issues a signed
/// `FreshnessLease` (`SRC-031`, Sol High #2).
/// Rejects any delivery whose recorded `compaction_epoch`, `authenticated_scope`,
/// `authority_view_rev`, or `generation_seq` no longer matches the session's current state
/// so a pre-compaction packet can NEVER be signed under a post-compaction epoch.
pub fn LeaseBroker::complete_recall_delivery_and_issue_lease(
  self : LeaseBroker,
  delivery_id : String,
  issued_boottime_ms : Int64,
  issued_turns : Int64,
  issued_tokens : Int64,
  current_scope? : String? = None,
) -> Result[FreshnessLease, RecallDenial] {
  if delivery_id.length() == 0 {
    return Err(
      broker_make_denial(
        RecallReason::LeaseFieldMismatch("delivery_id"),
        "recall delivery_id must be non-empty",
      ),
    )
  }
  let delivery = match self.pending_deliveries.get(delivery_id) {
    Some(d) => d
    None =>
      return Err(
        broker_make_denial(
          RecallReason::LeaseFieldMismatch("delivery_id"),
          "unknown or pre-restart recall delivery_id: " + delivery_id,
        ),
      )
  }
  if delivery.consumed {
    return Err(
      broker_make_denial(
        RecallReason::DispatchReplayed,
        "recall delivery_id already consumed under single-use policy: " +
        delivery_id,
      ),
    )
  }
  // Consume immediately (single-use even if validation fails below).
  self.pending_deliveries.set(delivery_id, {
    delivery_id: delivery.delivery_id,
    broker_instance_id: delivery.broker_instance_id,
    session_id: delivery.session_id,
    workspace_id: delivery.workspace_id,
    authenticated_scope: delivery.authenticated_scope,
    session_scope_at_begin: delivery.session_scope_at_begin,
    compaction_epoch: delivery.compaction_epoch,
    authority_view_rev: delivery.authority_view_rev,
    pin_digest: delivery.pin_digest,
    packet_digest: delivery.packet_digest,
    created_generation_seq: delivery.created_generation_seq,
    consumed: true,
  })
  if !constant_time_eq_str(delivery.broker_instance_id, self.broker_instance_id) {
    return Err(
      broker_make_denial(
        RecallReason::BrokerRestarted,
        "recall delivery belongs to an obsolete or foreign broker instance",
      ),
    )
  }
  let rec = match self.sessions.get(delivery.session_id) {
    Some(r) => r
    None =>
      return Err(
        broker_make_denial(
          RecallReason::SessionNotRegistered,
          "session not registered: " + delivery.session_id,
          recovery_available=false,
        ),
      )
  }
  if rec.closed {
    return Err(
      broker_make_denial(
        RecallReason::SessionClosed,
        "cannot issue lease for closed session: " + delivery.session_id,
        recovery_available=false,
      ),
    )
  }
  if rec.disconnected {
    return Err(
      broker_make_denial(
        RecallReason::AdapterDisconnected,
        "adapter is disconnected; reconnect before recall can issue freshness",
      ),
    )
  }
  match rec.enforcement_mode {
    EnforcementMode::Advisory(missing) =>
      return Err(
        broker_make_denial(
          RecallReason::AdvisoryModeOnly(missing),
          "session is in advisory mode and cannot hold an enforced freshness lease",
        ),
      )
    EnforcementMode::Enforced => ()
  }
  if rec.last_fence_reason == Some(RecallReason::CompactionEpochSaturated) {
    return Err(
      broker_make_denial(
        RecallReason::CompactionEpochSaturated,
        "compaction epoch limit reached; start a fresh session",
        recovery_available=false,
      ),
    )
  }
  if issued_boottime_ms < 0L {
    return Err(
      broker_make_denial(
        RecallReason::CounterUnknown("boottime_ms"),
        "issued_boottime_ms must be non-negative",
      ),
    )
  }
  if issued_turns < 0L {
    return Err(
      broker_make_denial(
        RecallReason::CounterUnknown("turns"),
        "issued_turns must be non-negative",
      ),
    )
  }
  if issued_tokens < 0L {
    return Err(
      broker_make_denial(
        RecallReason::CounterUnknown("tokens"),
        "issued_tokens must be non-negative",
      ),
    )
  }
  if issued_boottime_ms < rec.last_boottime_ms {
    broker_fence_session(rec, RecallReason::CounterRegression("boottime_ms"))
    return Err(
      broker_make_denial(
        RecallReason::CounterRegression("boottime_ms"),
        "issued_boottime_ms regressed below observed session boot clock",
      ),
    )
  }
  if issued_turns < rec.current_turns {
    broker_fence_session(rec, RecallReason::CounterRegression("turns"))
    return Err(
      broker_make_denial(
        RecallReason::CounterRegression("turns"),
        "issued_turns regressed below observed session turn counter",
      ),
    )
  }
  if issued_tokens < rec.current_tokens {
    broker_fence_session(rec, RecallReason::CounterRegression("tokens"))
    return Err(
      broker_make_denial(
        RecallReason::CounterRegression("tokens"),
        "issued_tokens regressed below observed session token counter",
      ),
    )
  }

  // Reject stale delivery whose recorded compaction epoch no longer matches current session epoch.
  if delivery.compaction_epoch != rec.compaction_epoch {
    broker_fence_session(rec, RecallReason::CompactionEpochStale)
    return Err(
      broker_make_denial(
        RecallReason::CompactionEpochStale,
        "recall delivery began under stale compaction_epoch=" +
        delivery.compaction_epoch.to_string() +
        " (current epoch=" +
        rec.compaction_epoch.to_string() +
        "); run recall again",
      ),
    )
  }

  // Reject stale delivery if scope changed while delivery was in flight.
  match current_scope {
    Some(cs) if cs.length() == 0 => {
      broker_fence_session(rec, RecallReason::ScopeUnknown)
      return Err(
        broker_make_denial(
          RecallReason::ScopeUnknown,
          "current scope is empty when completing recall delivery",
        ),
      )
    }
    Some(cs) if cs != delivery.authenticated_scope => {
      broker_fence_session(rec, RecallReason::ScopeChanged)
      return Err(
        broker_make_denial(
          RecallReason::ScopeChanged,
          "recall delivery scope '" +
          delivery.authenticated_scope +
          "' no longer matches current scope '" +
          cs +
          "'",
        ),
      )
    }
    _ => ()
  }
  if rec.authenticated_scope != delivery.session_scope_at_begin &&
    rec.authenticated_scope != delivery.authenticated_scope {
    broker_fence_session(rec, RecallReason::ScopeChanged)
    return Err(
      broker_make_denial(
        RecallReason::ScopeChanged,
        "session scope changed mid-recall delivery; run recall again",
      ),
    )
  }

  // Revalidate delivered packet against current workspace authority revision (`SRC-031`).
  let ws = broker_get_or_init_workspace(self, rec.workspace_id)
  if delivery.authority_view_rev != ws.authority_view_rev {
    broker_fence_session(rec, RecallReason::AuthorityRevisionChanged)
    return Err(
      broker_make_denial(
        RecallReason::AuthorityRevisionChanged,
        "authority changed mid-recall (delivered rev=" +
        delivery.authority_view_rev.to_string() +
        ", current rev=" +
        ws.authority_view_rev.to_string() +
        "); run recall again",
      ),
    )
  }

  // Reject if any intervening lifecycle fence/generation update occurred mid-delivery.
  if delivery.created_generation_seq != rec.generation_seq {
    return Err(
      broker_make_denial(
        RecallReason::DispatchStaleGeneration,
        "session generation changed during recall delivery (began at gen=" +
        delivery.created_generation_seq.to_string() +
        ", current gen=" +
        rec.generation_seq.to_string() +
        "); run recall again",
      ),
    )
  }

  let payload : LeasePayload = {
    broker_instance_id: self.broker_instance_id,
    launch_id: rec.launch_id,
    workspace_id: rec.workspace_id,
    cell_id: rec.cell_id,
    session_id: rec.session_id,
    authenticated_scope: delivery.authenticated_scope,
    compaction_epoch: delivery.compaction_epoch,
    authority_view_rev: delivery.authority_view_rev,
    pin_digest: delivery.pin_digest,
    packet_digest: delivery.packet_digest,
    policy_version: self.config.policy_version,
    issued_boottime_ms,
    issued_turns,
    issued_tokens,
  }
  let sig = hmac_sha256_hex(self.signing_key, payload.canonical_tuple())
  let lease : FreshnessLease = { payload, signature_hex: sig }

  rec.authenticated_scope = delivery.authenticated_scope
  rec.authority_view_rev = ws.authority_view_rev
  rec.lifecycle_state = SessionLifecycleState::Fresh
  rec.last_fence_reason = None
  rec.active_lease_fingerprint = Some(broker_lease_fingerprint(sig))
  rec.active_lease_issued_turns = issued_turns
  rec.active_lease_issued_tokens = issued_tokens
  rec.current_turns = issued_turns
  rec.current_tokens = issued_tokens
  rec.last_boottime_ms = issued_boottime_ms
  rec.generation_seq = rec.generation_seq + 1L

  Ok(lease)
}

///|
/// Completes recall and issues a domain-separated HMAC-SHA-256 signed `FreshnessLease` (`SRC-031`, `Sol High #2`).
/// REQUIRES an explicit pre-issued `delivery_id` created earlier via `begin_recall_delivery`.
/// NEVER mints a fresh delivery record under the current epoch at completion time: omitting
/// `delivery_id` (passing `None`) fails closed with `RecallReason::NoActiveLease` (maps to
/// `DreamscapeError::LeaseExpired`), and any unknown, already-consumed, mismatched, or
/// wrong-epoch `delivery_id` fails closed and burns the single-use record.
pub fn LeaseBroker::complete_recall_and_issue_lease(
  self : LeaseBroker,
  session_id : String,
  authenticated_scope : String,
  recall_authority_view_rev : Int64,
  pin_digest : String,
  packet_digest : String,
  issued_boottime_ms : Int64,
  issued_turns : Int64,
  issued_tokens : Int64,
  delivery_id? : String? = None,
  expected_epoch? : Int64? = None,
  current_scope? : String? = None,
) -> Result[FreshnessLease, RecallDenial] {
  match delivery_id {
    None =>
      Err(
        broker_make_denial(
          RecallReason::NoActiveLease,
          "complete_recall_and_issue_lease requires a pre-issued delivery_id from begin_recall_delivery; refusing to mint a delivery record at completion time",
        ),
      )
    Some(did) => {
      if did.length() == 0 {
        return Err(
          broker_make_denial(
            RecallReason::LeaseFieldMismatch("delivery_id"),
            "recall delivery_id must be non-empty",
          ),
        )
      }
      match self.pending_deliveries.get(did) {
        None =>
          return Err(
            broker_make_denial(
              RecallReason::LeaseFieldMismatch("delivery_id"),
              "unknown or pre-restart recall delivery_id: " + did,
            ),
          )
        Some(d) =>
          if d.consumed {
            return Err(
              broker_make_denial(
                RecallReason::DispatchReplayed,
                "recall delivery_id already consumed under single-use policy: " +
                did,
              ),
            )
          } else {
            let epoch_mismatch = match expected_epoch {
              Some(exp_ep) => d.compaction_epoch != exp_ep
              None => false
            }
            if epoch_mismatch {
              // Burn mismatched single-use delivery so it cannot be retried under another epoch.
              self.pending_deliveries.set(did, {
                delivery_id: d.delivery_id,
                broker_instance_id: d.broker_instance_id,
                session_id: d.session_id,
                workspace_id: d.workspace_id,
                authenticated_scope: d.authenticated_scope,
                session_scope_at_begin: d.session_scope_at_begin,
                compaction_epoch: d.compaction_epoch,
                authority_view_rev: d.authority_view_rev,
                pin_digest: d.pin_digest,
                packet_digest: d.packet_digest,
                created_generation_seq: d.created_generation_seq,
                consumed: true,
              })
              return Err(
                broker_make_denial(
                  RecallReason::CompactionEpochStale,
                  "recall delivery compaction_epoch=" +
                  d.compaction_epoch.to_string() +
                  " does not match expected_epoch",
                ),
              )
            }
            if d.session_id != session_id ||
              d.authenticated_scope != authenticated_scope ||
              d.authority_view_rev != recall_authority_view_rev ||
              d.pin_digest != pin_digest ||
              d.packet_digest != packet_digest {
              // Invalidate mismatched single-use delivery so it cannot be probed/reused.
              self.pending_deliveries.set(did, {
                delivery_id: d.delivery_id,
                broker_instance_id: d.broker_instance_id,
                session_id: d.session_id,
                workspace_id: d.workspace_id,
                authenticated_scope: d.authenticated_scope,
                session_scope_at_begin: d.session_scope_at_begin,
                compaction_epoch: d.compaction_epoch,
                authority_view_rev: d.authority_view_rev,
                pin_digest: d.pin_digest,
                packet_digest: d.packet_digest,
                created_generation_seq: d.created_generation_seq,
                consumed: true,
              })
              return Err(
                broker_make_denial(
                  RecallReason::LeaseFieldMismatch("delivery_record"),
                  "recall completion arguments do not match broker-owned RecallDeliveryRecord",
                ),
              )
            }
          }
      }
      self.complete_recall_delivery_and_issue_lease(
        did,
        issued_boottime_ms,
        issued_turns,
        issued_tokens,
        current_scope~,
      )
    }
  }
}

// ============================================================================
// Freshness Verification (`SRC-031`, `SRC-032`)
// ============================================================================

///|
/// Verifies signature, broker instance, session/scope/epoch/authority bindings,
/// and exact age (30m), turn (30), and positive-delta token (64,000) bounds via `@proofs.freshness_window`.
/// Fails closed if any required counter is unknown (`None`) in `Enforced` mode (`SRC-032`).
pub fn LeaseBroker::verify_freshness(
  self : LeaseBroker,
  lease : FreshnessLease,
  current_boottime_ms : Int64?,
  current_turns : Int64?,
  current_tokens : Int64?,
  current_scope : String?,
  current_authority_rev : Int64?,
) -> Result[FreshnessCheckOk, RecallDenial] {
  // 1. Reject pre-restart or foreign broker instances first (`SRC-031`, `SRC-036`).
  if !constant_time_eq_str(
      lease.payload.broker_instance_id,
      self.broker_instance_id,
    ) {
    return Err(
      broker_make_denial(
        RecallReason::BrokerRestarted,
        "lease was signed by an obsolete or foreign broker instance",
      ),
    )
  }

  // 2. Verify domain-separated HMAC-SHA-256 signature in constant time (`SRC-031`).
  let expected_sig = hmac_sha256_hex(
    self.signing_key,
    lease.payload.canonical_tuple(),
  )
  if !constant_time_eq_str(expected_sig, lease.signature_hex) {
    return Err(
      broker_make_denial(
        RecallReason::LeaseSignatureInvalid,
        "lease HMAC-SHA-256 signature verification failed",
      ),
    )
  }

  // 3. Policy version binding.
  if lease.payload.policy_version != self.config.policy_version {
    return Err(
      broker_make_denial(
        RecallReason::LeaseFieldMismatch("policy_version"),
        "lease policy_version does not match active broker policy",
      ),
    )
  }

  // 4. Session existence, enforcement mode, lifecycle, and identity bindings.
  let rec = match self.sessions.get(lease.payload.session_id) {
    Some(r) => r
    None =>
      return Err(
        broker_make_denial(
          RecallReason::SessionNotRegistered,
          "lease session is not registered: " + lease.payload.session_id,
          recovery_available=false,
        ),
      )
  }
  match rec.enforcement_mode {
    EnforcementMode::Advisory(missing) =>
      return Err(
        broker_make_denial(
          RecallReason::AdvisoryModeOnly(missing),
          "session is in advisory-only mode",
        ),
      )
    EnforcementMode::Enforced => ()
  }
  if rec.closed {
    return Err(
      broker_make_denial(
        RecallReason::SessionClosed,
        "session is closed; register a new session and run recall",
        recovery_available=false,
      ),
    )
  }
  if rec.disconnected {
    return Err(
      broker_make_denial(
        RecallReason::AdapterDisconnected,
        "adapter event continuity lost; reconnect and run recall",
      ),
    )
  }
  if lease.payload.launch_id != rec.launch_id {
    return Err(
      broker_make_denial(
        RecallReason::LeaseFieldMismatch("launch_id"),
        "lease launch_id does not match registered session",
      ),
    )
  }
  if lease.payload.workspace_id != rec.workspace_id {
    return Err(
      broker_make_denial(
        RecallReason::LeaseFieldMismatch("workspace_id"),
        "lease workspace_id does not match registered session",
      ),
    )
  }
  if lease.payload.cell_id != rec.cell_id {
    return Err(
      broker_make_denial(
        RecallReason::LeaseFieldMismatch("cell_id"),
        "lease cell_id does not match registered session",
      ),
    )
  }
  if lease.payload.compaction_epoch != rec.compaction_epoch {
    return Err(
      broker_make_denial(
        RecallReason::CompactionEpochStale,
        "lease compaction_epoch is stale",
      ),
    )
  }

  // 5. Ensure lease is the currently active unrevoked lease for this session.
  let presented_fp = broker_lease_fingerprint(lease.signature_hex)
  match rec.active_lease_fingerprint {
    None => {
      let reason = match rec.last_fence_reason {
        Some(r) => r
        None => RecallReason::NoActiveLease
      }
      return Err(
        broker_make_denial(
          reason,
          "session has no active lease; recall required",
        ),
      )
    }
    Some(active_fp) =>
      if !constant_time_eq_str(active_fp, presented_fp) {
        return Err(
          broker_make_denial(
            RecallReason::NoActiveLease,
            "lease has been revoked or superseded by a newer recall",
          ),
        )
      }
  }

  // 6. Scope verification (`SRC-031`, `SRC-033`).
  let scope = match current_scope {
    Some(s) if s.length() > 0 => s
    _ => {
      broker_fence_session(rec, RecallReason::ScopeUnknown)
      return Err(
        broker_make_denial(
          RecallReason::ScopeUnknown,
          "current scope is unknown; prior scope fenced and recall required",
        ),
      )
    }
  }
  if scope != lease.payload.authenticated_scope ||
    scope != rec.authenticated_scope {
    broker_fence_session(rec, RecallReason::ScopeChanged)
    return Err(
      broker_make_denial(
        RecallReason::ScopeChanged,
        "scope changed from '" +
        lease.payload.authenticated_scope +
        "' to '" +
        scope +
        "'; recall required",
      ),
    )
  }

  // 7. Authority revision verification (`SRC-031`).
  let passed_rev = match current_authority_rev {
    Some(r) if r >= 0L => r
    _ => {
      broker_fence_session(
        rec,
        RecallReason::CounterUnknown("authority_view_rev"),
      )
      return Err(
        broker_make_denial(
          RecallReason::CounterUnknown("authority_view_rev"),
          "authority revision is unknown in enforced mode; failing closed",
        ),
      )
    }
  }
  let broker_rev = self.current_authority_rev(rec.workspace_id)
  if lease.payload.authority_view_rev != broker_rev ||
    passed_rev != broker_rev {
    broker_fence_session(rec, RecallReason::AuthorityRevisionChanged)
    return Err(
      broker_make_denial(
        RecallReason::AuthorityRevisionChanged,
        "authority revision changed; recall required",
      ),
    )
  }

  // 8. Required counters fail-closed check + exact `@proofs.freshness_window` checks (`SRC-032`).
  let now_ms = match current_boottime_ms {
    Some(v) => v
    None => {
      broker_fence_session(rec, RecallReason::CounterUnknown("boottime_ms"))
      return Err(
        broker_make_denial(
          RecallReason::CounterUnknown("boottime_ms"),
          "boot-time clock cannot be verified in enforced mode; failing closed",
        ),
      )
    }
  }
  if now_ms < 0L ||
    now_ms < lease.payload.issued_boottime_ms ||
    now_ms < rec.last_boottime_ms {
    broker_fence_session(rec, RecallReason::CounterRegression("boottime_ms"))
    return Err(
      broker_make_denial(
        RecallReason::CounterRegression("boottime_ms"),
        "boot-time clock regressed before lease issuance or prior observation; recall required",
      ),
    )
  }
  if !@proofs.freshness_window(
      lease.payload.issued_boottime_ms,
      now_ms,
      self.config.max_age_ms,
    ) {
    broker_fence_session(rec, RecallReason::AgeLimitReached)
    return Err(
      broker_make_denial(
        RecallReason::AgeLimitReached,
        "lease age reached configured limit (" +
        self.config.max_age_ms.to_string() +
        " ms)",
      ),
    )
  }

  let now_turns = match current_turns {
    Some(v) => v
    None => {
      broker_fence_session(rec, RecallReason::CounterUnknown("turns"))
      return Err(
        broker_make_denial(
          RecallReason::CounterUnknown("turns"),
          "completed turn counter cannot be verified in enforced mode; failing closed",
        ),
      )
    }
  }
  if now_turns < 0L ||
    now_turns < lease.payload.issued_turns ||
    now_turns < rec.current_turns {
    broker_fence_session(rec, RecallReason::CounterRegression("turns"))
    return Err(
      broker_make_denial(
        RecallReason::CounterRegression("turns"),
        "turn counter regressed before lease issuance or prior observation; recall required",
      ),
    )
  }
  if !@proofs.freshness_window(
      lease.payload.issued_turns,
      now_turns,
      self.config.max_turns,
    ) {
    broker_fence_session(rec, RecallReason::TurnLimitReached)
    return Err(
      broker_make_denial(
        RecallReason::TurnLimitReached,
        "completed turns reached configured limit (" +
        self.config.max_turns.to_string() +
        ")",
      ),
    )
  }

  let now_tokens = match current_tokens {
    Some(v) => v
    None => {
      broker_fence_session(rec, RecallReason::CounterUnknown("tokens"))
      return Err(
        broker_make_denial(
          RecallReason::CounterUnknown("tokens"),
          "observed token counter cannot be verified in enforced mode; failing closed",
        ),
      )
    }
  }
  if now_tokens < 0L ||
    now_tokens < lease.payload.issued_tokens ||
    now_tokens < rec.current_tokens {
    broker_fence_session(rec, RecallReason::CounterRegression("tokens"))
    return Err(
      broker_make_denial(
        RecallReason::CounterRegression("tokens"),
        "token counter regressed before lease issuance or prior observation; recall required",
      ),
    )
  }
  if !@proofs.freshness_window(
      lease.payload.issued_tokens,
      now_tokens,
      self.config.max_tokens,
    ) {
    broker_fence_session(rec, RecallReason::TokenLimitReached)
    return Err(
      broker_make_denial(
        RecallReason::TokenLimitReached,
        "observed positive-delta tokens reached configured limit (" +
        self.config.max_tokens.to_string() +
        ")",
      ),
    )
  }

  // Advance monotonic broker-tracked observation high-water marks on verified freshness.
  if now_ms > rec.last_boottime_ms {
    rec.last_boottime_ms = now_ms
  }
  if now_turns > rec.current_turns {
    rec.current_turns = now_turns
  }
  if now_tokens > rec.current_tokens {
    rec.current_tokens = now_tokens
  }

  Ok({
    session_id: rec.session_id,
    workspace_id: rec.workspace_id,
    authenticated_scope: scope,
    compaction_epoch: rec.compaction_epoch,
    authority_view_rev: broker_rev,
    generation_seq: rec.generation_seq,
    remaining_age_ms: self.config.max_age_ms -
    (now_ms - lease.payload.issued_boottime_ms),
    remaining_turns: self.config.max_turns -
    (now_turns - lease.payload.issued_turns),
    remaining_tokens: self.config.max_tokens -
    (now_tokens - lease.payload.issued_tokens),
  })
}

// ============================================================================
// Prompt & Protected Tool Admission Gates (`SRC-033`, `SRC-034`)
// ============================================================================

///|
/// Prompt and Scope Gate (`SRC-033`):
/// Verifies scope and lease freshness on `UserPromptSubmit` before delivering a protected prompt.
/// On scope change or unknown scope, fences prior scope and requires recall.
/// On admission, updates trusted positive-delta token and boot-time counters.
pub fn LeaseBroker::admit_user_prompt(
  self : LeaseBroker,
  session_id : String,
  lease : FreshnessLease?,
  prompt_scope : String?,
  current_boottime_ms : Int64?,
  observed_token_delta : Int64?,
  current_authority_rev : Int64?,
) -> PromptAdmission {
  let rec = match self.sessions.get(session_id) {
    Some(r) => r
    None =>
      return PromptAdmission::Denied(
        broker_make_denial(
          RecallReason::SessionNotRegistered,
          "session not registered: " + session_id,
          recovery_available=false,
        ),
      )
  }
  match rec.enforcement_mode {
    EnforcementMode::Advisory(missing) =>
      return PromptAdmission::Denied(
        broker_make_denial(
          RecallReason::AdvisoryModeOnly(missing),
          "protected prompt gate unavailable in advisory mode",
        ),
      )
    EnforcementMode::Enforced => ()
  }
  if rec.closed {
    return PromptAdmission::Denied(
      broker_make_denial(
        RecallReason::SessionClosed,
        "session is closed",
        recovery_available=false,
      ),
    )
  }
  if rec.disconnected {
    return PromptAdmission::Denied(
      broker_make_denial(
        RecallReason::AdapterDisconnected,
        "adapter disconnected; reconnect and recall required",
      ),
    )
  }

  // Scope check first so scope changes / unknown scope always fence the prior scope (`SRC-033`).
  match prompt_scope {
    None => {
      broker_fence_session(rec, RecallReason::ScopeUnknown)
      return PromptAdmission::Denied(
        broker_make_denial(
          RecallReason::ScopeUnknown,
          "prompt scope is unknown; prior scope fenced and recall required",
        ),
      )
    }
    Some(s) if s.length() == 0 => {
      broker_fence_session(rec, RecallReason::ScopeUnknown)
      return PromptAdmission::Denied(
        broker_make_denial(
          RecallReason::ScopeUnknown,
          "prompt scope is empty; prior scope fenced and recall required",
        ),
      )
    }
    Some(s) if s != rec.authenticated_scope => {
      broker_fence_session(rec, RecallReason::ScopeChanged)
      return PromptAdmission::Denied(
        broker_make_denial(
          RecallReason::ScopeChanged,
          "prompt scope changed from '" +
          rec.authenticated_scope +
          "' to '" +
          s +
          "'; prior scope fenced and recall required",
        ),
      )
    }
    Some(_) => ()
  }

  let presented = match lease {
    Some(l) => l
    None => {
      let reason = match rec.last_fence_reason {
        Some(r) => r
        None => RecallReason::NoActiveLease
      }
      return PromptAdmission::Denied(
        broker_make_denial(
          reason,
          "no active freshness lease for protected prompt",
        ),
      )
    }
  }
  if presented.payload.session_id != session_id {
    return PromptAdmission::Denied(
      broker_make_denial(
        RecallReason::LeaseFieldMismatch("session_id"),
        "presented lease belongs to a different session",
      ),
    )
  }

  // Positive-delta token accounting (`SRC-032`, `SRC-033`): unknown delta fails closed.
  let prospective_tokens : Int64? = match observed_token_delta {
    None => None
    Some(delta) => {
      let pos_delta = if delta > 0L { delta } else { 0L }
      Some(rec.current_tokens + pos_delta)
    }
  }

  match
    self.verify_freshness(
      presented,
      current_boottime_ms,
      Some(rec.current_turns),
      prospective_tokens,
      prompt_scope,
      current_authority_rev,
    ) {
    Ok(ok) => {
      match prospective_tokens {
        Some(toks) => rec.current_tokens = toks
        None => ()
      }
      match current_boottime_ms {
        Some(ms) => rec.last_boottime_ms = ms
        None => ()
      }
      PromptAdmission::Admitted(ok)
    }
    Err(denial) => PromptAdmission::Denied(denial)
  }
}

///|
/// Protected Tool Gate (`SRC-034`):
/// Serializes lease verification against lifecycle updates, binds authorization to the exact
/// `(dispatch_id, op_digest)` under the current broker generation, and consumes `dispatch_id` once.
/// Rejects replays and queued-dispatch races when `expected_generation_seq` no longer matches.
pub fn LeaseBroker::admit_protected_tool_dispatch(
  self : LeaseBroker,
  dispatch_id : String,
  op_digest : String,
  session_id : String,
  tool_name : String,
  lease : FreshnessLease?,
  current_boottime_ms : Int64?,
  current_turns : Int64?,
  current_tokens : Int64?,
  current_scope : String?,
  current_authority_rev : Int64?,
  expected_generation_seq? : Int64? = None,
) -> ToolDispatchAdmission {
  if dispatch_id.length() == 0 ||
    op_digest.length() == 0 ||
    tool_name.length() == 0 {
    return ToolDispatchAdmission::Denied(
      broker_make_denial(
        RecallReason::LeaseFieldMismatch("dispatch_identity"),
        "dispatch_id, op_digest, and tool_name must be non-empty",
      ),
    )
  }
  let rec = match self.sessions.get(session_id) {
    Some(r) => r
    None =>
      return ToolDispatchAdmission::Denied(
        broker_make_denial(
          RecallReason::SessionNotRegistered,
          "session not registered: " + session_id,
          recovery_available=false,
        ),
      )
  }
  match rec.enforcement_mode {
    EnforcementMode::Advisory(missing) =>
      return ToolDispatchAdmission::Denied(
        broker_make_denial(
          RecallReason::AdvisoryModeOnly(missing),
          "protected tool dispatch denied in advisory mode",
        ),
      )
    EnforcementMode::Enforced => ()
  }
  if rec.closed {
    return ToolDispatchAdmission::Denied(
      broker_make_denial(
        RecallReason::SessionClosed,
        "protected tool dispatch denied: session closed",
        recovery_available=false,
      ),
    )
  }
  if rec.disconnected {
    return ToolDispatchAdmission::Denied(
      broker_make_denial(
        RecallReason::AdapterDisconnected,
        "protected tool dispatch denied: adapter disconnected",
      ),
    )
  }

  // Single-use replay rejection (`SRC-034`).
  if rec.consumed_dispatch_ids.contains(dispatch_id) {
    return ToolDispatchAdmission::Denied(
      broker_make_denial(
        RecallReason::DispatchReplayed,
        "dispatch_id already consumed under single-use authorization: " +
        dispatch_id,
      ),
    )
  }

  // Serialized queued-dispatch race rejection (`SRC-034`).
  match expected_generation_seq {
    Some(exp_gen) if exp_gen != rec.generation_seq =>
      return ToolDispatchAdmission::Denied(
        broker_make_denial(
          RecallReason::DispatchStaleGeneration,
          "queued dispatch generation (" +
          exp_gen.to_string() +
          ") superseded by broker generation (" +
          rec.generation_seq.to_string() +
          ")",
        ),
      )
    _ => ()
  }

  let presented = match lease {
    Some(l) => l
    None => {
      let reason = match rec.last_fence_reason {
        Some(r) => r
        None => RecallReason::NoActiveLease
      }
      return ToolDispatchAdmission::Denied(
        broker_make_denial(
          reason,
          "protected tool '" + tool_name + "' denied: no active freshness lease",
        ),
      )
    }
  }
  if presented.payload.session_id != session_id {
    return ToolDispatchAdmission::Denied(
      broker_make_denial(
        RecallReason::LeaseFieldMismatch("session_id"),
        "presented lease does not belong to session " + session_id,
      ),
    )
  }

  match
    self.verify_freshness(
      presented,
      current_boottime_ms,
      current_turns,
      current_tokens,
      current_scope,
      current_authority_rev,
    ) {
    Err(denial) => ToolDispatchAdmission::Denied(denial)
    Ok(ok) => {
      rec.consumed_dispatch_ids.set(dispatch_id, true)
      let fp = broker_dispatch_fingerprint(
        self.signing_key,
        self.broker_instance_id,
        session_id,
        dispatch_id,
        op_digest,
        ok.generation_seq,
        ok.compaction_epoch,
        ok.authority_view_rev,
      )
      ToolDispatchAdmission::Admitted({
        dispatch_id,
        op_digest,
        tool_name,
        session_id,
        workspace_id: ok.workspace_id,
        authenticated_scope: ok.authenticated_scope,
        compaction_epoch: ok.compaction_epoch,
        authority_view_rev: ok.authority_view_rev,
        generation_seq: ok.generation_seq,
        broker_instance_id: self.broker_instance_id,
        auth_fingerprint: fp,
      })
    }
  }
}

///|
/// Publication gate for uncommitted staged effects (`SRC-034` check-dispatch race):
/// Ensures that if a compaction fence, scope change, or authority revision update arrived
/// while a dispatch was staged, uncommitted staged effects CANNOT publish with the old lease.
pub fn LeaseBroker::verify_staged_publication(
  self : LeaseBroker,
  auth : DispatchAuthorization,
  op_digest : String,
  lease : FreshnessLease,
  current_boottime_ms : Int64?,
  current_turns : Int64?,
  current_tokens : Int64?,
  current_scope : String?,
  current_authority_rev : Int64?,
) -> ToolDispatchAdmission {
  if !constant_time_eq_str(auth.broker_instance_id, self.broker_instance_id) {
    return ToolDispatchAdmission::Denied(
      broker_make_denial(
        RecallReason::BrokerRestarted,
        "staged dispatch authorization belongs to a pre-restart broker",
      ),
    )
  }
  if !constant_time_eq_str(auth.op_digest, op_digest) {
    return ToolDispatchAdmission::Denied(
      broker_make_denial(
        RecallReason::LeaseFieldMismatch("op_digest"),
        "staged publication op_digest does not match authorized operation",
      ),
    )
  }
  if lease.payload.session_id != auth.session_id {
    return ToolDispatchAdmission::Denied(
      broker_make_denial(
        RecallReason::LeaseFieldMismatch("session_id"),
        "staged publication lease does not belong to authorized session",
      ),
    )
  }
  let rec = match self.sessions.get(auth.session_id) {
    Some(r) => r
    None =>
      return ToolDispatchAdmission::Denied(
        broker_make_denial(
          RecallReason::SessionNotRegistered,
          "session not registered: " + auth.session_id,
          recovery_available=false,
        ),
      )
  }
  if !rec.consumed_dispatch_ids.contains(auth.dispatch_id) {
    return ToolDispatchAdmission::Denied(
      broker_make_denial(
        RecallReason::LeaseSignatureInvalid,
        "staged dispatch authorization was never admitted by broker: " +
        auth.dispatch_id,
      ),
    )
  }
  if rec.published_dispatch_ids.contains(auth.dispatch_id) {
    return ToolDispatchAdmission::Denied(
      broker_make_denial(
        RecallReason::DispatchReplayed,
        "staged dispatch already published once: " + auth.dispatch_id,
      ),
    )
  }
  let expected_fp = broker_dispatch_fingerprint(
    self.signing_key,
    self.broker_instance_id,
    auth.session_id,
    auth.dispatch_id,
    auth.op_digest,
    auth.generation_seq,
    auth.compaction_epoch,
    auth.authority_view_rev,
  )
  if !constant_time_eq_str(expected_fp, auth.auth_fingerprint) {
    return ToolDispatchAdmission::Denied(
      broker_make_denial(
        RecallReason::LeaseSignatureInvalid,
        "staged dispatch authorization signature is invalid",
      ),
    )
  }
  if auth.generation_seq != rec.generation_seq ||
    auth.compaction_epoch != rec.compaction_epoch {
    return ToolDispatchAdmission::Denied(
      broker_make_denial(
        RecallReason::DispatchStaleGeneration,
        "lifecycle fence or generation update invalidated staged publication",
      ),
    )
  }
  match
    self.verify_freshness(
      lease,
      current_boottime_ms,
      current_turns,
      current_tokens,
      current_scope,
      current_authority_rev,
    ) {
    Err(denial) => ToolDispatchAdmission::Denied(denial)
    Ok(ok) => {
      if ok.authority_view_rev != auth.authority_view_rev ||
        ok.generation_seq != auth.generation_seq {
        return ToolDispatchAdmission::Denied(
          broker_make_denial(
            RecallReason::DispatchStaleGeneration,
            "staged publication authority or generation no longer current",
          ),
        )
      }
      rec.published_dispatch_ids.set(auth.dispatch_id, true)
      ToolDispatchAdmission::Admitted(auth)
    }
  }
}

// ============================================================================
// Loop-Free Recovery Gate (`SRC-035`)
// ============================================================================

///|
/// Fixed allowlist recovery gate (`SRC-035`):
/// Allows ONLY `selune context recall` and scoped read-only status (`selune context status` /
/// `selune ramdisk status`) outside protected dispatch when a session lacks freshness.
/// Rejects all compound, shell, or unknown commands without side effects.
pub fn LeaseBroker::admit_recovery_operation(
  self : LeaseBroker,
  session_id : String,
  raw_command : String,
) -> RecoveryDecision {
  let rec = match self.sessions.get(session_id) {
    Some(r) => r
    None =>
      return RecoveryDecision::Denied(
        broker_make_denial(
          RecallReason::SessionNotRegistered,
          "recovery requires a registered session/workspace: " + session_id,
          recovery_available=false,
        ),
      )
  }
  let tokens = match broker_split_simple_argv(raw_command) {
    Some(t) => t
    None =>
      return RecoveryDecision::Denied(
        broker_make_denial(
          RecallReason::CompoundOrUnsafeRecoveryCommand,
          "compound, shell-metacharacter, or malformed command withheld from recovery surface",
        ),
      )
  }
  let handler = match
    broker_classify_recovery_argv(tokens, rec.workspace_id, rec.session_id) {
    Some(h) => h
    None =>
      return RecoveryDecision::Denied(
        broker_make_denial(
          RecallReason::CompoundOrUnsafeRecoveryCommand,
          "command is not on the fixed recovery allowlist (only 'selune context recall' and scoped read-only status allowed)",
        ),
      )
  }
  match handler {
    RecoveryHandler::FixedContextRecall =>
      if rec.closed {
        return RecoveryDecision::Denied(
          broker_make_denial(
            RecallReason::SessionClosed,
            "cannot run recall into a closed session; register a new session first",
            recovery_available=false,
          ),
        )
      }
    RecoveryHandler::ScopedReadOnlyStatus => ()
  }
  RecoveryDecision::Allowed(handler, tokens)
}

// ============================================================================
// Adapter Disconnect / Reconnect (`SRC-036`)
// ============================================================================

///|
/// Fences protected dispatch when a registered adapter loses event continuity (`SRC-036`).
pub fn LeaseBroker::handle_adapter_disconnect(
  self : LeaseBroker,
  session_id : String,
  event_id : String,
  reason? : String = "adapter_event_stream_disconnected",
) -> Result[DisconnectOutcome, RecallDenial] {
  if event_id.length() == 0 {
    return Err(
      broker_make_denial(
        RecallReason::LeaseFieldMismatch("event_id"),
        "disconnect event_id must be non-empty",
      ),
    )
  }
  let rec = match self.sessions.get(session_id) {
    Some(r) => r
    None =>
      return Err(
        broker_make_denial(
          RecallReason::SessionNotRegistered,
          "session not registered: " + session_id,
          recovery_available=false,
        ),
      )
  }
  if rec.seen_event_ids.contains(event_id) {
    return Ok({
      session_id,
      event_id,
      deduplicated: true,
      compaction_epoch: rec.compaction_epoch,
      generation_seq: rec.generation_seq,
      fenced: true,
    })
  }
  rec.seen_event_ids.set(event_id, true)
  rec.disconnected = true
  let _ = reason
  broker_fence_session(rec, RecallReason::AdapterDisconnected)
  let (next_epoch, saturated) = @proofs.advance_compaction_epoch(
    rec.compaction_epoch,
    self.config.max_compaction_epoch,
  )
  rec.compaction_epoch = next_epoch
  if saturated {
    rec.lifecycle_state = SessionLifecycleState::Fenced(
      RecallReason::CompactionEpochSaturated,
    )
    rec.last_fence_reason = Some(RecallReason::CompactionEpochSaturated)
  }
  Ok({
    session_id,
    event_id,
    deduplicated: false,
    compaction_epoch: rec.compaction_epoch,
    generation_seq: rec.generation_seq,
    fenced: true,
  })
}

///|
/// Reconnects an adapter after continuity restoration while keeping the session fenced until recall (`SRC-036`).
pub fn LeaseBroker::handle_adapter_reconnect(
  self : LeaseBroker,
  session_id : String,
  event_id : String,
  capabilities : AdapterCapabilities,
) -> Result[ReconnectOutcome, RecallDenial] {
  if event_id.length() == 0 {
    return Err(
      broker_make_denial(
        RecallReason::LeaseFieldMismatch("event_id"),
        "reconnect event_id must be non-empty",
      ),
    )
  }
  let rec = match self.sessions.get(session_id) {
    Some(r) => r
    None =>
      return Err(
        broker_make_denial(
          RecallReason::SessionNotRegistered,
          "session not registered: " + session_id,
          recovery_available=false,
        ),
      )
  }
  if rec.closed {
    return Err(
      broker_make_denial(
        RecallReason::SessionClosed,
        "cannot reconnect a closed session",
        recovery_available=false,
      ),
    )
  }
  if rec.seen_event_ids.contains(event_id) {
    return Ok({
      session_id,
      event_id,
      deduplicated: true,
      enforcement_mode: rec.enforcement_mode,
      requires_recall: rec.active_lease_fingerprint is None,
      generation_seq: rec.generation_seq,
    })
  }
  rec.seen_event_ids.set(event_id, true)
  rec.disconnected = false
  rec.enforcement_mode = evaluate_enforcement_mode(capabilities)
  // Keep fenced — never silently grant freshness on reconnect!
  broker_fence_session(rec, RecallReason::AdapterDisconnected)
  Ok({
    session_id,
    event_id,
    deduplicated: false,
    enforcement_mode: rec.enforcement_mode,
    requires_recall: true,
    generation_seq: rec.generation_seq,
  })
}

// ============================================================================
// Stop vs SessionClose Accounting & Bounded Checkpoint Failures (`SRC-037`)
// ============================================================================

///|
/// Handles `Stop` (`SRC-037`): observes a completed turn, counts the turn ONCE (deduped by `event_id`),
/// does NOT close the session, checks turn/token drift, and records checkpoint failures in a bounded
/// state without recursive retries or granting new authority.
pub fn LeaseBroker::handle_stop(
  self : LeaseBroker,
  session_id : String,
  event_id : String,
  checkpoint_commit_ok : Bool,
  observed_token_delta? : Int64 = 0L,
  checkpoint_error? : String = "stop_checkpoint_write_failed",
) -> Result[StopOutcome, RecallDenial] {
  if event_id.length() == 0 {
    return Err(
      broker_make_denial(
        RecallReason::LeaseFieldMismatch("event_id"),
        "Stop event_id must be non-empty",
      ),
    )
  }
  let rec = match self.sessions.get(session_id) {
    Some(r) => r
    None =>
      return Err(
        broker_make_denial(
          RecallReason::SessionNotRegistered,
          "session not registered: " + session_id,
          recovery_available=false,
        ),
      )
  }
  if rec.closed {
    return Err(
      broker_make_denial(
        RecallReason::SessionClosed,
        "Stop received after session close: " + session_id,
        recovery_available=false,
      ),
    )
  }
  if rec.seen_event_ids.contains(event_id) {
    return Ok({
      session_id,
      event_id,
      deduplicated: true,
      turn_counted: false,
      completed_turns: rec.current_turns,
      session_closed: false,
      lease_revoked_on_drift: rec.active_lease_fingerprint is None,
      checkpoint_status: rec.checkpoint_status,
      checkpoint_incomplete: match rec.checkpoint_status {
        CheckpointStatus::IncompleteStop(_, _) => true
        _ => false
      },
      attempts: rec.checkpoint_failure_count,
      max_retries: self.config.max_checkpoint_retries,
      retry_budget_exhausted: rec.checkpoint_failure_count >
      self.config.max_checkpoint_retries,
      recursive_retry_triggered: false,
      grants_authority: false,
    })
  }

  rec.seen_event_ids.set(event_id, true)
  // Count the completed turn ONCE.
  rec.current_turns = rec.current_turns + 1L
  if observed_token_delta > 0L {
    rec.current_tokens = rec.current_tokens + observed_token_delta
  }

  // Record checkpoint status with strict bounded failure semantics (no recursive retry, no new authority).
  let mut incomplete = false
  if checkpoint_commit_ok {
    rec.checkpoint_failure_count = 0
    rec.checkpoint_status = CheckpointStatus::Committed(rec.compaction_epoch)
  } else {
    incomplete = true
    let next_attempts = rec.checkpoint_failure_count + 1
    let bounded_attempts = if next_attempts >
      self.config.max_checkpoint_retries + 1 {
      self.config.max_checkpoint_retries + 1
    } else {
      next_attempts
    }
    rec.checkpoint_failure_count = bounded_attempts
    let err_msg = if checkpoint_error.length() > 0 {
      checkpoint_error
    } else {
      "stop_checkpoint_write_failed"
    }
    rec.checkpoint_status = CheckpointStatus::IncompleteStop(
      err_msg,
      bounded_attempts,
    )
  }

  // Enforce drift bounds immediately if an active lease reached its turn or token limit.
  let mut revoked_on_drift = false
  if rec.active_lease_fingerprint is Some(_) {
    if !@proofs.freshness_window(
        rec.active_lease_issued_turns,
        rec.current_turns,
        self.config.max_turns,
      ) {
      broker_fence_session(rec, RecallReason::TurnLimitReached)
      revoked_on_drift = true
    } else if !@proofs.freshness_window(
        rec.active_lease_issued_tokens,
        rec.current_tokens,
        self.config.max_tokens,
      ) {
      broker_fence_session(rec, RecallReason::TokenLimitReached)
      revoked_on_drift = true
    }
  }

  Ok({
    session_id,
    event_id,
    deduplicated: false,
    turn_counted: true,
    completed_turns: rec.current_turns,
    session_closed: false,
    lease_revoked_on_drift: revoked_on_drift,
    checkpoint_status: rec.checkpoint_status,
    checkpoint_incomplete: incomplete,
    attempts: rec.checkpoint_failure_count,
    max_retries: self.config.max_checkpoint_retries,
    retry_budget_exhausted: rec.checkpoint_failure_count >
    self.config.max_checkpoint_retries,
    recursive_retry_triggered: false,
    grants_authority: false,
  })
}

///|
/// Handles distinct session close (`SRC-037`):
/// Records final state, invalidates closed-session leases permanently, and requires recall on any new session.
pub fn LeaseBroker::handle_session_close(
  self : LeaseBroker,
  session_id : String,
  event_id : String,
  checkpoint_commit_ok : Bool,
  checkpoint_error? : String = "close_checkpoint_write_failed",
) -> Result[SessionCloseOutcome, RecallDenial] {
  if event_id.length() == 0 {
    return Err(
      broker_make_denial(
        RecallReason::LeaseFieldMismatch("event_id"),
        "SessionClose event_id must be non-empty",
      ),
    )
  }
  let rec = match self.sessions.get(session_id) {
    Some(r) => r
    None =>
      return Err(
        broker_make_denial(
          RecallReason::SessionNotRegistered,
          "session not registered: " + session_id,
          recovery_available=false,
        ),
      )
  }
  if rec.closed || rec.seen_event_ids.contains(event_id) {
    let existing = match self.final_records.get(session_id) {
      Some(fr) => fr
      None => {
        session_id: rec.session_id,
        launch_id: rec.launch_id,
        workspace_id: rec.workspace_id,
        cell_id: rec.cell_id,
        final_scope: rec.authenticated_scope,
        final_epoch: rec.compaction_epoch,
        final_authority_rev: rec.authority_view_rev,
        total_completed_turns: rec.current_turns,
        total_observed_tokens: rec.current_tokens,
        checkpoint_status: rec.checkpoint_status,
        closed: true,
      }
    }
    return Ok({
      session_id,
      event_id,
      deduplicated: true,
      lease_invalidated: true,
      final_record: existing,
      recursive_retry_triggered: false,
      grants_authority: false,
    })
  }

  rec.seen_event_ids.set(event_id, true)
  rec.closed = true
  rec.active_lease_fingerprint = None
  rec.lifecycle_state = SessionLifecycleState::Closed
  rec.last_fence_reason = Some(RecallReason::SessionClosed)
  rec.generation_seq = rec.generation_seq + 1L

  if checkpoint_commit_ok {
    rec.checkpoint_status = CheckpointStatus::Committed(rec.compaction_epoch)
  } else {
    let next_attempts = rec.checkpoint_failure_count + 1
    let bounded_attempts = if next_attempts >
      self.config.max_checkpoint_retries + 1 {
      self.config.max_checkpoint_retries + 1
    } else {
      next_attempts
    }
    rec.checkpoint_failure_count = bounded_attempts
    let err_msg = if checkpoint_error.length() > 0 {
      checkpoint_error
    } else {
      "close_checkpoint_write_failed"
    }
    rec.checkpoint_status = CheckpointStatus::IncompleteStop(
      err_msg,
      bounded_attempts,
    )
  }

  let final_rec : FinalSessionRecord = {
    session_id: rec.session_id,
    launch_id: rec.launch_id,
    workspace_id: rec.workspace_id,
    cell_id: rec.cell_id,
    final_scope: rec.authenticated_scope,
    final_epoch: rec.compaction_epoch,
    final_authority_rev: rec.authority_view_rev,
    total_completed_turns: rec.current_turns,
    total_observed_tokens: rec.current_tokens,
    checkpoint_status: rec.checkpoint_status,
    closed: true,
  }
  self.final_records.set(session_id, final_rec)

  Ok({
    session_id,
    event_id,
    deduplicated: false,
    lease_invalidated: true,
    final_record: final_rec,
    recursive_retry_triggered: false,
    grants_authority: false,
  })
}

// ============================================================================
// Safe Status Rendering (Zero Secret / Lease Material Leakage)
// ============================================================================

///|
/// Renders broker status JSON. NEVER includes signing key or raw lease signatures.
pub fn LeaseBroker::status_json(self : LeaseBroker) -> String {
  let mut active_sessions = 0
  let mut closed_sessions = 0
  let mut enforced_sessions = 0
  let mut advisory_sessions = 0
  self.sessions.each(fn(_sid, rec) {
    if rec.closed {
      closed_sessions = closed_sessions + 1
    } else {
      active_sessions = active_sessions + 1
    }
    if rec.enforcement_mode.is_enforced() {
      enforced_sessions = enforced_sessions + 1
    } else {
      advisory_sessions = advisory_sessions + 1
    }
  })
  json_kv_obj([
    ("broker_instance_id", json_quote(self.broker_instance_id)),
    ("policy_version", json_quote(self.config.policy_version)),
    ("max_age_ms", self.config.max_age_ms.to_string()),
    ("max_turns", self.config.max_turns.to_string()),
    ("max_tokens", self.config.max_tokens.to_string()),
    ("active_sessions", active_sessions.to_string()),
    ("closed_sessions", closed_sessions.to_string()),
    ("enforced_sessions", enforced_sessions.to_string()),
    ("advisory_sessions", advisory_sessions.to_string()),
  ])
}

///|
/// Renders scoped read-only status JSON for a session. NEVER includes signing key or raw lease signatures.
pub fn LeaseBroker::session_status_json(
  self : LeaseBroker,
  session_id : String,
) -> Result[String, RecallDenial] {
  let rec = match self.sessions.get(session_id) {
    Some(r) => r
    None =>
      return Err(
        broker_make_denial(
          RecallReason::SessionNotRegistered,
          "session not registered: " + session_id,
          recovery_available=false,
        ),
      )
  }
  Ok(
    json_kv_obj([
      ("session_id", json_quote(rec.session_id)),
      ("workspace_id", json_quote(rec.workspace_id)),
      ("cell_id", json_quote(rec.cell_id)),
      ("adapter", json_quote(rec.adapter_kind.label())),
      ("enforcement_mode", json_quote(rec.enforcement_mode.label())),
      (
        "missing_guarantees",
        json_str_array(rec.enforcement_mode.missing_guarantees()),
      ),
      ("authenticated_scope", json_quote(rec.authenticated_scope)),
      ("lifecycle_state", json_quote(rec.lifecycle_state.label())),
      ("compaction_epoch", rec.compaction_epoch.to_string()),
      ("authority_view_rev", rec.authority_view_rev.to_string()),
      (
        "has_active_lease",
        if rec.active_lease_fingerprint is Some(_) { "true" } else { "false" },
      ),
      ("current_turns", rec.current_turns.to_string()),
      ("current_tokens", rec.current_tokens.to_string()),
      ("generation_seq", rec.generation_seq.to_string()),
      ("checkpoint_status", json_quote(rec.checkpoint_status.label())),
      ("disconnected", if rec.disconnected { "true" } else { "false" }),
      ("closed", if rec.closed { "true" } else { "false" }),
    ]),
  )
}
