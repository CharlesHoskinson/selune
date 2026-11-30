///|
/// Fault-injectable, deterministic browser ports for Selûne Web:
/// - `StoragePort` (`BrowserStorage`, `MockStorage`) with single-read tagged FFI,
///   unique per-write staging keys, FNV-1a checksum envelopes, backup-slot fallback,
///   Web Lock cross-tab synchronization, and `@proofs.storage_cas_commit` (`SWB-012`, `SWB-019`, `SWB-020`)
/// - `ClockPort` (`BrowserClock`, `MockClock`) (`SWB-013`)
/// - `RafPort` (`BrowserRaf`, `MockRaf`) (`SWB-013`)
/// - `MediaQueryPort` (`BrowserMediaQuery`, `MockMediaQuery`) (`SWB-013`)
/// - `FilePort` (`BrowserFilePort`, `MockFilePort`) (`SWB-013`)
/// - `AudioPort` (`BrowserAudioPort`, `MockAudioPort`) (`SWB-014`)

// ============================================================================
// Single-read tagged raw storage helpers & FNV-1a checksum envelope
// ============================================================================

///|
/// Decodes a raw `storage_read_tagged` string (`"F:" + v`, `"A"`, `"D"`, `"U"`)
/// into a `StorageReadResult` in a single read with zero TOCTOU second read (`SWB-020`).
pub fn decode_tagged_storage_read(raw : String) -> StorageReadResult {
  match raw.strip_prefix("F:") {
    Some(view) => Found(view.to_owned())
    None =>
      if raw == "A" {
        Absent
      } else if raw == "D" {
        Denied
      } else {
        Unsupported
      }
  }
}

///|
/// Single-read convenience helper backed by `storage_read_tagged` (`SWB-020`).
pub fn storage_get(key : String) -> String? {
  match decode_tagged_storage_read(storage_read_tagged(key)) {
    Found(v) => Some(v)
    _ => None
  }
}

///|
/// Convenience write helper backed by `storage_write_code`.
pub fn storage_set(key : String, value : String) -> Bool {
  storage_write_code(key, value) == 0
}

///|
/// Convenience remove helper backed by `storage_remove_code`.
pub fn storage_remove(key : String) -> Bool {
  storage_remove_code(key) == 0
}

///|
/// Unboxed 32-bit FNV-1a hash over UTF-16 code units `input[start..end)` (low byte, high byte).
/// Uses wrapping 32-bit signed `Int` arithmetic in the inner loop (bit-identical mod 2^32
/// across `native`, `js`, and `wasm-gc`) with zero heap allocations.
fn fnv1a_32_slice(input : String, start : Int, end : Int) -> UInt {
  let mut h : Int = -2128831035 // 0x811c9dc5
  let prime : Int = 16777619 // 0x01000193
  for i = start; i < end; i = i + 1 {
    let cu = input.code_unit_at(i).to_int()
    h = (h ^ (cu & 0xFF)) * prime
    h = (h ^ ((cu >> 8) & 0xFF)) * prime
  }
  h.reinterpret_as_uint()
}

///|
/// Deterministic 32-bit FNV-1a hash over UTF-16 code units (low byte, high byte).
/// Produces bit-identical results across `native`, `js`, and `wasm-gc`.
pub fn fnv1a_32(input : String) -> UInt {
  fnv1a_32_slice(input, 0, input.length())
}

///|
fn hex_nibble(n : Int) -> Char {
  let v = n & 0xF
  if v < 10 {
    (48 + v).unsafe_to_char()
  } else {
    (87 + v).unsafe_to_char()
  }
}

///|
let hex_digit_strs : Array[String] = [
  "0", "1", "2", "3", "4", "5", "6", "7", "8", "9", "a", "b", "c", "d", "e", "f",
]

///|
fn write_hex8(buf : StringBuilder, h : UInt) -> Unit {
  let mut shift = 28
  while shift >= 0 {
    let nib = ((h >> shift) & 0xFU).reinterpret_as_int()
    buf.write_string(hex_digit_strs[nib])
    shift -= 4
  }
}

///|
fn parse_hex8_slice(s : String, start : Int) -> UInt? {
  let mut acc : Int = 0
  for i = 0; i < 8; i = i + 1 {
    let cu = s.code_unit_at(start + i).to_int()
    let digit = if cu >= 48 && cu <= 57 {
      cu - 48
    } else if cu >= 97 && cu <= 102 {
      cu - 87
    } else {
      return None
    }
    acc = (acc << 4) | digit
  }
  Some(acc.reinterpret_as_uint())
}

///|
/// Formats `fnv1a_32(input)` as an 8-character lowercase hexadecimal digest.
pub fn fnv1a_hex8(input : String) -> String {
  let h = fnv1a_32(input)
  let buf = StringBuilder(capacity=8)
  write_hex8(buf, h)
  buf.to_string()
}

///|
/// Wraps `payload` in a deterministic checksummed storage envelope: `v1:<hex8>:<payload>`.
pub fn envelope_encode(payload : String) -> String {
  let h = fnv1a_32(payload)
  let buf = StringBuilder(capacity=payload.length() + 12)
  buf.write_string("v1:")
  write_hex8(buf, h)
  buf.write_char(':')
  buf.write_string(payload)
  buf.to_string()
}

///|
/// Verifies and unwraps a `v1:<hex8>:<payload>` checksummed storage envelope.
/// Returns `None` if the format is malformed or the FNV-1a checksum fails (`SWB-020`).
pub fn envelope_decode(raw : String) -> String? {
  let n = raw.length()
  if n < 12 {
    return None
  }
  if raw.code_unit_at(0).to_int() != 118 ||
    raw.code_unit_at(1).to_int() != 49 ||
    raw.code_unit_at(2).to_int() != 58 ||
    raw.code_unit_at(11).to_int() != 58 {
    return None
  }
  let stored_hash = match parse_hex8_slice(raw, 3) {
    Some(v) => v
    None => return None
  }
  if fnv1a_32_slice(raw, 12, n) == stored_hash {
    Some(raw[12:n].to_owned())
  } else {
    None
  }
}

// ============================================================================
// StoragePort, BrowserStorage, MockStorage (`SWB-012`, `SWB-019`, `SWB-020`)
// ============================================================================

///|
/// Fault injection modes for `StoragePort` (`SWB-012`, `SWB-019`, `SWB-020`).
#derive(Eq, Debug)
pub(all) enum StorageFault {
  NoFault
  QuotaExceeded
  SecurityDenied
  ReadCorrupt
  RaceConflict
  LockUnavailable
  RevisionExhausted
  IndexWriteFailed
}

///|
/// Single-read tagged outcome distinguishing absent, empty, denied, corrupt (with backup),
/// lock/index contention, ambiguous legacy migration conflict, and unsupported backends (`SWB-020`).
#derive(Eq, Debug)
pub(all) enum StorageReadResult {
  Found(String)
  Absent
  Denied
  Corrupt(fallback~ : String?)
  Contended
  MigrationConflict
  Unsupported
}

///|
/// Atomic `(revision, payload)` read outcome returning the verified revision and payload
/// together, or a typed `VersionedContended` / `VersionedMigrationConflict` outcome without
/// ever returning an unvalidated payload, false `Absent`, or false `Corrupt` (`SWB-019`, `SWB-020`, `A03`).
#derive(Eq, Debug)
pub(all) enum StorageVersionedResult {
  VersionedFound(rev~ : Int, payload~ : String)
  VersionedAbsent
  VersionedDenied
  VersionedCorrupt(rev~ : Int, fallback~ : String?)
  VersionedContended
  VersionedMigrationConflict
  VersionedUnsupported
}

///|
fn versioned_to_read_result(r : StorageVersionedResult) -> StorageReadResult {
  match r {
    VersionedFound(payload~, ..) => Found(payload)
    VersionedAbsent => Absent
    VersionedDenied => Denied
    VersionedCorrupt(fallback~, ..) => Corrupt(fallback~)
    VersionedContended => Contended
    VersionedMigrationConflict => MigrationConflict
    VersionedUnsupported => Unsupported
  }
}

///|
/// Rich CAS publication outcome for `StoragePort` (`SWB-012`, `SWB-019`).
#derive(Eq, Debug)
pub(all) enum StorageWriteOutcome {
  Committed(rev~ : Int, key~ : String)
  Conflict(current_rev~ : Int)
  CorruptIndex
  MigrationConflict
  QuotaExceeded
  SecurityDenied
  RevisionExhausted
  LockUnavailable
  Unsupported
}

///|
/// Detailed commit outcome returned by `MockStorage::write_atomic`.
#derive(Eq, Debug)
pub(all) struct StorageWriteResult {
  committed : Bool
  active_buf : Int
  rev : Int
  exhausted : Bool
  fault : StorageFault
}

///|
/// Unique staged write handle for deterministic two-writer interleaving and
/// mid-stage crash verification (`SWB-019`).
#derive(Eq, Debug)
pub(all) struct StagedWrite {
  slot : String
  expected_rev : Int
  staged_key : String
  nonce : Int
}

///|
priv struct SlotIndex {
  active_rev : Int
  active_buf : Int
  active_key : String
  backup_key : String
}

///|
fn parse_nonneg_int_slice(s : String, start : Int, end : Int) -> Int? {
  if end <= start {
    return None
  }
  let mut acc = 0
  for i = start; i < end; i = i + 1 {
    let cu = s.code_unit_at(i).to_int()
    if cu < 48 || cu > 57 {
      return None
    }
    if acc > 200000000 {
      return None
    }
    acc = acc * 10 + (cu - 48)
  }
  Some(acc)
}

///|
fn encode_slot_index(idx : SlotIndex) -> String {
  let buf = StringBuilder(capacity=96)
  buf.write_string(idx.active_rev.to_string())
  buf.write_char(':')
  buf.write_string(idx.active_buf.to_string())
  buf.write_char(':')
  buf.write_string(idx.active_key.length().to_string())
  buf.write_char(':')
  buf.write_string(idx.active_key)
  buf.write_char(':')
  buf.write_string(idx.backup_key.length().to_string())
  buf.write_char(':')
  buf.write_string(idx.backup_key)
  envelope_encode(buf.to_string())
}

