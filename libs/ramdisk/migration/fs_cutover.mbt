///|
/// Production On-Disk POSIX Filesystem Shadow Migration & Atomic Cutover
/// (`DMT-021`, `DMT-029`, `RB-02`).
///
/// This module is the REAL on-disk filesystem path consumed by
/// `libs/ramdisk/cmd/` and live host tooling (distinct from the deterministic
/// in-memory `DurableTreeStore` / `build_canonical_four_workspace_fixture`
/// unit-test model in `shadow_cutover.mbt` / `v02_snapshot.mbt`):
///   - Reads actual legacy v0.2.0 workspace files from `<state_dir>/workspaces/<ws>/`
///     and `<state_dir>/staged/<ws>.reg` using symlink-confined `@ramdisk` POSIX I/O.
///   - Writes shadow copies into `<state_dir>/.migration_shadow_v030/`, computes
///     real SHA-256 digests (`@ramdisk.sha256_file_hex`), `fsync`s every file,
///     and copies verified artifacts into `<state_dir>/tenants/default/workspaces/<ws>/`.
///   - Explicitly EXCLUDES `owner_auth/signing.key`, `owner_auth/consumed_nonces.json`,
///     `broker/broker.key`, and `broker/state.json` from `tenants/default/`.
///   - Publishes `<state_dir>/format_version.v030.marker` atomically via
///     `write_file_confined(.format_version.v030.marker.tmp)` + `fsync_path` +
///     `rename_confined` + parent directory `fsync_path`.
///   - Reconstructs active format mode across process restarts strictly from disk
///     via `read_active_format_mode_from_disk`, `read_active_format_mode_from_disk_strict`,
///     `is_v030_cutover_active_on_disk`, and `recover_filesystem_cutover`.

///|
#derive(Eq, Debug)
pub(all) struct FsWorkspaceDigestParity {
  workspace_id : String
  authority_present : Bool
  authority_sha256_hex : String
  kg_present : Bool
  kg_sha256_hex : String
  k15_present : Bool
  k15_sha256_hex : String
  stage_reg_present : Bool
  stage_reg_sha256_hex : String
}

///|
#derive(Eq, Debug)
pub(all) struct FsCutoverReceipt {
  state_dir : String
  active_mode : AuthorityFormatMode
  instance_id_hex : String
  marker_path : String
  marker_digest_hex : String
  source_snapshot_digest_hex : String
  default_broker_id : String
  workspaces : Array[FsWorkspaceDigestParity]
  excluded_legacy_secret_files_detected : Array[String]
  verified_files_count : Int
}

///|
#derive(Eq, Debug)
pub(all) struct FsRecoveryReport {
  state_dir : String
  active_mode : AuthorityFormatMode
  cutover_complete : Bool
  orphan_temp_marker_cleaned : Bool
  shadow_resumable : Bool
  verified_workspace_count : Int
  verified_file_count : Int
  marker_digest_hex : String
}

///|
/// Canonical line-oriented marker format persisted atomically on disk at
/// `<state_dir>/format_version.v030.marker` (strictly deterministic and
/// zero-ambiguity parseable without floating-point or whitespace drift):
///   format_version=0.3.0
///   instance_id_hex=<32-hex>
///   default_tenant_id=default
///   default_broker_id=<id>
///   source_snapshot_digest_hex=<64-hex>
///   excluded_legacy_secrets=owner_auth/signing.key,owner_auth/consumed_nonces.json,broker/broker.key,broker/state.json
///   workspace_count=<N>
///   ws=<id>|<auth_sha_or_->|<kg_sha_or_->|<k15_sha_or_->|<stage_sha_or_->
///   ...
///   marker_digest_hex=<64-hex SHA-256 over all preceding lines joined by '\n'>
fn format_disk_marker_body(
  instance_id_hex : String,
  default_broker_id : String,
  source_snapshot_digest_hex : String,
  workspaces : Array[FsWorkspaceDigestParity],
) -> String {
  let sb = StringBuilder(capacity=512)
  sb.write_string("format_version=" + FORMAT_VERSION_V030 + "\n")
  sb.write_string("instance_id_hex=" + instance_id_hex + "\n")
  sb.write_string("default_tenant_id=" + DEFAULT_TENANT_ID + "\n")
  sb.write_string("default_broker_id=" + default_broker_id + "\n")
  sb.write_string(
    "source_snapshot_digest_hex=" + source_snapshot_digest_hex + "\n",
  )
  sb.write_string(
    "excluded_legacy_secrets=owner_auth/signing.key,owner_auth/consumed_nonces.json,broker/broker.key,broker/state.json\n",
  )
  sb.write_string("workspace_count=" + workspaces.length().to_string() + "\n")
  for w in workspaces {
    let auth_s = if w.authority_present { w.authority_sha256_hex } else { "-" }
    let kg_s = if w.kg_present { w.kg_sha256_hex } else { "-" }
    let k15_s = if w.k15_present { w.k15_sha256_hex } else { "-" }
    let stg_s = if w.stage_reg_present { w.stage_reg_sha256_hex } else { "-" }
    sb.write_string(
      "ws=" +
      w.workspace_id +
      "|" +
      auth_s +
      "|" +
      kg_s +
      "|" +
      k15_s +
      "|" +
      stg_s +
      "\n",
    )
  }
  sb.to_string()
}

