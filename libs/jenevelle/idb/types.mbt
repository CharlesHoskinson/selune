///|
/// Typed IndexedDB schema, keys, values, ranges, closed transaction plans,
/// revisions, storage manager outcomes, backup envelopes, and errors for
/// Selûne Web v2 (`SWB2-024`–`SWB2-030`).

///|
/// Reserved internal metadata store holding the durable `(epoch, revision)`
/// token updated atomically inside every committing `readwrite` transaction.
pub let meta_store_name : String = "__selune_idb_meta"

///|
/// Default maximum monotonic integer revision before epoch rollover or
/// `RevisionExhausted` (`SWB2-028`).
pub let default_revision_limit : Int = 2147483647

///|
/// Current canonical backup envelope format version (`SWB2-029`).
pub let backup_format_version : Int = 1

///|
/// Default maximum backup payload size accepted by restore (64 MiB).
pub let default_max_backup_bytes : Int = 67108864

///|
/// Default maximum record count accepted by backup restore.
pub let default_max_backup_records : Int = 100000

// ============================================================================
// UTF-16 Lexical String & Byte Ordering (NOT shortlex!)
// ============================================================================

///|
/// Exact UTF-16 code-unit lexicographical comparison matching W3C IndexedDB
/// string key ordering (`SWB2-026`, `SWB2-029`).
///
/// NOTE: MoonBit RC1 `String::compare` / `<` is shortlex (length-first).
/// Always use `idb_lexical_compare` for IndexedDB string keys, store names,
/// index ordering, and backup canonicalization.
pub fn idb_lexical_compare(a : String, b : String) -> Int {
  let len_a = a.length()
  let len_b = b.length()
  let min_len = if len_a < len_b { len_a } else { len_b }
  for i = 0; i < min_len; i = i + 1 {
    let ca = a.code_unit_at(i).to_int()
    let cb = b.code_unit_at(i).to_int()
    if ca < cb {
      return -1
    }
    if ca > cb {
      return 1
    }
  }
  if len_a < len_b {
    -1
  } else if len_a > len_b {
    1
  } else {
    0
  }
}

///|
/// Unsigned byte-by-byte lexicographical comparison for binary keys.
pub fn idb_bytes_compare(a : Bytes, b : Bytes) -> Int {
  let len_a = a.length()
  let len_b = b.length()
  let min_len = if len_a < len_b { len_a } else { len_b }
  for i = 0; i < min_len; i = i + 1 {
    let ba = a[i].to_int() & 0xFF
    let bb = b[i].to_int() & 0xFF
    if ba < bb {
      return -1
    }
    if ba > bb {
      return 1
    }
  }
  if len_a < len_b {
    -1
  } else if len_a > len_b {
    1
  } else {
    0
  }
}

///|
/// Deterministic insertion/merge sort for `Array[String]` using UTF-16 lexical order.
pub fn sort_strings_lexical(items : Array[String]) -> Array[String] {
  let out : Array[String] = []
  for item in items {
    out.push(item)
  }
  out.sort_by(fn(a, b) { idb_lexical_compare(a, b) })
  out
}

// ============================================================================
// Typed Keys & Values (`SWB2-026`, `SWB2-027`)
// ============================================================================

///|
/// Typed IndexedDB key supporting integer, binary, string, and composite keys.
#derive(Eq, Debug)
pub(all) enum IdbKey {
  IntKey(Int)
  StringKey(String)
  BytesKey(Bytes)
  CompositeKey(Array[IdbKey])
}

///|
/// Key type rank matching W3C IndexedDB (`number < string < binary < array`).
pub fn idb_key_type_rank(key : IdbKey) -> Int {
  match key {
    IntKey(_) => 0
    StringKey(_) => 1
    BytesKey(_) => 2
    CompositeKey(_) => 3
  }
}