///|
fn find_colon(s : String, start : Int) -> Int? {
  let n = s.length()
  for i = start; i < n; i = i + 1 {
    if s.code_unit_at(i).to_int() == 58 { // ':'
      return Some(i)
    }
  }
  None
}

///|
fn decode_slot_index(raw : String) -> SlotIndex? {
  let body = match envelope_decode(raw) {
    Some(b) => b
    None => return None
  }
  let c1 = match find_colon(body, 0) {
    Some(i) => i
    None => return None
  }
  let rev = match parse_nonneg_int_slice(body, 0, c1) {
    Some(v) => v
    None => return None
  }
  let c2 = match find_colon(body, c1 + 1) {
    Some(i) => i
    None => return None
  }
  let buf = match parse_nonneg_int_slice(body, c1 + 1, c2) {
    Some(v) => v
    None => return None
  }
  if buf != 0 && buf != 1 {
    return None
  }
  if rev < 0 || rev > 1000000 {
    return None
  }
  let c3 = match find_colon(body, c2 + 1) {
    Some(i) => i
    None => return None
  }
  let k1_len = match parse_nonneg_int_slice(body, c2 + 1, c3) {
    Some(v) => v
    None => return None
  }
  let k1_start = c3 + 1
  let k1_end = k1_start + k1_len
  if k1_end >= body.length() || body.code_unit_at(k1_end).to_int() != 58 {
    return None
  }
  let active_key = body[k1_start:k1_end].to_owned()
  let c4 = match find_colon(body, k1_end + 1) {
    Some(i) => i
    None => return None
  }
  let k2_len = match parse_nonneg_int_slice(body, k1_end + 1, c4) {
    Some(v) => v
    None => return None
  }
  let k2_start = c4 + 1
  let k2_end = k2_start + k2_len
  if k2_end != body.length() {
    return None
  }
  let backup_key = body[k2_start:k2_end].to_owned()
  Some({ active_rev: rev, active_buf: buf, active_key, backup_key })
}

///|
priv enum LoadedIndex {
  IndexMissing
  IndexValid(SlotIndex)
  IndexCorrupt
  IndexMigrationConflict
  IndexDenied
  IndexUnsupported
}

///|
let storage_writer_seq : Ref[Int] = Ref(1)

///|
fn alloc_writer_id(prefix : String) -> String {
  let seq = storage_writer_seq.val
  storage_writer_seq.val = seq + 1
  let rnd = random_hex()
  if rnd.is_empty() {
    prefix + seq.to_string()
  } else {
    prefix + rnd + "-" + seq.to_string()
  }
}

///|
/// Always mixes a per-instance random + monotonic component into writer IDs even when
/// a caller supplies a custom label so two instances with the same label can NEVER
/// collide on staging keys (`SWB-019`).
fn make_instance_writer_id(default_prefix : String, label : String) -> String {
  if label.is_empty() {
    alloc_writer_id(default_prefix)
  } else {
    alloc_writer_id(label + "-")
  }
}

///|
/// Unambiguous length-prefixed encoding of `(namespace, slot)` using `/` delimiters and
/// fixed non-`:idx` physical v2 prefixes/suffixes so v2 keys are 100% injective over all
/// `(ns, slot)` tuples AND mathematically disjoint from every legacy v1 `<ns>:<slot>:idx`
/// and `<ns>:<slot>:w:...` key (even when `ns` or `slot` contains `:`, `/`, or `:idx`).
fn write_v2_ns_slot(buf : StringBuilder, ns : String, slot : String) -> Unit {
  buf.write_string(ns.length().to_string())
  buf.write_char('/')
  buf.write_string(ns)
  buf.write_char('/')
  buf.write_string(slot.length().to_string())
  buf.write_char('/')
  buf.write_string(slot)
}

///|
/// Returns the physical v2 index key for `(ns, slot)`, 100% disjoint from legacy `*:idx`.
pub fn slot_index_key(ns : String, slot : String) -> String {
  let buf = StringBuilder(capacity=ns.length() + slot.length() + 24)
  buf.write_string("jv2/idx/")
  write_v2_ns_slot(buf, ns, slot)
  buf.write_string("/i")
  buf.to_string()
}

///|
/// Returns the unambiguous v2 Web Locks name for `(ns, slot)`.
pub fn slot_lock_name(ns : String, slot : String) -> String {
  let buf = StringBuilder(capacity=ns.length() + slot.length() + 24)
  buf.write_string("jv2/lock/")
  write_v2_ns_slot(buf, ns, slot)
  buf.write_string("/l")
  buf.to_string()
}

///|
fn str_has_colon(s : String) -> Bool {
  for i = 0; i < s.length(); i = i + 1 {
    if s.code_unit_at(i).to_int() == 58 {
      return true
    }
  }
  false
}

///|
fn is_ambiguous_legacy_tuple(ns : String, slot : String) -> Bool {
  str_has_colon(ns) || str_has_colon(slot)
}

///|
/// Physical legacy v1 index key `<ns>:<slot>:idx`.
fn raw_legacy_slot_index_key(ns : String, slot : String) -> String {
  ns + ":" + slot + ":idx"
}

///|
fn make_staging_key(
  ns : String,
  slot : String,
  rev : Int,
  writer_id : String,
  nonce : Int,
) -> String {
  let buf = StringBuilder(
    capacity=ns.length() + slot.length() + writer_id.length() + 40,
  )
  buf.write_string("jv2/w/")
  write_v2_ns_slot(buf, ns, slot)
  buf.write_char('/')
  buf.write_string(rev.to_string())
  buf.write_char('/')
  buf.write_string(writer_id.length().to_string())
  buf.write_char('/')
  buf.write_string(writer_id)
  buf.write_char('/')
  buf.write_string(nonce.to_string())
  buf.write_string("/d")
  buf.to_string()
}

///|
fn bound_expected_rev(expected_rev : Int, active_rev : Int) -> Int {
  if expected_rev < 0 || expected_rev > 1000000 {
    if active_rev == 0 {
      1
    } else {
      0
    }
  } else {
    expected_rev
  }
}

///|
/// Host-agnostic fault-injectable storage port (`SWB-012`, `SWB-019`, `SWB-020`).
pub(open) trait StoragePort {
  read_raw(Self, key : String) -> StorageReadResult
  read_record(Self, slot : String) -> StorageReadResult
  read_record_consistent(
    Self,
    slot : String,
    on_done : (StorageReadResult) -> Unit,
  ) -> AbortHandle
  read_versioned(Self, slot : String) -> StorageVersionedResult
  read_versioned_consistent(
    Self,
    slot : String,
    on_done : (StorageVersionedResult) -> Unit,
  ) -> AbortHandle
  current_rev(Self, slot : String) -> Result[Int, StorageWriteOutcome]
  write_record(
    Self,
    slot : String,
    expected_rev : Int,
    payload : String,
  ) -> StorageWriteOutcome
  write_record_async(
    Self,
    slot : String,
    expected_rev : Int,
    payload : String,
    on_done : (StorageWriteOutcome) -> Unit,
  ) -> AbortHandle
  can_write_concurrent(Self) -> Bool
}

///|
/// Live browser `StoragePort` backed by single-read `localStorage` FFI and Web Locks
/// (`SWB-012`, `SWB-019`, `SWB-020`). Fails closed before mutation when Web Locks are unavailable
/// or when a persisted slot index is corrupted.
pub struct BrowserStorage {
  ns : String
  writer_id : String
  mut nonce_counter : Int
}

///|
pub fn BrowserStorage::new(
  ns~ : String = "selune",
  writer_id~ : String = "",
) -> BrowserStorage {
  let wid = make_instance_writer_id("tab-", writer_id)
  { ns, writer_id: wid, nonce_counter: 0 }
}

///|
pub fn BrowserStorage::writer_id(self : BrowserStorage) -> String {
  self.writer_id
}

///|
fn BrowserStorage::next_nonce(self : BrowserStorage) -> Int {
  self.nonce_counter += 1
  self.nonce_counter
}

///|
fn browser_load_index_key(idx_key : String) -> LoadedIndex {
  match decode_tagged_storage_read(storage_read_tagged(idx_key)) {
    Found(s) =>
      match decode_slot_index(s) {
        Some(i) => IndexValid(i)
        None => IndexCorrupt
      }
    Absent => IndexMissing
    Denied => IndexDenied
    Unsupported | Corrupt(_) | Contended | MigrationConflict => IndexUnsupported
  }
}

///|
fn browser_load_index(ns : String, slot : String) -> (LoadedIndex, String?) {
  let v2_key = slot_index_key(ns, slot)
  let leg_key = raw_legacy_slot_index_key(ns, slot)
  let ambiguous = is_ambiguous_legacy_tuple(ns, slot)
  match browser_load_index_key(v2_key) {
    IndexMissing =>
      match browser_load_index_key(leg_key) {
        IndexMissing =>
          // A03: Recheck v2_key in case a concurrent writer migrated legacy -> v2
          match browser_load_index_key(v2_key) {
            IndexMissing => (IndexMissing, None)
            other => (other, None)
          }
        IndexDenied => (IndexDenied, None)
        IndexUnsupported => (IndexUnsupported, None)
        other =>
          if ambiguous {
            match browser_load_index_key(v2_key) {
              IndexMissing => (IndexMigrationConflict, None)
              v2_other => (v2_other, None)
            }
          } else {
            (other, Some(leg_key))
          }
      }
    other => (other, None)
  }
}

///|
fn browser_read_verified_slot(key : String) -> StorageReadResult {
  if key.is_empty() {
    return Absent
  }
  match decode_tagged_storage_read(storage_read_tagged(key)) {
    Found(raw) =>
      match envelope_decode(raw) {
        Some(payload) => Found(payload)
        None => Corrupt(fallback=None)
      }
    other => other
  }
}

///|
pub impl StoragePort for BrowserStorage with read_raw(self, key) {
  ignore(self)
  decode_tagged_storage_read(storage_read_tagged(key))
}