///|
fn encode_disk_cutover_marker(
  instance_id_hex : String,
  default_broker_id : String,
  source_snapshot_digest_hex : String,
  workspaces : Array[FsWorkspaceDigestParity],
) -> (String, String) {
  let body = format_disk_marker_body(
    instance_id_hex, default_broker_id, source_snapshot_digest_hex, workspaces,
  )
  let digest = sha256_hex("dreamscape.fs.cutover.marker.v030|" + body)
  (body + "marker_digest_hex=" + digest + "\n", digest)
}

///|
#derive(Eq, Debug)
struct ParsedDiskMarker {
  instance_id_hex : String
  default_broker_id : String
  source_snapshot_digest_hex : String
  workspaces : Array[FsWorkspaceDigestParity]
  marker_digest_hex : String
}

///|
fn strip_prefix_exact(s : String, prefix : String) -> String? {
  if !s.has_prefix(prefix) {
    return None
  }
  let sc = s.to_array()
  let pc = prefix.to_array()
  let sb = StringBuilder(capacity=sc.length() - pc.length())
  for i = pc.length(); i < sc.length(); i = i + 1 {
    sb.write_char(sc[i])
  }
  Some(sb.to_string())
}

///|
fn parse_and_verify_disk_marker(
  raw_text : String,
) -> Result[ParsedDiskMarker, MigrationError] {
  let lines : Array[String] = []
  for part in raw_text.split("\n") {
    let line = part.to_owned()
    if line.length() > 0 {
      lines.push(line)
    }
  }
  if lines.length() < 8 {
    return Err(
      err_runtime(
        "CORRUPT_CUTOVER_MARKER",
        "On-disk cutover marker is truncated or malformed.",
      ),
    )
  }
  let mut format_ver = ""
  let mut inst_hex = ""
  let mut tenant_id = ""
  let mut broker_id = ""
  let mut snap_digest = ""
  let mut declared_ws_count = -1
  let mut marker_digest = ""
  let workspaces : Array[FsWorkspaceDigestParity] = []
  let body_sb = StringBuilder(capacity=raw_text.length())

  for line in lines {
    match strip_prefix_exact(line, "marker_digest_hex=") {
      Some(d) => marker_digest = d
      None => {
        body_sb.write_string(line)
        body_sb.write_char('\n')
        match strip_prefix_exact(line, "format_version=") {
          Some(v) => format_ver = v
          None =>
            match strip_prefix_exact(line, "instance_id_hex=") {
              Some(v) => inst_hex = v
              None =>
                match strip_prefix_exact(line, "default_tenant_id=") {
                  Some(v) => tenant_id = v
                  None =>
                    match strip_prefix_exact(line, "default_broker_id=") {
                      Some(v) => broker_id = v
                      None =>
                        match
                          strip_prefix_exact(
                            line, "source_snapshot_digest_hex=",
                          ) {
                          Some(v) => snap_digest = v
                          None =>
                            match strip_prefix_exact(line, "workspace_count=") {
                              Some(v) =>
                                match parse_nonneg_int64(v) {
                                  Some(n) => declared_ws_count = n.to_int()
                                  None =>
                                    return Err(
                                      err_runtime(
                                        "CORRUPT_CUTOVER_MARKER",
                                        "Invalid workspace_count in disk marker.",
                                      ),
                                    )
                                }
                              None =>
                                match strip_prefix_exact(line, "ws=") {
                                  Some(v) => {
                                    let fields : Array[String] = []
                                    for f in v.split("|") {
                                      fields.push(f.to_owned())
                                    }
                                    if fields.length() != 5 {
                                      return Err(
                                        err_runtime(
                                          "CORRUPT_CUTOVER_MARKER",
                                          "Malformed workspace parity line in disk marker.",
                                        ),
                                      )
                                    }
                                    let ws_id = fields[0]
                                    if !is_valid_workspace_id(ws_id) {
                                      return Err(
                                        err_runtime(
                                          "CORRUPT_CUTOVER_MARKER",
                                          "Invalid workspace ID in disk marker: " +
                                          ws_id,
                                        ),
                                      )
                                    }
                                    let auth_p = fields[1] != "-"
                                    let kg_p = fields[2] != "-"
                                    let k15_p = fields[3] != "-"
                                    let stg_p = fields[4] != "-"
                                    if (auth_p && !is_valid_sha256_hex(fields[1])) ||
                                      (kg_p && !is_valid_sha256_hex(fields[2])) ||
                                      (k15_p && !is_valid_sha256_hex(fields[3])) ||
                                      (stg_p && !is_valid_sha256_hex(fields[4])) {
                                      return Err(
                                        err_runtime(
                                          "CORRUPT_CUTOVER_MARKER",
                                          "Invalid SHA-256 digest in disk marker for " +
                                          ws_id,
                                        ),
                                      )
                                    }
                                    workspaces.push({
                                      workspace_id: ws_id,
                                      authority_present: auth_p,
                                      authority_sha256_hex: if auth_p {
                                        fields[1]
                                      } else {
                                        ""
                                      },
                                      kg_present: kg_p,
                                      kg_sha256_hex: if kg_p {
                                        fields[2]
                                      } else {
                                        ""
                                      },
                                      k15_present: k15_p,
                                      k15_sha256_hex: if k15_p {
                                        fields[3]
                                      } else {
                                        ""
                                      },
                                      stage_reg_present: stg_p,
                                      stage_reg_sha256_hex: if stg_p {
                                        fields[4]
                                      } else {
                                        ""
                                      },
                                    })
                                  }
                                  None => ()
                                }
                            }
                        }
                    }
                }
            }
        }
      }
    }
  }

  if format_ver != FORMAT_VERSION_V030 ||
    tenant_id != DEFAULT_TENANT_ID ||
    !is_valid_hex128(inst_hex) ||
    !is_valid_sha256_hex(snap_digest) ||
    !is_valid_sha256_hex(marker_digest) ||
    declared_ws_count != workspaces.length() ||
    broker_id.length() == 0 {
    return Err(
      err_runtime(
        "CORRUPT_CUTOVER_MARKER",
        "On-disk v0.3.0 cutover marker failed structural validation.",
      ),
    )
  }
  let recomputed = sha256_hex(
    "dreamscape.fs.cutover.marker.v030|" + body_sb.to_string(),
  )
  if !constant_time_eq_str(recomputed, marker_digest) {
    return Err(
      err_runtime(
        "CORRUPT_CUTOVER_MARKER",
        "On-disk v0.3.0 cutover marker failed SHA-256 integrity verification.",
      ),
    )
  }
  Ok({
    instance_id_hex: inst_hex,
    default_broker_id: broker_id,
    source_snapshot_digest_hex: snap_digest,
    workspaces,
    marker_digest_hex: marker_digest,
  })
}

