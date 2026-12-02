///|
/// Ordered cryptographic execution coordinator (`SCR-024`..`SCR-031`, `RB-23`,
/// `RB-25`, `RB-26`).
///
/// Hardened against RB-23, RB-25, and RB-26:
/// - Package-abstract `SpeculativeAttempt` / `WorkerReply` / `TxEffect`
/// - Cursor validation enforces (a) `observed_versions` covers EVERY declared
///   read and declared write, (b) every key in `effect.writes` is strictly inside
///   `declared_writes`, and (c) `effect.gas` is within deterministic non-negative
///   `[min_tx_base_gas, tx_gas_limit]` bounds with consistent non-negative steps
/// - Checked Int64 arithmetic on block gas and work reservations
/// - Checked monotonic Int64 counter advancement (`advance_monotonic_counter_checked`)
///   matching `proofs/crypto/crypto_kernels.mbt::advance_ticket_fence`
/// - Real observed evaluation / read / write counters for the speculation gate

///|
/// Monotonic Int64 counter advancement guard (`SCR-025`, `SCR-027`, `SCR-028`).
/// Matches `proofs/crypto/crypto_kernels.mbt::advance_ticket_fence` statement-for-statement:
/// total over all `Int64` values, refuses negative counters and `Int64.max_value`
/// saturation (`9223372036854775807L`, never wraps), and otherwise strictly advances
/// `next == current + 1L > current`.
/// MIRROR_PROOF_SYMBOL proofs/crypto/crypto_kernels.mbt::advance_ticket_fence
pub fn advance_monotonic_counter_checked(current : Int64) -> (Bool, Int64) {
  if current < 0L || current == 9223372036854775807L {
    (false, current)
  } else {
    (true, current + 1L)
  }
}

///|
priv struct TicketReservation {
  ticket : WorkerTicket
  bytes : Int
  work_units : Int64
  peer_id : String
}

///|
priv struct ReadyEntry {
  attempt : SpeculativeAttempt
  bytes : Int
  work_units : Int64
  peer_id : String
}

///|
/// Computes canonical block identity over parent, profile, height, and ordered tx digests.
pub fn compute_block_id(
  parent_root : @ct.Digest32,
  profile_id : String,
  block_height : Int64,
  txs : Array[CheckedTx],
) -> @ct.Digest32 {
  let chunks : Array[Bytes] = [
    parent_root.to_bytes(),
    @utf8.encode(profile_id),
    u64_be_bytes(block_height),
    u32_be_bytes(txs.length()),
  ]
  for tx in txs {
    chunks.push(u32_be_bytes(tx.slot()))
    chunks.push(tx.payload_digest().to_bytes())
  }
  sha256_domain("selune.v030.block_id.v1", chunks)
}

///|
/// Computes canonical ordered receipt commitment over selected receipts.
pub fn compute_receipt_root(receipts : Array[TxReceipt]) -> @ct.Digest32 {
  let chunks : Array[Bytes] = [u32_be_bytes(receipts.length())]
  for r in receipts {
    chunks.push(u32_be_bytes(r.slot))
    chunks.push(@utf8.encode(r.tx_id))
    chunks.push(r.payload_digest.to_bytes())
    chunks.push(u32_be_bytes(r.outcome.wire_tag()))
    chunks.push(u32_be_bytes(r.error_code.code()))
    chunks.push(u64_be_bytes(r.gas_charged))
    chunks.push(r.result_bytes)
  }
  sha256_domain("selune.v030.receipt_root.v1", chunks)
}

///|
fn compute_seal_mac(
  seal_id : Int64,
  coordinator_id : Int64,
  block_id : @ct.Digest32,
  parent_root : @ct.Digest32,
  profile_id : String,
  block_height : Int64,
  state_root : @ct.Digest32,
  receipt_root : @ct.Digest32,
  total_gas : Int64,
  cursor : Int,
) -> @ct.Digest32 {
  sha256_domain("selune.v030.seal_authority_mac.v1", [
    u64_be_bytes(seal_id),
    u64_be_bytes(coordinator_id),
    block_id.to_bytes(),
    parent_root.to_bytes(),
    @utf8.encode(profile_id),
    u64_be_bytes(block_height),
    state_root.to_bytes(),
    receipt_root.to_bytes(),
    u64_be_bytes(total_gas),
    u32_be_bytes(cursor),
  ])
}

///|
fn find_crossing_step(
  remaining_block_gas : Int64,
  step_charges : Array[Int64],
) -> Int? {
  let mut acc = 0L
  for i = 0; i < step_charges.length(); i = i + 1 {
    match checked_add_nonneg_i64(acc, step_charges[i]) {
      None => return Some(i)
      Some(next) => {
        acc = next
        if acc > remaining_block_gas {
          return Some(i)
        }
      }
    }
  }
  None
}

///|
/// Ordered execution coordinator generic over `LedgerProfile`.
pub struct Coordinator[P] {
  priv coordinator_id : Int64
  priv profile : P
  priv precheck_ctx : PrecheckContext
  priv artifact_digest : @ct.Digest32
  priv block_id : @ct.Digest32
  priv durable_store : StateStore
  priv mut staged_store : StateStore
  priv txs : Array[CheckedTx]
  priv limits : SchedulerLimits
  priv mut cursor : Int
  priv mut staged_gas : Int64
  priv mut receipts : Array[TxReceipt]
  priv mut phase : CoordinatorPhase
  priv mut epoch : Int64
  priv mut next_ticket_id : Int64
  priv mut next_snapshot_id : Int64
  priv mut next_seal_id : Int64
  priv mut next_event_seq : Int64
  priv slot_attempt_seq : Map[Int, Int64]
  priv running : Map[Int64, TicketReservation]
  priv running_by_slot : Map[Int, Int64]
  priv ready : Map[Int, ReadyEntry]
  priv draining : Map[Int64, TicketReservation]
  priv operational_events : Array[OperationalEvent]
  priv mut reused_count : Int
  priv mut fallback_count : Int
  priv mut discarded_replies : Int
  priv mut actual_eval_calls : Int
  priv mut actual_state_reads : Int
  priv mut actual_state_writes : Int
  priv mut total_speculative_work : Int64
  priv mut total_inline_work : Int64
  priv mut peak_reserved_items : Int
  priv mut peak_reserved_bytes : Int
  priv mut peak_reserved_snapshots : Int
  priv mut peak_reserved_work : Int64
}

