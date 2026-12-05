///|
/// Core stage-boundary types (`SCR-025`, `RB-23`), precheck inputs (`SCR-026`, `RB-24`),
/// dependency/eligibility metadata (`SCR-027`), gas & fault separation
/// (`SCR-029`, `RB-25`), bounded admission budgets (`SCR-030`), and completion
/// identity envelopes (`SCR-031`).
///
/// ALL authoritative stage & worker-effect structs (`CheckedTx`, `WorkerTicket`,
/// `TxEffect`, `SpeculativeAttempt`, `WorkerReply`, `SealedBlock`, `CommittedBlock`)
/// are package-abstract (`pub struct` with private fields), so external packages
/// cannot forge stage values or inject unvalidated worker effects (`RB-23`).

///|
/// Closed canonical execution outcome enum (`SCR-025`: omitting any variant in
/// an external exhaustive match is rejected by the MoonBit compiler).
#derive(Eq, Debug)
pub(all) enum ProtocolOutcome {
  Applied
  MissingInput
  BadAuthorization
  ExpectedAbsent
  InsufficientBalance
  DoubleSpend
  InvalidNonce
  UndeclaredWrite
  OutOfGas
  BlockGasExceeded
  InvalidTransaction
}

///|
pub fn ProtocolOutcome::wire_tag(self : ProtocolOutcome) -> Int {
  match self {
    Applied => 0
    MissingInput => 1
    BadAuthorization => 2
    ExpectedAbsent => 3
    InsufficientBalance => 4
    DoubleSpend => 5
    InvalidNonce => 6
    UndeclaredWrite => 7
    OutOfGas => 8
    BlockGasExceeded => 9
    InvalidTransaction => 10
  }
}

///|
pub fn ProtocolOutcome::to_error_code(
  self : ProtocolOutcome,
) -> @ct.ProtocolErrorCode {
  match self {
    Applied => @ct.ProtocolErrorCode::Ok
    MissingInput => @ct.ProtocolErrorCode::ConflictDetected
    BadAuthorization => @ct.ProtocolErrorCode::UnauthorizedOperation
    ExpectedAbsent => @ct.ProtocolErrorCode::ConflictDetected
    InsufficientBalance => @ct.ProtocolErrorCode::ConflictDetected
    DoubleSpend => @ct.ProtocolErrorCode::ConflictDetected
    InvalidNonce => @ct.ProtocolErrorCode::ConflictDetected
    UndeclaredWrite => @ct.ProtocolErrorCode::BoundaryMismatch
    OutOfGas => @ct.ProtocolErrorCode::OutOfGas
    BlockGasExceeded => @ct.ProtocolErrorCode::OutOfGas
    InvalidTransaction => @ct.ProtocolErrorCode::InvalidEncoding
  }
}

///|
/// Stage identity carried on worker tickets and replies (`SCR-031`).
#derive(Eq, Debug)
pub(all) enum ExecutionStage {
  Precheck
  Speculate
  Validate
  Seal
  Publish
}

///|
/// Whether a speculative attempt satisfies snapshot dependency completeness
/// (`SCR-026`, `SCR-027`).
#derive(Eq, Debug)
pub(all) enum ReuseEligibility {
  Eligible
  IneligibleRangeOrGlobalRead
  IneligibleUndeclaredRead
  IneligibleIncompleteAuthObservation
  IneligibleDeclaredSerialOnly
}

///|
/// Suite activation height bound into the immutable block precheck context (`SCR-026`).
#derive(Eq, Debug)
pub(all) struct SuiteActivation {
  suite : @ct.CryptoSuite
  activation_height : Int64
}

///|
/// Strictly immutable block-bound inputs permitted for ahead-of-cursor public
/// prechecks (`SCR-026`, `RB-24`). Contains NO mutable ledger state handle.
/// `registered_keys` binds each `auth_key_id` to its canonical 32-byte Ed25519 public key.
#derive(Eq, Debug)
pub(all) struct PrecheckContext {
  chain_id : String
  profile_id : String
  verifier_id : String
  parent_root : @ct.Digest32
  block_height : Int64
  active_suites : Array[SuiteActivation]
  registered_keys : Map[String, Bytes]
  max_tx_bytes : Int
  block_gas_cap : Int64
}

