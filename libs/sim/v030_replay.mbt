///|
/// Selune v0.3.0 Deterministic Typed-Effect Simulator & Versioned Replay Engine
/// (`SCR-014`, `SCR-015`, `SCR-018`, `SCR-032`, `SCR-033`, `RB-26`).
///
/// End-to-end production-path simulation harness:
/// - Drives REAL Ed25519-signed `AccountProfile` transactions (`@cexec.make_account_raw_tx`),
///   REAL `@cexec.public_precheck_parallel_lanes`, REAL `@cexec.Coordinator`,
///   REAL `@cexec.BlockWriter::with_adapter` (with ZERO public fault flags on `BlockWriter`),
///   REAL `@cexec.StateStore`, and REAL `@cstore.AuthenticatedStore` (depth-256 SHA-256 SMT).
/// - Injects storage/crash/lost-ack/SQLITE_BUSY faults strictly at the
///   `@cexec.DurableStorageAdapter` boundary via `SimDurableStorageAdapter`.
/// - Verifies BOTH `@cexec.serial_reference_fold` observable parity AND depth-256 SMT
///   state root + inclusion/non-inclusion proof parity on every committed block and recovery.
/// - Separates scheduler vs per-actor PRNG streams (`DualStreamRng`), supports versioned
///   canonical JSON replay files, ddmin schedule minimization preserving exact
///   `FailureIdentity`, and exact first-divergent-event detection.

///|
pub const V030_REPLAY_FORMAT_VERSION : Int = 1

///|
pub const V030_SCHEDULER_FORMAT_VERSION : Int = 1

///|
pub const V030_TRACE_FORMAT_VERSION : Int = 1

///|
/// Separate deterministic PRNG streams for scheduler decisions vs per-actor entropy (`SCR-014`).
pub struct DualStreamRng {
  master_seed : UInt64
  scheduler : SimRng
  priv actors : Map[Int, SimRng]
}

///|
pub fn DualStreamRng::new(master_seed : UInt64) -> DualStreamRng {
  let sched_seed = splitmix64_mix(master_seed ^ 0x5343484544554C45UL)
  { master_seed, scheduler: SimRng::new(sched_seed), actors: Map([]) }
}

///|
/// Return the dedicated scheduler PRNG stream (isolated from all actor draws).
pub fn DualStreamRng::scheduler_rng(self : DualStreamRng) -> SimRng {
  self.scheduler
}

///|
/// Return or lazily initialize the isolated PRNG stream for `actor_id`.
/// Never perturbs `self.scheduler` or any other actor's stream.
pub fn DualStreamRng::actor_rng(self : DualStreamRng, actor_id : Int) -> SimRng {
  match self.actors.get(actor_id) {
    Some(r) => r
    None => {
      let actor_seed = splitmix64_mix(
        self.master_seed ^
        0x4143544F525F524EUL ^
        splitmix64_mix(actor_id.to_uint64()),
      )
      let r = SimRng::new(actor_seed)
      self.actors[actor_id] = r
      r
    }
  }
}

///|
pub fn DualStreamRng::scheduler_draws(self : DualStreamRng) -> UInt64 {
  self.scheduler.draw_count()
}

///|
pub fn DualStreamRng::actor_draws(self : DualStreamRng, actor_id : Int) -> UInt64 {
  match self.actors.get(actor_id) {
    Some(r) => r.draw_count()
    None => 0UL
  }
}

///|
/// Configured bounds for every simulated queue (`SCR-015`).
#derive(Eq, Debug)
pub(all) struct QueueBoundsConfig {
  max_net_inflight : Int
  max_disk_pending : Int
  max_timers : Int
  max_commit_queue : Int
}

///|
pub fn QueueBoundsConfig::default_v030() -> QueueBoundsConfig {
  {
    max_net_inflight: 64,
    max_disk_pending: 32,
    max_timers: 32,
    max_commit_queue: 16,
  }
}

///|
/// Explicit liveness assumptions: eventual progress is asserted ONLY when all
/// required environmental assumptions hold (`SCR-015`).
#derive(Eq, Debug)
pub(all) struct LivenessAssumptions {
  assume_partitions_heal : Bool
  assume_stalls_clear : Bool
  max_quiescence_steps : Int
}

///|
pub fn LivenessAssumptions::default_safety_only() -> LivenessAssumptions {
  {
    assume_partitions_heal: false,
    assume_stalls_clear: false,
    max_quiescence_steps: 32,
  }
}

///|
pub fn LivenessAssumptions::eventual_progress() -> LivenessAssumptions {
  {
    assume_partitions_heal: true,
    assume_stalls_clear: true,
    max_quiescence_steps: 32,
  }
}

///|
/// Crash / fault injection points along the journal -> sync -> publish -> ack pipeline (`SCR-015`, `SCR-032`).
#derive(Eq, Debug)
pub(all) enum ReplayCrashStage {
  NoCrash
  BeforeJournal
  AfterJournalBeforeSync
  TornJournal
  SyncFailure
  TransientBusy
  AfterSyncBeforePublish
  AfterPublishBeforeAck
  AfterAck
}

///|
/// Executable deterministic schedule step (fully serializable inside a versioned `ReplayFile`).
#derive(Eq, Debug)
pub(all) enum ScheduledStep {
  AdvanceClock(Int64)
  ScheduleTimer(Int, Int, Int64, String)
  CancelTimer(Int, Int)
  ActorDrawEntropy(Int, String)
  SendNet(Int, Int, String, Int64)
  InjectPartition(Int, Int, Bool)
  InjectDuplicateNet(Int)
  InjectByzantineNet(Int, String)
  InjectQueueStall(Bool)
  SubmitCommit(Int, Int, String)
  CancelCommit(Int, Int)
  FlushCommit(Int, ReplayCrashStage)
  ExecSpeculativeBlock(Int, Int, String, String, ReplayCrashStage)
  StageDelayedDiskWrite(Int, Int, String, Int64)
  RecoverNode(Int)
  DeliverDueStep
  CheckLiveness
}

///|
/// Typed effect operations recorded in the normalized canonical trace (`SCR-014`).
#derive(Eq, Debug)
pub(all) enum TypedEffectOp {
  ClockAdvance(Int64)
  TimerSchedule(Int, Int64, String)
  TimerFire(Int, String)
  TimerCancel(Int, Bool)
  EntropyDraw(String, UInt64)
  NetSend(Int, Int, Int, String, Int64)
  NetDeliver(Int, Int, Int, String)
  NetDrop(Int, String)
  NetDuplicate(Int, Int)
  NetPartition(Int, Int, Bool)
  DiskWrite(Int, String, Bool)
  DiskSync(Int)
  DiskTornWrite(Int)
  QueueSubmit(Int, Int)
  QueueBackpressure(String, Int, Int)
  QueueCancel(Int, Bool)
  ExecPrecheck(Int, Int, Int)
  ExecCoordinatorFault(Int, String, Int)
  CommitPublish(Int, String, Int)
  CommitIdempotentRetry(Int, String)
  NodeCrash(String)
  NodeRecover(String)
  LivenessCheck(Bool, String)
  InvariantCheck(String, Bool, String)
}

///|
#derive(Eq, Debug)
pub(all) struct TypedEffectEvent {
  seq : Int
  time_ms : Int64
  actor_id : Int
  op : TypedEffectOp
}

///|
/// Stable failure identity preserved across schedule minimization (`SCR-014`).
#derive(Eq, Debug)
pub(all) struct FailureIdentity {
  invariant_id : String
  error_class : String
  actor_id : Int
}

///|
#derive(Eq, Debug)
pub(all) enum ReplayInvariantVerdict {
  Passed
  Failed(FailureIdentity)
}

///|
/// Controlled fault/bug mutants for verifying invariant detection, minimization,
/// and exact first-divergent-event reporting.
#derive(Eq, Debug)
pub(all) enum ReplayMutant {
  Clean
  BypassQueueBound
  DoubleApplyOnRetry
  LeakSlotOnCancel
  CorruptRootOnTornWrite
  DivergeAtEvent(Int)
}

///|
/// Canonical normalized replay trace and cryptographic digest (`SCR-014`).
#derive(Eq, Debug)
pub(all) struct NormalizedTrace {
  trace_version : Int
  events : Array[TypedEffectEvent]
  canonical_lines : Array[String]
  trace_digest : String
  verdict : ReplayInvariantVerdict
  first_failing_event : Int?
}

///|
/// Exact pinpointing of the first event where two normalized traces diverge (`SCR-014`, `SCR-033`).
#derive(Eq, Debug)
pub(all) struct TraceDivergence {
  event_index : Int
  expected_event : String
  actual_event : String
  common_prefix_digest : String
  expected_trace_digest : String
  actual_trace_digest : String
  verdict_mismatch : Bool
}

///|
/// Versioned deterministic replay file (`SCR-014`).
#derive(Eq, Debug)
pub(all) struct ReplayFile {
  format_version : Int
  scheduler_version : Int
  trace_version : Int
  scenario : String
  master_seed : UInt64
  bounds : QueueBoundsConfig
  liveness : LivenessAssumptions
  schedule : Array[ScheduledStep]
  minimized_schedule : Array[ScheduledStep]?
  expected_verdict : ReplayInvariantVerdict?
  expected_trace_digest : String?
}

///|
/// Full result of executing a versioned `ReplayFile` against REAL `@cexec` and `@cstore`.
#derive(Eq, Debug)
pub(all) struct ReplayRunResult {
  trace : NormalizedTrace
  final_time_ms : Int64
  committed_blocks : Int
  committed_root_hex : String
  execution_state_root_hex : String
  writer_apply_count : Int
  ed25519_verifications : Int
  serial_parity_checks : Int
  max_net_observed : Int
  max_disk_observed : Int
  max_timers_observed : Int
  max_commit_queue_observed : Int
  scheduler_draws : UInt64
  divergence_vs_expected : TraceDivergence?
}

///|
/// Result of minimizing a failing schedule while preserving exact `FailureIdentity` (`SCR-014`).
#derive(Eq, Debug)
pub(all) struct MinimizationResult {
  original_len : Int
  minimized_len : Int
  preserved_failure : FailureIdentity
  attempts : Int
  minimized_file : ReplayFile
  minimized_trace : NormalizedTrace
}

///|
/// Fault-injecting `DurableStorageAdapter` bridging `@cexec.BlockWriter` directly
/// onto `@cstore.AuthenticatedStore` (depth-256 SHA-256 SMT) and `@cexec.StateStore` (`RB-26`).
pub struct SimDurableStorageAdapter {
  auth_store : @cstore.AuthenticatedStore
  priv mut state_store : @cexec.StateStore
  priv mut root : @ct.Digest32
  priv mut receipt_root : @ct.Digest32
  priv mut block_id : @ct.Digest32?
  priv mut cursor : Int
  priv mut seq : Int64
  priv mut applies : Int
  priv committed : Map[String, @cexec.CommittedBlock]
  priv mut next_crash_point : @cstore.CrashPoint
  priv mut smt_cursor : Int64
  priv bypass_idempotency_mutant : Bool
  priv corrupt_on_torn_mutant : Bool
  priv mut pending_torn_corrupt : Bool
  priv mut smt_root_corrupted : Bool
}