///|
/// Creates an ordered execution coordinator after verifying all `CheckedTx`
/// bindings match `precheck_ctx`, `profile`, `parent_store`, and slot ordinals.
pub fn[P : LedgerProfile] Coordinator::new(
  coordinator_id : Int64,
  profile : P,
  precheck_ctx : PrecheckContext,
  artifact_digest : @ct.Digest32,
  parent_store : StateStore,
  txs : Array[CheckedTx],
  limits : SchedulerLimits,
) -> Result[Coordinator[P], @ct.ProtocolErrorCode] {
  if profile.profile_id() != precheck_ctx.profile_id {
    return Err(@ct.ProtocolErrorCode::BoundaryMismatch)
  }
  if parent_store.state_root() != precheck_ctx.parent_root {
    return Err(@ct.ProtocolErrorCode::StaleParent)
  }
  if precheck_ctx.block_gas_cap < 0L {
    return Err(@ct.ProtocolErrorCode::InvalidEncoding)
  }
  for i = 0; i < txs.length(); i = i + 1 {
    let tx = txs[i]
    if tx.slot() != i {
      return Err(@ct.ProtocolErrorCode::InvalidFieldOrder)
    }
    if tx.chain_id() != precheck_ctx.chain_id ||
      tx.profile_id() != precheck_ctx.profile_id ||
      tx.verifier_id() != precheck_ctx.verifier_id {
      return Err(@ct.ProtocolErrorCode::BoundaryMismatch)
    }
    if tx.parent_root() != precheck_ctx.parent_root {
      return Err(@ct.ProtocolErrorCode::StaleParent)
    }
    if tx.block_height() != precheck_ctx.block_height {
      return Err(@ct.ProtocolErrorCode::BoundaryMismatch)
    }
    if tx.payload_bytes().length() > precheck_ctx.max_tx_bytes {
      return Err(@ct.ProtocolErrorCode::SizeLimitExceeded)
    }
    match precheck_ctx.suite_activation_height(tx.suite()) {
      None => return Err(@ct.ProtocolErrorCode::UnauthorizedOperation)
      Some(act_h) =>
        if precheck_ctx.block_height < act_h {
          return Err(@ct.ProtocolErrorCode::UnauthorizedOperation)
        }
    }
  }
  let safe_limits : SchedulerLimits = {
    ..limits,
    coordinator_reserved_slots: if limits.coordinator_reserved_slots < 1 {
      1
    } else {
      limits.coordinator_reserved_slots
    },
  }
  let block_id = compute_block_id(
    precheck_ctx.parent_root,
    precheck_ctx.profile_id,
    precheck_ctx.block_height,
    txs,
  )
  Ok({
    coordinator_id,
    profile,
    precheck_ctx,
    artifact_digest,
    block_id,
    durable_store: parent_store.clone(),
    staged_store: parent_store.clone(),
    txs: txs.copy(),
    limits: safe_limits,
    cursor: 0,
    staged_gas: 0L,
    receipts: [],
    phase: CoordinatorPhase::Applying,
    epoch: 0L,
    next_ticket_id: 1L,
    next_snapshot_id: 1L,
    next_seal_id: 1L,
    next_event_seq: 1L,
    slot_attempt_seq: Map([]),
    running: Map([]),
    running_by_slot: Map([]),
    ready: Map([]),
    draining: Map([]),
    operational_events: [],
    reused_count: 0,
    fallback_count: 0,
    discarded_replies: 0,
    actual_eval_calls: 0,
    actual_state_reads: 0,
    actual_state_writes: 0,
    total_speculative_work: 0L,
    total_inline_work: 0L,
    peak_reserved_items: 0,
    peak_reserved_bytes: 0,
    peak_reserved_snapshots: 0,
    peak_reserved_work: 0L,
  })
}

///|
fn[P] Coordinator::record_op_event(
  self : Coordinator[P],
  slot : Int,
  ticket_id : Int64,
  kind : OperationalEventKind,
  detail : String,
) -> Unit {
  let seq = self.next_event_seq
  let (seq_ok, next_seq) = advance_monotonic_counter_checked(seq)
  if seq_ok {
    self.next_event_seq = next_seq
  }
  self.operational_events.push({ seq, slot, ticket_id, kind, detail })
}

///|
pub fn[P] Coordinator::coordinator_id(self : Coordinator[P]) -> Int64 {
  self.coordinator_id
}

///|
pub fn[P] Coordinator::block_id(self : Coordinator[P]) -> @ct.Digest32 {
  self.block_id
}

///|
pub fn[P] Coordinator::cursor(self : Coordinator[P]) -> Int {
  self.cursor
}

///|
pub fn[P] Coordinator::tx_count(self : Coordinator[P]) -> Int {
  self.txs.length()
}

///|
pub fn[P] Coordinator::staged_gas(self : Coordinator[P]) -> Int64 {
  self.staged_gas
}

