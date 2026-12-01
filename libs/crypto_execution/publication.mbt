///|
/// Atomic and idempotent block publication stage (`SCR-025`, `SCR-032`, `SCR-038`, `RB-26`).
///
/// Accepts ONLY package-abstract `SealedBlock` handles, validates seal authority
/// and one-time/idempotent consumption via the pluggable `DurableStorageAdapter`
/// trait (default `InMemoryStorageAdapter` is non-durable; native/production
/// hosts inject an fsynced adapter), and exposes ZERO public fault-injection
/// flags on `BlockWriter`.

///|
#derive(Eq, Debug)
pub(all) enum AdapterCommitResult {
  Committed
  LostAckAfterCommit
  TransientBusy(String)
  SyncFailure(String)
  CrashBeforeWrite(String)
}

///|
/// Storage backend contract implemented by durable adapters (e.g. SQLite WAL /
/// SMT storage or clean in-memory adapter).
pub(open) trait DurableStorageAdapter {
  durable_root(Self) -> @ct.Digest32
  durable_receipt_root(Self) -> @ct.Digest32
  durable_block_id(Self) -> @ct.Digest32?
  durable_cursor(Self) -> Int
  commit_seq(Self) -> Int64
  apply_count(Self) -> Int
  pinned_snapshot(Self) -> StateStore
  lookup_committed(Self, String) -> CommittedBlock?
  atomic_commit(Self, CommittedBlock, StateStore) -> AdapterCommitResult
}

///|
#derive(Eq, Debug)
pub(all) enum PublishOutcome {
  Published(CommittedBlock)
  AmbiguousCommitLostAck(block_id~ : @ct.Digest32)
  TransientBusy(detail~ : String)
  SyncFailure(detail~ : String)
  CrashBeforeWrite(detail~ : String)
  Rejected(@ct.ProtocolErrorCode)
}

///|
/// Clean, fault-free in-memory storage adapter used by `BlockWriter::new`.
priv struct InMemoryStorageAdapter {
  mut store : StateStore
  mut root : @ct.Digest32
  mut receipt_root : @ct.Digest32
  mut block_id : @ct.Digest32?
  mut cursor : Int
  mut seq : Int64
  mut applies : Int
  committed : Map[String, CommittedBlock]
}

///|
fn InMemoryStorageAdapter::new(
  genesis_store : StateStore,
) -> InMemoryStorageAdapter {
  {
    store: genesis_store.clone(),
    root: genesis_store.state_root(),
    receipt_root: compute_receipt_root([]),
    block_id: None,
    cursor: 0,
    seq: 0L,
    applies: 0,
    committed: Map([]),
  }
}

///|
impl DurableStorageAdapter for InMemoryStorageAdapter with durable_root(self) {
  self.root
}

///|
impl DurableStorageAdapter for InMemoryStorageAdapter with durable_receipt_root(
  self,
) {
  self.receipt_root
}

///|
impl DurableStorageAdapter for InMemoryStorageAdapter with durable_block_id(self) {
  self.block_id
}

///|
impl DurableStorageAdapter for InMemoryStorageAdapter with durable_cursor(self) {
  self.cursor
}

///|
impl DurableStorageAdapter for InMemoryStorageAdapter with commit_seq(self) {
  self.seq
}

///|
impl DurableStorageAdapter for InMemoryStorageAdapter with apply_count(self) {
  self.applies
}

///|
impl DurableStorageAdapter for InMemoryStorageAdapter with pinned_snapshot(self) {
  self.store.clone()
}

///|
impl DurableStorageAdapter for InMemoryStorageAdapter with lookup_committed(
  self,
  bid_hex,
) {
  self.committed.get(bid_hex)
}

///|
impl DurableStorageAdapter for InMemoryStorageAdapter with atomic_commit(
  self,
  committed,
  next_store,
) {
  self.seq = committed.commit_seq()
  self.store = next_store.clone()
  self.root = committed.state_root()
  self.receipt_root = committed.receipt_root()
  self.block_id = Some(committed.block_id())
  self.cursor = committed.cursor()
  self.applies = self.applies + 1
  self.committed[committed.block_id().to_hex()] = committed
  AdapterCommitResult::Committed
}

///|
/// In-memory default block writer with pluggable `DurableStorageAdapter`
/// (native/production hosts inject an fsynced adapter; default
/// `InMemoryStorageAdapter` is non-durable) (`SCR-025`, `SCR-032`, `SCR-038`, `RB-26`).
/// Zero public fault-injection flags; all storage-boundary failure modes flow
/// strictly through `DurableStorageAdapter`.
pub struct BlockWriter {
  priv adapter : &DurableStorageAdapter
  priv cancelled_seals : Map[String, Bool]
}

///|
fn seal_registry_key(coordinator_id : Int64, seal_id : Int64) -> String {
  coordinator_id.to_string() + ":" + seal_id.to_string()
}

///|
/// Creates a `BlockWriter` backed by the non-durable in-memory default adapter
/// (`InMemoryStorageAdapter`). Native/production hosts must inject an fsynced
/// `DurableStorageAdapter` via `BlockWriter::with_adapter`.
pub fn BlockWriter::new(genesis_store : StateStore) -> BlockWriter {
  {
    adapter: InMemoryStorageAdapter::new(genesis_store),
    cancelled_seals: Map([]),
  }
}

