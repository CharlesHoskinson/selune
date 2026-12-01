///|
/// Native POSIX FFI bindings and atomic durable persistence for Dreamscape PKI (`RB-09`).
/// Persists `TrustStore` (pending bootstrap intent, pinned anchors, owner policy, trust epoch,
/// independent protected high-water record, monotonic clock high-water) and `EnrollmentRegistry`
/// (tickets incl. consumed flag, revoked launches, closed/revoked sessions, issuance records
/// with full issued `CapPayload`, and per-issuer used serials) atomically via
/// `O_EXCL|O_NOFOLLOW` temp file + `fsync` + `rename` + parent-dir `fsync`, with SHA-256
/// integrity envelopes and real POSIX `flock(LOCK_EX|LOCK_NB)` exclusive bootstrap locking.

///|
extern "c" fn ffi_pki_geteuid() -> Int64 = "ds_pki_geteuid"

///|
extern "c" fn ffi_pki_getpid() -> Int64 = "ds_pki_getpid"

///|
#borrow(out_buf)
extern "c" fn ffi_pki_getrandom(out_buf : FixedArray[Byte], len : Int) -> Int = "ds_pki_getrandom"

///|
#borrow(path_buf)
extern "c" fn ffi_pki_mkdir_p(
  path_buf : Bytes,
  path_len : Int,
  mode : Int,
) -> Int = "ds_pki_mkdir_p"

///|
#borrow(path_buf, data)
extern "c" fn ffi_pki_atomic_write_file(
  path_buf : Bytes,
  path_len : Int,
  data : Bytes,
  data_len : Int,
) -> Int = "ds_pki_atomic_write_file"

///|
#borrow(path_buf, out_buf)
extern "c" fn ffi_pki_read_file(
  path_buf : Bytes,
  path_len : Int,
  out_buf : FixedArray[Byte],
  cap : Int,
) -> Int = "ds_pki_read_file"

///|
#borrow(path_buf)
extern "c" fn ffi_pki_acquire_flock(path_buf : Bytes, path_len : Int) -> Int = "ds_pki_acquire_flock"

///|
#borrow(path_buf)
extern "c" fn ffi_pki_acquire_flock_blocking(
  path_buf : Bytes,
  path_len : Int,
  timeout_ms : Int,
) -> Int = "ds_pki_acquire_flock_blocking"

///|
extern "c" fn ffi_pki_release_flock(fd : Int) -> Int = "ds_pki_release_flock"

///|
#borrow(argv_packed, stdin_buf, stdout_buf, out_meta)
extern "c" fn ffi_pki_exec_vault_cmd(
  argv_packed : Bytes,
  argv_packed_len : Int,
  argc : Int,
  stdin_buf : Bytes,
  stdin_len : Int,
  stdout_buf : FixedArray[Byte],
  stdout_cap : Int,
  out_meta : FixedArray[Int],
) -> Int = "ds_pki_exec_vault_cmd"

///|
#borrow(path_buf)
extern "c" fn ffi_pki_cleanup_test_dir(path_buf : Bytes, path_len : Int) -> Int = "ds_pki_cleanup_test_dir"

///|
/// Return the live OS effective UID of the current process.
pub fn pki_os_geteuid() -> Int64 {
  ffi_pki_geteuid()
}

///|
/// Return the live OS process ID of the current process.
pub fn pki_os_getpid() -> Int64 {
  ffi_pki_getpid()
}

///|
/// Fill `len` bytes from OS CSPRNG (`getrandom(2)` / `/dev/urandom`).
pub fn pki_os_getrandom(len : Int) -> Result[Bytes, PkiError] {
  if len <= 0 || len > 4096 {
    return Err(PkiError::InvalidInput("getrandom length must be 1..4096"))
  }
  let buf : FixedArray[Byte] = FixedArray::make(len, b'\x00')
  let got = ffi_pki_getrandom(buf, len)
  if got != len {
    return Err(PkiError::RuntimeUnavailable("OS getrandom failed"))
  }
  Ok(Bytes::from_array(buf))
}

///|
fn pki_mkdir_p_0700(dir : String) -> Result[Unit, PkiError] {
  let pb = @utf8.encode(dir)
  if ffi_pki_mkdir_p(pb, pb.length(), 0o700) != 0 {
    Err(PkiError::RuntimeUnavailable("failed to create PKI state directory"))
  } else {
    Ok(())
  }
}

///|
fn pki_atomic_write(path : String, data : Bytes) -> Result[Unit, PkiError] {
  let pb = @utf8.encode(path)
  if ffi_pki_atomic_write_file(pb, pb.length(), data, data.length()) != 0 {
    Err(PkiError::RuntimeUnavailable("atomic durable PKI state write failed"))
  } else {
    Ok(())
  }
}

///|
fn pki_read_file_bounded(
  path : String,
  max_bytes : Int,
) -> Result[Bytes?, PkiError] {
  let pb = @utf8.encode(path)
  let buf : FixedArray[Byte] = FixedArray::make(max_bytes, b'\x00')
  let n = ffi_pki_read_file(pb, pb.length(), buf, max_bytes)
  if n == -3 {
    return Ok(None) // ENOENT
  }
  if n == -2 {
    return Err(PkiError::SizeLimitExceeded("persisted PKI file exceeds cap"))
  }
  if n < 0 {
    return Err(PkiError::RuntimeUnavailable("failed reading persisted PKI file"))
  }
  let out : FixedArray[Byte] = FixedArray::make(n, b'\x00')
  for i = 0; i < n; i = i + 1 {
    out[i] = buf[i]
  }
  Ok(Some(Bytes::from_array(out)))
}