///|
fn bytes_to_utf8_ascii_text(bs : Bytes) -> String {
  let sb = StringBuilder(capacity=bs.length())
  for i = 0; i < bs.length(); i = i + 1 {
    sb.write_char(Int::unsafe_to_char(bs[i].to_int()))
  }
  sb.to_string()
}

///|
fn sort_strings_lex(items : Array[String]) -> Array[String] {
  let out = items.copy()
  for i = 0; i < out.length(); i = i + 1 {
    for j = i + 1; j < out.length(); j = j + 1 {
      if out[j] < out[i] {
        let tmp = out[i]
        out[i] = out[j]
        out[j] = tmp
      }
    }
  }
  out
}

///|
/// Strict on-disk active format check (`RB-02`, `DMT-021`):
/// - Returns `Ok(V020Active)` when `<state_dir>/format_version.v030.marker` does
///   not exist.
/// - Returns `Ok(V030Active)` ONLY when `<state_dir>/format_version.v030.marker`
///   exists, passes SHA-256 marker integrity verification, AND every migrated
///   workspace artifact recorded in the marker exists under
///   `<state_dir>/tenants/default/workspaces/<ws>/` with exact on-disk SHA-256 parity.
/// - Fails closed (`Err`, exit 1) on marker corruption or tampered/missing artifacts.
pub fn read_active_format_mode_from_disk_strict(
  state_dir : String,
) -> Result[AuthorityFormatMode, MigrationError] {
  if !is_valid_abs_path(state_dir) {
    return Err(
      err_invalid(
        "INVALID_STATE_DIR",
        "State directory must be a clean absolute path.",
      ),
    )
  }
  if !@ramdisk.is_dir(state_dir) {
    return Ok(AuthorityFormatMode::V020Active)
  }
  let marker_abs = state_dir + "/" + FORMAT_MARKER_PATH
  if !@ramdisk.path_exists(marker_abs) {
    return Ok(AuthorityFormatMode::V020Active)
  }
  let raw_bytes = match
    @ramdisk.read_file_confined(state_dir, FORMAT_MARKER_PATH, max_bytes=262_144) {
    Ok(b) => b
    Err(e) => return Err(ramdisk_err_to_migration(e))
  }
  let parsed = match parse_and_verify_disk_marker(bytes_to_utf8_ascii_text(raw_bytes)) {
    Ok(p) => p
    Err(e) => return Err(e)
  }
  for w in parsed.workspaces {
    let base = state_dir + "/tenants/default/workspaces/" + w.workspace_id
    if w.authority_present {
      let actual = match @ramdisk.sha256_file_hex(base + "/authority.sqlite") {
        Ok(h) => h
        Err(_) =>
          return Err(
            err_runtime(
              "MIGRATION_STATE_INCOMPLETE",
              "Missing migrated authority.sqlite on disk for workspace " +
              w.workspace_id,
            ),
          )
      }
      if !constant_time_eq_str(actual, w.authority_sha256_hex) {
        return Err(
          err_runtime(
            "MIGRATION_DIGEST_MISMATCH",
            "On-disk authority.sqlite SHA-256 mismatch for workspace " +
            w.workspace_id,
          ),
        )
      }
    }
    if w.kg_present {
      let actual = match @ramdisk.sha256_file_hex(base + "/kg.sqlite") {
        Ok(h) => h
        Err(_) =>
          return Err(
            err_runtime(
              "MIGRATION_STATE_INCOMPLETE",
              "Missing migrated kg.sqlite on disk for workspace " +
              w.workspace_id,
            ),
          )
      }
      if !constant_time_eq_str(actual, w.kg_sha256_hex) {
        return Err(
          err_runtime(
            "MIGRATION_DIGEST_MISMATCH",
            "On-disk kg.sqlite SHA-256 mismatch for workspace " + w.workspace_id,
          ),
        )
      }
    }
    if w.k15_present {
      let actual = match @ramdisk.sha256_file_hex(base + "/k15_events.json") {
        Ok(h) => h
        Err(_) =>
          return Err(
            err_runtime(
              "MIGRATION_STATE_INCOMPLETE",
              "Missing migrated k15_events.json on disk for workspace " +
              w.workspace_id,
            ),
          )
      }
      if !constant_time_eq_str(actual, w.k15_sha256_hex) {
        return Err(
          err_runtime(
            "MIGRATION_DIGEST_MISMATCH",
            "On-disk k15_events.json SHA-256 mismatch for workspace " +
            w.workspace_id,
          ),
        )
      }
    }
    if w.stage_reg_present {
      let actual = match @ramdisk.sha256_file_hex(base + "/stage.reg") {
        Ok(h) => h
        Err(_) =>
          return Err(
            err_runtime(
              "MIGRATION_STATE_INCOMPLETE",
              "Missing migrated stage.reg on disk for workspace " +
              w.workspace_id,
            ),
          )
      }
      if !constant_time_eq_str(actual, w.stage_reg_sha256_hex) {
        return Err(
          err_runtime(
            "MIGRATION_DIGEST_MISMATCH",
            "On-disk stage.reg SHA-256 mismatch for workspace " + w.workspace_id,
          ),
        )
      }
    }
  }
  Ok(AuthorityFormatMode::V030Active)
}

