///|
/// Owner Privilege Boundary & Single-Use Cryptographic Ack Dispatcher (`SRC-003`).
///
/// Enforces explicit owner authorization bound via RFC 4231 HMAC-SHA-256 over a
/// domain-separated canonical tuple `(action, mount_path, size_bytes, swap_policy,
/// nonce, expires_boottime_ms)`.
///
/// Security invariants:
/// - `ActorRole::Agent` ALWAYS returns `Err(OwnerActionRequired(...))` with a
///   structured JSON preview plan and NEVER invokes sudo, runs host commands,
///   modifies system units, or consumes nonces.
/// - Reused acks for different parameters, expired acks (Linux CLOCK_BOOTTIME),
///   tampered signatures, or replayed nonces ALWAYS return
///   `Err(AuthorizationDenied(...))` before any host effect.
/// - Signing key material is kept private inside `PrivilegeDispatcher` and never
///   rendered into agent-visible output.

///|
#derive(Eq, Debug)
pub(all) enum ActorRole {
  Owner
  Agent
}

///|
pub fn ActorRole::label(self : ActorRole) -> String {
  match self {
    Owner => "owner"
    Agent => "agent"
  }
}

///|
#derive(Eq, Debug)
pub(all) enum PrivilegedAction {
  SetupMount
  ResizeMount
  TeardownMount
  ForceFlush
  OverrideSwap
}

///|
pub fn PrivilegedAction::label(self : PrivilegedAction) -> String {
  match self {
    SetupMount => "setup_mount"
    ResizeMount => "resize_mount"
    TeardownMount => "teardown_mount"
    ForceFlush => "force_flush"
    OverrideSwap => "override_swap"
  }
}

///|
#derive(Eq, Debug)
pub(all) enum SwapPolicy {
  NoSwap
  OwnerApprovedSwap
}

///|
pub fn SwapPolicy::label(self : SwapPolicy) -> String {
  match self {
    NoSwap => "noswap"
    OwnerApprovedSwap => "swap_approved"
  }
}

///|
#derive(Eq, Debug)
pub(all) struct OwnerAck {
  action : PrivilegedAction
  mount_path : String
  size_bytes : Int64
  swap_policy : SwapPolicy
  nonce : String
  expires_boottime_ms : Int64
  signature_hex : String
}

///|
#derive(Eq, Debug)
pub(all) struct PrivilegedRequest {
  actor : ActorRole
  action : PrivilegedAction
  mount_path : String
  size_bytes : Int64
  swap_policy : SwapPolicy
  reason : String
}

///|
#derive(Eq, Debug)
pub(all) struct PrivilegePreviewPlan {
  action : PrivilegedAction
  mount_path : String
  size_bytes : Int64
  swap_policy : SwapPolicy
  reason : String
  requires_owner_ack : Bool
  suggested_owner_command : String
  host_effect_executed : Bool
}

///|
#derive(Eq, Debug)
pub(all) struct AuthorizedDispatch {
  action : PrivilegedAction
  mount_path : String
  size_bytes : Int64
  swap_policy : SwapPolicy
  nonce : String
  verified_at_boottime_ms : Int64
  ack_digest_hex : String
}

///|
pub struct PrivilegeDispatcher {
  priv signing_key : String
  priv consumed_nonces : Map[String, Int64]
}

///|
fn priv_auth_len_field(s : String) -> String {
  let bytes = str_to_utf8(s)
  bytes.length().to_string() + ":" + s
}

///|
fn priv_auth_has_forbidden_ctrl(s : String) -> Bool {
  for c in s.to_array() {
    let code = c.to_int()
    if code == 0 || c == '\n' || c == '\r' || code < 0x20 {
      return true
    }
  }
  false
}

///|
fn priv_auth_valid_mount_path(path : String) -> Bool {
  if path.length() < 2 {
    return false
  }
  let chars = path.to_array()
  if chars[0] != '/' {
    return false
  }
  if priv_auth_has_forbidden_ctrl(path) {
    return false
  }
  for part in path.split("/") {
    let seg = part.to_owned()
    if seg == ".." || seg == "." {
      return false
    }
  }
  true
}