///|
/// Construct a `SimDurableStorageAdapter` initialized with `genesis_store` and mirrored
/// atomically into a fresh depth-256 SHA-256 `@cstore.AuthenticatedStore`.
pub fn SimDurableStorageAdapter::new(
  genesis_store : @cexec.StateStore,
  bypass_idempotency_mutant? : Bool = false,
  corrupt_on_torn_mutant? : Bool = false,
) -> SimDurableStorageAdapter {
  let auth_store = @cstore.AuthenticatedStore::new()
  let entries = genesis_store.keys_with_prefix("")
  let muts : Array[@cstore.StateMutation] = []
  for pair in entries {
    muts.push(@cstore.StateMutation::Put(v030_utf8_encode(pair.0), pair.1))
  }
  if !muts.is_empty() {
    let g_head = auth_store.head()
    let g_req : @cstore.BlockPublicationRequest = {
      block_id: @cstore.sha256_utf8("selune.v030.sim.genesis_accounts"),
      parent_root: g_head.state_root,
      parent_height: g_head.height,
      mutations: muts,
      expected_state_root: None,
      receipt_commitment: @cexec.compute_receipt_root([]),
      cursor: 1L,
    }
    let _ = auth_store.publish_block(g_req)
  }
  {
    auth_store,
    state_store: genesis_store.clone(),
    root: genesis_store.state_root(),
    receipt_root: @cexec.compute_receipt_root([]),
    block_id: None,
    cursor: 0,
    seq: 0L,
    applies: 0,
    committed: Map([]),
    next_crash_point: @cstore.CrashPoint::None,
    smt_cursor: 2L,
    bypass_idempotency_mutant,
    corrupt_on_torn_mutant,
    pending_torn_corrupt: false,
    smt_root_corrupted: false,
  }
}

///|
/// Arm a one-shot storage-boundary fault injected on the next `atomic_commit` call.
pub fn SimDurableStorageAdapter::arm_crash_point(
  self : SimDurableStorageAdapter,
  cp : @cstore.CrashPoint,
) -> Unit {
  self.next_crash_point = cp
}

///|
/// Current authenticated depth-256 SHA-256 SMT root from `@cstore.AuthenticatedStore`.
pub fn SimDurableStorageAdapter::smt_root(
  self : SimDurableStorageAdapter,
) -> @ct.Digest32 {
  self.auth_store.current_root()
}

///|
/// Check whether `block_id` is already durably committed inside this adapter.
pub fn SimDurableStorageAdapter::has_committed(
  self : SimDurableStorageAdapter,
  block_id : @ct.Digest32,
) -> Bool {
  self.committed.contains(block_id.to_hex())
}

///|
/// Recover after an injected storage crash by calling `@cstore.AuthenticatedStore::recover_after_crash`
/// and verifying full depth-256 SMT + `StateStore` integrity (`SCR-015`, `SCR-018`, `SCR-032`).
pub fn SimDurableStorageAdapter::recover_after_crash(
  self : SimDurableStorageAdapter,
) -> Result[(@cstore.RecoveryReport, @ct.Digest32), String] {
  if self.pending_torn_corrupt && self.corrupt_on_torn_mutant {
    self.pending_torn_corrupt = false
    self.smt_root_corrupted = true
    return Err("mutant corrupted committed SMT root from torn journal")
  }
  self.pending_torn_corrupt = false
  let report = match self.auth_store.recover_after_crash() {
    Ok(r) => r
    Err(code) =>
      return Err("auth_store recovery failed: " + @debug.to_string(code))
  }
  match self.verify_smt_state_parity(self.state_store) {
    Ok(smt_root) => Ok((report, smt_root))
    Err(msg) => Err(msg)
  }
}

///|
/// Independently rebuild a depth-256 SHA-256 SMT from `expected_store` and verify:
/// 1. `expected_store.state_root() == self.root`
/// 2. `expected_smt.root() == self.auth_store.current_root()`
/// 3. Every live key passes `read_verified` + `verify_smt_proof` against `smt_root`
/// 4. An absent sentinel key passes non-inclusion proof verification against `smt_root`
pub fn SimDurableStorageAdapter::verify_smt_state_parity(
  self : SimDurableStorageAdapter,
  expected_store : @cexec.StateStore,
) -> Result[@ct.Digest32, String] {
  if self.smt_root_corrupted {
    return Err("SMT root marked corrupted by mutant")
  }
  if expected_store.state_root() != self.root {
    return Err("durable StateStore root disagrees with expected execution root")
  }
  let smt_root = self.auth_store.current_root()
  let ref_tree = @cstore.SparseMerkleTree::empty()
  let entries = expected_store.keys_with_prefix("")
  for pair in entries {
    let k_bytes = v030_utf8_encode(pair.0)
    let _ = ref_tree.put(k_bytes, pair.1)
  }
  if ref_tree.root() != smt_root {
    return Err("depth-256 SMT root disagrees with independent serial reference SMT")
  }
  for pair in entries {
    let k_bytes = v030_utf8_encode(pair.0)
    match self.auth_store.read_verified(k_bytes) {
      Ok((Some(val), proof)) => {
        if !@cstore.bytes_eq_ct(val, pair.1) {
          return Err("SMT value mismatch for key " + pair.0)
        }
        match @cstore.verify_smt_proof(smt_root, proof) {
          Ok(Some(v2)) =>
            if !@cstore.bytes_eq_ct(v2, pair.1) {
              return Err("SMT proof value mismatch for key " + pair.0)
            }
          _ => return Err("SMT inclusion proof failed for key " + pair.0)
        }
      }
      _ => return Err("SMT verified read missing live key " + pair.0)
    }
  }
  // Also verify non-inclusion proof for a sentinel absent key against trusted smt_root
  let absent_key = b"acct:__absent_sentinel__"
  match self.auth_store.read_verified(absent_key) {
    Ok((None, non_proof)) =>
      match @cstore.verify_smt_proof(smt_root, non_proof) {
        Ok(None) => Ok(smt_root)
        _ => Err("SMT non-inclusion proof verification failed")
      }
    _ => Err("expected absent sentinel key to return None")
  }
}

///|
fn diff_state_stores_to_mutations(
  prev_store : @cexec.StateStore,
  next_store : @cexec.StateStore,
) -> Array[@cstore.StateMutation] {
  let out : Array[@cstore.StateMutation] = []
  let prev_entries = prev_store.keys_with_prefix("")
  let next_entries = next_store.keys_with_prefix("")
  let next_map : Map[String, Bytes] = Map([])
  for pair in next_entries {
    next_map[pair.0] = pair.1
  }
  for pair in prev_entries {
    if !next_map.contains(pair.0) {
      out.push(@cstore.StateMutation::Delete(v030_utf8_encode(pair.0)))
    }
  }
  for pair in next_entries {
    match prev_store.get(pair.0) {
      Some(old_v) =>
        if !@cstore.bytes_eq_ct(old_v, pair.1) {
          out.push(
            @cstore.StateMutation::Put(v030_utf8_encode(pair.0), pair.1),
          )
        }
      None =>
        out.push(@cstore.StateMutation::Put(v030_utf8_encode(pair.0), pair.1))
    }
  }
  out
}

///|
pub impl @cexec.DurableStorageAdapter for SimDurableStorageAdapter with durable_root(
  self,
) {
  self.root
}

///|
pub impl @cexec.DurableStorageAdapter for SimDurableStorageAdapter with durable_receipt_root(
  self,
) {
  self.receipt_root
}

///|
pub impl @cexec.DurableStorageAdapter for SimDurableStorageAdapter with durable_block_id(
  self,
) {
  self.block_id
}

///|
pub impl @cexec.DurableStorageAdapter for SimDurableStorageAdapter with durable_cursor(
  self,
) {
  self.cursor
}

///|
pub impl @cexec.DurableStorageAdapter for SimDurableStorageAdapter with commit_seq(
  self,
) {
  self.seq
}

///|
pub impl @cexec.DurableStorageAdapter for SimDurableStorageAdapter with apply_count(
  self,
) {
  self.applies
}

///|
pub impl @cexec.DurableStorageAdapter for SimDurableStorageAdapter with pinned_snapshot(
  self,
) {
  self.state_store.clone()
}

///|
pub impl @cexec.DurableStorageAdapter for SimDurableStorageAdapter with lookup_committed(
  self,
  bid_hex,
) {
  if self.bypass_idempotency_mutant {
    return None
  }
  self.committed.get(bid_hex)
}

///|
pub impl @cexec.DurableStorageAdapter for SimDurableStorageAdapter with atomic_commit(
  self,
  committed,
  next_store,
) {
  let cp = self.next_crash_point
  self.next_crash_point = @cstore.CrashPoint::None
  let head = self.auth_store.head()
  let mutations = diff_state_stores_to_mutations(self.state_store, next_store)
  let req : @cstore.BlockPublicationRequest = {
    block_id: committed.block_id(),
    parent_root: head.state_root,
    parent_height: head.height,
    mutations,
    expected_state_root: None,
    receipt_commitment: committed.receipt_root(),
    cursor: self.smt_cursor,
  }
  self.smt_cursor = self.smt_cursor + 1L
  match self.auth_store.publish_block(req, crash_point=cp) {
    Ok(@cstore.PublishOutcome::Committed(_)) => {
      self.seq = committed.commit_seq()
      self.state_store = next_store.clone()
      self.root = committed.state_root()
      self.receipt_root = committed.receipt_root()
      self.block_id = Some(committed.block_id())
      self.cursor = committed.cursor()
      self.applies = self.applies + 1
      self.committed[committed.block_id().to_hex()] = committed
      @cexec.AdapterCommitResult::Committed
    }
    Ok(@cstore.PublishOutcome::IdempotentAlreadyCommitted(_)) =>
      @cexec.AdapterCommitResult::Committed
    Err(@cstore.PublishFailure::LostSuccessAck(_, _)) => {
      // Durable commit succeeded in auth_store before ack was lost
      self.seq = committed.commit_seq()
      self.state_store = next_store.clone()
      self.root = committed.state_root()
      self.receipt_root = committed.receipt_root()
      self.block_id = Some(committed.block_id())
      self.cursor = committed.cursor()
      self.applies = self.applies + 1
      self.committed[committed.block_id().to_hex()] = committed
      @cexec.AdapterCommitResult::LostAckAfterCommit
    }
    Err(@cstore.PublishFailure::BusyActiveTransaction(detail)) =>
      @cexec.AdapterCommitResult::TransientBusy(detail)
    Err(@cstore.PublishFailure::SyncFailed(detail)) =>
      @cexec.AdapterCommitResult::SyncFailure(detail)
    Err(@cstore.PublishFailure::CrashedBeforePublish(c_pt, detail)) => {
      if c_pt == @cstore.CrashPoint::TornJournalWrite {
        self.pending_torn_corrupt = true
      }
      @cexec.AdapterCommitResult::CrashBeforeWrite(detail)
    }
    Err(@cstore.PublishFailure::Rejected(_, detail)) =>
      @cexec.AdapterCommitResult::CrashBeforeWrite(detail)
    Err(@cstore.PublishFailure::Cancelled(detail)) =>
      @cexec.AdapterCommitResult::CrashBeforeWrite(detail)
  }
}

///|
fn map_crash_stage_to_point(stage : ReplayCrashStage) -> @cstore.CrashPoint {
  match stage {
    NoCrash => @cstore.CrashPoint::None
    BeforeJournal => @cstore.CrashPoint::BeforeJournalWrite
    AfterJournalBeforeSync => @cstore.CrashPoint::AfterJournalWriteBeforeSync
    TornJournal => @cstore.CrashPoint::TornJournalWrite
    SyncFailure => @cstore.CrashPoint::SyncError
    TransientBusy => @cstore.CrashPoint::SqliteBusyActiveTx
    AfterSyncBeforePublish => @cstore.CrashPoint::AfterSyncBeforePublish
    AfterPublishBeforeAck => @cstore.CrashPoint::AfterPublishBeforeAck
    AfterAck => @cstore.CrashPoint::AfterAck
  }
}

///|
fn v030_utf8_encode(text : String) -> Bytes {
  let out : Array[Byte] = []
  for ch in text {
    let cp = ch.to_int()
    if cp < 0x80 {
      out.push(cp.to_byte())
    } else if cp < 0x800 {
      out.push((0xC0 | (cp >> 6)).to_byte())
      out.push((0x80 | (cp & 0x3F)).to_byte())
    } else if cp < 0x10000 {
      out.push((0xE0 | (cp >> 12)).to_byte())
      out.push((0x80 | ((cp >> 6) & 0x3F)).to_byte())
      out.push((0x80 | (cp & 0x3F)).to_byte())
    } else {
      out.push((0xF0 | (cp >> 18)).to_byte())
      out.push((0x80 | ((cp >> 12) & 0x3F)).to_byte())
      out.push((0x80 | ((cp >> 6) & 0x3F)).to_byte())
      out.push((0x80 | (cp & 0x3F)).to_byte())
    }
  }
  Bytes::from_array(out)
}