///|
/// Reconstruct the active Dreamscape authority format mode from disk across
/// process restarts (`RB-02`, `DMT-021`).
pub fn read_active_format_mode_from_disk(
  state_dir : String,
) -> AuthorityFormatMode {
  match read_active_format_mode_from_disk_strict(state_dir) {
    Ok(mode) => mode
    Err(_) =>
      // If a marker exists on disk even when corrupted, treat as non-v0.2.0
      // cutover present so legacy mutation paths fail closed via strict check!
      if is_valid_abs_path(state_dir) &&
        @ramdisk.path_exists(state_dir + "/" + FORMAT_MARKER_PATH) {
        AuthorityFormatMode::V030Active
      } else {
        AuthorityFormatMode::V020Active
      }
  }
}

///|
/// Return `true` when v0.3.0 authority format cutover is active on disk
/// (`<state_dir>/format_version.v030.marker` present & verified, or present and
/// blocking legacy mutations fail-closed). Used directly by `libs/ramdisk/cmd/`
/// to refuse legacy HMAC `--owner-ack` and legacy `--lease` mutations (`RB-02`).
pub fn is_v030_cutover_active_on_disk(state_dir : String) -> Bool {
  read_active_format_mode_from_disk(state_dir) ==
  AuthorityFormatMode::V030Active
}

///|
/// Enforce post-cutover legacy credential refusal directly against the on-disk
/// format cutover marker (`RB-02`, `DMT-021`). Call at the entry of legacy
/// `--owner-ack` and `--lease` mutation paths in `libs/ramdisk/cmd/`.
pub fn enforce_post_cutover_legacy_guard_on_disk(
  state_dir : String,
  credential : MutationCredential,
) -> Result[Unit, MigrationError] {
  let mode = match read_active_format_mode_from_disk_strict(state_dir) {
    Ok(m) => m
    Err(e) => return Err(e)
  }
  if mode != AuthorityFormatMode::V030Active {
    return Ok(())
  }
  match credential {
    LegacyHmacOwnerAck(_, _, _) =>
      Err(
        err_auth(
          "LEGACY_HMAC_REJECTED_POST_CUTOVER",
          "On-disk v0.3.0 format cutover marker is active; legacy HMAC --owner-ack is refused.",
        ),
      )
    LegacyV02Lease(_, _, _) =>
      Err(
        err_lease(
          "LEGACY_LEASE_REJECTED_POST_CUTOVER",
          "On-disk v0.3.0 format cutover marker is active; legacy v0.2.0 --lease is refused.",
        ),
      )
    LegacyHmacAndLease(_, _, _, _) =>
      Err(
        err_auth(
          "LEGACY_HMAC_AND_LEASE_REJECTED_POST_CUTOVER",
          "On-disk v0.3.0 format cutover marker is active; legacy HMAC and legacy lease are refused (exit 3).",
        ),
      )
    X509VerifiedLeaf(_, _, _, _) => Ok(())
  }
}

///|
fn copy_and_verify_confined_file(
  state_dir : String,
  src_rel : String,
  shadow_rel : String,
  target_rel : String,
) -> Result[String, MigrationError] {
  let src_bytes = match
    @ramdisk.read_file_confined(state_dir, src_rel, max_bytes=33_554_432) {
    Ok(b) => b
    Err(e) => return Err(ramdisk_err_to_migration(e))
  }
  let expected_sha = bytes_to_hex(sha256_bytes(src_bytes))

  match
    @ramdisk.write_file_confined(state_dir, shadow_rel, src_bytes, mode=0o600) {
    Ok(_) => ()
    Err(e) => return Err(ramdisk_err_to_migration(e))
  }
  match @ramdisk.fsync_path(state_dir + "/" + shadow_rel) {
    Ok(_) => ()
    Err(e) => return Err(ramdisk_err_to_migration(e))
  }
  let shadow_sha = match @ramdisk.sha256_file_hex(state_dir + "/" + shadow_rel) {
    Ok(h) => h
    Err(e) => return Err(ramdisk_err_to_migration(e))
  }
  if !constant_time_eq_str(shadow_sha, expected_sha) {
    return Err(
      err_runtime(
        "MIGRATION_DIGEST_MISMATCH",
        "Shadow file SHA-256 verification failed for " + shadow_rel,
      ),
    )
  }

  match
    @ramdisk.write_file_confined(state_dir, target_rel, src_bytes, mode=0o600) {
    Ok(_) => ()
    Err(e) => return Err(ramdisk_err_to_migration(e))
  }
  match @ramdisk.fsync_path(state_dir + "/" + target_rel) {
    Ok(_) => ()
    Err(e) => return Err(ramdisk_err_to_migration(e))
  }
  let target_sha = match @ramdisk.sha256_file_hex(state_dir + "/" + target_rel) {
    Ok(h) => h
    Err(e) => return Err(ramdisk_err_to_migration(e))
  }
  if !constant_time_eq_str(target_sha, expected_sha) {
    return Err(
      err_runtime(
        "MIGRATION_DIGEST_MISMATCH",
        "Target file SHA-256 verification failed for " + target_rel,
      ),
    )
  }
  Ok(expected_sha)
}

