///|
/// Core types, validated opaque cryptographic key configs, opaque custody credentials,
/// RFC 9591 FROST 2-nonce commitment & share messages, declarative phase/guard rule table,
/// hash-chained restart-durable `DurableJournalStore`, and error mappings for `libs/crypto_sessions/`.
/// Covers `SCR-037`, `sign.bind`, `sign.recover`, `pilot.*`, and `RB-22`.

///|
pub const CRYPTO_SESSIONS_VERSION : Int32 = 4

///|
pub const DEFAULT_PROTOCOL_ID : String = "selune.threshold.signing"

///|
let g_store_lineage_counter : Ref[Int64] = { val: 0L, }

///|
fn next_lineage_counter() -> Int64 {
  g_store_lineage_counter.val = g_store_lineage_counter.val + 1L
  g_store_lineage_counter.val
}

///|
#derive(Eq, Debug)
pub(all) enum SessionRole {
  Coordinator
  Signer
}

///|
pub fn SessionRole::wire_name(self : SessionRole) -> String {
  match self {
    Coordinator => "coordinator"
    Signer => "signer"
  }
}

///|
#derive(Eq, Debug)
pub(all) struct MessageRoute {
  sender : String
  sender_role : SessionRole
  recipient : String
  recipient_role : SessionRole
}

///|
/// Registered public cryptographic identity and threshold verifying share (`Y_i = [x_i]B`)
/// for a roster participant.
#derive(Eq, Debug)
pub(all) struct ParticipantPublicKey {
  signer_id : String
  participant_index : Int32
  identity_public_key : Bytes
  verifying_share : Bytes
}

///|
/// Validated opaque t-of-n group key configuration binding the group Ed25519 public key `Y`,
/// the coordinator Ed25519 transport authentication key, and every participant's
/// transport identity public key and threshold verifying share `Y_i`.
/// All fields are `priv` so callers MUST construct via validated `GroupKeyConfig::new`.
#derive(Eq, Debug)
pub struct GroupKeyConfig {
  priv threshold : Int32
  priv group_public_key : Bytes
  priv coordinator_public_key : Bytes
  priv participants : Array[ParticipantPublicKey]
}

///|
pub fn GroupKeyConfig::new(
  threshold : Int32,
  group_public_key : Bytes,
  coordinator_public_key : Bytes,
  participants : Array[ParticipantPublicKey],
) -> GroupKeyConfig raise SessionError {
  if threshold <= 0 || participants.length() < threshold {
    raise InvalidConfig("group key participant count outside threshold")
  }
  ed25519_validate_point(coordinator_public_key)
  let sorted = participants.copy()
  sorted.sort_by(fn(a, b) { lexical_compare_str(a.signer_id, b.signer_id) })
  for i = 0; i < sorted.length(); i = i + 1 {
    if sorted[i].signer_id.length() == 0 {
      raise InvalidConfig("participant signer_id must be non-empty")
    }
    if i > 0 && sorted[i].signer_id == sorted[i - 1].signer_id {
      raise InvalidConfig(
        "duplicate participant in group keys: " + sorted[i].signer_id,
      )
    }
  }
  verify_threshold_group_keys(threshold, group_public_key, sorted)
  { threshold, group_public_key, coordinator_public_key, participants: sorted, }
}

///|
pub fn GroupKeyConfig::threshold(self : GroupKeyConfig) -> Int32 {
  self.threshold
}

///|
pub fn GroupKeyConfig::group_public_key(self : GroupKeyConfig) -> Bytes {
  self.group_public_key
}

///|
pub fn GroupKeyConfig::coordinator_public_key(self : GroupKeyConfig) -> Bytes {
  self.coordinator_public_key
}

///|
pub fn GroupKeyConfig::participants(
  self : GroupKeyConfig,
) -> Array[ParticipantPublicKey] {
  self.participants.copy()
}

///|
pub fn GroupKeyConfig::roster(self : GroupKeyConfig) -> Array[String] {
  let out : Array[String] = []
  for p in self.participants {
    out.push(p.signer_id)
  }
  out
}

///|
pub fn GroupKeyConfig::participant(
  self : GroupKeyConfig,
  signer_id : String,
) -> ParticipantPublicKey? {
  for p in self.participants {
    if p.signer_id == signer_id {
      return Some(p)
    }
  }
  None
}

///|
/// Constructs a validated sub-roster `GroupKeyConfig` preserving the same threshold group key `Y`
/// and participant indices (used when retrying after participant dropout).
pub fn GroupKeyConfig::subset(
  self : GroupKeyConfig,
  keep_signers : Array[String],
) -> GroupKeyConfig raise SessionError {
  let kept : Array[ParticipantPublicKey] = []
  for p in self.participants {
    if roster_contains(keep_signers, p.signer_id) {
      kept.push(p)
    }
  }
  GroupKeyConfig::new(
    self.threshold,
    self.group_public_key,
    self.coordinator_public_key,
    kept,
  )
}

