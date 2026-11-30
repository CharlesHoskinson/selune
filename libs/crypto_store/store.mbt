///|
/// Atomic & idempotent authenticated block publication store with crash recovery,
/// bounded queues, and verified concurrent snapshot readers (`SCR-015`, `SCR-018`, `SCR-032`).
///
/// Pure portable MoonBit core (identical across `native`, `wasm`, `wasm-gc`, and `js`).
/// Native SQLite WAL + FULL synchronous persistence is layered in `sqlite_native.mbt`.

///|
#derive(Eq, Debug)
pub(all) enum StateMutation {
  Put(Bytes, Bytes)
  Delete(Bytes)
}

///|
/// Canonical commitment digest over an ordered mutation batch.
pub fn mutations_commitment(mutations : Array[StateMutation]) -> @ct.Digest32 {
  let out : Array[Byte] = []
  let domain = b"selune.v030.store.mutations.v1"
  for i = 0; i < domain.length(); i = i + 1 {
    out.push(domain[i])
  }
  let push_u32 = (v : Int) => {
    out.push(((v >> 24) & 0xFF).to_byte())
    out.push(((v >> 16) & 0xFF).to_byte())
    out.push(((v >> 8) & 0xFF).to_byte())
    out.push((v & 0xFF).to_byte())
  }
  let push_bs = (bs : Bytes) => {
    push_u32(bs.length())
    for i = 0; i < bs.length(); i = i + 1 {
      out.push(bs[i])
    }
  }
  push_u32(mutations.length())
  for m in mutations {
    match m {
      Put(k, v) => {
        out.push(b'\x01')
        push_bs(k)
        push_bs(v)
      }
      Delete(k) => {
        out.push(b'\x02')
        push_bs(k)
      }
    }
  }
  sha256_bytes(Bytes::from_array(out))
}

///|
/// Atomic block publication request binding state, root, receipt commitment,
/// durable block identity, parent linkage, and cursor (`SCR-032`).
#derive(Eq, Debug)
pub(all) struct BlockPublicationRequest {
  block_id : @ct.Digest32
  parent_root : @ct.Digest32
  parent_height : Int64
  mutations : Array[StateMutation]
  expected_state_root : @ct.Digest32?
  receipt_commitment : @ct.Digest32
  cursor : Int64
}

///|
/// Committed durable block record bound atomically with its authenticated state (`SCR-032`).
#derive(Eq, Debug)
pub(all) struct PublishedBlockRecord {
  height : Int64
  block_id : @ct.Digest32
  parent_root : @ct.Digest32
  state_root : @ct.Digest32
  receipt_commitment : @ct.Digest32
  cursor : Int64
  mutations_digest : @ct.Digest32
  tx_sequence : Int64
}

///|
/// Explicit fault / crash injection boundary points (`SCR-015`, `SCR-032`).
#derive(Eq, Debug)
pub(all) enum CrashPoint {
  None
  BeforeJournalWrite
  AfterJournalWriteBeforeSync
  TornJournalWrite
  SyncError
  AfterSyncBeforePublish
  AfterPublishBeforeAck
  AfterAck
  SqliteBusyActiveTx
}

///|
/// Successful publication outcome distinguishing fresh commit from idempotent retry resolution.
#derive(Eq, Debug)
pub(all) enum PublishOutcome {
  Committed(PublishedBlockRecord)
  IdempotentAlreadyCommitted(PublishedBlockRecord)
}

///|
/// Structured publication failure distinguishing busy lock, lost ack, sync failure,
/// crash before publish, cancellation, and protocol rejections (`SCR-015`, `SCR-032`).
#derive(Eq, Debug)
pub(all) enum PublishFailure {
  Rejected(@ct.ProtocolErrorCode, String)
  BusyActiveTransaction(String)
  LostSuccessAck(PublishedBlockRecord, String)
  SyncFailed(String)
  CrashedBeforePublish(CrashPoint, String)
  Cancelled(String)
}

