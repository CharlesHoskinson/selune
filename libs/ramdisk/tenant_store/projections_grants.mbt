///|
/// Verified Non-Tier-0 Tenant Projection Hydration with SSD Fallback (`DMT-012`)
/// and Revision-Bound Cross-Tenant Read Grants (`DMT-013`).

///|
/// Authoritative row stored in a tenant's private SSD authority database.
#derive(Eq, Debug)
pub(all) struct AuthorityContextRow {
  row_id : String
  tier : @ramdisk.ContextTier
  trust_class : @ramdisk.TrustClass
  record_kind : String
  title : String
  body : String
  source_rev : String
}

///|
/// Filtered non-Tier-0 row materialized in an immutable published projection.
#derive(Eq, Debug)
pub(all) struct ProjectedContextRow {
  row_id : String
  tier : Int
  trust_class : String
  record_kind : String
  title : String
  body : String
  source_rev : String
}

///|
/// Metadata record for one published immutable non-Tier-0 projection revision.
#derive(Eq, Debug)
pub(all) struct PublishedProjectionRecord {
  publication_id : String
  tenant_id : String
  workspace_id : String
  generation : Int64
  projection_digest : String
  ssd_path : String
  ssd_sha256 : String
  ram_rel_path : String?
  ram_sha256 : String?
  row_count : Int
  size_bytes : Int64
  storage_origin : @ramdisk.StorageOrigin
  fallback_reason : String
  retired : Bool
}

///|
/// Result of opening/reading a verified projection (same-tenant or via grant).
#derive(Eq, Debug)
pub(all) struct ProjectionReadResult {
  publication_id : String
  tenant_id : String
  workspace_id : String
  generation : Int64
  projection_digest : String
  storage_origin : @ramdisk.StorageOrigin
  fallback_reason : String
  rows : Array[ProjectedContextRow]
  total_rows : Int
  page_offset : Int
  page_limit : Int
}

///|
/// Returns `true` iff a record kind discloses private authority, receipts, or
/// Tier-0-derived secrets and MUST NEVER enter a hydrated or shared projection.
pub fn is_forbidden_projection_kind(kind : String) -> Bool {
  kind == "receipt" ||
  kind == "audit_receipt" ||
  kind == "authority_secret" ||
  kind == "tier0_authority" ||
  kind == "tier0_derived" ||
  kind == "private_key" ||
  kind == "vault_secret" ||
  kind == "revocation_secret"
}

///|
/// Predicate defining the strict non-Tier-0 projection admission filter (`DMT-012`).
pub fn is_row_projection_eligible(row : AuthorityContextRow) -> Bool {
  row.tier != @ramdisk.Tier0Authority &&
  row.trust_class != @ramdisk.OwnerAuthenticated &&
  !is_forbidden_projection_kind(row.record_kind)
}

///|
/// Initializes a tenant workspace's private SSD authority database containing
/// both Tier-0/receipt tables and non-Tier-0 context rows (`DMT-012`).
pub fn init_workspace_authority_db(
  db_path : String,
) -> Result[Unit, TenantStoreError] {
  let parent = @ramdisk.parent_dir(db_path)
  if parent.length() > 0 && parent != "." {
    match @ramdisk.mkdir_p(parent, mode=0o700) {
      Err(e) => return Err(ts_from_ramdisk_err(e))
      Ok(_) => ()
    }
  }
  let db = match @ramdisk.sql_open(db_path, read_only=false) {
    Err(e) => return Err(ts_from_ramdisk_err(e))
    Ok(d) => d
  }
  defer db.close()
  match configure_durable_wal_db(db) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let schema_sql =
    #|CREATE TABLE IF NOT EXISTS authority_rows (
    #|  row_id TEXT PRIMARY KEY,
    #|  tier INTEGER NOT NULL,
    #|  trust_class TEXT NOT NULL,
    #|  record_kind TEXT NOT NULL,
    #|  title TEXT NOT NULL,
    #|  body TEXT NOT NULL,
    #|  source_rev TEXT NOT NULL
    #|);
    #|CREATE TABLE IF NOT EXISTS authority_receipts (
    #|  receipt_id TEXT PRIMARY KEY,
    #|  tenant_id TEXT NOT NULL,
    #|  workspace_id TEXT NOT NULL,
    #|  sequence INTEGER NOT NULL,
    #|  action TEXT NOT NULL,
    #|  request_digest_hex TEXT NOT NULL,
    #|  outcome_code INTEGER NOT NULL
    #|);
  match db.exec(schema_sql) {
    Err(e) => Err(ts_from_ramdisk_err(e))
    Ok(_) => Ok(())
  }
}

