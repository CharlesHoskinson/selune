///|
/// SelûneCraft Transactional IndexedDB World Storage (`SCJ-001`–`SCJ-009`).
///
/// Built on Jenevelle's hardened `@idb.IndexedDbPort` (`BrowserIndexedDb` in the
/// browser and `MockIndexedDbPort` in deterministic tests across `native`, `js`,
/// and `wasm-gc`):
/// - `SCJ-001`: Versioned `IdbSchema` (`slot_index`, `world_meta`, `world_chunks`,
///   `migration_state`) with v1 -> v2 schema upgrade migration preserving records.
/// - `SCJ-002`: Single-transaction atomic world commits (`world_meta`, changed
///   binary `BytesVal` chunks keyed by `world_id + ":" + cx + ":" + cz`, and
///   `slot_index`), supporting >= 8 MiB worlds with rollback on abort or quota.
/// - `SCJ-003`: Non-destructive one-transaction legacy `localStorage` migration
///   (`selunecraft-save-v2`, v3 index, `:c:` commit records, A/B slot fallback).
/// - `SCJ-004` & `SCJ-005`: Exclusive Web Lock serialization across mutations,
///   in-transaction `ThenStep` revision CAS, and `BroadcastChannel` revision
///   notices with stale-notice filtering and focus reconciliation.
/// - `SCJ-006`: Offline-first persistence with typed fallback reporting and
///   in-memory file export when IndexedDB or Web Locks are unavailable.
/// - `SCJ-007` & `SCJ-008`: Versioned SHA-256 world-scoped backup export and
///   strictly validated single-transaction scoped import (supporting both v1
///   binary SHA-256 envelopes and legacy `selunecraft-save/2` JSON files).
/// - `SCJ-009`: `StorageManager` quota estimate and explicit player-triggered
///   persistence request, keeping saves usable after denial and offering export
///   on quota exhaustion.

// ============================================================================
// Constants & Versioned Schema (`SCJ-001`)
// ============================================================================

///|
pub const IDB_DB_NAME : String = "selunecraft-worlds-idb"

///|
pub const IDB_SCHEMA_VERSION_V1 : Int32 = 1

///|
pub const IDB_SCHEMA_VERSION : Int32 = 2

///|
pub const IDB_STORE_SLOT_INDEX : String = "slot_index"

///|
pub const IDB_STORE_WORLD_META : String = "world_meta"

///|
pub const IDB_STORE_WORLD_CHUNKS : String = "world_chunks"

///|
pub const IDB_STORE_MIGRATION_STATE : String = "migration_state"

///|
pub const IDB_SLOT_INDEX_KEY : String = "directory"

///|
pub const IDB_MIGRATION_RECORD_KEY : String = "legacy_local_storage_v1"

///|
pub const IDB_WORLD_LOCK_NAME : String = "selunecraft:worlds"

///|
pub const IDB_WORLD_RECORD_SCHEMA : String = "selunecraft-idb-world/1"

///|
pub const IDB_BACKUP_FORMAT : String = "selunecraft-idb-backup/1"

///|
/// Returns SelûneCraft's v1 IndexedDB schema (used for v1 -> v2 upgrade tests, `SCJ-001`).
pub fn selunecraft_idb_schema_v1(db_name? : String = IDB_DB_NAME) -> @idb.IdbSchema {
  {
    db_name,
    version: IDB_SCHEMA_VERSION_V1,
    stores: [
      { name: IDB_STORE_SLOT_INDEX, key_path: None, indexes: [] },
      { name: IDB_STORE_WORLD_META, key_path: None, indexes: [] },
      { name: IDB_STORE_WORLD_CHUNKS, key_path: None, indexes: [] },
      { name: IDB_STORE_MIGRATION_STATE, key_path: None, indexes: [] },
    ],
    migrations: [],
  }
}

///|
/// Returns SelûneCraft's current v2 versioned IndexedDB schema (`SCJ-001`) with
/// non-destructive v1 -> v2 migration adding `by_seed` / `by_rev` indexes and
/// stamping `schema_version = 2` on existing `world_meta` records.
pub fn selunecraft_idb_schema(db_name? : String = IDB_DB_NAME) -> @idb.IdbSchema {
  let idx_seed : @idb.IndexSpec = {
    name: "by_seed",
    key_path: "seed",
    unique: false,
    multi_entry: false,
  }
  let idx_rev : @idb.IndexSpec = {
    name: "by_rev",
    key_path: "rev",
    unique: false,
    multi_entry: false,
  }
  {
    db_name,
    version: IDB_SCHEMA_VERSION,
    stores: [
      { name: IDB_STORE_SLOT_INDEX, key_path: None, indexes: [] },
      {
        name: IDB_STORE_WORLD_META,
        key_path: None,
        indexes: [idx_seed, idx_rev],
      },
      { name: IDB_STORE_WORLD_CHUNKS, key_path: None, indexes: [] },
      { name: IDB_STORE_MIGRATION_STATE, key_path: None, indexes: [] },
    ],
    migrations: [
      {
        from_version: IDB_SCHEMA_VERSION_V1,
        to_version: IDB_SCHEMA_VERSION,
        ops: [
          @idb.CreateIndex(store=IDB_STORE_WORLD_META, index=idx_seed),
          @idb.CreateIndex(store=IDB_STORE_WORLD_META, index=idx_rev),
          @idb.SetJsonField(
            store=IDB_STORE_WORLD_META,
            field="schema_version",
            value=Json::number(IDB_SCHEMA_VERSION.to_double()),
          ),
        ],
      },
    ],
  }
}

///|
/// Builds the canonical binary chunk key `world_id + ":" + cx + ":" + cz` (`SCJ-001`).
pub fn world_chunk_key(world_id : String, cx : Int32, cz : Int32) -> String {
  world_id + ":" + cx.to_string() + ":" + cz.to_string()
}

///|
fn parse_signed_i32_range(s : String, start : Int32, end : Int32) -> Int32? {
  if start >= end {
    return None
  }
  let mut i = start
  let mut neg = false
  if s[i].to_int() == 45 {
    neg = true
    i = i + 1
    if i >= end {
      return None
    }
  }
  let mut acc : Int64 = 0L
  while i < end {
    let c = s[i].to_int()
    if c < 48 || c > 57 {
      return None
    }
    acc = acc * 10L + (c - 48).to_int64()
    if (!neg && acc > 2147483647L) || (neg && acc > 2147483648L) {
      return None
    }
    i = i + 1
  }
  let signed = if neg { -acc } else { acc }
  Some(signed.to_int())
}

///|
/// Parses a `world_chunks` primary key belonging strictly to `world_id` into `(cx, cz)`.
pub fn parse_world_chunk_key(key : String, world_id : String) -> (Int32, Int32)? {
  let prefix = world_id + ":"
  if !key.has_prefix(prefix) {
    return None
  }
  let start = prefix.length()
  let len = key.length()
  let mut sep = -1
  for i = start; i < len; i = i + 1 {
    if key[i].to_int() == 58 {
      if sep >= 0 {
        return None
      }
      sep = i
    }
  }
  if sep <= start || sep + 1 >= len {
    return None
  }
  match
    (
      parse_signed_i32_range(key, start, sep),
      parse_signed_i32_range(key, sep + 1, len),
    ) {
    (Some(cx), Some(cz)) => Some((cx, cz))
    _ => None
  }
}

///|
fn chunk_coord_tag(cx : Int32, cz : Int32) -> String {
  cx.to_string() + ":" + cz.to_string()
}

///|
fn parse_chunk_coord_tag(tag : String) -> (Int32, Int32)? {
  let len = tag.length()
  let mut sep = -1
  for i = 0; i < len; i = i + 1 {
    if tag[i].to_int() == 58 {
      if sep >= 0 {
        return None
      }
      sep = i
    }
  }
  if sep <= 0 || sep + 1 >= len {
    return None
  }
  match
    (
      parse_signed_i32_range(tag, 0, sep),
      parse_signed_i32_range(tag, sep + 1, len),
    ) {
    (Some(cx), Some(cz)) => Some((cx, cz))
    _ => None
  }
}

///|
fn world_chunk_key_range(world_id : String) -> @idb.KeyRange {
  @idb.Bound(
    @idb.StringKey(world_id + ":"),
    @idb.StringKey(world_id + ";"),
    lower_open=false,
    upper_open=true,
  )
}

// ============================================================================
// Public Data Types for Wave-2 `browser_host.mbt` (`SCJ-001`–`SCJ-009`)
// ============================================================================

///|
#derive(Eq, Debug)
pub(all) struct WorldRecordMeta {
  id : String
  name : String
  seed : String
  mode : String
  difficulty : String
  rev : Int32
  created_ms : Double
  updated_ms : Double
  world_hash : String
  chunks_sha256 : String
  voxel_edits : Int32
  inv_items : Int32
  chunk_count : Int32
}

///|
#derive(Eq, Debug)
pub(all) struct WorldSlotDirectory {
  schema_version : Int32
  active_id : String
  next_seq : Int32
  slots : Array[WorldRecordMeta]
}

///|
#derive(Eq, Debug)
pub(all) struct WorldChunkRecord {
  cx : Int32
  cz : Int32
  bytes : Bytes
}

///|
#derive(Eq, Debug)
pub(all) struct WorldSnapshot {
  meta : WorldRecordMeta
  state_json : String
  chunks : Array[WorldChunkRecord]
}

///|
#derive(Eq, Debug)
pub(all) struct WorldSaveRequest {
  meta : WorldRecordMeta
  state_json : String
  changed_chunks : Array[WorldChunkRecord]
  removed_chunks : Array[(Int32, Int32)]
  replace_all_chunks : Bool
  expected_rev : Int32?
  set_active : Bool
}

///|
#derive(Eq, Debug)
pub(all) struct WorldSaveOutcome {
  world_id : String
  committed_rev : Int32
  db_revision : @idb.RevisionToken
  chunks_written : Int32
  chunks_removed : Int32
  bytes_written : Int32
}

///|
#derive(Eq, Debug)
pub(all) struct WorldLoadOutcome {
  snapshot : WorldSnapshot
  db_revision : @idb.RevisionToken
}

///|
#derive(Eq, Debug)
pub(all) enum WorldStoreError {
  StoreUnavailable(String)
  LockUnavailable(String)
  NotFound(String)
  RevisionConflict(world_id~ : String, expected_rev~ : Int32, actual_rev~ : Int32)
  QuotaExceeded(world_id~ : String, reason~ : String, offer_export~ : Bool)
  TxAborted(String)
  InvalidBackup(String)
  UnsupportedBackupVersion(Int32)
  BackupTooLarge(actual_bytes~ : Int64, max_bytes~ : Int32, reason~ : String)
  ValidationError(String)
  StorageLost(String)
  Cancelled
}

///|
#derive(Eq, Debug)
pub(all) struct LegacyUnreadableSlot {
  source_key : String
  world_id : String
  reason : String
}

///|
#derive(Eq, Debug)
pub(all) struct LegacyMigrationReport {
  already_completed : Bool
  migrated_ids : Array[String]
  skipped_existing_ids : Array[String]
  unreadable_slots : Array[LegacyUnreadableSlot]
  preserved_active_id : String
  db_revision : @idb.RevisionToken
}

///|
#derive(Eq, Debug)
pub(all) enum WorldExportSource {
  StoredWorld(String)
  InMemorySnapshot(WorldSnapshot)
}

///|
#derive(Eq, Debug)
pub(all) struct WorldBackupExport {
  world_id : String
  world_name : String
  rev : Int32
  world_hash : String
  sha256 : String
  encoded : Bytes
  byte_len : Int32
  chunk_count : Int32
}

///|
#derive(Eq, Debug)
pub(all) enum WorldImportTarget {
  CreateNewSlot(preferred_name~ : String?)
  ReplaceExistingSlot(world_id~ : String, expected_rev~ : Int32)
}

///|
pub fn WorldImportTarget::new_slot(
  preferred_name? : String,
) -> WorldImportTarget {
  CreateNewSlot(preferred_name~)
}

///|
pub fn WorldImportTarget::replace(
  world_id : String,
  expected_rev : Int32,
) -> WorldImportTarget {
  ReplaceExistingSlot(world_id~, expected_rev~)
}

///|
#derive(Eq, Debug)
pub(all) struct WorldImportOutcome {
  world_id : String
  world_name : String
  committed_rev : Int32
  world_hash : String
  source_format : String
  replaced_existing : Bool
  chunk_count : Int32
  db_revision : @idb.RevisionToken
}

///|
#derive(Eq, Debug)
pub(all) enum PersistenceStatus {
  Persisted
  NotPersisted
  PersistenceDenied
  PersistenceUnavailable(String)
}

///|
#derive(Eq, Debug)
pub(all) struct StorageStatus {
  estimate : @idb.StorageEstimateOutcome
  persistence : PersistenceStatus
  saves_usable : Bool
}

///|
#derive(Eq, Debug)
pub(all) struct WorldRevisionEvent {
  db_name : String
  sender_id : String
  db_revision : @idb.RevisionToken
  affected_stores : Array[String]
}

// ============================================================================
// Canonical Chunk Digest & UTF-8 Decoding Helpers
// ============================================================================

///|
fn compare_chunk_coords(ax : Int32, az : Int32, bx : Int32, bz : Int32) -> Int32 {
  if ax < bx {
    -1
  } else if ax > bx {
    1
  } else if az < bz {
    -1
  } else if az > bz {
    1
  } else {
    0
  }
}