///|
/// Total key order over `IdbKey` using W3C IndexedDB type rank
/// `number < string < binary < array`, UTF-16 code-unit lexical order for
/// `StringKey`, unsigned byte order for `BytesKey`, and element-wise
/// lexicographical order for `CompositeKey`.
pub fn idb_key_compare(a : IdbKey, b : IdbKey) -> Int {
  let ra = idb_key_type_rank(a)
  let rb = idb_key_type_rank(b)
  if ra < rb {
    return -1
  }
  if ra > rb {
    return 1
  }
  match (a, b) {
    (IntKey(x), IntKey(y)) => if x < y { -1 } else if x > y { 1 } else { 0 }
    (BytesKey(x), BytesKey(y)) => idb_bytes_compare(x, y)
    (StringKey(x), StringKey(y)) => idb_lexical_compare(x, y)
    (CompositeKey(xs), CompositeKey(ys)) => {
      let min_len = if xs.length() < ys.length() {
        xs.length()
      } else {
        ys.length()
      }
      for i = 0; i < min_len; i = i + 1 {
        let c = idb_key_compare(xs[i], ys[i])
        if c != 0 {
          return c
        }
      }
      if xs.length() < ys.length() {
        -1
      } else if xs.length() > ys.length() {
        1
      } else {
        0
      }
    }
    _ => 0
  }
}

///|
let idb_next_adapter_id : Ref[Int64] = { val: 1L }

///|
/// Allocates a process-wide unique monotonic adapter identifier shared across
/// all `BrowserIndexedDb` and `MockIndexedDbPort` instances (`SWB2-025`, `SWB2-027`).
fn next_idb_adapter_id() -> Int64 {
  let id = idb_next_adapter_id.val
  idb_next_adapter_id.val += 1L
  id
}

///|
/// Opaque, non-forgeable per-adapter, per-transaction handle binding a `PendingBlobRef`
/// strictly to its originating adapter instance (`adapter_id`), live transaction
/// (`tx_token`), and unique monotonic identifier (`id`) (`SWB2-025`, `SWB2-027`).
/// Cannot be constructed outside the `idb` package, and rejected with `TxAborted`
/// if ever reused in a different adapter, a different transaction, or after its
/// originating transaction ends.
#derive(Eq, Debug)
pub struct PendingBlobHandle {
  priv adapter_id : Int64
  priv tx_token : Int
  priv id : Int
}

///|
fn PendingBlobHandle::new(
  adapter_id : Int64,
  tx_token : Int,
  id : Int,
) -> PendingBlobHandle {
  { adapter_id, tx_token, id }
}

///|
fn PendingBlobHandle::adapter_id(self : PendingBlobHandle) -> Int64 {
  self.adapter_id
}

///|
pub fn PendingBlobHandle::tx_token(self : PendingBlobHandle) -> Int {
  self.tx_token
}

///|
pub fn PendingBlobHandle::id(self : PendingBlobHandle) -> Int {
  self.id
}

///|
/// Typed record value supporting JSON documents, UTF-16 text, `Uint8Array`
/// binary payloads (`> 5 MiB`), typed `Blob` payloads (`> 5 MiB`), and opaque
/// in-transaction `PendingBlobRef` handles (`SWB2-025`, `SWB2-027`).
///
/// Inside an active transaction (`ThenStep`), native `Blob` values read from
/// IndexedDB are surfaced as `PendingBlobRef` so bytes are never smuggled as
/// synthetic placeholders. Passing a `PendingBlobRef` directly to `Put`/`Add`
/// within the same originating transaction writes the original live `Blob` object
/// with zero foreign awaits; reusing a `PendingBlobRef` in another transaction is
/// rejected fail-closed with `TxAborted`. Committed `TxOutcome.results` materialize
/// every ref to `BlobVal` strictly after `tx.oncomplete`.
#derive(Eq, Debug)
pub(all) enum IdbValue {
  JsonVal(Json)
  TextVal(String)
  BytesVal(Bytes)
  BlobVal(mime~ : String, data~ : Bytes)
  PendingBlobRef(handle~ : PendingBlobHandle, mime~ : String, size~ : Int)
}

///|
/// Approximate encoded byte length of an `IdbValue` for quota and backup budgeting.
pub fn idb_value_byte_len(val : IdbValue) -> Int {
  match val {
    JsonVal(j) => j.stringify().length()
    TextVal(s) => s.length() * 2
    BytesVal(b) => b.length()
    BlobVal(mime~, data~) => mime.length() + data.length()
    PendingBlobRef(mime~, size~, ..) =>
      mime.length() + (if size > 0 { size } else { 0 })
  }
}

