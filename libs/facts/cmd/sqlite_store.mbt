///|
/// Persistent SQLite + Content-Addressed Sharded Object Store backed by `-lsqlite3`
/// and `schemas/fact_store.sql` DDL.
///
/// Layout:
///   <root>/shards/<sha256>.json
///   <root>/manifests/<sha256>.json
///   <root>/overlays/<candidate_id>/...
///   <root>/index.sqlite

///|
suberror StoreError {
  DbError(String)
  IoError(String)
  Fact(String)
}

///|
impl Show for StoreError with output(self, logger) {
  match self {
    DbError(m) => logger.write_string("DbError: " + m)
    IoError(m) => logger.write_string("IoError: " + m)
    Fact(m) => logger.write_string("Fact: " + m)
  }
}

///|
fn is_sqlite_busy_rc(rc : Int) -> Bool {
  rc == 5 || rc == 6 || (rc & 0xFF) == 5 || (rc & 0xFF) == 6
}

///|
fn sanitize_cand_dir(candidate_id : String) -> String {
  candidate_id.replace(old=":", new="_")
}

///|
fn sanitize_pkg_filename(pkg : String) -> String {
  pkg.replace(old="/", new="__")
}

///|
fn atomic_write_blob(
  dest : String,
  content : String,
  skip_if_exists~ : Bool = false,
  expected_sha256_hex? : String,
) -> Bool raise StoreError {
  if skip_if_exists && host_is_file(dest) {
    match expected_sha256_hex {
      Some(exp) =>
        match host_read_file_string(dest) {
          Some(existing) => {
            let actual = @facts.sha256_utf8_hex(existing)
            if actual != exp {
              raise Fact(
                "Corrupt existing blob \{dest}: expected sha256:\{exp}, got sha256:\{actual}",
              )
            }
          }
          None => raise IoError("Failed to read existing blob \{dest}")
        }
      None => ()
    }
    return false
  }
  if !host_atomic_write_string(dest, content) {
    raise IoError("Atomic write failed for \{dest}")
  }
  true
}

///|
struct SqliteFactStore {
  root : String
  shards_dir : String
  manifests_dir : String
  overlays_dir : String
  db_path : String
  db : Int
}

///|
fn SqliteFactStore::open(
  root : String,
  ddl_override? : String,
) -> SqliteFactStore raise StoreError {
  let shards_dir = root + "/shards"
  let manifests_dir = root + "/manifests"
  let overlays_dir = root + "/overlays"
  let db_path = root + "/index.sqlite"
  if !host_mkdir_p(shards_dir) ||
    !host_mkdir_p(manifests_dir) ||
    !host_mkdir_p(overlays_dir) {
    raise IoError("Failed to create store directories under \{root}")
  }
  let db = sql_open(db_path)
  if db < 0 {
    raise DbError("Failed to open SQLite DB at \{db_path}")
  }
  let store : SqliteFactStore = {
    root,
    shards_dir,
    manifests_dir,
    overlays_dir,
    db_path,
    db,
  }
  store.init_db(load_ddl_text(ddl_override))
  store
}

///|
fn SqliteFactStore::close(self : SqliteFactStore) -> Unit {
  ignore(sql_close(self.db))
}

///|
fn SqliteFactStore::exec_retry(
  self : SqliteFactStore,
  sql : String,
) -> Unit raise StoreError {
  for attempt = 0; attempt < 120; attempt = attempt + 1 {
    let rc = sql_exec(self.db, sql)
    if rc == 0 {
      return
    }
    if is_sqlite_busy_rc(rc) {
      let delay = if attempt < 20 { (attempt + 1) * 3 } else { 50 }
      host_sleep_ms(delay)
      continue
    }
    raise DbError("SQLite error (\{rc}): " + sql_errmsg(self.db))
  }
  raise DbError("Timed out retrying SQLite statement")
}

///|
fn SqliteFactStore::init_db(
  self : SqliteFactStore,
  ddl_text : String,
) -> Unit raise StoreError {
  for attempt = 0; attempt < 120; attempt = attempt + 1 {
    let rc1 = sql_exec(
      self.db,
      "PRAGMA busy_timeout = 30000; PRAGMA foreign_keys = ON; PRAGMA journal_mode = WAL; PRAGMA synchronous = NORMAL;",
    )
    if is_sqlite_busy_rc(rc1) {
      host_sleep_ms(if attempt < 20 { (attempt + 1) * 4 } else { 60 })
      continue
    }
    if rc1 != 0 {
      raise DbError("Failed to set SQLite pragmas: " + sql_errmsg(self.db))
    }
    let st = sql_prepare(
      self.db,
      "SELECT value FROM schema_meta WHERE key = 'ddl_version'",
    )
    if st >= 0 {
      let step_rc = sql_step(st)
      let mut initialized = false
      if step_rc == 100 && sql_col_text(st, 0) == "1" {
        initialized = true
      }
      sql_finalize(st)
      if is_sqlite_busy_rc(step_rc) {
        host_sleep_ms(10)
        continue
      }
      if initialized {
        return
      }
    }
    let ddl_rc = sql_exec(self.db, ddl_text)
    if ddl_rc == 0 {
      ignore(sql_exec(self.db, "PRAGMA foreign_keys = ON;"))
      return
    }
    if is_sqlite_busy_rc(ddl_rc) {
      host_sleep_ms(if attempt < 20 { (attempt + 1) * 5 } else { 80 })
      continue
    }
    raise DbError("Failed to apply DDL (\{ddl_rc}): " + sql_errmsg(self.db))
  }
  raise DbError("Timed out initializing SQLite fact store at \{self.db_path}")
}