///|
/// Computes a canonical SHA-256 digest over all chunks sorted by `(cx, cz)`,
/// independent of `world_id` so re-importing into a new slot preserves the digest.
pub fn compute_chunks_sha256(chunks : Array[WorldChunkRecord]) -> String {
  let sorted : Array[WorldChunkRecord] = []
  for ch in chunks {
    sorted.push(ch)
  }
  sorted.sort_by(fn(a, b) { compare_chunk_coords(a.cx, a.cz, b.cx, b.cz) })
  let sb = StringBuilder(capacity=sorted.length() * 80 + 32)
  sb.write_string("slnc-chunks-v1:")
  sb.write_string(sorted.length().to_string())
  for ch in sorted {
    sb.write_char('|')
    sb.write_string(ch.cx.to_string())
    sb.write_char(',')
    sb.write_string(ch.cz.to_string())
    sb.write_char('=')
    sb.write_string(@idb.sha256_bytes(ch.bytes))
  }
  @idb.sha256_string(sb.to_string())
}

///|
/// Strict RFC-3629 UTF-8 decoder rejecting truncated, overlong, and surrogate sequences.
fn decode_utf8_bytes_strict(data : Bytes) -> Result[String, String] {
  let len = data.length()
  let sb = StringBuilder(capacity=len)
  let mut i = 0
  while i < len {
    let b0 = data[i].to_int() & 0xFF
    if b0 < 0x80 {
      sb.write_char(b0.unsafe_to_char())
      i = i + 1
    } else if (b0 & 0xE0) == 0xC0 {
      if i + 1 >= len {
        return Err("truncated 2-byte utf8 sequence")
      }
      let b1 = data[i + 1].to_int() & 0xFF
      if (b1 & 0xC0) != 0x80 {
        return Err("invalid utf8 continuation byte")
      }
      let cp = ((b0 & 0x1F) << 6) | (b1 & 0x3F)
      if cp < 0x80 {
        return Err("overlong 2-byte utf8 sequence")
      }
      sb.write_char(cp.unsafe_to_char())
      i = i + 2
    } else if (b0 & 0xF0) == 0xE0 {
      if i + 2 >= len {
        return Err("truncated 3-byte utf8 sequence")
      }
      let b1 = data[i + 1].to_int() & 0xFF
      let b2 = data[i + 2].to_int() & 0xFF
      if (b1 & 0xC0) != 0x80 || (b2 & 0xC0) != 0x80 {
        return Err("invalid utf8 continuation byte")
      }
      let cp = ((b0 & 0x0F) << 12) | ((b1 & 0x3F) << 6) | (b2 & 0x3F)
      if cp < 0x800 || (cp >= 0xD800 && cp <= 0xDFFF) {
        return Err("invalid or surrogate 3-byte utf8 sequence")
      }
      sb.write_char(cp.unsafe_to_char())
      i = i + 3
    } else if (b0 & 0xF8) == 0xF0 {
      if i + 3 >= len {
        return Err("truncated 4-byte utf8 sequence")
      }
      let b1 = data[i + 1].to_int() & 0xFF
      let b2 = data[i + 2].to_int() & 0xFF
      let b3 = data[i + 3].to_int() & 0xFF
      if (b1 & 0xC0) != 0x80 ||
        (b2 & 0xC0) != 0x80 ||
        (b3 & 0xC0) != 0x80 {
        return Err("invalid utf8 continuation byte")
      }
      let cp = ((b0 & 0x07) << 18) |
        ((b1 & 0x3F) << 12) |
        ((b2 & 0x3F) << 6) |
        (b3 & 0x3F)
      if cp < 0x10000 || cp > 0x10FFFF {
        return Err("out-of-range 4-byte utf8 sequence")
      }
      sb.write_char(cp.unsafe_to_char())
      i = i + 4
    } else {
      return Err("invalid utf8 leading byte")
    }
  }
  Ok(sb.to_string())
}

// ============================================================================
// JSON Codecs for `slot_index` and `world_meta` Stores
// ============================================================================

///|
fn empty_slot_directory(schema_version : Int32) -> WorldSlotDirectory {
  { schema_version, active_id: "", next_seq: 1, slots: [] }
}

///|
fn encode_world_record_meta_json(meta : WorldRecordMeta) -> Json {
  Json::object(
    Map([
      ("id", Json::string(meta.id)),
      ("name", Json::string(meta.name)),
      ("seed", Json::string(meta.seed)),
      ("mode", Json::string(meta.mode)),
      ("difficulty", Json::string(meta.difficulty)),
      ("rev", Json::number(meta.rev.to_double())),
      ("created_ms", Json::number(safe_finite(meta.created_ms))),
      ("updated_ms", Json::number(safe_finite(meta.updated_ms))),
      ("world_hash", Json::string(meta.world_hash)),
      ("chunks_sha256", Json::string(meta.chunks_sha256)),
      ("voxel_edits", Json::number(meta.voxel_edits.to_double())),
      ("inv_items", Json::number(meta.inv_items.to_double())),
      ("chunk_count", Json::number(meta.chunk_count.to_double())),
    ]),
  )
}

///|
fn parse_world_record_meta_json(j : Json) -> WorldRecordMeta? {
  match j {
    Object(m) => {
      let id = match m.get("id") {
        Some(String(s)) if s.length() > 0 => s
        _ => return None
      }
      let name = match m.get("name") {
        Some(String(s)) if s.length() > 0 => s
        _ => return None
      }
      let seed = match m.get("seed") {
        Some(String(s)) if s.length() > 0 => s
        _ => return None
      }
      let mode = match m.get("mode") {
        Some(String(s)) => s
        _ => "survival"
      }
      let difficulty = match m.get("difficulty") {
        Some(String(s)) => s
        _ => "moonmeadow"
      }
      let rev = match m.get("rev") {
        Some(v) =>
          match json_exact_int(v) {
            Some(r) if r >= 0 && r <= MAX_SLOT_REV => r
            _ => return None
          }
        None => return None
      }
      let created_ms = match m.get("created_ms") {
        Some(v) => json_finite_double(v).unwrap_or(0.0)
        None => 0.0
      }
      let updated_ms = match m.get("updated_ms") {
        Some(v) => json_finite_double(v).unwrap_or(created_ms)
        None => created_ms
      }
      let world_hash = match m.get("world_hash") {
        Some(String(s)) => s
        _ => ""
      }
      let chunks_sha256 = match m.get("chunks_sha256") {
        Some(String(s)) => s
        _ => ""
      }
      let voxel_edits = match m.get("voxel_edits") {
        Some(v) => json_exact_int(v).unwrap_or(0)
        None => 0
      }
      let inv_items = match m.get("inv_items") {
        Some(v) => json_exact_int(v).unwrap_or(0)
        None => 0
      }
      let chunk_count = match m.get("chunk_count") {
        Some(v) => json_exact_int(v).unwrap_or(0)
        None => 0
      }
      Some({
        id,
        name,
        seed,
        mode,
        difficulty,
        rev,
        created_ms,
        updated_ms,
        world_hash,
        chunks_sha256,
        voxel_edits,
        inv_items,
        chunk_count,
      })
    }
    _ => None
  }
}

///|
fn encode_slot_directory_json(dir : WorldSlotDirectory) -> Json {
  let slots_j : Array[Json] = []
  for s in dir.slots {
    slots_j.push(encode_world_record_meta_json(s))
  }
  Json::object(
    Map([
      ("schema_version", Json::number(dir.schema_version.to_double())),
      ("active_id", Json::string(dir.active_id)),
      ("next_seq", Json::number(dir.next_seq.to_double())),
      ("slots", Json::array(slots_j)),
    ]),
  )
}

///|
fn parse_slot_directory_json(
  j : Json,
  fallback_schema_version : Int32,
) -> WorldSlotDirectory? {
  match j {
    Object(m) => {
      let schema_version = match m.get("schema_version") {
        Some(v) => json_exact_int(v).unwrap_or(fallback_schema_version)
        None => fallback_schema_version
      }
      let active_id = match m.get("active_id") {
        Some(String(s)) => s
        _ => ""
      }
      let next_seq = match m.get("next_seq") {
        Some(v) => json_exact_int(v).unwrap_or(1).max(1)
        None => 1
      }
      let slots : Array[WorldRecordMeta] = []
      match m.get("slots") {
        Some(Array(arr)) =>
          for item in arr {
            match parse_world_record_meta_json(item) {
              Some(meta) => slots.push(meta)
              None => return None
            }
          }
        None => ()
        _ => return None
      }
      Some({ schema_version, active_id, next_seq, slots })
    }
    _ => None
  }
}

///|
fn encode_world_meta_record_json(
  meta : WorldRecordMeta,
  state_json : String,
  chunk_coords : Array[(Int32, Int32)],
  schema_version : Int32,
) -> Json {
  let sorted_coords : Array[(Int32, Int32)] = []
  for c in chunk_coords {
    sorted_coords.push(c)
  }
  sorted_coords.sort_by(fn(a, b) { compare_chunk_coords(a.0, a.1, b.0, b.1) })
  let ck_j : Array[Json] = []
  for c in sorted_coords {
    ck_j.push(Json::string(chunk_coord_tag(c.0, c.1)))
  }
  Json::object(
    Map([
      ("schema", Json::string(IDB_WORLD_RECORD_SCHEMA)),
      ("schema_version", Json::number(schema_version.to_double())),
      ("id", Json::string(meta.id)),
      ("name", Json::string(meta.name)),
      ("seed", Json::string(meta.seed)),
      ("mode", Json::string(meta.mode)),
      ("difficulty", Json::string(meta.difficulty)),
      ("rev", Json::number(meta.rev.to_double())),
      ("created_ms", Json::number(safe_finite(meta.created_ms))),
      ("updated_ms", Json::number(safe_finite(meta.updated_ms))),
      ("world_hash", Json::string(meta.world_hash)),
      ("chunks_sha256", Json::string(meta.chunks_sha256)),
      ("voxel_edits", Json::number(meta.voxel_edits.to_double())),
      ("inv_items", Json::number(meta.inv_items.to_double())),
      ("chunk_count", Json::number(sorted_coords.length().to_double())),
      ("chunk_keys", Json::array(ck_j)),
      ("state_json", Json::string(state_json)),
    ]),
  )
}

///|
priv struct ParsedWorldMetaRecord {
  meta : WorldRecordMeta
  state_json : String
  chunk_coords : Array[(Int32, Int32)]
}

///|
fn parse_world_meta_record_json(j : Json) -> ParsedWorldMetaRecord? {
  match j {
    Object(m) => {
      match m.get("schema") {
        Some(String(sc)) if sc == IDB_WORLD_RECORD_SCHEMA => ()
        _ => return None
      }
      let meta = match parse_world_record_meta_json(j) {
        Some(parsed) => parsed
        None => return None
      }
      let state_json = match m.get("state_json") {
        Some(String(s)) if s.length() > 0 => s
        _ => return None
      }
      let chunk_coords : Array[(Int32, Int32)] = []
      let seen : Map[String, Bool] = Map([])
      match m.get("chunk_keys") {
        Some(Array(arr)) =>
          for item in arr {
            match item {
              String(tag) =>
                match parse_chunk_coord_tag(tag) {
                  Some((cx, cz)) => {
                    let norm = chunk_coord_tag(cx, cz)
                    if seen.contains(norm) {
                      return None
                    }
                    seen[norm] = true
                    chunk_coords.push((cx, cz))
                  }
                  None => return None
                }
              _ => return None
            }
          }
        None => ()
        _ => return None
      }
      let synced_meta : WorldRecordMeta = {
        ..meta,
        chunk_count: chunk_coords.length(),
      }
      Some({ meta: synced_meta, state_json, chunk_coords })
    }
    _ => None
  }
}

///|
fn find_dir_slot(dir : WorldSlotDirectory, world_id : String) -> Int32 {
  for i = 0; i < dir.slots.length(); i = i + 1 {
    if dir.slots[i].id == world_id {
      return i
    }
  }
  -1
}

///|
fn directory_with_upserted_slot(
  dir : WorldSlotDirectory,
  meta : WorldRecordMeta,
  set_active : Bool,
  schema_version : Int32,
) -> WorldSlotDirectory {
  let slots : Array[WorldRecordMeta] = []
  let mut replaced = false
  for s in dir.slots {
    if s.id == meta.id {
      slots.push(meta)
      replaced = true
    } else {
      slots.push(s)
    }
  }
  if !replaced {
    slots.push(meta)
  }
  let active_id = if set_active || dir.active_id.length() == 0 {
    meta.id
  } else {
    dir.active_id
  }
  let next_seq = dir.next_seq.max(slots.length() + 1)
  { schema_version, active_id, next_seq, slots }
}

///|
fn directory_without_slot(
  dir : WorldSlotDirectory,
  world_id : String,
  schema_version : Int32,
) -> WorldSlotDirectory {
  let slots : Array[WorldRecordMeta] = []
  for s in dir.slots {
    if s.id != world_id {
      slots.push(s)
    }
  }
  let active_id = if dir.active_id == world_id {
    if slots.length() > 0 {
      slots[0].id
    } else {
      ""
    }
  } else {
    dir.active_id
  }
  let next_seq = dir.next_seq.max(slots.length() + 1)
  { schema_version, active_id, next_seq, slots }
}