///|
fn v030_sha256_hex(text : String) -> String {
  @crypto.bytes_to_hex_string(@crypto.sha256(v030_utf8_encode(text)))
}

///|
fn v030_hash_lines(lines : Array[String], count : Int) -> String {
  let sb = StringBuilder(capacity=count * 64 + 32)
  sb.write_string("selune.v030.trace.v")
  sb.write_string(V030_TRACE_FORMAT_VERSION.to_string())
  sb.write_char('\n')
  let lim = if count < lines.length() { count } else { lines.length() }
  for i = 0; i < lim; i = i + 1 {
    sb.write_string(lines[i])
    sb.write_char('\n')
  }
  "sha256:" + v030_sha256_hex(sb.to_string())
}

///|
fn v030_u64_to_hex(v : UInt64) -> String {
  let lut = "0123456789abcdef"
  let sb = StringBuilder(capacity=16)
  for i = 0; i < 16; i = i + 1 {
    let shift = (15 - i) * 4
    let nib = ((v >> shift) & 0xFUL).to_int()
    sb.write_char(lut.get_char(nib).unwrap())
  }
  sb.to_string()
}

///|
fn v030_hex_to_u64(s : String) -> UInt64? {
  if s.length() == 0 || s.length() > 16 {
    return None
  }
  let mut acc = 0UL
  for i = 0; i < s.length(); i = i + 1 {
    let c = s.code_unit_at(i).to_int()
    let d = if c >= 48 && c <= 57 {
      c - 48
    } else if c >= 97 && c <= 102 {
      c - 97 + 10
    } else if c >= 65 && c <= 70 {
      c - 65 + 10
    } else {
      return None
    }
    acc = (acc << 4) | d.to_uint64()
  }
  Some(acc)
}

///|
fn crash_stage_to_str(stage : ReplayCrashStage) -> String {
  match stage {
    NoCrash => "none"
    BeforeJournal => "before_journal"
    AfterJournalBeforeSync => "after_journal_before_sync"
    TornJournal => "torn_journal"
    SyncFailure => "sync_failure"
    TransientBusy => "transient_busy"
    AfterSyncBeforePublish => "after_sync_before_publish"
    AfterPublishBeforeAck => "after_publish_before_ack"
    AfterAck => "after_ack"
  }
}

///|
fn crash_stage_from_str(s : String) -> ReplayCrashStage? {
  match s {
    "none" => Some(NoCrash)
    "before_journal" => Some(BeforeJournal)
    "after_journal_before_sync" => Some(AfterJournalBeforeSync)
    "torn_journal" => Some(TornJournal)
    "sync_failure" => Some(SyncFailure)
    "transient_busy" => Some(TransientBusy)
    "after_sync_before_publish" => Some(AfterSyncBeforePublish)
    "after_publish_before_ack" => Some(AfterPublishBeforeAck)
    "after_ack" => Some(AfterAck)
    _ => None
  }
}

///|
fn v030_json_escape(s : String) -> String {
  let sb = StringBuilder(capacity=s.length() + 4)
  sb.write_char('"')
  for i = 0; i < s.length(); i = i + 1 {
    let cu = s.code_unit_at(i).to_int()
    if cu == 34 {
      sb.write_string("\\\"")
    } else if cu == 92 {
      sb.write_string("\\\\")
    } else if cu == 10 {
      sb.write_string("\\n")
    } else if cu == 13 {
      sb.write_string("\\r")
    } else if cu == 9 {
      sb.write_string("\\t")
    } else {
      sb.write_char(cu.unsafe_to_char())
    }
  }
  sb.write_char('"')
  sb.to_string()
}

///|
/// Format one `TypedEffectEvent` into a platform-independent canonical ASCII trace line.
pub fn TypedEffectEvent::canonical_line(self : TypedEffectEvent) -> String {
  let op_str = match self.op {
    ClockAdvance(dt) => "clock.advance(dt=" + dt.to_string() + ")"
    TimerSchedule(tid, fire_at, tag) =>
      "timer.schedule(id=" +
      tid.to_string() +
      ",fire_at=" +
      fire_at.to_string() +
      ",tag=" +
      tag +
      ")"
    TimerFire(tid, tag) =>
      "timer.fire(id=" + tid.to_string() + ",tag=" + tag + ")"
    TimerCancel(tid, ok) =>
      "timer.cancel(id=" + tid.to_string() + ",ok=" + ok.to_string() + ")"
    EntropyDraw(purpose, val) =>
      "entropy.draw(purpose=" + purpose + ",val=" + v030_u64_to_hex(val) + ")"
    NetSend(mid, from_a, to_a, payload, deliver_at) =>
      "net.send(id=" +
      mid.to_string() +
      ",from=" +
      from_a.to_string() +
      ",to=" +
      to_a.to_string() +
      ",payload=" +
      payload +
      ",deliver_at=" +
      deliver_at.to_string() +
      ")"
    NetDeliver(mid, from_a, to_a, payload) =>
      "net.deliver(id=" +
      mid.to_string() +
      ",from=" +
      from_a.to_string() +
      ",to=" +
      to_a.to_string() +
      ",payload=" +
      payload +
      ")"
    NetDrop(mid, reason) =>
      "net.drop(id=" + mid.to_string() + ",reason=" + reason + ")"
    NetDuplicate(orig_id, copy_id) =>
      "net.dup(orig=" +
      orig_id.to_string() +
      ",copy=" +
      copy_id.to_string() +
      ")"
    NetPartition(a, b, on) =>
      "net.partition(a=" +
      a.to_string() +
      ",b=" +
      b.to_string() +
      ",on=" +
      on.to_string() +
      ")"
    DiskWrite(seq, root_hex, synced) =>
      "disk.write(seq=" +
      seq.to_string() +
      ",root=" +
      root_hex +
      ",synced=" +
      synced.to_string() +
      ")"
    DiskSync(seq) => "disk.sync(seq=" + seq.to_string() + ")"
    DiskTornWrite(seq) => "disk.torn(seq=" + seq.to_string() + ")"
    QueueSubmit(seq, depth) =>
      "queue.submit(seq=" +
      seq.to_string() +
      ",depth=" +
      depth.to_string() +
      ")"
    QueueBackpressure(queue_name, cur, max_bound) =>
      "queue.backpressure(queue=" +
      queue_name +
      ",cur=" +
      cur.to_string() +
      ",max=" +
      max_bound.to_string() +
      ")"
    QueueCancel(seq, released) =>
      "queue.cancel(seq=" +
      seq.to_string() +
      ",released=" +
      released.to_string() +
      ")"
    ExecPrecheck(seq, lanes, ed25519_checks) =>
      "exec.precheck(seq=" +
      seq.to_string() +
      ",lanes=" +
      lanes.to_string() +
      ",ed25519=" +
      ed25519_checks.to_string() +
      ")"
    ExecCoordinatorFault(seq, fault_kind, discarded) =>
      "exec.coord_fault(seq=" +
      seq.to_string() +
      ",fault=" +
      fault_kind +
      ",discarded=" +
      discarded.to_string() +
      ")"
    CommitPublish(seq, root_hex, apply_count) =>
      "commit.publish(seq=" +
      seq.to_string() +
      ",smt_root=" +
      root_hex +
      ",applied=" +
      apply_count.to_string() +
      ")"
    CommitIdempotentRetry(seq, root_hex) =>
      "commit.idempotent(seq=" + seq.to_string() + ",smt_root=" + root_hex + ")"
    NodeCrash(phase) => "node.crash(phase=" + phase + ")"
    NodeRecover(outcome) => "node.recover(outcome=" + outcome + ")"
    LivenessCheck(ok, detail) =>
      "liveness.check(ok=" + ok.to_string() + ",detail=" + detail + ")"
    InvariantCheck(inv_id, ok, detail) =>
      "inv.check(id=" +
      inv_id +
      ",ok=" +
      ok.to_string() +
      ",detail=" +
      detail +
      ")"
  }
  "#" +
  self.seq.to_string() +
  "@t=" +
  self.time_ms.to_string() +
  ":a=" +
  self.actor_id.to_string() +
  ":" +
  op_str
}

///|
fn encode_step_json(step : ScheduledStep) -> String {
  match step {
    AdvanceClock(dt) =>
      "{\"op\":\"advance_clock\",\"dt\":" + dt.to_string() + "}"
    ScheduleTimer(actor_id, tid, delay_ms, tag) =>
      "{\"op\":\"schedule_timer\",\"actor\":" +
      actor_id.to_string() +
      ",\"tid\":" +
      tid.to_string() +
      ",\"delay\":" +
      delay_ms.to_string() +
      ",\"tag\":" +
      v030_json_escape(tag) +
      "}"
    CancelTimer(actor_id, tid) =>
      "{\"op\":\"cancel_timer\",\"actor\":" +
      actor_id.to_string() +
      ",\"tid\":" +
      tid.to_string() +
      "}"
    ActorDrawEntropy(actor_id, purpose) =>
      "{\"op\":\"draw_entropy\",\"actor\":" +
      actor_id.to_string() +
      ",\"purpose\":" +
      v030_json_escape(purpose) +
      "}"
    SendNet(from_a, to_a, payload, delay_ms) =>
      "{\"op\":\"send_net\",\"from\":" +
      from_a.to_string() +
      ",\"to\":" +
      to_a.to_string() +
      ",\"payload\":" +
      v030_json_escape(payload) +
      ",\"delay\":" +
      delay_ms.to_string() +
      "}"
    InjectPartition(a, b, on) =>
      "{\"op\":\"partition\",\"a\":" +
      a.to_string() +
      ",\"b\":" +
      b.to_string() +
      ",\"on\":" +
      on.to_string() +
      "}"
    InjectDuplicateNet(mid) =>
      "{\"op\":\"duplicate_net\",\"mid\":" + mid.to_string() + "}"
    InjectByzantineNet(mid, forged) =>
      "{\"op\":\"byzantine_net\",\"mid\":" +
      mid.to_string() +
      ",\"forged\":" +
      v030_json_escape(forged) +
      "}"
    InjectQueueStall(stalled) =>
      "{\"op\":\"queue_stall\",\"stalled\":" + stalled.to_string() + "}"
    SubmitCommit(actor_id, block_seq, payload) =>
      "{\"op\":\"submit_commit\",\"actor\":" +
      actor_id.to_string() +
      ",\"seq\":" +
      block_seq.to_string() +
      ",\"payload\":" +
      v030_json_escape(payload) +
      "}"
    CancelCommit(actor_id, block_seq) =>
      "{\"op\":\"cancel_commit\",\"actor\":" +
      actor_id.to_string() +
      ",\"seq\":" +
      block_seq.to_string() +
      "}"
    FlushCommit(actor_id, stage) =>
      "{\"op\":\"flush_commit\",\"actor\":" +
      actor_id.to_string() +
      ",\"stage\":" +
      v030_json_escape(crash_stage_to_str(stage)) +
      "}"
    ExecSpeculativeBlock(actor_id, block_seq, payload, worker_fault, stage) =>
      "{\"op\":\"exec_speculative_block\",\"actor\":" +
      actor_id.to_string() +
      ",\"seq\":" +
      block_seq.to_string() +
      ",\"payload\":" +
      v030_json_escape(payload) +
      ",\"worker_fault\":" +
      v030_json_escape(worker_fault) +
      ",\"stage\":" +
      v030_json_escape(crash_stage_to_str(stage)) +
      "}"
    StageDelayedDiskWrite(actor_id, block_seq, payload, delay_ms) =>
      "{\"op\":\"delayed_disk_write\",\"actor\":" +
      actor_id.to_string() +
      ",\"seq\":" +
      block_seq.to_string() +
      ",\"payload\":" +
      v030_json_escape(payload) +
      ",\"delay\":" +
      delay_ms.to_string() +
      "}"
    RecoverNode(actor_id) =>
      "{\"op\":\"recover_node\",\"actor\":" + actor_id.to_string() + "}"
    DeliverDueStep => "{\"op\":\"deliver_due\"}"
    CheckLiveness => "{\"op\":\"check_liveness\"}"
  }
}