///|
pub impl StoragePort for BrowserStorage with read_versioned(self, slot) {
  let v2_key = slot_index_key(self.ns, slot)
  let leg_key = raw_legacy_slot_index_key(self.ns, slot)
  let ambiguous_legacy = is_ambiguous_legacy_tuple(self.ns, slot)
  for _attempt = 0; _attempt < 4; _attempt = _attempt + 1 {
    let raw_v2 = storage_read_tagged(v2_key)
    let (active_key, used_legacy, raw1) = match
      decode_tagged_storage_read(raw_v2) {
      Absent => {
        let raw_leg = storage_read_tagged(leg_key)
        match decode_tagged_storage_read(raw_leg) {
          Absent => {
            // A03: Recheck v2 before reporting Absent in case concurrent migration removed legacy
            let recheck_v2 = storage_read_tagged(v2_key)
            match decode_tagged_storage_read(recheck_v2) {
              Absent => return VersionedAbsent
              Denied => return VersionedDenied
              Unsupported | Contended | Corrupt(_) | MigrationConflict =>
                return VersionedUnsupported
              Found(_) => continue
            }
          }
          Denied => return VersionedDenied
          Unsupported | Contended | Corrupt(_) | MigrationConflict =>
            return VersionedUnsupported
          Found(_) =>
            if ambiguous_legacy {
              let recheck_v2 = storage_read_tagged(v2_key)
              match decode_tagged_storage_read(recheck_v2) {
                Absent => return VersionedMigrationConflict
                Denied => return VersionedDenied
                Unsupported | Contended | Corrupt(_) | MigrationConflict =>
                  return VersionedUnsupported
                Found(_) => continue
              }
            } else {
              (leg_key, true, raw_leg)
            }
        }
      }
      Denied => return VersionedDenied
      Unsupported | Contended | Corrupt(_) | MigrationConflict =>
        return VersionedUnsupported
      Found(_) => (v2_key, false, raw_v2)
    }
    let idx = match decode_tagged_storage_read(raw1) {
      Found(s) =>
        match decode_slot_index(s) {
          Some(i) => i
          None => {
            let raw2 = storage_read_tagged(active_key)
            let migrated = used_legacy && storage_read_tagged(v2_key) != "A"
            if raw2 == raw1 && !migrated {
              return VersionedCorrupt(rev=0, fallback=None)
            }
            continue
          }
        }
      _ => continue
    }
    let res : StorageVersionedResult = match
      browser_read_verified_slot(idx.active_key) {
      Found(payload) => VersionedFound(rev=idx.active_rev, payload~)
      Denied => VersionedDenied
      Unsupported => VersionedUnsupported
      Contended => VersionedContended
      MigrationConflict => VersionedMigrationConflict
      Absent | Corrupt(_) => {
        let backup = match browser_read_verified_slot(idx.backup_key) {
          Found(b) => Some(b)
          _ => None
        }
        VersionedCorrupt(rev=idx.active_rev, fallback=backup)
      }
    }
    let raw2 = storage_read_tagged(active_key)
    let migrated = used_legacy && storage_read_tagged(v2_key) != "A"
    if raw2 == raw1 && !migrated {
      return res
    }
  }
  // Never return an unvalidated payload, false Absent, or false Corrupt after 4 concurrent index changes
  VersionedContended
}

///|
pub impl StoragePort for BrowserStorage with read_versioned_consistent(
  self,
  slot,
  on_done,
) {
  if !web_lock_supported() {
    on_done(VersionedUnsupported)
    return AbortHandle::noop()
  }
  let lock_name = slot_lock_name(self.ns, slot)
  web_lock_request(lock_name, fn(lock_res) {
    match lock_res {
      Ok(_) => on_done(StoragePort::read_versioned(self, slot))
      Err(UnsupportedTarget(_)) => on_done(VersionedUnsupported)
      Err(Aborted(_)) | Err(HostError(_)) => on_done(VersionedContended)
    }
  })
}

///|
pub impl StoragePort for BrowserStorage with read_record(self, slot) {
  versioned_to_read_result(StoragePort::read_versioned(self, slot))
}

///|
pub impl StoragePort for BrowserStorage with read_record_consistent(
  self,
  slot,
  on_done,
) {
  StoragePort::read_versioned_consistent(self, slot, fn(res) {
    on_done(versioned_to_read_result(res))
  })
}

///|
pub impl StoragePort for BrowserStorage with current_rev(self, slot) {
  let (loaded, _) = browser_load_index(self.ns, slot)
  match loaded {
    IndexMissing => Ok(0)
    IndexValid(i) => Ok(i.active_rev)
    IndexCorrupt => Err(CorruptIndex)
    IndexMigrationConflict => Err(MigrationConflict)
    IndexDenied => Err(SecurityDenied)
    IndexUnsupported => Err(Unsupported)
  }
}

///|
pub impl StoragePort for BrowserStorage with can_write_concurrent(self) {
  ignore(self)
  web_lock_supported()
}

///|
/// Synchronous cross-tab write on `BrowserStorage` always fails closed (`Unsupported`)
/// because Web Locks acquisition is asynchronous (`SWB-019`); use `write_record_async`.
pub impl StoragePort for BrowserStorage with write_record(
  self,
  slot,
  expected_rev,
  payload,
) {
  ignore(self)
  ignore(slot)
  ignore(expected_rev)
  ignore(payload)
  Unsupported
}

///|
/// Cross-tab CAS commit protected by Web Locks (`SWB-012`, `SWB-019`, `SWB-020`).
/// Fails closed with `Unsupported` BEFORE mutating any key if `web_lock_supported()` is false,
/// and fails closed with `CorruptIndex` BEFORE staging if the existing slot index is malformed.
pub impl StoragePort for BrowserStorage with write_record_async(
  self,
  slot,
  expected_rev,
  payload,
  on_done,
) {
  if !web_lock_supported() {
    on_done(Unsupported)
    return AbortHandle::noop()
  }
  let lock_name = slot_lock_name(self.ns, slot)
  web_lock_request(lock_name, fn(lock_res) {
    match lock_res {
      Err(UnsupportedTarget(_)) => on_done(Unsupported)
      Err(Aborted(_)) | Err(HostError(_)) => on_done(LockUnavailable)
      Ok(_) => {
        let idx_key = slot_index_key(self.ns, slot)
        let (loaded, legacy_key_opt) = browser_load_index(self.ns, slot)
        let cur : SlotIndex = match loaded {
          IndexValid(i) => i
          IndexMissing =>
            { active_rev: 0, active_buf: 0, active_key: "", backup_key: "" }
          IndexCorrupt => {
            on_done(CorruptIndex)
            return
          }
          IndexMigrationConflict => {
            on_done(MigrationConflict)
            return
          }
          IndexDenied => {
            on_done(SecurityDenied)
            return
          }
          IndexUnsupported => {
            on_done(Unsupported)
            return
          }
        }
        let bounded_exp = bound_expected_rev(expected_rev, cur.active_rev)
        // Pre-check CAS and exhaustion before staging
        let (pre_ok, next_buf, next_rev, exhausted) = @proofs.storage_cas_commit(
          cur.active_buf,
          cur.active_rev,
          bounded_exp,
          1,
          1,
          1,
          0,
        )
        if exhausted == 1 {
          on_done(RevisionExhausted)
          return
        }
        if pre_ok == 0 {
          on_done(Conflict(current_rev=cur.active_rev))
          return
        }
        let staged_key = make_staging_key(
          self.ns,
          slot,
          next_rev,
          self.writer_id,
          self.next_nonce(),
        )
        let stage_code = storage_write_code(staged_key, envelope_encode(payload))
        let stage_ok = if stage_code == 0 { 1 } else { 0 }
        let idx_code = if stage_ok == 1 {
          let next_idx : SlotIndex = {
            active_rev: next_rev,
            active_buf: next_buf,
            active_key: staged_key,
            backup_key: cur.active_key,
          }
          storage_write_code(idx_key, encode_slot_index(next_idx))
        } else {
          stage_code
        }
        let index_ok = if stage_ok == 1 && idx_code == 0 { 1 } else { 0 }
        let (committed, _, final_rev, _) = @proofs.storage_cas_commit(
          cur.active_buf,
          cur.active_rev,
          bounded_exp,
          stage_ok,
          index_ok,
          1,
          0,
        )
        if committed == 1 {
          // Migrate legacy v1 index key away once v2 index is durably committed
          match legacy_key_opt {
            Some(leg_key) =>
              if leg_key != idx_key {
                let _ = storage_remove_code(leg_key)
              }
            None => ()
          }
          // Best-effort cleanup of superseded pre-backup key (keeps active + backup intact)
          if !cur.backup_key.is_empty() && cur.backup_key != staged_key {
            let _ = storage_remove_code(cur.backup_key)
          }
          on_done(Committed(rev=final_rev, key=staged_key))
        } else {
          if stage_ok == 1 {
            // Roll back only our unique staged key; never touch previous active or backup
            let _ = storage_remove_code(staged_key)
          }
          let err_code = if stage_ok == 0 { stage_code } else { idx_code }
          if err_code == 1 {
            on_done(QuotaExceeded)
          } else if err_code == 2 {
            on_done(SecurityDenied)
          } else {
            on_done(Unsupported)
          }
        }
      }
    }
  })
}

///|
/// Inherent forwarding helper for `StoragePort::write_record_async` on `BrowserStorage`.
pub fn BrowserStorage::write_record_async(
  self : BrowserStorage,
  slot : String,
  expected_rev : Int,
  payload : String,
  on_done : (StorageWriteOutcome) -> Unit,
) -> AbortHandle {
  StoragePort::write_record_async(self, slot, expected_rev, payload, on_done)
}

///|
/// Inherent forwarding helper for `StoragePort::read_record_consistent` on `BrowserStorage`.
pub fn BrowserStorage::read_record_consistent(
  self : BrowserStorage,
  slot : String,
  on_done : (StorageReadResult) -> Unit,
) -> AbortHandle {
  StoragePort::read_record_consistent(self, slot, on_done)
}

///|
/// Inherent forwarding helper for `StoragePort::read_versioned` on `BrowserStorage`.
pub fn BrowserStorage::read_versioned(
  self : BrowserStorage,
  slot : String,
) -> StorageVersionedResult {
  StoragePort::read_versioned(self, slot)
}