///|
pub fn PrecheckContext::suite_activation_height(
  self : PrecheckContext,
  suite : @ct.CryptoSuite,
) -> Int64? {
  for entry in self.active_suites {
    if entry.suite == suite {
      return Some(entry.activation_height)
    }
  }
  None
}

///|
/// UTXO output specification bound to a 32-byte Ed25519 owner public key (`SCR-038`, `RB-24`).
#derive(Eq, Debug)
pub(all) struct UtxoOutput {
  utxo_id : String
  owner : String
  owner_pubkey_hex : String
  amount : Int64
}

///|
/// UTXO ledger profile transaction payload (`SCR-038`).
#derive(Eq, Debug)
pub(all) struct UtxoTx {
  inputs : Array[String]
  outputs : Array[UtxoOutput]
  fee : Int64
  base_gas : Int64
  step_gas_charges : Array[Int64]
  extra_undeclared_write : String?
  require_absent_keys : Array[String]
  blind_write_key : String?
  blind_write_value : Bytes?
  read_range_prefix : String?
  read_rolling_root : Bool
  require_state_suite_check : Bool
}

///|
/// Account ledger profile transaction payload (`SCR-038`, `SCR-026`, `SCR-027`, `RB-24`).
#derive(Eq, Debug)
pub(all) enum AccountTx {
  Transfer(
    from~ : String,
    to~ : String,
    to_pubkey_hex~ : String,
    amount~ : Int64,
    expected_nonce~ : Int64,
    fee~ : Int64,
    step_gas_charges~ : Array[Int64]
  )
  RotateKey(
    account~ : String,
    expected_nonce~ : Int64,
    new_key_id~ : String,
    new_pubkey_hex~ : String,
    fee~ : Int64,
    gas~ : Int64
  )
  ActivateSuite(suite~ : @ct.CryptoSuite, min_height~ : Int64, gas~ : Int64)
  MutateSlot(
    key~ : String,
    create_value~ : Bytes?,
    delete_key~ : Bool,
    expect_absent~ : Bool,
    blind_write~ : Bool,
    undeclared_target~ : String?,
    gas~ : Int64
  )
  GlobalAudit(prefix~ : String, use_rolling_root~ : Bool, gas~ : Int64)
}

///|
/// Typed transaction payload variants carried by `RawTx` and `CheckedTx`.
#derive(Eq, Debug)
pub(all) enum TxPayload {
  Utxo(UtxoTx)
  Account(AccountTx)
  QuintSlot(Int)
  Custom(Bytes)
}

///|
/// Untrusted raw transaction submitted to `public_precheck` (`SCR-026`, `RB-24`).
/// Has NO separate unverified `payload_bytes` field: `public_precheck` ALWAYS
/// derives canonical signing bytes and `payload_digest` directly from `payload`
/// and every bound envelope field.
#derive(Eq, Debug)
pub(all) struct RawTx {
  tx_id : String
  slot : Int
  chain_id : String
  profile_id : String
  verifier_id : String
  parent_root : @ct.Digest32
  suite : @ct.CryptoSuite
  sender : String
  auth_key_id : String
  sender_pubkey_hex : String
  nonce : Int64
  signature_hex : String
  tx_gas_limit : Int64
  declared_reads : Array[String]
  declared_writes : Array[String]
  uses_range_or_global_read : Bool
  state_dependent_auth : Bool
  auth_dependency_keys : Array[String]
  work_units : Int64
  payload : TxPayload
}