///|
fn SqliteFactStore::begin_immediate(self : SqliteFactStore) -> Unit raise StoreError {
  self.exec_retry("BEGIN IMMEDIATE")
}

///|
fn SqliteFactStore::commit(self : SqliteFactStore) -> Unit raise StoreError {
  self.exec_retry("COMMIT")
}

///|
fn SqliteFactStore::rollback(self : SqliteFactStore) -> Unit {
  ignore(sql_exec(self.db, "ROLLBACK"))
}

///|
fn SqliteFactStore::step_done(
  self : SqliteFactStore,
  stmt : Int,
) -> Unit raise StoreError {
  let rc = sql_step(stmt)
  sql_finalize(stmt)
  if rc != 101 && rc != 100 {
    raise DbError("SQLite step failed (\{rc}): " + sql_errmsg(self.db))
  }
}

///|
fn SqliteFactStore::prepare_checked(
  self : SqliteFactStore,
  sql : String,
) -> Int raise StoreError {
  let st = sql_prepare(self.db, sql)
  if st < 0 {
    raise DbError("SQLite prepare failed: " + sql_errmsg(self.db))
  }
  st
}

///|
fn json_get_str(map : Map[String, Json], key : String) -> String {
  match map.get(key) {
    Some(String(s)) => s
    _ => ""
  }
}

///|
fn json_get_str_opt(map : Map[String, Json], key : String) -> String? {
  match map.get(key) {
    Some(String(s)) => Some(s)
    _ => None
  }
}

///|
/// Validate, canonicalize, and atomically store a fact shard with structural sharing.
fn SqliteFactStore::write_shard(
  self : SqliteFactStore,
  shard : Json,
  now_unix_s? : Int64,
  strict_schema~ : Bool = true,
) -> (String, Bool) raise StoreError {
  @facts.validate_shard_json_invariants(shard, strict_schema~) catch {
    err => raise Fact("\{err}")
  }
  let canon = @facts.canonicalize_shard_json(shard)
  let raw = @facts.canonical_json_string(canon)
  let hex_digest = @facts.sha256_utf8_hex(raw)
  let shard_digest = "sha256:" + hex_digest
  let blob_rel = "shards/" + hex_digest + ".json"
  let blob_path = self.root + "/" + blob_rel

  let (pkg, rev, tc, schema_ver, ent_len, edge_len, sk_digest) = match canon {
    Object(m) => {
      let ents = match m.get("entities") {
        Some(Array(a)) => a.length()
        _ => 0
      }
      let edges = match m.get("edges") {
        Some(Array(a)) => a.length()
        _ => 0
      }
      let skd = match m.get("shard_key") {
        Some(sk) => @facts.compute_shard_key_json_digest(sk)
        None => shard_digest
      }
      (
        json_get_str(m, "package"),
        json_get_str(m, "revision"),
        json_get_str(m, "toolchain_digest"),
        json_get_str(m, "schema"),
        ents,
        edges,
        skd,
      )
    }
    _ => raise Fact("Shard must be a JSON object")
  }

  let wrote_blob = atomic_write_blob(
    blob_path,
    raw,
    skip_if_exists=true,
    expected_sha256_hex=hex_digest,
  )

  let ts = now_unix_s.unwrap_or(host_time_unix_s())
  self.begin_immediate()
  errdefer self.rollback()
  let st = self.prepare_checked(
    "INSERT INTO shards(shard_digest, package, revision, toolchain_digest, fact_schema, shard_key_digest, blob_path, byte_size, entity_count, edge_count, created_at_unix_s) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?) ON CONFLICT(shard_digest) DO NOTHING",
  )
  ignore(sql_bind_text(st, 1, shard_digest))
  ignore(sql_bind_text(st, 2, pkg))
  ignore(sql_bind_text(st, 3, rev))
  ignore(sql_bind_text(st, 4, tc))
  ignore(sql_bind_text(st, 5, schema_ver))
  ignore(sql_bind_text(st, 6, sk_digest))
  ignore(sql_bind_text(st, 7, blob_rel))
  ignore(sql_bind_int64(st, 8, @utf8.encode(raw).length().to_int64()))
  ignore(sql_bind_int64(st, 9, ent_len.to_int64()))
  ignore(sql_bind_int64(st, 10, edge_len.to_int64()))
  ignore(sql_bind_int64(st, 11, ts))
  self.step_done(st)
  let inserted_row = sql_changes(self.db) == 1
  self.commit()
  (shard_digest, wrote_blob || inserted_row)
}

///|
/// Read a shard blob from disk and verify its SHA-256 content integrity.
fn SqliteFactStore::read_shard(
  self : SqliteFactStore,
  shard_digest : String,
) -> Json raise StoreError {
  if !@facts.is_sha256_digest(shard_digest) {
    raise Fact("Invalid shard digest: '\{shard_digest}'")
  }
  let hex_part = shard_digest[7:].to_owned()
  let blob_path = self.shards_dir + "/" + hex_part + ".json"
  let raw = match host_read_file_string(blob_path) {
    Some(s) => s
    None => raise IoError("Shard blob not found: \{blob_path}")
  }
  let actual = "sha256:" + @facts.sha256_utf8_hex(raw)
  if actual != shard_digest {
    raise Fact(
      "Corrupt shard blob \{blob_path}: expected \{shard_digest}, got \{actual}",
    )
  }
  @json.parse(raw) catch {
    err => raise Fact("Invalid shard JSON in \{blob_path}: \{err}")
  }
}