///|
pub fn[P] Coordinator::phase(self : Coordinator[P]) -> CoordinatorPhase {
  self.phase
}

///|
pub fn[P] Coordinator::epoch(self : Coordinator[P]) -> Int64 {
  self.epoch
}

///|
pub fn[P] Coordinator::receipts(self : Coordinator[P]) -> Array[TxReceipt] {
  self.receipts.copy()
}

///|
pub fn[P] Coordinator::staged_store_snapshot(
  self : Coordinator[P],
) -> StateStore {
  self.staged_store.clone()
}

///|
pub fn[P] Coordinator::durable_parent_snapshot(
  self : Coordinator[P],
) -> StateStore {
  self.durable_store.clone()
}

///|
pub fn[P] Coordinator::operational_events(
  self : Coordinator[P],
) -> Array[OperationalEvent] {
  self.operational_events.copy()
}

///|
pub fn[P] Coordinator::reused_count(self : Coordinator[P]) -> Int {
  self.reused_count
}

///|
pub fn[P] Coordinator::fallback_count(self : Coordinator[P]) -> Int {
  self.fallback_count
}

///|
pub fn[P] Coordinator::discarded_replies(self : Coordinator[P]) -> Int {
  self.discarded_replies
}

///|
pub fn[P] Coordinator::actual_eval_calls(self : Coordinator[P]) -> Int {
  self.actual_eval_calls
}

///|
pub fn[P] Coordinator::actual_state_reads(self : Coordinator[P]) -> Int {
  self.actual_state_reads
}

///|
pub fn[P] Coordinator::actual_state_writes(self : Coordinator[P]) -> Int {
  self.actual_state_writes
}

///|
pub fn[P] Coordinator::total_speculative_work(self : Coordinator[P]) -> Int64 {
  self.total_speculative_work
}

///|
pub fn[P] Coordinator::total_inline_work(self : Coordinator[P]) -> Int64 {
  self.total_inline_work
}

///|
pub fn[P] Coordinator::peak_reserved_items(self : Coordinator[P]) -> Int {
  self.peak_reserved_items
}

///|
pub fn[P] Coordinator::peak_reserved_bytes(self : Coordinator[P]) -> Int {
  self.peak_reserved_bytes
}

///|
pub fn[P] Coordinator::peak_reserved_snapshots(self : Coordinator[P]) -> Int {
  self.peak_reserved_snapshots
}

///|
pub fn[P] Coordinator::peak_reserved_work(self : Coordinator[P]) -> Int64 {
  self.peak_reserved_work
}

///|
pub fn[P] Coordinator::coordinator_reserved_slots(self : Coordinator[P]) -> Int {
  self.limits.coordinator_reserved_slots
}

///|
pub fn[P] Coordinator::running_count(self : Coordinator[P]) -> Int {
  self.running.length()
}

///|
pub fn[P] Coordinator::ready_count(self : Coordinator[P]) -> Int {
  self.ready.length()
}

///|
pub fn[P] Coordinator::draining_count(self : Coordinator[P]) -> Int {
  self.draining.length()
}

///|
pub fn[P] Coordinator::is_ticket_live(
  self : Coordinator[P],
  ticket_id : Int64,
) -> Bool {
  self.running.contains(ticket_id)
}

///|
pub fn[P] Coordinator::is_ticket_draining(
  self : Coordinator[P],
  ticket_id : Int64,
) -> Bool {
  self.draining.contains(ticket_id)
}

///|
pub fn[P] Coordinator::reserved_items(self : Coordinator[P]) -> Int {
  self.running.length() + self.ready.length() + self.draining.length()
}

///|
pub fn[P] Coordinator::reserved_snapshots(self : Coordinator[P]) -> Int {
  self.running.length() + self.ready.length() + self.draining.length()
}

///|
pub fn[P] Coordinator::reserved_bytes(self : Coordinator[P]) -> Int {
  let mut total = 0
  for _, r in self.running {
    total = total + r.bytes
  }
  for _, r in self.ready {
    total = total + r.bytes
  }
  for _, r in self.draining {
    total = total + r.bytes
  }
  total
}

///|
pub fn[P] Coordinator::reserved_work(self : Coordinator[P]) -> Int64 {
  let mut total = 0L
  for _, r in self.running {
    total = total + r.work_units
  }
  for _, r in self.ready {
    total = total + r.work_units
  }
  for _, r in self.draining {
    total = total + r.work_units
  }
  total
}

///|
pub fn[P] Coordinator::peer_reserved_items(
  self : Coordinator[P],
  peer_id : String,
) -> Int {
  let mut total = 0
  for _, r in self.running {
    if r.peer_id == peer_id {
      total = total + 1
    }
  }
  for _, r in self.ready {
    if r.peer_id == peer_id {
      total = total + 1
    }
  }
  for _, r in self.draining {
    if r.peer_id == peer_id {
      total = total + 1
    }
  }
  total
}

///|
pub fn[P] Coordinator::peer_reserved_bytes(
  self : Coordinator[P],
  peer_id : String,
) -> Int {
  let mut total = 0
  for _, r in self.running {
    if r.peer_id == peer_id {
      total = total + r.bytes
    }
  }
  for _, r in self.ready {
    if r.peer_id == peer_id {
      total = total + r.bytes
    }
  }
  for _, r in self.draining {
    if r.peer_id == peer_id {
      total = total + r.bytes
    }
  }
  total
}

