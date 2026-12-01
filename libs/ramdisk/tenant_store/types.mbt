///|
/// Dreamscape v0.3.0 Multi-Tenant Store, Quotas, Verified Projections,
/// Cross-Tenant Read Grants, Leaf-Bound Leases, Atomic Bootstrap/Genesis,
/// Atomic KG Ingest+Hydrate, and Pinned Graph Readers (`DMT-010..013`,
/// `DMT-016`, `DMT-025..028`).

///|
pub const K15_REPLAY_START_SENTINEL : String = "genesis"

///|
pub const PROJECTION_FILE_MODE : Int = 0o400

///|
pub const MAX_TENANT_PROJECTION_BYTES : Int = 67_108_864

///|
/// Minimum conservative byte floor for a newly bootstrapped workspace
/// (`authority.sqlite` + `kg_gen0.sqlite` + `k15_events.json`) checked
/// fail-closed BEFORE any staging file or directory is created (`RB-16`).
pub const MIN_BOOTSTRAP_WORKSPACE_BYTES : Int64 = 16_384L

///|
/// Structured error type binding every tenant-store denial to the frozen
/// exit-code contract (`DMT-018`) and fixed machine-readable error code.
#derive(Eq, Debug)
pub(all) struct TenantStoreError {
  denial : @contracts.DenialCode
  code : String
  message : String
}

///|
pub fn TenantStoreError::exit_code(self : TenantStoreError) -> Int {
  self.denial.exit_code()
}

///|
pub fn TenantStoreError::to_json(self : TenantStoreError) -> String {
  let err_obj = @ramdisk.json_kv_obj([
    ("code", @ramdisk.json_quote(self.code)),
    ("exit_code", self.exit_code().to_string()),
    ("message", @ramdisk.json_quote(self.message)),
  ])
  @ramdisk.json_kv_obj([("ok", "false"), ("error", err_obj)])
}

///|
pub fn ts_err(
  denial : @contracts.DenialCode,
  code : String,
  message : String,
) -> TenantStoreError {
  { denial, code, message }
}

///|
pub fn ts_from_ramdisk_err(
  err : @ramdisk.DreamscapeError,
) -> TenantStoreError {
  let denial : @contracts.DenialCode = match err {
    @ramdisk.InvalidInput(_) => @contracts.InvalidInput
    @ramdisk.OwnerActionRequired(_) | @ramdisk.AuthorizationDenied(_) =>
      @contracts.AuthorizationDenied
    @ramdisk.AdmissionDenied(_)
    | @ramdisk.CapacityExceeded(_)
    | @ramdisk.PinnedBudgetOverflow(_) => @contracts.QuotaExceeded
    @ramdisk.LeaseExpired(_) | @ramdisk.LeaseTampered(_) =>
      @contracts.LeaseFreshnessDenied
    _ => @contracts.RuntimeUnavailable
  }
  { denial, code: err.code(), message: err.message() }
}

///|
/// Authenticated caller identity presenting an OS principal UID, a validated
/// X.509 `CertScope`, certificate/SPKI SHA-256 digests, and session lineage.
#derive(Eq, Debug)
pub(all) struct CallerIdentity {
  principal_uid : Int
  scope : @contracts.CertScope
  cert_der_sha256 : String
  spki_sha256 : String
  session_id : String
  launch_id : String
}

///|
/// Registered per-tenant tmpfs mount identity and resource bounds (`DMT-010`, `DMT-011`).
#derive(Eq, Debug)
pub(all) struct TenantMountRegistration {
  tenant_id : String
  mount_path : String
  expected_dev_id : Int64
  expected_mnt_id : Int64
  expected_fs_magic : Int64
  require_noswap : Bool
  require_tmpfs : Bool
  registered_uid : Int
  max_bytes : Int64
  max_inodes : Int64
}

///|
/// Optional deterministic mount telemetry probe for testing 80% block/inode
/// cutover, mount disappearance, mount replacement, and `noswap` loss without
/// mutating host mounts. When all fields are `None`/`false`, live OS syscalls
/// (`stat_mount`, `stat_mount_id`, `verify_mount_noswap`, `open_mount_dirfd`) run.
#derive(Eq, Debug)
pub(all) struct MountTelemetryProbe {
  stat_override : @ramdisk.MountStat?
  mnt_id_override : Int64?
  noswap_override : Bool?
  force_missing : Bool
}