///|
fn map_idb_error(err : @idb.IdbError, world_id : String) -> WorldStoreError {
  match err {
    @idb.UnsupportedTarget(m) => StoreUnavailable(m)
    @idb.LockUnavailable(m) => LockUnavailable(m)
    @idb.QuotaExceeded(m) => QuotaExceeded(world_id~, reason=m, offer_export=true)
    @idb.StorageLost(m) => StorageLost(m)
    @idb.Cancelled => Cancelled
    @idb.CorruptBackup(m) => InvalidBackup(m)
    @idb.UnsupportedBackupVersion(v) => UnsupportedBackupVersion(v)
    @idb.Blocked => StoreUnavailable("IndexedDB open blocked by another tab")
    @idb.VersionDowngrade =>
      StoreUnavailable("IndexedDB schema version downgrade rejected")
    @idb.MigrationFailed(m) => TxAborted("schema migration failed: " + m)
    @idb.TxAborted(m) => TxAborted(m)
    @idb.CommitReadbackFailed(reason~, ..) => TxAborted(reason)
    @idb.RevisionConflict(..) => TxAborted("database revision conflict")
    @idb.RevisionExhausted(_) => TxAborted("database revision exhausted")
    @idb.InvalidContinuation(m) => TxAborted(m)
  }
}

// ============================================================================
// `WorldStoreIdb` Handle & Lifecycle (`SCJ-001`, `SCJ-006`)
// ============================================================================

///|
/// High-level asynchronous transactional IndexedDB world store for SelûneCraft.
/// Owns schema versioning, exclusive Web Lock serialization, in-transaction
/// revision CAS, legacy migration, SHA-256 world-scoped backups, revision
/// notices, and `StorageManager` quota/persistence status.
pub struct WorldStoreIdb {
  priv port : &@idb.IndexedDbPort
  priv schema : @idb.IdbSchema
  priv lock_name : String
  priv client_id : String
  priv upgraded_from : Int32?
  priv mut last_revision : @idb.RevisionToken
  priv mut last_persistence : PersistenceStatus
  priv mut closed : Bool
}

///|
/// Opens SelûneCraft's IndexedDB world store in the live browser (`SCJ-001`, `SCJ-006`).
/// Reports `StoreUnavailable` cleanly when IndexedDB is unsupported or blocked.
pub fn WorldStoreIdb::open_browser(
  client_id? : String = "",
  db_name? : String = IDB_DB_NAME,
  on_state? : (@idb.OpenState) -> Unit,
  on_done : (Result[WorldStoreIdb, WorldStoreError]) -> Unit,
) -> @jweb.AbortHandle {
  if !@idb.BrowserIndexedDb::is_supported() {
    on_done(
      Err(
        StoreUnavailable(
          "IndexedDB is unavailable in this environment; in-memory edits can still be exported to a file.",
        ),
      ),
    )
    return @jweb.AbortHandle::noop()
  }
  let browser_port = @idb.BrowserIndexedDb::new(client_id~)
  let cid = browser_port.client_id()
  let schema = selunecraft_idb_schema(db_name~)
  let state_cb = match on_state {
    Some(f) => f
    None => fn(_) { () }
  }
  @idb.IndexedDbPort::open(browser_port, schema, state_cb, fn(res) {
    match res {
      Err(e) => on_done(Err(map_idb_error(e, "")))
      Ok(outcome) =>
        on_done(
          Ok({
            port: browser_port,
            schema,
            lock_name: IDB_WORLD_LOCK_NAME,
            client_id: cid,
            upgraded_from: outcome.upgraded_from,
            last_revision: outcome.revision,
            last_persistence: NotPersisted,
            closed: false,
          }),
        )
    }
  })
}

///|
/// Opens SelûneCraft's IndexedDB world store backed by Jenevelle's deterministic
/// `MockIndexedDbPort` (optional `schema` allows testing v1 -> v2 upgrades, `SCJ-001`).
pub fn WorldStoreIdb::open_mock(
  port : @idb.MockIndexedDbPort,
  db_name? : String = IDB_DB_NAME,
  schema? : @idb.IdbSchema,
  on_state? : (@idb.OpenState) -> Unit,
  on_done : (Result[WorldStoreIdb, WorldStoreError]) -> Unit,
) -> @jweb.AbortHandle {
  let effective_schema = match schema {
    Some(s) => s
    None => selunecraft_idb_schema(db_name~)
  }
  let cid = port.client_id()
  let state_cb = match on_state {
    Some(f) => f
    None => fn(_) { () }
  }
  @idb.IndexedDbPort::open(port, effective_schema, state_cb, fn(res) {
    match res {
      Err(e) => on_done(Err(map_idb_error(e, "")))
      Ok(outcome) =>
        on_done(
          Ok({
            port,
            schema: effective_schema,
            lock_name: IDB_WORLD_LOCK_NAME,
            client_id: cid,
            upgraded_from: outcome.upgraded_from,
            last_revision: outcome.revision,
            last_persistence: NotPersisted,
            closed: false,
          }),
        )
    }
  })
}

///|
pub fn WorldStoreIdb::close(self : WorldStoreIdb) -> Unit {
  self.closed = true
  self.port.close()
}

///|
pub fn WorldStoreIdb::is_open(self : WorldStoreIdb) -> Bool {
  !self.closed
}

///|
pub fn WorldStoreIdb::client_id(self : WorldStoreIdb) -> String {
  self.client_id
}

///|
pub fn WorldStoreIdb::schema_version(self : WorldStoreIdb) -> Int32 {
  self.schema.version
}

///|
pub fn WorldStoreIdb::upgraded_from(self : WorldStoreIdb) -> Int32? {
  self.upgraded_from
}

///|
pub fn WorldStoreIdb::current_db_revision(
  self : WorldStoreIdb,
) -> @idb.RevisionToken {
  self.last_revision
}

///|
/// Allocates a unique `(world_id, world_name)` guaranteed distinct from every
/// existing slot in `dir`, even when two worlds share the exact same seed (`SCJ-004`).
pub fn WorldStoreIdb::allocate_slot_id(
  dir : WorldSlotDirectory,
  seed : String,
  mode : String,
  instance_tag? : String = "",
) -> (String, String) {
  let mut seq = dir.next_seq.max(dir.slots.length() + 1)
  let suffix = if instance_tag.length() > 0 { "-" + instance_tag } else { "" }
  let mut candidate_id = "w-" + seed + "-" + seq.to_string() + suffix
  while find_dir_slot(dir, candidate_id) >= 0 {
    seq = seq + 1
    candidate_id = "w-" + seed + "-" + seq.to_string() + suffix
  }
  let label_mode = if mode == "creative" { "Creative" } else { "Survival" }
  let name = label_mode + " #" + seq.to_string() + " (Seed " + seed + ")"
  (candidate_id, name)
}

///|
fn WorldStoreIdb::note_revision(
  self : WorldStoreIdb,
  rev : @idb.RevisionToken,
) -> Unit {
  if @idb.revision_compare(rev, self.last_revision) > 0 {
    self.last_revision = rev
  }
}

///|
/// Acquires the shared Web Lock `self.lock_name` and holds it until `run_body`'s
/// IndexedDB transaction commits or aborts (`SCJ-004`, `SCJ-006`).
fn[T] WorldStoreIdb::with_world_lock(
  self : WorldStoreIdb,
  run_body : ((Result[T, WorldStoreError]) -> Unit) -> @jweb.AbortHandle,
  on_done : (Result[T, WorldStoreError]) -> Unit,
) -> @jweb.AbortHandle {
  if self.closed {
    on_done(Err(StorageLost("world store connection is closed")))
    return @jweb.AbortHandle::noop()
  }
  let settled : Ref[Bool] = { val: false }
  let body_result : Ref[Result[T, WorldStoreError]?] = { val: None }
  let tx_abort : Ref[@jweb.AbortHandle?] = { val: None }
  let finish = fn(r : Result[T, WorldStoreError]) {
    if !settled.val {
      settled.val = true
      on_done(r)
    }
  }
  let lock_abort = self.port.with_exclusive_lock(
    self.lock_name,
    fn(release) {
      let handle = run_body(fn(res) {
        body_result.val = Some(res)
        release()
      })
      tx_abort.val = Some(handle)
    },
    fn(lock_res) {
      match lock_res {
        Ok(_) =>
          match body_result.val {
            Some(r) => finish(r)
            None => finish(Err(TxAborted("lock released without transaction outcome")))
          }
        Err(e) => finish(Err(map_idb_error(e, "")))
      }
    },
  )
  @jweb.AbortHandle::new(fn() {
    lock_abort.abort()
    match tx_abort.val {
      Some(h) => h.abort()
      None => ()
    }
  })
}

// ============================================================================
// Read Operations: `list_slots`, `load_world` (`SCJ-001`, `SCJ-002`, `SCJ-006`)
// ============================================================================

///|
/// Lists the committed world slot directory from `slot_index` in a ReadOnly tx.
pub fn WorldStoreIdb::list_slots(
  self : WorldStoreIdb,
  on_done : (Result[WorldSlotDirectory, WorldStoreError]) -> Unit,
) -> @jweb.AbortHandle {
  if self.closed {
    on_done(Err(StorageLost("world store connection is closed")))
    return @jweb.AbortHandle::noop()
  }
  let plan = @idb.TxPlan::new([IDB_STORE_SLOT_INDEX], @idb.ReadOnly, [
    @idb.Get(
      store=IDB_STORE_SLOT_INDEX,
      key=@idb.StringKey(IDB_SLOT_INDEX_KEY),
    ),
  ])
  self.port.run_tx(plan, fn(res) {
    match res {
      Err(e) => on_done(Err(map_idb_error(e, "")))
      Ok(outcome) => {
        self.note_revision(outcome.revision)
        if outcome.results.length() == 0 {
          on_done(Ok(empty_slot_directory(self.schema.version)))
          return
        }
        match outcome.results[0] {
          @idb.ValueResult(None) =>
            on_done(Ok(empty_slot_directory(self.schema.version)))
          @idb.ValueResult(Some(@idb.JsonVal(j))) =>
            match parse_slot_directory_json(j, self.schema.version) {
              Some(dir) => on_done(Ok(dir))
              None =>
                on_done(
                  Err(ValidationError("corrupt slot_index directory record")),
                )
            }
          _ =>
            on_done(
              Err(ValidationError("unexpected value type in slot_index store")),
            )
        }
      }
    }
  })
}

///|
fn extract_loaded_snapshot(
  world_id : String,
  meta_res : @idb.TxStepResult,
  chunks_res : @idb.TxStepResult,
) -> Result[WorldSnapshot, WorldStoreError] {
  let parsed_meta = match meta_res {
    @idb.ValueResult(None) =>
      return Err(NotFound("world not found: " + world_id))
    @idb.ValueResult(Some(@idb.JsonVal(j))) =>
      match parse_world_meta_record_json(j) {
        Some(pm) => pm
        None =>
          return Err(
            ValidationError("corrupt world_meta record for " + world_id),
          )
      }
    _ =>
      return Err(
        ValidationError("unexpected value type in world_meta for " + world_id),
      )
  }
  let chunks : Array[WorldChunkRecord] = []
  let loaded_coords : Map[String, Bool] = Map([])
  match chunks_res {
    @idb.RangeResult(page) =>
      for rec in page.records {
        match (rec.primary_key, rec.value) {
          (@idb.StringKey(k), @idb.BytesVal(b)) =>
            match parse_world_chunk_key(k, world_id) {
              Some((cx, cz)) => {
                match validate_chunk_binary(b) {
                  Err(reason) =>
                    return Err(
                      ValidationError(
                        "corrupt binary chunk " + k + ": " + reason,
                      ),
                    )
                  Ok(_) => ()
                }
                let tag = chunk_coord_tag(cx, cz)
                if loaded_coords.contains(tag) {
                  return Err(ValidationError("duplicate chunk record: " + k))
                }
                loaded_coords[tag] = true
                chunks.push({ cx, cz, bytes: b })
              }
              None => ()
            }
          (@idb.StringKey(k), _) =>
            if parse_world_chunk_key(k, world_id) is Some(_) {
              return Err(
                ValidationError("non-binary chunk payload for key: " + k),
              )
            }
          _ => ()
        }
      }
    _ =>
      return Err(
        ValidationError("unexpected range query result for world_chunks"),
      )
  }
  // Verify every chunk referenced in world_meta exists in world_chunks
  for coord in parsed_meta.chunk_coords {
    let tag = chunk_coord_tag(coord.0, coord.1)
    if !loaded_coords.contains(tag) {
      return Err(
        ValidationError(
          "missing binary chunk " + tag + " for world " + world_id,
        ),
      )
    }
  }
  chunks.sort_by(fn(a, b) { compare_chunk_coords(a.cx, a.cz, b.cx, b.cz) })
  let computed_chunks_sha = compute_chunks_sha256(chunks)
  if parsed_meta.meta.chunks_sha256.length() > 0 &&
    parsed_meta.meta.chunks_sha256 != computed_chunks_sha {
    return Err(
      ValidationError(
        "chunks_sha256 mismatch for world " + world_id,
      ),
    )
  }
  let meta : WorldRecordMeta = {
    ..parsed_meta.meta,
    chunk_count: chunks.length(),
    chunks_sha256: computed_chunks_sha,
  }
  Ok({ meta, state_json: parsed_meta.state_json, chunks })
}