///|
fn[P] Coordinator::update_peaks(self : Coordinator[P]) -> Unit {
  let items = self.reserved_items()
  let bytes = self.reserved_bytes()
  let snaps = self.reserved_snapshots()
  let work = self.reserved_work()
  if items > self.peak_reserved_items {
    self.peak_reserved_items = items
  }
  if bytes > self.peak_reserved_bytes {
    self.peak_reserved_bytes = bytes
  }
  if snaps > self.peak_reserved_snapshots {
    self.peak_reserved_snapshots = snaps
  }
  if work > self.peak_reserved_work {
    self.peak_reserved_work = work
  }
}

///|
/// Checks all `SCR-030` bounded worker invariants.
pub fn[P] Coordinator::check_budget_invariants(self : Coordinator[P]) -> Bool {
  if self.limits.coordinator_reserved_slots < 1 {
    return false
  }
  if self.reserved_items() > self.limits.max_items {
    return false
  }
  if self.reserved_bytes() > self.limits.max_bytes {
    return false
  }
  if self.reserved_snapshots() > self.limits.max_snapshots {
    return false
  }
  if self.reserved_work() > self.limits.max_work_units {
    return false
  }
  if self.running.length() != self.running_by_slot.length() {
    return false
  }
  for slot, tid in self.running_by_slot {
    if self.ready.contains(slot) {
      return false
    }
    if !self.running.contains(tid) {
      return false
    }
    if self.draining.contains(tid) {
      return false
    }
  }
  for slot, _ in self.ready {
    if slot < self.cursor {
      return false
    }
  }
  let peers : Map[String, Bool] = Map([])
  for _, r in self.running {
    peers[r.peer_id] = true
  }
  for _, r in self.ready {
    peers[r.peer_id] = true
  }
  for _, r in self.draining {
    peers[r.peer_id] = true
  }
  for peer, _ in peers {
    if self.peer_reserved_items(peer) > self.limits.max_per_peer_items {
      return false
    }
    if self.peer_reserved_bytes(peer) > self.limits.max_per_peer_bytes {
      return false
    }
  }
  true
}

///|
/// Dispatches a speculative worker for `slot`, enforcing item, byte, snapshot,
/// work, per-peer, producer-queue, and serial-only routing limits (`SCR-027`, `SCR-030`).
pub fn[P] Coordinator::dispatch_speculation(
  self : Coordinator[P],
  slot : Int,
  peer_id : String,
) -> Result[WorkerTicket, AdmissionDenial] {
  match self.phase {
    CoordinatorPhase::Applying => ()
    _ => return Err(AdmissionDenial::NotApplying)
  }
  if slot < 0 || slot >= self.txs.length() {
    return Err(AdmissionDenial::SlotOutOfRange)
  }
  if slot < self.cursor {
    return Err(AdmissionDenial::SlotAlreadyAdvanced)
  }
  if slot >= self.cursor + self.limits.max_producer_queue {
    return Err(AdmissionDenial::ProducerQueueLimit)
  }
  let tx = self.txs[slot]
  if tx.uses_range_or_global_read() {
    return Err(AdmissionDenial::SerialOnlySlot)
  }
  if self.running_by_slot.contains(slot) {
    return Err(AdmissionDenial::SlotAlreadyRunning)
  }
  if self.ready.contains(slot) {
    return Err(AdmissionDenial::SlotAlreadyReady)
  }
  let payload_len = tx.payload_bytes().length()
  let work_units = tx.work_units()
  if self.reserved_items() + 1 > self.limits.max_items {
    return Err(AdmissionDenial::GlobalItemLimit)
  }
  if self.reserved_snapshots() + 1 > self.limits.max_snapshots {
    return Err(AdmissionDenial::SnapshotLimit)
  }
  if self.reserved_bytes() + payload_len > self.limits.max_bytes {
    return Err(AdmissionDenial::GlobalByteLimit)
  }
  match checked_add_nonneg_i64(self.reserved_work(), work_units) {
    None => return Err(AdmissionDenial::WorkUnitLimit)
    Some(next_work) =>
      if next_work > self.limits.max_work_units {
        return Err(AdmissionDenial::WorkUnitLimit)
      }
  }
  if self.peer_reserved_items(peer_id) + 1 > self.limits.max_per_peer_items {
    return Err(AdmissionDenial::PerPeerItemLimit)
  }
  if self.peer_reserved_bytes(peer_id) + payload_len >
    self.limits.max_per_peer_bytes {
    return Err(AdmissionDenial::PerPeerByteLimit)
  }
  let ticket_id = self.next_ticket_id
  let (ticket_ok, next_ticket) = advance_monotonic_counter_checked(ticket_id)
  if !ticket_ok {
    return Err(AdmissionDenial::CounterSaturated)
  }
  let snapshot_id = self.next_snapshot_id
  let (snapshot_ok, next_snapshot) = advance_monotonic_counter_checked(
    snapshot_id,
  )
  if !snapshot_ok {
    return Err(AdmissionDenial::CounterSaturated)
  }
  let prev_attempt = self.slot_attempt_seq.get(slot).unwrap_or(0L)
  let (attempt_ok, attempt_id) = advance_monotonic_counter_checked(prev_attempt)
  if !attempt_ok {
    return Err(AdmissionDenial::CounterSaturated)
  }
  self.next_ticket_id = next_ticket
  self.next_snapshot_id = next_snapshot
  self.slot_attempt_seq[slot] = attempt_id
  let ticket : WorkerTicket = {
    ticket_id,
    coordinator_id: self.coordinator_id,
    block_id: self.block_id,
    parent_root: self.precheck_ctx.parent_root,
    profile_id: self.precheck_ctx.profile_id,
    artifact_digest: self.artifact_digest,
    stage: ExecutionStage::Speculate,
    slot,
    epoch: self.epoch,
    attempt_id,
    snapshot_id,
    work_units,
    payload_bytes: payload_len,
    peer_id,
  }
  let res : TicketReservation = {
    ticket,
    bytes: payload_len,
    work_units,
    peer_id,
  }
  self.running[ticket_id] = res
  self.running_by_slot[slot] = ticket_id
  self.update_peaks()
  Ok(ticket)
}