///|
/// Rejection reasons returned by immutable `public_precheck` (`SCR-026`, `RB-24`, `RB-25`).
#derive(Eq, Debug)
pub(all) enum PrecheckError {
  WrongChain(expected~ : String, actual~ : String)
  WrongProfile(expected~ : String, actual~ : String)
  WrongVerifier(expected~ : String, actual~ : String)
  WrongParent
  SizeExceeded(actual~ : Int, limit~ : Int)
  InvalidGasLimit(Int64)
  InvalidGasComponent(String)
  InvalidAmountOrFee(String)
  InvalidWorkUnits(Int64)
  SuiteNotRegistered(@ct.CryptoSuite)
  SuiteNotActive(
    suite~ : @ct.CryptoSuite,
    height~ : Int64,
    activation_height~ : Int64
  )
  UnknownSignerKey(String)
  InvalidPublicKey(String)
  SignerKeyMismatch
  MalformedSignature(String)
  InvalidSlot(Int)
}

///|
/// Package-abstract prechecked transaction (`SCR-025`, `SCR-026`, `RB-24`).
/// Constructible ONLY via `public_precheck` inside `hoskinson/agentic_crypto_execution`
/// after Ed25519 verification over the canonically encoded full `TxPayload` + envelope.
#derive(Eq, Debug)
pub struct CheckedTx {
  priv tx_id : String
  priv slot : Int
  priv chain_id : String
  priv profile_id : String
  priv verifier_id : String
  priv parent_root : @ct.Digest32
  priv block_height : Int64
  priv suite : @ct.CryptoSuite
  priv payload_bytes : Bytes
  priv payload_digest : @ct.Digest32
  priv sender : String
  priv auth_key_id : String
  priv sender_pubkey : Bytes
  priv sender_pubkey_hex : String
  priv nonce : Int64
  priv tx_gas_limit : Int64
  priv declared_reads : Array[String]
  priv declared_writes : Array[String]
  priv uses_range_or_global_read : Bool
  priv state_dependent_auth : Bool
  priv auth_dependency_keys : Array[String]
  priv work_units : Int64
  priv payload : TxPayload
}

///|
pub fn CheckedTx::tx_id(self : CheckedTx) -> String {
  self.tx_id
}

///|
pub fn CheckedTx::slot(self : CheckedTx) -> Int {
  self.slot
}

///|
pub fn CheckedTx::chain_id(self : CheckedTx) -> String {
  self.chain_id
}

///|
pub fn CheckedTx::profile_id(self : CheckedTx) -> String {
  self.profile_id
}

///|
pub fn CheckedTx::verifier_id(self : CheckedTx) -> String {
  self.verifier_id
}

///|
pub fn CheckedTx::parent_root(self : CheckedTx) -> @ct.Digest32 {
  self.parent_root
}

///|
pub fn CheckedTx::block_height(self : CheckedTx) -> Int64 {
  self.block_height
}

///|
pub fn CheckedTx::suite(self : CheckedTx) -> @ct.CryptoSuite {
  self.suite
}

///|
pub fn CheckedTx::payload_bytes(self : CheckedTx) -> Bytes {
  self.payload_bytes
}

///|
pub fn CheckedTx::payload_digest(self : CheckedTx) -> @ct.Digest32 {
  self.payload_digest
}

///|
pub fn CheckedTx::sender(self : CheckedTx) -> String {
  self.sender
}

///|
pub fn CheckedTx::auth_key_id(self : CheckedTx) -> String {
  self.auth_key_id
}

///|
pub fn CheckedTx::sender_pubkey(self : CheckedTx) -> Bytes {
  self.sender_pubkey
}

///|
pub fn CheckedTx::sender_pubkey_hex(self : CheckedTx) -> String {
  self.sender_pubkey_hex
}

///|
pub fn CheckedTx::nonce(self : CheckedTx) -> Int64 {
  self.nonce
}

///|
pub fn CheckedTx::tx_gas_limit(self : CheckedTx) -> Int64 {
  self.tx_gas_limit
}

///|
pub fn CheckedTx::declared_reads(self : CheckedTx) -> Array[String] {
  self.declared_reads.copy()
}