///|
/// Strictly encapsulated coordinator transport identity credentials (`priv` fields;
/// private seed is never readable outside this package and never exported in snapshots).
pub struct CoordinatorCredentials {
  priv coordinator_id : String
  priv identity_seed : Bytes
  priv identity_public_key : Bytes
}

///|
pub fn CoordinatorCredentials::from_seed(
  coordinator_id : String,
  identity_seed : Bytes,
) -> CoordinatorCredentials raise SessionError {
  if coordinator_id.length() == 0 {
    raise InvalidConfig("coordinator_id must be non-empty")
  }
  let identity_public_key = ed25519_public_key_from_seed(identity_seed)
  { coordinator_id, identity_seed, identity_public_key, }
}

///|
pub fn CoordinatorCredentials::coordinator_id(
  self : CoordinatorCredentials,
) -> String {
  self.coordinator_id
}

///|
pub fn CoordinatorCredentials::public_key(
  self : CoordinatorCredentials,
) -> Bytes {
  self.identity_public_key
}

///|
/// Strictly encapsulated participant key-custody credentials (`priv` fields;
/// `identity_seed`, `nonce_secret_seed`, and `secret_share` are unreadable outside
/// this package and never serialized into durable journal snapshots).
pub struct ParticipantCredentials {
  priv signer_id : String
  priv participant_index : Int32
  priv key_id : String
  priv key_epoch : Int64
  priv identity_seed : Bytes
  priv identity_public_key : Bytes
  priv nonce_secret_seed : Bytes
  priv secret_share : Bytes
  priv verifying_share : Bytes
}

///|
pub fn ParticipantCredentials::new(
  signer_id : String,
  participant_index : Int32,
  key_id : String,
  key_epoch : Int64,
  identity_seed : Bytes,
  nonce_secret_seed : Bytes,
  secret_share : Bytes,
) -> ParticipantCredentials raise SessionError {
  if signer_id.length() == 0 || key_id.length() == 0 {
    raise InvalidConfig(
      "participant credentials signer_id and key_id must be non-empty",
    )
  }
  if participant_index <= 0 {
    raise InvalidConfig("participant_index must be positive")
  }
  if nonce_secret_seed.length() != 32 {
    raise InvalidConfig("nonce_secret_seed must be 32 bytes")
  }
  let identity_public_key = ed25519_public_key_from_seed(identity_seed)
  let verifying_share = point_base_mult_bytes(secret_share)
  {
    signer_id,
    participant_index,
    key_id,
    key_epoch,
    identity_seed,
    identity_public_key,
    nonce_secret_seed,
    secret_share,
    verifying_share,
  }
}

///|
pub fn ParticipantCredentials::signer_id(
  self : ParticipantCredentials,
) -> String {
  self.signer_id
}

///|
pub fn ParticipantCredentials::participant_index(
  self : ParticipantCredentials,
) -> Int32 {
  self.participant_index
}

///|
pub fn ParticipantCredentials::key_id(self : ParticipantCredentials) -> String {
  self.key_id
}

///|
pub fn ParticipantCredentials::key_epoch(
  self : ParticipantCredentials,
) -> Int64 {
  self.key_epoch
}

///|
pub fn ParticipantCredentials::identity_public_key(
  self : ParticipantCredentials,
) -> Bytes {
  self.identity_public_key
}

///|
pub fn ParticipantCredentials::verifying_share(
  self : ParticipantCredentials,
) -> Bytes {
  self.verifying_share
}

///|
/// Canonical binding carried by every distributed protocol step (`SCR-037`, `pilot.bind`).
#derive(Eq, Debug)
pub(all) struct StepBinding {
  suite : @ct.CryptoSuite
  session_id : String
  attempt_id : Int32
  round : Int32
  role : SessionRole
  route : MessageRoute
  transcript_digest : @ct.Digest32
  commitment : String
}

///|
/// Profile-governed dropout policy for threshold signing sessions (`SCR-037`).
#derive(Eq, Debug)
pub(all) enum DropoutPolicy {
  /// Selects a canonical `threshold`-sized active signing set in Round 2 so
  /// standby participants may drop out in Round 1 or Round 2 without aborting.
  AllowThresholdSubset
  /// Locks all non-dropped Round-1 committed participants; a Round-2 dropout
  /// aborts the attempt without reopening nonces so a fresh attempt can run.
  RequireFullSigningSetOrRetry
}