///|
/// Wrap canonical CBOR payload bytes in an integrity-checked persisted envelope:
/// `[1, domain_tag, payload_bytes, sha256(domain_tag || 0x00 || payload_bytes)]`.
fn encode_persisted_envelope(domain : String, payload : Bytes) -> Bytes {
  let digest = sha256(
    concat_bytes([@utf8.encode(domain), Bytes::from_array([b'\x00']), payload]),
  )
  cbor_encode(
    CborVal::Arr([
      CborVal::Uint(1UL),
      CborVal::Text(domain),
      CborVal::ByteStr(payload),
      CborVal::ByteStr(digest),
    ]),
  )
}

///|
fn decode_persisted_envelope(
  raw : Bytes,
  expected_domain : String,
) -> Result[CborVal, PkiError] {
  let env = match
    cbor_decode_canonical_bounded(
      raw,
      MAX_PERSIST_STATE_BYTES,
      MAX_PERSIST_ARRAY_ITEMS,
    ) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let items = match env {
    CborVal::Arr(a) =>
      if a.length() != 4 {
        return Err(
          PkiError::RuntimeUnavailable("corrupt persisted PKI envelope length"),
        )
      } else {
        a
      }
    _ =>
      return Err(
        PkiError::RuntimeUnavailable("corrupt persisted PKI envelope type"),
      )
  }
  match items[0] {
    CborVal::Uint(1UL) => ()
    _ =>
      return Err(
        PkiError::RuntimeUnavailable("unsupported persisted PKI envelope version"),
      )
  }
  match items[1] {
    CborVal::Text(d) =>
      if d != expected_domain {
        return Err(
          PkiError::RuntimeUnavailable("persisted PKI envelope domain mismatch"),
        )
      }
    _ =>
      return Err(PkiError::RuntimeUnavailable("invalid persisted envelope domain"))
  }
  let payload = match items[2] {
    CborVal::ByteStr(b) => b
    _ =>
      return Err(PkiError::RuntimeUnavailable("invalid persisted envelope payload"))
  }
  let digest = match items[3] {
    CborVal::ByteStr(b) => b
    _ =>
      return Err(PkiError::RuntimeUnavailable("invalid persisted envelope digest"))
  }
  let expected_digest = sha256(
    concat_bytes([
      @utf8.encode(expected_domain),
      Bytes::from_array([b'\x00']),
      payload,
    ]),
  )
  if !ct_bytes_eq(digest, expected_digest) {
    return Err(
      PkiError::RuntimeUnavailable(
        "persisted PKI file SHA-256 integrity verification failed",
      ),
    )
  }
  cbor_decode_canonical_bounded(
    payload,
    MAX_PERSIST_STATE_BYTES,
    MAX_PERSIST_ARRAY_ITEMS,
  )
}

///|
fn persist_cbor_u64(v : CborVal) -> Result[UInt64, PkiError] {
  match v {
    CborVal::Uint(n) => Ok(n)
    _ => Err(PkiError::RuntimeUnavailable("expected uint in persisted PKI state"))
  }
}

///|
fn persist_cbor_i64(v : CborVal) -> Result[Int64, PkiError] {
  match v {
    CborVal::Uint(n) =>
      if n > 0x7fffffffffffffffUL {
        Err(PkiError::RuntimeUnavailable("persisted integer overflows Int64"))
      } else {
        Ok(n.reinterpret_as_int64())
      }
    _ => Err(PkiError::RuntimeUnavailable("expected uint in persisted PKI state"))
  }
}

///|
fn persist_cbor_bytes(v : CborVal) -> Result[Bytes, PkiError] {
  match v {
    CborVal::ByteStr(b) => Ok(b)
    _ =>
      Err(PkiError::RuntimeUnavailable("expected bytes in persisted PKI state"))
  }
}

///|
fn persist_cbor_text(v : CborVal) -> Result[String, PkiError] {
  match v {
    CborVal::Text(s) => Ok(s)
    _ => Err(PkiError::RuntimeUnavailable("expected text in persisted PKI state"))
  }
}

///|
fn persist_cbor_arr(v : CborVal) -> Result[Array[CborVal], PkiError] {
  match v {
    CborVal::Arr(a) => Ok(a)
    _ =>
      Err(PkiError::RuntimeUnavailable("expected array in persisted PKI state"))
  }
}

///|
fn deployment_mode_from_code(
  c : UInt64,
) -> Result[@authority_contracts.DeploymentMode, PkiError] {
  match c {
    0UL => Ok(@authority_contracts.DeploymentMode::DirectCli)
    1UL => Ok(@authority_contracts.DeploymentMode::IsolatedDaemon)
    2UL => Ok(@authority_contracts.DeploymentMode::Fleet)
    _ => Err(PkiError::RuntimeUnavailable("unknown persisted DeploymentMode"))
  }
}

///|
fn encode_quotas_cbor(q : CapQuotas) -> CborVal {
  CborVal::Arr([
    CborVal::Uint(q.tmpfs_bytes.reinterpret_as_uint64()),
    CborVal::Uint(q.tmpfs_inodes.reinterpret_as_uint64()),
    CborVal::Uint(q.ssd_bytes.reinterpret_as_uint64()),
    CborVal::Uint(q.kg_nodes.reinterpret_as_uint64()),
    CborVal::Uint(q.rag_nodes.reinterpret_as_uint64()),
    CborVal::Uint(q.lease_ms.reinterpret_as_uint64()),
  ])
}