///|
pub fn CheckedTx::declared_writes(self : CheckedTx) -> Array[String] {
  self.declared_writes.copy()
}

///|
pub fn CheckedTx::uses_range_or_global_read(self : CheckedTx) -> Bool {
  self.uses_range_or_global_read
}

///|
pub fn CheckedTx::state_dependent_auth(self : CheckedTx) -> Bool {
  self.state_dependent_auth
}

///|
pub fn CheckedTx::auth_dependency_keys(self : CheckedTx) -> Array[String] {
  self.auth_dependency_keys.copy()
}

///|
pub fn CheckedTx::work_units(self : CheckedTx) -> Int64 {
  self.work_units
}

///|
/// Deep-copies a `TxPayload` and every nested mutable `Array` so mutations to
/// either the caller's `RawTx` or the returned payload from `CheckedTx::payload`
/// can NEVER alter the signed/verified payload stored inside `CheckedTx` (`RB-24`).
pub fn clone_tx_payload(payload : TxPayload) -> TxPayload {
  match payload {
    TxPayload::Utxo(u) =>
      TxPayload::Utxo({
        inputs: u.inputs.copy(),
        outputs: u.outputs.copy(),
        fee: u.fee,
        base_gas: u.base_gas,
        step_gas_charges: u.step_gas_charges.copy(),
        extra_undeclared_write: u.extra_undeclared_write,
        require_absent_keys: u.require_absent_keys.copy(),
        blind_write_key: u.blind_write_key,
        blind_write_value: u.blind_write_value,
        read_range_prefix: u.read_range_prefix,
        read_rolling_root: u.read_rolling_root,
        require_state_suite_check: u.require_state_suite_check,
      })
    TxPayload::Account(a) =>
      match a {
        AccountTx::Transfer(
          from~,
          to~,
          to_pubkey_hex~,
          amount~,
          expected_nonce~,
          fee~,
          step_gas_charges~
        ) =>
          TxPayload::Account(
            AccountTx::Transfer(
              from~,
              to~,
              to_pubkey_hex~,
              amount~,
              expected_nonce~,
              fee~,
              step_gas_charges=step_gas_charges.copy(),
            ),
          )
        AccountTx::RotateKey(..)
        | AccountTx::ActivateSuite(..)
        | AccountTx::MutateSlot(..)
        | AccountTx::GlobalAudit(..) => TxPayload::Account(a)
      }
    TxPayload::QuintSlot(n) => TxPayload::QuintSlot(n)
    TxPayload::Custom(b) => TxPayload::Custom(b)
  }
}

///|
pub fn CheckedTx::payload(self : CheckedTx) -> TxPayload {
  clone_tx_payload(self.payload)
}

///|
/// Package-abstract speculative worker ticket (`SCR-025`, `SCR-031`).
/// Constructible ONLY via `Coordinator::dispatch_speculation`.
#derive(Eq, Debug)
pub struct WorkerTicket {
  priv ticket_id : Int64
  priv coordinator_id : Int64
  priv block_id : @ct.Digest32
  priv parent_root : @ct.Digest32
  priv profile_id : String
  priv artifact_digest : @ct.Digest32
  priv stage : ExecutionStage
  priv slot : Int
  priv epoch : Int64
  priv attempt_id : Int64
  priv snapshot_id : Int64
  priv work_units : Int64
  priv payload_bytes : Int
  priv peer_id : String
}

///|
pub fn WorkerTicket::ticket_id(self : WorkerTicket) -> Int64 {
  self.ticket_id
}

///|
pub fn WorkerTicket::coordinator_id(self : WorkerTicket) -> Int64 {
  self.coordinator_id
}

///|
pub fn WorkerTicket::block_id(self : WorkerTicket) -> @ct.Digest32 {
  self.block_id
}

///|
pub fn WorkerTicket::parent_root(self : WorkerTicket) -> @ct.Digest32 {
  self.parent_root
}

///|
pub fn WorkerTicket::profile_id(self : WorkerTicket) -> String {
  self.profile_id
}