///|
/// Execute a REAL POSIX filesystem v0.2.0 -> v0.3.0 shadow migration and atomic
/// cutover against `<state_dir>` (`RB-02`, `DMT-021`, `DMT-029`).
///
/// Steps performed on real disk:
/// 1. Reads actual legacy workspace files under `<state_dir>/workspaces/<ws>/`
///    and `<state_dir>/staged/<ws>.reg`.
/// 2. Writes & `fsync`s verified shadow copies under `<state_dir>/.migration_shadow_v030/`
///    and target copies under `<state_dir>/tenants/default/workspaces/<ws>/`,
///    verifying exact on-disk SHA-256 parity (`@ramdisk.sha256_file_hex`).
/// 3. Explicitly EXCLUDES `owner_auth/signing.key`, `owner_auth/consumed_nonces.json`,
///    `broker/broker.key`, and `broker/state.json`, and creates a fresh
///    `tenants/default/broker.json` with zero imported leases.
/// 4. Writes & `fsync`s `<state_dir>/.format_version.v030.marker.tmp`, then
///    atomically renames it to `<state_dir>/format_version.v030.marker` and
///    `fsync`s `<state_dir>`.
pub fn execute_filesystem_shadow_cutover(
  state_dir : String,
  instance_id_hex : String,
  owner_principal : String,
  workspace_ids : Array[String],
  fault_point? : MigrationFaultPoint = MigrationFaultPoint::NoFault,
) -> Result[FsCutoverReceipt, MigrationError] {
  if !is_valid_abs_path(state_dir) || !@ramdisk.is_dir(state_dir) {
    return Err(
      err_invalid(
        "INVALID_SOURCE_STATE_DIR",
        "Source state directory must exist as a clean absolute directory path.",
      ),
    )
  }
  if !is_valid_hex128(instance_id_hex) {
    return Err(
      err_invalid(
        "INVALID_INSTANCE_ID",
        "instance_id_hex must be 32 lowercase hex characters.",
      ),
    )
  }
  if owner_principal.length() == 0 {
    return Err(
      err_auth(
        "OWNER_PRINCIPAL_REQUIRED",
        "Filesystem cutover requires an authenticated owner principal.",
      ),
    )
  }
  if @ramdisk.path_exists(state_dir + "/" + FORMAT_MARKER_PATH) {
    return Err(
      err_auth(
        "CUTOVER_ALREADY_ACTIVE",
        "On-disk v0.3.0 format cutover marker already exists in " + state_dir,
      ),
    )
  }

  // Discover workspaces on disk if not explicitly specified.
  let raw_ws_ids : Array[String] = if workspace_ids.length() > 0 {
    workspace_ids.copy()
  } else {
    match @ramdisk.list_dir_confined(state_dir, rel_dir="workspaces") {
      Ok(entries) => {
        let found : Array[String] = []
        for entry in entries {
          if is_valid_workspace_id(entry) &&
            @ramdisk.is_dir(state_dir + "/workspaces/" + entry) {
            found.push(entry)
          }
        }
        found
      }
      Err(e) => return Err(ramdisk_err_to_migration(e))
    }
  }
  if raw_ws_ids.length() == 0 {
    return Err(
      err_invalid(
        "EMPTY_LEGACY_SNAPSHOT",
        "No legacy workspaces found under " + state_dir + "/workspaces",
      ),
    )
  }
  let sorted_ws_ids = sort_strings_lex(raw_ws_ids)
  let seen_ws : Map[String, Bool] = Map([])
  for ws_id in sorted_ws_ids {
    if !is_valid_workspace_id(ws_id) {
      return Err(
        err_invalid("INVALID_WORKSPACE_ID", "Invalid workspace ID: " + ws_id),
      )
    }
    if seen_ws.get(ws_id) is Some(_) {
      return Err(
        err_invalid(
          "DUPLICATE_WORKSPACE_ID",
          "Duplicate workspace ID in cutover list: " + ws_id,
        ),
      )
    }
    if !@ramdisk.is_dir(state_dir + "/workspaces/" + ws_id) {
      return Err(
        err_invalid(
          "LEGACY_WORKSPACE_NOT_FOUND",
          "Legacy workspace directory missing on disk: " + ws_id,
        ),
      )
    }
    seen_ws.set(ws_id, true)
  }

  // Record legacy secret files present in v0.2.0 source (explicitly excluded from v0.3.0!).
  let excluded_detected : Array[String] = []
  let forbidden_legacy_paths = [
    "owner_auth/signing.key",
    "owner_auth/consumed_nonces.json",
    "broker/broker.key",
    "broker/state.json",
  ]
  for fp in forbidden_legacy_paths {
    if @ramdisk.path_exists(state_dir + "/" + fp) {
      excluded_detected.push(fp)
    }
  }

  // Create shadow & target parent directories on disk (`0700`).
  for rel_dir in [
    SHADOW_ROOT_DIR,
    SHADOW_ROOT_DIR + "/tenants",
    SHADOW_ROOT_DIR + "/tenants/default",
    SHADOW_ROOT_DIR + "/tenants/default/workspaces",
    "tenants",
    "tenants/default",
    "tenants/default/workspaces",
  ] {
    match @ramdisk.mkdir_confined(state_dir, rel_dir, mode=0o700) {
      Ok(_) => ()
      Err(e) => return Err(ramdisk_err_to_migration(e))
    }
  }

  let parity_rows : Array[FsWorkspaceDigestParity] = []
  let snap_sb = StringBuilder(capacity=512)
  snap_sb.write_string("dreamscape.fs.v02.snapshot.v1|")
  let mut verified_files = 0

  for i = 0; i < sorted_ws_ids.length(); i = i + 1 {
    let ws_id = sorted_ws_ids[i]
    let sh_ws_dir = SHADOW_ROOT_DIR + "/tenants/default/workspaces/" + ws_id
    let dst_ws_dir = "tenants/default/workspaces/" + ws_id
    match @ramdisk.mkdir_confined(state_dir, sh_ws_dir, mode=0o700) {
      Ok(_) => ()
      Err(e) => return Err(ramdisk_err_to_migration(e))
    }
    match @ramdisk.mkdir_confined(state_dir, dst_ws_dir, mode=0o700) {
      Ok(_) => ()
      Err(e) => return Err(ramdisk_err_to_migration(e))
    }

    let (auth_present, auth_sha) = if @ramdisk.is_file(
        state_dir + "/workspaces/" + ws_id + "/authority.sqlite",
      ) {
      let h = match
        copy_and_verify_confined_file(
          state_dir,
          "workspaces/" + ws_id + "/authority.sqlite",
          sh_ws_dir + "/authority.sqlite",
          dst_ws_dir + "/authority.sqlite",
        ) {
        Ok(s) => s
        Err(e) => return Err(e)
      }
      verified_files = verified_files + 1
      (true, h)
    } else {
      (false, "")
    }

    let (kg_present, kg_sha) = if @ramdisk.is_file(
        state_dir + "/workspaces/" + ws_id + "/kg.sqlite",
      ) {
      let h = match
        copy_and_verify_confined_file(
          state_dir,
          "workspaces/" + ws_id + "/kg.sqlite",
          sh_ws_dir + "/kg.sqlite",
          dst_ws_dir + "/kg.sqlite",
        ) {
        Ok(s) => s
        Err(e) => return Err(e)
      }
      verified_files = verified_files + 1
      (true, h)
    } else {
      (false, "")
    }

    let (k15_present, k15_sha) = if @ramdisk.is_file(
        state_dir + "/workspaces/" + ws_id + "/k15_events.json",
      ) {
      let h = match
        copy_and_verify_confined_file(
          state_dir,
          "workspaces/" + ws_id + "/k15_events.json",
          sh_ws_dir + "/k15_events.json",
          dst_ws_dir + "/k15_events.json",
        ) {
        Ok(s) => s
        Err(e) => return Err(e)
      }
      verified_files = verified_files + 1
      (true, h)
    } else {
      // Materialize anchored epoch-0 K15 genesis on disk for legacy workspaces without k15_events.json.
      let genesis_holder = "default-owner-genesis"
      let genesis_anchor = compute_k15_genesis_anchor(
        instance_id_hex, DEFAULT_TENANT_ID, ws_id, genesis_holder,
      )
      let genesis_json = json_kv_obj([
        ("format_version", json_quote(FORMAT_VERSION_V030)),
        ("tenant_id", json_quote(DEFAULT_TENANT_ID)),
        ("workspace_id", json_quote(ws_id)),
        ("parent_hash", json_quote(K15_GENESIS_PARENT_SENTINEL)),
        ("holder_id", json_quote(genesis_holder)),
        ("holder_epoch", "0"),
        ("durable_anchor_head_hash", json_quote(genesis_anchor)),
      ])
      let gen_bytes = str_to_utf8(genesis_json)
      let gen_sha = bytes_to_hex(sha256_bytes(gen_bytes))
      match
        @ramdisk.write_file_confined(
          state_dir,
          sh_ws_dir + "/k15_events.json",
          gen_bytes,
          mode=0o600,
        ) {
        Ok(_) => ()
        Err(e) => return Err(ramdisk_err_to_migration(e))
      }
      match
        @ramdisk.write_file_confined(
          state_dir,
          dst_ws_dir + "/k15_events.json",
          gen_bytes,
          mode=0o600,
        ) {
        Ok(_) => ()
        Err(e) => return Err(ramdisk_err_to_migration(e))
      }
      match @ramdisk.fsync_path(state_dir + "/" + dst_ws_dir + "/k15_events.json") {
        Ok(_) => ()
        Err(e) => return Err(ramdisk_err_to_migration(e))
      }
      verified_files = verified_files + 1
      (true, gen_sha)
    }

    let (stage_present, stage_sha) = if @ramdisk.is_file(
        state_dir + "/staged/" + ws_id + ".reg",
      ) {
      let h = match
        copy_and_verify_confined_file(
          state_dir,
          "staged/" + ws_id + ".reg",
          sh_ws_dir + "/stage.reg",
          dst_ws_dir + "/stage.reg",
        ) {
        Ok(s) => s
        Err(e) => return Err(e)
      }
      verified_files = verified_files + 1
      (true, h)
    } else {
      (false, "")
    }

    snap_sb.write_string(
      ws_id + ":" + auth_sha + ":" + kg_sha + ":" + k15_sha + ":" + stage_sha + "|",
    )
    parity_rows.push({
      workspace_id: ws_id,
      authority_present: auth_present,
      authority_sha256_hex: auth_sha,
      kg_present,
      kg_sha256_hex: kg_sha,
      k15_present,
      k15_sha256_hex: k15_sha,
      stage_reg_present: stage_present,
      stage_reg_sha256_hex: stage_sha,
    })

    match fault_point {
      FailDuringWorkspaceImport(stop_idx) =>
        if i == stop_idx {
          return Err(
            err_runtime(
              "CRASH_INJECTED_DURING_IMPORT",
              "Simulated on-disk crash mid-import after workspace index " +
              i.to_string() +
              "; format_version.v030.marker NOT published.",
            ),
          )
        }
      _ => ()
    }
  }

  // Write fresh default-tenant broker metadata (zero legacy leases / zero HMAC keys!).
  let snap_digest = sha256_hex(snap_sb.to_string())
  let default_broker_id = "broker-default-" +
    sha256_hex("dreamscape.fs.broker|" + instance_id_hex + "|" + snap_digest)
  let broker_json = json_kv_obj([
    ("tenant_id", json_quote(DEFAULT_TENANT_ID)),
    ("broker_id", json_quote(default_broker_id)),
    ("lifecycle_epoch", "0"),
    ("active_leases", "[]"),
    ("migrated_by", json_quote(owner_principal)),
  ])
  match
    @ramdisk.write_file_confined(
      state_dir,
      "tenants/default/broker.json",
      str_to_utf8(broker_json),
      mode=0o600,
    ) {
    Ok(_) => ()
    Err(e) => return Err(ramdisk_err_to_migration(e))
  }
  match @ramdisk.fsync_path(state_dir + "/tenants/default/broker.json") {
    Ok(_) => ()
    Err(e) => return Err(ramdisk_err_to_migration(e))
  }

  // Verify ZERO prohibited legacy secret files were copied into tenants/default/.
  for forbidden in [
    "tenants/default/signing.key",
    "tenants/default/broker.key",
    "tenants/default/consumed_nonces.json",
    "tenants/default/owner_auth",
  ] {
    if @ramdisk.path_exists(state_dir + "/" + forbidden) {
      return Err(
        err_runtime(
          "SECRET_LEAK_DETECTED",
          "Prohibited legacy secret path found inside tenants/default/: " +
          forbidden,
        ),
      )
    }
  }

  // Write & fsync temporary cutover marker BEFORE atomic rename.
  let (marker_text, marker_digest) = encode_disk_cutover_marker(
    instance_id_hex, default_broker_id, snap_digest, parity_rows,
  )
  match
    @ramdisk.write_file_confined(
      state_dir,
      FORMAT_MARKER_TMP_PATH,
      str_to_utf8(marker_text),
      mode=0o600,
    ) {
    Ok(_) => ()
    Err(e) => return Err(ramdisk_err_to_migration(e))
  }
  match @ramdisk.fsync_path(state_dir + "/" + FORMAT_MARKER_TMP_PATH) {
    Ok(_) => ()
    Err(e) => return Err(ramdisk_err_to_migration(e))
  }

  if fault_point == FailAfterMarkerTempWriteBeforeAtomicRename {
    return Err(
      err_runtime(
        "CRASH_INJECTED_BEFORE_ATOMIC_RENAME",
        "Simulated on-disk crash after temp marker fsync before atomic rename; v0.2.0 remains active.",
      ),
    )
  }

  // Atomic cutover: rename .format_version.v030.marker.tmp -> format_version.v030.marker + fsync parent dir!
  match
    @ramdisk.rename_confined(
      state_dir, FORMAT_MARKER_TMP_PATH, FORMAT_MARKER_PATH,
    ) {
    Ok(_) => ()
    Err(e) => return Err(ramdisk_err_to_migration(e))
  }
  match @ramdisk.fsync_path(state_dir) {
    Ok(_) => ()
    Err(e) => return Err(ramdisk_err_to_migration(e))
  }

  if fault_point == FailAfterAtomicRenameBeforeCleanup {
    return Err(
      err_runtime(
        "CRASH_INJECTED_AFTER_ATOMIC_RENAME",
        "Simulated on-disk crash immediately after atomic rename; v0.3.0 marker is durable on disk.",
      ),
    )
  }

  Ok({
    state_dir,
    active_mode: AuthorityFormatMode::V030Active,
    instance_id_hex,
    marker_path: state_dir + "/" + FORMAT_MARKER_PATH,
    marker_digest_hex: marker_digest,
    source_snapshot_digest_hex: snap_digest,
    default_broker_id,
    workspaces: parity_rows,
    excluded_legacy_secret_files_detected: excluded_detected,
    verified_files_count: verified_files,
  })
}

