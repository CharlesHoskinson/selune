///|
/// Tenant Effect Confinement (`DMT-010`) and Dual Tenant + Session Resource
/// Ceilings with Independent Block & Inode 80% Cutover (`DMT-011`, `RB-16`).

///|
pub fn tenant_ssd_root(
  state_dir : String,
  tenant_id : String,
) -> Result[String, TenantStoreError] {
  match validate_scoped_id("tenant_id", tenant_id) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  Ok(@ramdisk.path_join(@ramdisk.path_join(state_dir, "tenants"), tenant_id))
}

///|
pub fn workspace_ssd_dir(
  state_dir : String,
  tenant_id : String,
  workspace_id : String,
) -> Result[String, TenantStoreError] {
  let troot = match tenant_ssd_root(state_dir, tenant_id) {
    Err(e) => return Err(e)
    Ok(p) => p
  }
  match validate_scoped_id("workspace_id", workspace_id) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  Ok(@ramdisk.path_join(@ramdisk.path_join(troot, "workspaces"), workspace_id))
}

///|
pub fn tenant_mount_context_rel(
  tenant_id : String,
  workspace_id : String,
) -> Result[String, TenantStoreError] {
  match validate_scoped_id("tenant_id", tenant_id) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match validate_scoped_id("workspace_id", workspace_id) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  Ok("tenants/" + tenant_id + "/context/" + workspace_id)
}

///|
/// Canonical durable path for a tenant's lease broker SQLite database
/// (`<state_dir>/tenants/<tenant>/lease_broker.sqlite`, `N-1`).
pub fn tenant_lease_broker_db_path(
  state_dir : String,
  tenant_id : String,
) -> Result[String, TenantStoreError] {
  let troot = match tenant_ssd_root(state_dir, tenant_id) {
    Err(e) => return Err(e)
    Ok(p) => p
  }
  Ok(@ramdisk.path_join(troot, "lease_broker.sqlite"))
}

///|
/// Returns `true` iff normalized absolute paths `a` and `b` are identical or
/// one is a strict ancestor directory of the other (`RB-15` mount overlap guard).
pub fn mount_paths_overlap(a : String, b : String) -> Bool {
  if a == b {
    return true
  }
  let a_slash = if a.has_suffix("/") { a } else { a + "/" }
  let b_slash = if b.has_suffix("/") { b } else { b + "/" }
  b.has_prefix(a_slash) || a.has_prefix(b_slash)
}

///|
/// Verifies that a candidate mount path neither equals, resides inside, nor
/// contains `state_dir` after canonicalization (`RB-15` / `probe RB-15b`).
pub fn check_mount_disjoint_from_state_dir(
  state_dir : String,
  mount_path : String,
) -> Result[String, TenantStoreError] {
  if mount_path.length() == 0 {
    return Err(
      ts_err(
        @contracts.InvalidInput,
        "INVALID_MOUNT_PATH",
        "tenant mount_path must not be empty",
      ),
    )
  }
  if @ramdisk.is_symlink(mount_path) {
    return Err(
      ts_err(
        @contracts.AuthorizationDenied,
        "MOUNT_SYMLINK_REJECTED",
        "registered tenant mount path is a symlink: " + mount_path,
      ),
    )
  }
  let canon_state = match @ramdisk.canonicalize_path(state_dir) {
    Err(e) =>
      return Err(
        ts_err(
          @contracts.RuntimeUnavailable,
          "STATE_DIR_CANONICALIZE_FAILED",
          "failed to canonicalize state_dir: " + e.message(),
        ),
      )
    Ok(p) => p
  }
  let canon_mount = match @ramdisk.canonicalize_path(mount_path) {
    Err(e) =>
      return Err(
        ts_err(
          @contracts.RuntimeUnavailable,
          "MOUNT_CANONICALIZE_FAILED",
          "failed to canonicalize mount_path: " + e.message(),
        ),
      )
    Ok(p) => p
  }
  if mount_paths_overlap(canon_state, canon_mount) {
    return Err(
      ts_err(
        @contracts.AuthorizationDenied,
        "MOUNT_OVERLAPS_STATE_DIR",
        "mount path '" +
        canon_mount +
        "' must not equal, reside inside, or contain state_dir '" +
        canon_state +
        "'",
      ),
    )
  }
  Ok(canon_mount)
}

///|
/// Verified snapshot of a registered tenant mount's live identity & occupancy.
#derive(Eq, Debug)
pub(all) struct VerifiedMountSnapshot {
  mount_path : String
  dev_id : Int64
  mnt_id : Int64
  fs_magic : Int64
  is_tmpfs : Bool
  noswap_verified : Bool
  total_bytes : Int64
  used_bytes : Int64
  total_inodes : Int64
  used_inodes : Int64
}