///|
pub fn WorkerTicket::artifact_digest(self : WorkerTicket) -> @ct.Digest32 {
  self.artifact_digest
}

///|
pub fn WorkerTicket::stage(self : WorkerTicket) -> ExecutionStage {
  self.stage
}

///|
pub fn WorkerTicket::slot(self : WorkerTicket) -> Int {
  self.slot
}

///|
pub fn WorkerTicket::epoch(self : WorkerTicket) -> Int64 {
  self.epoch
}

///|
pub fn WorkerTicket::attempt_id(self : WorkerTicket) -> Int64 {
  self.attempt_id
}

///|
pub fn WorkerTicket::snapshot_id(self : WorkerTicket) -> Int64 {
  self.snapshot_id
}

///|
pub fn WorkerTicket::work_units(self : WorkerTicket) -> Int64 {
  self.work_units
}

///|
pub fn WorkerTicket::payload_bytes(self : WorkerTicket) -> Int {
  self.payload_bytes
}

///|
pub fn WorkerTicket::peer_id(self : WorkerTicket) -> String {
  self.peer_id
}

///|
/// Single key mutation emitted by a transaction evaluation.
#derive(Eq, Debug)
pub(all) enum WriteOp {
  Put(Bytes)
  Delete
}

///|
#derive(Eq, Debug)
pub(all) struct StateWrite {
  key : String
  op : WriteOp
}

///|
/// Return value produced by `LedgerProfile::evaluate_tx`.
#derive(Eq, Debug)
pub(all) struct TxEvalResult {
  outcome : ProtocolOutcome
  gas : Int64
  result_bytes : Bytes
  step_charges : Array[Int64]
}

///|
/// Package-abstract canonical transaction effect (`RB-23`).
/// Constructible ONLY inside `hoskinson/agentic_crypto_execution` by `evaluate_checked_tx`.
#derive(Eq, Debug)
pub struct TxEffect {
  priv outcome : ProtocolOutcome
  priv error_code : @ct.ProtocolErrorCode
  priv gas : Int64
  priv result_bytes : Bytes
  priv step_charges : Array[Int64]
  priv writes : Array[StateWrite]
}

///|
pub fn TxEffect::outcome(self : TxEffect) -> ProtocolOutcome {
  self.outcome
}

///|
pub fn TxEffect::error_code(self : TxEffect) -> @ct.ProtocolErrorCode {
  self.error_code
}

///|
pub fn TxEffect::gas(self : TxEffect) -> Int64 {
  self.gas
}

///|
pub fn TxEffect::result_bytes(self : TxEffect) -> Bytes {
  self.result_bytes
}

///|
pub fn TxEffect::writes(self : TxEffect) -> Array[StateWrite] {
  self.writes.copy()
}

///|
/// Canonical ordered transaction receipt (`SCR-024`, `SCR-029`, `SCR-033`, `SCR-038`).
#derive(Eq, Debug)
pub(all) struct TxReceipt {
  slot : Int
  tx_id : String
  payload_digest : @ct.Digest32
  outcome : ProtocolOutcome
  error_code : @ct.ProtocolErrorCode
  gas_charged : Int64
  result_bytes : Bytes
}

///|
/// Package-abstract speculative worker attempt (`SCR-025`, `SCR-027`, `RB-23`).
/// External packages CANNOT construct or tamper with `SpeculativeAttempt`.
#derive(Eq, Debug)
pub struct SpeculativeAttempt {
  priv slot : Int
  priv effect : TxEffect
  priv observed_versions : Array[(String, Int64)]
  priv eligibility : ReuseEligibility
  priv work_executed : Int64
  priv state_reads : Int
  priv state_writes : Int
}

///|
pub fn SpeculativeAttempt::slot(self : SpeculativeAttempt) -> Int {
  self.slot
}

///|
pub fn SpeculativeAttempt::effect(self : SpeculativeAttempt) -> TxEffect {
  self.effect
}