///|
/// Pure worker execution against the immutable parent snapshot (`durable_store`),
/// producing a package-abstract `WorkerReply` (`RB-23`).
pub fn[P : LedgerProfile] Coordinator::execute_worker(
  self : Coordinator[P],
  ticket : WorkerTicket,
) -> WorkerReply {
  let tx = self.txs[ticket.slot()]
  let (effect, observed_versions, eligibility, state_reads, state_writes) = evaluate_checked_tx(
    self.profile,
    tx,
    self.durable_store,
  )
  let attempt : SpeculativeAttempt = {
    slot: ticket.slot(),
    effect,
    observed_versions,
    eligibility,
    work_executed: tx.work_units(),
    state_reads,
    state_writes,
  }
  WorkerReply::internal_completed(ticket, attempt)
}

///|
/// Cancels a running speculative worker, holding its physical reservations in
/// `draining` until confirmed quiescence (`SCR-030`).
pub fn[P] Coordinator::cancel_worker(
  self : Coordinator[P],
  ticket : WorkerTicket,
) -> Bool {
  let tid = ticket.ticket_id()
  match self.running.get(tid) {
    None => false
    Some(res) => {
      self.running.remove(tid)
      self.running_by_slot.remove(res.ticket.slot())
      self.draining[tid] = res
      self.record_op_event(
        res.ticket.slot(),
        tid,
        OperationalEventKind::WorkerCancelled,
        "cancelled_holding_reservation_until_quiescence",
      )
      true
    }
  }
}

///|
/// Confirms physical quiescence for a draining worker, releasing its held
/// item/byte/snapshot/work/per-peer reservations (`SCR-030`).
pub fn[P] Coordinator::confirm_worker_quiescence(
  self : Coordinator[P],
  ticket : WorkerTicket,
) -> Bool {
  let tid = ticket.ticket_id()
  match self.draining.get(tid) {
    None => false
    Some(res) => {
      self.draining.remove(tid)
      self.record_op_event(
        res.ticket.slot(),
        tid,
        OperationalEventKind::QuiescenceConfirmed,
        "draining_worker_quiesced",
      )
      true
    }
  }
}