///|
/// Verifies that a registered tenant tmpfs mount exists, is not a symlink,
/// matches its pinned `(dev_id, mnt_id, fs_magic)`, is `TMPFS_MAGIC` when
/// required, and satisfies `noswap` (`DMT-010`, `DMT-012`).
pub fn verify_tenant_mount(
  reg : TenantMountRegistration,
  probe? : MountTelemetryProbe = MountTelemetryProbe::live(),
) -> Result[VerifiedMountSnapshot, TenantStoreError] {
  if probe.force_missing {
    return Err(
      ts_err(
        @contracts.RuntimeUnavailable,
        "MOUNT_MISSING",
        "registered tenant mount disappeared: " + reg.mount_path,
      ),
    )
  }
  if reg.mount_path.length() == 0 {
    return Err(
      ts_err(
        @contracts.InvalidInput,
        "INVALID_MOUNT_PATH",
        "tenant mount_path must not be empty",
      ),
    )
  }
  if @ramdisk.is_symlink(reg.mount_path) {
    return Err(
      ts_err(
        @contracts.RuntimeUnavailable,
        "MOUNT_SYMLINK_REJECTED",
        "registered tenant mount path is a symlink: " + reg.mount_path,
      ),
    )
  }
  if !@ramdisk.is_dir(reg.mount_path) {
    return Err(
      ts_err(
        @contracts.RuntimeUnavailable,
        "MOUNT_MISSING",
        "registered tenant mount directory is absent: " + reg.mount_path,
      ),
    )
  }
  let canon_path = match @ramdisk.canonicalize_path(reg.mount_path) {
    Err(e) =>
      return Err(
        ts_err(
          @contracts.RuntimeUnavailable,
          "MOUNT_CANONICALIZE_FAILED",
          "failed to canonicalize tenant mount path: " + e.message(),
        ),
      )
    Ok(p) => p
  }
  let st = match probe.stat_override {
    Some(s) => s
    None =>
      match @ramdisk.stat_mount(canon_path) {
        Err(e) =>
          return Err(
            ts_err(
              @contracts.RuntimeUnavailable,
              "MOUNT_STAT_FAILED",
              "failed to stat tenant mount: " + e.message(),
            ),
          )
        Ok(s) => s
      }
  }
  if reg.require_tmpfs && (!st.is_tmpfs || st.fs_magic != @ramdisk.TMPFS_MAGIC) {
    return Err(
      ts_err(
        @contracts.RuntimeUnavailable,
        "MOUNT_NOT_TMPFS",
        "registered tenant mount is no longer TMPFS_MAGIC: " + canon_path,
      ),
    )
  }
  if reg.expected_fs_magic > 0L && st.fs_magic != reg.expected_fs_magic {
    return Err(
      ts_err(
        @contracts.RuntimeUnavailable,
        "MOUNT_MAGIC_MISMATCH",
        "registered tenant mount fs_magic changed",
      ),
    )
  }
  if reg.expected_dev_id > 0L && st.dev_id != reg.expected_dev_id {
    return Err(
      ts_err(
        @contracts.RuntimeUnavailable,
        "MOUNT_DEV_MISMATCH",
        "registered tenant mount device ID changed (mount replaced)",
      ),
    )
  }
  let mnt_id = match probe.mnt_id_override {
    Some(id) => id
    None =>
      match @ramdisk.stat_mount_id(canon_path) {
        Err(e) =>
          return Err(
            ts_err(
              @contracts.RuntimeUnavailable,
              "MOUNT_ID_FAILED",
              "failed to read statx mount_id: " + e.message(),
            ),
          )
        Ok(id) => id
      }
  }
  if reg.expected_mnt_id > 0L && mnt_id != reg.expected_mnt_id {
    return Err(
      ts_err(
        @contracts.RuntimeUnavailable,
        "MOUNT_ID_MISMATCH",
        "registered tenant mount_id changed (bind/nested mount replacement)",
      ),
    )
  }
  let noswap_ok = if reg.require_noswap {
    match probe.noswap_override {
      Some(v) => v
      None =>
        match @ramdisk.verify_mount_noswap(canon_path) {
          Ok(v) => v
          Err(_) => false
        }
    }
  } else {
    true
  }
  if reg.require_noswap && !noswap_ok {
    return Err(
      ts_err(
        @contracts.RuntimeUnavailable,
        "MOUNT_SWAP_ENABLED",
        "registered tenant tmpfs mount lacks noswap option",
      ),
    )
  }
  Ok({
    mount_path: canon_path,
    dev_id: st.dev_id,
    mnt_id,
    fs_magic: st.fs_magic,
    is_tmpfs: st.is_tmpfs,
    noswap_verified: noswap_ok,
    total_bytes: st.total_bytes,
    used_bytes: st.used_bytes,
    total_inodes: st.total_inodes,
    used_inodes: st.used_inodes,
  })
}

///|
/// Opens an `O_DIRECTORY | O_NOFOLLOW` descriptor pinned to a verified tenant
/// mount (`DMT-010`, `DMT-012`). Caller MUST call `PinnedMountDir::close()`.
pub fn open_verified_tenant_mount(
  reg : TenantMountRegistration,
  probe? : MountTelemetryProbe = MountTelemetryProbe::live(),
) -> Result[(@ramdisk.PinnedMountDir, VerifiedMountSnapshot), TenantStoreError] {
  let snap = match verify_tenant_mount(reg, probe~) {
    Err(e) => return Err(e)
    Ok(s) => s
  }
  let dir = match
    @ramdisk.open_mount_dirfd(
      snap.mount_path,
      expected_dev_id=reg.expected_dev_id,
      expected_mnt_id=reg.expected_mnt_id,
      require_tmpfs=reg.require_tmpfs,
    ) {
    Err(e) =>
      return Err(
        ts_err(
          @contracts.RuntimeUnavailable,
          "MOUNT_IDENTITY_MISMATCH",
          e.message(),
        ),
      )
    Ok(d) => d
  }
  Ok((dir, snap))
}