///|
/// Extracts an optional `IdbKey` from a `Json` value if representable.
fn json_to_idb_key(j : Json) -> IdbKey? {
  match j {
    String(s) => Some(StringKey(s))
    Number(n, ..) => {
      let i = n.to_int()
      if i.to_double() == n {
        Some(IntKey(i))
      } else {
        None
      }
    }
    Array(xs) => {
      let keys : Array[IdbKey] = []
      for item in xs {
        match json_to_idb_key(item) {
          Some(k) => keys.push(k)
          None => return None
        }
      }
      Some(CompositeKey(keys))
    }
    _ => None
  }
}

///|
/// Navigates a dotted `key_path` (e.g. `"category"`, `"meta.tag"`, or `"name.length"`)
/// on a `Json` value per W3C IndexedDB key-path evaluation rules: object own properties
/// traverse nested fields, and segment `"length"` on a string yields its UTF-16 code-unit
/// length while any other property on a string fails.
fn resolve_json_key_path(j : Json, key_path : String) -> Json? {
  if key_path.length() == 0 {
    return Some(j)
  }
  let mut current = j
  for part_view in key_path.split(".") {
    let part = part_view.to_owned()
    match current {
      Object(map) =>
        match map.get(part) {
          Some(next) => current = next
          None => return None
        }
      String(s) =>
        if part == "length" {
          current = Json::number(s.length().to_double())
        } else {
          return None
        }
      _ => return None
    }
  }
  Some(current)
}

///|
/// Extracts secondary index keys from `val` for `key_path` and `multi_entry`.
/// Follows W3C IndexedDB semantics: non-indexable paths yield `[]`, and
/// `multi_entry` arrays deduplicate valid element keys.
pub fn extract_index_keys(
  val : IdbValue,
  key_path : String,
  multi_entry : Bool,
) -> Array[IdbKey] {
  match val {
    JsonVal(j) =>
      match resolve_json_key_path(j, key_path) {
        None => []
        Some(found) =>
          if multi_entry {
            match found {
              Array(xs) => {
                let raw : Array[IdbKey] = []
                for item in xs {
                  match json_to_idb_key(item) {
                    Some(k) => {
                      let mut dup = false
                      for existing in raw {
                        if idb_key_compare(existing, k) == 0 {
                          dup = true
                          break
                        }
                      }
                      if !dup {
                        raw.push(k)
                      }
                    }
                    None => ()
                  }
                }
                raw
              }
              _ =>
                match json_to_idb_key(found) {
                  Some(k) => [k]
                  None => []
                }
            }
          } else {
            match json_to_idb_key(found) {
              Some(k) => [k]
              None => []
            }
          }
      }
    _ => []
  }
}

///|
/// Extracts the inline primary key at `key_path` from `val` for inline-key
/// stores (`StoreSpec.key_path = Some(kp)`). Returns `None` when `val` is not
/// a `JsonVal` or `key_path` does not resolve to a representable `IdbKey`
/// (`SWB2-025`, `SWB2-030`).
pub fn extract_inline_key(val : IdbValue, key_path : String) -> IdbKey? {
  match val {
    JsonVal(j) =>
      match resolve_json_key_path(j, key_path) {
        Some(found) => json_to_idb_key(found)
        None => None
      }
    _ => None
  }
}

///|
/// Returns true if any dot-separated segment of `key_path` uses the reserved
/// internal `"__selune_"` prefix (including `"__selune_esc_"`, `"__selune_text_val"`,
/// and `"__selune_v2_envelope"`). Rejecting these key paths in both browser and mock
/// guarantees 100% inline-key and index-key agreement (`SWB2-025`, `SWB2-030`).
pub fn is_reserved_key_path(key_path : String) -> Bool {
  for seg_view in key_path.split(".") {
    if seg_view.to_owned().has_prefix("__selune_") {
      return true
    }
  }
  false
}

///|
/// Validates that for an inline-key store (`spec.key_path = Some(kp)`), the
/// explicit `key` equals the key extracted from `val` at `kp` (`SWB2-025`,
/// `SWB2-030`). Out-of-line stores (`key_path = None`) always succeed.
pub fn validate_inline_key(
  spec : StoreSpec,
  key : IdbKey,
  val : IdbValue,
) -> Result[Unit, IdbError] {
  match spec.key_path {
    None => Ok(())
    Some(kp) => {
      if is_reserved_key_path(kp) {
        return Err(
          TxAborted(
            "reserved __selune_ key_path segment not allowed in store " +
            spec.name +
            ": '" +
            kp +
            "'",
          ),
        )
      }
      match extract_inline_key(val, kp) {
        None =>
          Err(
            TxAborted(
              "inline key missing or non-key value at key_path '" +
              kp +
              "' in store " +
              spec.name,
            ),
          )
        Some(extracted) =>
          if idb_key_compare(key, extracted) != 0 {
            Err(
              TxAborted(
                "inline key mismatch for store " +
                spec.name +
                " at key_path '" +
                kp +
                "'",
              ),
            )
          } else {
            Ok(())
          }
      }
    }
  }
}