///|
/// Delivers a package-abstract `WorkerReply` with full `SCR-031` identity
/// fencing and `SCR-029` operational fault separation.
pub fn[P] Coordinator::deliver_reply(
  self : Coordinator[P],
  reply : WorkerReply,
) -> CompletionOutcome {
  let t = reply.ticket
  let tid = t.ticket_id()
  if t.coordinator_id() != self.coordinator_id {
    self.discarded_replies = self.discarded_replies + 1
    self.record_op_event(
      t.slot(),
      tid,
      OperationalEventKind::StaleReplyDiscarded,
      "wrong_coordinator",
    )
    return CompletionOutcome::Discarded(reason=DiscardReason::WrongCoordinator)
  }
  if t.block_id() != self.block_id {
    self.discarded_replies = self.discarded_replies + 1
    self.record_op_event(
      t.slot(),
      tid,
      OperationalEventKind::StaleReplyDiscarded,
      "wrong_block_id",
    )
    return CompletionOutcome::Discarded(reason=DiscardReason::WrongBlockId)
  }
  if reply.reply_parent_root != self.precheck_ctx.parent_root ||
    t.parent_root() != self.precheck_ctx.parent_root {
    self.discarded_replies = self.discarded_replies + 1
    self.record_op_event(
      t.slot(),
      tid,
      OperationalEventKind::StaleReplyDiscarded,
      "wrong_parent_root",
    )
    return CompletionOutcome::Discarded(reason=DiscardReason::WrongParentRoot)
  }
  if reply.reply_profile_id != self.precheck_ctx.profile_id ||
    t.profile_id() != self.precheck_ctx.profile_id {
    self.discarded_replies = self.discarded_replies + 1
    self.record_op_event(
      t.slot(),
      tid,
      OperationalEventKind::StaleReplyDiscarded,
      "wrong_profile_id",
    )
    return CompletionOutcome::Discarded(reason=DiscardReason::WrongProfileId)
  }
  if reply.reply_artifact_digest != self.artifact_digest ||
    t.artifact_digest() != self.artifact_digest {
    self.discarded_replies = self.discarded_replies + 1
    self.record_op_event(
      t.slot(),
      tid,
      OperationalEventKind::StaleReplyDiscarded,
      "wrong_artifact_digest",
    )
    return CompletionOutcome::Discarded(
      reason=DiscardReason::WrongArtifactDigest,
    )
  }
  if reply.reply_stage != ExecutionStage::Speculate ||
    t.stage() != ExecutionStage::Speculate {
    self.discarded_replies = self.discarded_replies + 1
    self.record_op_event(
      t.slot(),
      tid,
      OperationalEventKind::StaleReplyDiscarded,
      "wrong_stage",
    )
    return CompletionOutcome::Discarded(reason=DiscardReason::WrongStage)
  }
  match self.draining.get(tid) {
    Some(drained_res) => {
      if reply.reply_attempt_id != drained_res.ticket.attempt_id() {
        self.discarded_replies = self.discarded_replies + 1
        return CompletionOutcome::Discarded(
          reason=DiscardReason::WrongAttemptId,
        )
      }
      if reply.reply_epoch != drained_res.ticket.epoch() {
        self.discarded_replies = self.discarded_replies + 1
        return CompletionOutcome::Discarded(reason=DiscardReason::WrongEpoch)
      }
      if reply.reply_slot != drained_res.ticket.slot() {
        self.discarded_replies = self.discarded_replies + 1
        return CompletionOutcome::Discarded(reason=DiscardReason::WrongSlot)
      }
      self.draining.remove(tid)
      self.discarded_replies = self.discarded_replies + 1
      self.record_op_event(
        drained_res.ticket.slot(),
        tid,
        OperationalEventKind::QuiescenceConfirmed,
        "late_draining_reply_discarded_and_quiesced",
      )
      return CompletionOutcome::DrainedAndDiscarded(ticket_id=tid)
    }
    None => ()
  }
  if reply.reply_epoch != self.epoch || t.epoch() != self.epoch {
    self.discarded_replies = self.discarded_replies + 1
    self.record_op_event(
      t.slot(),
      tid,
      OperationalEventKind::StaleReplyDiscarded,
      "wrong_epoch",
    )
    return CompletionOutcome::Discarded(reason=DiscardReason::WrongEpoch)
  }
  if reply.reply_slot != t.slot() {
    self.discarded_replies = self.discarded_replies + 1
    self.record_op_event(
      t.slot(),
      tid,
      OperationalEventKind::StaleReplyDiscarded,
      "wrong_slot",
    )
    return CompletionOutcome::Discarded(reason=DiscardReason::WrongSlot)
  }
  let live = match self.running.get(tid) {
    None => {
      self.discarded_replies = self.discarded_replies + 1
      self.record_op_event(
        t.slot(),
        tid,
        OperationalEventKind::StaleReplyDiscarded,
        "unknown_or_already_consumed_ticket",
      )
      return CompletionOutcome::Discarded(
        reason=DiscardReason::UnknownOrConsumedTicket,
      )
    }
    Some(r) => r
  }
  if reply.reply_attempt_id != live.ticket.attempt_id() ||
    t.attempt_id() != live.ticket.attempt_id() {
    self.discarded_replies = self.discarded_replies + 1
    self.record_op_event(
      t.slot(),
      tid,
      OperationalEventKind::StaleReplyDiscarded,
      "wrong_attempt_id",
    )
    return CompletionOutcome::Discarded(reason=DiscardReason::WrongAttemptId)
  }
  self.running.remove(tid)
  self.running_by_slot.remove(live.ticket.slot())
  match reply.result {
    WorkerResult::Faulted(fault) => {
      let (ev_kind, hold_draining, detail) = match fault {
        WorkerFault::WallClockTimeout(elapsed_ms~) =>
          (
            OperationalEventKind::WallClockTimeout,
            true,
            "wall_clock_timeout_ms=" + elapsed_ms.to_string(),
          )
        WorkerFault::WorkerCrash(reason~) =>
          (OperationalEventKind::WorkerCrash, false, "worker_crash:" + reason)
        WorkerFault::ChannelDrop =>
          (OperationalEventKind::ChannelDrop, true, "channel_drop")
        WorkerFault::Cancelled =>
          (OperationalEventKind::WorkerCancelled, true, "worker_cancelled")
      }
      if hold_draining {
        self.draining[tid] = live
      }
      self.record_op_event(live.ticket.slot(), tid, ev_kind, detail)
      CompletionOutcome::OperationalFaultRecorded(
        slot=live.ticket.slot(),
        draining=hold_draining,
      )
    }
    WorkerResult::Completed(attempt) => {
      self.actual_eval_calls = self.actual_eval_calls + 1
      self.actual_state_reads = self.actual_state_reads + attempt.state_reads
      self.actual_state_writes = self.actual_state_writes + attempt.state_writes
      self.total_speculative_work = self.total_speculative_work +
        attempt.work_executed
      match self.phase {
        CoordinatorPhase::Applying =>
          if live.ticket.slot() < self.cursor {
            self.discarded_replies = self.discarded_replies + 1
            self.record_op_event(
              live.ticket.slot(),
              tid,
              OperationalEventKind::StaleReplyDiscarded,
              "slot_already_committed_inline",
            )
            CompletionOutcome::Discarded(
              reason=DiscardReason::SlotAlreadyCommitted,
            )
          } else {
            self.ready[live.ticket.slot()] = {
              attempt,
              bytes: live.bytes,
              work_units: live.work_units,
              peer_id: live.peer_id,
            }
            CompletionOutcome::BufferedReady(
              slot=live.ticket.slot(),
              reusable=attempt.eligibility == ReuseEligibility::Eligible,
            )
          }
        _ => {
          self.discarded_replies = self.discarded_replies + 1
          CompletionOutcome::Discarded(
            reason=DiscardReason::SlotAlreadyCommitted,
          )
        }
      }
    }
  }
}

