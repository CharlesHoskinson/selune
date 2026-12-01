///|
/// Dreamscape v0.3.0 Native Multi-Tenant CA, Enrollment, Transfer, Migration &
/// Isolated AF_UNIX Daemon CLI Subcommands (`SOL-V030-01`, `RB-01`, `RB-02`, `RB-09`, `DMT-001..031`).
///
/// Wires the public `dreamscape` executable directly to the hardened v0.3.0
/// packages (`@contracts`, `@pki`, `@tenant_store`, `@service`, `@migration`)
/// using:
/// - External vault custody subprocess (`@pki.ExternalVaultCliAdapter` via
///   `--vault-cmd` or `DREAMSCAPE_VAULT_CMD`) with zero raw signing seeds in
///   `cmd.exe`, falling back to pinned-owner `@pki.InMemoryVaultAdapter` only
///   when no external vault command is configured;
/// - Owner policy pinning verified strictly from `trust_store.cbor` (never
///   trusting editable `pki/cli_meta.txt`);
/// - Blocking OS POSIX `flock` (`@pki.TrustStore::acquire_dir_lock_blocking`)
///   serializing concurrent CLI processes cleanly;
/// - Real RFC 8032 PureEdDSA, X.509 v3 DER certificate chains, SQLite3 WAL
///   persistence, POSIX atomic cutover, and Linux `AF_UNIX` + `SO_PEERCRED`.

///|
fn v030_now_utc_s() -> Int64 {
  @ramdisk.clock_realtime_ms() / 1000L
}

///|
fn v030_default_owner_principal() -> String {
  "uid:" + @pki.pki_os_geteuid().to_string() + ":owner"
}

///|
fn v030_str_contains(haystack : String, needle : String) -> Bool {
  let hc = haystack.to_array()
  let nc = needle.to_array()
  if nc.length() == 0 {
    return true
  }
  if nc.length() > hc.length() {
    return false
  }
  for i = 0; i <= hc.length() - nc.length(); i = i + 1 {
    let mut matched = true
    for j = 0; j < nc.length(); j = j + 1 {
      if hc[i + j] != nc[j] {
        matched = false
        break
      }
    }
    if matched {
      return true
    }
  }
  false
}

///|
fn v030_err(
  exit_code : Int,
  code : String,
  message : String,
  json : Bool,
) -> CliOutput {
  let body = if json {
    @ramdisk.json_kv_obj([
      ("ok", "false"),
      ("error_code", @ramdisk.json_quote(code)),
      ("exit_code", exit_code.to_string()),
      ("message", @ramdisk.json_quote(message)),
    ])
  } else {
    "error[" + code + "]: " + message
  }
  { exit_code, stdout: "", stderr: body }
}

///|
fn v030_pki_err_message(e : @pki.PkiError) -> String {
  match e {
    VaultLocked(m)
    | RuntimeUnavailable(m)
    | DerMalformed(m)
    | DerNonCanonical(m)
    | CborNonCanonical(m)
    | PemMalformed(m)
    | InvalidInput(m)
    | SizeLimitExceeded(m)
    | SignatureInvalid(m)
    | UnpinnedAnchor(m)
    | WrongIssuer(m)
    | DuplicateExtension(m)
    | UnknownCriticalExtension(m)
    | WrongEku(m)
    | ExcessPathLen(m)
    | InvalidRoleOrder(m)
    | AttenuationViolation(m)
    | NameConstraintViolation(m)
    | CertificateExpired(m)
    | ClockRollback(m)
    | TicketReplayed(m)
    | LaunchRevoked(m)
    | PeerMismatch(m)
    | KeyMismatch(m)
    | QuorumInsufficient(m)
    | UnauthorizedCaller(m)
    | TrustEpochRollback(m)
    | HolderChanged(m)
    | UnsupportedProvider(m)
    | BootstrapConflict(m)
    | SessionRevokedOrClosed(m) => m
  }
}

///|
fn v030_pki_err_code(e : @pki.PkiError) -> String {
  match e {
    VaultLocked(_) => "VAULT_LOCKED"
    RuntimeUnavailable(_) => "PKI_RUNTIME_UNAVAILABLE"
    DerMalformed(_) => "DER_MALFORMED"
    DerNonCanonical(_) => "DER_NON_CANONICAL"
    CborNonCanonical(_) => "CBOR_NON_CANONICAL"
    PemMalformed(_) => "PEM_MALFORMED"
    InvalidInput(_) => "PKI_INVALID_INPUT"
    SizeLimitExceeded(_) => "PKI_SIZE_LIMIT_EXCEEDED"
    SignatureInvalid(_) => "SIGNATURE_INVALID"
    UnpinnedAnchor(_) => "UNPINNED_ANCHOR"
    WrongIssuer(_) => "WRONG_ISSUER"
    DuplicateExtension(_) => "DUPLICATE_EXTENSION"
    UnknownCriticalExtension(_) => "UNKNOWN_CRITICAL_EXTENSION"
    WrongEku(_) => "WRONG_EKU"
    ExcessPathLen(_) => "EXCESS_PATH_LEN"
    InvalidRoleOrder(_) => "INVALID_ROLE_ORDER"
    AttenuationViolation(_) => "ATTENUATION_VIOLATION"
    NameConstraintViolation(_) => "NAME_CONSTRAINT_VIOLATION"
    CertificateExpired(_) => "CERTIFICATE_EXPIRED"
    ClockRollback(_) => "CLOCK_ROLLBACK"
    TicketReplayed(_) => "TICKET_REPLAYED"
    LaunchRevoked(_) => "LAUNCH_REVOKED"
    PeerMismatch(_) => "PEER_MISMATCH"
    KeyMismatch(_) => "KEY_MISMATCH"
    QuorumInsufficient(_) => "QUORUM_INSUFFICIENT"
    UnauthorizedCaller(_) => "UNAUTHORIZED_CALLER"
    TrustEpochRollback(_) => "TRUST_EPOCH_ROLLBACK"
    HolderChanged(_) => "HOLDER_CHANGED"
    UnsupportedProvider(_) => "UNSUPPORTED_PROVIDER"
    BootstrapConflict(_) => "BOOTSTRAP_CONFLICT"
    SessionRevokedOrClosed(_) => "SESSION_REVOKED_OR_CLOSED"
  }
}

///|
fn v030_pki_err(e : @pki.PkiError, json : Bool) -> CliOutput {
  v030_err(e.exit_code(), v030_pki_err_code(e), v030_pki_err_message(e), json)
}

///|
fn v030_ts_err(e : @tenant_store.TenantStoreError, json : Bool) -> CliOutput {
  v030_err(e.exit_code(), e.code, e.message, json)
}

///|
fn v030_svc_err(e : @service.ServiceDenial, json : Bool) -> CliOutput {
  v030_err(e.exit_code(), e.error_code, e.redacted_message, json)
}

///|
fn v030_mig_err(e : @migration.MigrationError, json : Bool) -> CliOutput {
  v030_err(e.exit_code(), e.code, e.message, json)
}

///|
/// Complete post-cutover legacy credential & mutation refusal guard (`RB-02`, `DMT-021`).
/// Called at the entry of EVERY legacy v0.2.0 mutation command BEFORE any state mutation:
///   `setup --register-mount`, `stage`, `flush`, `checkpoint`, `worktree`, `purge`,
///   `context pin`, `context hydrate`, `context recall --issue-lease`, `context fence`,
///   and `kg ingest` (including bare uncredentialed calls).
///
/// Whenever `<state_dir>/format_version.v030.marker` is active (or corrupt fail-closed) on disk:
/// - Any `--owner-ack` (even a valid signed legacy HMAC owner-ack!) -> exit `3` (`AuthorizationDenied`)
/// - Any `--lease` or `--issue-lease` -> exit `5` (`LeaseFreshnessDenied`)
/// - Any uncredentialed legacy v0.2.0 mutation -> exit `3` (`AuthorizationDenied`) with ZERO state mutation
fn enforce_cli_post_cutover_legacy_guard(
  owner_ack : String,
  lease : String,
  json : Bool,
  block_uncredentialed? : Bool = true,
  is_lease_op? : Bool = false,
) -> CliOutput? {
  let state_root = get_state_root()
  if !@migration.is_v030_cutover_active_on_disk(state_root) {
    return None
  }
  if owner_ack.length() > 0 && (lease.length() > 0 || is_lease_op) {
    return Some(
      cli_err(
        AuthorizationDenied(
          "v0.3.0 format cutover marker is active on disk (" +
          state_root +
          "); legacy HMAC --owner-ack and legacy v0.2.0 --lease are refused",
        ),
        json,
      ),
    )
  }
  if owner_ack.length() > 0 {
    return Some(
      cli_err(
        AuthorizationDenied(
          "v0.3.0 format cutover marker is active on disk (" +
          state_root +
          "); legacy HMAC --owner-ack is refused",
        ),
        json,
      ),
    )
  }
  if lease.length() > 0 || is_lease_op {
    return Some(
      cli_err(
        LeaseTampered(
          "v0.3.0 format cutover marker is active on disk (" +
          state_root +
          "); legacy v0.2.0 lease operations are refused",
        ),
        json,
      ),
    )
  }
  if block_uncredentialed {
    return Some(
      cli_err(
        AuthorizationDenied(
          "v0.3.0 format cutover marker is active on disk (" +
          state_root +
          "); uncredentialed legacy v0.2.0 mutation is refused",
        ),
        json,
      ),
    )
  }
  None
}

// ============================================================================
// Unified Vault Custody Adapter (`ExternalVaultCliAdapter` | `InMemoryVaultAdapter`)
// ============================================================================

///|
enum CliVault {
  External(@pki.ExternalVaultCliAdapter)
  Local(@pki.InMemoryVaultAdapter)
}

///|
impl @pki.VaultSigner for CliVault with create_or_resume(
  self,
  caller,
  label,
  role,
) {
  match self {
    External(ext) => ext.create_or_resume(caller, label, role)
    Local(loc) => loc.create_or_resume(caller, label, role)
  }
}

///|
impl @pki.VaultSigner for CliVault with public_key(self, handle) {
  match self {
    External(ext) => ext.public_key(handle)
    Local(loc) => loc.public_key(handle)
  }
}

///|
impl @pki.VaultSigner for CliVault with sign(self, caller, handle, purpose, data) {
  match self {
    External(ext) => ext.sign(caller, handle, purpose, data)
    Local(loc) => loc.sign(caller, handle, purpose, data)
  }
}

///|
impl @pki.VaultSigner for CliVault with is_locked(self) {
  match self {
    External(ext) => ext.is_locked()
    Local(loc) => loc.is_locked()
  }
}

///|
impl @pki.VaultSigner for CliVault with backend_kind(self) {
  match self {
    External(ext) => ext.backend_kind()
    Local(loc) => loc.backend_kind()
  }
}

///|
impl @pki.VaultSigner for CliVault with sign_count_for_role(self, role) {
  match self {
    External(ext) => ext.sign_count_for_role(role)
    Local(loc) => loc.sign_count_for_role(role)
  }
}

///|
fn CliVault::sign_count_for_role(self : CliVault, role : @pki.KeyRole) -> Int {
  @pki.VaultSigner::sign_count_for_role(self, role)
}

///|
fn CliVault::authorize_coordinator(self : CliVault, principal : String) -> Unit {
  match self {
    External(ext) => ext.authorize_coordinator(principal)
    Local(loc) => loc.authorize_coordinator(principal)
  }
}

///|
fn CliVault::provider_label(self : CliVault) -> String {
  match self {
    External(_) => "external_vault_cli"
    Local(_) => "local_in_memory_fallback"
  }
}

///|
fn v030_split_ws_tokens(raw : String) -> Array[String] {
  let out : Array[String] = []
  let cur = StringBuilder()
  for c in raw.to_array() {
    if c == ' ' || c == '\t' {
      let tok = cur.to_string()
      if tok.length() > 0 {
        out.push(tok)
        cur.reset()
      }
    } else {
      cur.write_char(c)
    }
  }
  let tail = cur.to_string()
  if tail.length() > 0 {
    out.push(tail)
  }
  out
}

///|
fn v030_resolve_external_vault_spec(
  vault_cmd_arg : String,
) -> (String, Array[String])? {
  let raw_cmd = if vault_cmd_arg.length() > 0 {
    trim_ascii_whitespace(vault_cmd_arg)
  } else {
    match @env.get_env_var("DREAMSCAPE_VAULT_CMD") {
      Some(v) => trim_ascii_whitespace(v)
      None => ""
    }
  }
  if raw_cmd.length() == 0 {
    return None
  }
  let args_prefix : Array[String] = []
  let cmd_path = if @service.fs_exists(raw_cmd) {
    raw_cmd
  } else {
    let toks = v030_split_ws_tokens(raw_cmd)
    if toks.length() == 0 {
      return None
    }
    for i = 1; i < toks.length(); i = i + 1 {
      args_prefix.push(toks[i])
    }
    toks[0]
  }
  match @env.get_env_var("DREAMSCAPE_VAULT_ARGS") {
    Some(extra) => {
      let extra_toks = v030_split_ws_tokens(extra)
      for t in extra_toks {
        args_prefix.push(t)
      }
    }
    None => ()
  }
  Some((cmd_path, args_prefix))
}

// ============================================================================
// Persistent v0.3.0 State Directory Helpers (`DIR/pki`, `DIR/vault_signer`,
// `DIR/tenant_store`, `DIR/service`)
// ============================================================================

///|
const V030_DIR_LOCK_TIMEOUT_MS : Int = 15000

///|
let cli_state_pub_lock_depth : Ref[Int] = { val: 0 }

