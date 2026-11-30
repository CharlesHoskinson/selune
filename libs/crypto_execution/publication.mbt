///|
/// Atomic and idempotent block publication stage (`SCR-025`, `SCR-032`, `SCR-038`).
///
/// Accepts ONLY package-abstract `SealedBlock` handles (so passing a `WorkerTicket`
/// fails compilation per `SCR-025`), validates seal authority and one-time /
/// idempotent consumption in the writer's runtime registry, binds durable state,
/// root, receipt commitment, block identity, and cursor atomically, and models
/// crash-before-write, ambiguous crash-after-commit (lost ack), busy active
/// transaction, sync error, stale parent, and cancelled-seal rejection.

///|
#derive(Eq, Debug)
pub(all) enum CommitFaultMode {
  NoFault
  CrashBeforeCommit
  CrashAfterCommitLostAck
  BusyActiveTransaction
  SyncError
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
/// Durable atomic block writer & publication registry.
pub struct BlockWriter {
  priv mut durable_store : StateStore
  priv mut durable_root : @ct.Digest32
  priv mut durable_receipt_root : @ct.Digest32
  priv mut durable_block_id : @ct.Digest32?
  priv mut durable_cursor : Int
  priv mut commit_seq : Int64
  priv committed_by_block_id : Map[String, CommittedBlock]
  priv cancelled_seals : Map[String, Bool]
  priv mut apply_count : Int
  priv mut next_fault : CommitFaultMode
}

///|
fn seal_registry_key(coordinator_id : Int64, seal_id : Int64) -> String {
  coordinator_id.to_string() + ":" + seal_id.to_string()
}

///|
pub fn BlockWriter::new(genesis_store : StateStore) -> BlockWriter {
  let root = genesis_store.state_root()
  {
    durable_store: genesis_store.clone(),
    durable_root: root,
    durable_receipt_root: compute_receipt_root([]),
    durable_block_id: None,
    durable_cursor: 0,
    commit_seq: 0L,
    committed_by_block_id: Map([]),
    cancelled_seals: Map([]),
    apply_count: 0,
    next_fault: CommitFaultMode::NoFault,
  }
}

///|
pub fn BlockWriter::inject_next_fault(
  self : BlockWriter,
  fault : CommitFaultMode,
) -> Unit {
  self.next_fault = fault
}

///|
pub fn BlockWriter::durable_root(self : BlockWriter) -> @ct.Digest32 {
  self.durable_root
}

///|
pub fn BlockWriter::durable_receipt_root(self : BlockWriter) -> @ct.Digest32 {
  self.durable_receipt_root
}

///|
pub fn BlockWriter::durable_block_id(self : BlockWriter) -> @ct.Digest32? {
  self.durable_block_id
}

///|
pub fn BlockWriter::durable_cursor(self : BlockWriter) -> Int {
  self.durable_cursor
}

///|
pub fn BlockWriter::apply_count(self : BlockWriter) -> Int {
  self.apply_count
}

///|
pub fn BlockWriter::commit_seq(self : BlockWriter) -> Int64 {
  self.commit_seq
}

///|
/// Returns a consistent pinned snapshot of durable state for concurrent readers.
pub fn BlockWriter::pinned_snapshot(self : BlockWriter) -> StateStore {
  self.durable_store.clone()
}

///|
/// Cancels a pending seal prior to commit. Returns `false` if already committed.
pub fn BlockWriter::cancel_pending_seal(
  self : BlockWriter,
  block : SealedBlock,
) -> Bool {
  let bid_hex = block.block_id().to_hex()
  if self.committed_by_block_id.contains(bid_hex) {
    return false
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
  // Verify seal authority MAC integrity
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
  // Idempotent resolution from durable block identity (`SCR-032`, `SCR-038`):
  // if this exact block already committed (e.g. after a lost ack or copied handle),
  // return the durable CommittedBlock WITHOUT re-applying state transitions.
  match self.committed_by_block_id.get(bid_hex) {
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
  if block.parent_root() != self.durable_root {
    return PublishOutcome::Rejected(@ct.ProtocolErrorCode::StaleParent)
  }
  if block.total_gas() > block.block_gas_cap() {
    return PublishOutcome::Rejected(@ct.ProtocolErrorCode::OutOfGas)
  }
  let fault = self.next_fault
  self.next_fault = CommitFaultMode::NoFault
  match fault {
    CommitFaultMode::CrashBeforeCommit =>
      return PublishOutcome::CrashBeforeWrite(
        detail="process_lost_before_commit",
      )
    CommitFaultMode::BusyActiveTransaction =>
      return PublishOutcome::TransientBusy(detail="active_tx_busy")
    CommitFaultMode::SyncError =>
      return PublishOutcome::SyncFailure(detail="fsync_failed_durable_unchanged")
    CommitFaultMode::CrashAfterCommitLostAck | CommitFaultMode::NoFault => ()
  }
  // Single atomic transition binding state, root, receipt commitment, block_id, and cursor
  let next_seq = self.commit_seq + 1L
  self.commit_seq = next_seq
  self.durable_store = block.final_store_snapshot()
  self.durable_root = block.state_root()
  self.durable_receipt_root = block.receipt_root()
  self.durable_block_id = Some(block.block_id())
  self.durable_cursor = block.cursor()
  self.apply_count = self.apply_count + 1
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
  self.committed_by_block_id[bid_hex] = committed
  match fault {
    CommitFaultMode::CrashAfterCommitLostAck =>
      PublishOutcome::AmbiguousCommitLostAck(block_id=block.block_id())
    _ => PublishOutcome::Published(committed)
  }
}