///|
/// Profile recovery policy (`SCR-037`, `sign.recover`, `pilot.recover`).
#derive(Eq, Debug)
pub(all) enum RecoveryPolicy {
  /// Write-ahead durable journal recovery with hash-chained monotonic high-water
  /// rollback protection and zero retained volatile handles.
  DurableJournalOnly
}

///|
/// Named distributed threshold signing profile (`SCR-037`).
#derive(Eq, Debug)
pub(all) struct ThresholdProfile {
  profile_name : String
  protocol_id : String
  protocol_version : Int32
  suite : @ct.CryptoSuite
  threshold : Int32
  max_participants : Int32
  dropout_policy : DropoutPolicy
  recovery_policy : RecoveryPolicy
  ceiling : @ct.ResourceCeiling
}

///|
pub fn ThresholdProfile::new(
  profile_name : String,
  protocol_id : String,
  protocol_version : Int32,
  suite : @ct.CryptoSuite,
  threshold : Int32,
  max_participants : Int32,
  dropout_policy : DropoutPolicy,
  recovery_policy : RecoveryPolicy,
  ceiling : @ct.ResourceCeiling,
) -> ThresholdProfile raise SessionError {
  if profile_name.length() == 0 {
    raise InvalidConfig("profile_name must be non-empty")
  }
  if protocol_id.length() == 0 {
    raise InvalidConfig("protocol_id must be non-empty")
  }
  if protocol_version <= 0 {
    raise InvalidConfig("protocol_version must be positive")
  }
  if threshold <= 0 || max_participants < threshold {
    raise InvalidConfig("invalid threshold/max_participants bounds")
  }
  if ceiling.max_items <= 0 ||
    ceiling.max_bytes <= 0 ||
    ceiling.max_snapshots <= 0 ||
    ceiling.max_work_units <= 0L {
    raise InvalidConfig("resource ceiling bounds must be positive")
  }
  if max_participants > ceiling.max_items {
    raise ResourceLimitExceeded("max_participants exceeds ceiling.max_items")
  }
  {
    profile_name,
    protocol_id,
    protocol_version,
    suite,
    threshold,
    max_participants,
    dropout_policy,
    recovery_policy,
    ceiling,
  }
}

///|
pub fn ThresholdProfile::frost_ed25519(
  profile_name : String,
  threshold : Int32,
  max_participants : Int32,
  dropout_policy : DropoutPolicy,
  ceiling : @ct.ResourceCeiling,
) -> ThresholdProfile raise SessionError {
  ThresholdProfile::new(
    profile_name,
    DEFAULT_PROTOCOL_ID,
    CRYPTO_SESSIONS_VERSION,
    @ct.CryptoSuite::FrostEd25519,
    threshold,
    max_participants,
    dropout_policy,
    RecoveryPolicy::DurableJournalOnly,
    ceiling,
  )
}

///|
/// Authorized signer context for a specific session attempt (`SCR-037`, `sign.bind`),
/// pinning the validated `GroupKeyConfig` (group public key `Y`, coordinator public key,
/// and participant verifying shares `Y_i`).
#derive(Eq, Debug)
pub(all) struct SigningContext {
  profile_name : String
  protocol_id : String
  protocol_version : Int32
  suite : @ct.CryptoSuite
  session_id : String
  attempt_id : Int32
  signer_id : String
  coordinator_id : String
  role : SessionRole
  message_digest : @ct.Digest32
  roster : Array[String]
  threshold : Int32
  group_keys : GroupKeyConfig
  transcript_digest : @ct.Digest32
}

///|
/// RFC 9591 FROST Round 1 hiding + binding commitment pair `(D_i = [d_i]B, E_i = [e_i]B)`.
#derive(Eq, Debug)
pub(all) struct ParticipantCommitment {
  signer_id : String
  participant_index : Int32
  commitment : String
  hiding_point : Bytes
  binding_point : Bytes
}

///|
/// Round 1 commitment disclosure carrying the RFC 9591 FROST pair `(D_i, E_i)`
/// and a per-participant Ed25519 transport signature verified by the coordinator.
#derive(Eq, Debug)
pub(all) struct CommitmentMessage {
  profile_name : String
  message_digest : @ct.Digest32
  binding : StepBinding
  hiding_point : Bytes
  binding_point : Bytes
  transport_signature : Bytes
}

///|
/// Round 2 authenticated signing package signed by the coordinator's Ed25519 identity key,
/// binding the active `(D_j, E_j)` commitment list and RFC 9591 group commitment `R = sum_j (D_j + [rho_j]E_j)`.
#derive(Eq, Debug)
pub(all) struct AuthenticatedPackage {
  context : SigningContext
  binding : StepBinding
  active_commitments : Array[ParticipantCommitment]
  group_commitment_point : Bytes
  package_id : String
  coordinator_signature : Bytes
}