///|
/// Inherent forwarding helper for `StoragePort::read_versioned_consistent` on `BrowserStorage`.
pub fn BrowserStorage::read_versioned_consistent(
  self : BrowserStorage,
  slot : String,
  on_done : (StorageVersionedResult) -> Unit,
) -> AbortHandle {
  StoragePort::read_versioned_consistent(self, slot, on_done)
}

///|
/// Fault-injectable in-memory `StoragePort` backed by writer-unique per-write staging keys,
/// FNV-1a checksum envelopes, backup-slot fallback, and `@proofs.storage_cas_commit`
/// (`SWB-012`, `SWB-019`, `SWB-020`). Multiple independent `MockStorage` writers can share
/// one underlying store via `fork_writer` to model multi-tab concurrency.
pub struct MockStorage {
  ns : String
  writer_id : String
  kv : Map[String, String]
  mut nonce_counter : Int
  mut lock_supported : Bool
  mut next_fault : StorageFault
  mut raw_read_fault : StorageFault
  mut on_read_hook : (() -> Unit)?
  mut on_legacy_probe_hook : (() -> Unit)?
}

///|
pub fn MockStorage::new(
  ns~ : String = "selune",
  writer_id~ : String = "",
) -> MockStorage {
  let wid = make_instance_writer_id("mock-", writer_id)
  {
    ns,
    writer_id: wid,
    kv: Map([]),
    nonce_counter: 0,
    lock_supported: true,
    next_fault: NoFault,
    raw_read_fault: NoFault,
    on_read_hook: None,
    on_legacy_probe_hook: None,
  }
}

///|
/// Creates an independent `MockStorage` writer instance with its own distinct `writer_id`
/// and local `nonce_counter` starting at `0`, sharing the exact same underlying backing store
/// to model two browser tabs accessing the same origin storage (`SWB-019`).
pub fn MockStorage::fork_writer(
  self : MockStorage,
  writer_id~ : String = "",
  ns~ : String? = None,
) -> MockStorage {
  let wid = make_instance_writer_id("mock-", writer_id)
  let resolved_ns = match ns {
    Some(n) => n
    None => self.ns
  }
  {
    ns: resolved_ns,
    writer_id: wid,
    kv: self.kv,
    nonce_counter: 0,
    lock_supported: self.lock_supported,
    next_fault: NoFault,
    raw_read_fault: NoFault,
    on_read_hook: None,
    on_legacy_probe_hook: None,
  }
}

///|
pub fn MockStorage::writer_id(self : MockStorage) -> String {
  self.writer_id
}

///|
/// Installs a one-shot hook invoked mid-read (between reading the index and reading the
/// active payload) to simulate concurrent writer commit/reclamation during `read_record`.
pub fn MockStorage::set_on_read_hook(
  self : MockStorage,
  hook : (() -> Unit)?,
) -> Unit {
  self.on_read_hook = hook
}

///|
/// Installs a one-shot hook invoked right after `v2_key` misses and before probing the
/// legacy index key, to simulate concurrent legacy->v2 migration during `read_versioned` (`A03`).
pub fn MockStorage::set_on_legacy_probe_hook(
  self : MockStorage,
  hook : (() -> Unit)?,
) -> Unit {
  self.on_legacy_probe_hook = hook
}

///|
/// Corrupts the persisted slot index bytes directly to test fail-closed `CorruptIndex` (`SWB-012`).
pub fn MockStorage::corrupt_index_bytes(
  self : MockStorage,
  slot : String,
) -> Unit {
  self.kv[slot_index_key(self.ns, slot)] = "v1:00000000:malformed-index"
}

///|
fn MockStorage::next_nonce(self : MockStorage) -> Int {
  self.nonce_counter += 1
  self.nonce_counter
}

///|
/// Arms a one-shot fault that triggers on the next read/write operation and resets to `NoFault`.
pub fn MockStorage::set_fault(self : MockStorage, fault : StorageFault) -> Unit {
  self.next_fault = fault
}

///|
/// Arms a one-shot fault for `read_raw` (`SecurityDenied` -> `Denied`, `LockUnavailable` -> `Unsupported`).
pub fn MockStorage::set_raw_read_fault(
  self : MockStorage,
  fault : StorageFault,
) -> Unit {
  self.raw_read_fault = fault
}

///|
/// Toggles whether cross-tab synchronization (Web Locks / transactional backend) is available (`SWB-019`).
pub fn MockStorage::set_lock_supported(
  self : MockStorage,
  supported : Bool,
) -> Unit {
  self.lock_supported = supported
}

///|
/// Writes a raw key-value entry directly into the simulated backing store (for testing `read_raw`).
pub fn MockStorage::put_raw(
  self : MockStorage,
  key : String,
  value : String,
) -> Unit {
  self.kv[key] = value
}

///|
/// Inspects a raw key-value entry in the simulated backing store without altering state.
pub fn MockStorage::get_raw(self : MockStorage, key : String) -> String? {
  self.kv.get(key)
}

///|
/// Returns the number of raw keys currently stored in the simulated backing store.
pub fn MockStorage::raw_key_count(self : MockStorage) -> Int {
  self.kv.length()
}

///|
fn MockStorage::load_index_status_with_legacy(
  self : MockStorage,
  slot : String,
) -> (LoadedIndex, String?) {
  let v2_key = slot_index_key(self.ns, slot)
  let leg_key = raw_legacy_slot_index_key(self.ns, slot)
  let ambiguous = is_ambiguous_legacy_tuple(self.ns, slot)
  match self.kv.get(v2_key) {
    Some(raw) =>
      match decode_slot_index(raw) {
        Some(i) => (IndexValid(i), None)
        None => (IndexCorrupt, None)
      }
    None =>
      match self.kv.get(leg_key) {
        Some(raw) =>
          if ambiguous {
            match self.kv.get(v2_key) {
              Some(v2_raw) =>
                match decode_slot_index(v2_raw) {
                  Some(i) => (IndexValid(i), None)
                  None => (IndexCorrupt, None)
                }
              None => (IndexMigrationConflict, None)
            }
          } else {
            match decode_slot_index(raw) {
              Some(i) => (IndexValid(i), Some(leg_key))
              None => (IndexCorrupt, Some(leg_key))
            }
          }
        None =>
          match self.kv.get(v2_key) {
            Some(v2_raw) =>
              match decode_slot_index(v2_raw) {
                Some(i) => (IndexValid(i), None)
                None => (IndexCorrupt, None)
              }
            None => (IndexMissing, None)
          }
      }
  }
}

///|
fn MockStorage::load_index_status(
  self : MockStorage,
  slot : String,
) -> LoadedIndex {
  (self.load_index_status_with_legacy(slot)).0
}

///|
fn MockStorage::load_index(self : MockStorage, slot : String) -> SlotIndex? {
  match self.load_index_status(slot) {
    IndexValid(i) => Some(i)
    _ => None
  }
}

///|
fn MockStorage::read_verified_key(
  self : MockStorage,
  key : String,
) -> StorageReadResult {
  if key.is_empty() {
    return Absent
  }
  match self.kv.get(key) {
    Some(raw) =>
      match envelope_decode(raw) {
        Some(payload) => Found(payload)
        None => Corrupt(fallback=None)
      }
    None => Absent
  }
}

///|
/// Corrupts the stored payload bytes of `slot`'s active staging key in place to test
/// real FNV-1a checksum mismatch detection and backup-slot fallback (`SWB-020`).
pub fn MockStorage::corrupt_active_bytes(
  self : MockStorage,
  slot : String,
) -> Bool {
  match self.load_index(slot) {
    Some(idx) =>
      if !idx.active_key.is_empty() && self.kv.contains(idx.active_key) {
        self.kv[idx.active_key] = "v1:00000000:corrupted-bytes"
        true
      } else {
        false
      }
    None => false
  }
}

///|
/// Forces a slot's active revision (for testing `active_rev == 1_000_000` revision exhaustion).
pub fn MockStorage::set_rev_for_test(
  self : MockStorage,
  slot : String,
  rev : Int,
) -> Unit {
  let clamped = if rev < 0 { 0 } else if rev > 1000000 { 1000000 } else { rev }
  let cur = match self.load_index(slot) {
    Some(i) => i
    None => { active_rev: 0, active_buf: 0, active_key: "", backup_key: "" }
  }
  let updated : SlotIndex = {
    active_rev: clamped,
    active_buf: cur.active_buf,
    active_key: cur.active_key,
    backup_key: cur.backup_key,
  }
  self.kv[slot_index_key(self.ns, slot)] = encode_slot_index(updated)
}

///|
pub impl StoragePort for MockStorage with read_raw(self, key) {
  let fault = self.raw_read_fault
  self.raw_read_fault = NoFault
  match fault {
    SecurityDenied => return Denied
    LockUnavailable => return Unsupported
    _ => ()
  }
  match self.kv.get(key) {
    Some(v) => Found(v)
    None => Absent
  }
}

///|
pub impl StoragePort for MockStorage with read_versioned(self, slot) {
  let v2_key = slot_index_key(self.ns, slot)
  let leg_key = raw_legacy_slot_index_key(self.ns, slot)
  let ambiguous_legacy = is_ambiguous_legacy_tuple(self.ns, slot)
  for _attempt = 0; _attempt < 4; _attempt = _attempt + 1 {
    let (active_key, used_legacy, raw_idx1) = match self.kv.get(v2_key) {
      Some(r) => (v2_key, false, r)
      None => {
        match self.on_legacy_probe_hook {
          Some(hook) => {
            self.on_legacy_probe_hook = None
            hook()
          }
          None => ()
        }
        match self.kv.get(leg_key) {
          Some(r) =>
            if ambiguous_legacy {
              if self.kv.contains(v2_key) {
                continue
              }
              return VersionedMigrationConflict
            } else {
              (leg_key, true, r)
            }
          None => {
            // A03: Recheck v2_key before reporting Absent in case concurrent migration removed legacy
            if self.kv.contains(v2_key) {
              continue
            }
            return VersionedAbsent
          }
        }
      }
    }
    let idx = match decode_slot_index(raw_idx1) {
      Some(i) => i
      None => {
        let raw_idx2 = self.kv.get(active_key)
        let migrated = used_legacy && self.kv.contains(v2_key)
        if raw_idx2 == Some(raw_idx1) && !migrated {
          return VersionedCorrupt(rev=0, fallback=None)
        }
        continue
      }
    }
    match self.on_read_hook {
      Some(hook) => {
        self.on_read_hook = None
        hook()
      }
      None => ()
    }
    if self.next_fault == ReadCorrupt {
      self.next_fault = NoFault
      let backup = match self.read_verified_key(idx.backup_key) {
        Found(b) => Some(b)
        _ => None
      }
      return VersionedCorrupt(rev=idx.active_rev, fallback=backup)
    }
    let res : StorageVersionedResult = match
      self.read_verified_key(idx.active_key) {
      Found(payload) => VersionedFound(rev=idx.active_rev, payload~)
      Absent | Corrupt(_) => {
        let backup = match self.read_verified_key(idx.backup_key) {
          Found(b) => Some(b)
          _ => None
        }
        VersionedCorrupt(rev=idx.active_rev, fallback=backup)
      }
      Denied => VersionedDenied
      Contended => VersionedContended
      MigrationConflict => VersionedMigrationConflict
      Unsupported => VersionedUnsupported
    }
    let raw_idx2 = self.kv.get(active_key)
    let migrated = used_legacy && self.kv.contains(v2_key)
    if raw_idx2 == Some(raw_idx1) && !migrated {
      return res
    }
  }
  // Never return an unvalidated payload, false Absent, or false Corrupt after 4 concurrent index changes
  VersionedContended
}