///|
/// Reconcile an on-disk state directory across a crash or process restart
/// (`RB-02`, `DMT-021`). Cleans orphaned temp markers, verifies the active
/// `format_version.v030.marker` SHA-256 and EVERY migrated workspace file's
/// on-disk SHA-256 parity, and fails closed if any file was tampered or lost.
pub fn recover_filesystem_cutover(
  state_dir : String,
) -> Result[FsRecoveryReport, MigrationError] {
  if !is_valid_abs_path(state_dir) || !@ramdisk.is_dir(state_dir) {
    return Err(
      err_invalid(
        "INVALID_STATE_DIR",
        "Recovery requires an existing clean absolute state directory.",
      ),
    )
  }
  let mut orphan_cleaned = false
  if @ramdisk.path_exists(state_dir + "/" + FORMAT_MARKER_TMP_PATH) {
    match
      @ramdisk.unlink_confined(
        state_dir,
        FORMAT_MARKER_TMP_PATH,
        ignore_missing=true,
      ) {
      Ok(_) => orphan_cleaned = true
      Err(e) => return Err(ramdisk_err_to_migration(e))
    }
  }
  let mode = match read_active_format_mode_from_disk_strict(state_dir) {
    Ok(m) => m
    Err(e) => return Err(e)
  }
  match mode {
    AuthorityFormatMode::V020Active => {
      let resumable = @ramdisk.is_dir(state_dir + "/" + SHADOW_ROOT_DIR)
      Ok({
        state_dir,
        active_mode: AuthorityFormatMode::V020Active,
        cutover_complete: false,
        orphan_temp_marker_cleaned: orphan_cleaned,
        shadow_resumable: resumable,
        verified_workspace_count: 0,
        verified_file_count: 0,
        marker_digest_hex: "",
      })
    }
    AuthorityFormatMode::V030Active => {
      let raw_bytes = match
        @ramdisk.read_file_confined(
          state_dir,
          FORMAT_MARKER_PATH,
          max_bytes=262_144,
        ) {
        Ok(b) => b
        Err(e) => return Err(ramdisk_err_to_migration(e))
      }
      let parsed = match
        parse_and_verify_disk_marker(bytes_to_utf8_ascii_text(raw_bytes)) {
        Ok(p) => p
        Err(e) => return Err(e)
      }
      let mut file_count = 0
      for w in parsed.workspaces {
        if w.authority_present {
          file_count = file_count + 1
        }
        if w.kg_present {
          file_count = file_count + 1
        }
        if w.k15_present {
          file_count = file_count + 1
        }
        if w.stage_reg_present {
          file_count = file_count + 1
        }
      }
      Ok({
        state_dir,
        active_mode: AuthorityFormatMode::V030Active,
        cutover_complete: true,
        orphan_temp_marker_cleaned: orphan_cleaned,
        shadow_resumable: false,
        verified_workspace_count: parsed.workspaces.length(),
        verified_file_count: file_count,
        marker_digest_hex: parsed.marker_digest_hex,
      })
    }
  }
}