///|
/// Round 3 share receipt carrying the RFC 9591 FROST scalar share
/// `s_i = (d_i + e_i * rho_i + c * lambda_i * x_i) mod L`, commitment pair `(D_i, E_i)`,
/// binding factor `rho_i`, and per-participant Ed25519 transport signature.
#derive(Eq, Debug)
pub(all) struct ShareReceipt {
  signer_id : String
  package_id : String
  binding : StepBinding
  hiding_point : Bytes
  binding_point : Bytes
  binding_factor : Bytes
  share_scalar : Bytes
  share_ref : String
  share_digest : @ct.Digest32
  transport_signature : Bytes
}

///|
#derive(Eq, Debug)
pub(all) struct CompletionOutcome {
  receipt : ShareReceipt
  idempotent_replay : Bool
}

///|
/// Final verifiable RFC 9591 FROST(Ed25519, SHA-512) threshold signature `(R, S)`
/// satisfying standard RFC 8032 verification `[S]B == R + [SHA-512(R || Y || msg) mod L]Y`.
#derive(Eq, Debug)
pub(all) struct ThresholdSignature {
  profile_name : String
  suite : @ct.CryptoSuite
  session_id : String
  attempt_id : Int32
  message_digest : @ct.Digest32
  round2_transcript_digest : @ct.Digest32
  group_public_key : Bytes
  aggregate_nonce_point : Bytes
  aggregate_scalar : Bytes
  signature_bytes : Bytes
  participating_signers : Array[String]
  share_receipts : Array[ShareReceipt]
  signature_ref : String
  signature_digest : @ct.Digest32
}

///|
/// Independently verifies that this `ThresholdSignature` is a valid standard RFC 8032
/// Ed25519 signature `(R, S)` under `group_public_key` over `message_digest.to_bytes()`.
pub fn ThresholdSignature::verify(
  self : ThresholdSignature,
) -> Unit raise SessionError {
  if self.aggregate_nonce_point.length() != 32 ||
    self.aggregate_scalar.length() != 32 ||
    self.signature_bytes.length() != 64 {
    raise InvalidShareSignature("malformed threshold signature byte lengths")
  }
  if self.signature_bytes !=
    concat_bytes([self.aggregate_nonce_point, self.aggregate_scalar]) {
    raise InvalidShareSignature(
      "signature_bytes != aggregate_nonce_point || aggregate_scalar",
    )
  }
  ed25519_verify_strict(
    self.group_public_key,
    self.message_digest.to_bytes(),
    self.signature_bytes,
  )
}

///|
#derive(Eq, Debug)
pub(all) enum AbortReason {
  InsufficientParticipants
  Round2ParticipantDropout(String)
  ExplicitAbort(String)
}

///|
#derive(Eq, Debug)
pub(all) enum CoordinatorPhase {
  CollectingCommitments
  CollectingShares
  Completed(ThresholdSignature)
  Aborted(AbortReason)
}

///|
#derive(Eq, Debug)
pub(all) enum AdmissionStatus {
  Accepted
  DuplicateIgnored
}

///|
/// Exact bounded signing fixture phases (`phases.qnt` / `pilot.*`).
#derive(Eq, Debug)
pub(all) enum NoncePhase {
  Ready
  Reserved
  Committed
  Pending
  Spent
}

///|
#derive(Eq, Debug)
pub(all) enum PhaseOperation {
  Reserve
  Publish
  Begin
  Finish
  Restore
}

///|
#derive(Eq, Debug)
pub(all) enum PhaseGuard {
  FreshNonce
  DurableReservation
  BoundPackage
  BoundRequest
  StoredRequest
}

///|
#derive(Eq, Debug)
pub(all) struct PhaseRule {
  clause_id : String
  from : NoncePhase
  operation : PhaseOperation
  to : NoncePhase
  condition : PhaseGuard
  requirement : String
}

///|
/// Declarative phase transition table aligned with `openspec/changes/selune-v030/verification/signing/phases.qnt`.
pub fn phase_rules() -> Array[PhaseRule] {
  [
    {
      clause_id: "pilot.reserve",
      from: Ready,
      operation: Reserve,
      to: Reserved,
      condition: FreshNonce,
      requirement: "When allocating a nonce for a new attempt, the provider shall reject an identity it has already reserved.",
    },
    {
      clause_id: "pilot.publish",
      from: Reserved,
      operation: Publish,
      to: Committed,
      condition: DurableReservation,
      requirement: "When publishing a commitment, the signer shall have a durable nonce reservation for the attempt.",
    },
    {
      clause_id: "pilot.bind",
      from: Committed,
      operation: Begin,
      to: Pending,
      condition: BoundPackage,
      requirement: "When starting signing, the signer shall accept only a package bound to its expected context, route, round and commitment.",
    },
    {
      clause_id: "pilot.finish",
      from: Pending,
      operation: Finish,
      to: Spent,
      condition: BoundRequest,
      requirement: "When completing signing, the provider shall mark the reservation spent for the bound request before releasing a share.",
    },
    {
      clause_id: "pilot.recover",
      from: Pending,
      operation: Restore,
      to: Pending,
      condition: StoredRequest,
      requirement: "When recovering unresolved signing, the signer shall restore the original request and keep its nonce unavailable for any new signing request.",
    },
  ]
}