///|
pub fn SpeculativeAttempt::observed_versions(
  self : SpeculativeAttempt,
) -> Array[(String, Int64)] {
  self.observed_versions.copy()
}

///|
pub fn SpeculativeAttempt::eligibility(
  self : SpeculativeAttempt,
) -> ReuseEligibility {
  self.eligibility
}

///|
pub fn SpeculativeAttempt::state_reads(self : SpeculativeAttempt) -> Int {
  self.state_reads
}

///|
pub fn SpeculativeAttempt::state_writes(self : SpeculativeAttempt) -> Int {
  self.state_writes
}

///|
/// Operational worker fault (STRICTLY separated from consensus gas/outcomes per `SCR-029`).
#derive(Eq, Debug)
pub(all) enum WorkerFault {
  WallClockTimeout(elapsed_ms~ : Int64)
  WorkerCrash(reason~ : String)
  ChannelDrop
  Cancelled
}

///|
#derive(Eq, Debug)
priv enum WorkerResult {
  Completed(SpeculativeAttempt)
  Faulted(WorkerFault)
}

///|
/// Package-abstract worker completion envelope (`SCR-025`, `SCR-031`, `RB-23`).
/// Completed replies can ONLY be constructed internally by `Coordinator::execute_worker`.
/// External callers may construct operational fault replies via `WorkerReply::faulted`.
#derive(Eq, Debug)
pub struct WorkerReply {
  priv ticket : WorkerTicket
  priv reply_parent_root : @ct.Digest32
  priv reply_profile_id : String
  priv reply_artifact_digest : @ct.Digest32
  priv reply_stage : ExecutionStage
  priv reply_attempt_id : Int64
  priv reply_epoch : Int64
  priv reply_slot : Int
  priv result : WorkerResult
}

///|
fn WorkerReply::internal_completed(
  ticket : WorkerTicket,
  attempt : SpeculativeAttempt,
) -> WorkerReply {
  {
    ticket,
    reply_parent_root: ticket.parent_root,
    reply_profile_id: ticket.profile_id,
    reply_artifact_digest: ticket.artifact_digest,
    reply_stage: ticket.stage,
    reply_attempt_id: ticket.attempt_id,
    reply_epoch: ticket.epoch,
    reply_slot: ticket.slot,
    result: WorkerResult::Completed(attempt),
  }
}

///|
/// Constructs an operational fault reply bound to `ticket`. Cannot carry state writes or gas.
pub fn WorkerReply::faulted(
  ticket : WorkerTicket,
  fault : WorkerFault,
) -> WorkerReply {
  {
    ticket,
    reply_parent_root: ticket.parent_root,
    reply_profile_id: ticket.profile_id,
    reply_artifact_digest: ticket.artifact_digest,
    reply_stage: ticket.stage,
    reply_attempt_id: ticket.attempt_id,
    reply_epoch: ticket.epoch,
    reply_slot: ticket.slot,
    result: WorkerResult::Faulted(fault),
  }
}

///|
pub fn WorkerReply::ticket(self : WorkerReply) -> WorkerTicket {
  self.ticket
}

///|
pub fn WorkerReply::reply_slot(self : WorkerReply) -> Int {
  self.reply_slot
}

///|
pub fn WorkerReply::reply_attempt_id(self : WorkerReply) -> Int64 {
  self.reply_attempt_id
}

///|
pub fn WorkerReply::reply_epoch(self : WorkerReply) -> Int64 {
  self.reply_epoch
}

///|
/// Operational event log entry (`SCR-029`: wall-clock faults are operational, never consensus).
#derive(Eq, Debug)
pub(all) enum OperationalEventKind {
  WallClockTimeout
  WorkerCrash
  ChannelDrop
  WorkerCancelled
  StaleReplyDiscarded
  QuiescenceConfirmed
  CoordinatorRestart
  AmbiguousCommitRecovered
}

///|
#derive(Eq, Debug)
pub(all) struct OperationalEvent {
  seq : Int64
  slot : Int
  ticket_id : Int64
  kind : OperationalEventKind
  detail : String
}

