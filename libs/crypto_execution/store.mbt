///|
/// Checked Int64 arithmetic (`RB-25`), versioned state store with absence-version
/// tracking, and complete snapshot dependency host (`SCR-027`, `RB-26`).

///|
pub const I64_MAX : Int64 = 9223372036854775807L

///|
pub const I64_MIN : Int64 = -9223372036854775807L - 1L

///|
/// Checked signed 64-bit addition returning `None` on overflow or underflow (`RB-25`).
pub fn checked_add_i64(a : Int64, b : Int64) -> Int64? {
  if b > 0L && a > I64_MAX - b {
    return None
  }
  if b < 0L && a < I64_MIN - b {
    return None
  }
  Some(a + b)
}

///|
/// Checked signed 64-bit subtraction returning `None` on overflow or underflow (`RB-25`).
pub fn checked_sub_i64(a : Int64, b : Int64) -> Int64? {
  if b < 0L && a > I64_MAX + b {
    return None
  }
  if b > 0L && a < I64_MIN + b {
    return None
  }
  Some(a - b)
}

///|
/// Checked non-negative 64-bit addition rejecting negative operands or overflow (`RB-25`).
pub fn checked_add_nonneg_i64(a : Int64, b : Int64) -> Int64? {
  if a < 0L || b < 0L {
    return None
  }
  if a > I64_MAX - b {
    return None
  }
  Some(a + b)
}

///|
#derive(Eq, Debug)
pub(all) struct StateCell {
  present : Bool
  value : Bytes
  version : Int64
}

///|
pub fn StateCell::absent() -> StateCell {
  { present: false, value: b"", version: 0L }
}

///|
/// Versioned key-value ledger state store.
#derive(Debug)
pub struct StateStore {
  priv cells : Map[String, StateCell]
}

///|
pub fn StateStore::empty() -> StateStore {
  { cells: Map([]) }
}

///|
pub fn StateStore::from_entries(entries : Array[(String, Bytes)]) -> StateStore {
  let store = StateStore::empty()
  for entry in entries {
    let (k, v) = entry
    store.cells[k] = { present: true, value: v, version: 0L }
  }
  store
}

///|
pub fn StateStore::clone(self : StateStore) -> StateStore {
  let next : Map[String, StateCell] = Map([])
  for k, cell in self.cells {
    next[k] = cell
  }
  { cells: next }
}

///|
pub fn StateStore::get_cell(self : StateStore, key : String) -> StateCell {
  match self.cells.get(key) {
    Some(cell) => cell
    None => StateCell::absent()
  }
}

///|
pub fn StateStore::get(self : StateStore, key : String) -> Bytes? {
  let cell = self.get_cell(key)
  if cell.present {
    Some(cell.value)
  } else {
    None
  }
}

///|
pub fn StateStore::is_present(self : StateStore, key : String) -> Bool {
  self.get_cell(key).present
}

///|
pub fn StateStore::version_of(self : StateStore, key : String) -> Int64 {
  self.get_cell(key).version
}

///|
pub fn StateStore::put_cell(
  self : StateStore,
  key : String,
  value : Bytes,
) -> Unit {
  let prev = self.get_cell(key)
  self.cells[key] = { present: true, value, version: prev.version + 1L }
}

///|
pub fn StateStore::delete_cell(self : StateStore, key : String) -> Unit {
  let prev = self.get_cell(key)
  self.cells[key] = { present: false, value: b"", version: prev.version + 1L }
}

///|
pub fn StateStore::apply_writes(
  self : StateStore,
  writes : Array[StateWrite],
) -> Unit {
  for w in writes {
    match w.op {
      Put(val) => self.put_cell(w.key, val)
      Delete => self.delete_cell(w.key)
    }
  }
}

///|
pub fn StateStore::keys_with_prefix(
  self : StateStore,
  prefix : String,
) -> Array[(String, Bytes)] {
  let keys : Array[String] = []
  for k, cell in self.cells {
    if cell.present && k.has_prefix(prefix) {
      keys.push(k)
    }
  }
  keys.sort()
  let out : Array[(String, Bytes)] = []
  for k in keys {
    match self.get(k) {
      Some(v) => out.push((k, v))
      None => ()
    }
  }
  out
}