///|
/// Outcome of crash recovery inspection (`SCR-015`, `SCR-018`, `SCR-032`).
#derive(Eq, Debug)
pub(all) enum RecoveryOutcome {
  CleanNoJournal
  RecoveredOldState
  RecoveredNewState
}

///|
#derive(Eq, Debug)
pub(all) struct RecoveryReport {
  outcome : RecoveryOutcome
  head : PublishedBlockRecord
  journal_discarded : Bool
  root_verified : Bool
}

///|
priv struct JournalEntry {
  record : PublishedBlockRecord
  synced : Bool
  published : Bool
  torn : Bool
  checksum : @ct.Digest32
}

///|
fn compute_journal_checksum(rec : PublishedBlockRecord) -> @ct.Digest32 {
  let out : Array[Byte] = []
  let dom = b"selune.v030.store.journal.v1"
  for i = 0; i < dom.length(); i = i + 1 {
    out.push(dom[i])
  }
  let push_i64 = (v : Int64) => {
    for i = 0; i < 8; i = i + 1 {
      let shift = (7 - i) * 8
      out.push(((v >> shift) & 0xFFL).to_int().to_byte())
    }
  }
  let push_d = (d : @ct.Digest32) => {
    let b = d.to_bytes()
    for i = 0; i < 32; i = i + 1 {
      out.push(b[i])
    }
  }
  push_i64(rec.height)
  push_d(rec.block_id)
  push_d(rec.parent_root)
  push_d(rec.state_root)
  push_d(rec.receipt_commitment)
  push_i64(rec.cursor)
  push_d(rec.mutations_digest)
  push_i64(rec.tx_sequence)
  sha256_bytes(Bytes::from_array(out))
}

///|
priv struct StagedCommit {
  ticket_id : Int
  request : BlockPublicationRequest
  post_tree : SparseMerkleTree
  candidate_record : PublishedBlockRecord
}

///|
/// Pinned concurrent snapshot reader seeing one exact committed version (`SCR-018`, `SCR-032`).
pub struct StoreSnapshot {
  snapshot_id : Int
  record : PublishedBlockRecord
  priv tree : SparseMerkleTree
}

///|
/// Verified read against this snapshot's pinned trusted version root (`SCR-018`).
pub fn StoreSnapshot::read_verified(
  self : StoreSnapshot,
  key : Bytes,
) -> Result[(Bytes?, SmtProof), @ct.ProtocolErrorCode] {
  self.tree.get_verified(key, self.record.state_root)
}

///|
/// Verify full bottom-up SMT integrity of this snapshot against its declared root (`SCR-018`).
pub fn StoreSnapshot::verify_root(
  self : StoreSnapshot,
) -> Result[Unit, @ct.ProtocolErrorCode] {
  self.tree.verify_integrity(self.record.state_root)
}

///|
/// Return the number of live keys in this pinned snapshot.
pub fn StoreSnapshot::len(self : StoreSnapshot) -> Int {
  self.tree.len()
}

///|
/// Authenticated state store binding a depth-256 SHA-256 SMT with atomic,
/// idempotent block publication, durable journal crash recovery, bounded queues,
/// and pinned snapshot readers (`SCR-015`, `SCR-018`, `SCR-032`).
pub struct AuthenticatedStore {
  ceiling : @ct.ResourceCeiling
  priv mut head : PublishedBlockRecord
  priv mut current_tree : SparseMerkleTree
  priv mut next_tx_seq : Int64
  priv mut next_ticket_id : Int
  priv mut next_snapshot_id : Int
  priv active_snapshots : Map[Int, Int64]
  priv committed_by_block_id : Map[String, PublishedBlockRecord]
  priv committed_by_height : Map[Int64, PublishedBlockRecord]
  priv version_trees : Map[Int64, SparseMerkleTree]
  priv staged_queue : Array[StagedCommit]
  priv mut pending_journal : JournalEntry?
  priv mut active_write_lock : Bool
}