///|
/// Bounded admission limits enforced across running, ready, and draining work (`SCR-030`).
#derive(Eq, Debug)
pub(all) struct SchedulerLimits {
  max_items : Int
  max_bytes : Int
  max_snapshots : Int
  max_work_units : Int64
  max_per_peer_items : Int
  max_per_peer_bytes : Int
  max_producer_queue : Int
  coordinator_reserved_slots : Int
  coordinator_reserved_work : Int64
}

///|
pub fn SchedulerLimits::from_ceiling(
  ceiling : @ct.ResourceCeiling,
  max_per_peer_items : Int,
  max_per_peer_bytes : Int,
  max_producer_queue : Int,
) -> SchedulerLimits {
  {
    max_items: ceiling.max_items,
    max_bytes: ceiling.max_bytes,
    max_snapshots: ceiling.max_snapshots,
    max_work_units: ceiling.max_work_units,
    max_per_peer_items,
    max_per_peer_bytes,
    max_producer_queue,
    coordinator_reserved_slots: 1,
    coordinator_reserved_work: ceiling.max_work_units,
  }
}

///|
#derive(Eq, Debug)
pub(all) enum AdmissionDenial {
  NotApplying
  SlotOutOfRange
  SlotAlreadyAdvanced
  SlotAlreadyRunning
  SlotAlreadyReady
  SerialOnlySlot
  ProducerQueueLimit
  GlobalItemLimit
  GlobalByteLimit
  SnapshotLimit
  WorkUnitLimit
  PerPeerItemLimit
  PerPeerByteLimit
  CounterSaturated
}

///|
#derive(Eq, Debug)
pub(all) enum DiscardReason {
  WrongCoordinator
  WrongBlockId
  WrongParentRoot
  WrongProfileId
  WrongArtifactDigest
  WrongStage
  WrongEpoch
  WrongSlot
  WrongAttemptId
  UnknownOrConsumedTicket
  SlotAlreadyCommitted
}

///|
#derive(Eq, Debug)
pub(all) enum CompletionOutcome {
  BufferedReady(slot~ : Int, reusable~ : Bool)
  OperationalFaultRecorded(slot~ : Int, draining~ : Bool)
  DrainedAndDiscarded(ticket_id~ : Int64)
  Discarded(reason~ : DiscardReason)
}

///|
#derive(Eq, Debug)
pub(all) enum CoordinatorPhase {
  Applying
  Rejected(@ct.ProtocolErrorCode)
  Sealed
}

///|
#derive(Eq, Debug)
pub(all) enum FallbackReason {
  NoReadyAttempt
  StaleVersionMismatch(key~ : String, expected~ : Int64, actual~ : Int64)
  IneligibleAttempt(ReuseEligibility)
  MissingAuthDependency(key~ : String)
  MissingDeclaredDependency(key~ : String)
  UndeclaredAttemptWrite(key~ : String)
  InvalidAttemptGas(detail~ : String)
  InvalidAttemptEffect(detail~ : String)
}

///|
#derive(Eq, Debug)
pub(all) enum AdvanceOutcome {
  AdvancedReused(slot~ : Int, receipt~ : TxReceipt)
  AdvancedInlineFallback(
    slot~ : Int,
    receipt~ : TxReceipt,
    reason~ : FallbackReason
  )
  BlockRejectedOverGas(
    slot~ : Int,
    required_total~ : Int64,
    block_gas_cap~ : Int64,
    crossing_step~ : Int?
  )
  BlockAlreadyComplete
  BlockNotApplying
}

///|
/// Package-abstract sealed block (`SCR-025`, `SCR-032`).
#derive(Eq, Debug)
pub struct SealedBlock {
  priv seal_id : Int64
  priv coordinator_id : Int64
  priv block_id : @ct.Digest32
  priv parent_root : @ct.Digest32
  priv profile_id : String
  priv block_height : Int64
  priv state_root : @ct.Digest32
  priv receipt_root : @ct.Digest32
  priv total_gas : Int64
  priv block_gas_cap : Int64
  priv cursor : Int
  priv receipts : Array[TxReceipt]
  priv final_store : StateStore
  priv seal_mac : @ct.Digest32
}