///|
/// Creates nested relative directories beneath a pinned mount descriptor,
/// ensuring every segment obeys `O_NOFOLLOW` + same `(dev_id, mnt_id)`.
pub fn ensure_mount_rel_dirs(
  dir : @ramdisk.PinnedMountDir,
  rel_dir : String,
  mode? : Int = 0o700,
) -> Result[Unit, TenantStoreError] {
  if !@ramdisk.is_safe_relative_path(rel_dir) {
    return Err(
      ts_err(
        @contracts.AuthorizationDenied,
        "SYMLINK_ESCAPE_DENIED",
        "unsafe relative mount directory: " + rel_dir,
      ),
    )
  }
  let mut acc = ""
  for part in rel_dir.split("/") {
    let seg = part.to_owned()
    if seg.length() == 0 {
      continue
    }
    acc = if acc.length() == 0 { seg } else { acc + "/" + seg }
    match dir.mkdir(acc, mode~) {
      Ok(_) => ()
      Err(e) =>
        return Err(
          ts_err(
            @contracts.AuthorizationDenied,
            "SYMLINK_ESCAPE_DENIED",
            "confined mount mkdir failed for " + acc + ": " + e.message(),
          ),
        )
    }
  }
  Ok(())
}

///|
/// Confined tenant SSD artifact write (`DMT-010`): verifies caller authorization
/// (OS principal UID + `CertScope` + capability), refuses symlink escapes and
/// cross-tenant paths BEFORE modifying any byte on disk.
pub fn confined_write_tenant_ssd_artifact(
  state_dir : String,
  expected_instance_hex : String,
  caller : CallerIdentity,
  target_tenant : String,
  target_workspace : String,
  registered_uid : Int,
  rel_path : String,
  data : Bytes,
  required_cap : UInt64,
  now_ms : Int64,
  revoked_certs : Map[String, Bool],
  mode? : Int = 0o600,
) -> Result[Unit, TenantStoreError] {
  match
    authorize_tenant_caller(
      caller,
      expected_instance_hex,
      target_tenant,
      Some(target_workspace),
      Some(registered_uid),
      required_cap,
      now_ms,
      revoked_certs,
    ) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  if !@ramdisk.is_safe_relative_path(rel_path) {
    return Err(
      ts_err(
        @contracts.AuthorizationDenied,
        "SYMLINK_ESCAPE_DENIED",
        "unsafe relative artifact path: " + rel_path,
      ),
    )
  }
  let ws_dir = match workspace_ssd_dir(state_dir, target_tenant, target_workspace) {
    Err(e) => return Err(e)
    Ok(p) => p
  }
  let ws_rel = "tenants/" + target_tenant + "/workspaces/" + target_workspace
  match @ramdisk.stat_confined(state_dir, ws_rel) {
    Err(e) =>
      return Err(
        ts_err(
          @contracts.AuthorizationDenied,
          "SYMLINK_ESCAPE_DENIED",
          "confined workspace root check failed: " + e.message(),
        ),
      )
    Ok(st) =>
      if st.kind != 2 || st.dev_id != st.base_dev_id {
        return Err(
          ts_err(
            @contracts.AuthorizationDenied,
            "SYMLINK_ESCAPE_DENIED",
            "workspace root is not a confined directory on state_dir device",
          ),
        )
      }
  }
  match @ramdisk.write_file_confined(ws_dir, rel_path, data, mode~) {
    Ok(_) => Ok(())
    Err(e) =>
      Err(
        ts_err(
          @contracts.AuthorizationDenied,
          "SYMLINK_ESCAPE_DENIED",
          e.message(),
        ),
      )
  }
}

///|
/// Confined tenant SSD artifact read (`DMT-010`): enforces caller principal,
/// tenant scope, and `O_NOFOLLOW` descriptor confinement.
pub fn confined_read_tenant_ssd_artifact(
  state_dir : String,
  expected_instance_hex : String,
  caller : CallerIdentity,
  target_tenant : String,
  target_workspace : String,
  registered_uid : Int,
  rel_path : String,
  required_cap : UInt64,
  now_ms : Int64,
  revoked_certs : Map[String, Bool],
  max_bytes? : Int = MAX_TENANT_PROJECTION_BYTES,
) -> Result[Bytes, TenantStoreError] {
  match
    authorize_tenant_caller(
      caller,
      expected_instance_hex,
      target_tenant,
      Some(target_workspace),
      Some(registered_uid),
      required_cap,
      now_ms,
      revoked_certs,
    ) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  if !@ramdisk.is_safe_relative_path(rel_path) {
    return Err(
      ts_err(
        @contracts.AuthorizationDenied,
        "SYMLINK_ESCAPE_DENIED",
        "unsafe relative artifact path: " + rel_path,
      ),
    )
  }
  let ws_dir = match workspace_ssd_dir(state_dir, target_tenant, target_workspace) {
    Err(e) => return Err(e)
    Ok(p) => p
  }
  let ws_rel = "tenants/" + target_tenant + "/workspaces/" + target_workspace
  match @ramdisk.stat_confined(state_dir, ws_rel) {
    Err(e) =>
      return Err(
        ts_err(
          @contracts.AuthorizationDenied,
          "SYMLINK_ESCAPE_DENIED",
          "confined workspace root check failed: " + e.message(),
        ),
      )
    Ok(st) =>
      if st.kind != 2 || st.dev_id != st.base_dev_id {
        return Err(
          ts_err(
            @contracts.AuthorizationDenied,
            "SYMLINK_ESCAPE_DENIED",
            "workspace root is not a confined directory on state_dir device",
          ),
        )
      }
  }
  match @ramdisk.read_file_confined(ws_dir, rel_path, max_bytes~) {
    Ok(b) => Ok(b)
    Err(e) =>
      Err(
        ts_err(
          @contracts.AuthorizationDenied,
          "SYMLINK_ESCAPE_DENIED",
          e.message(),
        ),
      )
  }
}