// ============================================================================
// Schema & Typed Migrations (`SWB2-024`)
// ============================================================================

///|
/// Secondary index specification on an object store.
#derive(Eq, Debug)
pub(all) struct IndexSpec {
  name : String
  key_path : String
  unique : Bool
  multi_entry : Bool
}

///|
/// Object store specification inside an `IdbSchema`.
#derive(Eq, Debug)
pub(all) struct StoreSpec {
  name : String
  key_path : String?
  indexes : Array[IndexSpec]
}

///|
/// Declarative schema and data migration operation executed inside the native
/// `versionchange` transaction (`SWB2-024`).
#derive(Eq, Debug)
pub(all) enum MigrationOp {
  CreateStore(StoreSpec)
  DeleteStore(String)
  CreateIndex(store~ : String, index~ : IndexSpec)
  DeleteIndex(store~ : String, index_name~ : String)
  PutRecord(store~ : String, key~ : IdbKey, value~ : IdbValue)
  DeleteRecord(store~ : String, key~ : IdbKey)
  CopyStore(from_store~ : String, to_store~ : String)
  SetJsonField(store~ : String, field~ : String, value~ : Json)
  FailMigration(String)
}

///|
/// Ordered typed migration step transitioning from `from_version` to `to_version`.
#derive(Eq, Debug)
pub(all) struct MigrationStep {
  from_version : Int
  to_version : Int
  ops : Array[MigrationOp]
}

///|
/// Declarative IndexedDB schema definition and ordered migration chain (`SWB2-024`).
#derive(Eq, Debug)
pub(all) struct IdbSchema {
  db_name : String
  version : Int
  stores : Array[StoreSpec]
  migrations : Array[MigrationStep]
}

///|
/// Looks up a declared store specification by name.
pub fn IdbSchema::find_store(self : IdbSchema, name : String) -> StoreSpec? {
  for s in self.stores {
    if s.name == name {
      return Some(s)
    }
  }
  None
}

///|
/// Looks up a declared index specification within a store.
pub fn StoreSpec::find_index(self : StoreSpec, name : String) -> IndexSpec? {
  for idx in self.indexes {
    if idx.name == name {
      return Some(idx)
    }
  }
  None
}

// ============================================================================
// Ranges, Cursors, Revisions & Continuations (`SWB2-026`, `SWB2-028`)
// ============================================================================

///|
/// Typed key range with open/closed bounds (`SWB2-026`).
#derive(Eq, Debug)
pub(all) enum KeyRange {
  Unbounded
  Only(IdbKey)
  LowerBound(IdbKey, open~ : Bool)
  UpperBound(IdbKey, open~ : Bool)
  Bound(IdbKey, IdbKey, lower_open~ : Bool, upper_open~ : Bool)
}

///|
/// Cursor traversal direction matching W3C `IDBCursorDirection`.
#derive(Eq, Debug)
pub(all) enum CursorDirection {
  Next
  NextUnique
  Prev
  PrevUnique
}

///|
/// Durable `(epoch, revision)` token stored inside `__selune_idb_meta`
/// atomically with every committing `readwrite` transaction (`SWB2-028`).
#derive(Eq, Debug)
pub(all) struct RevisionToken {
  epoch : Int
  revision : Int
}

///|
/// Initial revision token before any write commits.
pub fn RevisionToken::initial() -> RevisionToken {
  { epoch: 1, revision: 0 }
}

///|
/// Total ordering over `RevisionToken` (epoch first, then revision).
pub fn revision_compare(a : RevisionToken, b : RevisionToken) -> Int {
  if a.epoch < b.epoch {
    -1
  } else if a.epoch > b.epoch {
    1
  } else if a.revision < b.revision {
    -1
  } else if a.revision > b.revision {
    1
  } else {
    0
  }
}