///|
/// Publish an immutable accepted manifest atomically and materialize query tables.
fn SqliteFactStore::publish_manifest(
  self : SqliteFactStore,
  revision : String,
  toolchain_digest : String,
  package_shards : Array[(String, String)],
  knowledge_layer? : String,
  parent_revision? : String,
  hmac_key? : String,
  key_id~ : String = "publish-pipeline-v1",
  ingest_query_store~ : Bool = true,
  now_unix_s? : Int64,
) -> Json raise StoreError {
  let sorted_pkgs = package_shards.copy()
  sorted_pkgs.sort_by(fn(a, b) { @facts.lex_compare(a.0, b.0) })

  let manifest = @facts.build_graph_manifest_json(
    revision,
    toolchain_digest,
    sorted_pkgs,
    knowledge_layer?,
    parent_revision?,
    hmac_key?,
    key_id~,
    validate=true,
  ) catch {
    err => raise Fact("\{err}")
  }
  let manifest_digest = @facts.verify_manifest_json_integrity(
    manifest,
    secret_key?=hmac_key,
  ) catch {
    err => raise Fact("\{err}")
  }
  let hex_part = manifest_digest[11:].to_owned()
  let blob_rel = "manifests/" + hex_part + ".json"
  let blob_path = self.root + "/" + blob_rel
  let raw = @facts.canonical_json_string(manifest)

  let loaded_shards : Array[(String, String, Json)] = []
  if ingest_query_store {
    for pair in sorted_pkgs {
      loaded_shards.push((pair.0, pair.1, self.read_shard(pair.1)))
    }
  }

  ignore(atomic_write_blob(blob_path, raw, skip_if_exists=true))

  let ts = now_unix_s.unwrap_or(host_time_unix_s())
  let (sig_alg, sig_kid, sig_hex) = match manifest {
    Object(m) =>
      match m.get("signature") {
        Some(Object(sm)) => (
          json_get_str_opt(sm, "algorithm"),
          json_get_str_opt(sm, "key_id"),
          json_get_str_opt(sm, "signature_hex"),
        )
        _ => (None, None, None)
      }
    _ => (None, None, None)
  }

  self.begin_immediate()
  errdefer self.rollback()
  for pair in sorted_pkgs {
    let check_st = self.prepare_checked(
      "SELECT shard_digest FROM shards WHERE shard_digest = ?",
    )
    ignore(sql_bind_text(check_st, 1, pair.1))
    let rc = sql_step(check_st)
    sql_finalize(check_st)
    if rc != 100 {
      raise Fact(
        "Cannot publish manifest: missing shard \{pair.1} for package \{pair.0}",
      )
    }
  }

  let st_man = self.prepare_checked(
    "INSERT INTO manifests(manifest_digest, revision, toolchain_digest, fact_schema, knowledge_layer_digest, parent_revision, signature_alg, signature_key_id, signature_hex, blob_path, created_at_unix_s) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?) ON CONFLICT(manifest_digest) DO NOTHING",
  )
  ignore(sql_bind_text(st_man, 1, manifest_digest))
  ignore(sql_bind_text(st_man, 2, revision))
  ignore(sql_bind_text(st_man, 3, toolchain_digest))
  ignore(sql_bind_text(st_man, 4, @facts.fact_schema_v1))
  ignore(sql_bind_opt_text(st_man, 5, knowledge_layer))
  ignore(sql_bind_opt_text(st_man, 6, parent_revision))
  ignore(sql_bind_opt_text(st_man, 7, sig_alg))
  ignore(sql_bind_opt_text(st_man, 8, sig_kid))
  ignore(sql_bind_opt_text(st_man, 9, sig_hex))
  ignore(sql_bind_text(st_man, 10, blob_rel))
  ignore(sql_bind_int64(st_man, 11, ts))
  self.step_done(st_man)

  let st_rev = self.prepare_checked(
    "INSERT INTO revision_index(revision, toolchain_digest, manifest_digest, accepted) VALUES (?, ?, ?, 1) ON CONFLICT(revision, toolchain_digest) DO UPDATE SET manifest_digest = excluded.manifest_digest, accepted = excluded.accepted",
  )
  ignore(sql_bind_text(st_rev, 1, revision))
  ignore(sql_bind_text(st_rev, 2, toolchain_digest))
  ignore(sql_bind_text(st_rev, 3, manifest_digest))
  self.step_done(st_rev)

  for pair in sorted_pkgs {
    let st_ms = self.prepare_checked(
      "INSERT INTO manifest_shards(manifest_digest, package, shard_digest) VALUES (?, ?, ?) ON CONFLICT(manifest_digest, package) DO NOTHING",
    )
    ignore(sql_bind_text(st_ms, 1, manifest_digest))
    ignore(sql_bind_text(st_ms, 2, pair.0))
    ignore(sql_bind_text(st_ms, 3, pair.1))
    self.step_done(st_ms)
  }

  if ingest_query_store {
    for item in loaded_shards {
      let (pkg, sd, shard_json) = item
      match shard_json {
        Object(sm) =>
          match sm.get("entities") {
            Some(Array(ents)) =>
              for ent in ents {
                match ent {
                  Object(em) => {
                    let props_val = em.get("properties").unwrap_or(Json::object(Map([])))
                    let pm : Map[String, Json] = match props_val {
                      Object(p) => p
                      _ => Map([])
                    }
                    let pmeta : String? = match em.get("provenance_meta") {
                      Some(v) => Some(@facts.canonical_json_string(v))
                      None => None
                    }
                    let st_e = self.prepare_checked(
                      "INSERT OR IGNORE INTO entities(revision, entity_id, entity_type, package, provenance, logical_id, interface_digest, body_digest, closure_digest, provenance_meta_json, properties_json, shard_digest) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)",
                    )
                    ignore(sql_bind_text(st_e, 1, revision))
                    ignore(sql_bind_text(st_e, 2, json_get_str(em, "entity_id")))
                    ignore(sql_bind_text(st_e, 3, json_get_str(em, "entity_type")))
                    ignore(sql_bind_text(st_e, 4, json_get_str_opt(pm, "package").unwrap_or(pkg)))
                    ignore(sql_bind_text(st_e, 5, json_get_str(em, "provenance")))
                    ignore(sql_bind_opt_text(st_e, 6, json_get_str_opt(pm, "logical_id")))
                    ignore(sql_bind_opt_text(st_e, 7, json_get_str_opt(pm, "interface_digest")))
                    ignore(sql_bind_opt_text(st_e, 8, json_get_str_opt(pm, "body_digest")))
                    ignore(sql_bind_opt_text(st_e, 9, json_get_str_opt(pm, "closure_digest")))
                    ignore(sql_bind_opt_text(st_e, 10, pmeta))
                    ignore(sql_bind_text(st_e, 11, @facts.canonical_json_string(props_val)))
                    ignore(sql_bind_text(st_e, 12, sd))
                    self.step_done(st_e)
                  }
                  _ => ()
                }
              }
            _ => ()
          }
        _ => ()
      }
    }
    for item in loaded_shards {
      let (_, sd, shard_json) = item
      match shard_json {
        Object(sm) =>
          match sm.get("edges") {
            Some(Array(edges)) =>
              for edge in edges {
                match edge {
                  Object(em) => {
                    let props_val = em.get("properties").unwrap_or(Json::object(Map([])))
                    let pmeta : String? = match em.get("provenance_meta") {
                      Some(v) => Some(@facts.canonical_json_string(v))
                      None => None
                    }
                    let st_ed = self.prepare_checked(
                      "INSERT OR IGNORE INTO edges(revision, edge_id, rel_type, from_revision, from_id, to_revision, to_id, provenance, provenance_meta_json, properties_json, shard_digest) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)",
                    )
                    ignore(sql_bind_text(st_ed, 1, revision))
                    ignore(sql_bind_text(st_ed, 2, json_get_str(em, "edge_id")))
                    ignore(sql_bind_text(st_ed, 3, json_get_str(em, "rel_type")))
                    ignore(sql_bind_text(st_ed, 4, revision))
                    ignore(sql_bind_text(st_ed, 5, json_get_str(em, "from_id")))
                    ignore(sql_bind_text(st_ed, 6, revision))
                    ignore(sql_bind_text(st_ed, 7, json_get_str(em, "to_id")))
                    ignore(sql_bind_text(st_ed, 8, json_get_str(em, "provenance")))
                    ignore(sql_bind_opt_text(st_ed, 9, pmeta))
                    ignore(sql_bind_text(st_ed, 10, @facts.canonical_json_string(props_val)))
                    ignore(sql_bind_text(st_ed, 11, sd))
                    self.step_done(st_ed)
                  }
                  _ => ()
                }
              }
            _ => ()
          }
        _ => ()
      }
    }
  }
  self.commit()
  manifest
}