///|
pub fn advance_phase(
  phase : NoncePhase,
  operation : PhaseOperation,
  condition : PhaseGuard,
) -> NoncePhase raise SessionError {
  for rule in phase_rules() {
    if rule.from == phase &&
      rule.operation == operation &&
      rule.condition == condition {
      return rule.to
    }
  }
  raise InvalidPhase("invalid phase transition")
}

///|
#derive(Eq, Debug)
pub(all) suberror SessionError {
  InvalidConfig(String)
  ConflictingAlias(String)
  UnknownAlias(String)
  ConflictingPolicy(String)
  UnknownKeyPolicy(String)
  RevokedKey(String)
  UnauthorizedOperation(String)
  AuthenticationFailed(String)
  InvalidShareSignature(String)
  NonceAlreadyReserved(String)
  MissingReservation(String)
  WrongContext(String)
  WrongSession(String)
  StaleAttempt(String)
  RouteMismatch(String)
  RoundMismatch(String)
  TranscriptMismatch(String)
  CommitmentMismatch(String)
  WrongPackage(String)
  InvalidPhase(String)
  StaleVolatileHandle(String)
  UnresolvedDispatch(String)
  RollbackRejected(String)
  JournalPersistFailed(String)
  JournalLockedByActiveProcess(String)
  ConflictingCommitment(String)
  ConflictingShare(String)
  UnknownParticipant(String)
  ParticipantDropped(String)
  InsufficientCommitments(String)
  SessionNotFound(String)
  DuplicateSession(String)
  ResourceLimitExceeded(String)
  CorruptedJournal(String)
}

///|
/// Stable cross-target error code mapping (`SCR-008`, `SCR-037`).
pub fn SessionError::error_code(self : SessionError) -> @ct.ProtocolErrorCode {
  match self {
    InvalidConfig(_) | CorruptedJournal(_) => InvalidEncoding
    ConflictingAlias(_)
    | ConflictingPolicy(_)
    | ConflictingCommitment(_)
    | ConflictingShare(_)
    | DuplicateSession(_)
    | JournalLockedByActiveProcess(_) => ConflictDetected
    UnknownAlias(_)
    | UnknownKeyPolicy(_)
    | UnauthorizedOperation(_)
    | UnknownParticipant(_) => UnauthorizedOperation
    AuthenticationFailed(_) | InvalidShareSignature(_) => InvalidProof
    RevokedKey(_) => RevokedKey
    NonceAlreadyReserved(_) => NonceAlreadyReserved
    MissingReservation(_)
    | WrongContext(_)
    | WrongSession(_)
    | StaleAttempt(_)
    | RouteMismatch(_)
    | RoundMismatch(_)
    | TranscriptMismatch(_)
    | CommitmentMismatch(_)
    | WrongPackage(_)
    | InvalidPhase(_)
    | ParticipantDropped(_)
    | InsufficientCommitments(_)
    | SessionNotFound(_) => BoundaryMismatch
    StaleVolatileHandle(_) | RollbackRejected(_) => StaleTicket
    UnresolvedDispatch(_) | JournalPersistFailed(_) => UnresolvedProviderOutcome
    ResourceLimitExceeded(_) => SizeLimitExceeded
  }
}

///|
/// Pure durable journal entry persisted by `SessionProvider` (ZERO plaintext secrets,
/// ZERO volatile handles). `sealed_nonce_salt` is `priv` and stores only the XOR-sealed
/// 64-byte RFC 9591 randomness under custodied `nonce_secret_seed` while pre-`Spent`,
/// and is wiped to empty bytes when transitioning to `Spent`.
#derive(Eq, Debug)
pub struct JournalEntry {
  nonce : @ct.NonceIdentity
  context : SigningContext
  commitment : String
  hiding_point : Bytes
  binding_point : Bytes
  priv sealed_nonce_salt : Bytes
  phase : NoncePhase
  accepted : AuthenticatedPackage?
  request_identity : @ct.RequestIdentity?
  completed_package_id : String?
  share_receipt : ShareReceipt?
  provider_outcome : @ct.ProviderOutcome
  reservations : Int32
  launches : Int32
  completions : Int32
  recovery_count : Int32
}

///|
#derive(Eq, Debug)
pub(all) struct AliasBinding {
  alias_name : String
  nonce : @ct.NonceIdentity
}