///|
fn decode_quotas_cbor(v : CborVal) -> Result[CapQuotas, PkiError] {
  let a = match persist_cbor_arr(v) {
    Ok(x) => if x.length() == 6 { x } else { return Err(PkiError::RuntimeUnavailable("bad quotas len")) }
    Err(e) => return Err(e)
  }
  let tb = match persist_cbor_i64(a[0]) { Ok(x) => x; Err(e) => return Err(e) }
  let ti = match persist_cbor_i64(a[1]) { Ok(x) => x; Err(e) => return Err(e) }
  let sb = match persist_cbor_i64(a[2]) { Ok(x) => x; Err(e) => return Err(e) }
  let kn = match persist_cbor_i64(a[3]) { Ok(x) => x; Err(e) => return Err(e) }
  let rn = match persist_cbor_i64(a[4]) { Ok(x) => x; Err(e) => return Err(e) }
  let lm = match persist_cbor_i64(a[5]) { Ok(x) => x; Err(e) => return Err(e) }
  Ok({
    tmpfs_bytes: tb,
    tmpfs_inodes: ti,
    ssd_bytes: sb,
    kg_nodes: kn,
    rag_nodes: rn,
    lease_ms: lm,
  })
}

///|
fn encode_owner_policy_cbor(p : OwnerPolicy) -> CborVal {
  let admins : Array[CborVal] = []
  for pk in p.team_admin_pks {
    admins.push(CborVal::ByteStr(pk))
  }
  let rec = match p.recovery_authority_pk {
    Some(pk) => CborVal::ByteStr(pk)
    None => CborVal::Null
  }
  CborVal::Arr([
    CborVal::Text(p.owner_principal),
    CborVal::Uint(deployment_mode_code(p.deployment_mode)),
    CborVal::Arr(admins),
    CborVal::Uint(p.team_quorum_m.to_uint64()),
    rec,
  ])
}

///|
fn decode_owner_policy_cbor(v : CborVal) -> Result[OwnerPolicy, PkiError] {
  let a = match persist_cbor_arr(v) {
    Ok(x) => if x.length() == 5 { x } else { return Err(PkiError::RuntimeUnavailable("bad owner policy")) }
    Err(e) => return Err(e)
  }
  let owner_principal = match persist_cbor_text(a[0]) { Ok(x) => x; Err(e) => return Err(e) }
  let dm_code = match persist_cbor_u64(a[1]) { Ok(x) => x; Err(e) => return Err(e) }
  let deployment_mode = match deployment_mode_from_code(dm_code) { Ok(x) => x; Err(e) => return Err(e) }
  let admin_items = match persist_cbor_arr(a[2]) { Ok(x) => x; Err(e) => return Err(e) }
  let team_admin_pks : Array[Bytes] = []
  for item in admin_items {
    let pk = match persist_cbor_bytes(item) { Ok(x) => x; Err(e) => return Err(e) }
    team_admin_pks.push(pk)
  }
  let m_u = match persist_cbor_u64(a[3]) { Ok(x) => x; Err(e) => return Err(e) }
  let recovery_authority_pk : Bytes? = match a[4] {
    CborVal::Null => None
    CborVal::ByteStr(b) => Some(b)
    _ => return Err(PkiError::RuntimeUnavailable("bad recovery_authority_pk"))
  }
  let pol : OwnerPolicy = {
    owner_principal,
    deployment_mode,
    team_admin_pks,
    team_quorum_m: m_u.to_int(),
    recovery_authority_pk,
  }
  match validate_owner_policy(pol) {
    Err(e) => Err(e)
    Ok(_) => Ok(pol)
  }
}

///|
fn encode_cap_rules_cbor(rules : Array[CapRule]) -> CborVal {
  let out : Array[CborVal] = []
  for r in rules {
    out.push(encode_cap_rule_cbor(r))
  }
  CborVal::Arr(out)
}

///|
fn decode_cap_rules_cbor(v : CborVal) -> Result[Array[CapRule], PkiError] {
  let items = match persist_cbor_arr(v) { Ok(x) => x; Err(e) => return Err(e) }
  let out : Array[CapRule] = []
  for item in items {
    let ra = match persist_cbor_arr(item) {
      Ok(x) => if x.length() == 5 { x } else { return Err(PkiError::RuntimeUnavailable("bad rule len")) }
      Err(e) => return Err(e)
    }
    let rt : String? = match ra[0] {
      CborVal::Null => None
      CborVal::Text(s) => Some(s)
      _ => return Err(PkiError::RuntimeUnavailable("bad rule tenant"))
    }
    let rw : String? = match ra[1] {
      CborVal::Null => None
      CborVal::Text(s) => Some(s)
      _ => return Err(PkiError::RuntimeUnavailable("bad rule workspace"))
    }
    let rk_u = match persist_cbor_u64(ra[2]) { Ok(x) => x; Err(e) => return Err(e) }
    let rk = match ResourceKind::from_cbor_uint(rk_u) { Ok(x) => x; Err(e) => return Err(e) }
    let rrid : String? = match ra[3] {
      CborVal::Null => None
      CborVal::Text(s) => Some(s)
      _ => return Err(PkiError::RuntimeUnavailable("bad rule resource_id"))
    }
    let rmask = match persist_cbor_u64(ra[4]) { Ok(x) => x; Err(e) => return Err(e) }
    out.push({ tenant: rt, workspace: rw, kind: rk, resource_id: rrid, mask: rmask })
  }
  Ok(out)
}