///|
/// Construct a fresh authenticated store initialized at genesis height 0 with empty SMT root.
pub fn AuthenticatedStore::new(
  ceiling? : @ct.ResourceCeiling = @ct.ResourceCeiling::default_v030(),
) -> AuthenticatedStore {
  let empty_tree = SparseMerkleTree::empty()
  let genesis_root = empty_tree.root()
  let genesis_id = sha256_utf8("selune.v030.genesis")
  let genesis_rec : PublishedBlockRecord = {
    height: 0L,
    block_id: genesis_id,
    parent_root: @ct.Digest32::zero(),
    state_root: genesis_root,
    receipt_commitment: @ct.Digest32::zero(),
    cursor: 0L,
    mutations_digest: mutations_commitment([]),
    tx_sequence: 0L,
  }
  let committed_by_block_id : Map[String, PublishedBlockRecord] = Map([])
  committed_by_block_id[genesis_id.to_hex()] = genesis_rec
  let committed_by_height : Map[Int64, PublishedBlockRecord] = Map([])
  committed_by_height[0L] = genesis_rec
  let version_trees : Map[Int64, SparseMerkleTree] = Map([])
  version_trees[0L] = empty_tree.clone()
  {
    ceiling,
    head: genesis_rec,
    current_tree: empty_tree,
    next_tx_seq: 1L,
    next_ticket_id: 1,
    next_snapshot_id: 1,
    active_snapshots: Map([]),
    committed_by_block_id,
    committed_by_height,
    version_trees,
    staged_queue: [],
    pending_journal: None,
    active_write_lock: false,
  }
}

///|
/// Return the currently committed head block record.
pub fn AuthenticatedStore::head(
  self : AuthenticatedStore,
) -> PublishedBlockRecord {
  self.head
}

///|
/// Return the current committed SMT root digest.
pub fn AuthenticatedStore::current_root(
  self : AuthenticatedStore,
) -> @ct.Digest32 {
  self.head.state_root
}

///|
/// Lookup a committed block record by durable `block_id`.
pub fn AuthenticatedStore::get_block_by_id(
  self : AuthenticatedStore,
  block_id : @ct.Digest32,
) -> PublishedBlockRecord? {
  self.committed_by_block_id.get(block_id.to_hex())
}

///|
/// Lookup a committed block record by height.
pub fn AuthenticatedStore::get_block_by_height(
  self : AuthenticatedStore,
  height : Int64,
) -> PublishedBlockRecord? {
  self.committed_by_height.get(height)
}

///|
/// Number of currently staged (pending) commits in the bounded queue.
pub fn AuthenticatedStore::pending_commit_count(
  self : AuthenticatedStore,
) -> Int {
  self.staged_queue.length()
}

///|
/// Number of currently open pinned snapshots.
pub fn AuthenticatedStore::active_snapshot_count(
  self : AuthenticatedStore,
) -> Int {
  self.active_snapshots.length()
}

///|
/// Verified read against the current committed head root (`SCR-018`).
pub fn AuthenticatedStore::read_verified(
  self : AuthenticatedStore,
  key : Bytes,
) -> Result[(Bytes?, SmtProof), @ct.ProtocolErrorCode] {
  self.current_tree.get_verified(key, self.head.state_root)
}

///|
/// Open a pinned concurrent snapshot at the current committed version, verifying
/// full tree integrity against the declared head root (`SCR-018`, `SCR-032`).
pub fn AuthenticatedStore::open_snapshot(
  self : AuthenticatedStore,
) -> Result[StoreSnapshot, @ct.ProtocolErrorCode] {
  self.open_version_snapshot(self.head.height)
}