///|
/// Confined tenant mount artifact write (`DMT-010`): verifies principal + scope
/// AND opens a pinned mount dirfd (rejecting symlink/mount swaps before effects).
pub fn confined_write_tenant_mount_artifact(
  reg : TenantMountRegistration,
  expected_instance_hex : String,
  caller : CallerIdentity,
  target_workspace : String,
  rel_file : String,
  data : Bytes,
  required_cap : UInt64,
  now_ms : Int64,
  revoked_certs : Map[String, Bool],
  mode? : Int = 0o400,
  probe? : MountTelemetryProbe = MountTelemetryProbe::live(),
) -> Result[Unit, TenantStoreError] {
  match
    authorize_tenant_caller(
      caller,
      expected_instance_hex,
      reg.tenant_id,
      Some(target_workspace),
      Some(reg.registered_uid),
      required_cap,
      now_ms,
      revoked_certs,
    ) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  if !@ramdisk.is_safe_relative_path(rel_file) {
    return Err(
      ts_err(
        @contracts.AuthorizationDenied,
        "SYMLINK_ESCAPE_DENIED",
        "unsafe relative mount artifact path: " + rel_file,
      ),
    )
  }
  let ctx_rel = match tenant_mount_context_rel(reg.tenant_id, target_workspace) {
    Err(e) => return Err(e)
    Ok(r) => r
  }
  let (dir, _snap) = match open_verified_tenant_mount(reg, probe~) {
    Err(e) => return Err(e)
    Ok(pair) => pair
  }
  defer dir.close()
  match ensure_mount_rel_dirs(dir, ctx_rel, mode=0o700) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let target_rel = ctx_rel + "/" + rel_file
  let tmp_rel = target_rel + ".tmp." + @ramdisk.clock_monotonic_ns().to_string()
  match dir.write_file(tmp_rel, data, mode=0o600) {
    Err(e) =>
      return Err(
        ts_err(
          @contracts.AuthorizationDenied,
          "SYMLINK_ESCAPE_DENIED",
          e.message(),
        ),
      )
    Ok(_) => ()
  }
  match dir.chmod_fsync(tmp_rel, mode) {
    Err(e) => {
      ignore(dir.unlink(tmp_rel, ignore_missing=true))
      return Err(
        ts_err(
          @contracts.AuthorizationDenied,
          "SYMLINK_ESCAPE_DENIED",
          e.message(),
        ),
      )
    }
    Ok(_) => ()
  }
  // Recheck mount identity right before atomic publication rename (`DMT-010`).
  match verify_tenant_mount(reg, probe~) {
    Err(e) => {
      ignore(dir.unlink(tmp_rel, ignore_missing=true))
      return Err(e)
    }
    Ok(_) => ()
  }
  match dir.rename(tmp_rel, target_rel) {
    Err(e) => {
      ignore(dir.unlink(tmp_rel, ignore_missing=true))
      Err(
        ts_err(
          @contracts.AuthorizationDenied,
          "SYMLINK_ESCAPE_DENIED",
          e.message(),
        ),
      )
    }
    Ok(_) => Ok(())
  }
}

// ============================================================================
// Dual Tenant + Session Resource Ceilings & 80% Block/Inode Cutover
// (`DMT-011`, `RB-16`)
// ============================================================================

///|
#derive(Eq, Debug)
pub(all) struct ResourceUsage {
  bytes : Int64
  inodes : Int64
  pinned_generations : Int
  graph_nodes : Int64
  retrieval_records : Int64
}

///|
pub fn ResourceUsage::zero() -> ResourceUsage {
  {
    bytes: 0L,
    inodes: 0L,
    pinned_generations: 0,
    graph_nodes: 0L,
    retrieval_records: 0L,
  }
}

///|
#derive(Eq, Debug)
pub(all) struct ResourceDelta {
  bytes : Int64
  inodes : Int64
  pinned_generations : Int
  graph_nodes : Int64
  retrieval_records : Int64
}

///|
pub fn ResourceDelta::zero() -> ResourceDelta {
  {
    bytes: 0L,
    inodes: 0L,
    pinned_generations: 0,
    graph_nodes: 0L,
    retrieval_records: 0L,
  }
}

///|
#derive(Eq, Debug)
pub(all) struct ActiveReservation {
  reservation_id : String
  tenant_id : String
  session_id : String
  delta : ResourceDelta
}

///|
#derive(Eq, Debug)
pub(all) enum CutoverReason {
  BlockOccupancyCutover
  InodeOccupancyCutover
  TenantByteQuotaCutover
  TenantInodeQuotaCutover
  MountMissingOrInvalid(String)
  HostMemoryPressure
  SsdOnlyConfigured
}

///|
pub fn CutoverReason::label(self : CutoverReason) -> String {
  match self {
    BlockOccupancyCutover => "block_occupancy_cutover_80pct"
    InodeOccupancyCutover => "inode_occupancy_cutover_80pct"
    TenantByteQuotaCutover => "tenant_byte_quota_cutover_80pct"
    TenantInodeQuotaCutover => "tenant_inode_quota_cutover_80pct"
    MountMissingOrInvalid(r) => "mount_invalid:" + r
    HostMemoryPressure => "host_memory_pressure"
    SsdOnlyConfigured => "ssd_only_configured"
  }
}