///|
fn SqliteFactStore::read_manifest(
  self : SqliteFactStore,
  manifest_digest : String,
  hmac_key? : String,
) -> Json raise StoreError {
  if !@facts.is_manifest_digest(manifest_digest) {
    raise Fact("Invalid manifest digest: '\{manifest_digest}'")
  }
  let hex_part = manifest_digest[11:].to_owned()
  let blob_path = self.manifests_dir + "/" + hex_part + ".json"
  let raw = match host_read_file_string(blob_path) {
    Some(s) => s
    None => raise IoError("Manifest blob not found: \{blob_path}")
  }
  let manifest = @json.parse(raw) catch {
    err => raise Fact("Invalid manifest JSON in \{blob_path}: \{err}")
  }
  let verified = @facts.verify_manifest_json_integrity(
    manifest,
    secret_key?=hmac_key,
  ) catch {
    err => raise Fact("\{err}")
  }
  if verified != manifest_digest {
    raise Fact("Manifest path/digest mismatch: \{manifest_digest} != \{verified}")
  }
  manifest
}

///|
fn SqliteFactStore::lookup_manifest(
  self : SqliteFactStore,
  revision : String,
  toolchain_digest : String,
  hmac_key? : String,
) -> Json? raise StoreError {
  let st = self.prepare_checked(
    "SELECT manifest_digest FROM revision_index WHERE revision = ? AND toolchain_digest = ?",
  )
  ignore(sql_bind_text(st, 1, revision))
  ignore(sql_bind_text(st, 2, toolchain_digest))
  let rc = sql_step(st)
  let dig_opt = if rc == 100 { Some(sql_col_text(st, 0)) } else { None }
  sql_finalize(st)
  match dig_opt {
    None => None
    Some(md) => Some(self.read_manifest(md, hmac_key?))
  }
}