///|
/// Framed hash-chained durable journal record persisted write-ahead.
#derive(Eq, Debug)
pub(all) struct FramedJournalRecord {
  version : Int32
  lineage_id : @ct.Digest32
  seq : Int64
  entry_count : Int32
  prev_checksum : @ct.Digest32
  payload_bytes : Bytes
  checksum : @ct.Digest32
  chain_digest : @ct.Digest32
  journal_signature : Bytes
}

///|
/// Serializable, handle-free, secret-free durable provider journal snapshot bound to
/// `(lineage_id, seq, prev_checksum, checksum, chain_digest)` and signed by the provider.
#derive(Eq, Debug)
pub(all) struct JournalSnapshot {
  version : Int32
  lineage_id : @ct.Digest32
  seq : Int64
  entry_count : Int32
  recovery_epoch : Int32
  snapshot_count : Int32
  work_units_used : Int64
  signer_id : String
  identity_public_key : Bytes
  ceiling : @ct.ResourceCeiling
  aliases : Array[AliasBinding]
  policies : Array[@ct.KeyPolicy]
  entries : Array[JournalEntry]
  prev_checksum : @ct.Digest32
  checksum : @ct.Digest32
  chain_digest : @ct.Digest32
  journal_signature : Bytes
}

///|
fn derive_random_lineage_id(
  domain : String,
  path_hint : String,
  entropy_32 : Bytes,
  ctr : Int64,
) -> @ct.Digest32 {
  let buf : Array[Byte] = []
  push_str(buf, domain)
  push_str(buf, path_hint)
  push_bytes_lp(buf, entropy_32)
  push_i64_be(buf, ctr)
  sha256_bytes(buf)
}

///|
/// Strictly encapsulated write-ahead durable journal store tracking monotonic
/// `(lineage_id, high_water_seq, prev_checksum, last_checksum, chain_digest)`.
/// Supports both in-memory sinks (`new`, `with_sink`) and restart-durable atomic
/// fsynced POSIX file persistence with exclusive `flock(2)` (`open_file` on native targets).
/// All fields are `priv` and fault injection is package-private (`RB-22`).
pub struct DurableJournalStore {
  priv lineage_id : @ct.Digest32
  priv file_path : String?
  priv mut lock_fd : Int32
  priv mut closed : Bool
  priv mut high_water_seq : Int64
  priv mut prev_checksum : @ct.Digest32
  priv mut last_checksum : @ct.Digest32
  priv mut chain_digest : @ct.Digest32
  priv mut latest_frame : FramedJournalRecord?
  priv mut latest_snapshot : JournalSnapshot?
  priv mut persist_count : Int32
  priv persist_hook : ((Bytes, Int64) -> Unit raise SessionError)?
}

///|
pub fn DurableJournalStore::new() -> DurableJournalStore {
  let ctr = next_lineage_counter()
  let entropy = wal_io_lineage_entropy()
  let lineage_id = derive_random_lineage_id(
    "selune.wal.mem-lineage.v4", "", entropy, ctr,
  )
  let zero = @ct.Digest32::zero()
  let genesis_chain = compute_journal_chain_digest(lineage_id, 0L, zero, zero)
  {
    lineage_id,
    file_path: None,
    lock_fd: -1,
    closed: false,
    high_water_seq: 0L,
    prev_checksum: zero,
    last_checksum: zero,
    chain_digest: genesis_chain,
    latest_frame: None,
    latest_snapshot: None,
    persist_count: 0,
    persist_hook: None,
  }
}

///|
pub fn DurableJournalStore::with_sink(
  persist_hook : (Bytes, Int64) -> Unit raise SessionError,
) -> DurableJournalStore {
  let ctr = next_lineage_counter()
  let entropy = wal_io_lineage_entropy()
  let lineage_id = derive_random_lineage_id(
    "selune.wal.sink-lineage.v4", "", entropy, ctr,
  )
  let zero = @ct.Digest32::zero()
  let genesis_chain = compute_journal_chain_digest(lineage_id, 0L, zero, zero)
  {
    lineage_id,
    file_path: None,
    lock_fd: -1,
    closed: false,
    high_water_seq: 0L,
    prev_checksum: zero,
    last_checksum: zero,
    chain_digest: genesis_chain,
    latest_frame: None,
    latest_snapshot: None,
    persist_count: 0,
    persist_hook: Some(persist_hook),
  }
}