///|
pub fn MountTelemetryProbe::live() -> MountTelemetryProbe {
  {
    stat_override: None,
    mnt_id_override: None,
    noswap_override: None,
    force_missing: false,
  }
}

///|
/// Validates a strict tenant or workspace identifier (`[A-Za-z0-9._:-]`, no
/// path separators, no `.` or `..`, non-empty, bounded by `MAX_NAMESPACE_LEN`).
pub fn validate_scoped_id(
  label : String,
  value : String,
) -> Result[Unit, TenantStoreError] {
  if value.length() == 0 || value.length() > @contracts.MAX_NAMESPACE_LEN {
    return Err(
      ts_err(
        @contracts.InvalidInput,
        "INVALID_SCOPED_ID",
        label + " must be 1..\{@contracts.MAX_NAMESPACE_LEN} characters",
      ),
    )
  }
  if value == "." || value == ".." {
    return Err(
      ts_err(
        @contracts.InvalidInput,
        "INVALID_SCOPED_ID",
        label + " must not be '.' or '..'",
      ),
    )
  }
  for c in value.to_array() {
    let code = c.to_int()
    let is_alpha = (code >= 65 && code <= 90) || (code >= 97 && code <= 122)
    let is_digit = code >= 48 && code <= 57
    let is_ok_sym = c == '-' || c == '_' || c == '.' || c == ':'
    if !is_alpha && !is_digit && !is_ok_sym {
      return Err(
        ts_err(
          @contracts.InvalidInput,
          "INVALID_SCOPED_ID",
          label + " contains forbidden character",
        ),
      )
    }
  }
  Ok(())
}

///|
fn is_lowercase_hex_string(value : String, expected_len : Int) -> Bool {
  if value.length() != expected_len {
    return false
  }
  for c in value.to_array() {
    let code = c.to_int()
    let is_digit = code >= 48 && code <= 57
    let is_hex = code >= 97 && code <= 102
    if !is_digit && !is_hex {
      return false
    }
  }
  true
}

///|
/// Validates the canonical 16-byte (32 lowercase hex) Dreamscape instance ID
/// pinned in `authority_contracts::INSTANCE_ID_HEX_LEN` (`RB-06`).
pub fn validate_instance_id_hex(
  label : String,
  value : String,
) -> Result[Unit, TenantStoreError] {
  if !is_lowercase_hex_string(value, @contracts.INSTANCE_ID_HEX_LEN) {
    return Err(
      ts_err(
        @contracts.InvalidInput,
        "INVALID_INSTANCE_ID_HEX",
        label +
        " must be \{@contracts.INSTANCE_ID_HEX_LEN} lowercase hex characters (16 bytes)",
      ),
    )
  }
  Ok(())
}

///|
/// Validates a lowercase 64-character hexadecimal SHA-256 digest.
pub fn validate_hex64(
  label : String,
  value : String,
) -> Result[Unit, TenantStoreError] {
  if !is_lowercase_hex_string(value, 64) {
    return Err(
      ts_err(
        @contracts.InvalidInput,
        "INVALID_DIGEST_HEX",
        label + " must be 64 lowercase hexadecimal characters",
      ),
    )
  }
  Ok(())
}

///|
/// Checks whether a canonical certificate `namespace_prefix` admits
/// `(target_tenant, target_workspace)` using the frozen `tenant:<t>`,
/// `tenant:<t>/*`, and `tenant:<t>/<w>` encoding (`RB-06`,
/// `@contracts.canonical_tenant_namespace`).
///
/// Unprefixed legacy strings (`"<t>/<w>"`) are strictly rejected so verified
/// `@pki.VerifiedChain` scopes match directly with zero overrides.
pub fn namespace_admits(
  prefix : String,
  target_tenant : String,
  target_workspace : String?,
) -> Bool {
  if prefix.length() == 0 ||
    prefix.length() > @contracts.MAX_NAMESPACE_LEN ||
    target_tenant.length() == 0 {
    return false
  }
  let tenant_root = "tenant:" + target_tenant
  let tenant_wildcard = @contracts.canonical_tenant_namespace(
    target_tenant,
    None,
  )
  let tenant_slash = tenant_root + "/"
  // Tenant-wide canonical forms admit the tenant root and every workspace in it.
  if prefix == tenant_root || prefix == tenant_wildcard || prefix == tenant_slash {
    return true
  }
  match target_workspace {
    None => false
    Some(ws) => {
      if ws.length() == 0 {
        return false
      }
      let ws_exact = @contracts.canonical_tenant_namespace(
        target_tenant,
        Some(ws),
      )
      prefix == ws_exact ||
      prefix == ws_exact + "/*" ||
      prefix == ws_exact + "/"
    }
  }
}