///|
/// Open a pinned concurrent snapshot at any committed historical version `height`,
/// verifying tree integrity against that version's declared root (`SCR-018`).
pub fn AuthenticatedStore::open_version_snapshot(
  self : AuthenticatedStore,
  height : Int64,
) -> Result[StoreSnapshot, @ct.ProtocolErrorCode] {
  if self.active_snapshots.length() >= self.ceiling.max_snapshots {
    return Err(SizeLimitExceeded)
  }
  let rec = match self.committed_by_height.get(height) {
    Some(r) => r
    None => return Err(InvalidProof)
  }
  let tree = match self.version_trees.get(height) {
    Some(t) => t.clone()
    None => return Err(InvalidProof)
  }
  match tree.verify_integrity(rec.state_root) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  let sid = self.next_snapshot_id
  self.next_snapshot_id = self.next_snapshot_id + 1
  self.active_snapshots[sid] = height
  Ok({ snapshot_id: sid, record: rec, tree })
}

///|
/// Close a pinned snapshot handle, releasing its bounded quota slot (`SCR-015`).
pub fn AuthenticatedStore::close_snapshot(
  self : AuthenticatedStore,
  snapshot_id : Int,
) -> Bool {
  match self.active_snapshots.get(snapshot_id) {
    Some(_) => {
      self.active_snapshots.remove(snapshot_id)
      true
    }
    None => false
  }
}

///|
/// Set or clear an external active write-lock simulation (`SQLITE_BUSY` test hook).
pub fn AuthenticatedStore::set_write_lock_busy(
  self : AuthenticatedStore,
  busy : Bool,
) -> Unit {
  self.active_write_lock = busy
}

///|
fn check_idempotent_match(
  existing : PublishedBlockRecord,
  req : BlockPublicationRequest,
  muts_digest : @ct.Digest32,
) -> Result[PublishOutcome, PublishFailure] {
  if existing.parent_root != req.parent_root ||
    existing.height != req.parent_height + 1L ||
    existing.receipt_commitment != req.receipt_commitment ||
    existing.cursor != req.cursor ||
    existing.mutations_digest != muts_digest {
    return Err(
      Rejected(
        ConflictDetected,
        "block_id already committed with conflicting payload, root, receipt commitment, or cursor",
      ),
    )
  }
  match req.expected_state_root {
    Some(exp) =>
      if exp != existing.state_root {
        return Err(
          Rejected(
            ConflictDetected,
            "block_id already committed with different state_root",
          ),
        )
      }
    None => ()
  }
  Ok(IdempotentAlreadyCommitted(existing))
}

///|
fn compute_mutation_bytes(mutations : Array[StateMutation]) -> Int {
  let mut total = 0
  for m in mutations {
    match m {
      Put(k, v) => total = total + k.length() + v.length()
      Delete(k) => total = total + k.length()
    }
  }
  total
}

///|
fn apply_mutations_to_tree(
  base : SparseMerkleTree,
  mutations : Array[StateMutation],
) -> SparseMerkleTree {
  let next = base.clone()
  for m in mutations {
    match m {
      Put(k, v) => {
        let _ = next.put(k, v)
      }
      Delete(k) => {
        let _ = next.delete(k)
      }
    }
  }
  next
}