///|
#derive(Eq, Debug)
pub(all) enum CutoverStatus {
  ActiveRam
  SsdFallback(CutoverReason)
}

///|
/// Composite `(tenant_id, session_id)` key isolating session quota state per
/// tenant so one tenant can NEVER collide with or DoS another tenant's session
/// ID namespace (`RB-16`).
fn session_quota_key(tenant_id : String, session_id : String) -> String {
  tenant_id + "\u0000" + session_id
}

///|
/// Atomic dual-ceiling resource ledger enforcing host memory reserve,
/// per-tenant limits, and per-`(tenant, session)` attenuated limits BEFORE any
/// allocation (`DMT-011`, `RB-16`). All arithmetic delegates to the
/// kernel-verified `@proofs.admit_memory_growth` and `@proofs.scratch_cutover`
/// guards.
pub struct QuotaLedger {
  host_available_bytes : Int64
  host_reserve_bytes : Int64
  mut host_used_bytes : Int64
  tenant_limits : Map[String, @contracts.TenantLimits]
  tenant_usage : Map[String, ResourceUsage]
  session_limits : Map[String, @contracts.TenantLimits]
  session_usage : Map[String, ResourceUsage]
  reservations : Map[String, ActiveReservation]
}

///|
pub fn QuotaLedger::new(
  host_available_bytes : Int64,
  host_reserve_bytes : Int64,
) -> Result[QuotaLedger, TenantStoreError] {
  if host_available_bytes <= 0L ||
    host_reserve_bytes < 0L ||
    host_reserve_bytes > host_available_bytes {
    return Err(
      ts_err(
        @contracts.InvalidInput,
        "INVALID_HOST_BUDGET",
        "invalid host_available_bytes or host_reserve_bytes",
      ),
    )
  }
  Ok({
    host_available_bytes,
    host_reserve_bytes,
    host_used_bytes: 0L,
    tenant_limits: Map([]),
    tenant_usage: Map([]),
    session_limits: Map([]),
    session_usage: Map([]),
    reservations: Map([]),
  })
}

///|
pub fn QuotaLedger::register_tenant(
  self : QuotaLedger,
  tenant_id : String,
  limits : @contracts.TenantLimits,
) -> Result[Unit, TenantStoreError] {
  match validate_scoped_id("tenant_id", tenant_id) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match validate_tenant_limits(limits) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match self.tenant_limits.get(tenant_id) {
    Some(existing) =>
      if existing != limits {
        return Err(
          ts_err(
            @contracts.AuthorizationDenied,
            "TENANT_REBIND_LIMITS_DENIED",
            "cannot overwrite registered tenant limits for " + tenant_id,
          ),
        )
      }
    None => {
      self.tenant_usage.set(tenant_id, ResourceUsage::zero())
      self.tenant_limits.set(tenant_id, limits)
    }
  }
  Ok(())
}

///|
/// Registers a session ceiling strictly under `(tenant_id, session_id)`,
/// verifying `session_limits` attenuates within `tenant_limits` (`DMT-005`,
/// `DMT-011`, `RB-16`).
pub fn QuotaLedger::register_session(
  self : QuotaLedger,
  tenant_id : String,
  session_id : String,
  limits : @contracts.TenantLimits,
) -> Result[Unit, TenantStoreError] {
  let t_lim = match self.tenant_limits.get(tenant_id) {
    None =>
      return Err(
        ts_err(
          @contracts.InvalidInput,
          "TENANT_NOT_REGISTERED",
          "cannot register session for unknown tenant: " + tenant_id,
        ),
      )
    Some(l) => l
  }
  if session_id.length() == 0 {
    return Err(
      ts_err(
        @contracts.InvalidInput,
        "INVALID_SESSION_ID",
        "session_id must not be empty",
      ),
    )
  }
  match validate_tenant_limits(limits) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  if !@contracts.TenantLimits::attenuates_within(limits, t_lim) {
    return Err(
      ts_err(
        @contracts.AuthorizationDenied,
        "SESSION_LIMITS_EXCEED_TENANT",
        "session limits must attenuate within tenant limits",
      ),
    )
  }
  let sk = session_quota_key(tenant_id, session_id)
  match self.session_limits.get(sk) {
    Some(prev) => self.session_limits.set(sk, intersect_tenant_limits(prev, limits))
    None => {
      self.session_usage.set(sk, ResourceUsage::zero())
      self.session_limits.set(sk, limits)
    }
  }
  Ok(())
}