///|
/// Hardened cursor validation (`SCR-024`, `SCR-027`, `RB-23`):
/// (a) `observed_versions` MUST cover EVERY key in `declared_reads` AND `declared_writes`
///     (plus `auth_dependency_keys`), and every version MUST match `staged`.
/// (b) EVERY write key in `effect.writes` MUST be strictly in `declared_writes`,
///     and non-`Applied` outcomes MUST carry empty writes.
/// (c) `effect.gas` MUST lie in `[min_tx_base_gas(tx), tx.tx_gas_limit()]` with
///     non-negative, overflow-free `step_charges`.
fn validate_attempt_against_staged(
  tx : CheckedTx,
  attempt : SpeculativeAttempt,
  staged : StateStore,
) -> FallbackReason? {
  if attempt.slot != tx.slot() {
    return Some(FallbackReason::InvalidAttemptEffect(detail="slot_mismatch"))
  }
  if attempt.eligibility != ReuseEligibility::Eligible {
    return Some(FallbackReason::IneligibleAttempt(attempt.eligibility))
  }
  let obs_map : Map[String, Int64] = Map([])
  for pair in attempt.observed_versions {
    let (k, v) = pair
    obs_map[k] = v
  }
  // RB-23(a): every declared read and declared write target MUST be covered!
  for k in tx.declared_reads() {
    if !obs_map.contains(k) {
      return Some(FallbackReason::MissingDeclaredDependency(key=k))
    }
  }
  for k in tx.declared_writes() {
    if !obs_map.contains(k) {
      return Some(FallbackReason::MissingDeclaredDependency(key=k))
    }
  }
  if tx.state_dependent_auth() {
    let auth_keys = tx.auth_dependency_keys()
    if auth_keys.is_empty() {
      return Some(
        FallbackReason::IneligibleAttempt(
          ReuseEligibility::IneligibleIncompleteAuthObservation,
        ),
      )
    }
    for auth_k in auth_keys {
      if !obs_map.contains(auth_k) {
        return Some(FallbackReason::MissingAuthDependency(key=auth_k))
      }
    }
  }
  // RB-23(b): every write in `effect.writes` MUST stay strictly inside `declared_writes`!
  let dw_map : Map[String, Bool] = Map([])
  for k in tx.declared_writes() {
    dw_map[k] = true
  }
  if attempt.effect.outcome != ProtocolOutcome::Applied &&
    !attempt.effect.writes.is_empty() {
    return Some(
      FallbackReason::InvalidAttemptEffect(detail="non_applied_has_writes"),
    )
  }
  for w in attempt.effect.writes {
    if !dw_map.contains(w.key) {
      return Some(FallbackReason::UndeclaredAttemptWrite(key=w.key))
    }
  }
  // RB-23(c): `effect.gas` MUST satisfy deterministic validated gas bounds!
  let min_gas = min_tx_base_gas(tx)
  if attempt.effect.gas < 0L {
    return Some(FallbackReason::InvalidAttemptGas(detail="negative_effect_gas"))
  }
  if attempt.effect.gas < min_gas {
    return Some(FallbackReason::InvalidAttemptGas(detail="below_min_base_gas"))
  }
  if attempt.effect.gas > tx.tx_gas_limit() {
    return Some(
      FallbackReason::InvalidAttemptGas(detail="exceeds_tx_gas_limit"),
    )
  }
  if attempt.effect.step_charges.is_empty() {
    return Some(FallbackReason::InvalidAttemptGas(detail="missing_step_charges"))
  }
  let mut step_sum = 0L
  for s in attempt.effect.step_charges {
    match checked_add_nonneg_i64(step_sum, s) {
      None =>
        return Some(
          FallbackReason::InvalidAttemptGas(detail="invalid_step_charge"),
        )
      Some(next) => step_sum = next
    }
  }
  if attempt.effect.outcome != ProtocolOutcome::OutOfGas &&
    step_sum != attempt.effect.gas {
    return Some(
      FallbackReason::InvalidAttemptGas(detail="step_sum_gas_mismatch"),
    )
  }
  // Verify every observed snapshot version against the current staged prefix
  for pair in attempt.observed_versions {
    let (k, expected_ver) = pair
    let actual_ver = staged.version_of(k)
    if actual_ver != expected_ver {
      return Some(
        FallbackReason::StaleVersionMismatch(
          key=k,
          expected=expected_ver,
          actual=actual_ver,
        ),
      )
    }
  }
  None
}

///|
/// Advances the ordered cursor by one slot using the coordinator's dedicated
/// reserved capacity (`SCR-024`, `SCR-028`, `SCR-029`, `SCR-030`, `RB-23`, `RB-25`).
pub fn[P : LedgerProfile] Coordinator::advance_cursor(
  self : Coordinator[P],
) -> AdvanceOutcome {
  match self.phase {
    CoordinatorPhase::Applying => ()
    _ => return AdvanceOutcome::BlockNotApplying
  }
  if self.cursor >= self.txs.length() {
    return AdvanceOutcome::BlockAlreadyComplete
  }
  let slot = self.cursor
  let tx = self.txs[slot]
  let mut reused = false
  let mut fallback_reason : FallbackReason = FallbackReason::NoReadyAttempt
  let selected_effect : TxEffect = match self.ready.get(slot) {
    Some(entry) => {
      self.ready.remove(slot)
      match
        validate_attempt_against_staged(tx, entry.attempt, self.staged_store) {
        None => {
          reused = true
          entry.attempt.effect
        }
        Some(reason) => {
          fallback_reason = reason
          let (eff, _, _, r_ops, w_ops) = evaluate_checked_tx(
            self.profile,
            tx,
            self.staged_store,
          )
          self.actual_eval_calls = self.actual_eval_calls + 1
          self.actual_state_reads = self.actual_state_reads + r_ops
          self.actual_state_writes = self.actual_state_writes + w_ops
          self.total_inline_work = self.total_inline_work + tx.work_units()
          eff
        }
      }
    }
    None => {
      fallback_reason = FallbackReason::NoReadyAttempt
      let (eff, _, _, r_ops, w_ops) = evaluate_checked_tx(
        self.profile,
        tx,
        self.staged_store,
      )
      self.actual_eval_calls = self.actual_eval_calls + 1
      self.actual_state_reads = self.actual_state_reads + r_ops
      self.actual_state_writes = self.actual_state_writes + w_ops
      self.total_inline_work = self.total_inline_work + tx.work_units()
      eff
    }
  }
  // SCR-029 + RB-25: checked non-negative gas charging against exact block cap.
  let remaining_block_gas = self.precheck_ctx.block_gas_cap - self.staged_gas
  let next_total = match
    checked_add_nonneg_i64(self.staged_gas, selected_effect.gas) {
    None => {
      self.phase = CoordinatorPhase::Rejected(@ct.ProtocolErrorCode::OutOfGas)
      self.ready.clear()
      return AdvanceOutcome::BlockRejectedOverGas(
        slot~,
        required_total=I64_MAX,
        block_gas_cap=self.precheck_ctx.block_gas_cap,
        crossing_step=find_crossing_step(
          remaining_block_gas,
          selected_effect.step_charges,
        ),
      )
    }
    Some(t) => t
  }
  if next_total > self.precheck_ctx.block_gas_cap {
    let crossing = find_crossing_step(
      remaining_block_gas,
      selected_effect.step_charges,
    )
    self.phase = CoordinatorPhase::Rejected(@ct.ProtocolErrorCode::OutOfGas)
    self.ready.clear()
    return AdvanceOutcome::BlockRejectedOverGas(
      slot~,
      required_total=next_total,
      block_gas_cap=self.precheck_ctx.block_gas_cap,
      crossing_step=crossing,
    )
  }
  self.staged_store.apply_writes(selected_effect.writes)
  self.staged_gas = next_total
  let receipt : TxReceipt = {
    slot,
    tx_id: tx.tx_id(),
    payload_digest: tx.payload_digest(),
    outcome: selected_effect.outcome,
    error_code: selected_effect.error_code,
    gas_charged: selected_effect.gas,
    result_bytes: selected_effect.result_bytes,
  }
  self.receipts.push(receipt)
  self.cursor = slot + 1
  if reused {
    self.reused_count = self.reused_count + 1
    AdvanceOutcome::AdvancedReused(slot~, receipt~)
  } else {
    self.fallback_count = self.fallback_count + 1
    AdvanceOutcome::AdvancedInlineFallback(
      slot~,
      receipt~,
      reason=fallback_reason,
    )
  }
}