///|
/// Checks whether a provisioning CA's `namespace_prefix` and `tenant_id` cover
/// registering a provisioned mount slot for `target_tenant` (`RB-15`).
/// `MasterCa` covers all tenants (unless pinned to a single tenant); `TeamCa`
/// must either be unscoped (`tenant_id == ""` with `""`/`"tenant:*"`/matching
/// prefix) or explicitly cover `target_tenant`. `TenantCa`/lower roles are
/// always denied.
pub fn mount_register_scope_admits(
  scope : @contracts.CertScope,
  target_tenant : String,
) -> Bool {
  if target_tenant.length() == 0 {
    return false
  }
  match scope.role {
    @contracts.MasterCa =>
      (scope.tenant_id == "" || scope.tenant_id == target_tenant) &&
      (scope.namespace_prefix == "" ||
      scope.namespace_prefix == "tenant:*" ||
      namespace_admits(scope.namespace_prefix, target_tenant, None))
    @contracts.TeamCa =>
      if scope.tenant_id == "" {
        scope.namespace_prefix == "" ||
        scope.namespace_prefix == "tenant:*" ||
        namespace_admits(scope.namespace_prefix, target_tenant, None)
      } else {
        scope.tenant_id == target_tenant &&
        namespace_admits(scope.namespace_prefix, target_tenant, None)
      }
    _ => false
  }
}

///|
/// Checks whether a provisioning CA's `namespace_prefix` covers bootstrapping
/// `(target_tenant, target_workspace)` (`RB-06`, `RB-15`).
/// `MasterCa` and root `TeamCa` (with empty `tenant_id`) may carry `""` or
/// `"tenant:*"`; tenant-scoped CAs must match the canonical tenant namespace.
pub fn bootstrap_namespace_admits(
  scope : @contracts.CertScope,
  target_tenant : String,
  target_workspace : String,
) -> Bool {
  match scope.role {
    @contracts.MasterCa =>
      scope.namespace_prefix == "" ||
      scope.namespace_prefix == "tenant:*" ||
      namespace_admits(
        scope.namespace_prefix,
        target_tenant,
        Some(target_workspace),
      )
    @contracts.TeamCa =>
      if scope.tenant_id == "" {
        scope.namespace_prefix == "" ||
        scope.namespace_prefix == "tenant:*" ||
        namespace_admits(
          scope.namespace_prefix,
          target_tenant,
          Some(target_workspace),
        )
      } else {
        scope.tenant_id == target_tenant &&
        namespace_admits(
          scope.namespace_prefix,
          target_tenant,
          Some(target_workspace),
        )
      }
    _ =>
      scope.tenant_id == target_tenant &&
      namespace_admits(
        scope.namespace_prefix,
        target_tenant,
        Some(target_workspace),
      )
  }
}