///|
/// Stage a sealed block commit into the bounded pending queue without publishing yet.
/// Enforces queue bounds, byte ceilings, idempotency checks, parent linkage, cursor monotonicity,
/// and expected root validation (`SCR-015`, `SCR-032`).
pub fn AuthenticatedStore::stage_block(
  self : AuthenticatedStore,
  req : BlockPublicationRequest,
) -> Result[Int, PublishFailure] {
  if self.staged_queue.length() >= self.ceiling.max_items {
    return Err(
      Rejected(
        SizeLimitExceeded,
        "pending commit queue reached configured max_items bound",
      ),
    )
  }
  if compute_mutation_bytes(req.mutations) > self.ceiling.max_bytes {
    return Err(
      Rejected(
        SizeLimitExceeded,
        "mutation batch exceeds configured max_bytes bound",
      ),
    )
  }
  let muts_digest = mutations_commitment(req.mutations)
  // Reject if same block_id is already staged with conflicting payload
  for existing_staged in self.staged_queue {
    if existing_staged.request.block_id == req.block_id {
      return Err(
        Rejected(
          ConflictDetected,
          "block_id already staged in pending commit queue",
        ),
      )
    }
  }
  if req.parent_root != self.head.state_root ||
    req.parent_height != self.head.height {
    return Err(
      Rejected(
        StaleParent,
        "staged block parent_root or parent_height does not match current committed head",
      ),
    )
  }
  if req.cursor <= self.head.cursor {
    return Err(
      Rejected(
        BoundaryMismatch,
        "block cursor must strictly advance beyond current committed cursor",
      ),
    )
  }
  let post_tree = apply_mutations_to_tree(self.current_tree, req.mutations)
  let new_root = post_tree.root()
  match req.expected_state_root {
    Some(exp) =>
      if exp != new_root {
        return Err(
          Rejected(
            InvalidProof,
            "computed post-state SMT root does not match expected_state_root",
          ),
        )
      }
    None => ()
  }
  let tid = self.next_ticket_id
  self.next_ticket_id = self.next_ticket_id + 1
  let rec : PublishedBlockRecord = {
    height: self.head.height + 1L,
    block_id: req.block_id,
    parent_root: req.parent_root,
    state_root: new_root,
    receipt_commitment: req.receipt_commitment,
    cursor: req.cursor,
    mutations_digest: muts_digest,
    tx_sequence: self.next_tx_seq,
  }
  self.staged_queue.push({
    ticket_id: tid,
    request: req,
    post_tree,
    candidate_record: rec,
  })
  Ok(tid)
}

///|
/// Cancel a staged pending commit, releasing its queue slot without mutating committed state (`SCR-015`, `SCR-032`).
pub fn AuthenticatedStore::cancel_staged(
  self : AuthenticatedStore,
  ticket_id : Int,
) -> Result[Unit, PublishFailure] {
  for i = 0; i < self.staged_queue.length(); i = i + 1 {
    if self.staged_queue[i].ticket_id == ticket_id {
      let _ = self.staged_queue.remove(i)
      return Ok(())
    }
  }
  Err(Rejected(StaleTicket, "staged commit ticket not found"))
}