///|
/// Reads a single consistent snapshot of `world_id` (`world_meta` + all binary
/// `world_chunks`) inside ONE `ReadOnly` IndexedDB transaction (`SCJ-002`, `SCJ-006`).
pub fn WorldStoreIdb::load_world(
  self : WorldStoreIdb,
  world_id : String,
  on_done : (Result[WorldLoadOutcome, WorldStoreError]) -> Unit,
) -> @jweb.AbortHandle {
  if self.closed {
    on_done(Err(StorageLost("world store connection is closed")))
    return @jweb.AbortHandle::noop()
  }
  if world_id.length() == 0 {
    on_done(Err(ValidationError("world_id must be non-empty")))
    return @jweb.AbortHandle::noop()
  }
  let plan = @idb.TxPlan::new(
    [IDB_STORE_WORLD_META, IDB_STORE_WORLD_CHUNKS],
    @idb.ReadOnly,
    [
      @idb.Get(store=IDB_STORE_WORLD_META, key=@idb.StringKey(world_id)),
      @idb.ReadRange({
        store: IDB_STORE_WORLD_CHUNKS,
        index: None,
        range: world_chunk_key_range(world_id),
        direction: @idb.Next,
        limit: @idb.default_max_backup_records,
        continuation: None,
      }),
    ],
  )
  self.port.run_tx(plan, fn(res) {
    match res {
      Err(e) => on_done(Err(map_idb_error(e, world_id)))
      Ok(outcome) => {
        self.note_revision(outcome.revision)
        if outcome.results.length() < 2 {
          on_done(Err(TxAborted("incomplete load_world transaction results")))
          return
        }
        match
          extract_loaded_snapshot(
            world_id,
            outcome.results[0],
            outcome.results[1],
          ) {
          Err(e) => on_done(Err(e))
          Ok(snapshot) =>
            on_done(Ok({ snapshot, db_revision: outcome.revision }))
        }
      }
    }
  })
}

// ============================================================================
// Atomic Single-Transaction World Commit (`SCJ-002`, `SCJ-004`, `SCJ-005`)
// ============================================================================

///|
///|
/// Fast, zero-world-allocation validator for `selunecraft-save/2` JSON during
/// `save_world` (`SC2-NAV-013`). Avoids cloning the 602k-voxel world and running
/// full relighting on every periodic autosave while still rejecting corrupt/malformed
/// JSON, schema mismatches, bad seeds/modes, non-finite player poses, and invalid
/// voxel deltas before opening any IndexedDB write transaction.
fn validate_save_state_json_fast(state_json : String) -> Bool {
  let parsed = @json.parse(state_json) catch { _ => return false }
  let root = match parsed {
    Object(m) => m
    _ => return false
  }
  match root.get("schema") {
    Some(String(s)) if s == SAVE_SCHEMA => ()
    _ => return false
  }
  match root.get("seed") {
    Some(String(s)) =>
      match parse_u64_decimal(s) {
        Some(_) => ()
        None => return false
      }
    Some(Number(n, ..)) =>
      if n.is_nan() ||
        n.is_inf() ||
        @math.floor(n) != n ||
        n < 0.0 ||
        n > 9007199254740991.0 {
        return false
      }
    _ => return false
  }
  match root.get("mode") {
    Some(String(ms)) =>
      match @survival.GameMode::from_name(ms) {
        Some(_) => ()
        None => return false
      }
    None => ()
    _ => return false
  }
  match root.get("world_id") {
    Some(String(wid)) if wid.length() > 0 => ()
    None => ()
    _ => return false
  }
  match root.get("world_name") {
    Some(String(wname)) if wname.length() > 0 => ()
    None => ()
    _ => return false
  }
  match root.get("save_rev") {
    Some(j) =>
      match json_exact_int(j) {
        Some(r) if r >= 0 => ()
        _ => return false
      }
    None => ()
  }
  match root.get("tod") {
    Some(j) => if json_finite_double(j) is None { return false }
    None => ()
  }
  match root.get("lunar_phase") {
    Some(j) => if json_exact_int(j) is None { return false }
    None => ()
  }
  match root.get("player") {
    Some(Object(pm)) => {
      for key in ["x", "y", "z", "yaw", "pitch"] {
        match pm.get(key) {
          Some(j) => if json_finite_double(j) is None { return false }
          None => ()
        }
      }
    }
    None => ()
    _ => return false
  }
  match root.get("voxel_delta") {
    Some(Array(deltas)) =>
      for entry in deltas {
        match entry {
          Array(triple) if triple.length() >= 3 => {
            let vidx_ok = match json_exact_int(triple[0]) {
              Some(v) => v >= 0 && v < @world.WORLD_VOXEL_COUNT
              None => false
            }
            let bid_ok = match json_exact_int(triple[1]) {
              Some(b) => b >= 0 && b <= @world.MAX_BLOCK_ID
              None => false
            }
            let meta_ok = match json_exact_int(triple[2]) {
              Some(m) => m >= 0 && m <= 255
              None => false
            }
            if !vidx_ok || !bid_ok || !meta_ok {
              return false
            }
          }
          _ => return false
        }
      }
    None => ()
    _ => return false
  }
  true
}

///|
fn is_lower_hex_sha256(s : String) -> Bool {
  if s.length() != 64 {
    return false
  }
  for i = 0; i < 64; i = i + 1 {
    let c = s[i].to_int()
    let ok = (c >= 48 && c <= 57) || (c >= 97 && c <= 102)
    if !ok {
      return false
    }
  }
  true
}

///|
fn validate_save_request(req : WorldSaveRequest) -> Result[Unit, WorldStoreError] {
  if req.meta.id.length() == 0 {
    return Err(ValidationError("world_id must be non-empty"))
  }
  if req.meta.name.length() == 0 {
    return Err(ValidationError("world_name must be non-empty"))
  }
  if req.meta.seed.length() == 0 {
    return Err(ValidationError("seed must be non-empty"))
  }
  if req.meta.rev < 0 || req.meta.rev > MAX_SLOT_REV {
    return Err(ValidationError("world revision out of range 0..=1000000"))
  }
  match req.expected_rev {
    Some(r) if r < 0 || r > MAX_SLOT_REV =>
      return Err(
        ValidationError("expected revision out of range 0..=1000000"),
      )
    _ => ()
  }
  let seen_coords : Map[String, Bool] = Map([])
  for ch in req.changed_chunks {
    let tag = chunk_coord_tag(ch.cx, ch.cz)
    if !is_valid_world_chunk_coord(ch.cx, ch.cz) {
      return Err(
        ValidationError("out-of-bounds chunk coordinate in save: " + tag),
      )
    }
    if seen_coords.contains(tag) {
      return Err(ValidationError("duplicate chunk coordinate in save: " + tag))
    }
    seen_coords[tag] = true
    match validate_chunk_binary(ch.bytes) {
      Err(reason) =>
        return Err(
          ValidationError("invalid binary chunk " + tag + ": " + reason),
        )
      Ok(_) => ()
    }
  }
  for rc in req.removed_chunks {
    if !is_valid_world_chunk_coord(rc.0, rc.1) {
      return Err(
        ValidationError(
          "out-of-bounds removed chunk coordinate in save: " +
          chunk_coord_tag(rc.0, rc.1),
        ),
      )
    }
  }
  // Strictly validate Survival Depth state JSON BEFORE opening any write tx
  // without cloning the 602k-voxel world or running full relighting (`SC2-NAV-013`).
  if !validate_save_state_json_fast(req.state_json) {
    return Err(
      ValidationError("world state JSON or chunks failed strict validation"),
    )
  }
  Ok(())
}

///|
/// Atomically commits `world_meta`, changed binary `world_chunks` (`BytesVal`),
/// and `slot_index` in ONE single `ReadWrite` IndexedDB transaction under the
/// shared exclusive Web Lock (`SCJ-002`, `SCJ-004`, `SCJ-005`, `SCJ-009`).
///
/// Enforces application-level world revision CAS inside the transaction via
/// `ThenStep` so stale writers are rejected even if a BroadcastChannel notice
/// was dropped, while leaving prior committed revisions and the stale tab's
/// in-memory snapshot intact.
pub fn WorldStoreIdb::save_world(
  self : WorldStoreIdb,
  req : WorldSaveRequest,
  on_done : (Result[WorldSaveOutcome, WorldStoreError]) -> Unit,
) -> @jweb.AbortHandle {
  match validate_save_request(req) {
    Err(e) => {
      on_done(Err(e))
      return @jweb.AbortHandle::noop()
    }
    Ok(_) => ()
  }
  let world_id = req.meta.id
  let schema_ver = self.schema.version
  self.with_world_lock(
    fn(finish_body) {
      let conflict_ref : Ref[(Int32, Int32)?] = { val: None }
      let validation_err_ref : Ref[String?] = { val: None }
      let committed_rev_ref : Ref[Int32] = { val: 0 }
      let removed_count_ref : Ref[Int32] = { val: 0 }
      let mut bytes_written = 0
      for ch in req.changed_chunks {
        bytes_written = bytes_written + ch.bytes.length()
      }
      let step = @idb.ThenStep(
        first=@idb.Sequence([
          @idb.Get(
            store=IDB_STORE_SLOT_INDEX,
            key=@idb.StringKey(IDB_SLOT_INDEX_KEY),
          ),
          @idb.Get(store=IDB_STORE_WORLD_META, key=@idb.StringKey(world_id)),
        ]),
        next=fn(first_res) {
          let (idx_res, meta_res) = match first_res {
            @idb.SeqResult(arr) if arr.length() >= 2 => (arr[0], arr[1])
            _ => return Err(@idb.TxAborted("unexpected save_world read result"))
          }
          let cur_dir = match idx_res {
            @idb.ValueResult(None) => empty_slot_directory(schema_ver)
            @idb.ValueResult(Some(@idb.JsonVal(j))) =>
              match parse_slot_directory_json(j, schema_ver) {
                Some(d) => d
                None => {
                  validation_err_ref.val = Some(
                    "corrupt slot_index directory record",
                  )
                  return Err(@idb.TxAborted("corrupt_slot_index"))
                }
              }
            _ => {
              validation_err_ref.val = Some("invalid slot_index record type")
              return Err(@idb.TxAborted("invalid_slot_index"))
            }
          }
          let existing : ParsedWorldMetaRecord? = match meta_res {
            @idb.ValueResult(None) => None
            @idb.ValueResult(Some(@idb.JsonVal(j))) =>
              match parse_world_meta_record_json(j) {
                Some(pm) => Some(pm)
                None => {
                  validation_err_ref.val = Some(
                    "corrupt existing world_meta for " + world_id,
                  )
                  return Err(@idb.TxAborted("corrupt_world_meta"))
                }
              }
            _ => {
              validation_err_ref.val = Some("invalid world_meta record type")
              return Err(@idb.TxAborted("invalid_world_meta"))
            }
          }
          // In-transaction world revision CAS (`SCJ-004`, `SCJ-005`)
          let (next_rev, created_ms, prev_coords) = match existing {
            Some(ex) => {
              let exp = match req.expected_rev {
                Some(r) => r
                None => req.meta.rev
              }
              if ex.meta.rev != exp {
                conflict_ref.val = Some((exp, ex.meta.rev))
                return Err(@idb.TxAborted("world_revision_conflict"))
              }
              let (ok_step, _nb, planned_rev) = @formal_kernels.slot_ab_commit_step(
                0,
                ex.meta.rev,
                1,
                1,
                0,
              )
              if ok_step == 0 || planned_rev > MAX_SLOT_REV {
                validation_err_ref.val = Some(
                  "save revision limit (1000000) reached; export this world to a file",
                )
                return Err(@idb.TxAborted("revision_limit"))
              }
              let cr = if ex.meta.created_ms > 0.0 {
                ex.meta.created_ms
              } else {
                req.meta.updated_ms
              }
              (planned_rev, cr, ex.chunk_coords)
            }
            None => {
              match req.expected_rev {
                Some(exp) if exp != 0 => {
                  conflict_ref.val = Some((exp, 0))
                  return Err(@idb.TxAborted("world_revision_conflict"))
                }
                _ => ()
              }
              let cr = if req.meta.created_ms > 0.0 {
                req.meta.created_ms
              } else {
                req.meta.updated_ms
              }
              (1, cr, [])
            }
          }
          committed_rev_ref.val = next_rev

          // Compute exact chunk puts, deletes, and updated chunk coordinate manifest
          let follow_steps : Array[@idb.TxStep] = []
          let changed_set : Map[String, Bool] = Map([])
          for ch in req.changed_chunks {
            changed_set[chunk_coord_tag(ch.cx, ch.cz)] = true
          }
          let final_coord_map : Map[String, (Int32, Int32)] = Map([])
          let mut removed_n = 0
          if req.replace_all_chunks {
            for pc in prev_coords {
              let tag = chunk_coord_tag(pc.0, pc.1)
              if !changed_set.contains(tag) {
                follow_steps.push(
                  @idb.Delete(
                    store=IDB_STORE_WORLD_CHUNKS,
                    key=@idb.StringKey(world_chunk_key(world_id, pc.0, pc.1)),
                  ),
                )
                removed_n = removed_n + 1
              }
            }
          } else {
            for pc in prev_coords {
              final_coord_map[chunk_coord_tag(pc.0, pc.1)] = pc
            }
            for rc in req.removed_chunks {
              let tag = chunk_coord_tag(rc.0, rc.1)
              if final_coord_map.contains(tag) {
                final_coord_map.remove(tag)
              }
              if !changed_set.contains(tag) {
                follow_steps.push(
                  @idb.Delete(
                    store=IDB_STORE_WORLD_CHUNKS,
                    key=@idb.StringKey(world_chunk_key(world_id, rc.0, rc.1)),
                  ),
                )
                removed_n = removed_n + 1
              }
            }
          }
          for ch in req.changed_chunks {
            let tag = chunk_coord_tag(ch.cx, ch.cz)
            final_coord_map[tag] = (ch.cx, ch.cz)
            follow_steps.push(
              @idb.Put(
                store=IDB_STORE_WORLD_CHUNKS,
                key=@idb.StringKey(world_chunk_key(world_id, ch.cx, ch.cz)),
                value=@idb.BytesVal(ch.bytes),
              ),
            )
          }
          removed_count_ref.val = removed_n

          let final_coords : Array[(Int32, Int32)] = []
          for _, coord in final_coord_map {
            final_coords.push(coord)
          }
          final_coords.sort_by(fn(a, b) {
            compare_chunk_coords(a.0, a.1, b.0, b.1)
          })

          let no_chunk_delta = !req.replace_all_chunks &&
            req.changed_chunks.is_empty() &&
            req.removed_chunks.is_empty()
          let chunks_sha = if req.replace_all_chunks {
            let can_reuse_precomputed = is_lower_hex_sha256(
              req.meta.chunks_sha256,
            ) &&
              (match existing {
                None => true
                Some(ex) =>
                  req.changed_chunks.is_empty() ||
                  req.meta.chunks_sha256 != ex.meta.chunks_sha256
              })
            if can_reuse_precomputed {
              req.meta.chunks_sha256
            } else {
              compute_chunks_sha256(req.changed_chunks)
            }
          } else if no_chunk_delta {
            // Metadata-only autosave: stored chunks are untouched, so preserve prior verified digest (`SC2-NAV-013`).
            match existing {
              Some(ex) if req.meta.chunks_sha256.length() == 0 =>
                ex.meta.chunks_sha256
              _ => req.meta.chunks_sha256
            }
          } else {
            let mut stale_digest = false
            match existing {
              Some(ex) =>
                if req.meta.chunks_sha256.length() > 0 &&
                  req.meta.chunks_sha256 == ex.meta.chunks_sha256 &&
                  (!req.changed_chunks.is_empty() ||
                  !req.removed_chunks.is_empty()) {
                  stale_digest = true
                }
              None => ()
            }
            if stale_digest {
              ""
            } else {
              req.meta.chunks_sha256
            }
          }
          let preserved_voxel_edits = if no_chunk_delta &&
            req.meta.voxel_edits == 0 {
            match existing {
              Some(ex) if ex.meta.voxel_edits > 0 => ex.meta.voxel_edits
              _ => req.meta.voxel_edits
            }
          } else {
            req.meta.voxel_edits
          }
          let committed_meta : WorldRecordMeta = {
            ..req.meta,
            rev: next_rev,
            created_ms,
            chunks_sha256: chunks_sha,
            voxel_edits: preserved_voxel_edits,
            chunk_count: final_coords.length(),
          }
          follow_steps.push(
            @idb.Put(
              store=IDB_STORE_WORLD_META,
              key=@idb.StringKey(world_id),
              value=@idb.JsonVal(
                encode_world_meta_record_json(
                  committed_meta,
                  req.state_json,
                  final_coords,
                  schema_ver,
                ),
              ),
            ),
          )
          let next_dir = directory_with_upserted_slot(
            cur_dir,
            committed_meta,
            req.set_active,
            schema_ver,
          )
          follow_steps.push(
            @idb.Put(
              store=IDB_STORE_SLOT_INDEX,
              key=@idb.StringKey(IDB_SLOT_INDEX_KEY),
              value=@idb.JsonVal(encode_slot_directory_json(next_dir)),
            ),
          )
          Ok(follow_steps)
        },
      )
      let plan = @idb.TxPlan::new(
        [IDB_STORE_SLOT_INDEX, IDB_STORE_WORLD_META, IDB_STORE_WORLD_CHUNKS],
        @idb.ReadWrite,
        [step],
      )
      self.port.run_tx(plan, fn(res) {
        match res {
          Ok(outcome) => {
            self.note_revision(outcome.revision)
            finish_body(
              Ok({
                world_id,
                committed_rev: committed_rev_ref.val,
                db_revision: outcome.revision,
                chunks_written: req.changed_chunks.length(),
                chunks_removed: removed_count_ref.val,
                bytes_written,
              }),
            )
          }
          Err(e) =>
            match conflict_ref.val {
              Some((exp, actual)) =>
                finish_body(
                  Err(
                    RevisionConflict(
                      world_id~,
                      expected_rev=exp,
                      actual_rev=actual,
                    ),
                  ),
                )
              None =>
                match validation_err_ref.val {
                  Some(msg) => finish_body(Err(ValidationError(msg)))
                  None => finish_body(Err(map_idb_error(e, world_id)))
                }
            }
        }
      })
    },
    on_done,
  )
}