///|
/// Opens or creates a restart-durable, exclusively locked (`flock(LOCK_EX | LOCK_NB)`),
/// atomic fsynced POSIX file-backed journal store (native target).
/// - Denies concurrent opens on the same path with `JournalLockedByActiveProcess` (kills Probe H).
/// - Generates a fresh OS-random 256-bit `lineage_id` via `getrandom(2)` on genesis (Note 9).
/// - Reopening an existing file decodes `(lineage_id, high_water_seq, last_checksum,
///   chain_digest, latest_frame, latest_snapshot)` directly from disk so
///   `SessionProvider::restore_latest` works across real process restarts without
///   any in-memory snapshot variable (`RB-22` probe S defense).
pub fn DurableJournalStore::open_file(
  path : String,
) -> DurableJournalStore raise SessionError {
  if path.length() == 0 {
    raise InvalidConfig("durable journal file path must be non-empty")
  }
  let lock_fd = wal_io_lock_open(path)
  errdefer (wal_io_lock_close(lock_fd) catch { _ => () })
  match wal_io_read_file(path) {
    None => {
      let ctr = next_lineage_counter()
      let entropy = wal_io_getrandom(32)
      let lineage_id = derive_random_lineage_id(
        "selune.wal.file-lineage.v4", path, entropy, ctr,
      )
      let zero = @ct.Digest32::zero()
      let genesis_chain = compute_journal_chain_digest(
        lineage_id, 0L, zero, zero,
      )
      let genesis_frame : FramedJournalRecord = {
        version: CRYPTO_SESSIONS_VERSION,
        lineage_id,
        seq: 0L,
        entry_count: 0,
        prev_checksum: zero,
        payload_bytes: Bytes::from_array([]),
        checksum: zero,
        chain_digest: genesis_chain,
        journal_signature: Bytes::from_array([]),
      }
      let wire_bytes = encode_durable_file_record(genesis_frame)
      wal_io_atomic_write(path, wire_bytes)
      {
        lineage_id,
        file_path: Some(path),
        lock_fd,
        closed: false,
        high_water_seq: 0L,
        prev_checksum: zero,
        last_checksum: zero,
        chain_digest: genesis_chain,
        latest_frame: None,
        latest_snapshot: None,
        persist_count: 0,
        persist_hook: None,
      }
    }
    Some(raw) => {
      let rec = decode_durable_file_record(raw)
      let (restored_frame, restored_snapshot) = if rec.seq > 0L {
        let decoded_snap = decode_journal_snapshot(rec)
        (Some(rec), Some(decoded_snap))
      } else {
        (None, None)
      }
      {
        lineage_id: rec.lineage_id,
        file_path: Some(path),
        lock_fd,
        closed: false,
        high_water_seq: rec.seq,
        prev_checksum: rec.prev_checksum,
        last_checksum: rec.checksum,
        chain_digest: rec.chain_digest,
        latest_frame: restored_frame,
        latest_snapshot: restored_snapshot,
        persist_count: 0,
        persist_hook: None,
      }
    }
  }
}

///|
/// Explicitly closes this `DurableJournalStore` handle and releases any exclusive POSIX
/// `flock(2)` lock held on `<path>.lock`. Further writes or restores on a closed store fail.
pub fn DurableJournalStore::close(
  self : DurableJournalStore,
) -> Unit raise SessionError {
  if self.closed {
    return
  }
  self.closed = true
  if self.lock_fd >= 0 {
    let fd = self.lock_fd
    self.lock_fd = -1
    wal_io_lock_close(fd)
  }
}

///|
pub fn DurableJournalStore::is_closed(self : DurableJournalStore) -> Bool {
  self.closed
}

///|
pub fn DurableJournalStore::lineage_id(
  self : DurableJournalStore,
) -> @ct.Digest32 {
  self.lineage_id
}

///|
pub fn DurableJournalStore::is_file_backed(self : DurableJournalStore) -> Bool {
  self.file_path is Some(_)
}

///|
pub fn DurableJournalStore::high_water_seq(self : DurableJournalStore) -> Int64 {
  self.high_water_seq
}

///|
pub fn DurableJournalStore::prev_checksum(
  self : DurableJournalStore,
) -> @ct.Digest32 {
  self.prev_checksum
}

///|
pub fn DurableJournalStore::last_checksum(
  self : DurableJournalStore,
) -> @ct.Digest32 {
  self.last_checksum
}

///|
pub fn DurableJournalStore::chain_digest(
  self : DurableJournalStore,
) -> @ct.Digest32 {
  self.chain_digest
}

///|
pub fn DurableJournalStore::persist_count(self : DurableJournalStore) -> Int32 {
  self.persist_count
}

///|
pub fn DurableJournalStore::latest_frame(
  self : DurableJournalStore,
) -> FramedJournalRecord? {
  self.latest_frame
}

///|
pub fn DurableJournalStore::latest_snapshot(
  self : DurableJournalStore,
) -> JournalSnapshot? {
  self.latest_snapshot
}