///|
fn priv_auth_valid_nonce(nonce : String) -> Bool {
  if nonce.length() == 0 {
    return false
  }
  if priv_auth_has_forbidden_ctrl(nonce) {
    return false
  }
  true
}

///|
fn priv_auth_suggested_command(req : PrivilegedRequest) -> String {
  let swap_flag = match req.swap_policy {
    NoSwap => " --noswap"
    OwnerApprovedSwap => " --allow-swap"
  }
  match req.action {
    SetupMount =>
      "selune ramdisk setup --mount " +
      req.mount_path +
      " --size-bytes " +
      req.size_bytes.to_string() +
      swap_flag
    ResizeMount =>
      "selune ramdisk resize --mount " +
      req.mount_path +
      " --size-bytes " +
      req.size_bytes.to_string() +
      swap_flag
    TeardownMount => "selune ramdisk teardown --mount " + req.mount_path
    ForceFlush => "selune ramdisk flush --force --mount " + req.mount_path
    OverrideSwap =>
      "selune ramdisk setup --mount " +
      req.mount_path +
      " --size-bytes " +
      req.size_bytes.to_string() +
      " --allow-swap"
  }
}

///|
/// Build a domain-separated, length-prefixed canonical HMAC-SHA-256 signing
/// tuple over `(action, mount_path, size_bytes, swap_policy, nonce,
/// expires_boottime_ms)`.
pub fn canonical_owner_ack_payload(
  action : PrivilegedAction,
  mount_path : String,
  size_bytes : Int64,
  swap_policy : SwapPolicy,
  nonce : String,
  expires_boottime_ms : Int64,
) -> String {
  let sb = StringBuilder()
  sb.write_string("dreamscape.owner_ack.v1|")
  sb.write_string(priv_auth_len_field(action.label()))
  sb.write_char('|')
  sb.write_string(priv_auth_len_field(mount_path))
  sb.write_char('|')
  sb.write_string(size_bytes.to_string())
  sb.write_char('|')
  sb.write_string(priv_auth_len_field(swap_policy.label()))
  sb.write_char('|')
  sb.write_string(priv_auth_len_field(nonce))
  sb.write_char('|')
  sb.write_string(expires_boottime_ms.to_string())
  sb.to_string()
}

///|
/// Cryptographically sign an `OwnerAck` bound to the exact operation parameters,
/// single-use nonce, and `CLOCK_BOOTTIME` millisecond expiry.
pub fn sign_owner_ack(
  signing_key : String,
  action : PrivilegedAction,
  mount_path : String,
  size_bytes : Int64,
  swap_policy : SwapPolicy,
  nonce : String,
  expires_boottime_ms : Int64,
) -> Result[OwnerAck, DreamscapeError] {
  if signing_key.length() == 0 {
    return Err(InvalidInput("signing key must not be empty"))
  }
  if !priv_auth_valid_mount_path(mount_path) {
    return Err(InvalidInput("invalid mount path for owner ack: " + mount_path))
  }
  if size_bytes < 0L {
    return Err(InvalidInput("size_bytes must be non-negative"))
  }
  if !priv_auth_valid_nonce(nonce) {
    return Err(InvalidInput("nonce must be non-empty and free of control characters"))
  }
  if expires_boottime_ms <= 0L {
    return Err(InvalidInput("expires_boottime_ms must be positive"))
  }
  let payload = canonical_owner_ack_payload(
    action,
    mount_path,
    size_bytes,
    swap_policy,
    nonce,
    expires_boottime_ms,
  )
  let signature_hex = hmac_sha256_hex(signing_key, payload)
  Ok({
    action,
    mount_path,
    size_bytes,
    swap_policy,
    nonce,
    expires_boottime_ms,
    signature_hex,
  })
}