// ============================================================================
// Slot Mutations: `delete_slot` & `rename_slot` (`SCJ-004`)
// ============================================================================

///|
/// Atomically deletes `world_id`, all of its binary chunks, and its slot index
/// entry under the shared exclusive Web Lock with optional in-tx revision CAS (`SCJ-004`).
pub fn WorldStoreIdb::delete_slot(
  self : WorldStoreIdb,
  world_id : String,
  expected_rev? : Int32,
  on_done : (Result[WorldSlotDirectory, WorldStoreError]) -> Unit,
) -> @jweb.AbortHandle {
  if world_id.length() == 0 {
    on_done(Err(ValidationError("world_id must be non-empty")))
    return @jweb.AbortHandle::noop()
  }
  let schema_ver = self.schema.version
  self.with_world_lock(
    fn(finish_body) {
      let conflict_ref : Ref[(Int32, Int32)?] = { val: None }
      let not_found_ref : Ref[Bool] = { val: false }
      let next_dir_ref : Ref[WorldSlotDirectory] = {
        val: empty_slot_directory(schema_ver),
      }
      let step = @idb.ThenStep(
        first=@idb.Sequence([
          @idb.Get(
            store=IDB_STORE_SLOT_INDEX,
            key=@idb.StringKey(IDB_SLOT_INDEX_KEY),
          ),
          @idb.Get(store=IDB_STORE_WORLD_META, key=@idb.StringKey(world_id)),
          @idb.ReadRange({
            store: IDB_STORE_WORLD_CHUNKS,
            index: None,
            range: world_chunk_key_range(world_id),
            direction: @idb.Next,
            limit: @idb.default_max_backup_records,
            continuation: None,
          }),
        ]),
        next=fn(first_res) {
          let (idx_res, meta_res, chunks_res) = match first_res {
            @idb.SeqResult(arr) if arr.length() >= 3 => (arr[0], arr[1], arr[2])
            _ => return Err(@idb.TxAborted("unexpected delete_slot read result"))
          }
          let cur_dir = match idx_res {
            @idb.ValueResult(None) => empty_slot_directory(schema_ver)
            @idb.ValueResult(Some(@idb.JsonVal(j))) =>
              parse_slot_directory_json(j, schema_ver).unwrap_or(
                empty_slot_directory(schema_ver),
              )
            _ => empty_slot_directory(schema_ver)
          }
          let ex_meta = match meta_res {
            @idb.ValueResult(Some(@idb.JsonVal(j))) =>
              parse_world_meta_record_json(j)
            _ => None
          }
          let in_dir = find_dir_slot(cur_dir, world_id) >= 0
          if ex_meta is None && !in_dir {
            not_found_ref.val = true
            return Err(@idb.TxAborted("slot_not_found"))
          }
          match (expected_rev, ex_meta) {
            (Some(exp), Some(em)) if em.meta.rev != exp => {
              conflict_ref.val = Some((exp, em.meta.rev))
              return Err(@idb.TxAborted("world_revision_conflict"))
            }
            _ => ()
          }
          let follow : Array[@idb.TxStep] = []
          let deleted_keys : Map[String, Bool] = Map([])
          match chunks_res {
            @idb.RangeResult(page) =>
              for rec in page.records {
                match rec.primary_key {
                  @idb.StringKey(k) if parse_world_chunk_key(k, world_id)
                    is Some(_) =>
                    if !deleted_keys.contains(k) {
                      deleted_keys[k] = true
                      follow.push(
                        @idb.Delete(
                          store=IDB_STORE_WORLD_CHUNKS,
                          key=@idb.StringKey(k),
                        ),
                      )
                    }
                  _ => ()
                }
              }
            _ => ()
          }
          match ex_meta {
            Some(em) =>
              for c in em.chunk_coords {
                let k = world_chunk_key(world_id, c.0, c.1)
                if !deleted_keys.contains(k) {
                  deleted_keys[k] = true
                  follow.push(
                    @idb.Delete(
                      store=IDB_STORE_WORLD_CHUNKS,
                      key=@idb.StringKey(k),
                    ),
                  )
                }
              }
            None => ()
          }
          follow.push(
            @idb.Delete(
              store=IDB_STORE_WORLD_META,
              key=@idb.StringKey(world_id),
            ),
          )
          let next_dir = directory_without_slot(cur_dir, world_id, schema_ver)
          next_dir_ref.val = next_dir
          follow.push(
            @idb.Put(
              store=IDB_STORE_SLOT_INDEX,
              key=@idb.StringKey(IDB_SLOT_INDEX_KEY),
              value=@idb.JsonVal(encode_slot_directory_json(next_dir)),
            ),
          )
          Ok(follow)
        },
      )
      let plan = @idb.TxPlan::new(
        [IDB_STORE_SLOT_INDEX, IDB_STORE_WORLD_META, IDB_STORE_WORLD_CHUNKS],
        @idb.ReadWrite,
        [step],
      )
      self.port.run_tx(plan, fn(res) {
        match res {
          Ok(outcome) => {
            self.note_revision(outcome.revision)
            finish_body(Ok(next_dir_ref.val))
          }
          Err(e) =>
            if not_found_ref.val {
              finish_body(Err(NotFound("world not found: " + world_id)))
            } else {
              match conflict_ref.val {
                Some((exp, actual)) =>
                  finish_body(
                    Err(
                      RevisionConflict(
                        world_id~,
                        expected_rev=exp,
                        actual_rev=actual,
                      ),
                    ),
                  )
                None => finish_body(Err(map_idb_error(e, world_id)))
              }
            }
        }
      })
    },
    on_done,
  )
}

///|
/// Atomically renames `world_id` in both `world_meta` and `slot_index` under the
/// shared exclusive Web Lock with in-transaction revision CAS (`SCJ-004`).
pub fn WorldStoreIdb::rename_slot(
  self : WorldStoreIdb,
  world_id : String,
  new_name : String,
  expected_rev? : Int32,
  on_done : (Result[WorldRecordMeta, WorldStoreError]) -> Unit,
) -> @jweb.AbortHandle {
  if world_id.length() == 0 {
    on_done(Err(ValidationError("world_id must be non-empty")))
    return @jweb.AbortHandle::noop()
  }
  let trimmed = new_name.trim().to_owned()
  if trimmed.length() == 0 {
    on_done(Err(ValidationError("new world name must be non-empty")))
    return @jweb.AbortHandle::noop()
  }
  let schema_ver = self.schema.version
  self.with_world_lock(
    fn(finish_body) {
      let conflict_ref : Ref[(Int32, Int32)?] = { val: None }
      let not_found_ref : Ref[Bool] = { val: false }
      let updated_meta_ref : Ref[WorldRecordMeta?] = { val: None }
      let step = @idb.ThenStep(
        first=@idb.Sequence([
          @idb.Get(
            store=IDB_STORE_SLOT_INDEX,
            key=@idb.StringKey(IDB_SLOT_INDEX_KEY),
          ),
          @idb.Get(store=IDB_STORE_WORLD_META, key=@idb.StringKey(world_id)),
        ]),
        next=fn(first_res) {
          let (idx_res, meta_res) = match first_res {
            @idb.SeqResult(arr) if arr.length() >= 2 => (arr[0], arr[1])
            _ => return Err(@idb.TxAborted("unexpected rename_slot read result"))
          }
          let cur_dir = match idx_res {
            @idb.ValueResult(None) => empty_slot_directory(schema_ver)
            @idb.ValueResult(Some(@idb.JsonVal(j))) =>
              parse_slot_directory_json(j, schema_ver).unwrap_or(
                empty_slot_directory(schema_ver),
              )
            _ => empty_slot_directory(schema_ver)
          }
          let ex = match meta_res {
            @idb.ValueResult(Some(@idb.JsonVal(j))) =>
              match parse_world_meta_record_json(j) {
                Some(pm) => pm
                None => {
                  not_found_ref.val = true
                  return Err(@idb.TxAborted("corrupt_world_meta"))
                }
              }
            _ => {
              not_found_ref.val = true
              return Err(@idb.TxAborted("slot_not_found"))
            }
          }
          match expected_rev {
            Some(exp) if em_rev_mismatch(ex.meta.rev, exp) => {
              conflict_ref.val = Some((exp, ex.meta.rev))
              return Err(@idb.TxAborted("world_revision_conflict"))
            }
            _ => ()
          }
          let (ok_step, _nb, next_rev) = @formal_kernels.slot_ab_commit_step(
            0,
            ex.meta.rev,
            1,
            1,
            0,
          )
          if ok_step == 0 || next_rev > MAX_SLOT_REV {
            return Err(@idb.TxAborted("revision limit reached"))
          }
          let updated_meta : WorldRecordMeta = {
            ..ex.meta,
            name: trimmed,
            rev: next_rev,
            updated_ms: @browser.now_ms(),
          }
          updated_meta_ref.val = Some(updated_meta)
          let next_dir = directory_with_upserted_slot(
            cur_dir,
            updated_meta,
            false,
            schema_ver,
          )
          Ok([
            @idb.Put(
              store=IDB_STORE_WORLD_META,
              key=@idb.StringKey(world_id),
              value=@idb.JsonVal(
                encode_world_meta_record_json(
                  updated_meta,
                  ex.state_json,
                  ex.chunk_coords,
                  schema_ver,
                ),
              ),
            ),
            @idb.Put(
              store=IDB_STORE_SLOT_INDEX,
              key=@idb.StringKey(IDB_SLOT_INDEX_KEY),
              value=@idb.JsonVal(encode_slot_directory_json(next_dir)),
            ),
          ])
        },
      )
      let plan = @idb.TxPlan::new(
        [IDB_STORE_SLOT_INDEX, IDB_STORE_WORLD_META],
        @idb.ReadWrite,
        [step],
      )
      self.port.run_tx(plan, fn(res) {
        match res {
          Ok(outcome) => {
            self.note_revision(outcome.revision)
            match updated_meta_ref.val {
              Some(m) => finish_body(Ok(m))
              None => finish_body(Err(TxAborted("missing rename result")))
            }
          }
          Err(e) =>
            if not_found_ref.val {
              finish_body(Err(NotFound("world not found: " + world_id)))
            } else {
              match conflict_ref.val {
                Some((exp, actual)) =>
                  finish_body(
                    Err(
                      RevisionConflict(
                        world_id~,
                        expected_rev=exp,
                        actual_rev=actual,
                      ),
                    ),
                  )
                None => finish_body(Err(map_idb_error(e, world_id)))
              }
            }
        }
      })
    },
    on_done,
  )
}