///|
/// Package-private write-ahead persist enforcing:
/// 1. Open store handle (not closed)
/// 2. Strict lineage match, monotonic `+1` sequence advancement, and hash-chain continuity
/// 3. On-disk re-read and high-water/lineage verification BEFORE overwriting file-backed WAL
/// 4. Atomic fsynced rename write BEFORE mutating in-memory store state
fn DurableJournalStore::persist_snapshot(
  self : DurableJournalStore,
  snapshot : JournalSnapshot,
) -> FramedJournalRecord raise SessionError {
  if self.closed {
    raise JournalPersistFailed("cannot persist to a closed DurableJournalStore")
  }
  if snapshot.lineage_id != self.lineage_id {
    raise RollbackRejected("durable journal lineage_id mismatch")
  }
  if snapshot.seq != self.high_water_seq + 1L {
    raise RollbackRejected(
      "refused non-monotonic durable journal write: seq != high_water_seq + 1",
    )
  }
  if snapshot.prev_checksum != self.last_checksum {
    raise RollbackRejected(
      "refused broken hash-chain journal write: prev_checksum != last_checksum",
    )
  }
  if snapshot.journal_signature.length() != 64 {
    raise CorruptedJournal(
      "snapshot missing 64-byte provider journal_signature before durable persist",
    )
  }
  let frame = frame_journal_snapshot(snapshot)
  if snapshot.checksum != frame.checksum ||
    snapshot.chain_digest != frame.chain_digest ||
    snapshot.entry_count != frame.entry_count {
    raise CorruptedJournal("snapshot framing mismatch before durable persist")
  }
  // Defense-in-depth (Probe H): re-read and verify on-disk high-water/lineage before overwrite.
  match self.file_path {
    Some(path) => {
      match wal_io_read_file(path) {
        None =>
          raise RollbackRejected(
            "durable journal file disappeared on disk before write-ahead persist",
          )
        Some(disk_raw) => {
          let disk_rec = decode_durable_file_record(disk_raw)
          if disk_rec.lineage_id != self.lineage_id ||
            disk_rec.seq != self.high_water_seq ||
            disk_rec.checksum != self.last_checksum ||
            disk_rec.chain_digest != self.chain_digest {
            raise RollbackRejected(
              "on-disk durable journal diverged from handle high-water state before persist",
            )
          }
        }
      }
      let wire_bytes = encode_durable_file_record(frame)
      wal_io_atomic_write(path, wire_bytes)
      match self.persist_hook {
        Some(hook) => hook(wire_bytes, frame.seq)
        None => ()
      }
    }
    None => {
      let wire_bytes = encode_durable_file_record(frame)
      match self.persist_hook {
        Some(hook) => hook(wire_bytes, frame.seq)
        None => ()
      }
    }
  }
  self.high_water_seq = frame.seq
  self.prev_checksum = frame.prev_checksum
  self.last_checksum = frame.checksum
  self.chain_digest = frame.chain_digest
  self.latest_frame = Some(frame)
  self.latest_snapshot = Some(snapshot)
  self.persist_count = self.persist_count + 1
  frame
}

///|
/// Action returned by journal-only crash reconciliation.
#derive(Eq, Debug)
pub(all) enum RecoveryAction {
  NeedsPublish(String)
  AwaitingPackage(String)
  ResumePending(SigningRequest)
  AlreadySpent(ShareReceipt)
}

///|
#derive(Eq, Debug)
pub(all) struct DroppedSignerRecord {
  signer_id : String
  reason : String
}

///|
#derive(Eq, Debug)
pub(all) struct IssuedPackageRecord {
  signer_id : String
  pkg : AuthenticatedPackage
}

///|
/// Serializable durable coordinator snapshot for crash recovery (contains ZERO private keys).
#derive(Eq, Debug)
pub(all) struct CoordinatorSnapshot {
  version : Int32
  profile : ThresholdProfile
  session_id : String
  attempt_id : Int32
  coordinator_id : String
  message_digest : @ct.Digest32
  group_keys : GroupKeyConfig
  roster : Array[String]
  initial_transcript_digest : @ct.Digest32
  phase : CoordinatorPhase
  commitments : Array[ParticipantCommitment]
  dropped_signers : Array[DroppedSignerRecord]
  active_commitments : Array[ParticipantCommitment]
  group_commitment_point : Bytes?
  round2_transcript_digest : @ct.Digest32?
  issued_packages : Array[IssuedPackageRecord]
  shares : Array[ShareReceipt]
  work_units_used : Int64
  snapshot_count : Int32
}

///|
/// Serializable durable multi-session hub snapshot.
#derive(Eq, Debug)
pub(all) struct SessionHubSnapshot {
  version : Int32
  ceiling : @ct.ResourceCeiling
  work_units_used : Int64
  snapshot_count : Int32
  sessions : Array[CoordinatorSnapshot]
}
