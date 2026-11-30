///|
/// Core types, step bindings, declarative phase/guard rule table,
/// durable journal snapshots, and error mappings for `libs/crypto_sessions/`.
/// Covers `SCR-037`, `sign.bind`, `sign.recover`, and `pilot.*`.

///|
pub const CRYPTO_SESSIONS_VERSION : Int32 = 1

///|
pub const DEFAULT_PROTOCOL_ID : String = "selune.threshold.signing"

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
  /// Allows completion when active non-dropped participants remain >= threshold,
  /// including Round-2 dropout when at least `threshold` valid bound shares arrive.
  AllowThresholdSubset
  /// Strict signing-set binding: Round-1 dropouts before Round-2 lock are excluded;
  /// a Round-2 dropout aborts the attempt without reopening nonces so a new attempt can run.
  RequireFullSigningSetOrRetry
}

///|
/// Profile recovery policy (`SCR-037`, `sign.recover`, `pilot.recover`).
#derive(Eq, Debug)
pub(all) enum RecoveryPolicy {
  /// Durable journal-only recovery without retaining volatile request handles:
  /// unresolved nonces stay unavailable for new signing requests, and spent
  /// share receipts are re-returned idempotently only for the exact accepted package.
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
/// Authorized signer context for a specific session attempt (`SCR-037`, `sign.bind`).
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
  transcript_digest : @ct.Digest32
}

///|
#derive(Eq, Debug)
pub(all) struct ParticipantCommitment {
  signer_id : String
  commitment : String
}

///|
/// Round 1 commitment disclosure bound to suite, session, attempt, round, role, route, transcript, and commitment.
#derive(Eq, Debug)
pub(all) struct CommitmentMessage {
  profile_name : String
  message_digest : @ct.Digest32
  binding : StepBinding
}

///|
/// Round 2 authenticated signing package bound to context, route, round, active commitments, transcript, and commitment.
#derive(Eq, Debug)
pub(all) struct AuthenticatedPackage {
  context : SigningContext
  binding : StepBinding
  active_commitments : Array[ParticipantCommitment]
  package_id : String
}

///|
/// Round 3 share receipt bound to the exact accepted package and spent nonce reservation.
#derive(Eq, Debug)
pub(all) struct ShareReceipt {
  signer_id : String
  package_id : String
  binding : StepBinding
  share_ref : String
  share_digest : @ct.Digest32
}

///|
#derive(Eq, Debug)
pub(all) struct CompletionOutcome {
  receipt : ShareReceipt
  idempotent_replay : Bool
}

///|
/// Final deterministic threshold signature outcome of a completed coordinator session.
#derive(Eq, Debug)
pub(all) struct ThresholdSignature {
  profile_name : String
  suite : @ct.CryptoSuite
  session_id : String
  attempt_id : Int32
  message_digest : @ct.Digest32
  round2_transcript_digest : @ct.Digest32
  participating_signers : Array[String]
  share_receipts : Array[ShareReceipt]
  signature_ref : String
  signature_digest : @ct.Digest32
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
    | DuplicateSession(_) => ConflictDetected
    UnknownAlias(_)
    | UnknownKeyPolicy(_)
    | UnauthorizedOperation(_)
    | UnknownParticipant(_) => UnauthorizedOperation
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
    StaleVolatileHandle(_) => StaleTicket
    UnresolvedDispatch(_) => UnresolvedProviderOutcome
    ResourceLimitExceeded(_) => SizeLimitExceeded
  }
}

///|
/// Pure durable journal entry persisted by `SessionProvider` (contains ZERO volatile handles).
#derive(Eq, Debug)
pub(all) struct JournalEntry {
  nonce : @ct.NonceIdentity
  context : SigningContext
  commitment : String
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
/// Serializable, handle-free durable provider journal snapshot used for crash recovery.
#derive(Eq, Debug)
pub(all) struct JournalSnapshot {
  version : Int32
  recovery_epoch : Int32
  snapshot_count : Int32
  work_units_used : Int64
  ceiling : @ct.ResourceCeiling
  aliases : Array[AliasBinding]
  policies : Array[@ct.KeyPolicy]
  entries : Array[JournalEntry]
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
/// Serializable durable coordinator snapshot for crash recovery.
#derive(Eq, Debug)
pub(all) struct CoordinatorSnapshot {
  version : Int32
  profile : ThresholdProfile
  session_id : String
  attempt_id : Int32
  coordinator_id : String
  message_digest : @ct.Digest32
  roster : Array[String]
  initial_transcript_digest : @ct.Digest32
  phase : CoordinatorPhase
  commitments : Array[ParticipantCommitment]
  dropped_signers : Array[DroppedSignerRecord]
  active_commitments : Array[ParticipantCommitment]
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