///|
/// Execute an external vault command directly via POSIX `fork` + `execv` (zero shell).
/// `argv[0]` must be an absolute path starting with `/`. Returns `(exit_code, stdout_bytes)`.
fn pki_exec_external_vault(
  argv : Array[String],
  stdin_bytes : Bytes,
  max_stdout? : Int = 4096,
) -> Result[(Int, Bytes), PkiError] {
  if argv.length() == 0 || argv.length() > 64 {
    return Err(PkiError::InvalidInput("external vault argv length must be 1..64"))
  }
  let cmd = argv[0]
  if cmd.length() == 0 || cmd[0].to_int() != 47 {
    return Err(
      PkiError::InvalidInput(
        "external vault command_path must be an absolute path starting with '/'",
      ),
    )
  }
  let packed : Array[Byte] = []
  for arg in argv {
    let utf8 = @utf8.encode(arg)
    for i = 0; i < utf8.length(); i = i + 1 {
      if utf8[i] == b'\x00' {
        return Err(
          PkiError::InvalidInput("NUL byte forbidden in external vault argv"),
        )
      }
      packed.push(utf8[i])
    }
    packed.push(b'\x00')
  }
  let packed_bytes = Bytes::from_array(packed)
  let out_buf : FixedArray[Byte] = FixedArray::make(max_stdout, b'\x00')
  let out_meta : FixedArray[Int] = FixedArray::make(2, 0)
  let rc = ffi_pki_exec_vault_cmd(
    packed_bytes,
    packed_bytes.length(),
    argv.length(),
    stdin_bytes,
    stdin_bytes.length(),
    out_buf,
    max_stdout,
    out_meta,
  )
  if rc == -3 {
    return Err(
      PkiError::RuntimeUnavailable(
        "external vault signer executable failed to exec (missing or not executable)",
      ),
    )
  }
  if rc == -2 {
    return Err(
      PkiError::SizeLimitExceeded("external vault signer stdout exceeded cap"),
    )
  }
  if rc != 0 {
    return Err(
      PkiError::RuntimeUnavailable("external vault signer subprocess execution failed"),
    )
  }
  let out_len = out_meta[0]
  let exit_code = out_meta[1]
  if out_len < 0 || out_len > max_stdout {
    return Err(PkiError::RuntimeUnavailable("invalid external vault stdout length"))
  }
  let out_exact : FixedArray[Byte] = FixedArray::make(out_len, b'\x00')
  for i = 0; i < out_len; i = i + 1 {
    out_exact[i] = out_buf[i]
  }
  Ok((exit_code, Bytes::from_array(out_exact)))
}

///|
/// Acquire a real OS-level non-blocking exclusive POSIX `flock` in `dir/bootstrap.lock` (`DMT-001`, `RB-09`).
/// Returns `Ok(lock_fd)` on success, or `Err(PkiError::BootstrapConflict)` if another process/handle holds it.
pub fn TrustStore::try_acquire_dir_lock(dir : String) -> Result[Int, PkiError] {
  match pki_mkdir_p_0700(dir) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let lock_path = @utf8.encode(dir + "/bootstrap.lock")
  let fd = ffi_pki_acquire_flock(lock_path, lock_path.length())
  if fd == -2 {
    return Err(
      PkiError::BootstrapConflict(
        "exclusive OS bootstrap.lock already held by competing process",
      ),
    )
  }
  if fd < 0 {
    return Err(
      PkiError::RuntimeUnavailable("failed to acquire OS bootstrap.lock"),
    )
  }
  Ok(fd)
}

///|
/// Acquire a real OS-level exclusive POSIX `flock` in `dir/bootstrap.lock`, blocking up to
/// `timeout_ms` milliseconds (`timeout_ms <= 0` blocks indefinitely via `flock(LOCK_EX)`) so
/// competing CLI processes (`ca init`, `enroll`, `renew`, `transfer`) serialize cleanly (`RB-09`).
/// Returns `Ok(lock_fd)` on acquisition, `Err(PkiError::BootstrapConflict)` on timeout.
pub fn TrustStore::acquire_dir_lock_blocking(
  dir : String,
  timeout_ms : Int,
) -> Result[Int, PkiError] {
  match pki_mkdir_p_0700(dir) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let lock_path = @utf8.encode(dir + "/bootstrap.lock")
  let fd = ffi_pki_acquire_flock_blocking(
    lock_path,
    lock_path.length(),
    timeout_ms,
  )
  if fd == -2 {
    return Err(
      PkiError::BootstrapConflict(
        "timed out waiting for exclusive OS bootstrap.lock",
      ),
    )
  }
  if fd < 0 {
    return Err(
      PkiError::RuntimeUnavailable("failed to acquire blocking OS bootstrap.lock"),
    )
  }
  Ok(fd)
}

///|
/// Release an OS-level bootstrap lock acquired via `TrustStore::try_acquire_dir_lock`.
pub fn TrustStore::release_dir_lock(lock_fd : Int) -> Unit {
  ignore(ffi_pki_release_flock(lock_fd))
}