///|
/// Acquire the unified OS-level blocking publication & cutover lock on
/// `state_dir` (`SOL-V030-01`, `RB-02`). Serializes ALL legacy mutating CLI
/// commands (`kg ingest`, `setup`, `stage`, `flush`, `checkpoint`, `worktree`,
/// `purge`, `context pin`, `context hydrate`, `context recall --issue-lease`,
/// `context fence`) against BOTH concurrent writers AND `migrate cutover`.
/// Lock ordering is strictly outer (`state_dir/bootstrap.lock`) -> inner
/// (`state_dir/.state.lock` or `state_dir/pki/bootstrap.lock`).
fn v030_with_state_pub_lock(
  state_dir : String,
  json : Bool,
  f : () -> CliOutput,
) -> CliOutput {
  if @ramdisk.is_symlink(state_dir) {
    return cli_err(
      StorageError("refusing symlink state directory: " + state_dir),
      json,
    )
  }
  if cli_state_pub_lock_depth.val > 0 {
    return f()
  }
  let lock_fd = match
    @pki.TrustStore::acquire_dir_lock_blocking(
      state_dir,
      V030_DIR_LOCK_TIMEOUT_MS,
    ) {
    Ok(fd) => fd
    Err(e) => return v030_pki_err(e, json)
  }
  cli_state_pub_lock_depth.val = cli_state_pub_lock_depth.val + 1
  defer {
    cli_state_pub_lock_depth.val = cli_state_pub_lock_depth.val - 1
    @pki.TrustStore::release_dir_lock(lock_fd)
  }
  f()
}

///|
fn v030_pki_dir(state_dir : String) -> String {
  @ramdisk.path_join(state_dir, "pki")
}

///|
/// Isolated local fallback custody directory (used ONLY when neither
/// `--vault-cmd` nor `DREAMSCAPE_VAULT_CMD` is configured).
fn v030_vault_signer_dir(state_dir : String) -> String {
  @ramdisk.path_join(state_dir, "vault_signer")
}

///|
fn v030_tenant_store_dir(state_dir : String) -> String {
  @ramdisk.path_join(state_dir, "tenant_store")
}

///|
fn v030_service_dir(state_dir : String) -> String {
  @ramdisk.path_join(state_dir, "service")
}

///|
fn v030_service_db_path(state_dir : String) -> String {
  @ramdisk.path_join(v030_service_dir(state_dir), "control.sqlite")
}

///|
fn v030_service_hwm_path(state_dir : String) -> String {
  @ramdisk.path_join(v030_service_dir(state_dir), "high_water.hwm")
}

///|
fn v030_meta_path(state_dir : String) -> String {
  @ramdisk.path_join(v030_pki_dir(state_dir), "cli_meta.txt")
}

///|
fn v030_master_der_path(state_dir : String) -> String {
  @ramdisk.path_join(v030_pki_dir(state_dir), "master.der")
}

///|
fn v030_tenant_pki_dir(state_dir : String, tenant : String) -> String {
  @ramdisk.path_join(
    @ramdisk.path_join(v030_pki_dir(state_dir), "tenants"),
    tenant,
  )
}

///|
fn v030_coord_ca_der_path(state_dir : String, tenant : String) -> String {
  @ramdisk.path_join(v030_tenant_pki_dir(state_dir, tenant), "coordinator_ca.der")
}

///|
fn v030_ws_pki_dir(
  state_dir : String,
  tenant : String,
  workspace : String,
) -> String {
  @ramdisk.path_join(
    @ramdisk.path_join(v030_tenant_pki_dir(state_dir, tenant), "workspaces"),
    workspace,
  )
}

///|
fn v030_ws_genesis_path(
  state_dir : String,
  tenant : String,
  workspace : String,
) -> String {
  @ramdisk.path_join(
    v030_ws_pki_dir(state_dir, tenant, workspace),
    "k15_genesis.hex",
  )
}

///|
fn v030_sessions_pki_dir(
  state_dir : String,
  tenant : String,
  workspace : String,
) -> String {
  @ramdisk.path_join(v030_ws_pki_dir(state_dir, tenant, workspace), "sessions")
}

///|
fn v030_session_der_path(
  state_dir : String,
  tenant : String,
  workspace : String,
  session_label : String,
) -> String {
  @ramdisk.path_join(
    v030_sessions_pki_dir(state_dir, tenant, workspace),
    session_label + ".der",
  )
}

///|
fn v030_session_meta_path(
  state_dir : String,
  tenant : String,
  workspace : String,
  session_label : String,
) -> String {
  @ramdisk.path_join(
    v030_sessions_pki_dir(state_dir, tenant, workspace),
    session_label + ".meta",
  )
}

///|
fn v030_session_seed_path(
  state_dir : String,
  tenant : String,
  workspace : String,
  session_label : String,
) -> String {
  @ramdisk.path_join(
    @ramdisk.path_join(v030_vault_signer_dir(state_dir), "sessions"),
    tenant + "__" + workspace + "__" + session_label + ".seed",
  )
}