///|
/// Cursor pagination continuation scoped to database, store, index, query
/// range digest, direction, committed revision, and last `(index_key, primary_key)`
/// pair (`SWB2-026`).
#derive(Eq, Debug)
pub(all) struct CursorContinuation {
  db_name : String
  store_name : String
  index_name : String?
  range_digest : String
  direction : CursorDirection
  revision : RevisionToken
  last_index_key : IdbKey
  last_primary_key : IdbKey
}

///|
/// Bounded range query over a primary store or secondary index (`SWB2-026`).
#derive(Eq, Debug)
pub(all) struct RangeQuery {
  store : String
  index : String?
  range : KeyRange
  direction : CursorDirection
  limit : Int
  continuation : CursorContinuation?
}

///|
/// One record returned by a store or index range query.
#derive(Eq, Debug)
pub(all) struct IndexedRecord {
  primary_key : IdbKey
  index_key : IdbKey?
  value : IdbValue
}

///|
/// One bounded page of ordered records and optional continuation token.
#derive(Eq, Debug)
pub(all) struct RangePage {
  records : Array[IndexedRecord]
  next_continuation : CursorContinuation?
  revision : RevisionToken
}

///|
/// Tests whether `key` falls inside `range` using exact open/closed bounds.
pub fn key_in_range(key : IdbKey, range : KeyRange) -> Bool {
  match range {
    Unbounded => true
    Only(target) => idb_key_compare(key, target) == 0
    LowerBound(lo, open~) => {
      let c = idb_key_compare(key, lo)
      if open { c > 0 } else { c >= 0 }
    }
    UpperBound(hi, open~) => {
      let c = idb_key_compare(key, hi)
      if open { c < 0 } else { c <= 0 }
    }
    Bound(lo, hi, lower_open~, upper_open~) => {
      let cl = idb_key_compare(key, lo)
      let ch = idb_key_compare(key, hi)
      let lo_ok = if lower_open { cl > 0 } else { cl >= 0 }
      let hi_ok = if upper_open { ch < 0 } else { ch <= 0 }
      lo_ok && hi_ok
    }
  }
}

// ============================================================================
// Closed Transaction Plan (`SWB2-025` — ZERO foreign awaits!)
// ============================================================================

///|
/// IndexedDB transaction access mode.
#derive(Eq, Debug)
pub(all) enum TxMode {
  ReadOnly
  ReadWrite
}

///|
/// Requested IndexedDB commit durability hint (`SWB2-027`).
#derive(Eq, Debug)
pub(all) enum TxDurability {
  DefaultDurability
  StrictDurability
  RelaxedDurability
}

///|
/// Result produced by a single `TxStep` inside a transaction.
#derive(Eq, Debug)
pub(all) enum TxStepResult {
  ValueResult(IdbValue?)
  UnitResult
  CountResult(Int)
  RangeResult(RangePage)
  SeqResult(Array[TxStepResult])
}

///|
/// Closed transaction instruction executed inside a single `IDBTransaction`
/// (`SWB2-025`). Dependent steps (`ThenStep`) compute follow-up IDB requests
/// purely and synchronously inside native IDB `onsuccess` callbacks —
/// structurally excluding network I/O, timers, hashing, storage estimates,
/// or lock acquisition inside the transaction.
pub(all) enum TxStep {
  Get(store~ : String, key~ : IdbKey)
  Put(store~ : String, key~ : IdbKey, value~ : IdbValue)
  Add(store~ : String, key~ : IdbKey, value~ : IdbValue)
  Delete(store~ : String, key~ : IdbKey)
  Clear(store~ : String)
  Count(store~ : String, index~ : String?, range~ : KeyRange)
  ReadRange(RangeQuery)
  ThenStep(
    first~ : TxStep,
    next~ : (TxStepResult) -> Result[Array[TxStep], IdbError],
  )
  Sequence(Array[TxStep])
}

///|
/// Closed transaction plan declaring its exact store scope, mode, optional
/// expected revision CAS guard, epoch rollover policy, and closed step list.
pub(all) struct TxPlan {
  stores : Array[String]
  mode : TxMode
  durability : TxDurability
  expected_revision : RevisionToken?
  allow_epoch_rollover : Bool
  steps : Array[TxStep]
}

///|
/// Convenience constructor for `TxPlan` with safe defaults.
pub fn TxPlan::new(
  stores : Array[String],
  mode : TxMode,
  steps : Array[TxStep],
  durability? : TxDurability = DefaultDurability,
  expected_revision? : RevisionToken? = None,
  allow_epoch_rollover? : Bool = false,
) -> TxPlan {
  { stores, mode, durability, expected_revision, allow_epoch_rollover, steps }
}