///|
/// Authorizes a caller for a same-tenant operation (`DMT-010`, `DMT-018`, `RB-06`):
/// validates canonical 32-hex instance ID, certificate digests, time window,
/// tenant identity, OS principal UID separation, canonical `tenant:` namespace
/// prefix, and required capability bit BEFORE effects.
pub fn authorize_tenant_caller(
  caller : CallerIdentity,
  expected_instance_hex : String,
  target_tenant : String,
  target_workspace : String?,
  registered_uid : Int?,
  required_cap : UInt64,
  now_ms : Int64,
  revoked_certs : Map[String, Bool],
) -> Result[Unit, TenantStoreError] {
  match validate_instance_id_hex("expected_instance_hex", expected_instance_hex) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match
    validate_instance_id_hex(
      "caller.scope.instance_id_hex",
      caller.scope.instance_id_hex,
    ) {
    Err(e) =>
      return Err(
        ts_err(
          @contracts.AuthorizationDenied,
          "INSTANCE_MISMATCH",
          e.message,
        ),
      )
    Ok(_) => ()
  }
  match validate_hex64("cert_der_sha256", caller.cert_der_sha256) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match validate_hex64("spki_sha256", caller.spki_sha256) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  if caller.session_id.length() == 0 {
    return Err(
      ts_err(
        @contracts.AuthorizationDenied,
        "INVALID_SESSION_ID",
        "caller session_id must not be empty",
      ),
    )
  }
  if revoked_certs.get(caller.cert_der_sha256) == Some(true) {
    return Err(
      ts_err(
        @contracts.AuthorizationDenied,
        "CERT_REVOKED",
        "caller certificate is revoked",
      ),
    )
  }
  if !@ramdisk.constant_time_eq_str(
      caller.scope.instance_id_hex,
      expected_instance_hex,
    ) {
    return Err(
      ts_err(
        @contracts.AuthorizationDenied,
        "INSTANCE_MISMATCH",
        "caller certificate belongs to another Dreamscape instance",
      ),
    )
  }
  if now_ms < caller.scope.not_before_ms || now_ms >= caller.scope.not_after_ms {
    return Err(
      ts_err(
        @contracts.AuthorizationDenied,
        "CERT_EXPIRED_OR_NOT_YET_VALID",
        "caller certificate is outside its validity window",
      ),
    )
  }
  if caller.scope.tenant_id != target_tenant {
    return Err(
      ts_err(
        @contracts.AuthorizationDenied,
        "CROSS_TENANT_DENIED",
        "caller tenant scope does not match target tenant",
      ),
    )
  }
  match registered_uid {
    Some(uid) =>
      if caller.principal_uid != uid {
        return Err(
          ts_err(
            @contracts.AuthorizationDenied,
            "PRINCIPAL_UID_MISMATCH",
            "OS principal UID does not match tenant registered principal",
          ),
        )
      }
    None => ()
  }
  if !namespace_admits(
      caller.scope.namespace_prefix,
      target_tenant,
      target_workspace,
    ) {
    return Err(
      ts_err(
        @contracts.AuthorizationDenied,
        "NAMESPACE_SCOPE_DENIED",
        "caller canonical namespace prefix does not cover target resource",
      ),
    )
  }
  if (caller.scope.capability_mask & required_cap) != required_cap {
    return Err(
      ts_err(
        @contracts.AuthorizationDenied,
        "CAPABILITY_DENIED",
        "caller certificate lacks required capability bit",
      ),
    )
  }
  Ok(())
}

///|
/// Validates that all fields of `TenantLimits` are strictly positive.
pub fn validate_tenant_limits(
  limits : @contracts.TenantLimits,
) -> Result[Unit, TenantStoreError] {
  if limits.max_bytes <= 0L ||
    limits.max_inodes <= 0L ||
    limits.max_pinned_generations <= 0 ||
    limits.max_lease_turns <= 0 ||
    limits.max_lease_tokens <= 0L ||
    limits.max_lease_ttl_ms <= 0L {
    return Err(
      ts_err(
        @contracts.InvalidInput,
        "INVALID_TENANT_LIMITS",
        "all tenant resource and lease limits must be strictly positive",
      ),
    )
  }
  Ok(())
}

///|
pub fn min_i64(a : Int64, b : Int64) -> Int64 {
  if a < b { a } else { b }
}

///|
pub fn min_int(a : Int, b : Int) -> Int {
  if a < b { a } else { b }
}

///|
/// Component-wise intersection (minimum) of two `TenantLimits` values so
/// attenuated ceilings never widen.
pub fn intersect_tenant_limits(
  a : @contracts.TenantLimits,
  b : @contracts.TenantLimits,
) -> @contracts.TenantLimits {
  {
    max_bytes: min_i64(a.max_bytes, b.max_bytes),
    max_inodes: min_i64(a.max_inodes, b.max_inodes),
    max_pinned_generations: min_int(
      a.max_pinned_generations,
      b.max_pinned_generations,
    ),
    max_lease_turns: min_int(a.max_lease_turns, b.max_lease_turns),
    max_lease_tokens: min_i64(a.max_lease_tokens, b.max_lease_tokens),
    max_lease_ttl_ms: min_i64(a.max_lease_ttl_ms, b.max_lease_ttl_ms),
  }
}

///|
/// Checked SQLite text bind wrapper (`Note 10`: never discard SQLite bind errors).
pub fn bind_text_checked(
  stmt : @ramdisk.SqlStmt,
  idx : Int,
  val : String,
  label : String,
) -> Result[Unit, TenantStoreError] {
  match stmt.bind_text(idx, val) {
    Ok(_) => Ok(())
    Err(e) =>
      Err(
        ts_err(
          @contracts.RuntimeUnavailable,
          "SQLITE_BIND_ERROR",
          label + " bind_text(\{idx}) failed: " + e.message(),
        ),
      )
  }
}