///|
/// Atomically persist `TrustStore` state (`trust_store.cbor`) and independent protected high-water
/// record (`high_water.cbor`) to `dir` with `fsync` + `rename` + parent-dir `fsync` (`RB-09`).
/// Zero private keys or vault custody tags are ever written to disk.
pub fn TrustStore::save_to_dir(
  self : TrustStore,
  dir : String,
) -> Result[Unit, PkiError] {
  match pki_mkdir_p_0700(dir) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let inst_v = match self.instance_id {
    Some(b) => CborVal::ByteStr(b)
    None => CborVal::Null
  }
  let pol_v = match self.owner_policy {
    Some(p) => encode_owner_policy_cbor(p)
    None => CborVal::Null
  }
  let pold_v = match self.policy_digest_hex {
    Some(s) => CborVal::Text(s)
    None => CborVal::Null
  }
  let pending_v = match self.pending_intent {
    Some(pi) =>
      CborVal::Arr([
        CborVal::ByteStr(pi.instance_id),
        CborVal::Text(pi.vault_key_label),
        CborVal::ByteStr(pi.master_subject_id),
        CborVal::ByteStr(pi.master_serial),
        CborVal::Text(pi.policy_digest_hex),
        CborVal::Uint(pi.not_before_s.reinterpret_as_uint64()),
        CborVal::Uint(pi.not_after_s.reinterpret_as_uint64()),
        encode_quotas_cbor(pi.master_quotas),
        encode_cap_rules_cbor(pi.master_rules),
      ])
    None => CborVal::Null
  }
  let anchors_arr : Array[CborVal] = []
  for a in self.active_anchors {
    let ret_v = match a.retire_utc_s {
      Some(r) => CborVal::Uint(r.reinterpret_as_uint64())
      None => CborVal::Null
    }
    anchors_arr.push(
      CborVal::Arr([
        CborVal::ByteStr(a.anchor_der),
        CborVal::Text(a.der_sha256_hex),
        CborVal::ByteStr(a.instance_id),
        CborVal::Uint(a.trust_epoch.reinterpret_as_uint64()),
        CborVal::Uint(a.activate_utc_s.reinterpret_as_uint64()),
        ret_v,
      ]),
    )
  }
  let retired_arr : Array[CborVal] = []
  for d in self.retired_anchor_digests {
    retired_arr.push(CborVal::Text(d))
  }
  let state_payload = cbor_encode(
    CborVal::Arr([
      CborVal::Uint(if self.established { 1UL } else { 0UL }),
      inst_v,
      pol_v,
      pold_v,
      pending_v,
      CborVal::Uint(self.trust_epoch.reinterpret_as_uint64()),
      CborVal::Uint(self.high_water_trust_epoch.reinterpret_as_uint64()),
      CborVal::Uint(self.clock_high_water_s.reinterpret_as_uint64()),
      CborVal::Arr(anchors_arr),
      CborVal::Arr(retired_arr),
      CborVal::Uint(self.live_sessions_epoch.reinterpret_as_uint64()),
    ]),
  )
  let state_env = encode_persisted_envelope(
    "dreamscape.pki.trust_store.v1", state_payload,
  )
  match pki_atomic_write(dir + "/trust_store.cbor", state_env) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  // Persist independent high-water file ONLY advancing monotonically!
  let hw_payload = cbor_encode(
    CborVal::Arr([
      CborVal::Uint(self.high_water_trust_epoch.reinterpret_as_uint64()),
      CborVal::Uint(self.clock_high_water_s.reinterpret_as_uint64()),
    ]),
  )
  let hw_env = encode_persisted_envelope(
    "dreamscape.pki.high_water.v1", hw_payload,
  )
  pki_atomic_write(dir + "/high_water.cbor", hw_env)
}