///|
fn AuthenticatedStore::execute_atomic_publish(
  self : AuthenticatedStore,
  rec : PublishedBlockRecord,
  post_tree : SparseMerkleTree,
  crash_point : CrashPoint,
) -> Result[PublishOutcome, PublishFailure] {
  if self.active_write_lock || crash_point == SqliteBusyActiveTx {
    return Err(
      BusyActiveTransaction(
        "SQLITE_BUSY: active writer transaction in progress; commit not applied",
      ),
    )
  }
  match crash_point {
    BeforeJournalWrite =>
      return Err(
        CrashedBeforePublish(
          BeforeJournalWrite,
          "process crash before WAL/journal write; durable state unchanged",
        ),
      )
    AfterJournalWriteBeforeSync => {
      self.pending_journal = Some({
        record: rec,
        synced: false,
        published: false,
        torn: false,
        checksum: compute_journal_checksum(rec),
      })
      return Err(
        CrashedBeforePublish(
          AfterJournalWriteBeforeSync,
          "process crash after journal write before fsync",
        ),
      )
    }
    TornJournalWrite => {
      self.pending_journal = Some({
        record: rec,
        synced: false,
        published: false,
        torn: true,
        checksum: @ct.Digest32::zero(),
      })
      return Err(
        CrashedBeforePublish(
          TornJournalWrite,
          "torn WAL/journal frame checksum mismatch",
        ),
      )
    }
    SyncError => {
      self.pending_journal = Some({
        record: rec,
        synced: false,
        published: false,
        torn: false,
        checksum: compute_journal_checksum(rec),
      })
      return Err(
        SyncFailed("fsync/FULL durability barrier failed; uncommitted journal rolled back on recovery"),
      )
    }
    AfterSyncBeforePublish => {
      self.pending_journal = Some({
        record: rec,
        synced: true,
        published: false,
        torn: false,
        checksum: compute_journal_checksum(rec),
      })
      return Err(
        CrashedBeforePublish(
          AfterSyncBeforePublish,
          "process crash after journal sync before atomic head publication",
        ),
      )
    }
    AfterPublishBeforeAck => {
      // Atomic publication succeeds durably before ack is lost!
      let committed_rec = { ..rec, tx_sequence: self.next_tx_seq }
      self.next_tx_seq = self.next_tx_seq + 1L
      self.pending_journal = Some({
        record: committed_rec,
        synced: true,
        published: true,
        torn: false,
        checksum: compute_journal_checksum(committed_rec),
      })
      self.commit_in_memory(committed_rec, post_tree)
      return Err(
        LostSuccessAck(
          committed_rec,
          "storage acknowledgment lost after durable atomic publication; retry resolves idempotently",
        ),
      )
    }
    None | AfterAck => {
      let committed_rec = { ..rec, tx_sequence: self.next_tx_seq }
      self.next_tx_seq = self.next_tx_seq + 1L
      self.pending_journal = if crash_point == AfterAck {
        Some({
          record: committed_rec,
          synced: true,
          published: true,
          torn: false,
          checksum: compute_journal_checksum(committed_rec),
        })
      } else {
        None
      }
      self.commit_in_memory(committed_rec, post_tree)
      Ok(Committed(committed_rec))
    }
    SqliteBusyActiveTx =>
      Err(
        BusyActiveTransaction(
          "SQLITE_BUSY: active writer transaction in progress",
        ),
      )
  }
}

///|
fn AuthenticatedStore::commit_in_memory(
  self : AuthenticatedStore,
  rec : PublishedBlockRecord,
  post_tree : SparseMerkleTree,
) -> Unit {
  self.current_tree = post_tree.clone()
  self.head = rec
  self.committed_by_block_id[rec.block_id.to_hex()] = rec
  self.committed_by_height[rec.height] = rec
  self.version_trees[rec.height] = post_tree.clone()
}

///|
/// Publish a previously staged commit ticket atomically, re-validating parent linkage
/// (stale-parent rejection if another commit landed first) and releasing the queue slot.
pub fn AuthenticatedStore::commit_staged(
  self : AuthenticatedStore,
  ticket_id : Int,
  crash_point? : CrashPoint = None,
) -> Result[PublishOutcome, PublishFailure] {
  let mut found_idx = -1
  for i = 0; i < self.staged_queue.length(); i = i + 1 {
    if self.staged_queue[i].ticket_id == ticket_id {
      found_idx = i
      break
    }
  }
  if found_idx < 0 {
    return Err(Rejected(StaleTicket, "staged commit ticket not found"))
  }
  let staged = self.staged_queue.remove(found_idx)
  let muts_digest = mutations_commitment(staged.request.mutations)
  match self.committed_by_block_id.get(staged.request.block_id.to_hex()) {
    Some(existing) =>
      return check_idempotent_match(existing, staged.request, muts_digest)
    None => ()
  }
  if staged.request.parent_root != self.head.state_root ||
    staged.request.parent_height != self.head.height {
    return Err(
      Rejected(
        StaleParent,
        "head advanced before staged commit published; rejecting stale parent",
      ),
    )
  }
  self.execute_atomic_publish(
    staged.candidate_record,
    staged.post_tree,
    crash_point,
  )
}