///|
/// Checked SQLite int64 bind wrapper (`Note 10`: never discard SQLite bind errors).
pub fn bind_int64_checked(
  stmt : @ramdisk.SqlStmt,
  idx : Int,
  val : Int64,
  label : String,
) -> Result[Unit, TenantStoreError] {
  match stmt.bind_int64(idx, val) {
    Ok(_) => Ok(())
    Err(e) =>
      Err(
        ts_err(
          @contracts.RuntimeUnavailable,
          "SQLITE_BIND_ERROR",
          label + " bind_int64(\{idx}) failed: " + e.message(),
        ),
      )
  }
}

///|
/// Executes a parameterized SQLite statement and asserts `SQLITE_DONE`.
pub fn exec_stmt_done(
  db : @ramdisk.SqlDb,
  stmt : @ramdisk.SqlStmt,
  label : String,
) -> Result[Unit, TenantStoreError] {
  let rc = stmt.step()
  if rc == @ramdisk.SQLITE_DONE {
    Ok(())
  } else {
    Err(
      ts_err(
        @contracts.RuntimeUnavailable,
        "STORAGE_ERROR",
        label + " failed (\{rc}): " + db.errmsg(),
      ),
    )
  }
}

///|
/// Steps a SQLite query statement and strictly distinguishes `SQLITE_ROW`
/// (`Ok(true)`) and `SQLITE_DONE` (`Ok(false)`) from any SQLite error code
/// (`Err(STORAGE_ERROR)`), ensuring fail-closed reads (`Note 10`).
pub fn step_row_or_done(
  db : @ramdisk.SqlDb,
  stmt : @ramdisk.SqlStmt,
  label : String,
) -> Result[Bool, TenantStoreError] {
  let rc = stmt.step()
  if rc == @ramdisk.SQLITE_ROW {
    Ok(true)
  } else if rc == @ramdisk.SQLITE_DONE {
    Ok(false)
  } else {
    Err(
      ts_err(
        @contracts.RuntimeUnavailable,
        "STORAGE_ERROR",
        label + " step failed (\{rc}): " + db.errmsg(),
      ),
    )
  }
}

///|
/// Verifies `PRAGMA journal_mode=WAL`, `PRAGMA synchronous=FULL`, and
/// `PRAGMA foreign_keys=ON` on a durable SSD control/authority SQLite database.
pub fn configure_durable_wal_db(
  db : @ramdisk.SqlDb,
) -> Result[Unit, TenantStoreError] {
  match db.exec("PRAGMA foreign_keys = ON;") {
    Err(e) => return Err(ts_from_ramdisk_err(e))
    Ok(_) => ()
  }
  match db.prepare("PRAGMA journal_mode = WAL;") {
    Err(e) => return Err(ts_from_ramdisk_err(e))
    Ok(st) => {
      defer st.finalize()
      if st.step() != @ramdisk.SQLITE_ROW {
        return Err(
          ts_err(
            @contracts.RuntimeUnavailable,
            "STORAGE_ERROR",
            "failed to set journal_mode=WAL",
          ),
        )
      }
      let mode = st.col_text(0)
      if mode != "wal" && mode != "WAL" {
        return Err(
          ts_err(
            @contracts.RuntimeUnavailable,
            "STORAGE_ERROR",
            "expected journal_mode=WAL, got: " + mode,
          ),
        )
      }
    }
  }
  match db.exec("PRAGMA synchronous = FULL;") {
    Err(e) => return Err(ts_from_ramdisk_err(e))
    Ok(_) => ()
  }
  match db.prepare("PRAGMA synchronous;") {
    Err(e) => return Err(ts_from_ramdisk_err(e))
    Ok(st) => {
      defer st.finalize()
      if st.step() != @ramdisk.SQLITE_ROW || st.col_int64(0) < 2L {
        return Err(
          ts_err(
            @contracts.RuntimeUnavailable,
            "STORAGE_ERROR",
            "expected synchronous=FULL (>=2)",
          ),
        )
      }
    }
  }
  Ok(())
}

///|
/// Canonical length-prefixed helper to prevent field-boundary ambiguity in SHA-256 inputs.
pub fn write_lp(sb : StringBuilder, key : String, val : String) -> Unit {
  sb.write_string(key)
  sb.write_char('=')
  sb.write_string(val.length().to_string())
  sb.write_char(':')
  sb.write_string(val)
  sb.write_char('\n')
}