///|
/// Constant-time HMAC-SHA-256 verification of an `OwnerAck` signature.
pub fn verify_owner_ack_signature(signing_key : String, ack : OwnerAck) -> Bool {
  if signing_key.length() == 0 || ack.signature_hex.length() != 64 {
    return false
  }
  let payload = canonical_owner_ack_payload(
    ack.action,
    ack.mount_path,
    ack.size_bytes,
    ack.swap_policy,
    ack.nonce,
    ack.expires_boottime_ms,
  )
  let expected = hmac_sha256_hex(signing_key, payload)
  constant_time_eq_str(ack.signature_hex, expected)
}

///|
/// Construct a side-effect-free structured preview plan describing the exact
/// privileged operation that requires explicit owner approval.
pub fn build_privilege_preview_plan(req : PrivilegedRequest) -> PrivilegePreviewPlan {
  {
    action: req.action,
    mount_path: req.mount_path,
    size_bytes: req.size_bytes,
    swap_policy: req.swap_policy,
    reason: req.reason,
    requires_owner_ack: true,
    suggested_owner_command: priv_auth_suggested_command(req),
    host_effect_executed: false,
  }
}

///|
pub fn PrivilegePreviewPlan::to_json(self : PrivilegePreviewPlan) -> String {
  json_kv_obj([
    ("status", json_quote("owner_action_required")),
    ("action", json_quote(self.action.label())),
    ("mount_path", json_quote(self.mount_path)),
    ("size_bytes", self.size_bytes.to_string()),
    ("swap_policy", json_quote(self.swap_policy.label())),
    ("reason", json_quote(self.reason)),
    ("requires_owner_ack", if self.requires_owner_ack { "true" } else { "false" }),
    ("suggested_owner_command", json_quote(self.suggested_owner_command)),
    ("host_effect_executed", if self.host_effect_executed { "true" } else { "false" }),
  ])
}

///|
/// Create a new `PrivilegeDispatcher` with an isolated signing key and empty
/// single-use consumed-nonce registry.
pub fn PrivilegeDispatcher::new(
  signing_key : String,
) -> Result[PrivilegeDispatcher, DreamscapeError] {
  if signing_key.length() == 0 {
    return Err(InvalidInput("dispatcher signing key must not be empty"))
  }
  Ok({ signing_key, consumed_nonces: Map([]) })
}

///|
/// Owner-side helper to issue a signed single-use `OwnerAck` under this
/// dispatcher's signing key.
pub fn PrivilegeDispatcher::issue_owner_ack(
  self : PrivilegeDispatcher,
  action : PrivilegedAction,
  mount_path : String,
  size_bytes : Int64,
  swap_policy : SwapPolicy,
  nonce : String,
  expires_boottime_ms : Int64,
) -> Result[OwnerAck, DreamscapeError] {
  sign_owner_ack(
    self.signing_key,
    action,
    mount_path,
    size_bytes,
    swap_policy,
    nonce,
    expires_boottime_ms,
  )
}

///|
pub fn PrivilegeDispatcher::is_nonce_consumed(
  self : PrivilegeDispatcher,
  nonce : String,
) -> Bool {
  self.consumed_nonces.contains(nonce)
}

///|
pub fn PrivilegeDispatcher::consumed_nonce_count(
  self : PrivilegeDispatcher,
) -> Int {
  self.consumed_nonces.length()
}