///|
/// Production on-disk post-cutover mutation gate (`RB-02`, `DMT-021`):
/// Checks the real on-disk `format_version.v030.marker`, refuses legacy HMAC
/// `--owner-ack` (exit 3) and legacy `--lease` (exit 5), and verifies X.509
/// chains + PureEdDSA PoP strictly against `verifier_ctx` (ZERO caller Booleans!).
pub fn admit_mutation_on_disk(
  state_dir : String,
  verifier_ctx : @pki.VerifierTrustContext,
  revoked_cert_sha256 : Map[String, Bool],
  credential : MutationCredential,
  tenant_id : String,
  workspace_id : String,
  action : String,
  required_cap : UInt64,
  now_ms : Int64,
) -> Result[@pki.VerifiedChain, MigrationError] {
  match enforce_post_cutover_legacy_guard_on_disk(state_dir, credential) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  if !is_v030_cutover_active_on_disk(state_dir) {
    return Err(
      err_runtime(
        "V030_NOT_ACTIVE",
        "On-disk v0.3.0 format cutover marker is not active in " + state_dir,
      ),
    )
  }
  match credential {
    X509VerifiedLeaf(chain_ders, pop_payload, pop_signature, _lease_id) => {
      let verified = match
        verifier_ctx.verify_chain(
          chain_ders,
          now_ms / 1000L,
          expected_target_role=Some(@pki.PkiRole::Session),
        ) {
        Ok(v) => v
        Err(e) => return Err(pki_err_to_migration(e))
      }
      if revoked_cert_sha256.get(verified.leaf.der_sha256_hex) is Some(true) {
        return Err(
          err_auth(
            "X509_CERT_REVOKED",
            "Presenting certificate has been revoked.",
          ),
        )
      }
      let expected_prefix = str_to_utf8(
        "dreamscape.mutation.v030|" +
        len_prefixed(tenant_id) +
        "|" +
        len_prefixed(workspace_id) +
        "|" +
        len_prefixed(action) +
        "|",
      )
      if !bytes_has_prefix(pop_payload, expected_prefix) {
        return Err(
          err_auth(
            "X509_POP_TARGET_MISMATCH",
            "Signed PoP payload does not bind concrete (tenant, workspace, action).",
          ),
        )
      }
      let preimage = match
        @pki.build_domain_preimage(@pki.DOMAIN_REQUEST_V1, pop_payload) {
        Ok(p) => p
        Err(e) => return Err(pki_err_to_migration(e))
      }
      match
        @pki.ed25519_verify_strict(
          verified.leaf.public_key,
          preimage,
          pop_signature,
        ) {
        Ok(_) => ()
        Err(e) => return Err(pki_err_to_migration(e))
      }
      let scope = verified.to_contract_scope_for_target(
        tenant_id,
        Some(workspace_id),
        @pki.ResourceKind::Workspace,
      )
      if scope.tenant_id != tenant_id ||
        (scope.capability_mask & required_cap) != required_cap {
        return Err(
          err_auth(
            "X509_CAPABILITY_DENIED",
            "Verified X.509 chain does not authorize required capability on target workspace.",
          ),
        )
      }
      Ok(verified)
    }
    _ =>
      Err(
        err_auth(
          "LEGACY_CREDENTIAL_REJECTED_POST_CUTOVER",
          "Legacy credentials are rejected post-cutover.",
        ),
      )
  }
}