///|
fn encode_steps_array(steps : Array[ScheduledStep]) -> String {
  let sb = StringBuilder(capacity=steps.length() * 48 + 4)
  sb.write_char('[')
  for i = 0; i < steps.length(); i = i + 1 {
    if i > 0 {
      sb.write_char(',')
    }
    sb.write_string(encode_step_json(steps[i]))
  }
  sb.write_char(']')
  sb.to_string()
}

///|
fn encode_verdict_json(v : ReplayInvariantVerdict) -> String {
  match v {
    Passed => "{\"status\":\"passed\"}"
    Failed(fid) =>
      "{\"status\":\"failed\",\"invariant_id\":" +
      v030_json_escape(fid.invariant_id) +
      ",\"error_class\":" +
      v030_json_escape(fid.error_class) +
      ",\"actor_id\":" +
      fid.actor_id.to_string() +
      "}"
  }
}

///|
/// Serialize a versioned `ReplayFile` into deterministic canonical JSON (`SCR-014`).
pub fn ReplayFile::to_canonical_json(self : ReplayFile) -> String {
  let sb = StringBuilder(capacity=512)
  sb.write_string("{\"format_version\":")
  sb.write_string(self.format_version.to_string())
  sb.write_string(",\"scheduler_version\":")
  sb.write_string(self.scheduler_version.to_string())
  sb.write_string(",\"trace_version\":")
  sb.write_string(self.trace_version.to_string())
  sb.write_string(",\"scenario\":")
  sb.write_string(v030_json_escape(self.scenario))
  sb.write_string(",\"master_seed_hex\":")
  sb.write_string(v030_json_escape(v030_u64_to_hex(self.master_seed)))
  sb.write_string(",\"bounds\":{\"max_net_inflight\":")
  sb.write_string(self.bounds.max_net_inflight.to_string())
  sb.write_string(",\"max_disk_pending\":")
  sb.write_string(self.bounds.max_disk_pending.to_string())
  sb.write_string(",\"max_timers\":")
  sb.write_string(self.bounds.max_timers.to_string())
  sb.write_string(",\"max_commit_queue\":")
  sb.write_string(self.bounds.max_commit_queue.to_string())
  sb.write_string("},\"liveness\":{\"assume_partitions_heal\":")
  sb.write_string(self.liveness.assume_partitions_heal.to_string())
  sb.write_string(",\"assume_stalls_clear\":")
  sb.write_string(self.liveness.assume_stalls_clear.to_string())
  sb.write_string(",\"max_quiescence_steps\":")
  sb.write_string(self.liveness.max_quiescence_steps.to_string())
  sb.write_string("},\"schedule\":")
  sb.write_string(encode_steps_array(self.schedule))
  sb.write_string(",\"minimized_schedule\":")
  match self.minimized_schedule {
    Some(ms) => sb.write_string(encode_steps_array(ms))
    None => sb.write_string("null")
  }
  sb.write_string(",\"expected_verdict\":")
  match self.expected_verdict {
    Some(ev) => sb.write_string(encode_verdict_json(ev))
    None => sb.write_string("null")
  }
  sb.write_string(",\"expected_trace_digest\":")
  match self.expected_trace_digest {
    Some(ed) => sb.write_string(v030_json_escape(ed))
    None => sb.write_string("null")
  }
  sb.write_char('}')
  sb.to_string()
}

///|
fn json_req_int(obj : Map[String, Json], key : String) -> Result[Int, String] {
  match obj.get(key) {
    Some(Number(n, ..)) => Ok(n.to_int())
    _ => Err("missing or non-integer field: " + key)
  }
}

///|
fn json_req_i64(obj : Map[String, Json], key : String) -> Result[Int64, String] {
  match obj.get(key) {
    Some(Number(n, ..)) => Ok(n.to_int64())
    _ => Err("missing or non-int64 field: " + key)
  }
}

///|
fn json_req_str(obj : Map[String, Json], key : String) -> Result[String, String] {
  match obj.get(key) {
    Some(String(s)) => Ok(s)
    _ => Err("missing or non-string field: " + key)
  }
}

///|
fn json_req_bool(obj : Map[String, Json], key : String) -> Result[Bool, String] {
  match obj.get(key) {
    Some(True) => Ok(true)
    Some(False) => Ok(false)
    _ => Err("missing or non-bool field: " + key)
  }
}