///|
/// Automatically binds `cert_limits` onto `(tenant_id, session_id)` BEFORE the
/// first reserve (`RB-16`). For leaf sessions (`strict_leaf=true`), rejects any
/// certificate whose limits exceed the tenant ceiling; for CA roles, intersects
/// `cert_limits` with `tenant_limits` so the session ceiling can never widen.
pub fn QuotaLedger::ensure_session_limits(
  self : QuotaLedger,
  tenant_id : String,
  session_id : String,
  cert_limits : @contracts.TenantLimits,
  strict_leaf? : Bool = true,
) -> Result[Unit, TenantStoreError] {
  let t_lim = match self.tenant_limits.get(tenant_id) {
    None =>
      return Err(
        ts_err(
          @contracts.InvalidInput,
          "TENANT_NOT_REGISTERED",
          "unknown tenant: " + tenant_id,
        ),
      )
    Some(l) => l
  }
  if session_id.length() == 0 {
    return Err(
      ts_err(
        @contracts.InvalidInput,
        "INVALID_SESSION_ID",
        "session_id must not be empty",
      ),
    )
  }
  match validate_tenant_limits(cert_limits) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let eff = if strict_leaf {
    if !@contracts.TenantLimits::attenuates_within(cert_limits, t_lim) {
      return Err(
        ts_err(
          @contracts.AuthorizationDenied,
          "SESSION_LIMITS_EXCEED_TENANT",
          "leaf certificate limits exceed tenant limits",
        ),
      )
    }
    cert_limits
  } else {
    intersect_tenant_limits(cert_limits, t_lim)
  }
  let sk = session_quota_key(tenant_id, session_id)
  match self.session_limits.get(sk) {
    Some(prev) => self.session_limits.set(sk, intersect_tenant_limits(prev, eff))
    None => {
      self.session_usage.set(sk, ResourceUsage::zero())
      self.session_limits.set(sk, eff)
    }
  }
  Ok(())
}

///|
pub fn QuotaLedger::tenant_usage_of(
  self : QuotaLedger,
  tenant_id : String,
) -> ResourceUsage {
  match self.tenant_usage.get(tenant_id) {
    Some(u) => u
    None => ResourceUsage::zero()
  }
}

///|
pub fn QuotaLedger::session_usage_of(
  self : QuotaLedger,
  tenant_id : String,
  session_id : String,
) -> ResourceUsage {
  match self.session_usage.get(session_quota_key(tenant_id, session_id)) {
    Some(u) => u
    None => ResourceUsage::zero()
  }
}

///|
pub fn QuotaLedger::session_limits_of(
  self : QuotaLedger,
  tenant_id : String,
  session_id : String,
) -> @contracts.TenantLimits? {
  self.session_limits.get(session_quota_key(tenant_id, session_id))
}

///|
pub fn QuotaLedger::tenant_limits_of(
  self : QuotaLedger,
  tenant_id : String,
) -> @contracts.TenantLimits? {
  self.tenant_limits.get(tenant_id)
}

///|
pub fn QuotaLedger::host_used(self : QuotaLedger) -> Int64 {
  self.host_used_bytes
}

///|
pub fn QuotaLedger::reservation_count(self : QuotaLedger) -> Int {
  self.reservations.length()
}

///|
/// Pure pre-flight admission check (mutates ZERO counters) verifying whether
/// `delta` fits within host memory reserve, tenant limits, and session limits
/// BEFORE creating any staging files or directories (`RB-16`).
pub fn QuotaLedger::check_admit(
  self : QuotaLedger,
  tenant_id : String,
  session_id : String,
  delta : ResourceDelta,
  provisional_tenant_limits? : @contracts.TenantLimits? = None,
) -> Result[Unit, TenantStoreError] {
  if delta.bytes < 0L ||
    delta.inodes < 0L ||
    delta.pinned_generations < 0 ||
    delta.graph_nodes < 0L ||
    delta.retrieval_records < 0L {
    return Err(
      ts_err(
        @contracts.InvalidInput,
        "NEGATIVE_RESOURCE_DELTA",
        "resource allocation deltas must be non-negative",
      ),
    )
  }
  let t_lim = match self.tenant_limits.get(tenant_id) {
    Some(l) => l
    None =>
      match provisional_tenant_limits {
        Some(pl) => pl
        None =>
          return Err(
            ts_err(
              @contracts.InvalidInput,
              "TENANT_NOT_REGISTERED",
              "unknown tenant: " + tenant_id,
            ),
          )
      }
  }
  let sk = session_quota_key(tenant_id, session_id)
  let s_lim = match self.session_limits.get(sk) {
    Some(l) => l
    None => t_lim
  }
  let t_use = self.tenant_usage_of(tenant_id)
  let s_use = self.session_usage_of(tenant_id, session_id)

  let host_avail_now = self.host_available_bytes - self.host_used_bytes
  let (host_ok, _) = @proofs.admit_memory_growth(
    host_avail_now,
    self.host_reserve_bytes,
    self.host_available_bytes,
    self.host_used_bytes,
    delta.bytes,
  )
  if !host_ok {
    return Err(
      ts_err(
        @contracts.QuotaExceeded,
        "HOST_MEMORY_RESERVE_EXCEEDED",
        "allocation breaches host memory reserve",
      ),
    )
  }
  let (tb_ok, _) = @proofs.admit_memory_growth(
    t_lim.max_bytes,
    0L,
    t_lim.max_bytes,
    t_use.bytes,
    delta.bytes,
  )
  if !tb_ok {
    return Err(
      ts_err(
        @contracts.QuotaExceeded,
        "TENANT_BYTE_QUOTA_EXCEEDED",
        "tenant byte ceiling exceeded for " + tenant_id,
      ),
    )
  }
  let (ti_ok, _) = @proofs.admit_memory_growth(
    t_lim.max_inodes,
    0L,
    t_lim.max_inodes,
    t_use.inodes,
    delta.inodes,
  )
  if !ti_ok {
    return Err(
      ts_err(
        @contracts.QuotaExceeded,
        "TENANT_INODE_QUOTA_EXCEEDED",
        "tenant inode ceiling exceeded for " + tenant_id,
      ),
    )
  }
  let (tp_ok, _) = @proofs.admit_memory_growth(
    t_lim.max_pinned_generations.to_int64(),
    0L,
    t_lim.max_pinned_generations.to_int64(),
    t_use.pinned_generations.to_int64(),
    delta.pinned_generations.to_int64(),
  )
  if !tp_ok {
    return Err(
      ts_err(
        @contracts.QuotaExceeded,
        "TENANT_PINNED_GEN_QUOTA_EXCEEDED",
        "tenant pinned-generation ceiling exceeded for " + tenant_id,
      ),
    )
  }
  let (sb_ok, _) = @proofs.admit_memory_growth(
    s_lim.max_bytes,
    0L,
    s_lim.max_bytes,
    s_use.bytes,
    delta.bytes,
  )
  if !sb_ok {
    return Err(
      ts_err(
        @contracts.QuotaExceeded,
        "SESSION_BYTE_QUOTA_EXCEEDED",
        "session byte ceiling exceeded for " + session_id,
      ),
    )
  }
  let (si_ok, _) = @proofs.admit_memory_growth(
    s_lim.max_inodes,
    0L,
    s_lim.max_inodes,
    s_use.inodes,
    delta.inodes,
  )
  if !si_ok {
    return Err(
      ts_err(
        @contracts.QuotaExceeded,
        "SESSION_INODE_QUOTA_EXCEEDED",
        "session inode ceiling exceeded for " + session_id,
      ),
    )
  }
  let (sp_ok, _) = @proofs.admit_memory_growth(
    s_lim.max_pinned_generations.to_int64(),
    0L,
    s_lim.max_pinned_generations.to_int64(),
    s_use.pinned_generations.to_int64(),
    delta.pinned_generations.to_int64(),
  )
  if !sp_ok {
    return Err(
      ts_err(
        @contracts.QuotaExceeded,
        "SESSION_PINNED_GEN_QUOTA_EXCEEDED",
        "session pinned-generation ceiling exceeded for " + session_id,
      ),
    )
  }
  Ok(())
}