///|
fn em_rev_mismatch(actual : Int32, expected : Int32) -> Bool {
  actual != expected
}

// ============================================================================
// Non-Destructive Legacy `localStorage` Migration (`SCJ-003`)
// ============================================================================

///|
fn is_migration_completed_record(val : @idb.IdbValue?) -> Bool {
  match val {
    Some(@idb.JsonVal(Object(m))) =>
      match m.get("completed") {
        Some(True) => true
        _ => false
      }
    _ => false
  }
}

///|
fn encode_migration_state_json(
  migrated_ids : Array[String],
  skipped_existing_ids : Array[String],
  unreadable_slots : Array[LegacyUnreadableSlot],
) -> Json {
  let mig_j : Array[Json] = []
  for id in migrated_ids {
    mig_j.push(Json::string(id))
  }
  let skip_j : Array[Json] = []
  for id in skipped_existing_ids {
    skip_j.push(Json::string(id))
  }
  let bad_j : Array[Json] = []
  for u in unreadable_slots {
    bad_j.push(
      Json::object(
        Map([
          ("source_key", Json::string(u.source_key)),
          ("world_id", Json::string(u.world_id)),
          ("reason", Json::string(u.reason)),
        ]),
      ),
    )
  }
  Json::object(
    Map([
      ("completed", Json::boolean(true)),
      ("version", Json::number(1.0)),
      ("completed_ms", Json::number(safe_finite(@browser.now_ms()))),
      ("migrated_ids", Json::array(mig_j)),
      ("skipped_existing_ids", Json::array(skip_j)),
      ("unreadable_slots", Json::array(bad_j)),
    ]),
  )
}

///|
/// Non-destructively migrates validated legacy `localStorage` saves
/// (`selunecraft-save-v2`, `selunecraft-worlds-v3`, `:c:` commit records, and
/// A/B slot fallbacks) into IndexedDB and records completion in `migration_state`
/// inside ONE single atomic IndexedDB transaction (`SCJ-003`).
///
/// - NEVER writes to or deletes any key in `legacy_port` (even on success).
/// - Safe to retry after an aborted transaction without duplicating slots or
///   overwriting newer IndexedDB slots.
/// - Reports unreadable legacy slots while leaving their raw data intact.
pub fn WorldStoreIdb::migrate_legacy_snapshots(
  self : WorldStoreIdb,
  legacy_port : @browser.StoragePort,
  on_done : (Result[LegacyMigrationReport, WorldStoreError]) -> Unit,
) -> @jweb.AbortHandle {
  // Strictly read-only inspection of legacy localStorage BEFORE acquiring IDB write tx
  let inspected = collect_legacy_local_storage_readonly(legacy_port)
  let schema_ver = self.schema.version
  self.with_world_lock(
    fn(finish_body) {
      let already_done_ref : Ref[Bool] = { val: false }
      let migrated_ref : Ref[Array[String]] = { val: [] }
      let skipped_ref : Ref[Array[String]] = { val: [] }
      let active_ref : Ref[String] = { val: "" }
      let step = @idb.ThenStep(
        first=@idb.Sequence([
          @idb.Get(
            store=IDB_STORE_MIGRATION_STATE,
            key=@idb.StringKey(IDB_MIGRATION_RECORD_KEY),
          ),
          @idb.Get(
            store=IDB_STORE_SLOT_INDEX,
            key=@idb.StringKey(IDB_SLOT_INDEX_KEY),
          ),
          @idb.ReadRange({
            store: IDB_STORE_WORLD_META,
            index: None,
            range: @idb.Unbounded,
            direction: @idb.Next,
            limit: @idb.default_max_backup_records,
            continuation: None,
          }),
        ]),
        next=fn(first_res) {
          let (mig_res, idx_res, meta_range_res) = match first_res {
            @idb.SeqResult(arr) if arr.length() >= 3 => (arr[0], arr[1], arr[2])
            _ => return Err(@idb.TxAborted("unexpected migration read result"))
          }
          let cur_dir = match idx_res {
            @idb.ValueResult(Some(@idb.JsonVal(j))) =>
              parse_slot_directory_json(j, schema_ver).unwrap_or(
                empty_slot_directory(schema_ver),
              )
            _ => empty_slot_directory(schema_ver)
          }
          match mig_res {
            @idb.ValueResult(v) if is_migration_completed_record(v) => {
              already_done_ref.val = true
              active_ref.val = cur_dir.active_id
              return Ok([])
            }
            _ => ()
          }
          // Collect all existing world IDs already committed in IndexedDB so we
          // NEVER create duplicates or overwrite newer IndexedDB slots on retry.
          let existing_ids : Map[String, Bool] = Map([])
          for s in cur_dir.slots {
            existing_ids[s.id] = true
          }
          match meta_range_res {
            @idb.RangeResult(page) =>
              for rec in page.records {
                match rec.primary_key {
                  @idb.StringKey(wid) if wid.length() > 0 =>
                    existing_ids[wid] = true
                  _ => ()
                }
              }
            _ => ()
          }

          let follow : Array[@idb.TxStep] = []
          let next_slots : Array[WorldRecordMeta] = []
          for s in cur_dir.slots {
            next_slots.push(s)
          }
          let migrated_ids : Array[String] = []
          let skipped_existing_ids : Array[String] = []
          for snap in inspected.snapshots {
            let wid = snap.meta.id
            if existing_ids.contains(wid) {
              skipped_existing_ids.push(wid)
              continue
            }
            existing_ids[wid] = true
            let coords : Array[(Int32, Int32)] = []
            for ch in snap.chunks {
              coords.push((ch.cx, ch.cz))
              follow.push(
                @idb.Put(
                  store=IDB_STORE_WORLD_CHUNKS,
                  key=@idb.StringKey(world_chunk_key(wid, ch.cx, ch.cz)),
                  value=@idb.BytesVal(ch.bytes),
                ),
              )
            }
            let meta_rec : WorldRecordMeta = {
              ..snap.meta,
              chunk_count: coords.length(),
              chunks_sha256: compute_chunks_sha256(snap.chunks),
            }
            follow.push(
              @idb.Put(
                store=IDB_STORE_WORLD_META,
                key=@idb.StringKey(wid),
                value=@idb.JsonVal(
                  encode_world_meta_record_json(
                    meta_rec,
                    snap.state_json,
                    coords,
                    schema_ver,
                  ),
                ),
              ),
            )
            next_slots.push(meta_rec)
            migrated_ids.push(wid)
          }

          // Preserve active slot: keep existing IDB active slot if set, else legacy active slot
          let preserved_active_id = if cur_dir.active_id.length() > 0 &&
            existing_ids.contains(cur_dir.active_id) {
            cur_dir.active_id
          } else if inspected.active_id.length() > 0 &&
            existing_ids.contains(inspected.active_id) {
            inspected.active_id
          } else if next_slots.length() > 0 {
            next_slots[0].id
          } else {
            ""
          }
          let next_seq = cur_dir.next_seq
            .max(inspected.next_seq)
            .max(next_slots.length() + 1)
          let next_dir : WorldSlotDirectory = {
            schema_version: schema_ver,
            active_id: preserved_active_id,
            next_seq,
            slots: next_slots,
          }
          follow.push(
            @idb.Put(
              store=IDB_STORE_SLOT_INDEX,
              key=@idb.StringKey(IDB_SLOT_INDEX_KEY),
              value=@idb.JsonVal(encode_slot_directory_json(next_dir)),
            ),
          )
          // Record migration completion atomically in the EXACT SAME transaction!
          follow.push(
            @idb.Put(
              store=IDB_STORE_MIGRATION_STATE,
              key=@idb.StringKey(IDB_MIGRATION_RECORD_KEY),
              value=@idb.JsonVal(
                encode_migration_state_json(
                  migrated_ids,
                  skipped_existing_ids,
                  inspected.unreadable,
                ),
              ),
            ),
          )
          migrated_ref.val = migrated_ids
          skipped_ref.val = skipped_existing_ids
          active_ref.val = preserved_active_id
          Ok(follow)
        },
      )
      let plan = @idb.TxPlan::new(
        [
          IDB_STORE_SLOT_INDEX,
          IDB_STORE_WORLD_META,
          IDB_STORE_WORLD_CHUNKS,
          IDB_STORE_MIGRATION_STATE,
        ],
        @idb.ReadWrite,
        [step],
      )
      self.port.run_tx(plan, fn(res) {
        match res {
          Err(e) => finish_body(Err(map_idb_error(e, "")))
          Ok(outcome) => {
            self.note_revision(outcome.revision)
            finish_body(
              Ok({
                already_completed: already_done_ref.val,
                migrated_ids: migrated_ref.val,
                skipped_existing_ids: skipped_ref.val,
                unreadable_slots: if already_done_ref.val {
                  []
                } else {
                  inspected.unreadable
                },
                preserved_active_id: active_ref.val,
                db_revision: outcome.revision,
              }),
            )
          }
        }
      })
    },
    on_done,
  )
}

// ============================================================================
// Versioned SHA-256 World Export & Scoped Import (`SCJ-007`, `SCJ-008`)
// ============================================================================

///|
/// Pure offline/in-memory SHA-256 world backup exporter (`SCJ-006`, `SCJ-007`, `SCJ-009`).
/// Works even when IndexedDB or Web Locks are unavailable so in-memory edits can
/// ALWAYS be exported safely. Validates format and enforces `max_bytes` (default
/// 64 MiB) BEFORE handing out any bytes.
pub fn WorldStoreIdb::export_snapshot_bytes(
  snapshot : WorldSnapshot,
  db_name? : String = IDB_DB_NAME,
  schema_version? : Int32 = IDB_SCHEMA_VERSION,
  db_revision? : @idb.RevisionToken,
  max_bytes? : Int32 = @idb.default_max_backup_bytes,
) -> Result[WorldBackupExport, WorldStoreError] {
  if max_bytes <= 0 {
    return Err(
      BackupTooLarge(
        actual_bytes=0L,
        max_bytes~,
        reason="backup max_bytes must be positive",
      ),
    )
  }
  if snapshot.meta.id.length() == 0 || snapshot.meta.name.length() == 0 {
    return Err(
      ValidationError("cannot export snapshot with empty world_id or name"),
    )
  }
  // Fast lower-bound byte check BEFORE expensive chunk validation or allocation
  let mut est_raw : Int64 = 73L + snapshot.state_json.length().to_int64()
  for ch in snapshot.chunks {
    est_raw = est_raw + ch.bytes.length().to_int64()
    if est_raw > max_bytes.to_int64() {
      return Err(
        BackupTooLarge(
          actual_bytes=est_raw,
          max_bytes~,
          reason="world backup exceeds maximum size limit (" +
            est_raw.to_string() +
            " > " +
            max_bytes.to_string() +
            ")",
        ),
      )
    }
  }
  // Validate snapshot consistency and Survival Depth records before encoding
  let seen_coords : Map[String, Bool] = Map([])
  let chunk_coords : Array[(Int32, Int32)] = []
  let chunk_recs : Array[@idb.BackupRecord] = []
  for ch in snapshot.chunks {
    let tag = chunk_coord_tag(ch.cx, ch.cz)
    if !is_valid_world_chunk_coord(ch.cx, ch.cz) {
      return Err(
        ValidationError("out-of-bounds chunk coordinate in export: " + tag),
      )
    }
    if seen_coords.contains(tag) {
      return Err(ValidationError("duplicate chunk coordinate in export: " + tag))
    }
    seen_coords[tag] = true
    match validate_chunk_binary(ch.bytes) {
      Err(reason) =>
        return Err(
          ValidationError("invalid binary chunk " + tag + ": " + reason),
        )
      Ok(_) => ()
    }
    chunk_coords.push((ch.cx, ch.cz))
    chunk_recs.push({
      key: @idb.StringKey(world_chunk_key(snapshot.meta.id, ch.cx, ch.cz)),
      value: @idb.BytesVal(ch.bytes),
    })
  }
  let validated_st = match
    decode_engine_state_internal(snapshot.state_json, Some(snapshot.chunks)) {
    None =>
      return Err(
        ValidationError("world snapshot failed format validation before export"),
      )
    Some(st) => st
  }
  let computed_hash = engine_world_hash(validated_st).to_string()
  if !matches_engine_world_hash(
      validated_st,
      snapshot.meta.world_hash,
      computed_hash,
    ) {
    return Err(
      ValidationError("snapshot world_hash does not match voxel data"),
    )
  }
  let chunks_sha = compute_chunks_sha256(snapshot.chunks)
  let export_meta : WorldRecordMeta = {
    ..snapshot.meta,
    world_hash: computed_hash,
    chunks_sha256: chunks_sha,
    chunk_count: snapshot.chunks.length(),
  }
  let meta_rec : @idb.BackupRecord = {
    key: @idb.StringKey(export_meta.id),
    value: @idb.JsonVal(
      encode_world_meta_record_json(
        export_meta,
        snapshot.state_json,
        chunk_coords,
        schema_version,
      ),
    ),
  }
  let stores : Array[@idb.BackupStoreSnapshot] = [
    { name: IDB_STORE_WORLD_META, records: [meta_rec] },
    { name: IDB_STORE_WORLD_CHUNKS, records: chunk_recs },
  ]
  let rev_token = match db_revision {
    Some(r) => r
    None => @idb.RevisionToken::initial()
  }
  match
    @idb.encode_backup_envelope_bounded(
      db_name,
      schema_version,
      rev_token,
      stores,
      max_bytes~,
      max_records=@idb.default_max_backup_records,
    ) {
    Err(@idb.QuotaExceeded(reason)) =>
      Err(BackupTooLarge(actual_bytes=est_raw, max_bytes~, reason~))
    Err(e) => Err(map_idb_error(e, export_meta.id))
    Ok(exported) =>
      Ok({
        world_id: export_meta.id,
        world_name: export_meta.name,
        rev: export_meta.rev,
        world_hash: export_meta.world_hash,
        sha256: exported.sha256,
        encoded: exported.encoded,
        byte_len: exported.encoded.length(),
        chunk_count: snapshot.chunks.length(),
      })
  }
}