///|
fn decode_step_json(j : Json) -> Result[ScheduledStep, String] {
  guard j is Object(obj) else { return Err("schedule step must be an object") }
  let op = match json_req_str(obj, "op") {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  match op {
    "advance_clock" =>
      match json_req_i64(obj, "dt") {
        Ok(dt) => Ok(AdvanceClock(dt))
        Err(e) => Err(e)
      }
    "schedule_timer" =>
      match
        (
          json_req_int(obj, "actor"),
          json_req_int(obj, "tid"),
          json_req_i64(obj, "delay"),
          json_req_str(obj, "tag"),
        ) {
        (Ok(a), Ok(tid), Ok(d), Ok(tag)) => Ok(ScheduleTimer(a, tid, d, tag))
        _ => Err("invalid schedule_timer step")
      }
    "cancel_timer" =>
      match (json_req_int(obj, "actor"), json_req_int(obj, "tid")) {
        (Ok(a), Ok(tid)) => Ok(CancelTimer(a, tid))
        _ => Err("invalid cancel_timer step")
      }
    "draw_entropy" =>
      match (json_req_int(obj, "actor"), json_req_str(obj, "purpose")) {
        (Ok(a), Ok(p)) => Ok(ActorDrawEntropy(a, p))
        _ => Err("invalid draw_entropy step")
      }
    "send_net" =>
      match
        (
          json_req_int(obj, "from"),
          json_req_int(obj, "to"),
          json_req_str(obj, "payload"),
          json_req_i64(obj, "delay"),
        ) {
        (Ok(f), Ok(t), Ok(p), Ok(d)) => Ok(SendNet(f, t, p, d))
        _ => Err("invalid send_net step")
      }
    "partition" =>
      match
        (
          json_req_int(obj, "a"),
          json_req_int(obj, "b"),
          json_req_bool(obj, "on"),
        ) {
        (Ok(a), Ok(b), Ok(on)) => Ok(InjectPartition(a, b, on))
        _ => Err("invalid partition step")
      }
    "duplicate_net" =>
      match json_req_int(obj, "mid") {
        Ok(mid) => Ok(InjectDuplicateNet(mid))
        Err(e) => Err(e)
      }
    "byzantine_net" =>
      match (json_req_int(obj, "mid"), json_req_str(obj, "forged")) {
        (Ok(mid), Ok(f)) => Ok(InjectByzantineNet(mid, f))
        _ => Err("invalid byzantine_net step")
      }
    "queue_stall" =>
      match json_req_bool(obj, "stalled") {
        Ok(s) => Ok(InjectQueueStall(s))
        Err(e) => Err(e)
      }
    "submit_commit" =>
      match
        (
          json_req_int(obj, "actor"),
          json_req_int(obj, "seq"),
          json_req_str(obj, "payload"),
        ) {
        (Ok(a), Ok(seq), Ok(p)) => Ok(SubmitCommit(a, seq, p))
        _ => Err("invalid submit_commit step")
      }
    "cancel_commit" =>
      match (json_req_int(obj, "actor"), json_req_int(obj, "seq")) {
        (Ok(a), Ok(seq)) => Ok(CancelCommit(a, seq))
        _ => Err("invalid cancel_commit step")
      }
    "flush_commit" =>
      match (json_req_int(obj, "actor"), json_req_str(obj, "stage")) {
        (Ok(a), Ok(st)) =>
          match crash_stage_from_str(st) {
            Some(cs) => Ok(FlushCommit(a, cs))
            None => Err("unknown crash stage: " + st)
          }
        _ => Err("invalid flush_commit step")
      }
    "exec_speculative_block" =>
      match
        (
          json_req_int(obj, "actor"),
          json_req_int(obj, "seq"),
          json_req_str(obj, "payload"),
          json_req_str(obj, "worker_fault"),
          json_req_str(obj, "stage"),
        ) {
        (Ok(a), Ok(seq), Ok(p), Ok(wf), Ok(st)) =>
          match crash_stage_from_str(st) {
            Some(cs) => Ok(ExecSpeculativeBlock(a, seq, p, wf, cs))
            None => Err("unknown crash stage: " + st)
          }
        _ => Err("invalid exec_speculative_block step")
      }
    "delayed_disk_write" =>
      match
        (
          json_req_int(obj, "actor"),
          json_req_int(obj, "seq"),
          json_req_str(obj, "payload"),
          json_req_i64(obj, "delay"),
        ) {
        (Ok(a), Ok(seq), Ok(p), Ok(d)) =>
          Ok(StageDelayedDiskWrite(a, seq, p, d))
        _ => Err("invalid delayed_disk_write step")
      }
    "recover_node" =>
      match json_req_int(obj, "actor") {
        Ok(a) => Ok(RecoverNode(a))
        Err(e) => Err(e)
      }
    "deliver_due" => Ok(DeliverDueStep)
    "check_liveness" => Ok(CheckLiveness)
    _ => Err("unknown schedule step op: " + op)
  }
}

///|
fn decode_steps_array(arr : Array[Json]) -> Result[Array[ScheduledStep], String] {
  let out : Array[ScheduledStep] = []
  for item in arr {
    match decode_step_json(item) {
      Ok(st) => out.push(st)
      Err(e) => return Err(e)
    }
  }
  Ok(out)
}

///|
fn decode_verdict_json(j : Json) -> Result[ReplayInvariantVerdict, String] {
  guard j is Object(obj) else { return Err("verdict must be an object") }
  let st = match json_req_str(obj, "status") {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  if st == "passed" {
    Ok(Passed)
  } else if st == "failed" {
    match
      (
        json_req_str(obj, "invariant_id"),
        json_req_str(obj, "error_class"),
        json_req_int(obj, "actor_id"),
      ) {
      (Ok(inv), Ok(ec), Ok(aid)) =>
        Ok(Failed({ invariant_id: inv, error_class: ec, actor_id: aid }))
      _ => Err("invalid failed verdict object")
    }
  } else {
    Err("unknown verdict status: " + st)
  }
}

///|
/// Parse and strictly version-check a serialized `ReplayFile` (`SCR-014`).
pub fn ReplayFile::from_json_str(raw : String) -> Result[ReplayFile, String] {
  let doc = @json.parse(raw) catch {
    err => return Err("invalid replay JSON: \{err}")
  }
  guard doc is Object(root) else {
    return Err("replay file root must be a JSON object")
  }
  let format_version = match json_req_int(root, "format_version") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let scheduler_version = match json_req_int(root, "scheduler_version") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let trace_version = match json_req_int(root, "trace_version") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  if format_version != V030_REPLAY_FORMAT_VERSION {
    return Err(
      "unsupported replay format_version: " + format_version.to_string(),
    )
  }
  if scheduler_version != V030_SCHEDULER_FORMAT_VERSION {
    return Err(
      "unsupported scheduler_version: " + scheduler_version.to_string(),
    )
  }
  if trace_version != V030_TRACE_FORMAT_VERSION {
    return Err("unsupported trace_version: " + trace_version.to_string())
  }
  let scenario = match json_req_str(root, "scenario") {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  let seed_hex = match json_req_str(root, "master_seed_hex") {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  let master_seed = match v030_hex_to_u64(seed_hex) {
    Some(s) => s
    None => return Err("invalid master_seed_hex: " + seed_hex)
  }
  guard root.get("bounds") is Some(Object(bobj)) else {
    return Err("missing bounds object")
  }
  let bounds : QueueBoundsConfig = match
    (
      json_req_int(bobj, "max_net_inflight"),
      json_req_int(bobj, "max_disk_pending"),
      json_req_int(bobj, "max_timers"),
      json_req_int(bobj, "max_commit_queue"),
    ) {
    (Ok(mn), Ok(md), Ok(mt), Ok(mc)) =>
      {
        max_net_inflight: mn,
        max_disk_pending: md,
        max_timers: mt,
        max_commit_queue: mc,
      }
    _ => return Err("invalid bounds object")
  }
  guard root.get("liveness") is Some(Object(lobj)) else {
    return Err("missing liveness object")
  }
  let liveness : LivenessAssumptions = match
    (
      json_req_bool(lobj, "assume_partitions_heal"),
      json_req_bool(lobj, "assume_stalls_clear"),
      json_req_int(lobj, "max_quiescence_steps"),
    ) {
    (Ok(ph), Ok(sc), Ok(mq)) =>
      {
        assume_partitions_heal: ph,
        assume_stalls_clear: sc,
        max_quiescence_steps: mq,
      }
    _ => return Err("invalid liveness object")
  }
  guard root.get("schedule") is Some(Array(s_arr)) else {
    return Err("missing schedule array")
  }
  let schedule = match decode_steps_array(s_arr) {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  let minimized_schedule : Array[ScheduledStep]? = match
    root.get("minimized_schedule") {
    None | Some(Null) => None
    Some(Array(m_arr)) =>
      match decode_steps_array(m_arr) {
        Ok(ms) => Some(ms)
        Err(e) => return Err(e)
      }
    _ => return Err("invalid minimized_schedule field")
  }
  let expected_verdict : ReplayInvariantVerdict? = match
    root.get("expected_verdict") {
    None | Some(Null) => None
    Some(vj) =>
      match decode_verdict_json(vj) {
        Ok(v) => Some(v)
        Err(e) => return Err(e)
      }
  }
  let expected_trace_digest : String? = match
    root.get("expected_trace_digest") {
    None | Some(Null) => None
    Some(String(d)) => Some(d)
    _ => return Err("invalid expected_trace_digest field")
  }
  Ok({
    format_version,
    scheduler_version,
    trace_version,
    scenario,
    master_seed,
    bounds,
    liveness,
    schedule,
    minimized_schedule,
    expected_verdict,
    expected_trace_digest,
  })
}

///|
/// Compare two normalized traces and return the exact first divergent event, if any (`SCR-014`, `SCR-033`).
/// Returns `None` iff every canonical event line, length, verdict, and full trace digest match bit-for-bit.
pub fn find_first_divergent_event(
  expected : NormalizedTrace,
  actual : NormalizedTrace,
) -> TraceDivergence? {
  let n_exp = expected.canonical_lines.length()
  let n_act = actual.canonical_lines.length()
  let min_len = if n_exp < n_act { n_exp } else { n_act }
  let verdict_mismatch = expected.verdict != actual.verdict
  for i = 0; i < min_len; i = i + 1 {
    if expected.canonical_lines[i] != actual.canonical_lines[i] {
      return Some({
        event_index: i,
        expected_event: expected.canonical_lines[i],
        actual_event: actual.canonical_lines[i],
        common_prefix_digest: v030_hash_lines(expected.canonical_lines, i),
        expected_trace_digest: expected.trace_digest,
        actual_trace_digest: actual.trace_digest,
        verdict_mismatch,
      })
    }
  }
  if n_exp != n_act {
    let exp_ev = if min_len < n_exp {
      expected.canonical_lines[min_len]
    } else {
      "<end-of-trace>"
    }
    let act_ev = if min_len < n_act {
      actual.canonical_lines[min_len]
    } else {
      "<end-of-trace>"
    }
    return Some({
      event_index: min_len,
      expected_event: exp_ev,
      actual_event: act_ev,
      common_prefix_digest: v030_hash_lines(expected.canonical_lines, min_len),
      expected_trace_digest: expected.trace_digest,
      actual_trace_digest: actual.trace_digest,
      verdict_mismatch,
    })
  }
  if verdict_mismatch || expected.trace_digest != actual.trace_digest {
    return Some({
      event_index: min_len,
      expected_event: "<verdict/digest-mismatch>",
      actual_event: "<verdict/digest-mismatch>",
      common_prefix_digest: v030_hash_lines(expected.canonical_lines, min_len),
      expected_trace_digest: expected.trace_digest,
      actual_trace_digest: actual.trace_digest,
      verdict_mismatch,
    })
  }
  None
}

///|
priv struct SimTimerItem {
  timer_id : Int
  actor_id : Int
  fire_at_ms : Int64
  tag : String
}

///|
priv struct SimNetPacket {
  msg_id : Int
  from_actor : Int
  to_actor : Int
  payload : String
  deliver_at_ms : Int64
  byzantine : Bool
}

///|
priv struct SimDiskDelayedBlock {
  block_seq : Int
  actor_id : Int
  payload : String
  ready_at_ms : Int64
}

///|
priv struct SimCommitTicket {
  actor_id : Int
  block_seq : Int
  payload : String
}

///|
priv struct SimAccountKeypair {
  name : String
  key_id : String
  seed : Bytes
  pk_hex : String
}

///|
priv struct SimLedgerKeys {
  accounts : Array[SimAccountKeypair]
  registered_keys : Map[String, Bytes]
}

///|
fn build_sim_ledger_keys() -> SimLedgerKeys {
  let names = ["alice", "bob", "carol", "dave"]
  let accounts : Array[SimAccountKeypair] = []
  let registered_keys : Map[String, Bytes] = Map([])
  for name in names {
    let seed = @cexec.derive_ed25519_seed("selune-v030-sim-" + name)
    let pk = @cexec.ed25519_public_key_from_seed(seed).unwrap()
    let pk_hex = @cexec.bytes_to_hex(pk)
    let key_id = "ak-" + name
    registered_keys[key_id] = pk
    accounts.push({ name, key_id, seed, pk_hex })
  }
  { accounts, registered_keys }
}

///|
fn build_genesis_account_store(keys : SimLedgerKeys) -> @cexec.StateStore {
  let entries : Array[(String, Bytes)] = []
  for kp in keys.accounts {
    entries.push(
      (
        @cexec.account_key(kp.name),
        @cexec.encode_account_record({
          balance: 1000000L,
          nonce: 0L,
          auth_key_id: kp.key_id,
          owner_pubkey_hex: kp.pk_hex,
        }),
      ),
    )
  }
  @cexec.StateStore::from_entries(entries)
}

///|
fn sim_precheck_ctx(
  parent_root : @ct.Digest32,
  block_height : Int64,
  keys : SimLedgerKeys,
) -> @cexec.PrecheckContext {
  {
    chain_id: "selune-v030-sim",
    profile_id: "account-v1",
    verifier_id: "verifier-v030",
    parent_root,
    block_height,
    active_suites: [
      { suite: @ct.CryptoSuite::Ed25519Pure, activation_height: 1L },
      { suite: @ct.CryptoSuite::Sha256, activation_height: 1L },
    ],
    registered_keys: keys.registered_keys,
    max_tx_bytes: 4096,
    block_gas_cap: 1000L,
  }
}

///|
fn sim_scheduler_limits() -> @cexec.SchedulerLimits {
  @cexec.SchedulerLimits::from_ceiling(
    @ct.ResourceCeiling::default_v030(),
    64,
    262144,
    32,
  )
}

///|
fn sim_artifact_digest() -> @ct.Digest32 {
  @cexec.sha256_bytes(b"selune-v030-sim-executor-artifact")
}

///|
fn payload_transfer_amount(block_seq : Int, payload : String) -> Int64 {
  let mut acc = (if block_seq < 0 { -block_seq } else { block_seq }) % 50 + 1
  for i = 0; i < payload.length(); i = i + 1 {
    acc = (acc * 31 + payload.code_unit_at(i).to_int()) % 200 + 1
  }
  acc.to_int64()
}

///|
fn read_account_nonce(store : @cexec.StateStore, name : String) -> Int64 {
  match store.get(@cexec.account_key(name)) {
    Some(raw) =>
      match @cexec.decode_account_record(raw) {
        Some(rec) => rec.nonce
        None => 0L
      }
    None => 0L
  }
}

///|
/// Build 2 REAL RFC 8032 Ed25519-signed `AccountProfile` transfers (disjoint pairs
/// `alice -> bob` and `carol -> dave`, or rotated by `actor_id`) so parallel precheck
/// and speculative `Coordinator` execution exercise real signatures and real state updates.
fn build_signed_block_txs(
  keys : SimLedgerKeys,
  parent_store : @cexec.StateStore,
  ctx : @cexec.PrecheckContext,
  actor_id : Int,
  block_seq : Int,
  payload : String,
) -> Array[@cexec.RawTx] {
  let flip = ((if actor_id < 0 { -actor_id } else { actor_id }) + block_seq) % 2 ==
    1
  let (s0, r0, s1, r1) = if flip {
    (keys.accounts[1], keys.accounts[0], keys.accounts[3], keys.accounts[2])
  } else {
    (keys.accounts[0], keys.accounts[1], keys.accounts[2], keys.accounts[3])
  }
  let amt0 = payload_transfer_amount(block_seq, payload)
  let amt1 = payload_transfer_amount(block_seq + 1, payload + ":tx1")
  let n0 = read_account_nonce(parent_store, s0.name)
  let n1 = read_account_nonce(parent_store, s1.name)
  let tx0 = @cexec.make_account_raw_tx(
    "tx-\{block_seq}-0-\{payload}",
    0,
    ctx,
    @ct.CryptoSuite::Ed25519Pure,
    s0.name,
    s0.key_id,
    s0.seed,
    25L,
    4L,
    @cexec.AccountTx::Transfer(
      from=s0.name,
      to=r0.name,
      to_pubkey_hex=r0.pk_hex,
      amount=amt0,
      expected_nonce=n0,
      fee=1L,
      step_gas_charges=[3L, 2L],
    ),
  )
  let tx1 = @cexec.make_account_raw_tx(
    "tx-\{block_seq}-1-\{payload}",
    1,
    ctx,
    @ct.CryptoSuite::Ed25519Pure,
    s1.name,
    s1.key_id,
    s1.seed,
    25L,
    4L,
    @cexec.AccountTx::Transfer(
      from=s1.name,
      to=r1.name,
      to_pubkey_hex=r1.pk_hex,
      amount=amt1,
      expected_nonce=n1,
      fee=1L,
      step_gas_charges=[3L, 2L],
    ),
  )
  [tx0, tx1]
}

///|
priv struct SealedBlockBundle {
  sealed_block : @cexec.SealedBlock
  payload : String
  ed25519_checks : Int
  lanes_used : Int
  discarded_replies : Int
  budget_ok : Bool
  serial_matched : Bool
}

///|
/// Execute REAL `public_precheck_parallel_lanes` + REAL `Coordinator[AccountProfile]`
/// (with deterministic scheduler-driven speculative ordering and optional worker/coordinator faults)
/// + REAL `serial_reference_fold` parity check -> returns package-abstract `SealedBlock`.
fn execute_and_seal_real_block(
  keys : SimLedgerKeys,
  parent_store : @cexec.StateStore,
  block_height : Int64,
  coord_id : Int64,
  actor_id : Int,
  block_seq : Int,
  payload : String,
  worker_fault : String,
  sched_rng : SimRng,
) -> Result[SealedBlockBundle, String] {
  let profile = @cexec.AccountProfile::new()
  let ctx = sim_precheck_ctx(parent_store.state_root(), block_height, keys)
  let raw_txs = build_signed_block_txs(
    keys, parent_store, ctx, actor_id, block_seq, payload,
  )
  let precheck_out = match @cexec.public_precheck_parallel_lanes(raw_txs, ctx, 2) {
    Ok(o) => o
    Err((slot, err)) =>
      return Err(
        "Ed25519 precheck failed at slot " +
        slot.to_string() +
        ": " +
        @debug.to_string(err),
      )
  }
  let checked = precheck_out.checked
  let coord = match
    @cexec.Coordinator::new(
      coord_id,
      profile,
      ctx,
      sim_artifact_digest(),
      parent_store,
      checked,
      sim_scheduler_limits(),
    ) {
    Ok(c) => c
    Err(code) =>
      return Err("Coordinator::new failed: " + @debug.to_string(code))
  }

  // Deterministically decide speculative dispatch order via isolated scheduler PRNG
  let reverse_order = sched_rng.next_int(2) == 1
  let slot_a = if reverse_order { 1 } else { 0 }
  let slot_b = if reverse_order { 0 } else { 1 }

  // Dispatch slot_a and optionally exercise real worker/coordinator faults
  let tk_a = match coord.dispatch_speculation(slot_a, "worker-a") {
    Ok(t) => t
    Err(d) =>
      return Err("dispatch_speculation(slot_a) denied: " + @debug.to_string(d))
  }
  let rep_a = coord.execute_worker(tk_a)
  match worker_fault {
    "timeout" => {
      let _ = coord.deliver_reply(
        @cexec.WorkerReply::faulted(
          tk_a,
          @cexec.WorkerFault::WallClockTimeout(elapsed_ms=500L),
        ),
      )
      let _ = coord.confirm_worker_quiescence(tk_a)
    }
    "worker_crash" => {
      let _ = coord.deliver_reply(
        @cexec.WorkerReply::faulted(
          tk_a,
          @cexec.WorkerFault::WorkerCrash(reason="sim-injected-worker-crash"),
        ),
      )
      let _ = coord.confirm_worker_quiescence(tk_a)
    }
    "channel_drop" => {
      let _ = coord.deliver_reply(
        @cexec.WorkerReply::faulted(tk_a, @cexec.WorkerFault::ChannelDrop),
      )
      let _ = coord.confirm_worker_quiescence(tk_a)
    }
    "cancel_and_quiesce" => {
      let _ = coord.cancel_worker(tk_a)
      // Stale late reply from cancelled worker MUST be fenced & discarded!
      let _ = coord.deliver_reply(rep_a)
      let _ = coord.confirm_worker_quiescence(tk_a)
    }
    "duplicate_stale_reply" => {
      let _ = coord.deliver_reply(rep_a)
      // Duplicate delivery of the exact same ticket MUST be discarded!
      let _ = coord.deliver_reply(rep_a)
    }
    "coordinator_crash_restart" => {
      // Mid-block coordinator crash & restart bumps epoch and fences stale worker replies!
      coord.crash_restart()
      let _ = coord.deliver_reply(rep_a)
      let _ = coord.confirm_worker_quiescence(tk_a)
      // Re-dispatch cleanly under the new epoch
      let tk_a2 = coord.dispatch_speculation(slot_a, "worker-a-recovered").unwrap()
      let _ = coord.deliver_reply(coord.execute_worker(tk_a2))
    }
    _ => {
      let _ = coord.deliver_reply(rep_a)
    }
  }

  // Dispatch and complete second slot speculatively
  match coord.dispatch_speculation(slot_b, "worker-b") {
    Ok(tk_b) => {
      let _ = coord.deliver_reply(coord.execute_worker(tk_b))
    }
    Err(_) => ()
  }

  // Advance cursor strictly in order across all slots
  let mut budget_ok = coord.check_budget_invariants()
  for _i = 0; _i < checked.length(); _i = _i + 1 {
    match coord.advance_cursor() {
      @cexec.AdvanceOutcome::AdvancedReused(..)
      | @cexec.AdvanceOutcome::AdvancedInlineFallback(..) => ()
      other =>
        return Err("unexpected advance_cursor outcome: " + @debug.to_string(other))
    }
    if !coord.check_budget_invariants() {
      budget_ok = false
    }
  }

  let sealed_block = match coord.seal() {
    Ok(sb) => sb
    Err(code) => return Err("Coordinator::seal failed: " + @debug.to_string(code))
  }

  // Independent serial reference parity check (SCR-033)
  let serial_obs = @cexec.serial_reference_fold(
    profile, ctx, parent_store, checked,
  )
  let ordered_res : Array[Bytes] = []
  for r in sealed_block.receipts() {
    ordered_res.push(r.result_bytes)
  }
  let exec_obs : @cexec.ExecutionObservables = {
    accepted: true,
    rejected_reason: None,
    rejected_at_slot: None,
    ordered_result_bytes: ordered_res,
    total_gas: sealed_block.total_gas(),
    receipts: sealed_block.receipts(),
    state_root: sealed_block.state_root(),
    receipt_root: sealed_block.receipt_root(),
  }
  let serial_matched = @cexec.compare_observables(serial_obs, exec_obs) ==
    @cexec.ConformanceVerdict::Matched

  Ok({
    sealed_block,
    payload,
    ed25519_checks: precheck_out.total_ed25519_verifications,
    lanes_used: precheck_out.lanes.length(),
    discarded_replies: coord.discarded_replies(),
    budget_ok,
    serial_matched,
  })
}

///|
fn partition_key(a : Int, b : Int) -> String {
  if a <= b {
    a.to_string() + ":" + b.to_string()
  } else {
    b.to_string() + ":" + a.to_string()
  }
}

///|
/// Execute a versioned `ReplayFile` through the deterministic typed-effect simulator
/// driving REAL `@cexec.Coordinator`, REAL `@cexec.BlockWriter`, REAL `@cexec.StateStore`,
/// and REAL `@cstore.AuthenticatedStore` (depth-256 SHA-256 SMT) (`SCR-014`, `SCR-015`, `RB-26`).
pub fn run_v030_replay(
  file : ReplayFile,
  mutant? : ReplayMutant = Clean,
) -> ReplayRunResult {
  let rng = DualStreamRng::new(file.master_seed)
  let keys = build_sim_ledger_keys()
  let genesis_store = build_genesis_account_store(keys)
  let adapter = SimDurableStorageAdapter::new(
    genesis_store,
    bypass_idempotency_mutant=mutant == DoubleApplyOnRetry,
    corrupt_on_torn_mutant=mutant == CorruptRootOnTornWrite,
  )
  let writer = @cexec.BlockWriter::with_adapter(adapter)

  let mut now_ms = 0L
  let timers : Array[SimTimerItem] = []
  let net_inflight : Array[SimNetPacket] = []
  let partitions : Map[String, Bool] = Map([])
  let mut next_msg_id = 1
  let delayed_disk_queue : Array[SimDiskDelayedBlock] = []
  let commit_queue : Array[SimCommitTicket] = []
  let mut commit_slots_in_use = 0
  let mut queue_stalled = false

  let mut block_height = 1L
  let mut next_coord_id = 1L
  let sealed_by_seq : Map[Int, SealedBlockBundle] = Map([])
  let committed_seqs : Map[Int, Bool] = Map([])
  let mut total_ed25519_verifications = 0
  let mut total_serial_parity_checks = 0
  let mut pending_unflushed_disk_journal = 0

  let events : Array[TypedEffectEvent] = []
  let canonical_lines : Array[String] = []
  let mut verdict : ReplayInvariantVerdict = Passed
  let mut first_failing_event : Int? = None
  let mut max_net_observed = 0
  let mut max_disk_observed = 0
  let mut max_timers_observed = 0
  let mut max_commit_queue_observed = 0

  let record_event = (actor_id : Int, op : TypedEffectOp) => {
    let seq = events.length()
    let eff_op = match mutant {
      DivergeAtEvent(target_seq) if target_seq == seq =>
        match op {
          ClockAdvance(dt) => ClockAdvance(dt + 1L)
          _ => InvariantCheck("MUTANT-DIVERGE", true, "perturbed-event")
        }
      _ => op
    }
    let ev : TypedEffectEvent = { seq, time_ms: now_ms, actor_id, op: eff_op }
    events.push(ev)
    canonical_lines.push(ev.canonical_line())
  }

  let fail_invariant = (
    actor_id : Int,
    invariant_id : String,
    error_class : String,
    detail : String,
  ) => {
    let idx = events.length()
    record_event(actor_id, InvariantCheck(invariant_id, false, detail))
    if verdict == Passed {
      verdict = Failed({ invariant_id, error_class, actor_id })
      first_failing_event = Some(idx)
    }
  }

  let update_watermarks = () => {
    if net_inflight.length() > max_net_observed {
      max_net_observed = net_inflight.length()
    }
    let disk_cur = delayed_disk_queue.length() + pending_unflushed_disk_journal
    if disk_cur > max_disk_observed {
      max_disk_observed = disk_cur
    }
    if timers.length() > max_timers_observed {
      max_timers_observed = timers.length()
    }
    if commit_slots_in_use > max_commit_queue_observed {
      max_commit_queue_observed = commit_slots_in_use
    }
  }

  let check_safety_invariants = (actor_id : Int) => {
    update_watermarks()
    if commit_slots_in_use > file.bounds.max_commit_queue ||
      commit_queue.length() > file.bounds.max_commit_queue {
      fail_invariant(
        actor_id,
        "INV-QUEUE-BOUND",
        "commit_queue_overflow",
        "commit queue exceeded max_commit_queue=" +
        file.bounds.max_commit_queue.to_string(),
      )
    }
    if net_inflight.length() > file.bounds.max_net_inflight {
      fail_invariant(
        actor_id,
        "INV-QUEUE-BOUND",
        "net_queue_overflow",
        "network queue exceeded max_net_inflight",
      )
    }
    let disk_cur = delayed_disk_queue.length() + pending_unflushed_disk_journal
    if disk_cur > file.bounds.max_disk_pending {
      fail_invariant(
        actor_id,
        "INV-QUEUE-BOUND",
        "disk_queue_overflow",
        "disk pending queue exceeded max_disk_pending",
      )
    }
    if timers.length() > file.bounds.max_timers {
      fail_invariant(
        actor_id,
        "INV-QUEUE-BOUND",
        "timer_queue_overflow",
        "timer queue exceeded max_timers",
      )
    }
    if commit_slots_in_use != commit_queue.length() {
      fail_invariant(
        actor_id,
        "INV-CANCEL-RELEASE",
        "slot_resource_leak",
        "commit_slots_in_use diverged from live commit_queue length",
      )
    }
    match adapter.verify_smt_state_parity(writer.pinned_snapshot()) {
      Ok(_) => ()
      Err(msg) =>
        fail_invariant(
          actor_id,
          "INV-COMMIT-ROOT",
          "invalid_committed_root",
          msg,
        )
    }
  }

  // Helper driving REAL precheck + Coordinator + BlockWriter + AuthenticatedStore for one block
  let run_real_block_publish = (
    actor_id : Int,
    block_seq : Int,
    payload : String,
    worker_fault : String,
    stage : ReplayCrashStage,
  ) => {
    let was_already_committed = committed_seqs.contains(block_seq)
    let applies_before = writer.apply_count()
    let bundle_opt : SealedBlockBundle? = match sealed_by_seq.get(block_seq) {
      Some(prev) =>
        if prev.payload == payload &&
          (
            prev.sealed_block.parent_root() == writer.durable_root() ||
            adapter.has_committed(prev.sealed_block.block_id())
          ) {
          Some(prev)
        } else if prev.payload != payload && was_already_committed {
          record_event(
            actor_id,
            InvariantCheck(
              "INV-IDEMPOTENT-CONFLICT",
              true,
              "conflicting payload rejected for seq=" + block_seq.to_string(),
            ),
          )
          None
        } else {
          // Parent advanced cleanly since earlier un-published attempt; rebuild on live parent
          let cid = next_coord_id
          next_coord_id = next_coord_id + 1L
          match
            execute_and_seal_real_block(
              keys,
              writer.pinned_snapshot(),
              block_height,
              cid,
              actor_id,
              block_seq,
              payload,
              worker_fault,
              rng.scheduler_rng(),
            ) {
            Ok(b) => {
              sealed_by_seq[block_seq] = b
              Some(b)
            }
            Err(msg) => {
              fail_invariant(actor_id, "INV-EXEC-STAGE", "seal_failed", msg)
              None
            }
          }
        }
      None => {
        let cid = next_coord_id
        next_coord_id = next_coord_id + 1L
        match
          execute_and_seal_real_block(
            keys,
            writer.pinned_snapshot(),
            block_height,
            cid,
            actor_id,
            block_seq,
            payload,
            worker_fault,
            rng.scheduler_rng(),
          ) {
          Ok(b) => {
            sealed_by_seq[block_seq] = b
            Some(b)
          }
          Err(msg) => {
            fail_invariant(actor_id, "INV-EXEC-STAGE", "seal_failed", msg)
            None
          }
        }
      }
    }

    match bundle_opt {
      None => ()
      Some(bundle) => {
        total_ed25519_verifications = total_ed25519_verifications +
          bundle.ed25519_checks
        if !bundle.budget_ok {
          fail_invariant(
            actor_id,
            "INV-QUEUE-BOUND",
            "coordinator_budget_violation",
            "Coordinator::check_budget_invariants returned false",
          )
        }
        if !bundle.serial_matched {
          fail_invariant(
            actor_id,
            "INV-SERIAL-PARITY",
            "observables_diverged_from_serial",
            "speculative execution diverged from serial_reference_fold",
          )
        } else {
          total_serial_parity_checks = total_serial_parity_checks + 1
        }
        record_event(
          actor_id,
          ExecPrecheck(block_seq, bundle.lanes_used, bundle.ed25519_checks),
        )
        if worker_fault != "none" {
          record_event(
            actor_id,
            ExecCoordinatorFault(
              block_seq,
              worker_fault,
              bundle.discarded_replies,
            ),
          )
        }

        // Special case: test BlockWriter::cancel_pending_seal before publish
        if worker_fault == "cancel_pending_seal" {
          let cancelled = writer.cancel_pending_seal(bundle.sealed_block)
          record_event(actor_id, QueueCancel(block_seq, cancelled))
          match writer.publish(bundle.sealed_block) {
            @cexec.PublishOutcome::Rejected(@ct.ProtocolErrorCode::StaleTicket) =>
              record_event(
                actor_id,
                InvariantCheck(
                  "INV-CANCELLED-SEAL-REJECTED",
                  true,
                  "cancelled seal rejected with StaleTicket",
                ),
              )
            other =>
              fail_invariant(
                actor_id,
                "INV-CANCELLED-SEAL-REJECTED",
                "cancelled_seal_published",
                "expected StaleTicket, got " + @debug.to_string(other),
              )
          }
          return
        }

        // DoubleApplyOnRetry mutant: simulate buggy adapter re-applying an already-committed seq!
        if mutant == DoubleApplyOnRetry && was_already_committed {
          let cid = next_coord_id
          next_coord_id = next_coord_id + 1L
          match
            execute_and_seal_real_block(
              keys,
              writer.pinned_snapshot(),
              block_height,
              cid,
              actor_id,
              block_seq,
              payload + ":double-apply",
              "none",
              rng.scheduler_rng(),
            ) {
            Ok(dup_bundle) => {
              let _ = writer.publish(dup_bundle.sealed_block)
              let smt_hex = adapter.smt_root().to_hex()
              record_event(
                actor_id,
                CommitPublish(block_seq, smt_hex, writer.apply_count()),
              )
              fail_invariant(
                actor_id,
                "INV-NO-DOUBLE-APPLY",
                "duplicate_commit_applied_twice",
                "block_seq=" +
                block_seq.to_string() +
                " applied twice (apply_count=" +
                writer.apply_count().to_string() +
                ")",
              )
            }
            Err(msg) =>
              fail_invariant(
                actor_id,
                "INV-NO-DOUBLE-APPLY",
                "duplicate_commit_applied_twice",
                msg,
              )
          }
          return
        }

        let disk_cur = delayed_disk_queue.length() +
          pending_unflushed_disk_journal
        if !was_already_committed && disk_cur >= file.bounds.max_disk_pending {
          record_event(
            actor_id,
            QueueBackpressure("disk", disk_cur, file.bounds.max_disk_pending),
          )
          return
        }

        // Arm the exact storage-boundary crash point strictly on SimDurableStorageAdapter
        let cp = map_crash_stage_to_point(stage)
        adapter.arm_crash_point(cp)
        let outcome = writer.publish(bundle.sealed_block)

        match outcome {
          @cexec.PublishOutcome::Published(cb) => {
            let smt_hex = adapter.smt_root().to_hex()
            if cb.is_idempotent_replay() {
              if writer.apply_count() != applies_before {
                fail_invariant(
                  actor_id,
                  "INV-NO-DOUBLE-APPLY",
                  "idempotent_replay_incremented_apply_count",
                  "apply_count changed on idempotent replay",
                )
              }
              record_event(
                actor_id,
                CommitIdempotentRetry(block_seq, smt_hex),
              )
            } else {
              committed_seqs[block_seq] = true
              block_height = block_height + 1L
              record_event(actor_id, DiskWrite(block_seq, smt_hex, true))
              record_event(actor_id, DiskSync(block_seq))
              record_event(
                actor_id,
                CommitPublish(block_seq, smt_hex, writer.apply_count()),
              )
              if stage == AfterAck {
                pending_unflushed_disk_journal = 1
                record_event(actor_id, NodeCrash("after_ack"))
              }
            }
          }
          @cexec.PublishOutcome::AmbiguousCommitLostAck(..) => {
            committed_seqs[block_seq] = true
            block_height = block_height + 1L
            pending_unflushed_disk_journal = 1
            let smt_hex = adapter.smt_root().to_hex()
            record_event(actor_id, DiskWrite(block_seq, smt_hex, true))
            record_event(actor_id, DiskSync(block_seq))
            record_event(
              actor_id,
              CommitPublish(block_seq, smt_hex, writer.apply_count()),
            )
            record_event(actor_id, NodeCrash("after_publish_before_ack"))
          }
          @cexec.PublishOutcome::TransientBusy(_) =>
            record_event(
              actor_id,
              QueueBackpressure(
                "sqlite_busy",
                commit_queue.length(),
                file.bounds.max_commit_queue,
              ),
            )
          @cexec.PublishOutcome::SyncFailure(_) => {
            pending_unflushed_disk_journal = 1
            record_event(
              actor_id,
              DiskWrite(
                block_seq,
                bundle.sealed_block.state_root().to_hex(),
                false,
              ),
            )
            record_event(actor_id, NodeCrash("sync_failure"))
          }
          @cexec.PublishOutcome::CrashBeforeWrite(_) =>
            match stage {
              BeforeJournal =>
                record_event(actor_id, NodeCrash("before_journal"))
              AfterJournalBeforeSync => {
                pending_unflushed_disk_journal = 1
                record_event(
                  actor_id,
                  DiskWrite(
                    block_seq,
                    bundle.sealed_block.state_root().to_hex(),
                    false,
                  ),
                )
                record_event(actor_id, NodeCrash("after_journal_before_sync"))
              }
              TornJournal => {
                pending_unflushed_disk_journal = 1
                record_event(actor_id, DiskTornWrite(block_seq))
                record_event(actor_id, NodeCrash("torn_journal"))
              }
              AfterSyncBeforePublish => {
                pending_unflushed_disk_journal = 1
                record_event(
                  actor_id,
                  DiskWrite(
                    block_seq,
                    bundle.sealed_block.state_root().to_hex(),
                    true,
                  ),
                )
                record_event(actor_id, DiskSync(block_seq))
                record_event(actor_id, NodeCrash("after_sync_before_publish"))
              }
              _ => record_event(actor_id, NodeCrash("crash_before_write"))
            }
          @cexec.PublishOutcome::Rejected(code) =>
            record_event(
              actor_id,
              InvariantCheck(
                "BLOCK-WRITER-REJECT",
                true,
                "rejected=" + @debug.to_string(code),
              ),
            )
        }
      }
    }
  }

  for step in file.schedule {
    match step {
      AdvanceClock(dt) => {
        let delta = if dt < 0L { 0L } else { dt }
        now_ms = now_ms + delta
        record_event(-1, ClockAdvance(delta))
      }
      ScheduleTimer(actor_id, tid, delay_ms, tag) =>
        if timers.length() >= file.bounds.max_timers {
          record_event(
            actor_id,
            QueueBackpressure("timers", timers.length(), file.bounds.max_timers),
          )
        } else {
          let fire_at = now_ms + (if delay_ms < 0L { 0L } else { delay_ms })
          timers.push({ timer_id: tid, actor_id, fire_at_ms: fire_at, tag })
          record_event(actor_id, TimerSchedule(tid, fire_at, tag))
        }
      CancelTimer(actor_id, tid) => {
        let mut found = false
        for i = 0; i < timers.length(); i = i + 1 {
          if timers[i].timer_id == tid && timers[i].actor_id == actor_id {
            let _ = timers.remove(i)
            found = true
            break
          }
        }
        record_event(actor_id, TimerCancel(tid, found))
      }
      ActorDrawEntropy(actor_id, purpose) => {
        let v = rng.actor_rng(actor_id).next_u64()
        record_event(actor_id, EntropyDraw(purpose, v))
      }
      SendNet(from_a, to_a, payload, delay_ms) =>
        if net_inflight.length() >= file.bounds.max_net_inflight {
          record_event(
            from_a,
            QueueBackpressure(
              "network",
              net_inflight.length(),
              file.bounds.max_net_inflight,
            ),
          )
        } else {
          let mid = next_msg_id
          next_msg_id = next_msg_id + 1
          let deliver_at = now_ms + (if delay_ms < 0L { 0L } else { delay_ms })
          net_inflight.push({
            msg_id: mid,
            from_actor: from_a,
            to_actor: to_a,
            payload,
            deliver_at_ms: deliver_at,
            byzantine: false,
          })
          record_event(
            from_a,
            NetSend(mid, from_a, to_a, payload, deliver_at),
          )
        }
      InjectPartition(a, b, on) => {
        partitions[partition_key(a, b)] = on
        record_event(-1, NetPartition(a, b, on))
      }
      InjectDuplicateNet(mid) => {
        let mut found : SimNetPacket? = None
        for pkt in net_inflight {
          if pkt.msg_id == mid {
            found = Some(pkt)
            break
          }
        }
        match found {
          Some(pkt) =>
            if net_inflight.length() >= file.bounds.max_net_inflight {
              record_event(
                -1,
                QueueBackpressure(
                  "network",
                  net_inflight.length(),
                  file.bounds.max_net_inflight,
                ),
              )
            } else {
              let copy_id = next_msg_id
              next_msg_id = next_msg_id + 1
              net_inflight.push({ ..pkt, msg_id: copy_id })
              record_event(-1, NetDuplicate(mid, copy_id))
            }
          None => ()
        }
      }
      InjectByzantineNet(mid, forged) =>
        for i = 0; i < net_inflight.length(); i = i + 1 {
          if net_inflight[i].msg_id == mid {
            let p = net_inflight[i]
            net_inflight[i] = { ..p, payload: forged, byzantine: true }
            record_event(-1, NetDrop(mid, "byzantine_tamper_injected"))
            break
          }
        }
      InjectQueueStall(stalled) => {
        queue_stalled = stalled
        record_event(
          -1,
          QueueBackpressure(
            if stalled { "stall_on" } else { "stall_off" },
            commit_queue.length(),
            file.bounds.max_commit_queue,
          ),
        )
      }
      SubmitCommit(actor_id, block_seq, payload) => {
        let bypass = mutant == BypassQueueBound
        if !bypass && commit_slots_in_use >= file.bounds.max_commit_queue {
          record_event(
            actor_id,
            QueueBackpressure(
              "commit_queue",
              commit_slots_in_use,
              file.bounds.max_commit_queue,
            ),
          )
        } else {
          commit_queue.push({ actor_id, block_seq, payload })
          commit_slots_in_use = commit_slots_in_use + 1
          record_event(actor_id, QueueSubmit(block_seq, commit_slots_in_use))
        }
        check_safety_invariants(actor_id)
      }
      CancelCommit(actor_id, block_seq) => {
        let mut released = false
        for i = 0; i < commit_queue.length(); i = i + 1 {
          if commit_queue[i].actor_id == actor_id &&
            commit_queue[i].block_seq == block_seq {
            let _ = commit_queue.remove(i)
            if mutant != LeakSlotOnCancel {
              commit_slots_in_use = commit_slots_in_use - 1
            }
            released = true
            break
          }
        }
        record_event(actor_id, QueueCancel(block_seq, released))
        check_safety_invariants(actor_id)
      }
      FlushCommit(actor_id, stage) =>
        if queue_stalled {
          record_event(
            actor_id,
            QueueBackpressure(
              "commit_stalled",
              commit_queue.length(),
              file.bounds.max_commit_queue,
            ),
          )
        } else if !commit_queue.is_empty() {
          let idx = if commit_queue.length() > 1 {
            rng.scheduler_rng().next_int(commit_queue.length())
          } else {
            0
          }
          let ticket = commit_queue.remove(idx)
          commit_slots_in_use = commit_slots_in_use - 1
          run_real_block_publish(
            actor_id,
            ticket.block_seq,
            ticket.payload,
            "none",
            stage,
          )
          check_safety_invariants(actor_id)
        }
      ExecSpeculativeBlock(actor_id, block_seq, payload, worker_fault, stage) => {
        run_real_block_publish(
          actor_id, block_seq, payload, worker_fault, stage,
        )
        check_safety_invariants(actor_id)
      }
      StageDelayedDiskWrite(actor_id, block_seq, payload, delay_ms) => {
        let disk_cur = delayed_disk_queue.length() +
          pending_unflushed_disk_journal
        if disk_cur >= file.bounds.max_disk_pending {
          record_event(
            actor_id,
            QueueBackpressure("disk", disk_cur, file.bounds.max_disk_pending),
          )
        } else {
          let ready_at = now_ms + (if delay_ms < 0L { 0L } else { delay_ms })
          delayed_disk_queue.push({
            block_seq,
            actor_id,
            payload,
            ready_at_ms: ready_at,
          })
          record_event(
            actor_id,
            DiskWrite(block_seq, adapter.smt_root().to_hex(), false),
          )
          check_safety_invariants(actor_id)
        }
      }
      RecoverNode(actor_id) => {
        let had_delayed = !delayed_disk_queue.is_empty()
        delayed_disk_queue.clear()
        pending_unflushed_disk_journal = 0
        match adapter.recover_after_crash() {
          Ok((report, _smt_root)) => {
            let outcome_str = match report.outcome {
              @cstore.RecoveryOutcome::RecoveredNewState => "recovered_new_root"
              @cstore.RecoveryOutcome::RecoveredOldState =>
                "recovered_old_root_discarded_journal"
              @cstore.RecoveryOutcome::CleanNoJournal =>
                if had_delayed {
                  "recovered_old_root_discarded_delayed_write"
                } else {
                  "clean_restart"
                }
            }
            record_event(actor_id, NodeRecover(outcome_str))
          }
          Err(msg) => {
            record_event(actor_id, NodeRecover("recovery_root_mismatch"))
            fail_invariant(
              actor_id,
              "INV-COMMIT-ROOT",
              "invalid_committed_root",
              msg,
            )
          }
        }
        check_safety_invariants(actor_id)
      }
      DeliverDueStep => {
        // 1. Fire one due timer
        let due_timers : Array[Int] = []
        for i = 0; i < timers.length(); i = i + 1 {
          if timers[i].fire_at_ms <= now_ms {
            due_timers.push(i)
          }
        }
        if !due_timers.is_empty() {
          let pick = if due_timers.length() > 1 {
            rng.scheduler_rng().next_int(due_timers.length())
          } else {
            0
          }
          let t = timers.remove(due_timers[pick])
          record_event(t.actor_id, TimerFire(t.timer_id, t.tag))
        }
        // 2. Deliver or drop one due network packet
        let due_pkts : Array[Int] = []
        for i = 0; i < net_inflight.length(); i = i + 1 {
          if net_inflight[i].deliver_at_ms <= now_ms {
            due_pkts.push(i)
          }
        }
        if !due_pkts.is_empty() {
          let pick = if due_pkts.length() > 1 {
            rng.scheduler_rng().next_int(due_pkts.length())
          } else {
            0
          }
          let pkt = net_inflight.remove(due_pkts[pick])
          let is_part = match
            partitions.get(partition_key(pkt.from_actor, pkt.to_actor)) {
            Some(true) => true
            _ => false
          }
          if is_part {
            record_event(pkt.to_actor, NetDrop(pkt.msg_id, "partitioned"))
          } else if pkt.byzantine {
            record_event(
              pkt.to_actor,
              NetDrop(pkt.msg_id, "byzantine_authenticated_reject"),
            )
          } else {
            record_event(
              pkt.to_actor,
              NetDeliver(pkt.msg_id, pkt.from_actor, pkt.to_actor, pkt.payload),
            )
          }
        }
        // 3. Complete one due delayed disk write through REAL Coordinator + BlockWriter + AuthenticatedStore
        let due_disk : Array[Int] = []
        for i = 0; i < delayed_disk_queue.length(); i = i + 1 {
          if delayed_disk_queue[i].ready_at_ms <= now_ms {
            due_disk.push(i)
          }
        }
        if !due_disk.is_empty() {
          let pick = if due_disk.length() > 1 {
            rng.scheduler_rng().next_int(due_disk.length())
          } else {
            0
          }
          let d_item = delayed_disk_queue.remove(due_disk[pick])
          run_real_block_publish(
            d_item.actor_id,
            d_item.block_seq,
            d_item.payload,
            "none",
            NoCrash,
          )
        }
        check_safety_invariants(-1)
      }
      CheckLiveness =>
        if file.liveness.assume_partitions_heal &&
          file.liveness.assume_stalls_clear {
          let ok = !queue_stalled && commit_queue.is_empty()
          record_event(
            -1,
            LivenessCheck(
              ok,
              if ok {
                "quiescent_progress_verified"
              } else {
                "pending_commit_stalled_under_liveness_assumptions"
              },
            ),
          )
          if !ok {
            fail_invariant(
              -1,
              "INV-LIVENESS-PROGRESS",
              "liveness_stall",
              "commit queue failed to drain under eventual-progress assumptions",
            )
          }
        } else {
          record_event(
            -1,
            LivenessCheck(true, "skipped_safety_only_schedule"),
          )
        }
    }
  }

  let trace_digest = v030_hash_lines(canonical_lines, canonical_lines.length())
  let trace : NormalizedTrace = {
    trace_version: V030_TRACE_FORMAT_VERSION,
    events,
    canonical_lines,
    trace_digest,
    verdict,
    first_failing_event,
  }

  let divergence_vs_expected : TraceDivergence? = match
    (file.expected_trace_digest, file.expected_verdict) {
    (Some(exp_dig), exp_v_opt) => {
      let v_mis = match exp_v_opt {
        Some(ev) => ev != trace.verdict
        None => false
      }
      if exp_dig != trace.trace_digest || v_mis {
        Some({
          event_index: 0,
          expected_event: "expected_digest=" + exp_dig,
          actual_event: "actual_digest=" + trace.trace_digest,
          common_prefix_digest: v030_hash_lines(canonical_lines, 0),
          expected_trace_digest: exp_dig,
          actual_trace_digest: trace.trace_digest,
          verdict_mismatch: v_mis,
        })
      } else {
        None
      }
    }
    _ => None
  }

  {
    trace,
    final_time_ms: now_ms,
    committed_blocks: committed_seqs.length(),
    committed_root_hex: adapter.smt_root().to_hex(),
    execution_state_root_hex: writer.durable_root().to_hex(),
    writer_apply_count: writer.apply_count(),
    ed25519_verifications: total_ed25519_verifications,
    serial_parity_checks: total_serial_parity_checks,
    max_net_observed,
    max_disk_observed,
    max_timers_observed,
    max_commit_queue_observed,
    scheduler_draws: rng.scheduler_draws(),
    divergence_vs_expected,
  }
}

///|
fn remove_range(
  steps : Array[ScheduledStep],
  start : Int,
  end_excl : Int,
) -> Array[ScheduledStep] {
  let out : Array[ScheduledStep] = []
  for i = 0; i < steps.length(); i = i + 1 {
    if i < start || i >= end_excl {
      out.push(steps[i])
    }
  }
  out
}

///|
/// Deterministically minimize a failing schedule using ddmin chunk reduction followed
/// by a 1-minimal backward pruning pass, STRICTLY preserving exact `FailureIdentity` (`SCR-014`).
pub fn minimize_failing_schedule(
  file : ReplayFile,
  mutant? : ReplayMutant = Clean,
) -> Result[MinimizationResult, String] {
  let initial = run_v030_replay(file, mutant~)
  let target_failure = match initial.trace.verdict {
    Failed(fid) => fid
    Passed => return Err("cannot minimize a schedule whose verdict is Passed")
  }
  let mut best = file.schedule.copy()
  let mut best_trace = initial.trace
  let mut attempts = 1

  let mut granularity = 2
  while best.length() >= 2 && granularity <= best.length() {
    let chunk_size = (best.length() + granularity - 1) / granularity
    let mut reduced = false
    let mut start = 0
    while start < best.length() {
      let end_excl = if start + chunk_size < best.length() {
        start + chunk_size
      } else {
        best.length()
      }
      let cand = remove_range(best, start, end_excl)
      if !cand.is_empty() {
        attempts = attempts + 1
        let res = run_v030_replay({ ..file, schedule: cand }, mutant~)
        if res.trace.verdict == Failed(target_failure) {
          best = cand
          best_trace = res.trace
          reduced = true
          if granularity > 2 {
            granularity = granularity - 1
          }
          break
        }
      }
      start = end_excl
    }
    if !reduced {
      if granularity >= best.length() {
        break
      }
      let next_g = granularity * 2
      granularity = if next_g > best.length() { best.length() } else { next_g }
    }
  }

  let mut changed = true
  while changed && best.length() > 1 {
    changed = false
    let mut i = best.length() - 1
    while i >= 0 {
      let cand = remove_range(best, i, i + 1)
      attempts = attempts + 1
      let res = run_v030_replay({ ..file, schedule: cand }, mutant~)
      if res.trace.verdict == Failed(target_failure) {
        best = cand
        best_trace = res.trace
        changed = true
        break
      }
      i = i - 1
    }
  }

  let minimized_file : ReplayFile = {
    ..file,
    minimized_schedule: Some(best),
    expected_verdict: Some(Failed(target_failure)),
    expected_trace_digest: Some(initial.trace.trace_digest),
  }
  Ok({
    original_len: file.schedule.length(),
    minimized_len: best.length(),
    preserved_failure: target_failure,
    attempts,
    minimized_file,
    minimized_trace: best_trace,
  })
}

///|
/// Verify that running a versioned `ReplayFile` twice (including JSON round-trip)
/// yields bit-identical trace digests, verdicts, and zero divergent events (`SCR-014`).
pub fn verify_v030_replay_determinism(
  file : ReplayFile,
  mutant? : ReplayMutant = Clean,
) -> Result[ReplayRunResult, String] {
  let run1 = run_v030_replay(file, mutant~)
  let encoded = file.to_canonical_json()
  let decoded = match ReplayFile::from_json_str(encoded) {
    Ok(f) => f
    Err(e) => return Err("replay JSON round-trip decode failed: " + e)
  }
  let run2 = run_v030_replay(decoded, mutant~)
  match find_first_divergent_event(run1.trace, run2.trace) {
    Some(div) =>
      Err(
        "nondeterministic replay diverged at event #" +
        div.event_index.to_string() +
        ": " +
        div.expected_event +
        " != " +
        div.actual_event,
      )
    None => Ok(run1)
  }
}