///|
/// Atomically reserves resources against host memory reserve, tenant limits,
/// AND `(tenant_id, session_id)` limits BEFORE any allocation (`DMT-011`, `RB-16`).
/// On any denial, ZERO counters are modified.
pub fn QuotaLedger::reserve(
  self : QuotaLedger,
  tenant_id : String,
  session_id : String,
  reservation_id : String,
  delta : ResourceDelta,
) -> Result[ActiveReservation, TenantStoreError] {
  if reservation_id.length() == 0 {
    return Err(
      ts_err(
        @contracts.InvalidInput,
        "INVALID_RESERVATION_ID",
        "reservation_id must not be empty",
      ),
    )
  }
  if session_id.length() == 0 {
    return Err(
      ts_err(
        @contracts.InvalidInput,
        "INVALID_SESSION_ID",
        "session_id must not be empty",
      ),
    )
  }
  if self.reservations.get(reservation_id) is Some(_) {
    return Err(
      ts_err(
        @contracts.InvalidInput,
        "DUPLICATE_RESERVATION_ID",
        "reservation_id already active: " + reservation_id,
      ),
    )
  }
  match self.check_admit(tenant_id, session_id, delta) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let t_lim = match self.tenant_limits.get(tenant_id) {
    None =>
      return Err(
        ts_err(
          @contracts.InvalidInput,
          "TENANT_NOT_REGISTERED",
          "unknown tenant: " + tenant_id,
        ),
      )
    Some(l) => l
  }
  let sk = session_quota_key(tenant_id, session_id)
  if self.session_limits.get(sk) is None {
    self.session_limits.set(sk, t_lim)
  }
  let t_use = self.tenant_usage_of(tenant_id)
  let s_use = self.session_usage_of(tenant_id, session_id)

  self.host_used_bytes = self.host_used_bytes + delta.bytes
  self.tenant_usage.set(tenant_id, {
    bytes: t_use.bytes + delta.bytes,
    inodes: t_use.inodes + delta.inodes,
    pinned_generations: t_use.pinned_generations + delta.pinned_generations,
    graph_nodes: t_use.graph_nodes + delta.graph_nodes,
    retrieval_records: t_use.retrieval_records + delta.retrieval_records,
  })
  self.session_usage.set(sk, {
    bytes: s_use.bytes + delta.bytes,
    inodes: s_use.inodes + delta.inodes,
    pinned_generations: s_use.pinned_generations + delta.pinned_generations,
    graph_nodes: s_use.graph_nodes + delta.graph_nodes,
    retrieval_records: s_use.retrieval_records + delta.retrieval_records,
  })
  let rec : ActiveReservation = { reservation_id, tenant_id, session_id, delta }
  self.reservations.set(reservation_id, rec)
  Ok(rec)
}