///|
/// Exports a single consistent world snapshot (either a stored IndexedDB revision
/// captured inside ONE ReadOnly transaction, or the current in-memory snapshot)
/// into a versioned SHA-256 backup envelope (`SCJ-007`).
pub fn WorldStoreIdb::export_world_backup(
  self : WorldStoreIdb,
  source : WorldExportSource,
  max_bytes? : Int32 = @idb.default_max_backup_bytes,
  on_done : (Result[WorldBackupExport, WorldStoreError]) -> Unit,
) -> @jweb.AbortHandle {
  match source {
    InMemorySnapshot(snapshot) => {
      on_done(
        WorldStoreIdb::export_snapshot_bytes(
          snapshot,
          db_name=self.schema.db_name,
          schema_version=self.schema.version,
          db_revision=self.last_revision,
          max_bytes~,
        ),
      )
      @jweb.AbortHandle::noop()
    }
    StoredWorld(world_id) =>
      self.load_world(world_id, fn(res) {
        match res {
          Err(e) => on_done(Err(e))
          Ok(loaded) =>
            // SHA-256 and envelope framing run strictly OUTSIDE the completed ReadOnly tx
            on_done(
              WorldStoreIdb::export_snapshot_bytes(
                loaded.snapshot,
                db_name=self.schema.db_name,
                schema_version=self.schema.version,
                db_revision=loaded.db_revision,
                max_bytes~,
              ),
            )
        }
      })
  }
}

///|
priv struct ValidatedImportPayload {
  snapshot : WorldSnapshot
  source_format : String
}

///|
fn bytes_has_slnbk_magic(raw : Bytes) -> Bool {
  raw.length() >= 5 &&
  raw[0] == b'S' &&
  raw[1] == b'L' &&
  raw[2] == b'N' &&
  raw[3] == b'B' &&
  raw[4] == b'K'
}

///|
fn bytes_looks_like_json_object(raw : Bytes) -> Bool {
  let len = raw.length()
  let mut i = 0
  while i < len {
    let b = raw[i].to_int() & 0xFF
    if b == 32 || b == 9 || b == 10 || b == 13 {
      i = i + 1
    } else {
      return b == 123 // '{'
    }
  }
  false
}

///|
/// Strictly validates either a versioned SHA-256 world backup envelope OR a
/// legacy `selunecraft-save/2` JSON file BEFORE opening any write transaction (`SCJ-008`).
fn validate_import_backup_bytes(
  schema : @idb.IdbSchema,
  raw_bytes : Bytes,
  max_bytes : Int32,
) -> Result[ValidatedImportPayload, WorldStoreError] {
  if raw_bytes.length() == 0 {
    return Err(InvalidBackup("backup file is empty"))
  }
  if raw_bytes.length() > max_bytes {
    return Err(
      BackupTooLarge(
        actual_bytes=raw_bytes.length().to_int64(),
        max_bytes~,
        reason="backup file exceeds maximum allowed bytes (" +
          raw_bytes.length().to_string() +
          " > " +
          max_bytes.to_string() +
          ")",
      ),
    )
  }
  // Format A: Versioned SHA-256 binary envelope ("SLNBK" magic)
  if bytes_has_slnbk_magic(raw_bytes) {
    let envelope = match
      @idb.decode_and_verify_backup(
        raw_bytes,
        max_bytes~,
        max_records=@idb.default_max_backup_records,
      ) {
      Err(@idb.UnsupportedBackupVersion(v)) =>
        return Err(UnsupportedBackupVersion(v))
      Err(@idb.CorruptBackup(m)) => return Err(InvalidBackup(m))
      Err(e) => return Err(map_idb_error(e, ""))
      Ok(env) => env
    }
    match @idb.validate_backup_for_schema(schema, envelope) {
      Err(@idb.UnsupportedBackupVersion(v)) =>
        return Err(UnsupportedBackupVersion(v))
      Err(@idb.CorruptBackup(m)) => return Err(InvalidBackup(m))
      Err(e) => return Err(map_idb_error(e, ""))
      Ok(_) => ()
    }
    // Enforce strictly world-scoped envelope (ONLY world_meta + world_chunks, exactly 1 world!)
    let mut meta_record : (String, ParsedWorldMetaRecord)? = None
    let mut raw_chunk_records : Array[@idb.BackupRecord] = []
    for snap in envelope.stores {
      if snap.name == IDB_STORE_WORLD_META {
        if snap.records.length() != 1 {
          return Err(
            InvalidBackup(
              "world backup must contain exactly 1 world_meta record",
            ),
          )
        }
        let rec = snap.records[0]
        match (rec.key, rec.value) {
          (@idb.StringKey(wid), @idb.JsonVal(j)) =>
            match parse_world_meta_record_json(j) {
              Some(pm) if pm.meta.id == wid => meta_record = Some((wid, pm))
              _ =>
                return Err(
                  InvalidBackup(
                    "world_meta record failed schema validation or id mismatch",
                  ),
                )
            }
          _ =>
            return Err(InvalidBackup("invalid key/value type in world_meta"))
        }
      } else if snap.name == IDB_STORE_WORLD_CHUNKS {
        raw_chunk_records = snap.records
      } else {
        return Err(
          InvalidBackup(
            "world backup contains disallowed store: " + snap.name,
          ),
        )
      }
    }
    let (src_wid, parsed_meta) = match meta_record {
      Some(pair) => pair
      None => return Err(InvalidBackup("world backup missing world_meta store"))
    }
    let chunks : Array[WorldChunkRecord] = []
    let seen_coords : Map[String, Bool] = Map([])
    for rec in raw_chunk_records {
      match (rec.key, rec.value) {
        (@idb.StringKey(k), @idb.BytesVal(b)) =>
          match parse_world_chunk_key(k, src_wid) {
            Some((cx, cz)) => {
              if !is_valid_world_chunk_coord(cx, cz) {
                return Err(
                  InvalidBackup("out-of-bounds chunk coordinate in backup: " + k),
                )
              }
              match validate_chunk_binary(b) {
                Err(reason) =>
                  return Err(
                    InvalidBackup("invalid binary chunk " + k + ": " + reason),
                  )
                Ok(_) => ()
              }
              let tag = chunk_coord_tag(cx, cz)
              if seen_coords.contains(tag) {
                return Err(InvalidBackup("duplicate chunk coordinate: " + k))
              }
              seen_coords[tag] = true
              chunks.push({ cx, cz, bytes: b })
            }
            None =>
              return Err(
                InvalidBackup(
                  "chunk key does not belong to exported world: " + k,
                ),
              )
          }
        _ =>
          return Err(InvalidBackup("invalid key/value type in world_chunks"))
      }
    }
    // Verify exact chunk manifest match (no missing, unexpected, or out-of-bounds chunks)
    if chunks.length() != parsed_meta.chunk_coords.length() {
      return Err(
        InvalidBackup(
          "world backup chunk count mismatch against world_meta manifest",
        ),
      )
    }
    for coord in parsed_meta.chunk_coords {
      if !is_valid_world_chunk_coord(coord.0, coord.1) {
        return Err(
          InvalidBackup(
            "world backup manifest has out-of-bounds chunk coordinate: " +
            chunk_coord_tag(coord.0, coord.1),
          ),
        )
      }
      let tag = chunk_coord_tag(coord.0, coord.1)
      if !seen_coords.contains(tag) {
        return Err(InvalidBackup("world backup missing declared chunk: " + tag))
      }
    }
    let computed_chunks_sha = compute_chunks_sha256(chunks)
    if parsed_meta.meta.chunks_sha256.length() > 0 &&
      parsed_meta.meta.chunks_sha256 != computed_chunks_sha {
      return Err(InvalidBackup("world backup chunks_sha256 mismatch"))
    }
    // Strictly validate full Survival Depth state + chunks without mutating live engine
    let validated_st = match
      decode_engine_state_internal(parsed_meta.state_json, Some(chunks)) {
      None =>
        return Err(
          InvalidBackup(
            "world backup state_json or voxel chunks failed validation",
          ),
        )
      Some(st) => st
    }
    let computed_hash = engine_world_hash(validated_st).to_string()
    if !matches_engine_world_hash(
        validated_st,
        parsed_meta.meta.world_hash,
        computed_hash,
      ) {
      return Err(
        InvalidBackup(
          "world backup world_hash mismatch: expected " +
          parsed_meta.meta.world_hash +
          ", computed " +
          computed_hash,
        ),
      )
    }
    let meta : WorldRecordMeta = {
      ..parsed_meta.meta,
      world_hash: computed_hash,
      chunks_sha256: computed_chunks_sha,
      chunk_count: chunks.length(),
    }
    return Ok({
      snapshot: { meta, state_json: parsed_meta.state_json, chunks },
      source_format: IDB_BACKUP_FORMAT,
    })
  }

  // Format B: Legacy `selunecraft-save/2` JSON file (`SCJ-008`)
  if bytes_looks_like_json_object(raw_bytes) {
    let raw_json = match decode_utf8_bytes_strict(raw_bytes) {
      Err(reason) => return Err(InvalidBackup("invalid UTF-8 JSON: " + reason))
      Ok(s) => s
    }
    let st = match decode_engine_state_internal(raw_json, None) {
      None =>
        return Err(
          InvalidBackup(
            "legacy selunecraft-save/2 file failed schema or state validation",
          ),
        )
      Some(s) => s
    }
    let fallback_name = "Imported World (" + st.world.seed.to_string() + ")"
    let wname = match inspect_save_payload_meta(raw_json, "", fallback_name) {
      Some(pm) => pm.name
      None => fallback_name
    }
    let snap = build_migrated_snapshot(
      st,
      st.world_id,
      wname,
      st.save_rev,
      @browser.now_ms(),
    )
    return Ok({ snapshot: snap, source_format: SAVE_SCHEMA })
  }

  Err(InvalidBackup("unrecognized backup file format"))
}