///|
fn v030_parse_kv_file(path : String) -> Result[Map[String, String], String] {
  let raw = match @service.fs_read_file(path, 65536) {
    Ok(b) => b
    Err(e) => return Err(e)
  }
  let text = match @service.utf8_to_str(raw) {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  let out : Map[String, String] = Map([])
  for line_view in text.split("\n") {
    let line = trim_ascii_whitespace(line_view.to_owned())
    if line.length() == 0 {
      continue
    }
    let chars = line.to_array()
    let mut eq_idx = -1
    for i = 0; i < chars.length(); i = i + 1 {
      if chars[i] == '=' {
        eq_idx = i
        break
      }
    }
    if eq_idx > 0 {
      let kb = StringBuilder()
      for i = 0; i < eq_idx; i = i + 1 {
        kb.write_char(chars[i])
      }
      let vb = StringBuilder()
      for i = eq_idx + 1; i < chars.length(); i = i + 1 {
        vb.write_char(chars[i])
      }
      out.set(kb.to_string(), vb.to_string())
    }
  }
  Ok(out)
}

///|
fn v030_write_kv_file(
  path : String,
  entries : Array[(String, String)],
) -> Result[Unit, String] {
  let sb = StringBuilder()
  for pair in entries {
    let (k, v) = pair
    sb.write_string(k + "=" + v + "\n")
  }
  @service.fs_atomic_write(path, @utf8.encode(sb.to_string()[:]), 0o600)
}

///|
struct V030CliMeta {
  instance_id_hex : String
  owner_principal : String
  policy_digest_hex : String
  boot_id : String
}

///|
fn v030_load_cli_meta(state_dir : String) -> Result[V030CliMeta, String] {
  let kv = match v030_parse_kv_file(v030_meta_path(state_dir)) {
    Ok(m) => m
    Err(e) =>
      return Err(
        "v0.3.0 authority metadata missing (run 'dreamscape ca init' first): " + e,
      )
  }
  let inst = match kv.get("instance_id_hex") {
    Some(s) if @pki.is_exact_lower_hex(s, 32) => s
    _ => return Err("corrupt cli_meta.txt: invalid instance_id_hex")
  }
  let owner = match kv.get("owner_principal") {
    Some(s) if s.length() > 0 => s
    _ => return Err("corrupt cli_meta.txt: missing owner_principal")
  }
  let pol = match kv.get("policy_digest_hex") {
    Some(s) if @pki.is_exact_lower_hex(s, 64) => s
    _ => return Err("corrupt cli_meta.txt: invalid policy_digest_hex")
  }
  let boot_id = match kv.get("boot_id") {
    Some(s) if s.length() > 0 => s
    _ => @service.os_boot_id()
  }
  Ok({
    instance_id_hex: inst,
    owner_principal: owner,
    policy_digest_hex: pol,
    boot_id,
  })
}

///|
fn v030_save_cli_meta(
  state_dir : String,
  meta : V030CliMeta,
) -> Result[Unit, String] {
  v030_write_kv_file(v030_meta_path(state_dir), [
    ("instance_id_hex", meta.instance_id_hex),
    ("owner_principal", meta.owner_principal),
    ("policy_digest_hex", meta.policy_digest_hex),
    ("boot_id", meta.boot_id),
  ])
}

///|
/// Verify editable `pki/cli_meta.txt` strictly against the checksummed
/// `trust_store.cbor` pinned owner policy (`RB-09`).
/// Returns the pinned `owner_principal` sourced from `trust_store.cbor`,
/// rejecting with `UnauthorizedCaller` (exit 3) if `cli_meta.txt` was tampered.
fn v030_verify_meta_against_trust_store(
  trust_store : @pki.TrustStore,
  meta : V030CliMeta,
) -> Result[@pki.OwnerPolicy, @pki.PkiError] {
  let vctx = match trust_store.to_verifier_context() {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let pinned_policy = match trust_store.owner_policy {
    Some(p) => p
    None =>
      return Err(
        @pki.PkiError::RuntimeUnavailable(
          "trust_store.cbor missing pinned owner policy",
        ),
      )
  }
  let pinned_inst_hex = @pki.bytes_to_hex(vctx.instance_id)
  if meta.owner_principal != pinned_policy.owner_principal {
    return Err(
      @pki.PkiError::UnauthorizedCaller(
        "cli_meta.txt owner_principal disagrees with pinned trust_store.cbor owner policy",
      ),
    )
  }
  if meta.instance_id_hex != pinned_inst_hex {
    return Err(
      @pki.PkiError::UnauthorizedCaller(
        "cli_meta.txt instance_id_hex disagrees with pinned trust_store.cbor",
      ),
    )
  }
  if meta.policy_digest_hex != pinned_policy.digest_hex() {
    return Err(
      @pki.PkiError::UnauthorizedCaller(
        "cli_meta.txt policy_digest_hex disagrees with pinned trust_store.cbor",
      ),
    )
  }
  Ok(pinned_policy)
}

///|
fn v030_load_or_init_vault_salt(
  state_dir : String,
  create_if_missing : Bool,
) -> Result[Bytes, @pki.PkiError] {
  let dir = v030_vault_signer_dir(state_dir)
  let salt_path = @ramdisk.path_join(dir, "custody.salt")
  if @service.fs_exists(salt_path) {
    match @service.fs_read_file(salt_path, 128) {
      Ok(b) if b.length() == 32 => Ok(b)
      Ok(_) =>
        Err(@pki.PkiError::RuntimeUnavailable("corrupt vault custody.salt length"))
      Err(e) =>
        Err(
          @pki.PkiError::RuntimeUnavailable(
            "failed to read vault custody.salt: " + e,
          ),
        )
    }
  } else if !create_if_missing {
    Err(
      @pki.PkiError::RuntimeUnavailable(
        "vault custody.salt missing (run 'ca init' first or configure DREAMSCAPE_VAULT_CMD)",
      ),
    )
  } else {
    match @service.fs_mkdir_p(dir, 0o700) {
      Err(e) =>
        return Err(
          @pki.PkiError::RuntimeUnavailable("mkdir vault_signer failed: " + e),
        )
      Ok(_) => ()
    }
    let salt = match @pki.pki_os_getrandom(32) {
      Ok(b) => b
      Err(e) => return Err(e)
    }
    match @service.fs_atomic_write(salt_path, salt, 0o600) {
      Ok(_) => Ok(salt)
      Err(e) =>
        Err(
          @pki.PkiError::RuntimeUnavailable(
            "write vault custody.salt failed: " + e,
          ),
        )
    }
  }
}

///|
/// Open the selected vault custody provider (`SOL-V030-01`, `RB-09`).
/// When `--vault-cmd` or `DREAMSCAPE_VAULT_CMD` is configured, binds directly to
/// `@pki.ExternalVaultCliAdapter` (fork/execv external subprocess, zero raw seed
/// in `cmd.exe`, exit-75 -> `VAULT_LOCKED`, pinned `owner_principal` + live euid).
/// Otherwise opens the pinned-owner local `@pki.InMemoryVaultAdapter` fallback.
fn v030_open_vault(
  state_dir : String,
  pinned_owner_principal : String,
  vault_cmd_arg : String,
  create_salt : Bool,
  locked : Bool,
) -> Result[CliVault, @pki.PkiError] {
  let req_uid = @pki.pki_os_geteuid()
  match v030_resolve_external_vault_spec(vault_cmd_arg) {
    Some((cmd_path, args_prefix)) => {
      if locked {
        return Err(
          @pki.PkiError::VaultLocked(
            "external vault signer denied by --vault-locked",
          ),
        )
      }
      let ext = match
        @pki.ExternalVaultCliAdapter::new(
          cmd_path,
          args_prefix,
          pinned_owner_principal,
          req_uid,
          [75],
        ) {
        Ok(a) => a
        Err(e) => return Err(e)
      }
      match ext.check_status() {
        Err(e) => return Err(e)
        Ok(_) => ()
      }
      Ok(CliVault::External(ext))
    }
    None => {
      if locked {
        return Err(
          @pki.PkiError::VaultLocked("vault is locked; key creation/resume denied"),
        )
      }
      let salt = match v030_load_or_init_vault_salt(state_dir, create_salt) {
        Ok(s) => s
        Err(e) => return Err(e)
      }
      let vault = @pki.InMemoryVaultAdapter::new(
        @pki.VaultBackendKind::LocalVaultCli,
        "dreamscape-cli-vault",
        salt,
        owner_principal=Some(pinned_owner_principal),
        required_owner_uid=Some(req_uid),
      )
      Ok(CliVault::Local(vault))
    }
  }
}

///|
fn v030_master_quotas() -> @pki.CapQuotas {
  {
    tmpfs_bytes: 1_073_741_824L,
    tmpfs_inodes: 65_536L,
    ssd_bytes: 4_294_967_296L,
    kg_nodes: 100_000L,
    rag_nodes: 100_000L,
    lease_ms: 3_600_000L,
  }
}

///|
fn v030_tenant_quotas() -> @pki.CapQuotas {
  {
    tmpfs_bytes: 268_435_456L,
    tmpfs_inodes: 8_192L,
    ssd_bytes: 1_073_741_824L,
    kg_nodes: 20_000L,
    rag_nodes: 20_000L,
    lease_ms: 900_000L,
  }
}

///|
fn v030_seat_quotas() -> @pki.CapQuotas {
  {
    tmpfs_bytes: 67_108_864L,
    tmpfs_inodes: 2_048L,
    ssd_bytes: 268_435_456L,
    kg_nodes: 5_000L,
    rag_nodes: 5_000L,
    lease_ms: 300_000L,
  }
}

///|
fn v030_writer_pki_mask() -> UInt64 {
  @pki.PFM_READER_PROFILE_MASK |
  @pki.COORDINATOR_LEAF_MASK |
  @pki.PKI_CAP_FLUSH_WRITE |
  @pki.PKI_CAP_HOLDER_TRANSFER |
  @pki.PKI_CAP_CERT_REVOKE
}

///|
fn v030_master_rules() -> Result[Array[@pki.CapRule], @pki.PkiError] {
  let all_caps = v030_writer_pki_mask() |
    @pki.PKI_CAP_CERT_ISSUE |
    @pki.PKI_CAP_PLAN_APPROVE |
    @pki.PKI_CAP_TENANT_BOOTSTRAP |
    @pki.PKI_CAP_MOUNT_REGISTER |
    @pki.PKI_CAP_PROVIDER_RECOVER
  @pki.sort_cap_rules_canonical([
    {
      tenant: None,
      workspace: None,
      kind: @pki.ResourceKind::Tenant,
      resource_id: None,
      mask: all_caps,
    },
    {
      tenant: None,
      workspace: None,
      kind: @pki.ResourceKind::Workspace,
      resource_id: None,
      mask: all_caps,
    },
  ])
}

///|
fn v030_random_positive_serial16() -> Result[Bytes, @pki.PkiError] {
  let raw = match @pki.pki_os_getrandom(16) {
    Ok(b) => b
    Err(e) => return Err(e)
  }
  let arr : FixedArray[Byte] = FixedArray::make(16, b'\x00')
  for i = 0; i < 16; i = i + 1 {
    arr[i] = raw[i]
  }
  let b0 = arr[0].to_int() & 0x7F
  arr[0] = (if b0 == 0 { 0x01 } else { b0 }).to_byte()
  Ok(Bytes::from_array(arr))
}

///|
fn v030_open_service(
  state_dir : String,
  meta : V030CliMeta,
  now_s : Int64,
) -> Result[@service.DreamscapeService, @service.ServiceDenial] {
  match @service.fs_mkdir_p(v030_service_dir(state_dir), 0o700) {
    Err(e) =>
      return Err(
        @service.make_denial(
          @contracts.DenialCode::RuntimeUnavailable,
          "SERVICE_DIR_CREATE_FAILED",
          e,
        ),
      )
    Ok(_) => ()
  }
  let inst_bytes = match @pki.hex_to_bytes(meta.instance_id_hex) {
    Ok(b) => b
    Err(e) =>
      return Err(
        @service.make_denial(
          @contracts.DenialCode::InvalidInput,
          "INVALID_INSTANCE_ID",
          v030_pki_err_message(e),
        ),
      )
  }
  @service.DreamscapeService::open(
    v030_service_db_path(state_dir),
    v030_service_hwm_path(state_dir),
    inst_bytes,
    meta.boot_id,
    meta.policy_digest_hex,
    now_s,
    @service.DEFAULT_MAX_REVOCATION_SYNC_AGE_S,
  )
}

///|
fn v030_ensure_ca_enrolled_in_service(
  svc : @service.DreamscapeService,
  chain_ders : Array[Bytes],
  verifier_ctx : @pki.VerifierTrustContext,
  peer : @service.PeerCredentials,
  launch_id : String,
  now_s : Int64,
  is_coordinator? : Bool = false,
) -> Result[Unit, @service.ServiceDenial] {
  match
    svc.enroll_verified_cert_chain(
      chain_ders,
      verifier_ctx,
      peer,
      launch_id,
      now_s,
      is_coordinator~,
    ) {
    Ok(_) => Ok(())
    Err(d) =>
      if d.error_code == "CERT_ALREADY_ENROLLED" {
        Ok(())
      } else {
        Err(d)
      }
  }
}

///|
fn[V : @pki.VaultSigner] v030_mint_cert(
  caller : @pki.CallerIdentity,
  vault : V,
  issuer_handle : @pki.OpaqueKeyHandle,
  purpose : @pki.SignerPurpose,
  tpl : @pki.CertTemplate,
) -> Result[Bytes, @pki.PkiError] {
  let tbs = match @pki.build_dreamscape_tbs(tpl) {
    Ok(b) => b
    Err(e) => return Err(e)
  }
  let sig = match vault.sign(caller, issuer_handle, purpose, tbs) {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  @pki.assemble_dreamscape_cert(tbs, sig)
}

///|
fn v030_load_master_der(state_dir : String) -> Result[Bytes, @pki.PkiError] {
  match @service.fs_read_file(v030_master_der_path(state_dir), 65536) {
    Ok(b) => Ok(b)
    Err(e) =>
      Err(
        @pki.PkiError::RuntimeUnavailable(
          "master.der not found (run 'dreamscape ca init' first): " + e,
        ),
      )
  }
}

///|
fn v030_load_or_mint_coordinator_ca(
  state_dir : String,
  tenant : String,
  pinned_owner : String,
  meta : V030CliMeta,
  vault : CliVault,
  master_der : Bytes,
  now_s : Int64,
) -> Result[(Bytes, @pki.OpaqueKeyHandle), @pki.PkiError] {
  let owner = @pki.CallerIdentity::Owner(pinned_owner)
  let coord_label = "dreamscape-coord-" + meta.instance_id_hex + "-" + tenant
  let coord_h = match
    @pki.VaultSigner::create_or_resume(
      vault,
      owner,
      coord_label,
      @pki.KeyRole::Coordinator,
    ) {
    Ok(h) => h
    Err(e) => return Err(e)
  }
  let ca_path = v030_coord_ca_der_path(state_dir, tenant)
  if @service.fs_exists(ca_path) {
    let existing = match @service.fs_read_file(ca_path, 65536) {
      Ok(b) => b
      Err(e) =>
        return Err(
          @pki.PkiError::RuntimeUnavailable(
            "failed reading coordinator_ca.der: " + e,
          ),
        )
    }
    return Ok((existing, coord_h))
  }
  match @service.fs_mkdir_p(v030_tenant_pki_dir(state_dir, tenant), 0o700) {
    Err(e) =>
      return Err(
        @pki.PkiError::RuntimeUnavailable("mkdir tenant pki dir failed: " + e),
      )
    Ok(_) => ()
  }
  let master_cert = match @pki.parse_dreamscape_cert(master_der) {
    Ok(c) => c
    Err(e) => return Err(e)
  }
  let inst_bytes = match @pki.hex_to_bytes(meta.instance_id_hex) {
    Ok(b) => b
    Err(e) => return Err(e)
  }
  let master_h = match
    @pki.VaultSigner::create_or_resume(
      vault,
      owner,
      "dreamscape-master-" + meta.instance_id_hex,
      @pki.KeyRole::Master,
    ) {
    Ok(h) => h
    Err(e) => return Err(e)
  }
  let serial = match v030_random_positive_serial16() {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  let subj_id = match @pki.pki_os_getrandom(16) {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  let nb = now_s - 60L
  let na = nb + @pki.MAX_LIFETIME_TENANT_S
  let coord_mask = v030_writer_pki_mask() | @pki.PKI_CAP_CERT_ISSUE
  let coord_der = match
    v030_mint_cert(owner, vault, master_h, @pki.SignerPurpose::MasterIssueSubCa, {
      serial,
      subject_id: subj_id,
      issuer_cn: master_cert.subject_cn,
      issuer_ski: master_cert.ski,
      subject_public_key: coord_h.public_key,
      not_before_s: nb,
      not_after_s: na,
      capabilities: {
        role: @pki.PkiRole::Tenant,
        instance_id: inst_bytes,
        tenant: Some(tenant),
        namespace_str: Some("tenant:" + tenant + "/*"),
        session_id: None,
        quotas: v030_tenant_quotas(),
        rules: [
          {
            tenant: Some(tenant),
            workspace: None,
            kind: @pki.ResourceKind::Workspace,
            resource_id: None,
            mask: coord_mask,
          },
        ],
      },
      permitted_uri_hosts: [
        @pki.format_uri_host(meta.instance_id_hex, Some(tenant)),
      ],
    }) {
    Ok(der) => der
    Err(e) => return Err(e)
  }
  match @service.fs_atomic_write(ca_path, coord_der, 0o600) {
    Ok(_) => Ok((coord_der, coord_h))
    Err(e) =>
      Err(
        @pki.PkiError::RuntimeUnavailable("write coordinator_ca.der failed: " + e),
      )
  }
}

///|
fn v030_build_session_cap(
  inst_bytes : Bytes,
  tenant : String,
  workspace : String,
  session_id : Bytes,
  role : String,
) -> Result[@pki.CapPayload, @pki.PkiError] {
  if role == "reader" {
    @pki.build_pfm_reader_seat_cap(
      inst_bytes,
      tenant,
      Some(workspace),
      session_id,
      v030_seat_quotas(),
    )
  } else if role == "writer" {
    let cap : @pki.CapPayload = {
      role: @pki.PkiRole::Session,
      instance_id: inst_bytes,
      tenant: Some(tenant),
      namespace_str: Some("tenant:" + tenant + "/" + workspace),
      session_id: Some(session_id),
      quotas: v030_seat_quotas(),
      rules: [
        {
          tenant: Some(tenant),
          workspace: Some(workspace),
          kind: @pki.ResourceKind::Workspace,
          resource_id: None,
          mask: v030_writer_pki_mask(),
        },
      ],
    }
    match @pki.validate_cap_payload(cap) {
      Ok(_) => Ok(cap)
      Err(e) => Err(e)
    }
  } else {
    Err(@pki.PkiError::InvalidInput("unsupported session role: " + role))
  }
}

// ============================================================================
// 1. `dreamscape ca init` (serialized under OS blocking flock, idempotent)
// ============================================================================

///|
fn handle_ca_init(
  state_dir : String,
  instance_id : String,
  vault_locked : Bool,
  owner_principal_arg : String,
  vault_cmd : String,
  json : Bool,
) -> CliOutput {
  if instance_id.length() > 0 && !@pki.is_exact_lower_hex(instance_id, 32) {
    return v030_err(
      2,
      "INVALID_INSTANCE_ID",
      "--instance-id must be 32 lowercase hexadecimal characters",
      json,
    )
  }
  match @service.fs_mkdir_p(state_dir, 0o700) {
    Err(e) => return v030_err(1, "STATE_DIR_CREATE_FAILED", e, json)
    Ok(_) => ()
  }
  let pki_dir = v030_pki_dir(state_dir)
  match @service.fs_mkdir_p(pki_dir, 0o700) {
    Err(e) => return v030_err(1, "PKI_DIR_CREATE_FAILED", e, json)
    Ok(_) => ()
  }
  // Serialize competing initializers via blocking OS POSIX flock (`RB-09`).
  let lock_fd = match
    @pki.TrustStore::acquire_dir_lock_blocking(pki_dir, V030_DIR_LOCK_TIMEOUT_MS) {
    Ok(fd) => fd
    Err(e) => return v030_pki_err(e, json)
  }
  defer @pki.TrustStore::release_dir_lock(lock_fd)

  let ts_path = @ramdisk.path_join(pki_dir, "trust_store.cbor")
  let already_initialized = @service.fs_exists(ts_path)
  if already_initialized {
    // Reload existing TrustStore and verify idempotently WITHOUT overwriting files!
    let trust_store = match @pki.TrustStore::load_from_dir(pki_dir) {
      Ok(ts) => ts
      Err(e) => return v030_pki_err(e, json)
    }
    let vctx = match trust_store.to_verifier_context() {
      Ok(v) => v
      Err(e) => return v030_pki_err(e, json)
    }
    let pinned_policy = match trust_store.owner_policy {
      Some(p) => p
      None =>
        return v030_err(
          1,
          "PKI_RUNTIME_UNAVAILABLE",
          "existing trust_store.cbor missing pinned owner policy",
          json,
        )
    }
    let pinned_inst_hex = @pki.bytes_to_hex(vctx.instance_id)
    if instance_id.length() > 0 && instance_id != pinned_inst_hex {
      return v030_err(
        3,
        "BOOTSTRAP_CONFLICT",
        "--instance-id disagrees with existing pinned Master CA instance_id",
        json,
      )
    }
    if owner_principal_arg.length() > 0 &&
      owner_principal_arg != pinned_policy.owner_principal {
      return v030_err(
        3,
        "UNAUTHORIZED_CALLER",
        "--owner-principal disagrees with pinned trust_store.cbor owner policy",
        json,
      )
    }
    match v030_load_cli_meta(state_dir) {
      Ok(m) =>
        match v030_verify_meta_against_trust_store(trust_store, m) {
          Err(e) => return v030_pki_err(e, json)
          Ok(_) => ()
        }
      Err(_) => ()
    }
    let vault = match
      v030_open_vault(
        state_dir,
        pinned_policy.owner_principal,
        vault_cmd,
        false,
        vault_locked,
      ) {
      Ok(v) => v
      Err(e) => return v030_pki_err(e, json)
    }
    let master_rules = match v030_master_rules() {
      Ok(r) => r
      Err(e) => return v030_pki_err(e, json)
    }
    let subj_id = match @pki.pki_os_getrandom(16) {
      Ok(b) => b
      Err(e) => return v030_pki_err(e, json)
    }
    let serial = match v030_random_positive_serial16() {
      Ok(b) => b
      Err(e) => return v030_pki_err(e, json)
    }
    let now_s = v030_now_utc_s()
    let nb = now_s - 60L
    let na = nb + @pki.MAX_LIFETIME_MASTER_S
    let owner_caller = @pki.CallerIdentity::Owner(pinned_policy.owner_principal)
    let anchor = match
      trust_store.bootstrap_or_resume_master(
        owner_caller,
        pinned_policy,
        vault,
        vctx.instance_id,
        subj_id,
        serial,
        nb,
        na,
        now_s,
        v030_master_quotas(),
        master_rules,
      ) {
      Ok(a) => a
      Err(e) => return v030_pki_err(e, json)
    }
    let fps = trust_store.active_anchor_fingerprints()
    if json {
      return cli_ok(
        @ramdisk.json_kv_obj([
          ("ok", "true"),
          ("command", @ramdisk.json_quote("ca init")),
          ("state_dir", @ramdisk.json_quote(state_dir)),
          ("instance_id", @ramdisk.json_quote(pinned_inst_hex)),
          (
            "owner_principal",
            @ramdisk.json_quote(pinned_policy.owner_principal),
          ),
          ("vault_provider", @ramdisk.json_quote(vault.provider_label())),
          ("anchor_fingerprint", @ramdisk.json_quote(anchor.der_sha256_hex)),
          ("trust_epoch", trust_store.current_trust_epoch().to_string()),
          ("active_anchor_count", fps.length().to_string()),
          ("policy_digest", @ramdisk.json_quote(pinned_policy.digest_hex())),
          ("master_der_bytes", anchor.anchor_der.length().to_string()),
          ("idempotent_replay", "true"),
        ]),
      )
    } else {
      return cli_ok(
        "Verified existing Dreamscape v0.3.0 Master CA (idempotent):\n" +
        "  state_dir: " + state_dir + "\n" +
        "  instance_id: " + pinned_inst_hex + "\n" +
        "  anchor_fingerprint: " + anchor.der_sha256_hex + "\n" +
        "  trust_epoch: " + trust_store.current_trust_epoch().to_string() + "\n" +
        "  active_anchors: " + fps.length().to_string(),
      )
    }
  }

  // Partial-state tamper detection (`RB-09` Blocker #5):
  // If `trust_store.cbor` is absent while ANY existing authority, high-water,
  // registry, signer custody, service, or tenant state already exists on disk,
  // FAIL CLOSED immediately BEFORE touching or overwriting a single file!
  let partial_artifacts : Array[(String, String)] = [
    ("pki/high_water.cbor", @ramdisk.path_join(pki_dir, "high_water.cbor")),
    ("pki/master.der", v030_master_der_path(state_dir)),
    (
      "pki/enrollment_registry.cbor",
      @ramdisk.path_join(pki_dir, "enrollment_registry.cbor"),
    ),
    ("pki/cli_meta.txt", v030_meta_path(state_dir)),
    ("pki/tenants", @ramdisk.path_join(pki_dir, "tenants")),
    (
      "vault_signer/custody.salt",
      @ramdisk.path_join(v030_vault_signer_dir(state_dir), "custody.salt"),
    ),
    ("service", v030_service_dir(state_dir)),
    ("tenant_store", v030_tenant_store_dir(state_dir)),
  ]
  for entry in partial_artifacts {
    let (label, path) = entry
    if @ramdisk.path_exists(path) {
      return v030_err(
        1,
        "TRUST_STORE_MISSING_OR_TAMPERED",
        "refusing fresh ca init: trust_store.cbor is missing while existing authority state is present (" +
        label +
        ")",
        json,
      )
    }
  }

  // Fresh Master CA bootstrap under the exclusive OS bootstrap.lock.
  let inst_hex = if instance_id.length() > 0 {
    instance_id
  } else {
    match @pki.pki_os_getrandom(16) {
      Ok(b) => @pki.bytes_to_hex(b)
      Err(e) => return v030_pki_err(e, json)
    }
  }
  let inst_bytes = match @pki.hex_to_bytes(inst_hex) {
    Ok(b) => b
    Err(e) => return v030_pki_err(e, json)
  }
  let owner_principal = if owner_principal_arg.length() > 0 {
    owner_principal_arg
  } else {
    v030_default_owner_principal()
  }
  let vault = match
    v030_open_vault(state_dir, owner_principal, vault_cmd, true, vault_locked) {
    Ok(v) => v
    Err(e) => return v030_pki_err(e, json)
  }
  let owner_caller = @pki.CallerIdentity::Owner(owner_principal)
  // Derive admin public key directly through the vault custody boundary (zero local seed!).
  let admin_h = match
    @pki.VaultSigner::create_or_resume(
      vault,
      owner_caller,
      "dreamscape-admin-" + inst_hex,
      @pki.KeyRole::Approval,
    ) {
    Ok(h) => h
    Err(e) => return v030_pki_err(e, json)
  }
  let policy : @pki.OwnerPolicy = {
    owner_principal,
    deployment_mode: @contracts.DeploymentMode::IsolatedDaemon,
    team_admin_pks: [admin_h.public_key],
    team_quorum_m: 1,
    recovery_authority_pk: None,
  }
  let trust_store = @pki.TrustStore::new()
  let master_rules = match v030_master_rules() {
    Ok(r) => r
    Err(e) => return v030_pki_err(e, json)
  }
  let subj_id = match @pki.pki_os_getrandom(16) {
    Ok(b) => b
    Err(e) => return v030_pki_err(e, json)
  }
  let serial = match v030_random_positive_serial16() {
    Ok(b) => b
    Err(e) => return v030_pki_err(e, json)
  }
  let now_s = v030_now_utc_s()
  let nb = now_s - 60L
  let na = nb + @pki.MAX_LIFETIME_MASTER_S
  let anchor = match
    trust_store.bootstrap_or_resume_master(
      owner_caller,
      policy,
      vault,
      inst_bytes,
      subj_id,
      serial,
      nb,
      na,
      now_s,
      v030_master_quotas(),
      master_rules,
    ) {
    Ok(a) => a
    Err(e) => return v030_pki_err(e, json)
  }
  match trust_store.save_to_dir(pki_dir) {
    Err(e) => return v030_pki_err(e, json)
    Ok(_) => ()
  }
  match
    @service.fs_atomic_write(
      v030_master_der_path(state_dir),
      anchor.anchor_der,
      0o600,
    ) {
    Err(e) => return v030_err(1, "MASTER_DER_WRITE_FAILED", e, json)
    Ok(_) => ()
  }
  let reg = @pki.EnrollmentRegistry::new()
  match reg.save_to_dir(pki_dir) {
    Err(e) => return v030_pki_err(e, json)
    Ok(_) => ()
  }
  let meta : V030CliMeta = {
    instance_id_hex: inst_hex,
    owner_principal,
    policy_digest_hex: policy.digest_hex(),
    boot_id: @service.os_boot_id(),
  }
  match v030_save_cli_meta(state_dir, meta) {
    Err(e) => return v030_err(1, "META_WRITE_FAILED", e, json)
    Ok(_) => ()
  }
  let vctx = match trust_store.to_verifier_context() {
    Ok(v) => v
    Err(e) => return v030_pki_err(e, json)
  }
  let svc = match v030_open_service(state_dir, meta, now_s) {
    Ok(s) => s
    Err(e) => return v030_svc_err(e, json)
  }
  defer svc.close()
  let peer = @service.os_current_peer()
  match
    v030_ensure_ca_enrolled_in_service(
      svc,
      [anchor.anchor_der],
      vctx,
      peer,
      "ca-init-master",
      now_s,
    ) {
    Err(e) => return v030_svc_err(e, json)
    Ok(_) => ()
  }
  let fps = trust_store.active_anchor_fingerprints()
  if json {
    cli_ok(
      @ramdisk.json_kv_obj([
        ("ok", "true"),
        ("command", @ramdisk.json_quote("ca init")),
        ("state_dir", @ramdisk.json_quote(state_dir)),
        ("instance_id", @ramdisk.json_quote(inst_hex)),
        ("owner_principal", @ramdisk.json_quote(owner_principal)),
        ("vault_provider", @ramdisk.json_quote(vault.provider_label())),
        ("anchor_fingerprint", @ramdisk.json_quote(anchor.der_sha256_hex)),
        ("trust_epoch", trust_store.current_trust_epoch().to_string()),
        ("active_anchor_count", fps.length().to_string()),
        ("policy_digest", @ramdisk.json_quote(meta.policy_digest_hex)),
        ("master_der_bytes", anchor.anchor_der.length().to_string()),
        ("idempotent_replay", "false"),
      ]),
    )
  } else {
    cli_ok(
      "Initialized Dreamscape v0.3.0 Master CA:\n" +
      "  state_dir: " + state_dir + "\n" +
      "  instance_id: " + inst_hex + "\n" +
      "  vault_provider: " + vault.provider_label() + "\n" +
      "  anchor_fingerprint: " + anchor.der_sha256_hex + "\n" +
      "  trust_epoch: " + trust_store.current_trust_epoch().to_string() + "\n" +
      "  active_anchors: " + fps.length().to_string(),
    )
  }
}

// ============================================================================
// 2. `dreamscape ca status`
// ============================================================================

///|
fn handle_ca_status(state_dir : String, json : Bool) -> CliOutput {
  let pki_dir = v030_pki_dir(state_dir)
  // Fresh reload strictly from disk (zero vault access, survives process restarts!).
  let trust_store = match @pki.TrustStore::load_from_dir(pki_dir) {
    Ok(ts) => ts
    Err(e) => return v030_pki_err(e, json)
  }
  let vctx = match trust_store.to_verifier_context() {
    Ok(v) => v
    Err(e) => return v030_pki_err(e, json)
  }
  let pinned_policy = match v030_load_cli_meta(state_dir) {
    Ok(meta) =>
      match v030_verify_meta_against_trust_store(trust_store, meta) {
        Ok(p) => p
        Err(e) => return v030_pki_err(e, json)
      }
    Err(_) =>
      match trust_store.owner_policy {
        Some(p) => p
        None =>
          return v030_err(
            1,
            "PKI_RUNTIME_UNAVAILABLE",
            "trust_store.cbor missing pinned owner policy",
            json,
          )
      }
  }
  let fps = trust_store.active_anchor_fingerprints()
  let primary_fp = if fps.length() > 0 { fps[0] } else { "" }
  let inst_hex = @pki.bytes_to_hex(vctx.instance_id)
  let cutover_active = @migration.is_v030_cutover_active_on_disk(state_dir)
  let format_mode = match @migration.read_active_format_mode_from_disk(state_dir) {
    V030Active => "v0.3.0"
    V020Active => "v0.2.0"
  }
  if json {
    let fp_items : Array[String] = []
    for fp in fps {
      fp_items.push(@ramdisk.json_quote(fp))
    }
    cli_ok(
      @ramdisk.json_kv_obj([
        ("ok", "true"),
        ("command", @ramdisk.json_quote("ca status")),
        ("state_dir", @ramdisk.json_quote(state_dir)),
        ("instance_id", @ramdisk.json_quote(inst_hex)),
        ("owner_principal", @ramdisk.json_quote(pinned_policy.owner_principal)),
        ("anchor_fingerprint", @ramdisk.json_quote(primary_fp)),
        ("active_anchor_fingerprints", json_raw_array(fp_items)),
        ("active_anchor_count", fps.length().to_string()),
        ("trust_epoch", trust_store.current_trust_epoch().to_string()),
        ("high_water_epoch", trust_store.high_water_epoch().to_string()),
        ("format_mode", @ramdisk.json_quote(format_mode)),
        ("v030_cutover_active", bool_json(cutover_active)),
      ]),
    )
  } else {
    cli_ok(
      "Dreamscape CA Trust Store Status:\n" +
      "  state_dir: " + state_dir + "\n" +
      "  instance_id: " + inst_hex + "\n" +
      "  owner_principal: " + pinned_policy.owner_principal + "\n" +
      "  anchor_fingerprint: " + primary_fp + "\n" +
      "  trust_epoch: " + trust_store.current_trust_epoch().to_string() + "\n" +
      "  high_water_epoch: " + trust_store.high_water_epoch().to_string() + "\n" +
      "  active_anchors: " + fps.length().to_string() + "\n" +
      "  format_mode: " + format_mode,
    )
  }
}

// ============================================================================
// 3. `dreamscape tenant bootstrap` (idempotent retry + changed-origin denial)
// ============================================================================

///|
fn handle_tenant_bootstrap(
  state_dir : String,
  tenant : String,
  workspace : String,
  mount : String,
  ssd_only : Bool,
  vault_cmd : String,
  json : Bool,
) -> CliOutput {
  if !@pki.is_valid_tenant_label(tenant) {
    return v030_err(
      2,
      "INVALID_TENANT_ID",
      "--tenant must be a valid lowercase DNS label (1..32 chars, [a-z0-9-])",
      json,
    )
  }
  if ssd_only && mount.length() > 0 {
    return v030_err(
      2,
      "CONFLICTING_SSD_ONLY_MOUNT",
      "--ssd-only cannot be combined with --mount",
      json,
    )
  }
  let pki_dir = v030_pki_dir(state_dir)
  let lock_fd = match
    @pki.TrustStore::acquire_dir_lock_blocking(pki_dir, V030_DIR_LOCK_TIMEOUT_MS) {
    Ok(fd) => fd
    Err(e) => return v030_pki_err(e, json)
  }
  defer @pki.TrustStore::release_dir_lock(lock_fd)

  let meta = match v030_load_cli_meta(state_dir) {
    Ok(m) => m
    Err(e) => return v030_err(1, "CA_NOT_INITIALIZED", e, json)
  }
  let trust_store = match @pki.TrustStore::load_from_dir(pki_dir) {
    Ok(ts) => ts
    Err(e) => return v030_pki_err(e, json)
  }
  // Pin owner strictly from trust_store.cbor (reject tampered cli_meta.txt!).
  let pinned_policy = match v030_verify_meta_against_trust_store(trust_store, meta) {
    Ok(p) => p
    Err(e) => return v030_pki_err(e, json)
  }
  let vctx = match trust_store.to_verifier_context() {
    Ok(v) => v
    Err(e) => return v030_pki_err(e, json)
  }
  let master_der = match v030_load_master_der(state_dir) {
    Ok(b) => b
    Err(e) => return v030_pki_err(e, json)
  }
  let vault = match
    v030_open_vault(
      state_dir,
      pinned_policy.owner_principal,
      vault_cmd,
      false,
      false,
    ) {
    Ok(v) => v
    Err(e) => return v030_pki_err(e, json)
  }
  let now_s = v030_now_utc_s()
  let (coord_ca_der, coord_h) = match
    v030_load_or_mint_coordinator_ca(
      state_dir,
      tenant,
      pinned_policy.owner_principal,
      meta,
      vault,
      master_der,
      now_s,
    ) {
    Ok(v) => v
    Err(e) => return v030_pki_err(e, json)
  }
  let verified_coord = match
    @pki.verify_certificate_chain(
      [coord_ca_der, master_der],
      vctx.pinned_anchors,
      now_s,
      vctx.clock_high_water_s,
      expected_target_role=Some(@pki.PkiRole::Tenant),
    ) {
    Ok(vc) => vc
    Err(e) => return v030_pki_err(e, json)
  }
  let verified_master = match
    @pki.verify_certificate_chain(
      [master_der],
      vctx.pinned_anchors,
      now_s,
      vctx.clock_high_water_s,
      expected_target_role=Some(@pki.PkiRole::Master),
    ) {
    Ok(vm) => vm
    Err(e) => return v030_pki_err(e, json)
  }
  let svc = match v030_open_service(state_dir, meta, now_s) {
    Ok(s) => s
    Err(e) => return v030_svc_err(e, json)
  }
  defer svc.close()
  let peer = @service.os_current_peer()
  match
    v030_ensure_ca_enrolled_in_service(
      svc,
      [master_der],
      vctx,
      peer,
      "bootstrap-master-" + tenant,
      now_s,
    ) {
    Err(e) => return v030_svc_err(e, json)
    Ok(_) => ()
  }
  match
    v030_ensure_ca_enrolled_in_service(
      svc,
      [coord_ca_der, master_der],
      vctx,
      peer,
      "bootstrap-coord-" + tenant,
      now_s,
      is_coordinator=true,
    ) {
    Err(e) => return v030_svc_err(e, json)
    Ok(_) => ()
  }
  let ts_dir = v030_tenant_store_dir(state_dir)
  match @service.fs_mkdir_p(ts_dir, 0o700) {
    Err(e) => return v030_err(1, "TENANT_STORE_DIR_FAILED", e, json)
    Ok(_) => ()
  }
  let store = match @tenant_store.TenantStore::open(ts_dir, meta.instance_id_hex) {
    Ok(st) => st
    Err(e) => return v030_ts_err(e, json)
  }
  defer store.close()
  let uid = @ramdisk.geteuid()
  let master_scope = verified_master.to_contract_scope()
  let ts_caller : @tenant_store.CallerIdentity = {
    principal_uid: uid,
    scope: master_scope,
    cert_der_sha256: verified_master.leaf.der_sha256_hex,
    spki_sha256: @pki.sha256_hex(verified_master.leaf.spki_der),
    session_id: "bootstrap-" + tenant + "-" + workspace,
    launch_id: "cli-tenant-bootstrap",
  }
  let limits = v030_tenant_quotas().to_tenant_limits()
  let effective_ssd_only = ssd_only || mount.length() == 0
  let canon_mount = if effective_ssd_only {
    ""
  } else {
    match canonicalize_existing_path(mount) {
      Ok(p) => p
      Err(_) => mount
    }
  }
  let mount_slot : @tenant_store.TenantMountRegistration? = if effective_ssd_only {
    None
  } else {
    let st = match @ramdisk.stat_mount(canon_mount) {
      Ok(ms) => ms
      Err(e) => return cli_err(e, json)
    }
    let mnt_id = match lookup_expected_mount_identity(canon_mount) {
      Ok(Some((_, m))) => m
      _ => 0L
    }
    let reg_slot : @tenant_store.TenantMountRegistration = {
      tenant_id: tenant,
      mount_path: canon_mount,
      expected_dev_id: st.dev_id,
      expected_mnt_id: mnt_id,
      expected_fs_magic: st.fs_magic,
      require_noswap: false,
      require_tmpfs: st.is_tmpfs,
      registered_uid: uid,
      max_bytes: limits.max_bytes,
      max_inodes: limits.max_inodes,
    }
    match store.register_provisioned_mount(ts_caller, reg_slot, now_s) {
      Ok(registered) => Some(registered)
      Err(e) => return v030_ts_err(e, json)
    }
  }
  // Deterministic intent_id (`SOL-V030-01`, `DMT-025`): identical retries replay
  // idempotently (exit 0) while changed mount/ssd_only still fails closed with
  // exit 2 `BOOTSTRAP_ORIGIN_MISMATCH`!
  let intent_material = "cli-bs-v1|" +
    meta.instance_id_hex +
    "|" +
    tenant +
    "|" +
    workspace +
    "|" +
    (if effective_ssd_only { "ssd" } else { "mount:" + canon_mount })
  let intent_hash = @pki.sha256_hex(@utf8.encode(intent_material[:]))
  let intent_id = "cli-bs-" + intent_hash[:24].to_owned()
  let req : @tenant_store.BootstrapRequest = {
    intent_id,
    tenant_id: tenant,
    workspace_id: workspace,
    registered_uid: uid,
    initial_holder_id: "coord-" + tenant,
    initial_holder_spki_sha256: coord_h.spki_sha256_hex,
    tenant_limits: limits,
    mount_slot,
    ssd_only: effective_ssd_only,
    origin_dir: None,
    now_utc_s: now_s,
  }
  let res = match store.bootstrap_tenant_workspace(ts_caller, req) {
    Ok(r) => r
    Err(e) => return v030_ts_err(e, json)
  }
  match @service.fs_mkdir_p(v030_ws_pki_dir(state_dir, tenant, workspace), 0o700) {
    Err(e) => return v030_err(1, "WS_PKI_DIR_FAILED", e, json)
    Ok(_) => ()
  }
  match
    @service.fs_atomic_write(
      v030_ws_genesis_path(state_dir, tenant, workspace),
      @utf8.encode(res.durable_anchor_head_hash[:]),
      0o600,
    ) {
    Err(e) => return v030_err(1, "GENESIS_WRITE_FAILED", e, json)
    Ok(_) => ()
  }
  if json {
    cli_ok(
      @ramdisk.json_kv_obj([
        ("ok", "true"),
        ("command", @ramdisk.json_quote("tenant bootstrap")),
        ("state_dir", @ramdisk.json_quote(state_dir)),
        ("instance_id", @ramdisk.json_quote(meta.instance_id_hex)),
        ("tenant", @ramdisk.json_quote(tenant)),
        ("workspace", @ramdisk.json_quote(workspace)),
        ("intent_id", @ramdisk.json_quote(intent_id)),
        ("idempotent_replay", bool_json(res.idempotent_replay)),
        ("ssd_only", bool_json(effective_ssd_only)),
        ("mount", opt_str_json(res.mount_path)),
        ("chain_verified", "true"),
        (
          "coordinator_ca_fingerprint",
          @ramdisk.json_quote(verified_coord.leaf.der_sha256_hex),
        ),
        ("holder_epoch", res.holder_epoch.to_string()),
        ("genesis_anchor_hash", @ramdisk.json_quote(res.durable_anchor_head_hash)),
        ("receipt_id", @ramdisk.json_quote(res.receipt_id)),
        ("stage_status", @ramdisk.json_quote(res.stage_status.label())),
      ]),
    )
  } else {
    cli_ok(
      "Bootstrapped tenant workspace:\n" +
      "  tenant: " + tenant + "\n" +
      "  workspace: " + workspace + "\n" +
      "  ssd_only: " + bool_json(effective_ssd_only) + "\n" +
      "  idempotent_replay: " + bool_json(res.idempotent_replay) + "\n" +
      "  coordinator_ca: " + verified_coord.leaf.der_sha256_hex + "\n" +
      "  genesis_anchor: " + res.durable_anchor_head_hash,
    )
  }
}

// ============================================================================
// 4. `dreamscape enroll`
// ============================================================================

///|
fn handle_enroll(
  state_dir : String,
  tenant : String,
  workspace : String,
  session_label : String,
  role : String,
  vault_cmd : String,
  json : Bool,
) -> CliOutput {
  if !@pki.is_valid_tenant_label(tenant) {
    return v030_err(2, "INVALID_TENANT_ID", "invalid --tenant label", json)
  }
  if role != "reader" && role != "writer" {
    return v030_err(
      2,
      "INVALID_ROLE",
      "--role must be 'reader' or 'writer'",
      json,
    )
  }
  let pki_dir = v030_pki_dir(state_dir)
  let lock_fd = match
    @pki.TrustStore::acquire_dir_lock_blocking(pki_dir, V030_DIR_LOCK_TIMEOUT_MS) {
    Ok(fd) => fd
    Err(e) => return v030_pki_err(e, json)
  }
  defer @pki.TrustStore::release_dir_lock(lock_fd)

  let meta = match v030_load_cli_meta(state_dir) {
    Ok(m) => m
    Err(e) => return v030_err(1, "CA_NOT_INITIALIZED", e, json)
  }
  let trust_store = match @pki.TrustStore::load_from_dir(pki_dir) {
    Ok(ts) => ts
    Err(e) => return v030_pki_err(e, json)
  }
  let pinned_policy = match v030_verify_meta_against_trust_store(trust_store, meta) {
    Ok(p) => p
    Err(e) => return v030_pki_err(e, json)
  }
  let vctx = match trust_store.to_verifier_context() {
    Ok(v) => v
    Err(e) => return v030_pki_err(e, json)
  }
  // Fail closed if persisted enrollment_registry.cbor is missing or corrupt (`RB-09`).
  let registry = match @pki.EnrollmentRegistry::load_from_dir(pki_dir) {
    Ok(r) => r
    Err(e) => return v030_pki_err(e, json)
  }
  let master_der = match v030_load_master_der(state_dir) {
    Ok(b) => b
    Err(e) => return v030_pki_err(e, json)
  }
  let vault = match
    v030_open_vault(
      state_dir,
      pinned_policy.owner_principal,
      vault_cmd,
      false,
      false,
    ) {
    Ok(v) => v
    Err(e) => return v030_pki_err(e, json)
  }
  let now_s = v030_now_utc_s()
  let (coord_ca_der, coord_h) = match
    v030_load_or_mint_coordinator_ca(
      state_dir,
      tenant,
      pinned_policy.owner_principal,
      meta,
      vault,
      master_der,
      now_s,
    ) {
    Ok(v) => v
    Err(e) => return v030_pki_err(e, json)
  }
  let inst_bytes = match @pki.hex_to_bytes(meta.instance_id_hex) {
    Ok(b) => b
    Err(e) => return v030_pki_err(e, json)
  }
  let session_seed = match @pki.pki_os_getrandom(32) {
    Ok(b) => b
    Err(e) => return v030_pki_err(e, json)
  }
  let session_pk = match @pki.ed25519_public_key_from_seed(session_seed) {
    Ok(pk) => pk
    Err(e) => return v030_pki_err(e, json)
  }
  let session_spki_der = match @pki.build_ed25519_spki_der(session_pk) {
    Ok(b) => b
    Err(e) => return v030_pki_err(e, json)
  }
  let session_id = match @pki.pki_os_getrandom(16) {
    Ok(b) => b
    Err(e) => return v030_pki_err(e, json)
  }
  let serial = match v030_random_positive_serial16() {
    Ok(b) => b
    Err(e) => return v030_pki_err(e, json)
  }
  let ticket_id = match @pki.pki_os_getrandom(32) {
    Ok(b) => b
    Err(e) => return v030_pki_err(e, json)
  }
  let challenge = match @pki.pki_os_getrandom(32) {
    Ok(b) => b
    Err(e) => return v030_pki_err(e, json)
  }
  let requested_scope = match
    v030_build_session_cap(inst_bytes, tenant, workspace, session_id, role) {
    Ok(c) => c
    Err(e) => return v030_pki_err(e, json)
  }
  let scope_cbor = match @pki.encode_cap_payload_cbor(requested_scope) {
    Ok(b) => b
    Err(e) => return v030_pki_err(e, json)
  }
  let peer_principal = "uid:" +
    @pki.pki_os_geteuid().to_string() +
    ":session:" +
    session_label
  let launch_id = "cli-enroll-" +
    tenant +
    "-" +
    workspace +
    "-" +
    session_label +
    "-" +
    @pki.bytes_to_hex(session_id)
  let ticket : @pki.LaunchTicket = {
    ticket_id,
    instance_id: inst_bytes,
    launch_id,
    peer_principal,
    tenant_id: tenant,
    enrollment_challenge: challenge,
    approved_template: requested_scope,
    expires_utc_s: now_s + 300L,
    consumed: false,
  }
  match registry.register_ticket(ticket) {
    Err(e) => return v030_pki_err(e, json)
    Ok(_) => ()
  }
  let enroll_body : @pki.EnrollmentBody = {
    instance_id: inst_bytes,
    ticket_id,
    enrollment_challenge: challenge,
    candidate_spki_der: session_spki_der,
    requested_scope_sha256: @pki.sha256(scope_cbor),
    expires_utc_s: now_s + 300L,
  }
  let enroll_sig = match
    @pki.sign_enrollment_proof_with_seed(session_seed, enroll_body) {
    Ok(s) => s
    Err(e) => return v030_pki_err(e, json)
  }
  let svc = match v030_open_service(state_dir, meta, now_s) {
    Ok(s) => s
    Err(e) => return v030_svc_err(e, json)
  }
  defer svc.close()
  let peer = @service.os_current_peer()
  match
    v030_ensure_ca_enrolled_in_service(
      svc,
      [master_der],
      vctx,
      peer,
      "enroll-master",
      now_s,
    ) {
    Err(e) => return v030_svc_err(e, json)
    Ok(_) => ()
  }
  match
    v030_ensure_ca_enrolled_in_service(
      svc,
      [coord_ca_der, master_der],
      vctx,
      peer,
      "enroll-coord-" + tenant,
      now_s,
      is_coordinator=true,
    ) {
    Err(e) => return v030_svc_err(e, json)
    Ok(_) => ()
  }
  let existing_ws = svc.load_workspace(tenant, workspace)
  let holder_epoch = match existing_ws {
    Some(w) => w.holder_epoch
    None => 0L
  }
  let coord_id = "coord-" + tenant
  vault.authorize_coordinator(coord_id)
  let coord_caller = @pki.CallerIdentity::CoordinatorHolder(coord_id)
  let (leaf_der, rec) = match
    registry.enroll_session(
      coord_caller,
      vault,
      coord_h,
      @pki.SignerPurpose::CoordinatorIssueSeat,
      [coord_ca_der, master_der],
      vctx,
      peer_principal,
      enroll_body,
      enroll_sig,
      requested_scope,
      serial,
      now_s,
      900L,
      holder_epoch~,
    ) {
    Ok(res) => res
    Err(e) => return v030_pki_err(e, json)
  }
  match registry.save_to_dir(pki_dir) {
    Err(e) => return v030_pki_err(e, json)
    Ok(_) => ()
  }
  let enrolled = match
    svc.enroll_verified_cert_chain(
      [leaf_der, coord_ca_der, master_der],
      vctx,
      peer,
      launch_id,
      now_s,
    ) {
    Ok(e) => e
    Err(d) => return v030_svc_err(d, json)
  }
  let mut workspace_registered_as_holder = false
  if role == "writer" && existing_ws is None {
    let genesis_path = v030_ws_genesis_path(state_dir, tenant, workspace)
    let k15_head_hex = if @service.fs_exists(genesis_path) {
      match @service.fs_read_file(genesis_path, 256) {
        Ok(b) =>
          match @service.utf8_to_str(b) {
            Ok(s) => {
              let trimmed = trim_ascii_whitespace(s)
              if @pki.is_exact_lower_hex(trimmed, 64) {
                trimmed
              } else {
                @pki.sha256_hex(
                  @utf8.encode(("k15-genesis:" + tenant + ":" + workspace)[:]),
                )
              }
            }
            Err(_) =>
              @pki.sha256_hex(
                @utf8.encode(("k15-genesis:" + tenant + ":" + workspace)[:]),
              )
          }
        Err(_) =>
          @pki.sha256_hex(
            @utf8.encode(("k15-genesis:" + tenant + ":" + workspace)[:]),
          )
      }
    } else {
      @pki.sha256_hex(
        @utf8.encode(("k15-genesis:" + tenant + ":" + workspace)[:]),
      )
    }
    let zero_hex64 = @pki.sha256_hex(@utf8.encode("dreamscape:init"[:]))
    match
      svc.register_workspace({
        tenant_id: tenant,
        workspace_id: workspace,
        active_holder_id: session_label,
        holder_epoch: 0L,
        k15_head_sha256_hex: k15_head_hex,
        active_writer_cert_hex: enrolled.cert_sha256_hex,
        active_writer_spki_hex: enrolled.spki_sha256_hex,
        signing_delegation_active: false,
        generation: 1L,
        target_revision_hex: zero_hex64,
        live_plan_hex: zero_hex64,
        used_bytes: 0L,
        used_inodes: 0L,
        effect_count: 0L,
      }) {
      Ok(_) => workspace_registered_as_holder = true
      Err(d) => return v030_svc_err(d, json)
    }
  }
  match
    @service.fs_mkdir_p(
      v030_sessions_pki_dir(state_dir, tenant, workspace),
      0o700,
    ) {
    Err(e) => return v030_err(1, "SESSION_DIR_FAILED", e, json)
    Ok(_) => ()
  }
  match
    @service.fs_mkdir_p(
      @ramdisk.path_join(v030_vault_signer_dir(state_dir), "sessions"),
      0o700,
    ) {
    Err(e) => return v030_err(1, "SESSION_SIGNER_DIR_FAILED", e, json)
    Ok(_) => ()
  }
  match
    @service.fs_atomic_write(
      v030_session_der_path(state_dir, tenant, workspace, session_label),
      leaf_der,
      0o600,
    ) {
    Err(e) => return v030_err(1, "SESSION_DER_WRITE_FAILED", e, json)
    Ok(_) => ()
  }
  match
    v030_write_kv_file(
      v030_session_meta_path(state_dir, tenant, workspace, session_label),
      [
        ("session_label", session_label),
        ("role", role),
        ("session_id_hex", rec.session_id_hex),
        ("cert_sha256_hex", rec.cert_sha256_hex),
        ("spki_sha256_hex", enrolled.spki_sha256_hex),
        ("launch_id", launch_id),
        ("peer_principal", peer_principal),
        ("holder_epoch", rec.holder_epoch.to_string()),
      ],
    ) {
    Err(e) => return v030_err(1, "SESSION_META_WRITE_FAILED", e, json)
    Ok(_) => ()
  }
  match
    @service.fs_atomic_write(
      v030_session_seed_path(state_dir, tenant, workspace, session_label),
      session_seed,
      0o600,
    ) {
    Err(e) => return v030_err(1, "SESSION_SEED_WRITE_FAILED", e, json)
    Ok(_) => ()
  }
  if json {
    cli_ok(
      @ramdisk.json_kv_obj([
        ("ok", "true"),
        ("command", @ramdisk.json_quote("enroll")),
        ("tenant", @ramdisk.json_quote(tenant)),
        ("workspace", @ramdisk.json_quote(workspace)),
        ("session", @ramdisk.json_quote(session_label)),
        ("role", @ramdisk.json_quote(role)),
        ("session_id", @ramdisk.json_quote(rec.session_id_hex)),
        ("cert_sha256", @ramdisk.json_quote(rec.cert_sha256_hex)),
        ("spki_sha256", @ramdisk.json_quote(enrolled.spki_sha256_hex)),
        ("holder_epoch", rec.holder_epoch.to_string()),
        ("service_enrolled", "true"),
        (
          "workspace_registered_as_holder",
          bool_json(workspace_registered_as_holder),
        ),
      ]),
    )
  } else {
    cli_ok(
      "Enrolled Dreamscape session leaf:\n" +
      "  tenant: " + tenant + "\n" +
      "  workspace: " + workspace + "\n" +
      "  session: " + session_label + " (" + role + ")\n" +
      "  cert_sha256: " + rec.cert_sha256_hex + "\n" +
      "  holder_epoch: " + rec.holder_epoch.to_string(),
    )
  }
}

// ============================================================================
// 5. `dreamscape seat issue-batch`
// ============================================================================

///|
fn handle_seat_issue_batch(
  state_dir : String,
  tenant : String,
  workspace : String,
  seats : Int,
  vault_cmd : String,
  json : Bool,
) -> CliOutput {
  if !@pki.is_valid_tenant_label(tenant) {
    return v030_err(2, "INVALID_TENANT_ID", "invalid --tenant label", json)
  }
  if seats <= 0 || seats > 64 {
    return v030_err(2, "INVALID_SEAT_COUNT", "--seats must be in 1..64", json)
  }
  let pki_dir = v030_pki_dir(state_dir)
  let lock_fd = match
    @pki.TrustStore::acquire_dir_lock_blocking(pki_dir, V030_DIR_LOCK_TIMEOUT_MS) {
    Ok(fd) => fd
    Err(e) => return v030_pki_err(e, json)
  }
  defer @pki.TrustStore::release_dir_lock(lock_fd)

  let meta = match v030_load_cli_meta(state_dir) {
    Ok(m) => m
    Err(e) => return v030_err(1, "CA_NOT_INITIALIZED", e, json)
  }
  let trust_store = match @pki.TrustStore::load_from_dir(pki_dir) {
    Ok(ts) => ts
    Err(e) => return v030_pki_err(e, json)
  }
  let pinned_policy = match v030_verify_meta_against_trust_store(trust_store, meta) {
    Ok(p) => p
    Err(e) => return v030_pki_err(e, json)
  }
  let vctx = match trust_store.to_verifier_context() {
    Ok(v) => v
    Err(e) => return v030_pki_err(e, json)
  }
  let registry = match @pki.EnrollmentRegistry::load_from_dir(pki_dir) {
    Ok(r) => r
    Err(e) => return v030_pki_err(e, json)
  }
  let master_der = match v030_load_master_der(state_dir) {
    Ok(b) => b
    Err(e) => return v030_pki_err(e, json)
  }
  let vault = match
    v030_open_vault(
      state_dir,
      pinned_policy.owner_principal,
      vault_cmd,
      false,
      false,
    ) {
    Ok(v) => v
    Err(e) => return v030_pki_err(e, json)
  }
  let now_s = v030_now_utc_s()
  let (coord_ca_der, coord_h) = match
    v030_load_or_mint_coordinator_ca(
      state_dir,
      tenant,
      pinned_policy.owner_principal,
      meta,
      vault,
      master_der,
      now_s,
    ) {
    Ok(v) => v
    Err(e) => return v030_pki_err(e, json)
  }
  let inst_bytes = match @pki.hex_to_bytes(meta.instance_id_hex) {
    Ok(b) => b
    Err(e) => return v030_pki_err(e, json)
  }
  let svc = match v030_open_service(state_dir, meta, now_s) {
    Ok(s) => s
    Err(e) => return v030_svc_err(e, json)
  }
  defer svc.close()
  let peer = @service.os_current_peer()
  match
    v030_ensure_ca_enrolled_in_service(
      svc,
      [master_der],
      vctx,
      peer,
      "seat-batch-master",
      now_s,
    ) {
    Err(e) => return v030_svc_err(e, json)
    Ok(_) => ()
  }
  match
    v030_ensure_ca_enrolled_in_service(
      svc,
      [coord_ca_der, master_der],
      vctx,
      peer,
      "seat-batch-coord-" + tenant,
      now_s,
      is_coordinator=true,
    ) {
    Err(e) => return v030_svc_err(e, json)
    Ok(_) => ()
  }
  let (holder_id, holder_epoch) = match svc.load_workspace(tenant, workspace) {
    Some(w) => (w.active_holder_id, w.holder_epoch)
    None => ("coord-" + tenant, 0L)
  }
  vault.authorize_coordinator(holder_id)
  let batch_nonce = match @pki.pki_os_getrandom(8) {
    Ok(b) => @pki.bytes_to_hex(b)
    Err(e) => return v030_pki_err(e, json)
  }
  let launch_id = "seat-batch-" + tenant + "-" + workspace + "-" + batch_nonce
  let seat_quotas = v030_seat_quotas()
  let shared_recall = @utf8.encode(
    ("{\"tenant\":\"" + tenant + "\",\"workspace\":\"" + workspace + "\"}")[:],
  )
  let seat_inputs : Array[@pki.SeatLaunchInput] = []
  for i = 0; i < seats; i = i + 1 {
    let seat_id = "M" + (i + 1).to_string()
    let s_seed = match @pki.pki_os_getrandom(32) {
      Ok(b) => b
      Err(e) => return v030_pki_err(e, json)
    }
    let s_pk = match @pki.ed25519_public_key_from_seed(s_seed) {
      Ok(pk) => pk
      Err(e) => return v030_pki_err(e, json)
    }
    let sid = match @pki.pki_os_getrandom(16) {
      Ok(b) => b
      Err(e) => return v030_pki_err(e, json)
    }
    let ser = match v030_random_positive_serial16() {
      Ok(b) => b
      Err(e) => return v030_pki_err(e, json)
    }
    let tid = match @pki.pki_os_getrandom(32) {
      Ok(b) => b
      Err(e) => return v030_pki_err(e, json)
    }
    let chal = match @pki.pki_os_getrandom(32) {
      Ok(b) => b
      Err(e) => return v030_pki_err(e, json)
    }
    let seat_cap = match
      @pki.build_pfm_reader_seat_cap(
        inst_bytes,
        tenant,
        Some(workspace),
        sid,
        seat_quotas,
      ) {
      Ok(c) => c
      Err(e) => return v030_pki_err(e, json)
    }
    let spki_der = match @pki.build_ed25519_spki_der(s_pk) {
      Ok(b) => b
      Err(e) => return v030_pki_err(e, json)
    }
    let scope_cbor = match @pki.encode_cap_payload_cbor(seat_cap) {
      Ok(b) => b
      Err(e) => return v030_pki_err(e, json)
    }
    let eb : @pki.EnrollmentBody = {
      instance_id: inst_bytes,
      ticket_id: tid,
      enrollment_challenge: chal,
      candidate_spki_der: spki_der,
      requested_scope_sha256: @pki.sha256(scope_cbor),
      expires_utc_s: now_s + 60L,
    }
    let sig = match @pki.sign_enrollment_proof_with_seed(s_seed, eb) {
      Ok(s) => s
      Err(e) => return v030_pki_err(e, json)
    }
    seat_inputs.push({
      seat_id,
      peer_principal: "uid:" +
      @pki.pki_os_geteuid().to_string() +
      ":seat-" +
      seat_id,
      session_id: sid,
      serial: ser,
      ticket_id: tid,
      enrollment_challenge: chal,
      candidate_public_key: s_pk,
      enrollment_signature: sig,
      initial_recall_payload: shared_recall,
    })
  }
  let coord_ctx : @pki.CoordinatorCaContext = {
    tenant_id: tenant,
    workspace_id: Some(workspace),
    coordinator_chain_ders: [coord_ca_der, master_der],
    coordinator_handle: coord_h,
    live_holder_id: holder_id,
    live_holder_epoch: holder_epoch,
    launch_id,
  }
  let master_before = vault.sign_count_for_role(@pki.KeyRole::Master)
  let coord_before = vault.sign_count_for_role(@pki.KeyRole::Coordinator)
  let bundles = match
    @pki.issue_coordinator_seat_batch(
      coord_ctx,
      registry,
      vault,
      vctx,
      holder_id,
      holder_epoch,
      seat_quotas,
      seat_inputs,
      now_s,
      900L,
    ) {
    Ok(bs) => bs
    Err(e) => return v030_pki_err(e, json)
  }
  let master_signs = vault.sign_count_for_role(@pki.KeyRole::Master) -
    master_before
  let coord_signs = vault.sign_count_for_role(@pki.KeyRole::Coordinator) -
    coord_before
  match registry.save_to_dir(pki_dir) {
    Err(e) => return v030_pki_err(e, json)
    Ok(_) => ()
  }
  let seat_json_items : Array[String] = []
  for b in bundles {
    match
      svc.enroll_verified_cert_chain(
        [b.cert_der, coord_ca_der, master_der],
        vctx,
        peer,
        launch_id + ":" + b.seat_id,
        now_s,
      ) {
      Ok(_) => ()
      Err(d) => return v030_svc_err(d, json)
    }
    seat_json_items.push(
      @ramdisk.json_kv_obj([
        ("seat_id", @ramdisk.json_quote(b.seat_id)),
        ("session_id", @ramdisk.json_quote(b.session_id_hex)),
        ("cert_sha256", @ramdisk.json_quote(b.cert_sha256_hex)),
        ("delivery_digest", @ramdisk.json_quote(b.delivery_digest_hex)),
        ("recall_exit_code", b.recall_exit_code.to_string()),
      ]),
    )
  }
  if json {
    cli_ok(
      @ramdisk.json_kv_obj([
        ("ok", "true"),
        ("command", @ramdisk.json_quote("seat issue-batch")),
        ("tenant", @ramdisk.json_quote(tenant)),
        ("workspace", @ramdisk.json_quote(workspace)),
        ("seats_issued", bundles.length().to_string()),
        ("master_sign_calls", master_signs.to_string()),
        ("coordinator_sign_calls", coord_signs.to_string()),
        ("holder_id", @ramdisk.json_quote(holder_id)),
        ("holder_epoch", holder_epoch.to_string()),
        ("seats", json_raw_array(seat_json_items)),
      ]),
    )
  } else {
    cli_ok(
      "Issued Coordinator CA seat batch:\n" +
      "  tenant: " + tenant + "\n" +
      "  workspace: " + workspace + "\n" +
      "  seats_issued: " + bundles.length().to_string() + "\n" +
      "  master_sign_calls: " + master_signs.to_string() + "\n" +
      "  coordinator_sign_calls: " + coord_signs.to_string(),
    )
  }
}

// ============================================================================
// 6. `dreamscape renew`
// ============================================================================

///|
fn handle_renew(
  state_dir : String,
  tenant : String,
  workspace : String,
  session_label : String,
  vault_cmd : String,
  json : Bool,
) -> CliOutput {
  if !@pki.is_valid_tenant_label(tenant) {
    return v030_err(2, "INVALID_TENANT_ID", "invalid --tenant label", json)
  }
  let pki_dir = v030_pki_dir(state_dir)
  let lock_fd = match
    @pki.TrustStore::acquire_dir_lock_blocking(pki_dir, V030_DIR_LOCK_TIMEOUT_MS) {
    Ok(fd) => fd
    Err(e) => return v030_pki_err(e, json)
  }
  defer @pki.TrustStore::release_dir_lock(lock_fd)

  let meta = match v030_load_cli_meta(state_dir) {
    Ok(m) => m
    Err(e) => return v030_err(1, "CA_NOT_INITIALIZED", e, json)
  }
  let trust_store = match @pki.TrustStore::load_from_dir(pki_dir) {
    Ok(ts) => ts
    Err(e) => return v030_pki_err(e, json)
  }
  let pinned_policy = match v030_verify_meta_against_trust_store(trust_store, meta) {
    Ok(p) => p
    Err(e) => return v030_pki_err(e, json)
  }
  let sess_kv = match
    v030_parse_kv_file(
      v030_session_meta_path(state_dir, tenant, workspace, session_label),
    ) {
    Ok(m) => m
    Err(e) =>
      return v030_err(
        2,
        "SESSION_NOT_FOUND",
        "enrolled session '" + session_label + "' not found: " + e,
        json,
      )
  }
  let prior_cert_hex = match sess_kv.get("cert_sha256_hex") {
    Some(s) if @pki.is_exact_lower_hex(s, 64) => s
    _ =>
      return v030_err(1, "CORRUPT_SESSION_META", "missing cert_sha256_hex", json)
  }
  let session_id_hex = match sess_kv.get("session_id_hex") {
    Some(s) if @pki.is_exact_lower_hex(s, 32) => s
    _ =>
      return v030_err(1, "CORRUPT_SESSION_META", "missing session_id_hex", json)
  }
  let peer_principal = match sess_kv.get("peer_principal") {
    Some(s) if s.length() > 0 => s
    _ =>
      return v030_err(1, "CORRUPT_SESSION_META", "missing peer_principal", json)
  }
  let role = match sess_kv.get("role") {
    Some(s) if s == "reader" || s == "writer" => s
    _ => "reader"
  }
  let launch_id = match sess_kv.get("launch_id") {
    Some(s) if s.length() > 0 => s
    _ => "cli-renew-" + session_label
  }
  let vctx = match trust_store.to_verifier_context() {
    Ok(v) => v
    Err(e) => return v030_pki_err(e, json)
  }
  let registry = match @pki.EnrollmentRegistry::load_from_dir(pki_dir) {
    Ok(r) => r
    Err(e) => return v030_pki_err(e, json)
  }
  let master_der = match v030_load_master_der(state_dir) {
    Ok(b) => b
    Err(e) => return v030_pki_err(e, json)
  }
  let vault = match
    v030_open_vault(
      state_dir,
      pinned_policy.owner_principal,
      vault_cmd,
      false,
      false,
    ) {
    Ok(v) => v
    Err(e) => return v030_pki_err(e, json)
  }
  let now_s = v030_now_utc_s()
  let (coord_ca_der, coord_h) = match
    v030_load_or_mint_coordinator_ca(
      state_dir,
      tenant,
      pinned_policy.owner_principal,
      meta,
      vault,
      master_der,
      now_s,
    ) {
    Ok(v) => v
    Err(e) => return v030_pki_err(e, json)
  }
  let inst_bytes = match @pki.hex_to_bytes(meta.instance_id_hex) {
    Ok(b) => b
    Err(e) => return v030_pki_err(e, json)
  }
  let sid_bytes = match @pki.hex_to_bytes(session_id_hex) {
    Ok(b) => b
    Err(e) => return v030_pki_err(e, json)
  }
  let prior_cert_bytes = match @pki.hex_to_bytes(prior_cert_hex) {
    Ok(b) => b
    Err(e) => return v030_pki_err(e, json)
  }
  let fresh_seed = match @pki.pki_os_getrandom(32) {
    Ok(b) => b
    Err(e) => return v030_pki_err(e, json)
  }
  let fresh_pk = match @pki.ed25519_public_key_from_seed(fresh_seed) {
    Ok(pk) => pk
    Err(e) => return v030_pki_err(e, json)
  }
  let fresh_spki_der = match @pki.build_ed25519_spki_der(fresh_pk) {
    Ok(b) => b
    Err(e) => return v030_pki_err(e, json)
  }
  let renewed_scope = match
    v030_build_session_cap(inst_bytes, tenant, workspace, sid_bytes, role) {
    Ok(c) => c
    Err(e) => return v030_pki_err(e, json)
  }
  let renewed_scope_cbor = match @pki.encode_cap_payload_cbor(renewed_scope) {
    Ok(b) => b
    Err(e) => return v030_pki_err(e, json)
  }
  let renewal_body : @pki.RenewalBody = {
    instance_id: inst_bytes,
    prev_cert_sha256: prior_cert_bytes,
    new_spki_der: fresh_spki_der,
    requested_scope_sha256: @pki.sha256(renewed_scope_cbor),
    expires_utc_s: now_s + 300L,
  }
  let renewal_sig = match
    @pki.sign_renewal_proof_with_seed(fresh_seed, renewal_body) {
    Ok(s) => s
    Err(e) => return v030_pki_err(e, json)
  }
  let new_serial = match v030_random_positive_serial16() {
    Ok(s) => s
    Err(e) => return v030_pki_err(e, json)
  }
  let coord_id = "coord-" + tenant
  vault.authorize_coordinator(coord_id)
  let coord_caller = @pki.CallerIdentity::CoordinatorHolder(coord_id)
  let (new_leaf_der, new_rec) = match
    registry.renew_session(
      coord_caller,
      vault,
      coord_h,
      @pki.SignerPurpose::CoordinatorIssueSeat,
      [coord_ca_der, master_der],
      vctx,
      prior_cert_hex,
      peer_principal,
      renewal_body,
      renewal_sig,
      new_serial,
      renewed_scope,
      now_s,
      900L,
    ) {
    Ok(res) => res
    Err(e) => return v030_pki_err(e, json)
  }
  let prior_still_active = registry.has_active_issuance(prior_cert_hex)
  let new_is_active = registry.has_active_issuance(new_rec.cert_sha256_hex)
  match registry.save_to_dir(pki_dir) {
    Err(e) => return v030_pki_err(e, json)
    Ok(_) => ()
  }
  let svc = match v030_open_service(state_dir, meta, now_s) {
    Ok(s) => s
    Err(e) => return v030_svc_err(e, json)
  }
  defer svc.close()
  let peer = @service.os_current_peer()
  let enrolled = match
    svc.enroll_verified_cert_chain(
      [new_leaf_der, coord_ca_der, master_der],
      vctx,
      peer,
      launch_id,
      now_s,
    ) {
    Ok(e) => e
    Err(d) => return v030_svc_err(d, json)
  }
  match
    @service.fs_atomic_write(
      v030_session_der_path(state_dir, tenant, workspace, session_label),
      new_leaf_der,
      0o600,
    ) {
    Err(e) => return v030_err(1, "SESSION_DER_WRITE_FAILED", e, json)
    Ok(_) => ()
  }
  match
    v030_write_kv_file(
      v030_session_meta_path(state_dir, tenant, workspace, session_label),
      [
        ("session_label", session_label),
        ("role", role),
        ("session_id_hex", new_rec.session_id_hex),
        ("cert_sha256_hex", new_rec.cert_sha256_hex),
        ("spki_sha256_hex", enrolled.spki_sha256_hex),
        ("launch_id", launch_id),
        ("peer_principal", peer_principal),
        ("holder_epoch", new_rec.holder_epoch.to_string()),
      ],
    ) {
    Err(e) => return v030_err(1, "SESSION_META_WRITE_FAILED", e, json)
    Ok(_) => ()
  }
  match
    @service.fs_atomic_write(
      v030_session_seed_path(state_dir, tenant, workspace, session_label),
      fresh_seed,
      0o600,
    ) {
    Err(e) => return v030_err(1, "SESSION_SEED_WRITE_FAILED", e, json)
    Ok(_) => ()
  }
  if json {
    cli_ok(
      @ramdisk.json_kv_obj([
        ("ok", "true"),
        ("command", @ramdisk.json_quote("renew")),
        ("tenant", @ramdisk.json_quote(tenant)),
        ("workspace", @ramdisk.json_quote(workspace)),
        ("session", @ramdisk.json_quote(session_label)),
        ("prior_cert_sha256", @ramdisk.json_quote(prior_cert_hex)),
        ("new_cert_sha256", @ramdisk.json_quote(new_rec.cert_sha256_hex)),
        ("new_spki_sha256", @ramdisk.json_quote(enrolled.spki_sha256_hex)),
        ("prior_active", bool_json(prior_still_active)),
        ("new_active", bool_json(new_is_active)),
      ]),
    )
  } else {
    cli_ok(
      "Renewed Dreamscape session leaf:\n" +
      "  session: " + session_label + "\n" +
      "  prior_cert_sha256: " + prior_cert_hex + " (active=" + bool_json(prior_still_active) + ")\n" +
      "  new_cert_sha256: " + new_rec.cert_sha256_hex + " (active=" + bool_json(new_is_active) + ")",
    )
  }
}

// ============================================================================
// 7. `dreamscape transfer` (`epoch N -> N+1` certified holder transfer)
// ============================================================================

///|
fn handle_transfer(
  state_dir : String,
  tenant : String,
  workspace : String,
  from_session : String,
  to_session : String,
  vault_cmd : String,
  json : Bool,
) -> CliOutput {
  ignore(vault_cmd)
  if !@pki.is_valid_tenant_label(tenant) {
    return v030_err(2, "INVALID_TENANT_ID", "invalid --tenant label", json)
  }
  if from_session == to_session {
    return v030_err(
      2,
      "SAME_HOLDER",
      "--from and --to sessions must be distinct",
      json,
    )
  }
  let pki_dir = v030_pki_dir(state_dir)
  let lock_fd = match
    @pki.TrustStore::acquire_dir_lock_blocking(pki_dir, V030_DIR_LOCK_TIMEOUT_MS) {
    Ok(fd) => fd
    Err(e) => return v030_pki_err(e, json)
  }
  defer @pki.TrustStore::release_dir_lock(lock_fd)

  let meta = match v030_load_cli_meta(state_dir) {
    Ok(m) => m
    Err(e) => return v030_err(1, "CA_NOT_INITIALIZED", e, json)
  }
  let trust_store = match @pki.TrustStore::load_from_dir(pki_dir) {
    Ok(ts) => ts
    Err(e) => return v030_pki_err(e, json)
  }
  match v030_verify_meta_against_trust_store(trust_store, meta) {
    Ok(_) => ()
    Err(e) => return v030_pki_err(e, json)
  }
  // Fail closed if persisted enrollment_registry.cbor is missing or corrupt (`RB-09`).
  match @pki.EnrollmentRegistry::load_from_dir(pki_dir) {
    Ok(_) => ()
    Err(e) => return v030_pki_err(e, json)
  }
  let from_kv = match
    v030_parse_kv_file(
      v030_session_meta_path(state_dir, tenant, workspace, from_session),
    ) {
    Ok(m) => m
    Err(e) =>
      return v030_err(
        2,
        "OUTGOING_SESSION_NOT_FOUND",
        "outgoing session '" + from_session + "' not found: " + e,
        json,
      )
  }
  let to_kv = match
    v030_parse_kv_file(
      v030_session_meta_path(state_dir, tenant, workspace, to_session),
    ) {
    Ok(m) => m
    Err(e) =>
      return v030_err(
        2,
        "INCOMING_SESSION_NOT_FOUND",
        "incoming session '" + to_session + "' not found: " + e,
        json,
      )
  }
  let from_cert_hex = match from_kv.get("cert_sha256_hex") {
    Some(s) if @pki.is_exact_lower_hex(s, 64) => s
    _ =>
      return v030_err(
        1,
        "CORRUPT_OUTGOING_META",
        "invalid outgoing cert_sha256_hex",
        json,
      )
  }
  let to_cert_hex = match to_kv.get("cert_sha256_hex") {
    Some(s) if @pki.is_exact_lower_hex(s, 64) => s
    _ =>
      return v030_err(
        1,
        "CORRUPT_INCOMING_META",
        "invalid incoming cert_sha256_hex",
        json,
      )
  }
  let to_spki_hex = match to_kv.get("spki_sha256_hex") {
    Some(s) if @pki.is_exact_lower_hex(s, 64) => s
    _ =>
      return v030_err(
        1,
        "CORRUPT_INCOMING_META",
        "invalid incoming spki_sha256_hex",
        json,
      )
  }
  let from_seed = match
    @service.fs_read_file(
      v030_session_seed_path(state_dir, tenant, workspace, from_session),
      128,
    ) {
    Ok(b) if b.length() == 32 => b
    _ =>
      return v030_err(
        1,
        "OUTGOING_SEED_MISSING",
        "missing outgoing signer seed",
        json,
      )
  }
  let to_seed = match
    @service.fs_read_file(
      v030_session_seed_path(state_dir, tenant, workspace, to_session),
      128,
    ) {
    Ok(b) if b.length() == 32 => b
    _ =>
      return v030_err(
        1,
        "INCOMING_SEED_MISSING",
        "missing incoming signer seed",
        json,
      )
  }
  let now_s = v030_now_utc_s()
  let svc = match v030_open_service(state_dir, meta, now_s) {
    Ok(s) => s
    Err(e) => return v030_svc_err(e, json)
  }
  defer svc.close()
  let ws = match svc.load_workspace(tenant, workspace) {
    Some(w) => w
    None =>
      return v030_err(
        2,
        "WORKSPACE_NOT_REGISTERED",
        "workspace '" + tenant + "/" + workspace + "' has no active writer holder",
        json,
      )
  }
  let inst_bytes = match @pki.hex_to_bytes(meta.instance_id_hex) {
    Ok(b) => b
    Err(e) => return v030_pki_err(e, json)
  }
  let transfer_id = match @pki.pki_os_getrandom(16) {
    Ok(b) => b
    Err(e) => return v030_pki_err(e, json)
  }
  let k15_head_bytes = match @pki.hex_to_bytes(ws.k15_head_sha256_hex) {
    Ok(b) => b
    Err(e) => return v030_pki_err(e, json)
  }
  let from_cert_bytes = match @pki.hex_to_bytes(from_cert_hex) {
    Ok(b) => b
    Err(e) => return v030_pki_err(e, json)
  }
  let to_cert_bytes = match @pki.hex_to_bytes(to_cert_hex) {
    Ok(b) => b
    Err(e) => return v030_pki_err(e, json)
  }
  let to_spki_bytes = match @pki.hex_to_bytes(to_spki_hex) {
    Ok(b) => b
    Err(e) => return v030_pki_err(e, json)
  }
  let transfer_body : @service.HolderTransferBody = {
    instance_id: inst_bytes,
    tenant,
    workspace,
    transfer_id,
    expected_epoch: ws.holder_epoch,
    next_epoch: ws.holder_epoch + 1L,
    expected_k15_head_sha256: k15_head_bytes,
    outgoing_writer_cert_sha256: from_cert_bytes,
    incoming_writer_cert_sha256: to_cert_bytes,
    incoming_spki_sha256: to_spki_bytes,
    authorizing_cert_sha256: from_cert_bytes,
    expires_utc_s: now_s + 300L,
  }
  let transfer_body_bytes = match
    @service.encode_holder_transfer_body(transfer_body) {
    Ok(b) => b
    Err(d) => return v030_svc_err(d, json)
  }
  let transfer_env = match
    @service.sign_canonical_envelope(
      @service.DOMAIN_HOLDER_TRANSFER_V1,
      transfer_body_bytes,
      from_seed,
    ) {
    Ok(env) => env
    Err(d) => return v030_svc_err(d, json)
  }
  let incoming_challenge = match @pki.pki_os_getrandom(32) {
    Ok(b) => b
    Err(e) => return v030_pki_err(e, json)
  }
  let accept_body : @service.HolderAcceptBody = {
    instance_id: inst_bytes,
    transfer_body_sha256: @pki.sha256(transfer_body_bytes),
    incoming_challenge,
  }
  let accept_body_bytes = match @service.encode_holder_accept_body(accept_body) {
    Ok(b) => b
    Err(d) => return v030_svc_err(d, json)
  }
  let accept_env = match
    @service.sign_canonical_envelope(
      @service.DOMAIN_HOLDER_ACCEPT_V1,
      accept_body_bytes,
      to_seed,
    ) {
    Ok(env) => env
    Err(d) => return v030_svc_err(d, json)
  }
  let ev = match
    svc.commit_holder_transfer(
      transfer_env,
      accept_env,
      incoming_challenge,
      to_session,
      now_s,
    ) {
    Ok(e) => e
    Err(d) => return v030_svc_err(d, json)
  }
  if json {
    cli_ok(
      @ramdisk.json_kv_obj([
        ("ok", "true"),
        ("command", @ramdisk.json_quote("transfer")),
        ("tenant", @ramdisk.json_quote(tenant)),
        ("workspace", @ramdisk.json_quote(workspace)),
        ("from_holder", @ramdisk.json_quote(from_session)),
        ("to_holder", @ramdisk.json_quote(to_session)),
        ("previous_epoch", ev.from_epoch.to_string()),
        ("new_epoch", ev.to_epoch.to_string()),
        ("new_k15_head_sha256", @ramdisk.json_quote(ev.new_k15_head_hex)),
        ("incoming_writer_cert", @ramdisk.json_quote(to_cert_hex)),
      ]),
    )
  } else {
    cli_ok(
      "Committed certified holder transfer:\n" +
      "  tenant: " + tenant + "\n" +
      "  workspace: " + workspace + "\n" +
      "  holder: " + from_session + " -> " + to_session + "\n" +
      "  epoch: " + ev.from_epoch.to_string() + " -> " + ev.to_epoch.to_string() + "\n" +
      "  new_k15_head: " + ev.new_k15_head_hex,
    )
  }
}

// ============================================================================
// 8. `dreamscape migrate cutover` (serialized under OS blocking flock)
// ============================================================================

///|
fn handle_migrate_cutover(
  state_dir : String,
  owner_principal_arg : String,
  instance_id_arg : String,
  workspaces : Array[String],
  json : Bool,
) -> CliOutput {
  if !@ramdisk.is_dir(state_dir) || @ramdisk.is_symlink(state_dir) {
    return v030_err(
      2,
      "INVALID_SOURCE_STATE_DIR",
      "Source state directory must exist as a clean absolute directory path.",
      json,
    )
  }
  // Acquire the unified outer state publication & cutover lock FIRST (`RB-02`,
  // `SOL-V030-01`) so NO legacy mutator (`kg ingest`, `setup`, `context pin`, etc.)
  // can run concurrently with shadow copy + atomic marker activation!
  v030_with_state_pub_lock(state_dir, json, fn() {
    let pki_dir = v030_pki_dir(state_dir)
    let lock_fd = match
      @pki.TrustStore::acquire_dir_lock_blocking(
        pki_dir,
        V030_DIR_LOCK_TIMEOUT_MS,
      ) {
      Ok(fd) => fd
      Err(e) => return v030_pki_err(e, json)
    }
    defer @pki.TrustStore::release_dir_lock(lock_fd)

    let owner_principal = if owner_principal_arg.length() > 0 {
      owner_principal_arg
    } else {
      v030_default_owner_principal()
    }
    let instance_id_hex = if instance_id_arg.length() > 0 {
      instance_id_arg
    } else {
      match v030_load_cli_meta(state_dir) {
        Ok(m) => m.instance_id_hex
        Err(_) =>
          match @pki.pki_os_getrandom(16) {
            Ok(b) => @pki.bytes_to_hex(b)
            Err(e) => return v030_pki_err(e, json)
          }
      }
    }
    let receipt = match
      @migration.execute_filesystem_shadow_cutover(
        state_dir, instance_id_hex, owner_principal, workspaces,
      ) {
      Ok(r) => r
      Err(e) => return v030_mig_err(e, json)
    }
    if json {
      cli_ok(
        @ramdisk.json_kv_obj([
          ("ok", "true"),
          ("command", @ramdisk.json_quote("migrate cutover")),
          ("state_dir", @ramdisk.json_quote(receipt.state_dir)),
          ("instance_id", @ramdisk.json_quote(receipt.instance_id_hex)),
          ("active_mode", @ramdisk.json_quote("v0.3.0")),
          ("marker_path", @ramdisk.json_quote(receipt.marker_path)),
          ("marker_digest", @ramdisk.json_quote(receipt.marker_digest_hex)),
          (
            "source_snapshot_digest",
            @ramdisk.json_quote(receipt.source_snapshot_digest_hex),
          ),
          ("verified_files_count", receipt.verified_files_count.to_string()),
          ("workspace_count", receipt.workspaces.length().to_string()),
        ]),
      )
    } else {
      cli_ok(
        "Executed v0.2.0 -> v0.3.0 atomic filesystem cutover:\n" +
        "  state_dir: " + receipt.state_dir + "\n" +
        "  marker_path: " + receipt.marker_path + "\n" +
        "  marker_digest: " + receipt.marker_digest_hex + "\n" +
        "  verified_files: " + receipt.verified_files_count.to_string() + "\n" +
        "  workspaces: " + receipt.workspaces.length().to_string(),
      )
    }
  })
}

// ============================================================================
// 9. `dreamscape daemon serve` (real Linux `AF_UNIX` + `SO_PEERCRED` server)
// ============================================================================

///|
fn v030_is_accept_timeout_or_intr(d : @service.ServiceDenial) -> Bool {
  d.error_code == "UNIX_ACCEPT_FAILED" &&
  (
    v030_str_contains(d.redacted_message, "errno=110") ||
    v030_str_contains(d.redacted_message, "errno=4") ||
    v030_str_contains(d.redacted_message, "ACCEPT_TIMEOUT")
  )
}

///|
fn handle_daemon_serve(
  socket_path : String,
  state_dir : String,
  max_requests : Int,
  accept_timeout_ms : Int,
  io_timeout_ms : Int,
  json : Bool,
) -> CliOutput {
  let meta = match v030_load_cli_meta(state_dir) {
    Ok(m) => m
    Err(e) => return v030_err(1, "CA_NOT_INITIALIZED", e, json)
  }
  let trust_store = match @pki.TrustStore::load_from_dir(v030_pki_dir(state_dir)) {
    Ok(ts) => ts
    Err(e) => return v030_pki_err(e, json)
  }
  match v030_verify_meta_against_trust_store(trust_store, meta) {
    Ok(_) => ()
    Err(e) => return v030_pki_err(e, json)
  }
  let now_s = v030_now_utc_s()
  let svc = match v030_open_service(state_dir, meta, now_s) {
    Ok(s) => s
    Err(e) => return v030_svc_err(e, json)
  }
  defer svc.close()
  @service.fs_unlink(socket_path)
  let listen_fd = match @service.unix_listen(socket_path) {
    Ok(fd) => fd
    Err(e) => return v030_err(1, "UNIX_LISTEN_FAILED", e, json)
  }
  defer {
    @service.unix_close(listen_fd)
    @service.fs_unlink(socket_path)
  }
  let mut served = 0
  let mut rejected = 0
  let mut last_peer_uid = -1L
  let mut last_peer_pid = -1L
  let limit = max_requests
  while limit < 0 || served < limit {
    let req_now_s = v030_now_utc_s()
    let req_now_mono = cli_now_boottime_ms()
    // Pass `launch_id = ""` so DreamscapeService validates strictly against the
    // authenticated X.509 certificate's enrolled launch_id (`RB-01`).
    match
      svc.accept_and_dispatch_once(
        listen_fd,
        accept_timeout_ms,
        io_timeout_ms,
        "",
        req_now_s,
        req_now_mono,
      ) {
      Ok(peer) => {
        served = served + 1
        last_peer_uid = peer.uid
        last_peer_pid = peer.pid
      }
      Err(d) =>
        if v030_is_accept_timeout_or_intr(d) {
          // Unbounded daemon (`max_requests < 0`) stays alive on idle poll timeout;
          // bounded daemon (`max_requests >= 0`) exits cleanly on timeout (`RB-01`).
          if limit < 0 {
            continue
          } else {
            break
          }
        } else if d.error_code == "UNIX_ACCEPT_FAILED" {
          // Fatal listener fd failure (e.g. EBADF/EINVAL).
          return v030_svc_err(d, json)
        } else {
          // Client-side framing, CBOR, wire version, or auth denial:
          // `accept_and_dispatch_once` already sent any error frame and closed
          // `client_fd`; keep serving subsequent clients (`RB-01`).
          rejected = rejected + 1
          continue
        }
    }
  }
  if json {
    cli_ok(
      @ramdisk.json_kv_obj([
        ("ok", "true"),
        ("command", @ramdisk.json_quote("daemon serve")),
        ("socket", @ramdisk.json_quote(socket_path)),
        ("state_dir", @ramdisk.json_quote(state_dir)),
        ("instance_id", @ramdisk.json_quote(meta.instance_id_hex)),
        ("requests_served", served.to_string()),
        ("requests_rejected", rejected.to_string()),
        ("last_peer_uid", last_peer_uid.to_string()),
        ("last_peer_pid", last_peer_pid.to_string()),
        ("socket_cleaned", "true"),
      ]),
    )
  } else {
    cli_ok(
      "Dreamscape AF_UNIX daemon finished cleanly:\n" +
      "  socket: " + socket_path + "\n" +
      "  state_dir: " + state_dir + "\n" +
      "  requests_served: " + served.to_string() + "\n" +
      "  requests_rejected: " + rejected.to_string(),
    )
  }
}