///|
/// Canonical authenticated state root over all live entries in sorted key order.
pub fn StateStore::state_root(self : StateStore) -> @ct.Digest32 {
  let keys : Array[String] = []
  for k, cell in self.cells {
    if cell.present {
      keys.push(k)
    }
  }
  keys.sort()
  let chunks : Array[Bytes] = []
  for k in keys {
    let cell = self.get_cell(k)
    chunks.push(@utf8.encode(k))
    chunks.push(cell.value)
  }
  sha256_domain("selune.v030.state_root.v1", chunks)
}

///|
pub impl Eq for StateStore with equal(self, other) {
  let keys_map : Map[String, Bool] = Map([])
  for k, _ in self.cells {
    keys_map[k] = true
  }
  for k, _ in other.cells {
    keys_map[k] = true
  }
  for k, _ in keys_map {
    if self.get_cell(k) != other.get_cell(k) {
      return false
    }
  }
  true
}

///|
/// Package-abstract snapshot host enforcing declared point inputs, declared
/// write targets, blind-write version capture, undeclared-write rejection,
/// and serial routing for range or rolling-root/global reads (`SCR-027`).
pub struct SnapshotHost {
  priv base : StateStore
  priv staged_writes : Map[String, WriteOp]
  priv write_order : Array[String]
  priv declared_reads : Map[String, Bool]
  priv declared_writes : Map[String, Bool]
  priv observed_versions : Map[String, Int64]
  priv mut used_range_or_global_read : Bool
  priv mut had_undeclared_read : Bool
  priv mut had_undeclared_write : Bool
  priv mut undeclared_write_key : String?
  priv mut read_ops : Int
  priv mut write_ops : Int
}

///|
fn SnapshotHost::new(
  base : StateStore,
  declared_reads : Array[String],
  declared_writes : Array[String],
) -> SnapshotHost {
  let dr : Map[String, Bool] = Map([])
  let dw : Map[String, Bool] = Map([])
  let obs : Map[String, Int64] = Map([])
  for k in declared_reads {
    dr[k] = true
    obs[k] = base.version_of(k)
  }
  for k in declared_writes {
    dw[k] = true
    obs[k] = base.version_of(k)
  }
  {
    base,
    staged_writes: Map([]),
    write_order: [],
    declared_reads: dr,
    declared_writes: dw,
    observed_versions: obs,
    used_range_or_global_read: false,
    had_undeclared_read: false,
    had_undeclared_write: false,
    undeclared_write_key: None,
    read_ops: 0,
    write_ops: 0,
  }
}

///|
/// Reads a point key, recording its parent snapshot version (including absence version).
pub fn SnapshotHost::read_point(self : SnapshotHost, key : String) -> Bytes? {
  self.read_ops = self.read_ops + 1
  if !self.observed_versions.contains(key) {
    self.observed_versions[key] = self.base.version_of(key)
  }
  if !self.declared_reads.contains(key) &&
    !self.declared_writes.contains(key) {
    self.had_undeclared_read = true
  }
  match self.staged_writes.get(key) {
    Some(Put(v)) => Some(v)
    Some(Delete) => None
    None => self.base.get(key)
  }
}

///|
/// Reads full cell info `(present, value, base_version)` while recording dependency version.
pub fn SnapshotHost::read_cell_info(
  self : SnapshotHost,
  key : String,
) -> (Bool, Bytes, Int64) {
  self.read_ops = self.read_ops + 1
  let base_cell = self.base.get_cell(key)
  if !self.observed_versions.contains(key) {
    self.observed_versions[key] = base_cell.version
  }
  if !self.declared_reads.contains(key) &&
    !self.declared_writes.contains(key) {
    self.had_undeclared_read = true
  }
  match self.staged_writes.get(key) {
    Some(Put(v)) => (true, v, base_cell.version)
    Some(Delete) => (false, b"", base_cell.version)
    None => (base_cell.present, base_cell.value, base_cell.version)
  }
}