///|
pub impl StoragePort for MockStorage with read_versioned_consistent(
  self,
  slot,
  on_done,
) {
  if !self.lock_supported {
    on_done(VersionedUnsupported)
    return AbortHandle::noop()
  }
  if self.next_fault == LockUnavailable {
    self.next_fault = NoFault
    on_done(VersionedContended)
    return AbortHandle::noop()
  }
  on_done(StoragePort::read_versioned(self, slot))
  AbortHandle::noop()
}

///|
pub impl StoragePort for MockStorage with read_record(self, slot) {
  versioned_to_read_result(StoragePort::read_versioned(self, slot))
}

///|
pub impl StoragePort for MockStorage with read_record_consistent(
  self,
  slot,
  on_done,
) {
  StoragePort::read_versioned_consistent(self, slot, fn(res) {
    on_done(versioned_to_read_result(res))
  })
}

///|
pub fn MockStorage::read_versioned(
  self : MockStorage,
  slot : String,
) -> StorageVersionedResult {
  StoragePort::read_versioned(self, slot)
}

///|
pub fn MockStorage::read_versioned_consistent(
  self : MockStorage,
  slot : String,
  on_done : (StorageVersionedResult) -> Unit,
) -> AbortHandle {
  StoragePort::read_versioned_consistent(self, slot, on_done)
}

///|
pub impl StoragePort for MockStorage with current_rev(self, slot) {
  match self.load_index_status(slot) {
    IndexMissing => Ok(0)
    IndexValid(i) => Ok(i.active_rev)
    IndexCorrupt => Err(CorruptIndex)
    IndexMigrationConflict => Err(MigrationConflict)
    IndexDenied => Err(SecurityDenied)
    IndexUnsupported => Err(Unsupported)
  }
}

///|
pub impl StoragePort for MockStorage with can_write_concurrent(self) {
  self.lock_supported
}

///|
/// Phase 1 of a deterministic two-writer interleaved commit (`SWB-019`):
/// checks index parseability BEFORE staging and stages `payload` under a writer-unique
/// per-write key `<ns>:<slot>:w:<expected_rev+1>:<writer_id>:<nonce>` without mutating
/// the slot index. Dropping the returned `StagedWrite` simulates a mid-stage crash while
/// leaving the previously committed revision completely intact.
pub fn MockStorage::begin_write(
  self : MockStorage,
  slot : String,
  expected_rev : Int,
  payload : String,
) -> Result[StagedWrite, StorageWriteOutcome] {
  if !self.lock_supported {
    return Err(Unsupported)
  }
  match self.load_index_status(slot) {
    IndexCorrupt => return Err(CorruptIndex)
    IndexMigrationConflict => return Err(MigrationConflict)
    IndexDenied => return Err(SecurityDenied)
    IndexUnsupported => return Err(Unsupported)
    IndexMissing | IndexValid(_) => ()
  }
  let nonce = self.next_nonce()
  let target_rev = if expected_rev >= 0 && expected_rev < 1000000 {
    expected_rev + 1
  } else {
    expected_rev
  }
  let staged_key = make_staging_key(
    self.ns,
    slot,
    target_rev,
    self.writer_id,
    nonce,
  )
  self.kv[staged_key] = envelope_encode(payload)
  Ok({ slot, expected_rev, staged_key, nonce })
}

fn MockStorage::commit_with_loaded_index(
  self : MockStorage,
  staged : StagedWrite,
  loaded : LoadedIndex,
) -> StorageWriteOutcome {
  let fault = self.next_fault
  self.next_fault = NoFault
  if !self.lock_supported {
    self.kv.remove(staged.staged_key)
    return Unsupported
  }
  let cur : SlotIndex = match loaded {
    IndexValid(i) => i
    IndexMissing =>
      { active_rev: 0, active_buf: 0, active_key: "", backup_key: "" }
    IndexCorrupt => {
      self.kv.remove(staged.staged_key)
      return CorruptIndex
    }
    IndexMigrationConflict => {
      self.kv.remove(staged.staged_key)
      return MigrationConflict
    }
    IndexDenied => {
      self.kv.remove(staged.staged_key)
      return SecurityDenied
    }
    IndexUnsupported => {
      self.kv.remove(staged.staged_key)
      return Unsupported
    }
  }
  let (stage_ok, index_ok, lock_held, raced) = match fault {
    NoFault => (1, 1, 1, 0)
    QuotaExceeded => (0, 1, 1, 0)
    SecurityDenied => (1, 0, 1, 0)
    IndexWriteFailed => (1, 0, 1, 0)
    ReadCorrupt => (0, 0, 1, 0)
    RaceConflict => (1, 1, 1, 1)
    LockUnavailable => (1, 1, 0, 0)
    RevisionExhausted => (0, 0, 1, 0)
  }
  let bounded_exp = bound_expected_rev(staged.expected_rev, cur.active_rev)
  let (committed, next_buf, next_rev, exhausted) = @proofs.storage_cas_commit(
    cur.active_buf,
    cur.active_rev,
    bounded_exp,
    stage_ok,
    index_ok,
    lock_held,
    raced,
  )
  if committed == 1 {
    let next_idx : SlotIndex = {
      active_rev: next_rev,
      active_buf: next_buf,
      active_key: staged.staged_key,
      backup_key: cur.active_key,
    }
    let v2_idx_key = slot_index_key(self.ns, staged.slot)
    self.kv[v2_idx_key] = encode_slot_index(next_idx)
    // Remove migrated unambiguous legacy v1 index key once v2 index is committed
    if !is_ambiguous_legacy_tuple(self.ns, staged.slot) {
      let leg_key = raw_legacy_slot_index_key(self.ns, staged.slot)
      if leg_key != v2_idx_key {
        self.kv.remove(leg_key)
      }
    }
    if !cur.backup_key.is_empty() && cur.backup_key != staged.staged_key {
      self.kv.remove(cur.backup_key)
    }
    Committed(rev=next_rev, key=staged.staged_key)
  } else {
    // Loser rollback deletes ONLY its own unique staged key, never the winner's key
    self.kv.remove(staged.staged_key)
    if exhausted == 1 || fault == RevisionExhausted {
      RevisionExhausted
    } else {
      match fault {
        QuotaExceeded => QuotaExceeded
        SecurityDenied | IndexWriteFailed => SecurityDenied
        LockUnavailable => LockUnavailable
        RaceConflict => Conflict(current_rev=cur.active_rev)
        ReadCorrupt => Conflict(current_rev=cur.active_rev)
        _ => Conflict(current_rev=cur.active_rev)
      }
    }
  }
}

///|
/// Phase 2 of a deterministic two-writer interleaved commit (`SWB-019`):
/// verifies index parseability and CAS against the current active index via
/// `@proofs.storage_cas_commit`. If another writer won the race or the index is
/// corrupted, removes ONLY this writer's unique `staged_key` (never altering the
/// winner's bytes or index).
pub fn MockStorage::commit_staged(
  self : MockStorage,
  staged : StagedWrite,
) -> StorageWriteOutcome {
  if !self.lock_supported {
    self.next_fault = NoFault
    self.kv.remove(staged.staged_key)
    return Unsupported
  }
  self.commit_with_loaded_index(staged, self.load_index_status(staged.slot))
}

///|
pub impl StoragePort for MockStorage with write_record(
  self,
  slot,
  expected_rev,
  payload,
) {
  if !self.lock_supported {
    return Unsupported
  }
  let loaded = self.load_index_status(slot)
  match loaded {
    IndexCorrupt => return CorruptIndex
    IndexMigrationConflict => return MigrationConflict
    IndexDenied => return SecurityDenied
    IndexUnsupported => return Unsupported
    IndexMissing | IndexValid(_) => ()
  }
  let nonce = self.next_nonce()
  let target_rev = if expected_rev >= 0 && expected_rev < 1000000 {
    expected_rev + 1
  } else {
    expected_rev
  }
  let staged_key = make_staging_key(
    self.ns,
    slot,
    target_rev,
    self.writer_id,
    nonce,
  )
  self.kv[staged_key] = envelope_encode(payload)
  self.commit_with_loaded_index(
    { slot, expected_rev, staged_key, nonce },
    loaded,
  )
}

///|
pub impl StoragePort for MockStorage with write_record_async(
  self,
  slot,
  expected_rev,
  payload,
  on_done,
) {
  on_done(StoragePort::write_record(self, slot, expected_rev, payload))
  AbortHandle::noop()
}

///|
/// Default-slot active revision helper.
pub fn MockStorage::active_rev(self : MockStorage) -> Int {
  match self.load_index("default") {
    Some(i) => i.active_rev
    None => 0
  }
}

///|
/// Default-slot active buffer index (`0` or `1`) helper.
pub fn MockStorage::active_buf(self : MockStorage) -> Int {
  match self.load_index("default") {
    Some(i) => i.active_buf
    None => 0
  }
}