///|
/// Validate actor role, parameter binding, cryptographic HMAC signature,
/// `CLOCK_BOOTTIME` expiry, and single-use nonce freshness, then consume the
/// nonce atomically on success.
///
/// - Any `ActorRole::Agent` request ALWAYS returns `Err(OwnerActionRequired(...))`
///   with a structured JSON preview plan and never consumes a nonce or executes
///   host effects.
/// - Any missing owner ack returns `Err(OwnerActionRequired(...))` with preview.
/// - Any parameter mismatch, tampered signature, expired ack, or replayed nonce
///   returns `Err(AuthorizationDenied(...))` before any host effect.
pub fn PrivilegeDispatcher::authorize_and_consume(
  self : PrivilegeDispatcher,
  req : PrivilegedRequest,
  ack : OwnerAck?,
  now_boottime_ms : Int64,
) -> Result[AuthorizedDispatch, DreamscapeError] {
  let preview = build_privilege_preview_plan(req)
  match req.actor {
    Agent => return Err(OwnerActionRequired(preview.to_json()))
    Owner => ()
  }
  if self.signing_key.length() == 0 {
    return Err(AuthorizationDenied("dispatcher signing key is not configured"))
  }
  if !priv_auth_valid_mount_path(req.mount_path) {
    return Err(AuthorizationDenied("invalid mount path in privileged request"))
  }
  if req.size_bytes < 0L {
    return Err(AuthorizationDenied("negative size_bytes in privileged request"))
  }
  let a = match ack {
    None => return Err(OwnerActionRequired(preview.to_json()))
    Some(v) => v
  }
  if !priv_auth_valid_nonce(a.nonce) {
    return Err(AuthorizationDenied("owner ack nonce is empty or malformed"))
  }
  if a.action != req.action {
    return Err(
      AuthorizationDenied(
        "owner ack action mismatch: ack=" +
        a.action.label() +
        " request=" +
        req.action.label(),
      ),
    )
  }
  if a.mount_path != req.mount_path {
    return Err(
      AuthorizationDenied(
        "owner ack mount_path mismatch: ack=" +
        a.mount_path +
        " request=" +
        req.mount_path,
      ),
    )
  }
  if a.size_bytes != req.size_bytes {
    return Err(
      AuthorizationDenied(
        "owner ack size_bytes mismatch: ack=" +
        a.size_bytes.to_string() +
        " request=" +
        req.size_bytes.to_string(),
      ),
    )
  }
  if a.swap_policy != req.swap_policy {
    return Err(
      AuthorizationDenied(
        "owner ack swap_policy mismatch: ack=" +
        a.swap_policy.label() +
        " request=" +
        req.swap_policy.label(),
      ),
    )
  }
  if !verify_owner_ack_signature(self.signing_key, a) {
    return Err(AuthorizationDenied("owner ack HMAC-SHA-256 signature verification failed"))
  }
  if now_boottime_ms < 0L || a.expires_boottime_ms <= 0L || now_boottime_ms >= a.expires_boottime_ms {
    return Err(
      AuthorizationDenied(
        "owner ack expired at boottime_ms=" +
        now_boottime_ms.to_string() +
        " (expires=" +
        a.expires_boottime_ms.to_string() +
        ")",
      ),
    )
  }
  if self.consumed_nonces.contains(a.nonce) {
    return Err(
      AuthorizationDenied("owner ack nonce already consumed (replay rejected)"),
    )
  }
  self.consumed_nonces[a.nonce] = now_boottime_ms
  let payload = canonical_owner_ack_payload(
    a.action,
    a.mount_path,
    a.size_bytes,
    a.swap_policy,
    a.nonce,
    a.expires_boottime_ms,
  )
  Ok({
    action: a.action,
    mount_path: a.mount_path,
    size_bytes: a.size_bytes,
    swap_policy: a.swap_policy,
    nonce: a.nonce,
    verified_at_boottime_ms: now_boottime_ms,
    ack_digest_hex: sha256_hex(payload),
  })
}

///|
/// Convenience wrapper that reads the host Linux `CLOCK_BOOTTIME` clock.
pub fn PrivilegeDispatcher::authorize_now(
  self : PrivilegeDispatcher,
  req : PrivilegedRequest,
  ack : OwnerAck?,
) -> Result[AuthorizedDispatch, DreamscapeError] {
  self.authorize_and_consume(req, ack, clock_boottime_ms())
}

///|
/// Gate a privileged host effect callback behind `authorize_and_consume`.
/// Guarantees `effect` is invoked zero times whenever authorization fails or
/// the caller is an `Agent`.
pub fn[T] PrivilegeDispatcher::dispatch(
  self : PrivilegeDispatcher,
  req : PrivilegedRequest,
  ack : OwnerAck?,
  now_boottime_ms : Int64,
  effect : (AuthorizedDispatch) -> Result[T, DreamscapeError],
) -> Result[T, DreamscapeError] {
  match self.authorize_and_consume(req, ack, now_boottime_ms) {
    Err(e) => Err(e)
    Ok(auth) => effect(auth)
  }
}