///|
fn SqliteFactStore::create_candidate_overlay(
  self : SqliteFactStore,
  candidate_id : String,
  base_manifest_digest : String,
  overlay_shards : Array[(String, Json)],
  ttl_s~ : Int64 = 3600L,
  now_unix_s? : Int64,
) -> Json raise StoreError {
  let base_manifest = self.read_manifest(base_manifest_digest)
  let (base_rev, base_tc, base_kl, base_shards) = match base_manifest {
    Object(bm) => {
      let sh : Map[String, String] = Map([])
      match bm.get("shards") {
        Some(Object(sm)) =>
          for k, v in sm {
            match v {
              String(d) => sh.set(k, d)
              _ => ()
            }
          }
        _ => ()
      }
      (
        json_get_str(bm, "revision"),
        json_get_str(bm, "toolchain_digest"),
        json_get_str_opt(bm, "knowledge_layer"),
        sh,
      )
    }
    _ => raise Fact("Base manifest must be a JSON object")
  }
  let ts = now_unix_s.unwrap_or(host_time_unix_s())
  let expires_at = ts + ttl_s
  let cand_dir = self.overlays_dir + "/" + sanitize_cand_dir(candidate_id)
  if !host_mkdir_p(cand_dir) {
    raise IoError("Failed to create overlay directory \{cand_dir}")
  }

  let ov_digests : Array[(String, String)] = []
  let sorted_ov = overlay_shards.copy()
  sorted_ov.sort_by(fn(a, b) { @facts.lex_compare(a.0, b.0) })
  for item in sorted_ov {
    let (sd, _) = self.write_shard(item.1, now_unix_s=ts)
    ov_digests.push((item.0, sd))
    ignore(
      atomic_write_blob(
        cand_dir + "/" + sanitize_pkg_filename(item.0) + ".digest",
        sd + "\n",
      ),
    )
  }

  self.begin_immediate()
  {
    errdefer self.rollback()
    let st = self.prepare_checked(
      "INSERT INTO candidate_overlays(candidate_id, base_manifest_digest, base_revision, toolchain_digest, status, created_at_unix_s, expires_at_unix_s) VALUES (?, ?, ?, ?, 'active', ?, ?) ON CONFLICT(candidate_id) DO UPDATE SET base_manifest_digest = excluded.base_manifest_digest, base_revision = excluded.base_revision, toolchain_digest = excluded.toolchain_digest, status = 'active', created_at_unix_s = excluded.created_at_unix_s, expires_at_unix_s = excluded.expires_at_unix_s",
    )
    ignore(sql_bind_text(st, 1, candidate_id))
    ignore(sql_bind_text(st, 2, base_manifest_digest))
    ignore(sql_bind_text(st, 3, base_rev))
    ignore(sql_bind_text(st, 4, base_tc))
    ignore(sql_bind_int64(st, 5, ts))
    ignore(sql_bind_int64(st, 6, expires_at))
    self.step_done(st)

    for pair in ov_digests {
      let st_os = self.prepare_checked(
        "INSERT INTO candidate_overlay_shards(candidate_id, package, shard_digest) VALUES (?, ?, ?) ON CONFLICT(candidate_id, package) DO UPDATE SET shard_digest = excluded.shard_digest",
      )
      ignore(sql_bind_text(st_os, 1, candidate_id))
      ignore(sql_bind_text(st_os, 2, pair.0))
      ignore(sql_bind_text(st_os, 3, pair.1))
      self.step_done(st_os)
    }
    self.commit()
  }

  for pair in ov_digests {
    base_shards.set(pair.0, pair.1)
  }
  let merged_arr : Array[(String, String)] = []
  for k, v in base_shards {
    merged_arr.push((k, v))
  }
  let overlay_meta : @facts.OverlayMeta = {
    candidate_id,
    base_manifest_digest,
    expires_at_unix_s: expires_at,
  }
  let ov_man = @facts.build_graph_manifest_json(
    base_rev,
    base_tc,
    merged_arr,
    knowledge_layer?=base_kl,
    overlay=overlay_meta,
    validate=true,
  ) catch {
    err => raise Fact("\{err}")
  }
  ignore(
    atomic_write_blob(
      cand_dir + "/overlay-manifest.json",
      @facts.canonical_json_string(ov_man),
    ),
  )
  ov_man
}

///|
fn SqliteFactStore::resolve_candidate_overlay(
  self : SqliteFactStore,
  candidate_id : String,
  now_unix_s? : Int64,
) -> Map[String, String] raise StoreError {
  let ts = now_unix_s.unwrap_or(host_time_unix_s())
  let st = self.prepare_checked(
    "SELECT base_manifest_digest, status, expires_at_unix_s FROM candidate_overlays WHERE candidate_id = ?",
  )
  ignore(sql_bind_text(st, 1, candidate_id))
  let rc = sql_step(st)
  if rc != 100 {
    sql_finalize(st)
    raise Fact("Unknown candidate overlay: \{candidate_id}")
  }
  let base_md = sql_col_text(st, 0)
  let status = sql_col_text(st, 1)
  let expires_at = sql_col_int64(st, 2)
  sql_finalize(st)
  if status != "active" || ts > expires_at {
    raise Fact(
      "Candidate overlay \{candidate_id} is expired or inactive (status=\{status})",
    )
  }
  let base_manifest = self.read_manifest(base_md)
  let effective : Map[String, String] = Map([])
  match base_manifest {
    Object(bm) =>
      match bm.get("shards") {
        Some(Object(sm)) =>
          for k, v in sm {
            match v {
              String(d) => effective.set(k, d)
              _ => ()
            }
          }
        _ => ()
      }
    _ => ()
  }
  let st_ov = self.prepare_checked(
    "SELECT package, shard_digest FROM candidate_overlay_shards WHERE candidate_id = ?",
  )
  ignore(sql_bind_text(st_ov, 1, candidate_id))
  while sql_step(st_ov) == 100 {
    effective.set(sql_col_text(st_ov, 0), sql_col_text(st_ov, 1))
  }
  sql_finalize(st_ov)
  effective
}