///|
/// Reads the default slot, returning `Some(backup)` on a one-shot `ReadCorrupt` fault
/// or active-slot checksum failure (`SWB-012`, `SWB-020`).
pub fn MockStorage::read_active(self : MockStorage) -> String? {
  match StoragePort::read_record(self, "default") {
    Found(v) => Some(v)
    Corrupt(fallback=Some(b)) => Some(b)
    _ => None
  }
}

///|
/// Commits `payload` to the default slot with an `expected_rev` CAS guard backed by
/// `@proofs.storage_cas_commit` and unique per-write staging keys (`SWB-012`, `SWB-019`).
pub fn MockStorage::write_atomic(
  self : MockStorage,
  expected_rev : Int,
  payload : String,
) -> StorageWriteResult {
  let armed_fault = self.next_fault
  let cur_rev_before = self.active_rev()
  let cur_buf_before = self.active_buf()
  if !self.lock_supported {
    self.next_fault = NoFault
    return {
      committed: false,
      active_buf: cur_buf_before,
      rev: cur_rev_before,
      exhausted: cur_rev_before == 1000000,
      fault: LockUnavailable,
    }
  }
  match StoragePort::write_record(self, "default", expected_rev, payload) {
    Committed(rev~, ..) =>
      {
        committed: true,
        active_buf: self.active_buf(),
        rev,
        exhausted: false,
        fault: NoFault,
      }
    RevisionExhausted =>
      {
        committed: false,
        active_buf: cur_buf_before,
        rev: cur_rev_before,
        exhausted: true,
        fault: RevisionExhausted,
      }
    QuotaExceeded =>
      {
        committed: false,
        active_buf: cur_buf_before,
        rev: cur_rev_before,
        exhausted: false,
        fault: QuotaExceeded,
      }
    SecurityDenied =>
      {
        committed: false,
        active_buf: cur_buf_before,
        rev: cur_rev_before,
        exhausted: false,
        fault: if armed_fault == IndexWriteFailed {
          IndexWriteFailed
        } else {
          SecurityDenied
        },
      }
    LockUnavailable | Unsupported =>
      {
        committed: false,
        active_buf: cur_buf_before,
        rev: cur_rev_before,
        exhausted: false,
        fault: LockUnavailable,
      }
    CorruptIndex =>
      {
        committed: false,
        active_buf: cur_buf_before,
        rev: cur_rev_before,
        exhausted: false,
        fault: ReadCorrupt,
      }
    MigrationConflict =>
      {
        committed: false,
        active_buf: cur_buf_before,
        rev: cur_rev_before,
        exhausted: false,
        fault: RaceConflict,
      }
    Conflict(current_rev~) => {
      let resolved_fault = if armed_fault == ReadCorrupt {
        ReadCorrupt
      } else {
        RaceConflict
      }
      {
        committed: false,
        active_buf: cur_buf_before,
        rev: current_rev,
        exhausted: false,
        fault: resolved_fault,
      }
    }
  }
}

// ============================================================================
// ClockPort (`SWB-013`)
// ============================================================================

///|
/// Deterministic or live browser clock & timer port (`SWB-013`).
pub(open) trait ClockPort {
  now_ms(Self) -> Double
  set_timeout(Self, delay_ms : Int, cb : () -> Unit) -> Int
  clear_timeout(Self, timer_id : Int) -> Unit
}

///|
priv struct MockTimerEntry {
  id : Int
  fire_at : Double
  cb : () -> Unit
  mut cancelled : Bool
}

///|
/// Deterministic in-memory `ClockPort` firing timers in exact `(fire_at, id)` order
/// identically across `native`, `js`, and `wasm-gc` (`SWB-013`).
pub struct MockClock {
  mut now : Double
  mut next_id : Int
  priv timers : Array[MockTimerEntry]
}

///|
pub fn MockClock::new(start_ms~ : Double = 0.0) -> MockClock {
  { now: start_ms, next_id: 1, timers: [] }
}

///|
pub fn MockClock::pending_count(self : MockClock) -> Int {
  let mut count = 0
  for t in self.timers {
    if !t.cancelled {
      count += 1
    }
  }
  count
}

///|
pub impl ClockPort for MockClock with now_ms(self) {
  self.now
}

///|
pub impl ClockPort for MockClock with set_timeout(self, delay_ms, cb) {
  let safe_delay = if delay_ms < 0 { 0 } else { delay_ms }
  let id = self.next_id
  self.next_id += 1
  let fire_at = self.now + safe_delay.to_double()
  self.timers.push({ id, fire_at, cb, cancelled: false })
  id
}

///|
pub impl ClockPort for MockClock with clear_timeout(self, timer_id) {
  for t in self.timers {
    if t.id == timer_id {
      t.cancelled = true
    }
  }
}

///|
/// Advances the mock clock to `target_ms`, firing every non-cancelled timer with
/// `fire_at <= target_ms` in strict `(fire_at, id)` ascending order.
pub fn MockClock::advance_to(self : MockClock, target_ms : Double) -> Int {
  if target_ms < self.now {
    return 0
  }
  let mut fired = 0
  while true {
    let mut best_idx = -1
    for i = 0; i < self.timers.length(); i = i + 1 {
      let t = self.timers[i]
      if t.cancelled || t.fire_at > target_ms {
        continue
      }
      if best_idx < 0 {
        best_idx = i
      } else {
        let best = self.timers[best_idx]
        if t.fire_at < best.fire_at ||
          (t.fire_at == best.fire_at && t.id < best.id) {
          best_idx = i
        }
      }
    }
    if best_idx < 0 {
      break
    }
    let entry = self.timers.remove(best_idx)
    if !entry.cancelled {
      self.now = entry.fire_at
      fired += 1
      (entry.cb)()
    }
  }
  self.now = target_ms
  fired
}

///|
/// Advances the mock clock by `delta_ms` milliseconds.
pub fn MockClock::advance_by(self : MockClock, delta_ms : Double) -> Int {
  if delta_ms < 0.0 {
    return 0
  }
  self.advance_to(self.now + delta_ms)
}

///|
/// Live browser `ClockPort` delegating to WebIDL timer bindings.
pub struct BrowserClock {
  priv tag : Int
}

///|
pub fn BrowserClock::new() -> BrowserClock {
  { tag: 0 }
}

///|
pub impl ClockPort for BrowserClock with now_ms(self) {
  ignore(self.tag)
  now_ms()
}

///|
pub impl ClockPort for BrowserClock with set_timeout(self, delay_ms, cb) {
  ignore(self.tag)
  set_timeout(cb, delay_ms)
}

///|
pub impl ClockPort for BrowserClock with clear_timeout(self, timer_id) {
  ignore(self.tag)
  clear_timeout(timer_id)
}

// ============================================================================
// RafPort (`SWB-013`)
// ============================================================================

///|
/// Animation frame scheduling port (`SWB-013`).
pub(open) trait RafPort {
  request_frame(Self, cb : (Double) -> Unit) -> Int
  cancel_frame(Self, raf_id : Int) -> Unit
}

///|
priv struct MockRafEntry {
  id : Int
  cb : (Double) -> Unit
  mut cancelled : Bool
}

///|
/// Deterministic FIFO animation-frame queue (`SWB-013`).
/// Callbacks registered during a frame execute on the next frame; cancelled callbacks are omitted.
pub struct MockRaf {
  mut now : Double
  mut next_id : Int
  priv queue : Array[MockRafEntry]
}

///|
pub fn MockRaf::new(start_ms~ : Double = 0.0) -> MockRaf {
  { now: start_ms, next_id: 1, queue: [] }
}

///|
pub fn MockRaf::now_ms(self : MockRaf) -> Double {
  self.now
}

///|
pub fn MockRaf::pending_count(self : MockRaf) -> Int {
  let mut count = 0
  for item in self.queue {
    if !item.cancelled {
      count += 1
    }
  }
  count
}

///|
pub impl RafPort for MockRaf with request_frame(self, cb) {
  let id = self.next_id
  self.next_id += 1
  self.queue.push({ id, cb, cancelled: false })
  id
}

///|
pub impl RafPort for MockRaf with cancel_frame(self, raf_id) {
  for item in self.queue {
    if item.id == raf_id {
      item.cancelled = true
    }
  }
}

///|
/// Advances one animation frame by `dt_ms`, invoking all queued non-cancelled callbacks
/// in exact FIFO registration order with the new frame timestamp.
pub fn MockRaf::step_frame(self : MockRaf, dt_ms : Double) -> Int {
  self.now += dt_ms
  let batch : Array[MockRafEntry] = []
  while self.queue.length() > 0 {
    batch.push(self.queue.remove(0))
  }
  let ts = self.now
  let mut fired = 0
  for entry in batch {
    if !entry.cancelled {
      fired += 1
      (entry.cb)(ts)
    }
  }
  fired
}

///|
/// Advances `count` animation frames of `dt_ms` each, returning total callbacks invoked.
pub fn MockRaf::step_frames(
  self : MockRaf,
  count : Int,
  dt_ms : Double,
) -> Int {
  let mut total = 0
  for _i = 0; _i < count; _i = _i + 1 {
    total += self.step_frame(dt_ms)
  }
  total
}

///|
/// Live browser `RafPort` delegating to WebIDL `request_animation_frame`.
pub struct BrowserRaf {
  priv tag : Int
}

///|
pub fn BrowserRaf::new() -> BrowserRaf {
  { tag: 0 }
}

///|
pub impl RafPort for BrowserRaf with request_frame(self, cb) {
  ignore(self.tag)
  request_animation_frame(cb)
}

///|
pub impl RafPort for BrowserRaf with cancel_frame(self, raf_id) {
  ignore(self.tag)
  cancel_animation_frame(raf_id)
}

// ============================================================================
// MediaQueryPort (`SWB-013`)
// ============================================================================

///|
/// Media query observation port (`SWB-013`).
pub(open) trait MediaQueryPort {
  matches(Self, query : String) -> Bool
  subscribe(Self, query : String, cb : (Bool) -> Unit) -> Int
  unsubscribe(Self, listener_id : Int) -> Unit
}