///|
pub fn SealedBlock::seal_id(self : SealedBlock) -> Int64 {
  self.seal_id
}

///|
pub fn SealedBlock::coordinator_id(self : SealedBlock) -> Int64 {
  self.coordinator_id
}

///|
pub fn SealedBlock::block_id(self : SealedBlock) -> @ct.Digest32 {
  self.block_id
}

///|
pub fn SealedBlock::parent_root(self : SealedBlock) -> @ct.Digest32 {
  self.parent_root
}

///|
pub fn SealedBlock::profile_id(self : SealedBlock) -> String {
  self.profile_id
}

///|
pub fn SealedBlock::block_height(self : SealedBlock) -> Int64 {
  self.block_height
}

///|
pub fn SealedBlock::state_root(self : SealedBlock) -> @ct.Digest32 {
  self.state_root
}

///|
pub fn SealedBlock::receipt_root(self : SealedBlock) -> @ct.Digest32 {
  self.receipt_root
}

///|
pub fn SealedBlock::total_gas(self : SealedBlock) -> Int64 {
  self.total_gas
}

///|
pub fn SealedBlock::block_gas_cap(self : SealedBlock) -> Int64 {
  self.block_gas_cap
}

///|
pub fn SealedBlock::cursor(self : SealedBlock) -> Int {
  self.cursor
}

///|
pub fn SealedBlock::receipts(self : SealedBlock) -> Array[TxReceipt] {
  self.receipts.copy()
}

///|
pub fn SealedBlock::final_store_snapshot(self : SealedBlock) -> StateStore {
  self.final_store.clone()
}

///|
/// Package-abstract committed block receipt (`SCR-025`, `SCR-032`, `SCR-038`).
#derive(Eq, Debug)
pub struct CommittedBlock {
  priv commit_seq : Int64
  priv seal_id : Int64
  priv block_id : @ct.Digest32
  priv parent_root : @ct.Digest32
  priv profile_id : String
  priv block_height : Int64
  priv state_root : @ct.Digest32
  priv receipt_root : @ct.Digest32
  priv total_gas : Int64
  priv cursor : Int
  priv receipts : Array[TxReceipt]
  priv idempotent_replay : Bool
}

///|
pub fn CommittedBlock::commit_seq(self : CommittedBlock) -> Int64 {
  self.commit_seq
}

///|
pub fn CommittedBlock::seal_id(self : CommittedBlock) -> Int64 {
  self.seal_id
}

///|
pub fn CommittedBlock::block_id(self : CommittedBlock) -> @ct.Digest32 {
  self.block_id
}

///|
pub fn CommittedBlock::parent_root(self : CommittedBlock) -> @ct.Digest32 {
  self.parent_root
}

///|
pub fn CommittedBlock::profile_id(self : CommittedBlock) -> String {
  self.profile_id
}

///|
pub fn CommittedBlock::block_height(self : CommittedBlock) -> Int64 {
  self.block_height
}

///|
pub fn CommittedBlock::state_root(self : CommittedBlock) -> @ct.Digest32 {
  self.state_root
}

///|
pub fn CommittedBlock::receipt_root(self : CommittedBlock) -> @ct.Digest32 {
  self.receipt_root
}

///|
pub fn CommittedBlock::total_gas(self : CommittedBlock) -> Int64 {
  self.total_gas
}

///|
pub fn CommittedBlock::cursor(self : CommittedBlock) -> Int {
  self.cursor
}

///|
pub fn CommittedBlock::receipts(self : CommittedBlock) -> Array[TxReceipt] {
  self.receipts.copy()
}

///|
pub fn CommittedBlock::is_idempotent_replay(self : CommittedBlock) -> Bool {
  self.idempotent_replay
}