///|
fn SqliteFactStore::expire_and_gc_overlays(
  self : SqliteFactStore,
  now_unix_s? : Int64,
) -> (Int, Int) raise StoreError {
  let ts = now_unix_s.unwrap_or(host_time_unix_s())
  let expired_ids : Array[String] = []
  let orphan_paths : Array[String] = []
  let orphan_digests : Array[String] = []

  self.begin_immediate()
  {
    errdefer self.rollback()
    let st_exp = self.prepare_checked(
      "SELECT candidate_id FROM candidate_overlays WHERE status = 'active' AND expires_at_unix_s < ?",
    )
    ignore(sql_bind_int64(st_exp, 1, ts))
    while sql_step(st_exp) == 100 {
      expired_ids.push(sql_col_text(st_exp, 0))
    }
    sql_finalize(st_exp)

    for cid in expired_ids {
      let st_u = self.prepare_checked(
        "UPDATE candidate_overlays SET status = 'expired' WHERE candidate_id = ?",
      )
      ignore(sql_bind_text(st_u, 1, cid))
      self.step_done(st_u)

      let st_d = self.prepare_checked(
        "DELETE FROM candidate_overlay_shards WHERE candidate_id = ?",
      )
      ignore(sql_bind_text(st_d, 1, cid))
      self.step_done(st_d)
    }

    let st_orp = self.prepare_checked(
      "SELECT shard_digest, blob_path FROM shards WHERE shard_digest NOT IN (SELECT shard_digest FROM manifest_shards) AND shard_digest NOT IN (SELECT shard_digest FROM candidate_overlay_shards)",
    )
    while sql_step(st_orp) == 100 {
      orphan_digests.push(sql_col_text(st_orp, 0))
      orphan_paths.push(self.root + "/" + sql_col_text(st_orp, 1))
    }
    sql_finalize(st_orp)

    for dig in orphan_digests {
      let st_del = self.prepare_checked("DELETE FROM shards WHERE shard_digest = ?")
      ignore(sql_bind_text(st_del, 1, dig))
      self.step_done(st_del)
    }
    self.commit()
  }

  for cid in expired_ids {
    let cand_dir = self.overlays_dir + "/" + sanitize_cand_dir(cid)
    if host_is_dir(cand_dir) {
      host_rm_rf(cand_dir)
    }
  }
  for bp in orphan_paths {
    if host_is_file(bp) {
      host_unlink(bp)
    }
  }
  (expired_ids.length(), orphan_paths.length())
}

///|
fn SqliteFactStore::record_evidence(
  self : SqliteFactStore,
  record : Json,
) -> String raise StoreError {
  let _ = @facts.validate_v1_json(record, expected_schema=@facts.evidence_schema_v1) catch {
    err => raise Fact("\{err}")
  }
  match record {
    Object(m) => {
      let ev_id = json_get_str(m, "evidence_id")
      let res = json_get_str(m, "result")
      let cacheable = match m.get("cacheable") {
        Some(True) => true
        Some(False) => false
        _ => res != "timeout" && res != "tool-error" && res != "cancelled"
      }
      if (res == "timeout" || res == "tool-error" || res == "cancelled") && cacheable {
        raise Fact("Result '\{res}' can never be cacheable")
      }
      let (cand, closure) = match m.get("subject") {
        Some(Object(sm)) => (json_get_str(sm, "candidate"), json_get_str(sm, "closure_digest"))
        _ => raise Fact("Missing evidence.subject")
      }
      let (obl, spec_d) = match m.get("claim") {
        Some(Object(cm)) => (json_get_str(cm, "obligation"), json_get_str(cm, "specification_digest"))
        _ => raise Fact("Missing evidence.claim")
      }
      let superseded : Int64 = if m.get("superseded") == Some(Json::boolean(true)) { 1L } else { 0L }
      self.begin_immediate()
      {
        errdefer self.rollback()
        let st = self.prepare_checked(
          "INSERT INTO evidence_records(evidence_id, candidate_id, closure_digest, obligation, specification_digest, method, toolchain_digest, result, receipt_digest, cache_key, cacheable, superseded, superseded_by, record_json) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?) ON CONFLICT(evidence_id) DO NOTHING",
        )
        ignore(sql_bind_text(st, 1, ev_id))
        ignore(sql_bind_text(st, 2, cand))
        ignore(sql_bind_text(st, 3, closure))
        ignore(sql_bind_text(st, 4, obl))
        ignore(sql_bind_text(st, 5, spec_d))
        ignore(sql_bind_text(st, 6, json_get_str(m, "method")))
        ignore(sql_bind_text(st, 7, json_get_str(m, "toolchain_digest")))
        ignore(sql_bind_text(st, 8, res))
        ignore(sql_bind_text(st, 9, json_get_str(m, "receipt_digest")))
        ignore(sql_bind_opt_text(st, 10, json_get_str_opt(m, "cache_key")))
        ignore(sql_bind_int64(st, 11, if cacheable { 1L } else { 0L }))
        ignore(sql_bind_int64(st, 12, superseded))
        ignore(sql_bind_opt_text(st, 13, json_get_str_opt(m, "superseded_by")))
        ignore(sql_bind_text(st, 14, @facts.canonical_json_string(record)))
        self.step_done(st)
        self.commit()
      }
      ev_id
    }
    _ => raise Fact("Evidence record must be a JSON object")
  }
}