///|
/// Simulates a coordinator crash & restart (`crypto_concurrency.qnt::crash`).
pub fn[P] Coordinator::crash_restart(self : Coordinator[P]) -> Unit {
  match self.phase {
    CoordinatorPhase::Sealed => return
    _ => ()
  }
  self.staged_store = self.durable_store.clone()
  self.cursor = 0
  self.staged_gas = 0L
  self.receipts = []
  for tid, res in self.running {
    self.draining[tid] = res
  }
  self.running.clear()
  self.running_by_slot.clear()
  self.ready.clear()
  let (epoch_ok, next_epoch) = advance_monotonic_counter_checked(self.epoch)
  if !epoch_ok {
    // Fail closed on Int64.max_value epoch saturation: permanently halt/fence
    // the coordinator instead of wrapping epoch to Int64.min_value.
    self.phase = CoordinatorPhase::Rejected(@ct.ProtocolErrorCode::StaleTicket)
    self.record_op_event(
      -1,
      0L,
      OperationalEventKind::CoordinatorRestart,
      "epoch_saturated_halted=" + self.epoch.to_string(),
    )
    return
  }
  self.phase = CoordinatorPhase::Applying
  self.epoch = next_epoch
  self.record_op_event(
    -1,
    0L,
    OperationalEventKind::CoordinatorRestart,
    "epoch=" + self.epoch.to_string(),
  )
}

///|
/// Seals a fully applied block into a package-abstract `SealedBlock` (`SCR-025`).
pub fn[P] Coordinator::seal(
  self : Coordinator[P],
) -> Result[SealedBlock, @ct.ProtocolErrorCode] {
  match self.phase {
    CoordinatorPhase::Applying => ()
    CoordinatorPhase::Rejected(code) => return Err(code)
    CoordinatorPhase::Sealed => return Err(@ct.ProtocolErrorCode::StaleTicket)
  }
  if self.cursor != self.txs.length() {
    return Err(@ct.ProtocolErrorCode::BoundaryMismatch)
  }
  if self.staged_gas > self.precheck_ctx.block_gas_cap {
    return Err(@ct.ProtocolErrorCode::OutOfGas)
  }
  let seal_id = self.next_seal_id
  let (seal_ok, next_seal) = advance_monotonic_counter_checked(seal_id)
  if !seal_ok {
    self.phase = CoordinatorPhase::Rejected(@ct.ProtocolErrorCode::StaleTicket)
    self.ready.clear()
    return Err(@ct.ProtocolErrorCode::StaleTicket)
  }
  self.next_seal_id = next_seal
  let state_root = self.staged_store.state_root()
  let receipt_root = compute_receipt_root(self.receipts)
  let seal_mac = compute_seal_mac(
    seal_id,
    self.coordinator_id,
    self.block_id,
    self.precheck_ctx.parent_root,
    self.precheck_ctx.profile_id,
    self.precheck_ctx.block_height,
    state_root,
    receipt_root,
    self.staged_gas,
    self.cursor,
  )
  self.phase = CoordinatorPhase::Sealed
  self.ready.clear()
  Ok({
    seal_id,
    coordinator_id: self.coordinator_id,
    block_id: self.block_id,
    parent_root: self.precheck_ctx.parent_root,
    profile_id: self.precheck_ctx.profile_id,
    block_height: self.precheck_ctx.block_height,
    state_root,
    receipt_root,
    total_gas: self.staged_gas,
    block_gas_cap: self.precheck_ctx.block_gas_cap,
    cursor: self.cursor,
    receipts: self.receipts.copy(),
    final_store: self.staged_store.clone(),
    seal_mac,
  })
}