///|
/// Validates a binary SHA-256 backup OR legacy `selunecraft-save/2` file strictly
/// BEFORE writing, then commits it through ONE scoped IndexedDB transaction under
/// the shared exclusive Web Lock (`SCJ-008`).
///
/// - Defaults to `CreateNewSlot(preferred_name=None)` (never clobbering existing slots).
/// - `ReplaceExistingSlot(world_id~, expected_rev~)` requires explicit replacement
///   and verifies `expected_rev` inside the transaction via `ThenStep`.
/// - Preserves all unrelated slots untouched.
/// - Leaves storage 100% untouched on corrupt, oversized, or unsupported files.
pub fn WorldStoreIdb::import_world_backup(
  self : WorldStoreIdb,
  raw_bytes : Bytes,
  target? : WorldImportTarget,
  max_bytes? : Int32 = @idb.default_max_backup_bytes,
  on_done : (Result[WorldImportOutcome, WorldStoreError]) -> Unit,
) -> @jweb.AbortHandle {
  let effective_target = match target {
    Some(t) => t
    None => CreateNewSlot(preferred_name=None)
  }
  match effective_target {
    ReplaceExistingSlot(world_id~, expected_rev~) => {
      if world_id.length() == 0 {
        on_done(Err(ValidationError("replacement world_id must be non-empty")))
        return @jweb.AbortHandle::noop()
      }
      if expected_rev < 0 || expected_rev > MAX_SLOT_REV {
        on_done(
          Err(
            ValidationError("expected_rev out of contract range 0..=1000000"),
          ),
        )
        return @jweb.AbortHandle::noop()
      }
    }
    CreateNewSlot(..) => ()
  }

  // Phase 1: Full pre-transaction validation (ZERO writes, ZERO locks on bad files!)
  let validated = match
    validate_import_backup_bytes(self.schema, raw_bytes, max_bytes) {
    Err(e) => {
      on_done(Err(e))
      return @jweb.AbortHandle::noop()
    }
    Ok(v) => v
  }
  let snap = validated.snapshot
  let source_format = validated.source_format
  let schema_ver = self.schema.version

  // Phase 2: One scoped ReadWrite transaction under the exclusive Web Lock
  self.with_world_lock(
    fn(finish_body) {
      let conflict_ref : Ref[(Int32, Int32)?] = { val: None }
      let not_found_ref : Ref[String?] = { val: None }
      let outcome_meta_ref : Ref[(String, String, Int32, Bool)?] = { val: None }
      let lookup_id = match effective_target {
        ReplaceExistingSlot(world_id~, ..) => world_id
        CreateNewSlot(..) => ""
      }
      let first_steps : Array[@idb.TxStep] = [
        @idb.Get(
          store=IDB_STORE_SLOT_INDEX,
          key=@idb.StringKey(IDB_SLOT_INDEX_KEY),
        ),
      ]
      if lookup_id.length() > 0 {
        first_steps.push(
          @idb.Get(store=IDB_STORE_WORLD_META, key=@idb.StringKey(lookup_id)),
        )
        first_steps.push(
          @idb.ReadRange({
            store: IDB_STORE_WORLD_CHUNKS,
            index: None,
            range: world_chunk_key_range(lookup_id),
            direction: @idb.Next,
            limit: @idb.default_max_backup_records,
            continuation: None,
          }),
        )
      }
      let step = @idb.ThenStep(
        first=@idb.Sequence(first_steps),
        next=fn(first_res) {
          let arr = match first_res {
            @idb.SeqResult(xs) if xs.length() >= 1 => xs
            _ => return Err(@idb.TxAborted("unexpected import read result"))
          }
          let cur_dir = match arr[0] {
            @idb.ValueResult(None) => empty_slot_directory(schema_ver)
            @idb.ValueResult(Some(@idb.JsonVal(j))) =>
              parse_slot_directory_json(j, schema_ver).unwrap_or(
                empty_slot_directory(schema_ver),
              )
            _ => empty_slot_directory(schema_ver)
          }
          let follow : Array[@idb.TxStep] = []
          let now = @browser.now_ms()
          let new_chunk_set : Map[String, Bool] = Map([])
          let new_coords : Array[(Int32, Int32)] = []
          for ch in snap.chunks {
            new_chunk_set[chunk_coord_tag(ch.cx, ch.cz)] = true
            new_coords.push((ch.cx, ch.cz))
          }
          let (target_id, target_name, target_rev, created_ms, replaced) = match
            effective_target {
            CreateNewSlot(preferred_name~) => {
              let (new_id, default_name) = WorldStoreIdb::allocate_slot_id(
                cur_dir,
                snap.meta.seed,
                snap.meta.mode,
              )
              let chosen_name = match preferred_name {
                Some(n) if n.trim().length() > 0 => n.trim().to_owned()
                _ =>
                  if snap.meta.name.length() > 0 {
                    snap.meta.name
                  } else {
                    default_name
                  }
              }
              (new_id, chosen_name, 1, now, false)
            }
            ReplaceExistingSlot(world_id~, expected_rev~) => {
              let ex = if arr.length() >= 2 {
                match arr[1] {
                  @idb.ValueResult(Some(@idb.JsonVal(j))) =>
                    parse_world_meta_record_json(j)
                  _ => None
                }
              } else {
                None
              }
              let existing = match ex {
                Some(pm) => pm
                None => {
                  not_found_ref.val = Some(world_id)
                  return Err(@idb.TxAborted("replace_target_not_found"))
                }
              }
              if existing.meta.rev != expected_rev {
                conflict_ref.val = Some((expected_rev, existing.meta.rev))
                return Err(@idb.TxAborted("world_revision_conflict"))
              }
              let (ok_step, _nb, next_rev) = @formal_kernels.slot_ab_commit_step(
                0,
                existing.meta.rev,
                1,
                1,
                0,
              )
              if ok_step == 0 || next_rev > MAX_SLOT_REV {
                return Err(@idb.TxAborted("revision limit reached"))
              }
              // Delete superseded old chunks belonging to `world_id` only
              let deleted_old : Map[String, Bool] = Map([])
              if arr.length() >= 3 {
                match arr[2] {
                  @idb.RangeResult(page) =>
                    for rec in page.records {
                      match rec.primary_key {
                        @idb.StringKey(k) =>
                          match parse_world_chunk_key(k, world_id) {
                            Some((cx, cz)) => {
                              let tag = chunk_coord_tag(cx, cz)
                              if !new_chunk_set.contains(tag) &&
                                !deleted_old.contains(k) {
                                deleted_old[k] = true
                                follow.push(
                                  @idb.Delete(
                                    store=IDB_STORE_WORLD_CHUNKS,
                                    key=@idb.StringKey(k),
                                  ),
                                )
                              }
                            }
                            None => ()
                          }
                        _ => ()
                      }
                    }
                  _ => ()
                }
              }
              for pc in existing.chunk_coords {
                let tag = chunk_coord_tag(pc.0, pc.1)
                let k = world_chunk_key(world_id, pc.0, pc.1)
                if !new_chunk_set.contains(tag) && !deleted_old.contains(k) {
                  deleted_old[k] = true
                  follow.push(
                    @idb.Delete(
                      store=IDB_STORE_WORLD_CHUNKS,
                      key=@idb.StringKey(k),
                    ),
                  )
                }
              }
              let keep_name = if snap.meta.name.length() > 0 {
                snap.meta.name
              } else {
                existing.meta.name
              }
              (world_id, keep_name, next_rev, existing.meta.created_ms, true)
            }
          }
          for ch in snap.chunks {
            follow.push(
              @idb.Put(
                store=IDB_STORE_WORLD_CHUNKS,
                key=@idb.StringKey(world_chunk_key(target_id, ch.cx, ch.cz)),
                value=@idb.BytesVal(ch.bytes),
              ),
            )
          }
          let committed_meta : WorldRecordMeta = {
            ..snap.meta,
            id: target_id,
            name: target_name,
            rev: target_rev,
            created_ms,
            updated_ms: now,
            chunk_count: new_coords.length(),
          }
          follow.push(
            @idb.Put(
              store=IDB_STORE_WORLD_META,
              key=@idb.StringKey(target_id),
              value=@idb.JsonVal(
                encode_world_meta_record_json(
                  committed_meta,
                  snap.state_json,
                  new_coords,
                  schema_ver,
                ),
              ),
            ),
          )
          let next_dir = directory_with_upserted_slot(
            cur_dir,
            committed_meta,
            true,
            schema_ver,
          )
          follow.push(
            @idb.Put(
              store=IDB_STORE_SLOT_INDEX,
              key=@idb.StringKey(IDB_SLOT_INDEX_KEY),
              value=@idb.JsonVal(encode_slot_directory_json(next_dir)),
            ),
          )
          outcome_meta_ref.val = Some((target_id, target_name, target_rev, replaced))
          Ok(follow)
        },
      )
      let plan = @idb.TxPlan::new(
        [IDB_STORE_SLOT_INDEX, IDB_STORE_WORLD_META, IDB_STORE_WORLD_CHUNKS],
        @idb.ReadWrite,
        [step],
      )
      self.port.run_tx(plan, fn(res) {
        match res {
          Ok(outcome) => {
            self.note_revision(outcome.revision)
            match outcome_meta_ref.val {
              Some((wid, wname, rev, replaced)) =>
                finish_body(
                  Ok({
                    world_id: wid,
                    world_name: wname,
                    committed_rev: rev,
                    world_hash: snap.meta.world_hash,
                    source_format,
                    replaced_existing: replaced,
                    chunk_count: snap.chunks.length(),
                    db_revision: outcome.revision,
                  }),
                )
              None => finish_body(Err(TxAborted("missing import outcome")))
            }
          }
          Err(e) =>
            match not_found_ref.val {
              Some(missing_id) =>
                finish_body(
                  Err(
                    NotFound(
                      "cannot replace non-existent world slot: " + missing_id,
                    ),
                  ),
                )
              None =>
                match conflict_ref.val {
                  Some((exp, actual)) =>
                    finish_body(
                      Err(
                        RevisionConflict(
                          world_id=lookup_id,
                          expected_rev=exp,
                          actual_rev=actual,
                        ),
                      ),
                    )
                  None => finish_body(Err(map_idb_error(e, lookup_id)))
                }
            }
        }
      })
    },
    on_done,
  )
}

// ============================================================================
// `StorageManager` Quota & Persistence (`SCJ-009`)
// ============================================================================

///|
/// Queries current `StorageManager` usage/quota estimate without requesting
/// persistence (`SCJ-009`).
pub fn WorldStoreIdb::query_storage_status(
  self : WorldStoreIdb,
  on_done : (StorageStatus) -> Unit,
) -> @jweb.AbortHandle {
  self.port.storage_estimate(fn(estimate) {
    on_done({
      estimate,
      persistence: self.last_persistence,
      saves_usable: !self.closed,
    })
  })
}

///|
/// Explicit player-triggered `StorageManager.persist()` request (`SCJ-009`).
/// Covers granted, denied, and unavailable outcomes while keeping saves usable
/// after denial or unavailability.
pub fn WorldStoreIdb::request_storage_persistence(
  self : WorldStoreIdb,
  on_done : (StorageStatus) -> Unit,
) -> @jweb.AbortHandle {
  let est_abort : Ref[@jweb.AbortHandle?] = { val: None }
  let persist_abort = self.port.request_persistence(fn(outcome) {
    self.last_persistence = match outcome {
      @idb.PersistenceGranted => Persisted
      @idb.PersistenceDenied => PersistenceDenied
      @idb.PersistenceUnavailable(msg) => PersistenceUnavailable(msg)
      @idb.PersistenceFailed(msg) => PersistenceUnavailable(msg)
    }
    let h = self.port.storage_estimate(fn(estimate) {
      on_done({
        estimate,
        persistence: self.last_persistence,
        saves_usable: !self.closed,
      })
    })
    est_abort.val = Some(h)
  })
  @jweb.AbortHandle::new(fn() {
    persist_abort.abort()
    match est_abort.val {
      Some(h) => h.abort()
      None => ()
    }
  })
}

// ============================================================================
// Cross-Tab Revision Subscription & Focus Reconciliation (`SCJ-005`)
// ============================================================================

///|
/// Subscribes to IndexedDB `BroadcastChannel` commit notices from other tabs
/// (`SCJ-005`). Strictly ignores self-originated, duplicate, and stale notices.
pub fn WorldStoreIdb::subscribe_revisions(
  self : WorldStoreIdb,
  on_event : (WorldRevisionEvent) -> Unit,
) -> @jweb.AbortHandle {
  let last_seen : Ref[@idb.RevisionToken] = { val: self.last_revision }
  self.port.subscribe_revisions(fn(notice) {
    if notice.db_name != self.schema.db_name ||
      notice.sender_id == self.client_id {
      return
    }
    if @idb.revision_compare(notice.revision, self.last_revision) <= 0 ||
      @idb.revision_compare(notice.revision, last_seen.val) <= 0 {
      return
    }
    last_seen.val = notice.revision
    self.note_revision(notice.revision)
    on_event({
      db_name: notice.db_name,
      sender_id: notice.sender_id,
      db_revision: notice.revision,
      affected_stores: notice.affected_stores,
    })
  })
}

///|
/// Reconciles durable IndexedDB revision on tab focus or after a notice (`SCJ-005`)
/// and returns `(changed, latest_directory)` so missed BroadcastChannel notices
/// are still recovered cleanly.
pub fn WorldStoreIdb::reconcile_on_focus(
  self : WorldStoreIdb,
  on_done : (Result[(Bool, WorldSlotDirectory), WorldStoreError]) -> Unit,
) -> @jweb.AbortHandle {
  if self.closed {
    on_done(Err(StorageLost("world store connection is closed")))
    return @jweb.AbortHandle::noop()
  }
  let list_abort : Ref[@jweb.AbortHandle?] = { val: None }
  let rec_abort = self.port.reconcile_revision(fn(res) {
    match res {
      Err(e) => on_done(Err(map_idb_error(e, "")))
      Ok(outcome) => {
        if outcome.lost_storage {
          on_done(Err(StorageLost("IndexedDB storage was evicted")))
          return
        }
        let changed = outcome.changed ||
          @idb.revision_compare(outcome.current, self.last_revision) > 0
        self.note_revision(outcome.current)
        let h = self.list_slots(fn(dir_res) {
          match dir_res {
            Err(e) => on_done(Err(e))
            Ok(dir) => on_done(Ok((changed, dir)))
          }
        })
        list_abort.val = Some(h)
      }
    }
  })
  @jweb.AbortHandle::new(fn() {
    rec_abort.abort()
    match list_abort.val {
      Some(h) => h.abort()
      None => ()
    }
  })
}