///|
fn SqliteFactStore::query_evidence(
  self : SqliteFactStore,
  candidate? : String,
  closure_digest? : String,
  obligation? : String,
) -> Array[Json] raise StoreError {
  let out : Array[Json] = []
  let st = self.prepare_checked(
    "SELECT candidate_id, closure_digest, obligation, record_json FROM evidence_records ORDER BY evidence_id",
  )
  while sql_step(st) == 100 {
    let c = sql_col_text(st, 0)
    let cl = sql_col_text(st, 1)
    let ob = sql_col_text(st, 2)
    let raw = sql_col_text(st, 3)
    match candidate {
      Some(f) => if c != f { continue }
      None => ()
    }
    match closure_digest {
      Some(f) => if cl != f { continue }
      None => ()
    }
    match obligation {
      Some(f) => if ob != f { continue }
      None => ()
    }
    let parsed = @json.parse(raw) catch { _ => Json::null() }
    out.push(parsed)
  }
  sql_finalize(st)
  out
}

///|
fn SqliteFactStore::find_definitions(
  self : SqliteFactStore,
  revision : String,
  name? : String,
  package_filter? : String,
  kind? : String,
) -> Array[Json] raise StoreError {
  let out : Array[Json] = []
  let st = self.prepare_checked(
    "SELECT entity_id, entity_type, package, provenance, logical_id, interface_digest, body_digest, closure_digest, properties_json FROM entities WHERE revision = ? AND entity_type IN ('LogicalDefinition', 'DefinitionVersion') ORDER BY entity_id",
  )
  ignore(sql_bind_text(st, 1, revision))
  while sql_step(st) == 100 {
    let eid = sql_col_text(st, 0)
    let etype = sql_col_text(st, 1)
    let pkg = sql_col_text(st, 2)
    let prov = sql_col_text(st, 3)
    let lid = sql_col_text_opt(st, 4)
    let ifd = sql_col_text_opt(st, 5)
    let bdy = sql_col_text_opt(st, 6)
    let cld = sql_col_text_opt(st, 7)
    let props_raw = sql_col_text(st, 8)
    let props = @json.parse(props_raw) catch { _ => Json::object(Map([])) }
    let pm : Map[String, Json] = match props {
      Object(m) => m
      _ => Map([])
    }
    match name {
      Some(q) => {
        let p_name = json_get_str(pm, "name")
        let l_str = lid.unwrap_or("")
        if !p_name.contains(q) && !l_str.contains(q) {
          continue
        }
      }
      None => ()
    }
    match package_filter {
      Some(pf) => if pkg != pf { continue }
      None => ()
    }
    match kind {
      Some(kf) => if json_get_str(pm, "kind") != kf { continue }
      None => ()
    }
    let rec : Map[String, Json] = Map([])
    rec.set("entity_id", Json::string(eid))
    rec.set("entity_type", Json::string(etype))
    rec.set("package", Json::string(pkg))
    rec.set("provenance", Json::string(prov))
    rec.set("logical_id", match lid { Some(s) => Json::string(s); None => Json::null() })
    rec.set("interface_digest", match ifd { Some(s) => Json::string(s); None => Json::null() })
    rec.set("body_digest", match bdy { Some(s) => Json::string(s); None => Json::null() })
    rec.set("closure_digest", match cld { Some(s) => Json::string(s); None => Json::null() })
    rec.set("properties", props)
    out.push(Json::object(rec))
  }
  sql_finalize(st)
  out
}

///|
fn str_in_list(s : String, list : Array[String]) -> Bool {
  for x in list {
    if x == s {
      return true
    }
  }
  false
}

///|
fn SqliteFactStore::traverse_edges(
  self : SqliteFactStore,
  revision : String,
  start_id : String,
  direction : String,
  rel_types~ : Array[String] = ["DEPENDS_ON", "CALLS"],
  max_depth~ : Int = 3,
  provenance_filter? : Array[String],
) -> Array[Json] raise StoreError {
  let visited : Map[String, Bool] = Map([])
  visited.set(start_id, true)
  let queue : Array[(String, Int)] = [(start_id, 0)]
  let mut head = 0
  let hits : Array[Json] = []

  while head < queue.length() {
    let (cur_id, depth) = queue[head]
    head = head + 1
    if depth >= max_depth {
      continue
    }
    let sql = if direction == "out" {
      "SELECT edge_id, rel_type, from_id, to_id, provenance, properties_json FROM edges WHERE revision = ? AND from_id = ? ORDER BY edge_id"
    } else {
      "SELECT edge_id, rel_type, from_id, to_id, provenance, properties_json FROM edges WHERE revision = ? AND to_id = ? ORDER BY edge_id"
    }
    let st = self.prepare_checked(sql)
    ignore(sql_bind_text(st, 1, revision))
    ignore(sql_bind_text(st, 2, cur_id))
    let step_rows : Array[(String, String, String, String, String, String)] = []
    while sql_step(st) == 100 {
      step_rows.push((
        sql_col_text(st, 0),
        sql_col_text(st, 1),
        sql_col_text(st, 2),
        sql_col_text(st, 3),
        sql_col_text(st, 4),
        sql_col_text(st, 5),
      ))
    }
    sql_finalize(st)

    for row in step_rows {
      let (eid, rtype, fid, tid, prov, props_raw) = row
      if !str_in_list(rtype, rel_types) {
        continue
      }
      match provenance_filter {
        Some(pf) => if !str_in_list(prov, pf) { continue }
        None => ()
      }
      let props = @json.parse(props_raw) catch { _ => Json::object(Map([])) }
      let hit : Map[String, Json] = Map([])
      hit.set("depth", Json::number((depth + 1).to_double()))
      hit.set("edge_id", Json::string(eid))
      hit.set("rel_type", Json::string(rtype))
      hit.set("from_id", Json::string(fid))
      hit.set("to_id", Json::string(tid))
      hit.set("provenance", Json::string(prov))
      hit.set("properties", props)
      hits.push(Json::object(hit))

      let nxt = if direction == "out" { tid } else { fid }
      if !visited.contains(nxt) {
        visited.set(nxt, true)
        queue.push((nxt, depth + 1))
      }
    }
  }
  hits
}