///|
/// Atomically and idempotently publish a sealed block (`SCR-032`).
///
/// Resolution order:
/// 1. Check durable `block_id` idempotency table FIRST so retries after
///    `AfterPublishBeforeAck` resolve without double-application (or reject
///    conflicting payloads with `ConflictDetected`).
/// 2. Check active write lock / `SQLITE_BUSY`.
/// 3. Validate byte ceiling, `parent_root`, `parent_height`, monotonic `cursor`,
///    and `expected_state_root`.
/// 4. Execute journal -> sync -> atomic head swap -> ack with optional `crash_point`.
pub fn AuthenticatedStore::publish_block(
  self : AuthenticatedStore,
  req : BlockPublicationRequest,
  crash_point? : CrashPoint = None,
) -> Result[PublishOutcome, PublishFailure] {
  if compute_mutation_bytes(req.mutations) > self.ceiling.max_bytes {
    return Err(
      Rejected(
        SizeLimitExceeded,
        "mutation batch exceeds configured max_bytes bound",
      ),
    )
  }
  let muts_digest = mutations_commitment(req.mutations)
  // Step 1: Idempotent resolution by durable block_id before stale-parent check!
  match self.committed_by_block_id.get(req.block_id.to_hex()) {
    Some(existing) => return check_idempotent_match(existing, req, muts_digest)
    None => ()
  }
  // Step 2: Check SQLITE_BUSY / active write lock
  if self.active_write_lock || crash_point == SqliteBusyActiveTx {
    return Err(
      BusyActiveTransaction(
        "SQLITE_BUSY: active writer transaction in progress; commit not applied",
      ),
    )
  }
  // Step 3: Strict parent & cursor checks
  if req.parent_root != self.head.state_root ||
    req.parent_height != self.head.height {
    return Err(
      Rejected(
        StaleParent,
        "block parent_root or parent_height does not match current committed head",
      ),
    )
  }
  if req.cursor <= self.head.cursor {
    return Err(
      Rejected(
        BoundaryMismatch,
        "block cursor must strictly advance beyond current committed cursor",
      ),
    )
  }
  let post_tree = apply_mutations_to_tree(self.current_tree, req.mutations)
  let new_root = post_tree.root()
  match req.expected_state_root {
    Some(exp) =>
      if exp != new_root {
        return Err(
          Rejected(
            InvalidProof,
            "computed post-state SMT root does not match expected_state_root",
          ),
        )
      }
    None => ()
  }
  let rec : PublishedBlockRecord = {
    height: self.head.height + 1L,
    block_id: req.block_id,
    parent_root: req.parent_root,
    state_root: new_root,
    receipt_commitment: req.receipt_commitment,
    cursor: req.cursor,
    mutations_digest: muts_digest,
    tx_sequence: self.next_tx_seq,
  }
  self.execute_atomic_publish(rec, post_tree, crash_point)
}

///|
/// Recover after an injected crash or restart (`SCR-015`, `SCR-018`, `SCR-032`).
/// Discards uncommitted/torn journal frames, drops transient staged queue items
/// and transient write locks, and strictly verifies the recovered SMT root
/// against the durable committed head root.
pub fn AuthenticatedStore::recover_after_crash(
  self : AuthenticatedStore,
) -> Result[RecoveryReport, @ct.ProtocolErrorCode] {
  // Crash drops volatile in-flight staged commits and locks
  self.staged_queue.clear()
  self.active_write_lock = false
  let (outcome, journal_discarded) : (RecoveryOutcome, Bool) = match
    self.pending_journal {
    None => (CleanNoJournal, false)
    Some(entry) => {
      self.pending_journal = None
      let checksum_ok = !entry.torn &&
        entry.checksum == compute_journal_checksum(entry.record)
      if checksum_ok && entry.synced && entry.published {
        (RecoveredNewState, false)
      } else {
        (RecoveredOldState, true)
      }
    }
  }
  // SCR-018: Re-verify full SMT integrity against declared committed root on open/recovery!
  match self.current_tree.verify_integrity(self.head.state_root) {
    Ok(_) =>
      Ok({
        outcome,
        head: self.head,
        journal_discarded,
        root_verified: true,
      })
    Err(e) => Err(e)
  }
}