///|
priv struct MockMediaSub {
  id : Int
  query : String
  cb : (Bool) -> Unit
  mut active : Bool
}

///|
/// Deterministic in-memory `MediaQueryPort` delivering state transitions in registration order.
pub struct MockMediaQuery {
  states : Map[String, Bool]
  priv subs : Array[MockMediaSub]
  mut next_id : Int
}

///|
pub fn MockMediaQuery::new() -> MockMediaQuery {
  { states: Map([]), subs: [], next_id: 1 }
}

///|
/// Updates `query` match state and notifies active subscribers if the state changed.
pub fn MockMediaQuery::set_match(
  self : MockMediaQuery,
  query : String,
  matched : Bool,
) -> Unit {
  let prev = match self.states.get(query) {
    Some(v) => v
    None => false
  }
  self.states[query] = matched
  if prev != matched {
    for s in self.subs {
      if s.active && s.query == query {
        (s.cb)(matched)
      }
    }
  }
}

///|
pub impl MediaQueryPort for MockMediaQuery with matches(self, query) {
  match self.states.get(query) {
    Some(v) => v
    None => false
  }
}

///|
pub impl MediaQueryPort for MockMediaQuery with subscribe(self, query, cb) {
  let id = self.next_id
  self.next_id += 1
  self.subs.push({ id, query, cb, active: true })
  id
}

///|
pub impl MediaQueryPort for MockMediaQuery with unsubscribe(self, listener_id) {
  for s in self.subs {
    if s.id == listener_id {
      s.active = false
    }
  }
}

///|
/// Live browser `MediaQueryPort` delegating to WebIDL `media_query_*` bindings.
pub struct BrowserMediaQuery {
  priv tag : Int
}

///|
pub fn BrowserMediaQuery::new() -> BrowserMediaQuery {
  { tag: 0 }
}

///|
pub impl MediaQueryPort for BrowserMediaQuery with matches(self, query) {
  ignore(self.tag)
  media_query_matches(query)
}

///|
pub impl MediaQueryPort for BrowserMediaQuery with subscribe(self, query, cb) {
  ignore(self.tag)
  media_query_subscribe(query, cb)
}

///|
pub impl MediaQueryPort for BrowserMediaQuery with unsubscribe(self, listener_id) {
  ignore(self.tag)
  media_query_unsubscribe(listener_id)
}

// ============================================================================
// FilePort (`SWB-013`, `SWB-022`)
// ============================================================================

///|
/// Typed file import/export failures identical across `native`, `js`, and `wasm-gc` (`SWB-013`).
#derive(Eq, Debug)
pub(all) enum FileError {
  NotFound(String)
  PermissionDenied(String)
  InvalidData(String)
  UnsupportedTarget(String)
  Aborted(String)
}

///|
/// File import/export port (`SWB-013`, `SWB-022`).
pub(open) trait FilePort {
  read_text(Self, name : String) -> Result[String, FileError]
  export_json(Self, filename : String, json_content : String) -> Result[
    Unit,
    FileError,
  ]
  read_text_async(
    Self,
    name : String,
    cb : (Result[String, FileError]) -> Unit,
  ) -> AbortHandle
}

///|
/// Deterministic in-memory `FilePort` with fault injection for missing/denied/corrupt files (`SWB-013`).
pub struct MockFilePort {
  files : Map[String, String]
  denied : Map[String, Bool]
  exports : Array[(String, String)]
  mut next_export_err : FileError?
}

///|
pub fn MockFilePort::new() -> MockFilePort {
  { files: Map([]), denied: Map([]), exports: [], next_export_err: None }
}

///|
pub fn MockFilePort::put_file(
  self : MockFilePort,
  name : String,
  content : String,
) -> Unit {
  self.files[name] = content
}

///|
pub fn MockFilePort::deny_file(self : MockFilePort, name : String) -> Unit {
  self.denied[name] = true
}

///|
pub fn MockFilePort::set_export_error(
  self : MockFilePort,
  err : FileError?,
) -> Unit {
  self.next_export_err = err
}

///|
pub fn MockFilePort::exported_files(
  self : MockFilePort,
) -> Array[(String, String)] {
  self.exports
}

///|
pub impl FilePort for MockFilePort with read_text(self, name) {
  if self.denied.contains(name) {
    return Err(PermissionDenied(name))
  }
  match self.files.get(name) {
    Some(content) => Ok(content)
    None => Err(NotFound(name))
  }
}

///|
pub impl FilePort for MockFilePort with export_json(
  self,
  filename,
  json_content,
) {
  match self.next_export_err {
    Some(err) => {
      self.next_export_err = None
      Err(err)
    }
    None => {
      self.exports.push((filename, json_content))
      Ok(())
    }
  }
}

///|
pub impl FilePort for MockFilePort with read_text_async(self, name, cb) {
  cb(FilePort::read_text(self, name))
  AbortHandle::noop()
}

///|
/// Live browser `FilePort` delegating to WebIDL Blob download and callback+`AbortHandle` file read.
pub struct BrowserFilePort {
  priv tag : Int
}

///|
pub fn BrowserFilePort::new() -> BrowserFilePort {
  { tag: 0 }
}

///|
pub impl FilePort for BrowserFilePort with read_text(self, name) {
  ignore(self.tag)
  ignore(name)
  Err(UnsupportedTarget("file_read_text_sync"))
}

///|
/// MoonBit-orchestrated JSON blob download built exclusively from thin 1-line WebIDL
/// primitives (`blob_create_url`, `dom_create`, `el_set_attr`, `el_click`, `dom_release`,
/// `blob_revoke_url`) (`SWB-013`, `SWB-022`).
pub fn blob_download_json(filename : String, json_content : String) -> Bool {
  if !is_browser() {
    return false
  }
  let url = blob_create_url(json_content, "application/json")
  if url.is_empty() {
    return false
  }
  match dom_create("a") {
    Some(a) => {
      let attrs_ok = el_set_attr(a, "href", url) &&
        el_set_attr(a, "download", filename)
      if attrs_ok {
        el_click(a)
      }
      dom_release(a)
      blob_revoke_url(url)
      attrs_ok
    }
    None => {
      blob_revoke_url(url)
      false
    }
  }
}

///|
pub impl FilePort for BrowserFilePort with export_json(
  self,
  filename,
  json_content,
) {
  ignore(self.tag)
  if !is_browser() {
    return Err(UnsupportedTarget("blob_download_json"))
  }
  if blob_download_json(filename, json_content) {
    Ok(())
  } else {
    Err(InvalidData(filename))
  }
}

///|
pub impl FilePort for BrowserFilePort with read_text_async(self, name, cb) {
  ignore(self.tag)
  file_read_text_async(name, fn(res) {
    match res {
      Ok(txt) => cb(Ok(txt))
      Err(UnsupportedTarget(op)) => cb(Err(UnsupportedTarget(op)))
      Err(Aborted(m)) => cb(Err(Aborted(m)))
      Err(HostError(m)) =>
        match m.strip_prefix("NotFound:") {
          Some(f) => cb(Err(NotFound(f.to_owned())))
          None => cb(Err(PermissionDenied(m)))
        }
    }
  })
}

// ============================================================================
// AudioPort (`SWB-014`)
// ============================================================================

///|
/// Shared lazily-created WebIDL `AudioContext` handle orchestrated strictly from MoonBit (`SWB-014`, `SWB-022`).
let shared_audio_ctx : Ref[AudioContext?] = Ref(None)

///|
/// Returns `true` iff the shared `AudioContext` has been created and is in `"running"` state.
pub fn audio_is_running() -> Bool {
  match shared_audio_ctx.val {
    Some(ctx) => audio_context_state(ctx) == "running"
    None => false
  }
}

///|
/// Pure-MoonBit async audio unlock orchestrating thin generated `audio_context_create`
/// and `audio_context_resume` WebIDL primitives (`SWB-014`, `SWB-022`).
pub fn audio_unlock_async(
  cb : (Result[Unit, TargetError]) -> Unit,
) -> AbortHandle {
  if !audio_unlock_supported() {
    cb(Err(UnsupportedTarget("audio_unlock_async")))
    return AbortHandle::noop()
  }
  let ctx = match shared_audio_ctx.val {
    Some(existing) => existing
    None =>
      match audio_context_create() {
        Some(created) => {
          shared_audio_ctx.val = Some(created)
          created
        }
        None => {
          cb(Err(HostError("audio_context_create_failed")))
          return AbortHandle::noop()
        }
      }
  }
  audio_context_resume(ctx, cb)
}

///|
/// Pure-MoonBit Web Audio tone graph orchestration built exclusively from thin generated
/// WebIDL primitives (`AudioContext`, `OscillatorNode`, `GainNode`, `StereoPannerNode`,
/// `AudioDestinationNode`) with guaranteed temporary node-handle cleanup (`SWB-014`, `SWB-022`).
pub fn audio_play_tone_on_context(
  ctx : AudioContext,
  freq_hz : Double,
  duration_ms : Int,
  gain : Double,
  pan : Double,
) -> Bool {
  if audio_context_state(ctx) != "running" || duration_ms <= 0 || gain <= 0.0 {
    return false
  }
  let osc = match audio_context_create_oscillator(ctx) {
    Some(o) => o
    None => return false
  }
  let gain_node = match audio_context_create_gain(ctx) {
    Some(g) => g
    None => {
      oscillator_release(osc)
      return false
    }
  }
  let dst = match audio_context_destination(ctx) {
    Some(d) => d
    None => {
      gain_release(gain_node)
      oscillator_release(osc)
      return false
    }
  }
  let mut ok = oscillator_set_frequency(osc, freq_hz) &&
    gain_set_value(gain_node, gain) &&
    oscillator_connect_gain(osc, gain_node)
  if ok {
    match audio_context_create_stereo_panner(ctx) {
      Some(panner) => {
        ok = stereo_panner_set_pan(panner, pan) &&
          gain_connect_panner(gain_node, panner) &&
          panner_connect_destination(panner, dst)
        stereo_panner_release(panner)
      }
      None => ok = gain_connect_destination(gain_node, dst)
    }
  }
  if ok {
    let now_sec = audio_context_current_time(ctx)
    let stop_at = now_sec + duration_ms.to_double() / 1000.0
    ok = oscillator_start(osc) && oscillator_stop_at(osc, stop_at)
  }
  audio_destination_release(dst)
  gain_release(gain_node)
  oscillator_release(osc)
  ok
}