///|
/// Creates a `BlockWriter` backed by a caller-provided `DurableStorageAdapter`
/// (e.g. a production SQLite WAL / SMT store adapter).
pub fn BlockWriter::with_adapter(
  adapter : &DurableStorageAdapter,
) -> BlockWriter {
  { adapter, cancelled_seals: Map([]) }
}

///|
pub fn BlockWriter::durable_root(self : BlockWriter) -> @ct.Digest32 {
  self.adapter.durable_root()
}

///|
pub fn BlockWriter::durable_receipt_root(self : BlockWriter) -> @ct.Digest32 {
  self.adapter.durable_receipt_root()
}

///|
pub fn BlockWriter::durable_block_id(self : BlockWriter) -> @ct.Digest32? {
  self.adapter.durable_block_id()
}

///|
pub fn BlockWriter::durable_cursor(self : BlockWriter) -> Int {
  self.adapter.durable_cursor()
}

///|
pub fn BlockWriter::apply_count(self : BlockWriter) -> Int {
  self.adapter.apply_count()
}

///|
pub fn BlockWriter::commit_seq(self : BlockWriter) -> Int64 {
  self.adapter.commit_seq()
}

///|
/// Returns a consistent pinned snapshot of durable state for concurrent readers.
pub fn BlockWriter::pinned_snapshot(self : BlockWriter) -> StateStore {
  self.adapter.pinned_snapshot()
}

///|
/// Cancels a pending seal prior to commit. Returns `false` if already committed.
pub fn BlockWriter::cancel_pending_seal(
  self : BlockWriter,
  block : SealedBlock,
) -> Bool {
  let bid_hex = block.block_id().to_hex()
  match self.adapter.lookup_committed(bid_hex) {
    Some(_) => return false
    None => ()
  }
  self.cancelled_seals[seal_registry_key(
    block.coordinator_id(),
    block.seal_id(),
  )] = true
  true
}

///|
/// Publishes a package-abstract `SealedBlock` atomically and idempotently.
pub fn BlockWriter::publish(
  self : BlockWriter,
  block : SealedBlock,
) -> PublishOutcome {
  let expected_mac = compute_seal_mac(
    block.seal_id(),
    block.coordinator_id(),
    block.block_id(),
    block.parent_root(),
    block.profile_id(),
    block.block_height(),
    block.state_root(),
    block.receipt_root(),
    block.total_gas(),
    block.cursor(),
  )
  if block.seal_mac != expected_mac {
    return PublishOutcome::Rejected(@ct.ProtocolErrorCode::BoundaryMismatch)
  }
  let bid_hex = block.block_id().to_hex()
  match self.adapter.lookup_committed(bid_hex) {
    Some(existing) => {
      if existing.state_root() != block.state_root() ||
        existing.receipt_root() != block.receipt_root() ||
        existing.total_gas() != block.total_gas() {
        return PublishOutcome::Rejected(@ct.ProtocolErrorCode::BoundaryMismatch)
      }
      return PublishOutcome::Published({
        commit_seq: existing.commit_seq(),
        seal_id: existing.seal_id(),
        block_id: existing.block_id(),
        parent_root: existing.parent_root(),
        profile_id: existing.profile_id(),
        block_height: existing.block_height(),
        state_root: existing.state_root(),
        receipt_root: existing.receipt_root(),
        total_gas: existing.total_gas(),
        cursor: existing.cursor(),
        receipts: existing.receipts(),
        idempotent_replay: true,
      })
    }
    None => ()
  }
  let skey = seal_registry_key(block.coordinator_id(), block.seal_id())
  if self.cancelled_seals.contains(skey) {
    return PublishOutcome::Rejected(@ct.ProtocolErrorCode::StaleTicket)
  }
  if block.parent_root() != self.adapter.durable_root() {
    return PublishOutcome::Rejected(@ct.ProtocolErrorCode::StaleParent)
  }
  if block.total_gas() > block.block_gas_cap() {
    return PublishOutcome::Rejected(@ct.ProtocolErrorCode::OutOfGas)
  }
  let next_seq = self.adapter.commit_seq() + 1L
  let committed : CommittedBlock = {
    commit_seq: next_seq,
    seal_id: block.seal_id(),
    block_id: block.block_id(),
    parent_root: block.parent_root(),
    profile_id: block.profile_id(),
    block_height: block.block_height(),
    state_root: block.state_root(),
    receipt_root: block.receipt_root(),
    total_gas: block.total_gas(),
    cursor: block.cursor(),
    receipts: block.receipts(),
    idempotent_replay: false,
  }
  let commit_res = self.adapter.atomic_commit(
    committed,
    block.final_store_snapshot(),
  )
  match commit_res {
    AdapterCommitResult::CrashBeforeWrite(detail) =>
      PublishOutcome::CrashBeforeWrite(detail~)
    AdapterCommitResult::TransientBusy(detail) =>
      PublishOutcome::TransientBusy(detail~)
    AdapterCommitResult::SyncFailure(detail) =>
      PublishOutcome::SyncFailure(detail~)
    AdapterCommitResult::LostAckAfterCommit =>
      PublishOutcome::AmbiguousCommitLostAck(block_id=block.block_id())
    AdapterCommitResult::Committed => PublishOutcome::Published(committed)
  }
}