///|
/// Terminal outcome published strictly AFTER `tx.oncomplete` (`SWB2-025`).
#derive(Eq, Debug)
pub(all) struct TxOutcome {
  results : Array[TxStepResult]
  revision : RevisionToken
  committed : Bool
}

// ============================================================================
// Lifecycle, StorageManager, Cross-Tab & Backup Types (`SWB2-024`..`SWB2-030`)
// ============================================================================

///|
/// Lifecycle state notifications emitted while opening or holding a connection.
#derive(Eq, Debug)
pub(all) enum OpenState {
  OpenBlocked(current_version~ : Int, requested_version~ : Int)
  OpenVersionChange(old_version~ : Int, new_version~ : Int?)
}

///|
/// Terminal result when an IndexedDB connection opens successfully.
#derive(Eq, Debug)
pub(all) struct OpenOutcome {
  db_name : String
  version : Int
  revision : RevisionToken
  upgraded_from : Int?
}

///|
/// Typed `navigator.storage.estimate()` result (`SWB2-027`).
#derive(Eq, Debug)
pub(all) enum StorageEstimateOutcome {
  EstimateAvailable(usage_bytes~ : Int64, quota_bytes~ : Int64)
  EstimateUnavailable(String)
  EstimateFailed(String)
}

///|
/// Typed `navigator.storage.persist()` result (`SWB2-027`).
#derive(Eq, Debug)
pub(all) enum PersistenceOutcome {
  PersistenceGranted
  PersistenceDenied
  PersistenceUnavailable(String)
  PersistenceFailed(String)
}

///|
/// Advisory cross-tab invalidation notice published after commit (`SWB2-028`).
#derive(Eq, Debug)
pub(all) struct RevisionNotice {
  db_name : String
  sender_id : String
  revision : RevisionToken
  affected_stores : Array[String]
}

///|
/// Outcome of reconciling local state against durable `__selune_idb_meta` (`SWB2-028`).
#derive(Eq, Debug)
pub(all) struct ReconcileOutcome {
  previous : RevisionToken
  current : RevisionToken
  changed : Bool
  lost_storage : Bool
}

///|
/// One record inside a canonical backup snapshot (`SWB2-029`).
#derive(Eq, Debug)
pub(all) struct BackupRecord {
  key : IdbKey
  value : IdbValue
}

///|
/// One sorted store snapshot inside a `BackupEnvelope` (`SWB2-029`).
#derive(Eq, Debug)
pub(all) struct BackupStoreSnapshot {
  name : String
  records : Array[BackupRecord]
}

///|
/// Versioned canonical backup envelope verified with SHA-256 (`SWB2-029`).
#derive(Eq, Debug)
pub(all) struct BackupEnvelope {
  format_version : Int
  db_name : String
  schema_version : Int
  revision : RevisionToken
  stores : Array[BackupStoreSnapshot]
  payload_sha256 : String
}

///|
/// Result of exporting a consistent checksummed backup (`SWB2-029`).
#derive(Eq, Debug)
pub(all) struct BackupExportOutcome {
  envelope : BackupEnvelope
  encoded : Bytes
  sha256 : String
}

///|
/// Result of atomically restoring a validated backup (`SWB2-029`).
#derive(Eq, Debug)
pub(all) struct BackupRestoreOutcome {
  restored_stores : Int
  restored_records : Int
  previous_revision : RevisionToken
  new_revision : RevisionToken
  backup_sha256 : String
}

///|
/// Canonical deterministic event trace item emitted by `MockIndexedDbPort` (`SWB2-030`).
#derive(Eq, Debug)
pub(all) struct TranscriptEvent {
  seq : Int
  client_id : String
  kind : String
  detail : String
}

///|
/// Distinct typed error surface for `IndexedDbPort` (`SWB2-024`–`SWB2-030`).
#derive(Eq, Debug)
pub(all) enum IdbError {
  Blocked
  Cancelled
  VersionDowngrade
  MigrationFailed(String)
  TxAborted(String)
  CommitReadbackFailed(committed_revision~ : RevisionToken, reason~ : String)
  QuotaExceeded(String)
  RevisionConflict(expected~ : RevisionToken, actual~ : RevisionToken)
  RevisionExhausted(RevisionToken)
  InvalidContinuation(String)
  CorruptBackup(String)
  UnsupportedBackupVersion(Int)
  LockUnavailable(String)
  StorageLost(String)
  UnsupportedTarget(String)
}