///|
/// Plays a directional tone on the shared unlocked `AudioContext`, orchestrated purely in MoonBit.
pub fn audio_play_tone(
  freq_hz : Double,
  duration_ms : Int,
  gain : Double,
  pan : Double,
) -> Bool {
  match shared_audio_ctx.val {
    Some(ctx) => audio_play_tone_on_context(ctx, freq_hz, duration_ms, gain, pan)
    None => false
  }
}

///|
/// Spatial direction for accessible audio cue captions and stereo panning (`SWB-014`).
#derive(Eq, Debug)
pub(all) enum AudioDirection {
  Left
  Right
  Ahead
  Behind
  Center
}

///|
/// Typed audio unlock error (`SWB-014`, `SWB-022`).
#derive(Eq, Debug)
pub(all) enum AudioError {
  UnlockRejected(String)
  UnsupportedTarget(String)
}

///|
/// Structured directional audio cue delivered to caption subscribers (`SWB-014`).
#derive(Eq, Debug)
pub(all) struct AudioCueEvent {
  id : String
  caption : String
  direction : AudioDirection
  gain : Double
  played : Bool
}

///|
/// Autoplay-safe and mute-safe audio port (`SWB-014`).
pub(open) trait AudioPort {
  is_muted(Self) -> Bool
  set_muted(Self, muted : Bool) -> Unit
  is_unlocked(Self) -> Bool
  unlock_gesture(Self) -> Result[Unit, AudioError]
  subscribe(Self, cb : (AudioCueEvent) -> Unit) -> Int
  unsubscribe(Self, sub_id : Int) -> Unit
  emit(
    Self,
    id : String,
    caption : String,
    direction : AudioDirection,
    gain : Double,
  ) -> AudioCueEvent
}

///|
priv struct AudioSub {
  id : Int
  cb : (AudioCueEvent) -> Unit
  mut active : Bool
}

///|
/// Deterministic autoplay-safe and mute-safe mock audio port (`SWB-014`).
/// Delivers structured directional captions to all live subscribers even while muted,
/// before user gesture unlock, or after an unlock rejection, without starting audio playback.
pub struct MockAudioPort {
  mut muted : Bool
  mut unlocked : Bool
  mut has_unlock_failed : Bool
  mut fail_unlock : Bool
  mut fail_reason : String
  mut play_count : Int
  mut next_sub_id : Int
  priv subs : Array[AudioSub]
  captions : Array[AudioCueEvent]
}

///|
pub fn MockAudioPort::new(muted~ : Bool = false) -> MockAudioPort {
  {
    muted,
    unlocked: false,
    has_unlock_failed: false,
    fail_unlock: false,
    fail_reason: "NotAllowedError",
    play_count: 0,
    next_sub_id: 1,
    subs: [],
    captions: [],
  }
}

///|
/// Fault injection: causes `unlock_gesture` to reject with `UnlockRejected(reason)`.
pub fn MockAudioPort::set_unlock_should_fail(
  self : MockAudioPort,
  fail : Bool,
  reason~ : String = "NotAllowedError",
) -> Unit {
  self.fail_unlock = fail
  self.fail_reason = reason
}

///|
pub fn MockAudioPort::unlock_failed(self : MockAudioPort) -> Bool {
  self.has_unlock_failed
}

///|
pub fn MockAudioPort::playback_count(self : MockAudioPort) -> Int {
  self.play_count
}

///|
pub fn MockAudioPort::captions(self : MockAudioPort) -> Array[AudioCueEvent] {
  self.captions
}

///|
pub impl AudioPort for MockAudioPort with is_muted(self) {
  self.muted
}

///|
pub impl AudioPort for MockAudioPort with set_muted(self, muted) {
  self.muted = muted
}

///|
pub impl AudioPort for MockAudioPort with is_unlocked(self) {
  self.unlocked
}

///|
pub impl AudioPort for MockAudioPort with unlock_gesture(self) {
  if self.fail_unlock {
    self.has_unlock_failed = true
    self.unlocked = false
    return Err(UnlockRejected(self.fail_reason))
  }
  self.has_unlock_failed = false
  self.unlocked = true
  Ok(())
}

///|
pub impl AudioPort for MockAudioPort with subscribe(self, cb) {
  let id = self.next_sub_id
  self.next_sub_id += 1
  self.subs.push({ id, cb, active: true })
  id
}

///|
pub impl AudioPort for MockAudioPort with unsubscribe(self, sub_id) {
  for s in self.subs {
    if s.id == sub_id {
      s.active = false
    }
  }
}

///|
pub impl AudioPort for MockAudioPort with emit(
  self,
  id,
  caption,
  direction,
  gain,
) {
  let played = !self.muted && self.unlocked && gain > 0.0
  if played {
    self.play_count += 1
  }
  let ev : AudioCueEvent = { id, caption, direction, gain, played }
  self.captions.push(ev)
  for s in self.subs {
    if s.active {
      (s.cb)(ev)
    }
  }
  ev
}

///|
/// Inherent forwarding methods on `MockAudioPort` for ergonomic direct calls.
pub fn MockAudioPort::set_muted(self : MockAudioPort, muted : Bool) -> Unit {
  AudioPort::set_muted(self, muted)
}

///|
pub fn MockAudioPort::is_muted(self : MockAudioPort) -> Bool {
  AudioPort::is_muted(self)
}

///|
pub fn MockAudioPort::is_unlocked(self : MockAudioPort) -> Bool {
  AudioPort::is_unlocked(self)
}

///|
pub fn MockAudioPort::unlock_gesture(
  self : MockAudioPort,
) -> Result[Unit, AudioError] {
  AudioPort::unlock_gesture(self)
}

///|
pub fn MockAudioPort::subscribe(
  self : MockAudioPort,
  cb : (AudioCueEvent) -> Unit,
) -> Int {
  AudioPort::subscribe(self, cb)
}

///|
pub fn MockAudioPort::unsubscribe(self : MockAudioPort, sub_id : Int) -> Unit {
  AudioPort::unsubscribe(self, sub_id)
}

///|
pub fn MockAudioPort::emit(
  self : MockAudioPort,
  id : String,
  caption : String,
  direction : AudioDirection,
  gain : Double,
) -> AudioCueEvent {
  AudioPort::emit(self, id, caption, direction, gain)
}

///|
/// Live browser `AudioPort` enforcing mute/autoplay safety and live caption subscribers (`SWB-014`).
pub struct BrowserAudioPort {
  mut muted : Bool
  mut unlocked : Bool
  mut has_unlock_failed : Bool
  mut next_sub_id : Int
  priv subs : Array[AudioSub]
  captions : Array[AudioCueEvent]
}

///|
pub fn BrowserAudioPort::new(muted~ : Bool = false) -> BrowserAudioPort {
  {
    muted,
    unlocked: false,
    has_unlock_failed: false,
    next_sub_id: 1,
    subs: [],
    captions: [],
  }
}

///|
pub fn BrowserAudioPort::unlock_failed(self : BrowserAudioPort) -> Bool {
  self.has_unlock_failed
}

///|
pub fn BrowserAudioPort::captions(
  self : BrowserAudioPort,
) -> Array[AudioCueEvent] {
  self.captions
}

///|
/// Async gesture unlock under the callback + `AbortHandle` convention (`SWB-014`, `SWB-022`).
pub fn BrowserAudioPort::unlock_gesture_async(
  self : BrowserAudioPort,
  cb : (Result[Unit, AudioError]) -> Unit,
) -> AbortHandle {
  audio_unlock_async(fn(res) {
    match res {
      Ok(_) => {
        self.unlocked = true
        self.has_unlock_failed = false
        cb(Ok(()))
      }
      Err(UnsupportedTarget(op)) => {
        self.unlocked = false
        self.has_unlock_failed = true
        cb(Err(UnsupportedTarget(op)))
      }
      Err(Aborted(m)) | Err(HostError(m)) => {
        self.unlocked = false
        self.has_unlock_failed = true
        cb(Err(UnlockRejected(m)))
      }
    }
  })
}

///|
fn direction_pan(dir : AudioDirection) -> Double {
  match dir {
    Left => -0.8
    Right => 0.8
    Ahead | Behind | Center => 0.0
  }
}

///|
pub impl AudioPort for BrowserAudioPort with is_muted(self) {
  self.muted
}

///|
pub impl AudioPort for BrowserAudioPort with set_muted(self, muted) {
  self.muted = muted
}

///|
pub impl AudioPort for BrowserAudioPort with is_unlocked(self) {
  self.unlocked
}

///|
pub impl AudioPort for BrowserAudioPort with unlock_gesture(self) {
  if !audio_unlock_supported() {
    self.has_unlock_failed = true
    return Err(UnsupportedTarget("audio_unlock_async"))
  }
  let mut sync_result : Result[Unit, AudioError] = Ok(())
  let _ = self.unlock_gesture_async(fn(r) { sync_result = r })
  sync_result
}

///|
pub impl AudioPort for BrowserAudioPort with subscribe(self, cb) {
  let id = self.next_sub_id
  self.next_sub_id += 1
  self.subs.push({ id, cb, active: true })
  id
}

///|
pub impl AudioPort for BrowserAudioPort with unsubscribe(self, sub_id) {
  for s in self.subs {
    if s.id == sub_id {
      s.active = false
    }
  }
}

///|
pub impl AudioPort for BrowserAudioPort with emit(
  self,
  id,
  caption,
  direction,
  gain,
) {
  let raw_pan = direction_pan(direction)
  let clamped_pan = if raw_pan < -1.0 {
    -1.0
  } else if raw_pan > 1.0 {
    1.0
  } else {
    raw_pan
  }
  let played = if !self.muted && self.unlocked && gain > 0.0 && audio_is_running() {
    audio_play_tone(440.0, 120, gain, clamped_pan)
  } else {
    false
  }
  let ev : AudioCueEvent = { id, caption, direction, gain, played }
  self.captions.push(ev)
  for s in self.subs {
    if s.active {
      (s.cb)(ev)
    }
  }
  ev
}
