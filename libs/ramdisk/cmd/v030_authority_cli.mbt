///|
/// Dreamscape v0.3.0 Native Multi-Tenant CA, Enrollment, Transfer, Migration &
/// Isolated AF_UNIX Daemon CLI Subcommands (`SOL-V030-01`, `RB-01`, `RB-02`, `DMT-001..031`).
///
/// Wires the public `dreamscape` executable directly to the hardened v0.3.0
/// packages (`@contracts`, `@pki`, `@tenant_store`, `@service`, `@migration`)
/// using real RFC 8032 PureEdDSA, X.509 v3 DER certificate chains, SQLite3 WAL
/// persistence, POSIX atomic cutover, and Linux `AF_UNIX` + `SO_PEERCRED`.

///|
fn v030_now_utc_s() -> Int64 {
  @ramdisk.clock_realtime_ms() / 1000L
}

///|
fn v030_default_owner_principal() -> String {
  "uid:" + @pki.pki_os_geteuid().to_string() + ":owner"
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
/// Post-cutover legacy credential refusal guard (`RB-02`, `DMT-021`).
/// Called at the entry of legacy `--owner-ack` and `--lease` mutation commands
/// (`flush`, `purge`, `context pin`, `kg ingest`) BEFORE any state mutation.
///
/// Refuses legacy HMAC `--owner-ack` with exit `3` (`AuthorizationDenied`) and
/// legacy v0.2.0 `--lease` with exit `5` (`LeaseFreshnessDenied`) whenever
/// `<state_dir>/format_version.v030.marker` is active on disk.
fn enforce_cli_post_cutover_legacy_guard(
  owner_ack : String,
  lease : String,
  json : Bool,
) -> CliOutput? {
  let state_root = get_state_root()
  if !@migration.is_v030_cutover_active_on_disk(state_root) {
    return None
  }
  if owner_ack.length() > 0 && lease.length() > 0 {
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
  if lease.length() > 0 {
    return Some(
      cli_err(
        LeaseTampered(
          "v0.3.0 format cutover marker is active on disk (" +
          state_root +
          "); legacy v0.2.0 --lease is refused",
        ),
        json,
      ),
    )
  }
  None
}

// ============================================================================
// Persistent v0.3.0 State Directory Helpers (`DIR/pki`, `DIR/vault_signer`,
// `DIR/tenant_store`, `DIR/service`)
// ============================================================================

///|
fn v030_pki_dir(state_dir : String) -> String {
  @ramdisk.path_join(state_dir, "pki")
}

///|
/// Isolated vault signer custody directory (strictly separated from `DIR/pki/`
/// and `DIR/service/` so neither the trust store nor the verifier/daemon state
/// directory holds private signing seeds).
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
    Err(e) => return Err("v0.3.0 authority metadata missing (run 'dreamscape ca init' first): " + e)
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
fn v030_load_or_init_vault_salt(
  state_dir : String,
  create_if_missing : Bool,
) -> Result[Bytes, @pki.PkiError] {
  let dir = v030_vault_signer_dir(state_dir)
  let salt_path = @ramdisk.path_join(dir, "custody.salt")
  if @service.fs_exists(salt_path) {
    match @service.fs_read_file(salt_path, 128) {
      Ok(b) if b.length() == 32 => Ok(b)
      Ok(_) => Err(@pki.PkiError::RuntimeUnavailable("corrupt vault custody.salt length"))
      Err(e) => Err(@pki.PkiError::RuntimeUnavailable("failed to read vault custody.salt: " + e))
    }
  } else if !create_if_missing {
    Err(@pki.PkiError::RuntimeUnavailable("vault custody.salt missing (run 'ca init' first)"))
  } else {
    match @service.fs_mkdir_p(dir, 0o700) {
      Err(e) => return Err(@pki.PkiError::RuntimeUnavailable("mkdir vault_signer failed: " + e))
      Ok(_) => ()
    }
    let salt = match @pki.pki_os_getrandom(32) {
      Ok(b) => b
      Err(e) => return Err(e)
    }
    match @service.fs_atomic_write(salt_path, salt, 0o600) {
      Ok(_) => Ok(salt)
      Err(e) => Err(@pki.PkiError::RuntimeUnavailable("write vault custody.salt failed: " + e))
    }
  }
}

///|
fn v030_open_vault(
  state_dir : String,
  owner_principal : String,
  create_salt : Bool,
  locked : Bool,
) -> Result[(@pki.InMemoryVaultAdapter, Bytes), @pki.PkiError] {
  let salt = match v030_load_or_init_vault_salt(state_dir, create_salt) {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  let vault = @pki.InMemoryVaultAdapter::new(
    @pki.VaultBackendKind::LocalVaultCli,
    "dreamscape-cli-vault",
    salt,
    owner_principal=Some(owner_principal),
  )
  if locked {
    vault.lock()
  }
  Ok((vault, salt))
}

///|
fn v030_build_owner_policy(
  owner_principal : String,
  vault_salt : Bytes,
) -> Result[@pki.OwnerPolicy, @pki.PkiError] {
  let admin_seed = @pki.sha256(
    @pki.concat_bytes([
      @utf8.encode("dreamscape.cli.admin.v1"[:]),
      Bytes::from_array([b'\x00']),
      vault_salt,
    ]),
  )
  let admin_pk = match @pki.ed25519_public_key_from_seed(admin_seed) {
    Ok(pk) => pk
    Err(e) => return Err(e)
  }
  Ok({
    owner_principal,
    deployment_mode: @contracts.DeploymentMode::IsolatedDaemon,
    team_admin_pks: [admin_pk],
    team_quorum_m: 1,
    recovery_authority_pk: None,
  })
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
  // Ensure strict positive nonzero 16-octet DER INTEGER magnitude (MSB in 0x01..0x7F).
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
fn v030_mint_cert(
  caller : @pki.CallerIdentity,
  vault : @pki.InMemoryVaultAdapter,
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
  meta : V030CliMeta,
  vault : @pki.InMemoryVaultAdapter,
  master_der : Bytes,
  now_s : Int64,
) -> Result[(Bytes, @pki.OpaqueKeyHandle), @pki.PkiError] {
  let owner = @pki.CallerIdentity::Owner(meta.owner_principal)
  let coord_label = "dreamscape-coord-" + meta.instance_id_hex + "-" + tenant
  let coord_h = match
    vault.create_or_resume(owner, coord_label, @pki.KeyRole::Coordinator) {
    Ok(h) => h
    Err(e) => return Err(e)
  }
  let ca_path = v030_coord_ca_der_path(state_dir, tenant)
  if @service.fs_exists(ca_path) {
    let existing = match @service.fs_read_file(ca_path, 65536) {
      Ok(b) => b
      Err(e) =>
        return Err(
          @pki.PkiError::RuntimeUnavailable("failed reading coordinator_ca.der: " + e),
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
    vault.create_or_resume(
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
fn v030_load_or_new_enrollment_registry(
  state_dir : String,
) -> Result[@pki.EnrollmentRegistry, @pki.PkiError] {
  let reg_path = @ramdisk.path_join(
    v030_pki_dir(state_dir),
    "enrollment_registry.cbor",
  )
  if @service.fs_exists(reg_path) {
    @pki.EnrollmentRegistry::load_from_dir(v030_pki_dir(state_dir))
  } else {
    Ok(@pki.EnrollmentRegistry::new())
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
// 1. `dreamscape ca init`
// ============================================================================

///|
fn handle_ca_init(
  state_dir : String,
  instance_id : String,
  vault_locked : Bool,
  owner_principal_arg : String,
  json : Bool,
) -> CliOutput {
  match @service.fs_mkdir_p(state_dir, 0o700) {
    Err(e) => return v030_err(1, "STATE_DIR_CREATE_FAILED", e, json)
    Ok(_) => ()
  }
  match @service.fs_mkdir_p(v030_pki_dir(state_dir), 0o700) {
    Err(e) => return v030_err(1, "PKI_DIR_CREATE_FAILED", e, json)
    Ok(_) => ()
  }
  let existing_meta = v030_load_cli_meta(state_dir)
  let inst_hex = if instance_id.length() > 0 {
    if !@pki.is_exact_lower_hex(instance_id, 32) {
      return v030_err(
        2,
        "INVALID_INSTANCE_ID",
        "--instance-id must be 32 lowercase hexadecimal characters",
        json,
      )
    }
    instance_id
  } else {
    match existing_meta {
      Ok(m) => m.instance_id_hex
      Err(_) =>
        match @pki.pki_os_getrandom(16) {
          Ok(b) => @pki.bytes_to_hex(b)
          Err(e) => return v030_pki_err(e, json)
        }
    }
  }
  let inst_bytes = match @pki.hex_to_bytes(inst_hex) {
    Ok(b) => b
    Err(e) => return v030_pki_err(e, json)
  }
  let owner_principal = if owner_principal_arg.length() > 0 {
    owner_principal_arg
  } else {
    match existing_meta {
      Ok(m) => m.owner_principal
      Err(_) => v030_default_owner_principal()
    }
  }
  let (vault, vault_salt) = match
    v030_open_vault(state_dir, owner_principal, true, vault_locked) {
    Ok(v) => v
    Err(e) => return v030_pki_err(e, json)
  }
  let policy = match v030_build_owner_policy(owner_principal, vault_salt) {
    Ok(p) => p
    Err(e) => return v030_pki_err(e, json)
  }
  let pki_dir = v030_pki_dir(state_dir)
  let trust_store = if @service.fs_exists(
      @ramdisk.path_join(pki_dir, "trust_store.cbor"),
    ) {
    match @pki.TrustStore::load_from_dir(pki_dir) {
      Ok(ts) => ts
      Err(e) => return v030_pki_err(e, json)
    }
  } else {
    @pki.TrustStore::new()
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
  let owner_caller = @pki.CallerIdentity::Owner(owner_principal)
  // Real X.509 v3 Ed25519 Master CA bootstrap (fails closed with VaultLocked when locked!).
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
  // Persist TrustStore + Master X.509 DER + EnrollmentRegistry atomically to `DIR/pki/`.
  match trust_store.save_to_dir(pki_dir) {
    Err(e) => return v030_pki_err(e, json)
    Ok(_) => ()
  }
  match
    @service.fs_atomic_write(v030_master_der_path(state_dir), anchor.anchor_der, 0o600) {
    Err(e) => return v030_err(1, "MASTER_DER_WRITE_FAILED", e, json)
    Ok(_) => ()
  }
  let reg = match v030_load_or_new_enrollment_registry(state_dir) {
    Ok(r) => r
    Err(e) => return v030_pki_err(e, json)
  }
  match reg.save_to_dir(pki_dir) {
    Err(e) => return v030_pki_err(e, json)
    Ok(_) => ()
  }
  let boot_id = match existing_meta {
    Ok(m) => m.boot_id
    Err(_) => @service.os_boot_id()
  }
  let meta : V030CliMeta = {
    instance_id_hex: inst_hex,
    owner_principal,
    policy_digest_hex: policy.digest_hex(),
    boot_id,
  }
  match v030_save_cli_meta(state_dir, meta) {
    Err(e) => return v030_err(1, "META_WRITE_FAILED", e, json)
    Ok(_) => ()
  }
  // Initialize SQLite3 WAL + HWM DreamscapeService and enroll the pinned Master root.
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
        ("anchor_fingerprint", @ramdisk.json_quote(anchor.der_sha256_hex)),
        ("trust_epoch", trust_store.current_trust_epoch().to_string()),
        ("active_anchor_count", fps.length().to_string()),
        ("policy_digest", @ramdisk.json_quote(meta.policy_digest_hex)),
        ("master_der_bytes", anchor.anchor_der.length().to_string()),
      ]),
    )
  } else {
    cli_ok(
      "Initialized Dreamscape v0.3.0 Master CA:\n" +
      "  state_dir: " + state_dir + "\n" +
      "  instance_id: " + inst_hex + "\n" +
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
      "  anchor_fingerprint: " + primary_fp + "\n" +
      "  trust_epoch: " + trust_store.current_trust_epoch().to_string() + "\n" +
      "  high_water_epoch: " + trust_store.high_water_epoch().to_string() + "\n" +
      "  active_anchors: " + fps.length().to_string() + "\n" +
      "  format_mode: " + format_mode,
    )
  }
}

// ============================================================================
// 3. `dreamscape tenant bootstrap`
// ============================================================================

///|
fn handle_tenant_bootstrap(
  state_dir : String,
  tenant : String,
  workspace : String,
  mount : String,
  ssd_only : Bool,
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
  let meta = match v030_load_cli_meta(state_dir) {
    Ok(m) => m
    Err(e) => return v030_err(1, "CA_NOT_INITIALIZED", e, json)
  }
  let trust_store = match @pki.TrustStore::load_from_dir(v030_pki_dir(state_dir)) {
    Ok(ts) => ts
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
  let (vault, _) = match
    v030_open_vault(state_dir, meta.owner_principal, false, false) {
    Ok(v) => v
    Err(e) => return v030_pki_err(e, json)
  }
  let now_s = v030_now_utc_s()
  let (coord_ca_der, coord_h) = match
    v030_load_or_mint_coordinator_ca(
      state_dir, tenant, meta, vault, master_der, now_s,
    ) {
    Ok(v) => v
    Err(e) => return v030_pki_err(e, json)
  }
  // Cryptographically verify the real X.509 v3 chain [coord_ca_der, master_der]
  // against the pinned Master anchor (`SOL-V030-01`)!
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
  // Enroll Master & Coordinator CA into DreamscapeService SQLite WAL.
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
  // Open real @tenant_store.TenantStore and execute bootstrap_tenant_workspace.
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
  let mount_slot : @tenant_store.TenantMountRegistration? = if effective_ssd_only {
    None
  } else {
    let st = match @ramdisk.stat_mount(mount) {
      Ok(ms) => ms
      Err(e) => return cli_err(e, json)
    }
    let mnt_id = match lookup_expected_mount_identity(mount) {
      Ok(Some((_, m))) => m
      _ => 0L
    }
    let reg_slot : @tenant_store.TenantMountRegistration = {
      tenant_id: tenant,
      mount_path: mount,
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
  let intent_rand = match @pki.pki_os_getrandom(8) {
    Ok(b) => @pki.bytes_to_hex(b)
    Err(e) => return v030_pki_err(e, json)
  }
  let req : @tenant_store.BootstrapRequest = {
    intent_id: "cli-bs-" + tenant + "-" + workspace + "-" + intent_rand,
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
  // Persist the genesis K15 anchor hash so writer enrollment binds to it.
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
  let meta = match v030_load_cli_meta(state_dir) {
    Ok(m) => m
    Err(e) => return v030_err(1, "CA_NOT_INITIALIZED", e, json)
  }
  let pki_dir = v030_pki_dir(state_dir)
  let trust_store = match @pki.TrustStore::load_from_dir(pki_dir) {
    Ok(ts) => ts
    Err(e) => return v030_pki_err(e, json)
  }
  let vctx = match trust_store.to_verifier_context() {
    Ok(v) => v
    Err(e) => return v030_pki_err(e, json)
  }
  let registry = match v030_load_or_new_enrollment_registry(state_dir) {
    Ok(r) => r
    Err(e) => return v030_pki_err(e, json)
  }
  let master_der = match v030_load_master_der(state_dir) {
    Ok(b) => b
    Err(e) => return v030_pki_err(e, json)
  }
  let (vault, _) = match
    v030_open_vault(state_dir, meta.owner_principal, false, false) {
    Ok(v) => v
    Err(e) => return v030_pki_err(e, json)
  }
  let now_s = v030_now_utc_s()
  let (coord_ca_der, coord_h) = match
    v030_load_or_mint_coordinator_ca(
      state_dir, tenant, meta, vault, master_der, now_s,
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
  // Open DreamscapeService to determine current workspace epoch & enroll verified chain.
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
  let coord_caller = @pki.CallerIdentity::CoordinatorHolder(
    "coord-" + tenant,
  )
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
  // Persist EnrollmentRegistry atomically to `DIR/pki/`.
  match registry.save_to_dir(pki_dir) {
    Err(e) => return v030_pki_err(e, json)
    Ok(_) => ()
  }
  // Enroll the verified X.509 certificate chain into DreamscapeService SQLite WAL!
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
  // If enrolling the first writer for this workspace, register it at epoch 0 in DreamscapeService.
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
  // Persist public session DER & metadata under `DIR/pki/` and isolated seed under `DIR/vault_signer/sessions/`.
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
  json : Bool,
) -> CliOutput {
  if !@pki.is_valid_tenant_label(tenant) {
    return v030_err(2, "INVALID_TENANT_ID", "invalid --tenant label", json)
  }
  if seats <= 0 || seats > 64 {
    return v030_err(2, "INVALID_SEAT_COUNT", "--seats must be in 1..64", json)
  }
  let meta = match v030_load_cli_meta(state_dir) {
    Ok(m) => m
    Err(e) => return v030_err(1, "CA_NOT_INITIALIZED", e, json)
  }
  let pki_dir = v030_pki_dir(state_dir)
  let trust_store = match @pki.TrustStore::load_from_dir(pki_dir) {
    Ok(ts) => ts
    Err(e) => return v030_pki_err(e, json)
  }
  let vctx = match trust_store.to_verifier_context() {
    Ok(v) => v
    Err(e) => return v030_pki_err(e, json)
  }
  let registry = match v030_load_or_new_enrollment_registry(state_dir) {
    Ok(r) => r
    Err(e) => return v030_pki_err(e, json)
  }
  let master_der = match v030_load_master_der(state_dir) {
    Ok(b) => b
    Err(e) => return v030_pki_err(e, json)
  }
  let (vault, _) = match
    v030_open_vault(state_dir, meta.owner_principal, false, false) {
    Ok(v) => v
    Err(e) => return v030_pki_err(e, json)
  }
  let now_s = v030_now_utc_s()
  // Load existing pathLen=0 Coordinator CA (requires tenant bootstrap first,
  // or mints it once; we measure Master sign calls STRICTLY around issue_coordinator_seat_batch!).
  let (coord_ca_der, coord_h) = match
    v030_load_or_mint_coordinator_ca(
      state_dir, tenant, meta, vault, master_der, now_s,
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
  json : Bool,
) -> CliOutput {
  if !@pki.is_valid_tenant_label(tenant) {
    return v030_err(2, "INVALID_TENANT_ID", "invalid --tenant label", json)
  }
  let meta = match v030_load_cli_meta(state_dir) {
    Ok(m) => m
    Err(e) => return v030_err(1, "CA_NOT_INITIALIZED", e, json)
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
    _ => return v030_err(1, "CORRUPT_SESSION_META", "missing cert_sha256_hex", json)
  }
  let session_id_hex = match sess_kv.get("session_id_hex") {
    Some(s) if @pki.is_exact_lower_hex(s, 32) => s
    _ => return v030_err(1, "CORRUPT_SESSION_META", "missing session_id_hex", json)
  }
  let peer_principal = match sess_kv.get("peer_principal") {
    Some(s) if s.length() > 0 => s
    _ => return v030_err(1, "CORRUPT_SESSION_META", "missing peer_principal", json)
  }
  let role = match sess_kv.get("role") {
    Some(s) if s == "reader" || s == "writer" => s
    _ => "reader"
  }
  let launch_id = match sess_kv.get("launch_id") {
    Some(s) if s.length() > 0 => s
    _ => "cli-renew-" + session_label
  }
  let pki_dir = v030_pki_dir(state_dir)
  let trust_store = match @pki.TrustStore::load_from_dir(pki_dir) {
    Ok(ts) => ts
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
  let (vault, _) = match
    v030_open_vault(state_dir, meta.owner_principal, false, false) {
    Ok(v) => v
    Err(e) => return v030_pki_err(e, json)
  }
  let now_s = v030_now_utc_s()
  let (coord_ca_der, coord_h) = match
    v030_load_or_mint_coordinator_ca(
      state_dir, tenant, meta, vault, master_der, now_s,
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
  // Generate a brand-new ephemeral Ed25519 keypair and prove possession over DOMAIN_RENEW_V1!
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
  let coord_caller = @pki.CallerIdentity::CoordinatorHolder(
    "coord-" + tenant,
  )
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
  // Enroll the renewed leaf cert chain into DreamscapeService SQLite WAL.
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
  // Atomically update persisted session cert, metadata, and isolated fresh seed.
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
  json : Bool,
) -> CliOutput {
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
  let meta = match v030_load_cli_meta(state_dir) {
    Ok(m) => m
    Err(e) => return v030_err(1, "CA_NOT_INITIALIZED", e, json)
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
    _ => return v030_err(1, "CORRUPT_OUTGOING_META", "invalid outgoing cert_sha256_hex", json)
  }
  let to_cert_hex = match to_kv.get("cert_sha256_hex") {
    Some(s) if @pki.is_exact_lower_hex(s, 64) => s
    _ => return v030_err(1, "CORRUPT_INCOMING_META", "invalid incoming cert_sha256_hex", json)
  }
  let to_spki_hex = match to_kv.get("spki_sha256_hex") {
    Some(s) if @pki.is_exact_lower_hex(s, 64) => s
    _ => return v030_err(1, "CORRUPT_INCOMING_META", "invalid incoming spki_sha256_hex", json)
  }
  let from_seed = match
    @service.fs_read_file(
      v030_session_seed_path(state_dir, tenant, workspace, from_session),
      128,
    ) {
    Ok(b) if b.length() == 32 => b
    _ => return v030_err(1, "OUTGOING_SEED_MISSING", "missing outgoing signer seed", json)
  }
  let to_seed = match
    @service.fs_read_file(
      v030_session_seed_path(state_dir, tenant, workspace, to_session),
      128,
    ) {
    Ok(b) if b.length() == 32 => b
    _ => return v030_err(1, "INCOMING_SEED_MISSING", "missing incoming signer seed", json)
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
// 8. `dreamscape migrate cutover` (real POSIX atomic filesystem cutover)
// ============================================================================

///|
fn handle_migrate_cutover(
  state_dir : String,
  owner_principal_arg : String,
  instance_id_arg : String,
  workspaces : Array[String],
  json : Bool,
) -> CliOutput {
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
}

// ============================================================================
// 9. `dreamscape daemon serve` (real Linux `AF_UNIX` + `SO_PEERCRED` server)
// ============================================================================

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
  let mut last_peer_uid = -1L
  let mut last_peer_pid = -1L
  let limit = max_requests
  while limit < 0 || served < limit {
    let req_now_s = v030_now_utc_s()
    let req_now_mono = cli_now_boottime_ms()
    match
      svc.accept_and_dispatch_once(
        listen_fd,
        accept_timeout_ms,
        io_timeout_ms,
        "daemon-serve-" + served.to_string(),
        req_now_s,
        req_now_mono,
      ) {
      Ok(peer) => {
        served = served + 1
        last_peer_uid = peer.uid
        last_peer_pid = peer.pid
      }
      Err(d) =>
        if limit < 0 && d.error_code == "UNIX_ACCEPT_FAILED" {
          break
        } else {
          return v030_svc_err(d, json)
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
      "  requests_served: " + served.to_string(),
    )
  }
}
