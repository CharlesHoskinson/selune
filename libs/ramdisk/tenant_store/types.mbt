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
/// Validates a lowercase 64-character hexadecimal SHA-256 digest.
pub fn validate_hex64(
  label : String,
  value : String,
) -> Result[Unit, TenantStoreError] {
  if value.length() != 64 {
    return Err(
      ts_err(
        @contracts.InvalidInput,
        "INVALID_DIGEST_HEX",
        label + " must be 64 lowercase hex characters",
      ),
    )
  }
  for c in value.to_array() {
    let code = c.to_int()
    let is_digit = code >= 48 && code <= 57
    let is_hex = code >= 97 && code <= 102
    if !is_digit && !is_hex {
      return Err(
        ts_err(
          @contracts.InvalidInput,
          "INVALID_DIGEST_HEX",
          label + " must contain only lowercase hexadecimal characters",
        ),
      )
    }
  }
  Ok(())
}

///|
/// Checks whether `target_ns` falls within the certificate's `namespace_prefix`.
pub fn namespace_admits(prefix : String, target_ns : String) -> Bool {
  if prefix.length() == 0 || prefix.length() > @contracts.MAX_NAMESPACE_LEN {
    return false
  }
  if prefix == target_ns {
    return true
  }
  let p = prefix.to_array()
  let t = target_ns.to_array()
  if t.length() < p.length() {
    return false
  }
  for i = 0; i < p.length(); i = i + 1 {
    if p[i] != t[i] {
      return false
    }
  }
  if p[p.length() - 1] == '/' {
    true
  } else {
    t.length() > p.length() && t[p.length()] == '/'
  }
}

///|
/// Authorizes a caller for a same-tenant operation (`DMT-010`, `DMT-018`):
/// validates certificate digests, time window, tenant identity, OS principal
/// UID separation, namespace prefix, and required capability bit BEFORE effects.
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
  match validate_hex64("cert_der_sha256", caller.cert_der_sha256) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match validate_hex64("spki_sha256", caller.spki_sha256) {
    Err(e) => return Err(e)
    Ok(_) => ()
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
  let target_ns = match target_workspace {
    Some(ws) => target_tenant + "/" + ws
    None => target_tenant
  }
  if !namespace_admits(caller.scope.namespace_prefix, target_ns) {
    return Err(
      ts_err(
        @contracts.AuthorizationDenied,
        "NAMESPACE_SCOPE_DENIED",
        "caller namespace prefix does not cover target resource",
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
/// Validates that all fields of `TenantLimits` are non-negative.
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