///|
fn SqliteFactStore::compute_impact(
  self : SqliteFactStore,
  revision : String,
  start_id : String,
  max_depth~ : Int = 4,
) -> Json raise StoreError {
  let inbound = self.traverse_edges(
    revision,
    start_id,
    "in",
    rel_types=["DEPENDS_ON", "CALLS", "VERSION_OF", "DERIVED_FROM"],
    max_depth~,
  )
  let impacted_set : Map[String, Bool] = Map([])
  let impacted_ids : Array[String] = []
  for h in inbound {
    match h {
      Object(hm) => {
        let fid = json_get_str(hm, "from_id")
        if fid.length() > 0 && fid != start_id && !impacted_set.contains(fid) {
          impacted_set.set(fid, true)
          impacted_ids.push(fid)
        }
      }
      _ => ()
    }
  }
  impacted_ids.sort_by(@facts.lex_compare)
  let impacted_json : Array[Json] = []
  for id in impacted_ids {
    impacted_json.push(Json::string(id))
  }
  let res : Map[String, Json] = Map([])
  res.set("revision", Json::string(revision))
  res.set("target_id", Json::string(start_id))
  res.set("max_depth", Json::number(max_depth.to_double()))
  res.set("impacted_count", Json::number(impacted_ids.length().to_double()))
  res.set("impacted_entities", Json::array(impacted_json))
  res.set("edges", Json::array(inbound))
  Json::object(res)
}

///|
fn SqliteFactStore::export_revision_snapshot(
  self : SqliteFactStore,
  revision : String,
) -> Json raise StoreError {
  let ents : Array[Json] = []
  let st_e = self.prepare_checked(
    "SELECT entity_id, entity_type, revision, provenance, provenance_meta_json, properties_json FROM entities WHERE revision = ? ORDER BY entity_id, provenance",
  )
  ignore(sql_bind_text(st_e, 1, revision))
  while sql_step(st_e) == 100 {
    let em : Map[String, Json] = Map([])
    em.set("entity_id", Json::string(sql_col_text(st_e, 0)))
    em.set("entity_type", Json::string(sql_col_text(st_e, 1)))
    em.set("revision", Json::string(sql_col_text(st_e, 2)))
    em.set("provenance", Json::string(sql_col_text(st_e, 3)))
    match sql_col_text_opt(st_e, 4) {
      Some(pm_raw) =>
        if pm_raw.length() > 0 {
          let pm = @json.parse(pm_raw) catch { _ => Json::null() }
          if pm != Json::null() {
            em.set("provenance_meta", pm)
          }
        }
      None => ()
    }
    let props = @json.parse(sql_col_text(st_e, 5)) catch { _ => Json::object(Map([])) }
    em.set("properties", props)
    ents.push(Json::object(em))
  }
  sql_finalize(st_e)

  let edges : Array[Json] = []
  let st_ed = self.prepare_checked(
    "SELECT edge_id, rel_type, revision, from_revision, from_id, to_revision, to_id, provenance, provenance_meta_json, properties_json FROM edges WHERE revision = ? ORDER BY edge_id, rel_type, provenance",
  )
  ignore(sql_bind_text(st_ed, 1, revision))
  while sql_step(st_ed) == 100 {
    let edm : Map[String, Json] = Map([])
    edm.set("edge_id", Json::string(sql_col_text(st_ed, 0)))
    edm.set("rel_type", Json::string(sql_col_text(st_ed, 1)))
    edm.set("revision", Json::string(sql_col_text(st_ed, 2)))
    edm.set("from_revision", Json::string(sql_col_text(st_ed, 3)))
    edm.set("from_id", Json::string(sql_col_text(st_ed, 4)))
    edm.set("to_revision", Json::string(sql_col_text(st_ed, 5)))
    edm.set("to_id", Json::string(sql_col_text(st_ed, 6)))
    edm.set("provenance", Json::string(sql_col_text(st_ed, 7)))
    match sql_col_text_opt(st_ed, 8) {
      Some(pm_raw) =>
        if pm_raw.length() > 0 {
          let pm = @json.parse(pm_raw) catch { _ => Json::null() }
          if pm != Json::null() {
            edm.set("provenance_meta", pm)
          }
        }
      None => ()
    }
    let props = @json.parse(sql_col_text(st_ed, 9)) catch { _ => Json::object(Map([])) }
    edm.set("properties", props)
    edges.push(Json::object(edm))
  }
  sql_finalize(st_ed)

  let snap : Map[String, Json] = Map([])
  snap.set("revision", Json::string(revision))
  snap.set("entities", Json::array(ents))
  snap.set("edges", Json::array(edges))
  Json::object(snap)
}