///|
/// Load and strictly validate `TrustStore` from `dir` (`RB-09`).
/// Re-validates every pinned anchor DER & SHA-256, checks independent `high_water.cbor`
/// against rollback (`TrustEpochRollback` / `ClockRollback`), and fails closed on corruption.
pub fn TrustStore::load_from_dir(dir : String) -> Result[TrustStore, PkiError] {
  let raw_opt = match
    pki_read_file_bounded(dir + "/trust_store.cbor", MAX_PERSIST_STATE_BYTES) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let raw = match raw_opt {
    Some(b) => b
    None =>
      return Err(
        PkiError::RuntimeUnavailable("persisted trust_store.cbor not found"),
      )
  }
  let root = match
    decode_persisted_envelope(raw, "dreamscape.pki.trust_store.v1") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let arr = match persist_cbor_arr(root) {
    Ok(a) =>
      if a.length() == 11 {
        a
      } else {
        return Err(PkiError::RuntimeUnavailable("bad trust_store array length"))
      }
    Err(e) => return Err(e)
  }
  let est_u = match persist_cbor_u64(arr[0]) { Ok(x) => x; Err(e) => return Err(e) }
  let established = est_u == 1UL
  let instance_id : Bytes? = match arr[1] {
    CborVal::Null => None
    CborVal::ByteStr(b) => Some(b)
    _ => return Err(PkiError::RuntimeUnavailable("bad instance_id"))
  }
  let owner_policy : OwnerPolicy? = match arr[2] {
    CborVal::Null => None
    other =>
      match decode_owner_policy_cbor(other) {
        Ok(p) => Some(p)
        Err(e) => return Err(e)
      }
  }
  let policy_digest_hex : String? = match arr[3] {
    CborVal::Null => None
    CborVal::Text(s) => Some(s)
    _ => return Err(PkiError::RuntimeUnavailable("bad policy_digest_hex"))
  }
  let pending_intent : PendingBootstrapIntent? = match arr[4] {
    CborVal::Null => None
    other => {
      let pa = match persist_cbor_arr(other) {
        Ok(x) => if x.length() == 9 { x } else { return Err(PkiError::RuntimeUnavailable("bad pending_intent")) }
        Err(e) => return Err(e)
      }
      let p_inst = match persist_cbor_bytes(pa[0]) { Ok(x) => x; Err(e) => return Err(e) }
      let p_lbl = match persist_cbor_text(pa[1]) { Ok(x) => x; Err(e) => return Err(e) }
      let p_sid = match persist_cbor_bytes(pa[2]) { Ok(x) => x; Err(e) => return Err(e) }
      let p_ser = match persist_cbor_bytes(pa[3]) { Ok(x) => x; Err(e) => return Err(e) }
      let p_pold = match persist_cbor_text(pa[4]) { Ok(x) => x; Err(e) => return Err(e) }
      let p_nb = match persist_cbor_i64(pa[5]) { Ok(x) => x; Err(e) => return Err(e) }
      let p_na = match persist_cbor_i64(pa[6]) { Ok(x) => x; Err(e) => return Err(e) }
      let p_q = match decode_quotas_cbor(pa[7]) { Ok(x) => x; Err(e) => return Err(e) }
      let p_r = match decode_cap_rules_cbor(pa[8]) { Ok(x) => x; Err(e) => return Err(e) }
      Some({
        instance_id: p_inst,
        vault_key_label: p_lbl,
        master_subject_id: p_sid,
        master_serial: p_ser,
        policy_digest_hex: p_pold,
        not_before_s: p_nb,
        not_after_s: p_na,
        master_quotas: p_q,
        master_rules: p_r,
        key_handle: None,
      })
    }
  }
  let trust_epoch = match persist_cbor_i64(arr[5]) { Ok(x) => x; Err(e) => return Err(e) }
  let mut high_water_trust_epoch = match persist_cbor_i64(arr[6]) { Ok(x) => x; Err(e) => return Err(e) }
  let mut clock_high_water_s = match persist_cbor_i64(arr[7]) { Ok(x) => x; Err(e) => return Err(e) }
  let anchor_items = match persist_cbor_arr(arr[8]) { Ok(x) => x; Err(e) => return Err(e) }
  let active_anchors : Array[PinnedAnchor] = []
  for item in anchor_items {
    let aa = match persist_cbor_arr(item) {
      Ok(x) => if x.length() == 6 { x } else { return Err(PkiError::RuntimeUnavailable("bad anchor")) }
      Err(e) => return Err(e)
    }
    let der = match persist_cbor_bytes(aa[0]) { Ok(x) => x; Err(e) => return Err(e) }
    let hex = match persist_cbor_text(aa[1]) { Ok(x) => x; Err(e) => return Err(e) }
    let a_inst = match persist_cbor_bytes(aa[2]) { Ok(x) => x; Err(e) => return Err(e) }
    let a_ep = match persist_cbor_i64(aa[3]) { Ok(x) => x; Err(e) => return Err(e) }
    let a_act = match persist_cbor_i64(aa[4]) { Ok(x) => x; Err(e) => return Err(e) }
    let a_ret : Int64? = match aa[5] {
      CborVal::Null => None
      other =>
        match persist_cbor_i64(other) {
          Ok(x) => Some(x)
          Err(e) => return Err(e)
        }
    }
    // Re-parse and verify anchor DER digest integrity on load!
    let parsed_anc = match parse_dreamscape_cert(der) {
      Ok(c) => c
      Err(e) => return Err(e)
    }
    if parsed_anc.der_sha256_hex != hex {
      return Err(
        PkiError::RuntimeUnavailable("persisted anchor DER SHA-256 mismatch"),
      )
    }
    active_anchors.push({
      anchor_der: der,
      der_sha256_hex: hex,
      instance_id: a_inst,
      trust_epoch: a_ep,
      activate_utc_s: a_act,
      retire_utc_s: a_ret,
    })
  }
  let retired_items = match persist_cbor_arr(arr[9]) { Ok(x) => x; Err(e) => return Err(e) }
  let retired_anchor_digests : Array[String] = []
  for item in retired_items {
    let d = match persist_cbor_text(item) { Ok(x) => x; Err(e) => return Err(e) }
    retired_anchor_digests.push(d)
  }
  let live_sessions_epoch = match persist_cbor_i64(arr[10]) { Ok(x) => x; Err(e) => return Err(e) }

  // Cross-check independent protected high_water.cbor against rollback!
  match pki_read_file_bounded(dir + "/high_water.cbor", MAX_PERSIST_STATE_BYTES) {
    Err(e) => return Err(e)
    Ok(None) =>
      return Err(
        PkiError::RuntimeUnavailable(
          "independent high_water.cbor missing; failing closed",
        ),
      )
    Ok(Some(hw_raw)) => {
      let hw_val = match
        decode_persisted_envelope(hw_raw, "dreamscape.pki.high_water.v1") {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      let hwa = match persist_cbor_arr(hw_val) {
        Ok(a) => if a.length() == 2 { a } else { return Err(PkiError::RuntimeUnavailable("bad high_water")) }
        Err(e) => return Err(e)
      }
      let hw_ep = match persist_cbor_i64(hwa[0]) { Ok(x) => x; Err(e) => return Err(e) }
      let hw_clk = match persist_cbor_i64(hwa[1]) { Ok(x) => x; Err(e) => return Err(e) }
      if trust_epoch < hw_ep {
        return Err(
          PkiError::TrustEpochRollback(
            "loaded trust_store.cbor rolled back below independent high_water.cbor epoch",
          ),
        )
      }
      if clock_high_water_s < hw_clk {
        return Err(
          PkiError::ClockRollback(
            "loaded trust_store.cbor clock rolled back below independent high_water.cbor",
          ),
        )
      }
      if hw_ep > high_water_trust_epoch {
        high_water_trust_epoch = hw_ep
      }
      if hw_clk > clock_high_water_s {
        clock_high_water_s = hw_clk
      }
    }
  }

  Ok({
    instance_id,
    owner_policy,
    policy_digest_hex,
    pending_intent,
    bootstrap_lock_holder: None,
    trust_epoch,
    high_water_trust_epoch,
    clock_high_water_s,
    active_anchors,
    retired_anchor_digests,
    live_sessions_epoch,
    established,
  })
}

///|
/// Atomically persist `EnrollmentRegistry` (all tickets incl. consumed flags, revoked launches,
/// closed/revoked sessions, issuance records incl. `issued_scope`, and used issuer serials)
/// to `<dir>/enrollment_registry.cbor` (`RB-09`).
pub fn EnrollmentRegistry::save_to_dir(
  self : EnrollmentRegistry,
  dir : String,
) -> Result[Unit, PkiError] {
  match pki_mkdir_p_0700(dir) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let ticket_arr : Array[CborVal] = []
  for t in self.tickets {
    let tpl_cbor = match encode_cap_payload_cbor(t.approved_template) {
      Ok(b) => b
      Err(e) => return Err(e)
    }
    ticket_arr.push(
      CborVal::Arr([
        CborVal::ByteStr(t.ticket_id),
        CborVal::ByteStr(t.instance_id),
        CborVal::Text(t.launch_id),
        CborVal::Text(t.peer_principal),
        CborVal::Text(t.tenant_id),
        CborVal::ByteStr(t.enrollment_challenge),
        CborVal::ByteStr(tpl_cbor),
        CborVal::Uint(t.expires_utc_s.reinterpret_as_uint64()),
        CborVal::Uint(if t.consumed { 1UL } else { 0UL }),
      ]),
    )
  }
  let rev_launches : Array[CborVal] = []
  for l in self.revoked_launches {
    rev_launches.push(CborVal::Text(l))
  }
  let closed_sessions : Array[CborVal] = []
  for s in self.closed_or_revoked_sessions {
    closed_sessions.push(CborVal::Text(s))
  }
  let recs_arr : Array[CborVal] = []
  for r in self.issuance_records {
    let scope_cbor = match encode_cap_payload_cbor(r.issued_scope) {
      Ok(b) => b
      Err(e) => return Err(e)
    }
    recs_arr.push(
      CborVal::Arr([
        CborVal::Text(r.issuer_ski_hex),
        CborVal::Text(r.serial_hex),
        CborVal::Text(r.session_id_hex),
        CborVal::Text(r.launch_id),
        CborVal::Text(r.peer_principal),
        CborVal::Text(r.public_key_hex),
        CborVal::Text(r.cert_sha256_hex),
        CborVal::Uint(r.holder_epoch.reinterpret_as_uint64()),
        CborVal::Uint(r.issued_utc_s.reinterpret_as_uint64()),
        CborVal::Uint(r.not_after_s.reinterpret_as_uint64()),
        CborVal::ByteStr(scope_cbor),
        CborVal::Uint(if r.active { 1UL } else { 0UL }),
      ]),
    )
  }
  let serials_arr : Array[CborVal] = []
  for s in self.used_issuer_serials {
    serials_arr.push(CborVal::Text(s))
  }
  let payload = cbor_encode(
    CborVal::Arr([
      CborVal::Arr(ticket_arr),
      CborVal::Arr(rev_launches),
      CborVal::Arr(closed_sessions),
      CborVal::Arr(recs_arr),
      CborVal::Arr(serials_arr),
    ]),
  )
  let env = encode_persisted_envelope(
    "dreamscape.pki.enrollment_registry.v1", payload,
  )
  pki_atomic_write(dir + "/enrollment_registry.cbor", env)
}

///|
/// Load and strictly validate `EnrollmentRegistry` from `<dir>/enrollment_registry.cbor` (`RB-09`).
pub fn EnrollmentRegistry::load_from_dir(
  dir : String,
) -> Result[EnrollmentRegistry, PkiError] {
  let raw_opt = match
    pki_read_file_bounded(
      dir + "/enrollment_registry.cbor",
      MAX_PERSIST_STATE_BYTES,
    ) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let raw = match raw_opt {
    Some(b) => b
    None =>
      return Err(
        PkiError::RuntimeUnavailable(
          "persisted enrollment_registry.cbor not found",
        ),
      )
  }
  let root = match
    decode_persisted_envelope(raw, "dreamscape.pki.enrollment_registry.v1") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let arr = match persist_cbor_arr(root) {
    Ok(a) => if a.length() == 5 { a } else { return Err(PkiError::RuntimeUnavailable("bad registry len")) }
    Err(e) => return Err(e)
  }
  let t_items = match persist_cbor_arr(arr[0]) { Ok(x) => x; Err(e) => return Err(e) }
  let tickets : Array[LaunchTicket] = []
  for item in t_items {
    let ta = match persist_cbor_arr(item) {
      Ok(x) => if x.length() == 9 { x } else { return Err(PkiError::RuntimeUnavailable("bad ticket len")) }
      Err(e) => return Err(e)
    }
    let tid = match persist_cbor_bytes(ta[0]) { Ok(x) => x; Err(e) => return Err(e) }
    let inst = match persist_cbor_bytes(ta[1]) { Ok(x) => x; Err(e) => return Err(e) }
    let lid = match persist_cbor_text(ta[2]) { Ok(x) => x; Err(e) => return Err(e) }
    let peer = match persist_cbor_text(ta[3]) { Ok(x) => x; Err(e) => return Err(e) }
    let ten = match persist_cbor_text(ta[4]) { Ok(x) => x; Err(e) => return Err(e) }
    let chal = match persist_cbor_bytes(ta[5]) { Ok(x) => x; Err(e) => return Err(e) }
    let tpl_b = match persist_cbor_bytes(ta[6]) { Ok(x) => x; Err(e) => return Err(e) }
    let tpl = match decode_cap_payload_cbor(tpl_b) { Ok(x) => x; Err(e) => return Err(e) }
    let exp = match persist_cbor_i64(ta[7]) { Ok(x) => x; Err(e) => return Err(e) }
    let cons_u = match persist_cbor_u64(ta[8]) { Ok(x) => x; Err(e) => return Err(e) }
    tickets.push({
      ticket_id: tid,
      instance_id: inst,
      launch_id: lid,
      peer_principal: peer,
      tenant_id: ten,
      enrollment_challenge: chal,
      approved_template: tpl,
      expires_utc_s: exp,
      consumed: cons_u == 1UL,
    })
  }
  let rl_items = match persist_cbor_arr(arr[1]) { Ok(x) => x; Err(e) => return Err(e) }
  let revoked_launches : Array[String] = []
  for item in rl_items {
    let s = match persist_cbor_text(item) { Ok(x) => x; Err(e) => return Err(e) }
    revoked_launches.push(s)
  }
  let cs_items = match persist_cbor_arr(arr[2]) { Ok(x) => x; Err(e) => return Err(e) }
  let closed_or_revoked_sessions : Array[String] = []
  for item in cs_items {
    let s = match persist_cbor_text(item) { Ok(x) => x; Err(e) => return Err(e) }
    closed_or_revoked_sessions.push(s)
  }
  let r_items = match persist_cbor_arr(arr[3]) { Ok(x) => x; Err(e) => return Err(e) }
  let issuance_records : Array[IssuanceRecord] = []
  for item in r_items {
    let ra = match persist_cbor_arr(item) {
      Ok(x) => if x.length() == 12 { x } else { return Err(PkiError::RuntimeUnavailable("bad issuance record len")) }
      Err(e) => return Err(e)
    }
    let iski = match persist_cbor_text(ra[0]) { Ok(x) => x; Err(e) => return Err(e) }
    let ser = match persist_cbor_text(ra[1]) { Ok(x) => x; Err(e) => return Err(e) }
    let sid = match persist_cbor_text(ra[2]) { Ok(x) => x; Err(e) => return Err(e) }
    let lid = match persist_cbor_text(ra[3]) { Ok(x) => x; Err(e) => return Err(e) }
    let peer = match persist_cbor_text(ra[4]) { Ok(x) => x; Err(e) => return Err(e) }
    let pkh = match persist_cbor_text(ra[5]) { Ok(x) => x; Err(e) => return Err(e) }
    let csh = match persist_cbor_text(ra[6]) { Ok(x) => x; Err(e) => return Err(e) }
    let hep = match persist_cbor_i64(ra[7]) { Ok(x) => x; Err(e) => return Err(e) }
    let iat = match persist_cbor_i64(ra[8]) { Ok(x) => x; Err(e) => return Err(e) }
    let na = match persist_cbor_i64(ra[9]) { Ok(x) => x; Err(e) => return Err(e) }
    let sc_b = match persist_cbor_bytes(ra[10]) { Ok(x) => x; Err(e) => return Err(e) }
    let sc = match decode_cap_payload_cbor(sc_b) { Ok(x) => x; Err(e) => return Err(e) }
    let act_u = match persist_cbor_u64(ra[11]) { Ok(x) => x; Err(e) => return Err(e) }
    issuance_records.push({
      issuer_ski_hex: iski,
      serial_hex: ser,
      session_id_hex: sid,
      launch_id: lid,
      peer_principal: peer,
      public_key_hex: pkh,
      cert_sha256_hex: csh,
      holder_epoch: hep,
      issued_utc_s: iat,
      not_after_s: na,
      issued_scope: sc,
      active: act_u == 1UL,
    })
  }
  let us_items = match persist_cbor_arr(arr[4]) { Ok(x) => x; Err(e) => return Err(e) }
  let used_issuer_serials : Array[String] = []
  for item in us_items {
    let s = match persist_cbor_text(item) { Ok(x) => x; Err(e) => return Err(e) }
    used_issuer_serials.push(s)
  }
  Ok({
    tickets,
    revoked_launches,
    closed_or_revoked_sessions,
    issuance_records,
    used_issuer_serials,
  })
}

///|
/// Clean up a temporary test directory strictly under `/tmp/selune-v030-pki-persist-` or `/tmp/selune-v030-pki-vault-`.
pub fn cleanup_pki_persist_test_dir(dir : String) -> Unit {
  let pb = @utf8.encode(dir)
  ignore(ffi_pki_cleanup_test_dir(pb, pb.length()))
}