// ============================================================================
// Schema & Range Validation
// ============================================================================

///|
/// Validates `KeyRange` bounds according to W3C IndexedDB rules.
pub fn validate_key_range(range : KeyRange) -> Result[Unit, IdbError] {
  match range {
    Bound(lo, hi, lower_open~, upper_open~) => {
      let c = idb_key_compare(lo, hi)
      if c > 0 {
        Err(TxAborted("invalid key range: lower bound exceeds upper bound"))
      } else if c == 0 && (lower_open || upper_open) {
        Err(TxAborted("invalid key range: equal bounds cannot be open"))
      } else {
        Ok(())
      }
    }
    _ => Ok(())
  }
}

fn validate_store_spec_schema(store : StoreSpec) -> Result[Unit, IdbError] {
  if store.name.length() == 0 {
    return Err(MigrationFailed("store name must be non-empty"))
  }
  if store.name == meta_store_name {
    return Err(MigrationFailed("reserved store name: " + meta_store_name))
  }
  match store.key_path {
    Some(kp) =>
      if is_reserved_key_path(kp) {
        return Err(
          MigrationFailed(
            "reserved __selune_ key_path segment not allowed on store " +
            store.name +
            ": " +
            kp,
          ),
        )
      }
    None => ()
  }
  let seen_idx : Map[String, Bool] = Map([])
  for idx in store.indexes {
    if idx.name.length() == 0 {
      return Err(MigrationFailed("index name must be non-empty"))
    }
    if is_reserved_key_path(idx.key_path) {
      return Err(
        MigrationFailed(
          "reserved __selune_ key_path segment not allowed on index " +
          idx.name +
          " in store " +
          store.name +
          ": " +
          idx.key_path,
        ),
      )
    }
    if seen_idx.contains(idx.name) {
      return Err(
        MigrationFailed(
          "duplicate index " + idx.name + " in store " + store.name,
        ),
      )
    }
    seen_idx.set(idx.name, true)
  }
  Ok(())
}

///|
/// Validates an `IdbSchema` before opening or upgrading a database (`SWB2-024`).
pub fn validate_schema(schema : IdbSchema) -> Result[Unit, IdbError] {
  if schema.db_name.length() == 0 {
    return Err(MigrationFailed("db_name must be non-empty"))
  }
  if schema.version < 1 {
    return Err(MigrationFailed("schema version must be >= 1"))
  }
  let seen_stores : Map[String, Bool] = Map([])
  for store in schema.stores {
    match validate_store_spec_schema(store) {
      Err(e) => return Err(e)
      Ok(_) => ()
    }
    if seen_stores.contains(store.name) {
      return Err(MigrationFailed("duplicate store name: " + store.name))
    }
    seen_stores.set(store.name, true)
  }
  let mut last_to = 0
  for step in schema.migrations {
    if step.from_version < 0 || step.to_version <= step.from_version {
      return Err(
        MigrationFailed(
          "invalid migration range " +
          step.from_version.to_string() +
          "->" +
          step.to_version.to_string(),
        ),
      )
    }
    if step.to_version > schema.version {
      return Err(
        MigrationFailed(
          "migration target exceeds schema version: " +
          step.to_version.to_string(),
        ),
      )
    }
    if step.from_version < last_to {
      return Err(MigrationFailed("migrations must be strictly ordered"))
    }
    for op in step.ops {
      match op {
        CreateStore(st) =>
          match validate_store_spec_schema(st) {
            Err(e) => return Err(e)
            Ok(_) => ()
          }
        CreateIndex(store~, index~) => {
          if index.name.length() == 0 {
            return Err(MigrationFailed("index name must be non-empty"))
          }
          if is_reserved_key_path(index.key_path) {
            return Err(
              MigrationFailed(
                "reserved __selune_ key_path segment not allowed on index " +
                index.name +
                " in store " +
                store +
                ": " +
                index.key_path,
              ),
            )
          }
        }
        PutRecord(value=PendingBlobRef(..), ..) =>
          return Err(
            MigrationFailed("PutRecord cannot use unmaterialized PendingBlobRef"),
          )
        _ => ()
      }
    }
    last_to = step.to_version
  }
  Ok(())
}