///|
/// Inserts or updates a row in the private SSD authority DB (Tier 0..3 or receipt).
pub fn upsert_authority_row(
  authority_db_path : String,
  row : AuthorityContextRow,
) -> Result[Unit, TenantStoreError] {
  let db = match @ramdisk.sql_open(authority_db_path, read_only=false) {
    Err(e) => return Err(ts_from_ramdisk_err(e))
    Ok(d) => d
  }
  defer db.close()
  match configure_durable_wal_db(db) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let st = match
    db.prepare(
      "INSERT OR REPLACE INTO authority_rows(row_id, tier, trust_class, record_kind, title, body, source_rev) VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7);",
    ) {
    Err(e) => return Err(ts_from_ramdisk_err(e))
    Ok(s) => s
  }
  defer st.finalize()
  match bind_text_checked(st, 1, row.row_id, "upsert_authority_row") {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match
    bind_int64_checked(st, 2, row.tier.to_int().to_int64(), "upsert_authority_row") {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match bind_text_checked(st, 3, row.trust_class.label(), "upsert_authority_row") {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match bind_text_checked(st, 4, row.record_kind, "upsert_authority_row") {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match bind_text_checked(st, 5, row.title, "upsert_authority_row") {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match bind_text_checked(st, 6, row.body, "upsert_authority_row") {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match bind_text_checked(st, 7, row.source_rev, "upsert_authority_row") {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  exec_stmt_done(db, st, "upsert_authority_row")
}

///|
/// Records a private authority audit receipt in the workspace SSD authority DB
/// (never eligible for hydrated or cross-tenant projections).
pub fn record_private_authority_receipt(
  authority_db_path : String,
  receipt : @contracts.ScopedAuditReceipt,
) -> Result[Unit, TenantStoreError] {
  let db = match @ramdisk.sql_open(authority_db_path, read_only=false) {
    Err(e) => return Err(ts_from_ramdisk_err(e))
    Ok(d) => d
  }
  defer db.close()
  match configure_durable_wal_db(db) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let st = match
    db.prepare(
      "INSERT OR REPLACE INTO authority_receipts(receipt_id, tenant_id, workspace_id, sequence, action, request_digest_hex, outcome_code) VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7);",
    ) {
    Err(e) => return Err(ts_from_ramdisk_err(e))
    Ok(s) => s
  }
  defer st.finalize()
  match bind_text_checked(st, 1, receipt.receipt_id, "record_private_receipt") {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match bind_text_checked(st, 2, receipt.tenant_id, "record_private_receipt") {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match bind_text_checked(st, 3, receipt.workspace_id, "record_private_receipt") {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match bind_int64_checked(st, 4, receipt.sequence, "record_private_receipt") {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match bind_text_checked(st, 5, receipt.action, "record_private_receipt") {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match
    bind_text_checked(
      st,
      6,
      receipt.request_digest_hex,
      "record_private_receipt",
    ) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match
    bind_int64_checked(
      st,
      7,
      receipt.outcome_code.to_int64(),
      "record_private_receipt",
    ) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  exec_stmt_done(db, st, "record_private_authority_receipt")
}

///|
/// Computes canonical domain-separated SHA-256 over sorted projected non-Tier-0 rows.
pub fn compute_projection_rows_digest(
  tenant_id : String,
  workspace_id : String,
  generation : Int64,
  rows : Array[ProjectedContextRow],
) -> String {
  let sb = StringBuilder()
  sb.write_string("dreamscape.projection.v1\n")
  write_lp(sb, "tenant_id", tenant_id)
  write_lp(sb, "workspace_id", workspace_id)
  write_lp(sb, "generation", generation.to_string())
  write_lp(sb, "row_count", rows.length().to_string())
  for r in rows {
    write_lp(sb, "row_id", r.row_id)
    write_lp(sb, "tier", r.tier.to_string())
    write_lp(sb, "trust_class", r.trust_class)
    write_lp(sb, "record_kind", r.record_kind)
    write_lp(sb, "title", r.title)
    write_lp(sb, "body", r.body)
    write_lp(sb, "source_rev", r.source_rev)
  }
  @ramdisk.sha256_hex(sb.to_string())
}

///|
/// Audits an opened projection SQLite DB to prove ZERO Tier-0 rows, ZERO
/// `owner_authenticated` rows, ZERO receipt rows, and ZERO private authority
/// tables exist, returning the recomputed canonical digest (`DMT-012`).
pub fn verify_projection_db_clean(
  db : @ramdisk.SqlDb,
  expected_tenant : String,
  expected_workspace : String,
  expected_generation : Int64,
  expected_digest : String?,
) -> Result[(String, Array[ProjectedContextRow]), TenantStoreError] {
  // 1. Refuse any private authority or receipt table inside a projection DB.
  match
    db.prepare(
      "SELECT name FROM sqlite_master WHERE type='table' AND (name LIKE 'authority_%' OR name LIKE '%receipt%' OR name LIKE 'tier0_%');",
    ) {
    Err(e) => return Err(ts_from_ramdisk_err(e))
    Ok(st) => {
      defer st.finalize()
      match step_row_or_done(db, st, "verify_projection_tables") {
        Err(e) => return Err(e)
        Ok(true) =>
          return Err(
            ts_err(
              @contracts.AuthorizationDenied,
              "TIER0_PROJECTION_VIOLATION",
              "forbidden private table found in projection: " + st.col_text(0),
            ),
          )
        Ok(false) => ()
      }
    }
  }
  // 2. Verify metadata binding to exact tenant, workspace, and generation.
  let meta_digest = match
    db.prepare(
      "SELECT tenant_id, workspace_id, generation, projection_digest FROM projection_meta LIMIT 1;",
    ) {
    Err(e) => return Err(ts_from_ramdisk_err(e))
    Ok(st) => {
      defer st.finalize()
      if st.step() != @ramdisk.SQLITE_ROW {
        return Err(
          ts_err(
            @contracts.RuntimeUnavailable,
            "PROJECTION_META_MISSING",
            "projection_meta row missing",
          ),
        )
      }
      let t = st.col_text(0)
      let w = st.col_text(1)
      let g = st.col_int64(2)
      let d = st.col_text(3)
      if t != expected_tenant || w != expected_workspace || g != expected_generation {
        return Err(
          ts_err(
            @contracts.AuthorizationDenied,
            "PROJECTION_IDENTITY_MISMATCH",
            "projection metadata does not match expected tenant/workspace/generation",
          ),
        )
      }
      d
    }
  }
  // 3. Scan every projected row, rejecting any Tier 0, OwnerAuthenticated, or receipt row.
  let rows : Array[ProjectedContextRow] = []
  match
    db.prepare(
      "SELECT row_id, tier, trust_class, record_kind, title, body, source_rev FROM projected_rows ORDER BY row_id ASC;",
    ) {
    Err(e) => return Err(ts_from_ramdisk_err(e))
    Ok(st) => {
      defer st.finalize()
      while true {
        let rc = st.step()
        if rc == @ramdisk.SQLITE_ROW {
          let tier = st.col_int64(1).to_int()
          let tc = st.col_text(2)
          let rk = st.col_text(3)
          if tier <= 0 ||
            tc == "owner_authenticated" ||
            is_forbidden_projection_kind(rk) {
            return Err(
              ts_err(
                @contracts.AuthorizationDenied,
                "TIER0_PROJECTION_VIOLATION",
                "Tier-0 or receipt row leaked into projection",
              ),
            )
          }
          rows.push({
            row_id: st.col_text(0),
            tier,
            trust_class: tc,
            record_kind: rk,
            title: st.col_text(4),
            body: st.col_text(5),
            source_rev: st.col_text(6),
          })
        } else if rc == @ramdisk.SQLITE_DONE {
          break
        } else {
          return Err(
            ts_err(
              @contracts.RuntimeUnavailable,
              "STORAGE_ERROR",
              "failed scanning projected_rows: " + db.errmsg(),
            ),
          )
        }
      }
    }
  }
  let recomputed = compute_projection_rows_digest(
    expected_tenant,
    expected_workspace,
    expected_generation,
    rows,
  )
  if !@ramdisk.constant_time_eq_str(recomputed, meta_digest) {
    return Err(
      ts_err(
        @contracts.RuntimeUnavailable,
        "PROJECTION_DIGEST_MISMATCH",
        "recomputed projection digest does not match projection_meta",
      ),
    )
  }
  match expected_digest {
    Some(exp) =>
      if !@ramdisk.constant_time_eq_str(recomputed, exp) {
        return Err(
          ts_err(
            @contracts.RuntimeUnavailable,
            "PROJECTION_DIGEST_MISMATCH",
            "recomputed projection digest does not match authoritative record",
          ),
        )
      }
    None => ()
  }
  Ok((recomputed, rows))
}

///|
/// Hydrates a filtered non-Tier-0 projection from the tenant's private SSD
/// authority DB into a portable SSD snapshot AND, when the tenant's registered
/// tmpfs mount is healthy and below 80% block/inode cutover, publishes a
/// sealed `0400` tmpfs projection (`DMT-012`).
pub fn hydrate_tenant_projection(
  state_dir : String,
  expected_instance_hex : String,
  caller : CallerIdentity,
  tenant_id : String,
  workspace_id : String,
  registered_uid : Int,
  generation : Int64,
  mount_reg : TenantMountRegistration?,
  quotas : QuotaLedger,
  session_id : String,
  now_ms : Int64,
  revoked_certs : Map[String, Bool],
  probe? : MountTelemetryProbe = MountTelemetryProbe::live(),
) -> Result[PublishedProjectionRecord, TenantStoreError] {
  match
    authorize_tenant_caller(
      caller,
      expected_instance_hex,
      tenant_id,
      Some(workspace_id),
      Some(registered_uid),
      @contracts.CAP_CONTEXT_HYDRATE_PUBLISH,
      now_ms,
      revoked_certs,
    ) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  if session_id != caller.session_id {
    return Err(
      ts_err(
        @contracts.AuthorizationDenied,
        "SESSION_ID_MISMATCH",
        "quota session_id must match authenticated caller.session_id",
      ),
    )
  }
  match
    quotas.ensure_session_limits(
      tenant_id,
      caller.session_id,
      caller.scope.limits,
      strict_leaf=caller.scope.role == @contracts.SessionLeaf,
    ) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match
    quotas.check_admit(tenant_id, caller.session_id, {
      ..ResourceDelta::zero(),
      bytes: 4_096L,
      inodes: 1L,
    }) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let ws_dir = match workspace_ssd_dir(state_dir, tenant_id, workspace_id) {
    Err(e) => return Err(e)
    Ok(p) => p
  }
  let authority_db_path = @ramdisk.path_join(ws_dir, "authority.sqlite")
  if !@ramdisk.is_file(authority_db_path) {
    return Err(
      ts_err(
        @contracts.RuntimeUnavailable,
        "AUTHORITY_DB_MISSING",
        "private SSD authority database not found",
      ),
    )
  }
  // 1. Read ONLY non-Tier-0, non-OwnerAuthenticated, non-receipt rows on private SSD.
  let filtered : Array[ProjectedContextRow] = []
  let auth_db = match @ramdisk.sql_open(authority_db_path, read_only=true) {
    Err(e) => return Err(ts_from_ramdisk_err(e))
    Ok(d) => d
  }
  match
    auth_db.prepare(
      "SELECT row_id, tier, trust_class, record_kind, title, body, source_rev FROM authority_rows WHERE tier > 0 AND trust_class != 'owner_authenticated' ORDER BY row_id ASC;",
    ) {
    Err(e) => {
      auth_db.close()
      return Err(ts_from_ramdisk_err(e))
    }
    Ok(st) => {
      while true {
        let rc = st.step()
        if rc == @ramdisk.SQLITE_ROW {
          let rk = st.col_text(3)
          if !is_forbidden_projection_kind(rk) {
            filtered.push({
              row_id: st.col_text(0),
              tier: st.col_int64(1).to_int(),
              trust_class: st.col_text(2),
              record_kind: rk,
              title: st.col_text(4),
              body: st.col_text(5),
              source_rev: st.col_text(6),
            })
          }
        } else if rc == @ramdisk.SQLITE_DONE {
          break
        } else {
          st.finalize()
          auth_db.close()
          return Err(
            ts_err(
              @contracts.RuntimeUnavailable,
              "STORAGE_ERROR",
              "failed reading authority_rows",
            ),
          )
        }
      }
      st.finalize()
    }
  }
  auth_db.close()

  let digest = compute_projection_rows_digest(
    tenant_id,
    workspace_id,
    generation,
    filtered,
  )
  let ssd_proj_dir = @ramdisk.path_join(ws_dir, "projections")
  match @ramdisk.mkdir_p(ssd_proj_dir, mode=0o700) {
    Err(e) => return Err(ts_from_ramdisk_err(e))
    Ok(_) => ()
  }
  let ssd_proj_name = "projection_gen" + generation.to_string() + ".sqlite"
  let ssd_proj_path = @ramdisk.path_join(ssd_proj_dir, ssd_proj_name)
  let stage_db_path = ssd_proj_path +
    ".stage." +
    @ramdisk.clock_monotonic_ns().to_string()
  let stage_db = match @ramdisk.sql_open(stage_db_path, read_only=false) {
    Err(e) => return Err(ts_from_ramdisk_err(e))
    Ok(d) => d
  }
  let stage_schema =
    #|PRAGMA journal_mode = DELETE;
    #|PRAGMA synchronous = FULL;
    #|CREATE TABLE projection_meta (
    #|  tenant_id TEXT NOT NULL,
    #|  workspace_id TEXT NOT NULL,
    #|  generation INTEGER NOT NULL,
    #|  projection_digest TEXT NOT NULL
    #|);
    #|CREATE TABLE projected_rows (
    #|  row_id TEXT PRIMARY KEY,
    #|  tier INTEGER NOT NULL CHECK(tier > 0),
    #|  trust_class TEXT NOT NULL CHECK(trust_class != 'owner_authenticated'),
    #|  record_kind TEXT NOT NULL,
    #|  title TEXT NOT NULL,
    #|  body TEXT NOT NULL,
    #|  source_rev TEXT NOT NULL
    #|);
  match stage_db.exec(stage_schema) {
    Err(e) => {
      stage_db.close()
      ignore(@ramdisk.remove_file(stage_db_path))
      return Err(ts_from_ramdisk_err(e))
    }
    Ok(_) => ()
  }
  match stage_db.exec("BEGIN IMMEDIATE;") {
    Err(e) => {
      stage_db.close()
      ignore(@ramdisk.remove_file(stage_db_path))
      return Err(ts_from_ramdisk_err(e))
    }
    Ok(_) => ()
  }
  match
    stage_db.prepare(
      "INSERT INTO projection_meta(tenant_id, workspace_id, generation, projection_digest) VALUES (?1, ?2, ?3, ?4);",
    ) {
    Err(e) => {
      stage_db.close()
      ignore(@ramdisk.remove_file(stage_db_path))
      return Err(ts_from_ramdisk_err(e))
    }
    Ok(st) => {
      let bres = match bind_text_checked(st, 1, tenant_id, "projection_meta") {
        Err(e) => Err(e)
        Ok(_) =>
          match bind_text_checked(st, 2, workspace_id, "projection_meta") {
            Err(e) => Err(e)
            Ok(_) =>
              match bind_int64_checked(st, 3, generation, "projection_meta") {
                Err(e) => Err(e)
                Ok(_) =>
                  match bind_text_checked(st, 4, digest, "projection_meta") {
                    Err(e) => Err(e)
                    Ok(_) => exec_stmt_done(stage_db, st, "insert projection_meta")
                  }
              }
          }
      }
      st.finalize()
      match bres {
        Err(e) => {
          ignore(stage_db.exec("ROLLBACK;"))
          stage_db.close()
          ignore(@ramdisk.remove_file(stage_db_path))
          return Err(e)
        }
        Ok(_) => ()
      }
    }
  }
  match
    stage_db.prepare(
      "INSERT INTO projected_rows(row_id, tier, trust_class, record_kind, title, body, source_rev) VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7);",
    ) {
    Err(e) => {
      ignore(stage_db.exec("ROLLBACK;"))
      stage_db.close()
      ignore(@ramdisk.remove_file(stage_db_path))
      return Err(ts_from_ramdisk_err(e))
    }
    Ok(st) => {
      for r in filtered {
        st.reset()
        let rres = match bind_text_checked(st, 1, r.row_id, "projected_rows") {
          Err(e) => Err(e)
          Ok(_) =>
            match
              bind_int64_checked(st, 2, r.tier.to_int64(), "projected_rows") {
              Err(e) => Err(e)
              Ok(_) =>
                match
                  bind_text_checked(st, 3, r.trust_class, "projected_rows") {
                  Err(e) => Err(e)
                  Ok(_) =>
                    match
                      bind_text_checked(st, 4, r.record_kind, "projected_rows") {
                      Err(e) => Err(e)
                      Ok(_) =>
                        match
                          bind_text_checked(st, 5, r.title, "projected_rows") {
                          Err(e) => Err(e)
                          Ok(_) =>
                            match
                              bind_text_checked(st, 6, r.body, "projected_rows") {
                              Err(e) => Err(e)
                              Ok(_) =>
                                match
                                  bind_text_checked(
                                    st,
                                    7,
                                    r.source_rev,
                                    "projected_rows",
                                  ) {
                                  Err(e) => Err(e)
                                  Ok(_) =>
                                    exec_stmt_done(
                                      stage_db,
                                      st,
                                      "insert projected_rows",
                                    )
                                }
                            }
                        }
                    }
                }
            }
        }
        match rres {
          Err(e) => {
            st.finalize()
            ignore(stage_db.exec("ROLLBACK;"))
            stage_db.close()
            ignore(@ramdisk.remove_file(stage_db_path))
            return Err(e)
          }
          Ok(_) => ()
        }
      }
      st.finalize()
    }
  }
  match stage_db.exec("COMMIT;") {
    Err(e) => {
      stage_db.close()
      ignore(@ramdisk.remove_file(stage_db_path))
      return Err(ts_from_ramdisk_err(e))
    }
    Ok(_) => ()
  }
  // Verify staged SSD projection before exporting!
  match
    verify_projection_db_clean(
      stage_db,
      tenant_id,
      workspace_id,
      generation,
      Some(digest),
    ) {
    Err(e) => {
      stage_db.close()
      ignore(@ramdisk.remove_file(stage_db_path))
      return Err(e)
    }
    Ok(_) => ()
  }
  match @ramdisk.kg_export_portable_snapshot(stage_db, ssd_proj_path) {
    Err(e) => {
      stage_db.close()
      ignore(@ramdisk.remove_file(stage_db_path))
      return Err(ts_from_ramdisk_err(e))
    }
    Ok(_) => ()
  }
  stage_db.close()
  ignore(@ramdisk.remove_file(stage_db_path))

  let ssd_bytes = match
    @ramdisk.read_file_confined(
      ssd_proj_dir,
      ssd_proj_name,
      max_bytes=MAX_TENANT_PROJECTION_BYTES,
    ) {
    Err(e) => return Err(ts_from_ramdisk_err(e))
    Ok(b) => b
  }
  let ssd_sha = @ramdisk.bytes_to_hex(@ramdisk.sha256_bytes(ssd_bytes))
  let size_bytes = ssd_bytes.length().to_int64()

  // Charge dual tenant + session quota BEFORE publishing tmpfs projection (`DMT-011`).
  let res_id = "proj:" +
    tenant_id +
    ":" +
    workspace_id +
    ":gen" +
    generation.to_string() +
    ":" +
    @ramdisk.clock_monotonic_ns().to_string()
  match
    quotas.reserve(tenant_id, session_id, res_id, {
      bytes: size_bytes,
      inodes: 1L,
      pinned_generations: 0,
      graph_nodes: 0L,
      retrieval_records: filtered.length().to_int64(),
    }) {
    Err(e) => {
      ignore(@ramdisk.remove_file(ssd_proj_path))
      return Err(e)
    }
    Ok(_) => ()
  }

  let pub_id = "pub:" +
    tenant_id +
    ":" +
    workspace_id +
    ":gen" +
    generation.to_string()

  // Evaluate tenant-independent 80% block/inode cutover and mount validity.
  match
    quotas.evaluate_tenant_cutover(
      tenant_id,
      mount_reg,
      probe~,
      extra_bytes=size_bytes,
      extra_inodes=1L,
    ) {
    SsdFallback(reason) =>
      Ok({
        publication_id: pub_id,
        tenant_id,
        workspace_id,
        generation,
        projection_digest: digest,
        ssd_path: ssd_proj_path,
        ssd_sha256: ssd_sha,
        ram_rel_path: None,
        ram_sha256: None,
        row_count: filtered.length(),
        size_bytes,
        storage_origin: @ramdisk.SsdAuthoritativeFallback,
        fallback_reason: reason.label(),
        retired: false,
      })
    ActiveRam => {
      let reg = match mount_reg {
        Some(r) => r
        None =>
          return Ok({
            publication_id: pub_id,
            tenant_id,
            workspace_id,
            generation,
            projection_digest: digest,
            ssd_path: ssd_proj_path,
            ssd_sha256: ssd_sha,
            ram_rel_path: None,
            ram_sha256: None,
            row_count: filtered.length(),
            size_bytes,
            storage_origin: @ramdisk.SsdAuthoritativeFallback,
            fallback_reason: "ssd_only_configured",
            retired: false,
          })
      }
      let ctx_rel = match tenant_mount_context_rel(tenant_id, workspace_id) {
        Err(e) => return Err(e)
        Ok(r) => r
      }
      let ram_rel = ctx_rel + "/" + ssd_proj_name
      let (dir, _snap) = match open_verified_tenant_mount(reg, probe~) {
        Err(e) =>
          return Ok({
            publication_id: pub_id,
            tenant_id,
            workspace_id,
            generation,
            projection_digest: digest,
            ssd_path: ssd_proj_path,
            ssd_sha256: ssd_sha,
            ram_rel_path: None,
            ram_sha256: None,
            row_count: filtered.length(),
            size_bytes,
            storage_origin: @ramdisk.SsdAuthoritativeFallback,
            fallback_reason: e.code,
            retired: false,
          })
        Ok(pair) => pair
      }
      defer dir.close()
      match ensure_mount_rel_dirs(dir, ctx_rel, mode=0o700) {
        Err(e) =>
          return Ok({
            publication_id: pub_id,
            tenant_id,
            workspace_id,
            generation,
            projection_digest: digest,
            ssd_path: ssd_proj_path,
            ssd_sha256: ssd_sha,
            ram_rel_path: None,
            ram_sha256: None,
            row_count: filtered.length(),
            size_bytes,
            storage_origin: @ramdisk.SsdAuthoritativeFallback,
            fallback_reason: e.code,
            retired: false,
          })
        Ok(_) => ()
      }
      let tmp_rel = ram_rel + ".tmp." + @ramdisk.clock_monotonic_ns().to_string()
      match dir.write_file(tmp_rel, ssd_bytes, mode=0o600) {
        Err(e) =>
          return Ok({
            publication_id: pub_id,
            tenant_id,
            workspace_id,
            generation,
            projection_digest: digest,
            ssd_path: ssd_proj_path,
            ssd_sha256: ssd_sha,
            ram_rel_path: None,
            ram_sha256: None,
            row_count: filtered.length(),
            size_bytes,
            storage_origin: @ramdisk.SsdAuthoritativeFallback,
            fallback_reason: e.code(),
            retired: false,
          })
        Ok(_) => ()
      }
      match dir.chmod_fsync(tmp_rel, PROJECTION_FILE_MODE) {
        Err(e) => {
          ignore(dir.unlink(tmp_rel, ignore_missing=true))
          return Ok({
            publication_id: pub_id,
            tenant_id,
            workspace_id,
            generation,
            projection_digest: digest,
            ssd_path: ssd_proj_path,
            ssd_sha256: ssd_sha,
            ram_rel_path: None,
            ram_sha256: None,
            row_count: filtered.length(),
            size_bytes,
            storage_origin: @ramdisk.SsdAuthoritativeFallback,
            fallback_reason: e.code(),
            retired: false,
          })
        }
        Ok(_) => ()
      }
      match dir.rename(tmp_rel, ram_rel) {
        Err(e) => {
          ignore(dir.unlink(tmp_rel, ignore_missing=true))
          return Ok({
            publication_id: pub_id,
            tenant_id,
            workspace_id,
            generation,
            projection_digest: digest,
            ssd_path: ssd_proj_path,
            ssd_sha256: ssd_sha,
            ram_rel_path: None,
            ram_sha256: None,
            row_count: filtered.length(),
            size_bytes,
            storage_origin: @ramdisk.SsdAuthoritativeFallback,
            fallback_reason: e.code(),
            retired: false,
          })
        }
        Ok(_) => ()
      }
      // Verify 0400 read-only tmpfs projection via pinned descriptor open.
      match
        @ramdisk.sql_open_readonly_at_dirfd(
          dir,
          ram_rel,
          expected_dev_id=reg.expected_dev_id,
          expected_mnt_id=reg.expected_mnt_id,
          require_tmpfs=reg.require_tmpfs,
        ) {
        Err(e) => {
          ignore(dir.unlink(ram_rel, ignore_missing=true))
          Ok({
            publication_id: pub_id,
            tenant_id,
            workspace_id,
            generation,
            projection_digest: digest,
            ssd_path: ssd_proj_path,
            ssd_sha256: ssd_sha,
            ram_rel_path: None,
            ram_sha256: None,
            row_count: filtered.length(),
            size_bytes,
            storage_origin: @ramdisk.SsdAuthoritativeFallback,
            fallback_reason: e.code(),
            retired: false,
          })
        }
        Ok(ram_db) => {
          let verify_res = verify_projection_db_clean(
            ram_db,
            tenant_id,
            workspace_id,
            generation,
            Some(digest),
          )
          ram_db.close()
          match verify_res {
            Err(e) => {
              ignore(dir.unlink(ram_rel, ignore_missing=true))
              Ok({
                publication_id: pub_id,
                tenant_id,
                workspace_id,
                generation,
                projection_digest: digest,
                ssd_path: ssd_proj_path,
                ssd_sha256: ssd_sha,
                ram_rel_path: None,
                ram_sha256: None,
                row_count: filtered.length(),
                size_bytes,
                storage_origin: @ramdisk.SsdAuthoritativeFallback,
                fallback_reason: e.code,
                retired: false,
              })
            }
            Ok(_) =>
              Ok({
                publication_id: pub_id,
                tenant_id,
                workspace_id,
                generation,
                projection_digest: digest,
                ssd_path: ssd_proj_path,
                ssd_sha256: ssd_sha,
                ram_rel_path: Some(ram_rel),
                ram_sha256: Some(ssd_sha),
                row_count: filtered.length(),
                size_bytes,
                storage_origin: @ramdisk.RamTmpfsProjection,
                fallback_reason: "",
                retired: false,
              })
          }
        }
      }
    }
  }
}

///|
/// Reads a verified published projection page, preferring the tenant's sealed
/// `0400` tmpfs projection and falling back transparently to the identical
/// committed SSD projection when the tenant's mount disappears, changes, or
/// exceeds 80% block/inode cutover (`DMT-012`).
pub fn read_verified_projection_page(
  record : PublishedProjectionRecord,
  mount_reg : TenantMountRegistration?,
  quotas : QuotaLedger,
  page_offset : Int,
  page_limit : Int,
  probe? : MountTelemetryProbe = MountTelemetryProbe::live(),
) -> Result[ProjectionReadResult, TenantStoreError] {
  if page_offset < 0 || page_limit <= 0 {
    return Err(
      ts_err(
        @contracts.InvalidInput,
        "INVALID_PAGE_BOUNDS",
        "page_offset must be >= 0 and page_limit > 0",
      ),
    )
  }
  let cutover = quotas.evaluate_tenant_cutover(
    record.tenant_id,
    mount_reg,
    probe~,
  )
  let (origin, reason, rows) : (
    @ramdisk.StorageOrigin,
    String,
    Array[ProjectedContextRow],
  ) = match (cutover, mount_reg, record.ram_rel_path) {
    (ActiveRam, Some(reg), Some(ram_rel)) =>
      match open_verified_tenant_mount(reg, probe~) {
        Err(e) =>
          match read_ssd_projection_rows(record) {
            Err(se) => return Err(se)
            Ok(rs) => (@ramdisk.SsdAuthoritativeFallback, e.code, rs)
          }
        Ok((dir, _snap)) => {
          let ram_open = @ramdisk.sql_open_readonly_at_dirfd(
            dir,
            ram_rel,
            expected_dev_id=reg.expected_dev_id,
            expected_mnt_id=reg.expected_mnt_id,
            require_tmpfs=reg.require_tmpfs,
          )
          dir.close()
          match ram_open {
            Err(e) =>
              match read_ssd_projection_rows(record) {
                Err(se) => return Err(se)
                Ok(rs) => (@ramdisk.SsdAuthoritativeFallback, e.code(), rs)
              }
            Ok(ram_db) => {
              let vres = verify_projection_db_clean(
                ram_db,
                record.tenant_id,
                record.workspace_id,
                record.generation,
                Some(record.projection_digest),
              )
              ram_db.close()
              match vres {
                Ok((_, rs)) => (@ramdisk.RamTmpfsProjection, "", rs)
                Err(ve) =>
                  match read_ssd_projection_rows(record) {
                    Err(se) => return Err(se)
                    Ok(rs) => (@ramdisk.SsdAuthoritativeFallback, ve.code, rs)
                  }
              }
            }
          }
        }
      }
    (SsdFallback(r), _, _) =>
      match read_ssd_projection_rows(record) {
        Err(se) => return Err(se)
        Ok(rs) => (@ramdisk.SsdAuthoritativeFallback, r.label(), rs)
      }
    _ =>
      match read_ssd_projection_rows(record) {
        Err(se) => return Err(se)
        Ok(rs) =>
          (@ramdisk.SsdAuthoritativeFallback, "ram_projection_not_hydrated", rs)
      }
  }
  let page : Array[ProjectedContextRow] = []
  let end = min_int(rows.length(), page_offset + page_limit)
  for i = page_offset; i < end; i = i + 1 {
    page.push(rows[i])
  }
  Ok({
    publication_id: record.publication_id,
    tenant_id: record.tenant_id,
    workspace_id: record.workspace_id,
    generation: record.generation,
    projection_digest: record.projection_digest,
    storage_origin: origin,
    fallback_reason: reason,
    rows: page,
    total_rows: rows.length(),
    page_offset,
    page_limit,
  })
}

///|
fn read_ssd_projection_rows(
  record : PublishedProjectionRecord,
) -> Result[Array[ProjectedContextRow], TenantStoreError] {
  let ssd_sha = match @ramdisk.sha256_file_hex(record.ssd_path) {
    Err(e) => return Err(ts_from_ramdisk_err(e))
    Ok(h) => h
  }
  if !@ramdisk.constant_time_eq_str(ssd_sha, record.ssd_sha256) {
    return Err(
      ts_err(
        @contracts.RuntimeUnavailable,
        "SSD_PROJECTION_CORRUPT",
        "SSD projection file digest mismatch",
      ),
    )
  }
  let db = match @ramdisk.sql_open(record.ssd_path, read_only=true) {
    Err(e) => return Err(ts_from_ramdisk_err(e))
    Ok(d) => d
  }
  defer db.close()
  match
    verify_projection_db_clean(
      db,
      record.tenant_id,
      record.workspace_id,
      record.generation,
      Some(record.projection_digest),
    ) {
    Err(e) => Err(e)
    Ok((_, rows)) => Ok(rows)
  }
}

// ============================================================================
// Revision-Bound Cross-Tenant Read Grants (`DMT-013`)
// ============================================================================

///|
/// Explicit cross-tenant read grant bound to one published projection revision,
/// recipient tenant, and recipient public key (`DMT-013`, §2 `share` object).
#derive(Eq, Debug)
pub(all) struct CrossTenantReadGrant {
  version : Int
  instance_id_hex : String
  grant_id : String
  issuer_cert_der_sha256 : String
  issuer_role : @contracts.CertRole
  issuer_tenant_id : String
  origin_tenant : String
  origin_workspace : String
  publication_id : String
  publication_revision_sha256 : String
  publication_generation : Int64
  grantee_tenant : String
  grantee_spki_sha256 : String
  read_mask : UInt64
  issued_utc_s : Int64
  expires_utc_s : Int64
  canonical_digest_hex : String
}

///|
/// Canonical domain-separated digest of a `CrossTenantReadGrant` (`dreamscape.share.v1`).
pub fn compute_read_grant_digest(
  version : Int,
  instance_id_hex : String,
  grant_id : String,
  issuer_cert_der_sha256 : String,
  origin_tenant : String,
  origin_workspace : String,
  publication_id : String,
  publication_revision_sha256 : String,
  publication_generation : Int64,
  grantee_tenant : String,
  grantee_spki_sha256 : String,
  read_mask : UInt64,
  issued_utc_s : Int64,
  expires_utc_s : Int64,
) -> String {
  let sb = StringBuilder()
  sb.write_string("dreamscape.share.v1\n")
  write_lp(sb, "version", version.to_string())
  write_lp(sb, "instance", instance_id_hex)
  write_lp(sb, "grant_id", grant_id)
  write_lp(sb, "issuer_cert", issuer_cert_der_sha256)
  write_lp(sb, "origin_tenant", origin_tenant)
  write_lp(sb, "origin_workspace", origin_workspace)
  write_lp(sb, "publication_id", publication_id)
  write_lp(sb, "publication_revision_sha256", publication_revision_sha256)
  write_lp(sb, "publication_generation", publication_generation.to_string())
  write_lp(sb, "grantee_tenant", grantee_tenant)
  write_lp(sb, "grantee_spki_sha256", grantee_spki_sha256)
  write_lp(sb, "read_mask", read_mask.to_string())
  write_lp(sb, "issued_utc_s", issued_utc_s.to_string())
  write_lp(sb, "expires_utc_s", expires_utc_s.to_string())
  @ramdisk.sha256_hex(sb.to_string())
}

///|
/// Registry managing revision-bound cross-tenant read grants, independent grant
/// revocation, issuer-cascade revocation, and retired-publication invalidation (`DMT-013`).
pub struct ReadGrantRegistry {
  instance_id_hex : String
  grants : Map[String, CrossTenantReadGrant]
  revoked_grants : Map[String, Bool]
  revoked_issuers : Map[String, Bool]
  retired_publications : Map[String, Bool]
}

///|
pub fn ReadGrantRegistry::new(instance_id_hex : String) -> ReadGrantRegistry {
  {
    instance_id_hex,
    grants: Map([]),
    revoked_grants: Map([]),
    revoked_issuers: Map([]),
    retired_publications: Map([]),
  }
}

///|
fn pub_rev_key(publication_id : String, revision_sha256 : String) -> String {
  publication_id + "@" + revision_sha256
}

///|
/// Issues a revision-bound cross-tenant read grant (`DMT-013`).
/// Only `MasterCa` or the `origin_tenant`'s own `TenantCa` may issue a grant.
/// `read_mask` MUST be a non-zero subset of `CAP_READER_PROFILE_MASK`.
pub fn ReadGrantRegistry::issue_grant(
  self : ReadGrantRegistry,
  issuer : CallerIdentity,
  grant_id : String,
  origin_tenant : String,
  origin_workspace : String,
  publication_id : String,
  publication_revision_sha256 : String,
  publication_generation : Int64,
  grantee_tenant : String,
  grantee_spki_sha256 : String,
  read_mask : UInt64,
  issued_utc_s : Int64,
  expires_utc_s : Int64,
) -> Result[CrossTenantReadGrant, TenantStoreError] {
  match validate_instance_id_hex("instance_id_hex", self.instance_id_hex) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match validate_scoped_id("grant_id", grant_id) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match validate_scoped_id("origin_tenant", origin_tenant) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match validate_scoped_id("origin_workspace", origin_workspace) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match validate_scoped_id("grantee_tenant", grantee_tenant) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match validate_hex64("issuer_cert_der_sha256", issuer.cert_der_sha256) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match validate_hex64("publication_revision_sha256", publication_revision_sha256) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match validate_hex64("grantee_spki_sha256", grantee_spki_sha256) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  if !@ramdisk.constant_time_eq_str(
      issuer.scope.instance_id_hex,
      self.instance_id_hex,
    ) {
    return Err(
      ts_err(
        @contracts.AuthorizationDenied,
        "INSTANCE_MISMATCH",
        "issuer certificate belongs to another instance",
      ),
    )
  }
  if self.revoked_issuers.get(issuer.cert_der_sha256) == Some(true) {
    return Err(
      ts_err(
        @contracts.AuthorizationDenied,
        "READ_GRANT_ISSUER_REVOKED",
        "grant issuer certificate is revoked",
      ),
    )
  }
  // Only MasterCa or origin_tenant's TenantCa may authorize cross-tenant shares.
  let issuer_ok = match issuer.scope.role {
    @contracts.MasterCa => true
    @contracts.TenantCa => issuer.scope.tenant_id == origin_tenant
    _ => false
  }
  if !issuer_ok {
    return Err(
      ts_err(
        @contracts.AuthorizationDenied,
        "READ_GRANT_ISSUER_DENIED",
        "only MasterCa or origin TenantCa may issue cross-tenant read grants",
      ),
    )
  }
  if read_mask == 0UL ||
    (read_mask & @contracts.CAP_READER_PROFILE_MASK.lnot()) != 0UL {
    return Err(
      ts_err(
        @contracts.AuthorizationDenied,
        "READ_GRANT_MUTATION_DENIED",
        "cross-tenant grant read_mask must be a non-zero subset of reader capabilities",
      ),
    )
  }
  if issued_utc_s < 0L || expires_utc_s <= issued_utc_s {
    return Err(
      ts_err(
        @contracts.InvalidInput,
        "INVALID_GRANT_WINDOW",
        "grant expiry must strictly follow issued_utc_s",
      ),
    )
  }
  if self.retired_publications.get(
      pub_rev_key(publication_id, publication_revision_sha256),
    ) ==
    Some(true) {
    return Err(
      ts_err(
        @contracts.AuthorizationDenied,
        "PUBLICATION_RETIRED",
        "cannot issue read grant for a retired publication revision",
      ),
    )
  }
  if self.grants.get(grant_id) is Some(_) {
    return Err(
      ts_err(
        @contracts.InvalidInput,
        "DUPLICATE_GRANT_ID",
        "read grant ID already registered",
      ),
    )
  }
  let digest = compute_read_grant_digest(
    1,
    self.instance_id_hex,
    grant_id,
    issuer.cert_der_sha256,
    origin_tenant,
    origin_workspace,
    publication_id,
    publication_revision_sha256,
    publication_generation,
    grantee_tenant,
    grantee_spki_sha256,
    read_mask,
    issued_utc_s,
    expires_utc_s,
  )
  let grant : CrossTenantReadGrant = {
    version: 1,
    instance_id_hex: self.instance_id_hex,
    grant_id,
    issuer_cert_der_sha256: issuer.cert_der_sha256,
    issuer_role: issuer.scope.role,
    issuer_tenant_id: issuer.scope.tenant_id,
    origin_tenant,
    origin_workspace,
    publication_id,
    publication_revision_sha256,
    publication_generation,
    grantee_tenant,
    grantee_spki_sha256,
    read_mask,
    issued_utc_s,
    expires_utc_s,
    canonical_digest_hex: digest,
  }
  self.grants.set(grant_id, grant)
  Ok(grant)
}

///|
pub fn ReadGrantRegistry::revoke_grant(
  self : ReadGrantRegistry,
  grant_id : String,
) -> Unit {
  self.revoked_grants.set(grant_id, true)
}

///|
pub fn ReadGrantRegistry::revoke_issuer(
  self : ReadGrantRegistry,
  issuer_cert_der_sha256 : String,
) -> Unit {
  self.revoked_issuers.set(issuer_cert_der_sha256, true)
}

///|
pub fn ReadGrantRegistry::retire_publication(
  self : ReadGrantRegistry,
  publication_id : String,
  revision_sha256 : String,
) -> Unit {
  self.retired_publications.set(
    pub_rev_key(publication_id, revision_sha256),
    true,
  )
}

///|
pub fn ReadGrantRegistry::get_grant(
  self : ReadGrantRegistry,
  grant_id : String,
) -> CrossTenantReadGrant? {
  self.grants.get(grant_id)
}

///|
/// Authorizes a single cross-tenant read or page fetch (`DMT-013`).
/// Rejects ALL mutation capabilities, wrong recipient tenant/key, wrong
/// publication revision, expired grants, revoked grants, revoked issuers,
/// and retired publications.
pub fn ReadGrantRegistry::authorize_read(
  self : ReadGrantRegistry,
  caller : CallerIdentity,
  grant_id : String,
  target_origin_tenant : String,
  target_workspace : String,
  target_publication_id : String,
  target_revision_sha256 : String,
  requested_cap : UInt64,
  now_utc_s : Int64,
  revoked_certs : Map[String, Bool],
) -> Result[CrossTenantReadGrant, TenantStoreError] {
  // 1. Mutation is ALWAYS denied across cross-tenant grants.
  if requested_cap == 0UL ||
    (requested_cap & @contracts.CAP_READER_PROFILE_MASK.lnot()) != 0UL {
    return Err(
      ts_err(
        @contracts.AuthorizationDenied,
        "READ_GRANT_MUTATION_DENIED",
        "cross-tenant read grants forbid all mutation capabilities",
      ),
    )
  }
  // 2. Validate caller certificate itself (instance, validity, not revoked).
  match validate_instance_id_hex("instance_id_hex", self.instance_id_hex) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  if revoked_certs.get(caller.cert_der_sha256) == Some(true) {
    return Err(
      ts_err(
        @contracts.AuthorizationDenied,
        "CERT_REVOKED",
        "grantee certificate is revoked",
      ),
    )
  }
  if !@ramdisk.constant_time_eq_str(
      caller.scope.instance_id_hex,
      self.instance_id_hex,
    ) {
    return Err(
      ts_err(
        @contracts.AuthorizationDenied,
        "INSTANCE_MISMATCH",
        "grantee certificate belongs to another instance",
      ),
    )
  }
  let now_ms = now_utc_s * 1000L
  if now_ms < caller.scope.not_before_ms || now_ms >= caller.scope.not_after_ms {
    return Err(
      ts_err(
        @contracts.AuthorizationDenied,
        "CERT_EXPIRED_OR_NOT_YET_VALID",
        "grantee certificate is outside its validity window",
      ),
    )
  }
  if (caller.scope.capability_mask & requested_cap) != requested_cap {
    return Err(
      ts_err(
        @contracts.AuthorizationDenied,
        "CAPABILITY_DENIED",
        "grantee certificate lacks requested read capability",
      ),
    )
  }
  // 3. Look up grant and enforce revocation / expiry / bindings.
  let grant = match self.grants.get(grant_id) {
    None =>
      return Err(
        ts_err(
          @contracts.AuthorizationDenied,
          "READ_GRANT_INVALID",
          "cross-tenant read grant not found",
        ),
      )
    Some(g) => g
  }
  if self.revoked_grants.get(grant_id) == Some(true) {
    return Err(
      ts_err(
        @contracts.AuthorizationDenied,
        "READ_GRANT_REVOKED",
        "cross-tenant read grant has been revoked",
      ),
    )
  }
  if self.revoked_issuers.get(grant.issuer_cert_der_sha256) == Some(true) {
    return Err(
      ts_err(
        @contracts.AuthorizationDenied,
        "READ_GRANT_ISSUER_REVOKED",
        "cross-tenant read grant issuer has been revoked",
      ),
    )
  }
  if self.retired_publications.get(
      pub_rev_key(grant.publication_id, grant.publication_revision_sha256),
    ) ==
    Some(true) {
    return Err(
      ts_err(
        @contracts.AuthorizationDenied,
        "PUBLICATION_RETIRED",
        "target publication revision has been retired",
      ),
    )
  }
  let ttl_s = grant.expires_utc_s - grant.issued_utc_s
  if !@proofs.freshness_window(grant.issued_utc_s, now_utc_s, ttl_s) {
    return Err(
      ts_err(
        @contracts.AuthorizationDenied,
        "READ_GRANT_EXPIRED",
        "cross-tenant read grant is expired or not yet valid",
      ),
    )
  }
  if caller.scope.tenant_id != grant.grantee_tenant {
    return Err(
      ts_err(
        @contracts.AuthorizationDenied,
        "READ_GRANT_TENANT_MISMATCH",
        "caller tenant does not match grant grantee_tenant",
      ),
    )
  }
  if !@ramdisk.constant_time_eq_str(caller.spki_sha256, grant.grantee_spki_sha256) {
    return Err(
      ts_err(
        @contracts.AuthorizationDenied,
        "READ_GRANT_KEY_MISMATCH",
        "caller public key does not match grant grantee_spki_sha256",
      ),
    )
  }
  if grant.origin_tenant != target_origin_tenant ||
    grant.origin_workspace != target_workspace ||
    grant.publication_id != target_publication_id ||
    !@ramdisk.constant_time_eq_str(
      grant.publication_revision_sha256,
      target_revision_sha256,
    ) {
    return Err(
      ts_err(
        @contracts.AuthorizationDenied,
        "READ_GRANT_REVISION_MISMATCH",
        "requested publication revision does not match read grant",
      ),
    )
  }
  if (grant.read_mask & requested_cap) != requested_cap {
    return Err(
      ts_err(
        @contracts.AuthorizationDenied,
        "READ_GRANT_CAP_DENIED",
        "requested capability is not permitted by read grant mask",
      ),
    )
  }
  Ok(grant)
}

///|
/// Authorizes and fetches one page of a cross-tenant published non-Tier-0
/// projection (`DMT-012`, `DMT-013`). Each page re-authorizes the grant so
/// mid-stream revocation blocks all subsequent pages immediately.
pub fn read_cross_tenant_projection_page(
  registry : ReadGrantRegistry,
  caller : CallerIdentity,
  grant_id : String,
  record : PublishedProjectionRecord,
  mount_reg : TenantMountRegistration?,
  quotas : QuotaLedger,
  page_offset : Int,
  page_limit : Int,
  now_utc_s : Int64,
  revoked_certs : Map[String, Bool],
  probe? : MountTelemetryProbe = MountTelemetryProbe::live(),
) -> Result[ProjectionReadResult, TenantStoreError] {
  if record.retired {
    return Err(
      ts_err(
        @contracts.AuthorizationDenied,
        "PUBLICATION_RETIRED",
        "published projection revision is retired",
      ),
    )
  }
  match
    registry.authorize_read(
      caller,
      grant_id,
      record.tenant_id,
      record.workspace_id,
      record.publication_id,
      record.projection_digest,
      @contracts.CAP_CONTEXT_HYDRATE_READ,
      now_utc_s,
      revoked_certs,
    ) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  read_verified_projection_page(
    record,
    mount_reg,
    quotas,
    page_offset,
    page_limit,
    probe~,
  )
}