///|
/// Releases an active reservation, crediting host, tenant, and `(tenant, session)` usage.
pub fn QuotaLedger::release(
  self : QuotaLedger,
  reservation_id : String,
) -> Result[ActiveReservation, TenantStoreError] {
  let rec = match self.reservations.get(reservation_id) {
    None =>
      return Err(
        ts_err(
          @contracts.InvalidInput,
          "RESERVATION_NOT_FOUND",
          "unknown reservation_id: " + reservation_id,
        ),
      )
    Some(r) => r
  }
  self.reservations.remove(reservation_id)
  self.host_used_bytes = if self.host_used_bytes >= rec.delta.bytes {
    self.host_used_bytes - rec.delta.bytes
  } else {
    0L
  }
  let t_use = self.tenant_usage_of(rec.tenant_id)
  self.tenant_usage.set(rec.tenant_id, {
    bytes: if t_use.bytes >= rec.delta.bytes {
      t_use.bytes - rec.delta.bytes
    } else {
      0L
    },
    inodes: if t_use.inodes >= rec.delta.inodes {
      t_use.inodes - rec.delta.inodes
    } else {
      0L
    },
    pinned_generations: if t_use.pinned_generations >=
      rec.delta.pinned_generations {
      t_use.pinned_generations - rec.delta.pinned_generations
    } else {
      0
    },
    graph_nodes: if t_use.graph_nodes >= rec.delta.graph_nodes {
      t_use.graph_nodes - rec.delta.graph_nodes
    } else {
      0L
    },
    retrieval_records: if t_use.retrieval_records >=
      rec.delta.retrieval_records {
      t_use.retrieval_records - rec.delta.retrieval_records
    } else {
      0L
    },
  })
  let sk = session_quota_key(rec.tenant_id, rec.session_id)
  let s_use = self.session_usage_of(rec.tenant_id, rec.session_id)
  self.session_usage.set(sk, {
    bytes: if s_use.bytes >= rec.delta.bytes {
      s_use.bytes - rec.delta.bytes
    } else {
      0L
    },
    inodes: if s_use.inodes >= rec.delta.inodes {
      s_use.inodes - rec.delta.inodes
    } else {
      0L
    },
    pinned_generations: if s_use.pinned_generations >=
      rec.delta.pinned_generations {
      s_use.pinned_generations - rec.delta.pinned_generations
    } else {
      0
    },
    graph_nodes: if s_use.graph_nodes >= rec.delta.graph_nodes {
      s_use.graph_nodes - rec.delta.graph_nodes
    } else {
      0L
    },
    retrieval_records: if s_use.retrieval_records >=
      rec.delta.retrieval_records {
      s_use.retrieval_records - rec.delta.retrieval_records
    } else {
      0L
    },
  })
  Ok(rec)
}

///|
/// Reconciles actual on-disk / mount tenant usage after restart (`DMT-011`, `RB-16`).
pub fn QuotaLedger::reconcile_tenant_usage(
  self : QuotaLedger,
  tenant_id : String,
  observed : ResourceUsage,
) -> Result[Unit, TenantStoreError] {
  if self.tenant_limits.get(tenant_id) is None {
    return Err(
      ts_err(
        @contracts.InvalidInput,
        "TENANT_NOT_REGISTERED",
        "cannot reconcile unknown tenant: " + tenant_id,
      ),
    )
  }
  if observed.bytes < 0L ||
    observed.inodes < 0L ||
    observed.pinned_generations < 0 {
    return Err(
      ts_err(
        @contracts.InvalidInput,
        "NEGATIVE_RESOURCE_DELTA",
        "reconciled usage must be non-negative",
      ),
    )
  }
  let prev = self.tenant_usage_of(tenant_id)
  let next_host = self.host_used_bytes - prev.bytes + observed.bytes
  self.host_used_bytes = if next_host >= 0L { next_host } else { 0L }
  self.tenant_usage.set(tenant_id, observed)
  Ok(())
}

///|
/// Evaluates independent block AND inode 80% cutover per registered tenant
/// mount (`DMT-011`, `DMT-012`, `DMT-028`).
pub fn QuotaLedger::evaluate_tenant_cutover(
  self : QuotaLedger,
  tenant_id : String,
  mount_reg : TenantMountRegistration?,
  probe? : MountTelemetryProbe = MountTelemetryProbe::live(),
  extra_bytes? : Int64 = 0L,
  extra_inodes? : Int64 = 0L,
) -> CutoverStatus {
  let reg = match mount_reg {
    None => return SsdFallback(SsdOnlyConfigured)
    Some(r) => r
  }
  let host_avail_now = self.host_available_bytes - self.host_used_bytes
  let (host_ok, _) = @proofs.admit_memory_growth(
    host_avail_now,
    self.host_reserve_bytes,
    self.host_available_bytes,
    self.host_used_bytes,
    if extra_bytes > 0L { extra_bytes } else { 0L },
  )
  if !host_ok {
    return SsdFallback(HostMemoryPressure)
  }
  let snap = match verify_tenant_mount(reg, probe~) {
    Err(e) => return SsdFallback(MountMissingOrInvalid(e.code))
    Ok(s) => s
  }
  if @proofs.scratch_cutover(snap.total_bytes, snap.used_bytes + extra_bytes) {
    return SsdFallback(BlockOccupancyCutover)
  }
  if @proofs.scratch_cutover(snap.total_inodes, snap.used_inodes + extra_inodes) {
    return SsdFallback(InodeOccupancyCutover)
  }
  let t_use = self.tenant_usage_of(tenant_id)
  let eff_max_bytes = match self.tenant_limits.get(tenant_id) {
    Some(lim) => min_i64(lim.max_bytes, reg.max_bytes)
    None => reg.max_bytes
  }
  let eff_max_inodes = match self.tenant_limits.get(tenant_id) {
    Some(lim) => min_i64(lim.max_inodes, reg.max_inodes)
    None => reg.max_inodes
  }
  if @proofs.scratch_cutover(eff_max_bytes, t_use.bytes + extra_bytes) {
    return SsdFallback(TenantByteQuotaCutover)
  }
  if @proofs.scratch_cutover(eff_max_inodes, t_use.inodes + extra_inodes) {
    return SsdFallback(TenantInodeQuotaCutover)
  }
  ActiveRam
}