///|
/// Writes a point key. Rejects any key absent from `declared_writes` (`SCR-027`).
pub fn SnapshotHost::write_point(
  self : SnapshotHost,
  key : String,
  value : Bytes,
) -> Bool {
  self.write_ops = self.write_ops + 1
  if !self.observed_versions.contains(key) {
    self.observed_versions[key] = self.base.version_of(key)
  }
  if !self.declared_writes.contains(key) {
    self.had_undeclared_write = true
    self.undeclared_write_key = Some(key)
    return false
  }
  if !self.staged_writes.contains(key) {
    self.write_order.push(key)
  }
  self.staged_writes[key] = Put(value)
  true
}

///|
/// Deletes a point key. Rejects any key absent from `declared_writes` (`SCR-027`).
pub fn SnapshotHost::delete_point(self : SnapshotHost, key : String) -> Bool {
  self.write_ops = self.write_ops + 1
  if !self.observed_versions.contains(key) {
    self.observed_versions[key] = self.base.version_of(key)
  }
  if !self.declared_writes.contains(key) {
    self.had_undeclared_write = true
    self.undeclared_write_key = Some(key)
    return false
  }
  if !self.staged_writes.contains(key) {
    self.write_order.push(key)
  }
  self.staged_writes[key] = Delete
  true
}

///|
/// Performs a prefix range scan. Marks the attempt ineligible for speculative
/// reuse so range reads route through the serial evaluator (`SCR-027`).
pub fn SnapshotHost::read_range(
  self : SnapshotHost,
  prefix : String,
) -> Array[(String, Bytes)] {
  self.read_ops = self.read_ops + 1
  self.used_range_or_global_read = true
  let merged = self.base.clone()
  for k in self.write_order {
    match self.staged_writes.get(k) {
      Some(Put(v)) => merged.put_cell(k, v)
      Some(Delete) => merged.delete_cell(k)
      None => ()
    }
  }
  merged.keys_with_prefix(prefix)
}

///|
/// Reads the rolling authenticated state root. Marks the attempt ineligible for
/// speculative reuse so global reads route through the serial evaluator (`SCR-027`).
pub fn SnapshotHost::read_rolling_root(self : SnapshotHost) -> @ct.Digest32 {
  self.read_ops = self.read_ops + 1
  self.used_range_or_global_read = true
  self.base.state_root()
}

///|
pub fn SnapshotHost::had_undeclared_write(self : SnapshotHost) -> Bool {
  self.had_undeclared_write
}

///|
pub fn SnapshotHost::undeclared_write_key(self : SnapshotHost) -> String? {
  self.undeclared_write_key
}

///|
pub fn SnapshotHost::used_range_or_global_read(self : SnapshotHost) -> Bool {
  self.used_range_or_global_read
}

///|
pub fn SnapshotHost::read_ops(self : SnapshotHost) -> Int {
  self.read_ops
}

///|
pub fn SnapshotHost::write_ops(self : SnapshotHost) -> Int {
  self.write_ops
}

///|
fn SnapshotHost::finalize_writes(self : SnapshotHost) -> Array[StateWrite] {
  if self.had_undeclared_write {
    return []
  }
  let out : Array[StateWrite] = []
  for k in self.write_order {
    match self.staged_writes.get(k) {
      Some(op) => out.push({ key: k, op })
      None => ()
    }
  }
  out
}

///|
fn SnapshotHost::snapshot_versions(self : SnapshotHost) -> Array[(String, Int64)] {
  let keys : Array[String] = []
  for k, _ in self.observed_versions {
    keys.push(k)
  }
  keys.sort()
  let out : Array[(String, Int64)] = []
  for k in keys {
    match self.observed_versions.get(k) {
      Some(v) => out.push((k, v))
      None => ()
    }
  }
  out
}

///|
fn SnapshotHost::check_reuse_eligibility(
  self : SnapshotHost,
  checked : CheckedTx,
) -> ReuseEligibility {
  if checked.uses_range_or_global_read {
    return IneligibleDeclaredSerialOnly
  }
  if self.used_range_or_global_read {
    return IneligibleRangeOrGlobalRead
  }
  if self.had_undeclared_read {
    return IneligibleUndeclaredRead
  }
  if checked.state_dependent_auth {
    if checked.auth_dependency_keys.is_empty() {
      return IneligibleIncompleteAuthObservation
    }
    for k in checked.auth_dependency_keys {
      if !self.observed_versions.contains(k) {
        return IneligibleIncompleteAuthObservation
      }
    }
  }
  Eligible
}
