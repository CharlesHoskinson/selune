///|
/// Durable `SessionProvider` and `Signer` state machine with key-policy
/// enforcement, physical nonce reservation uniqueness, authenticated package
/// validation, and durable journal-only crash recovery without volatile handles.
/// Covers `SCR-037`, `sign.bind`, `sign.recover`, and `pilot.reserve`..`pilot.recover`.

///|
fn check_str_bytes(
  s : String,
  limit : Int32,
  label : String,
) -> Unit raise SessionError {
  if utf8_bytes(s).length() > limit {
    raise ResourceLimitExceeded(label + " exceeds ceiling.max_bytes")
  }
}

///|
fn roster_contains(roster : Array[String], id : String) -> Bool {
  for m in roster {
    if m == id {
      return true
    }
  }
  false
}

///|
fn context_byte_size(ctx : SigningContext) -> Int32 {
  let mut total = utf8_bytes(ctx.profile_name).length() +
    utf8_bytes(ctx.protocol_id).length() +
    utf8_bytes(ctx.session_id).length() +
    utf8_bytes(ctx.signer_id).length() +
    utf8_bytes(ctx.coordinator_id).length() +
    64
  for m in ctx.roster {
    total = total + utf8_bytes(m).length()
  }
  total
}

///|
fn package_byte_size(pkg : AuthenticatedPackage) -> Int32 {
  let mut total = context_byte_size(pkg.context) +
    utf8_bytes(pkg.package_id).length() +
    utf8_bytes(pkg.binding.session_id).length() +
    utf8_bytes(pkg.binding.commitment).length() +
    utf8_bytes(pkg.binding.route.sender).length() +
    utf8_bytes(pkg.binding.route.recipient).length() +
    32
  for pc in pkg.active_commitments {
    total = total +
      utf8_bytes(pc.signer_id).length() +
      utf8_bytes(pc.commitment).length()
  }
  total
}

///|
/// Independently constructs an authorized `SigningContext` for a signer participant
/// in a named threshold signing session attempt.
pub fn SigningContext::new(
  profile : ThresholdProfile,
  session_id : String,
  attempt_id : Int32,
  signer_id : String,
  coordinator_id : String,
  message_digest : @ct.Digest32,
  roster : Array[String],
) -> SigningContext raise SessionError {
  if session_id.length() == 0 {
    raise InvalidConfig("session_id must be non-empty")
  }
  if attempt_id <= 0 {
    raise InvalidConfig("attempt_id must be positive")
  }
  if signer_id.length() == 0 || coordinator_id.length() == 0 {
    raise InvalidConfig("signer_id and coordinator_id must be non-empty")
  }
  if signer_id == coordinator_id {
    raise InvalidConfig("signer_id must differ from coordinator_id")
  }
  let canonical_roster = canonicalize_roster(roster)
  if canonical_roster.length() < profile.threshold ||
    canonical_roster.length() > profile.max_participants {
    raise InvalidConfig("roster length outside profile threshold bounds")
  }
  if !roster_contains(canonical_roster, signer_id) {
    raise UnknownParticipant("signer_id not present in canonical roster")
  }
  let transcript_digest = compute_initial_transcript_digest(
    profile, session_id, attempt_id, coordinator_id, canonical_roster, message_digest,
  )
  let ctx : SigningContext = {
    profile_name: profile.profile_name,
    protocol_id: profile.protocol_id,
    protocol_version: profile.protocol_version,
    suite: profile.suite,
    session_id,
    attempt_id,
    signer_id,
    coordinator_id,
    role: Signer,
    message_digest,
    roster: canonical_roster,
    threshold: profile.threshold,
    transcript_digest,
  }
  if context_byte_size(ctx) > profile.ceiling.max_bytes {
    raise ResourceLimitExceeded("signing context exceeds ceiling.max_bytes")
  }
  ctx
}

///|
/// Volatile in-memory signing request handle invalidated by crash/restart.
#derive(Eq, Debug)
pub struct SigningRequest {
  nonce : @ct.NonceIdentity
  envelope : AuthenticatedPackage
  request_identity : @ct.RequestIdentity
  dispatch_epoch : Int32
  token : String
}

///|
pub fn SigningRequest::nonce(self : SigningRequest) -> @ct.NonceIdentity {
  self.nonce
}

///|
pub fn SigningRequest::envelope(self : SigningRequest) -> AuthenticatedPackage {
  self.envelope
}

///|
pub fn SigningRequest::request_identity(
  self : SigningRequest,
) -> @ct.RequestIdentity {
  self.request_identity
}

///|
pub fn SigningRequest::dispatch_epoch(self : SigningRequest) -> Int32 {
  self.dispatch_epoch
}

///|
/// Durable signing provider enforcing physical nonce one-use, key policies,
/// resource ceilings, and journal-only crash recovery.
pub struct SessionProvider {
  aliases : Map[String, @ct.NonceIdentity]
  policies : Map[String, @ct.KeyPolicy]
  journal : Map[String, JournalEntry]
  open_requests : Map[String, String]
  ceiling : @ct.ResourceCeiling
  mut recovery_epoch : Int32
  mut snapshot_count : Int32
  mut work_units_used : Int64
  mut next_token_seq : Int64
}

///|
pub struct Signer {
  provider : SessionProvider
  nonce : @ct.NonceIdentity
  alias_name : String
  context : SigningContext
}

///|
pub fn SessionProvider::new(
  bindings : Array[(String, @ct.NonceIdentity)],
  policies : Array[@ct.KeyPolicy],
  ceiling : @ct.ResourceCeiling,
) -> SessionProvider raise SessionError {
  if ceiling.max_items <= 0 ||
    ceiling.max_bytes <= 0 ||
    ceiling.max_snapshots <= 0 ||
    ceiling.max_work_units <= 0L {
    raise InvalidConfig("resource ceiling bounds must be positive")
  }
  let aliases : Map[String, @ct.NonceIdentity] = Map([])
  for binding in bindings {
    let (name, identity) = binding
    if name.length() == 0 ||
      identity.key_id.length() == 0 ||
      identity.nonce_hex.length() == 0 {
      raise InvalidConfig("alias binding fields must be non-empty")
    }
    match aliases.get(name) {
      Some(prev) if prev != identity =>
        raise ConflictingAlias("conflicting physical nonce for alias: " + name)
      _ => aliases.set(name, identity)
    }
  }
  let policy_map : Map[String, @ct.KeyPolicy] = Map([])
  for pol in policies {
    if pol.key_id.length() == 0 {
      raise InvalidConfig("key policy key_id must be non-empty")
    }
    let pkey = policy_canonical_key(pol.key_id, pol.key_epoch)
    match policy_map.get(pkey) {
      Some(prev) if prev != pol =>
        raise ConflictingPolicy("conflicting key policy for key: " + pol.key_id)
      _ => policy_map.set(pkey, pol)
    }
  }
  {
    aliases,
    policies: policy_map,
    journal: Map([]),
    open_requests: Map([]),
    ceiling,
    recovery_epoch: 0,
    snapshot_count: 0,
    work_units_used: 0L,
    next_token_seq: 1L,
  }
}

///|
pub fn SessionProvider::add_alias(
  self : SessionProvider,
  alias_name : String,
  identity : @ct.NonceIdentity,
) -> Unit raise SessionError {
  if alias_name.length() == 0 ||
    identity.key_id.length() == 0 ||
    identity.nonce_hex.length() == 0 {
    raise InvalidConfig("alias binding fields must be non-empty")
  }
  match self.aliases.get(alias_name) {
    Some(prev) if prev != identity =>
      raise ConflictingAlias(
        "conflicting physical nonce for alias: " + alias_name,
      )
    _ => self.aliases.set(alias_name, identity)
  }
}

///|
pub fn SessionProvider::register_policy(
  self : SessionProvider,
  pol : @ct.KeyPolicy,
) -> Unit raise SessionError {
  if pol.key_id.length() == 0 {
    raise InvalidConfig("key policy key_id must be non-empty")
  }
  let pkey = policy_canonical_key(pol.key_id, pol.key_epoch)
  match self.policies.get(pkey) {
    Some(prev) if prev != pol =>
      raise ConflictingPolicy("conflicting key policy for key: " + pol.key_id)
    _ => self.policies.set(pkey, pol)
  }
}

///|
pub fn SessionProvider::revoke_key(
  self : SessionProvider,
  key_id : String,
  key_epoch : Int64,
) -> Unit raise SessionError {
  let pkey = policy_canonical_key(key_id, key_epoch)
  match self.policies.get(pkey) {
    Some(pol) => self.policies.set(pkey, { ..pol, revoked: true, })
    None => raise UnknownKeyPolicy("cannot revoke unknown key: " + key_id)
  }
}

///|
pub fn SessionProvider::resolve_alias(
  self : SessionProvider,
  alias_name : String,
) -> @ct.NonceIdentity? {
  self.aliases.get(alias_name)
}

///|
fn SessionProvider::require_identity(
  self : SessionProvider,
  alias_name : String,
) -> @ct.NonceIdentity raise SessionError {
  match self.aliases.get(alias_name) {
    Some(identity) => identity
    None => raise UnknownAlias("unknown effect alias: " + alias_name)
  }
}

///|
fn SessionProvider::require_entry(
  self : SessionProvider,
  nonce : @ct.NonceIdentity,
) -> JournalEntry raise SessionError {
  let nkey = nonce_canonical_key(nonce)
  match self.journal.get(nkey) {
    Some(entry) => entry
    None =>
      raise MissingReservation("no durable reservation for physical nonce")
  }
}

///|
fn SessionProvider::require_policy(
  self : SessionProvider,
  nonce : @ct.NonceIdentity,
  suite : @ct.CryptoSuite,
  op : @ct.KeyOperation,
) -> Unit raise SessionError {
  let pkey = policy_canonical_key(nonce.key_id, nonce.key_epoch)
  match self.policies.get(pkey) {
    None => raise UnknownKeyPolicy("missing key policy for " + nonce.key_id)
    Some(pol) => {
      if pol.revoked {
        raise RevokedKey("key revoked: " + nonce.key_id)
      }
      if pol.suite != suite {
        raise UnauthorizedOperation(
          "key policy suite does not match session suite",
        )
      }
      if !pol.allows(op) {
        raise UnauthorizedOperation("key policy forbids operation")
      }
    }
  }
}

///|
fn SessionProvider::check_work_budget(
  self : SessionProvider,
  units : Int64,
) -> Unit raise SessionError {
  if self.work_units_used + units > self.ceiling.max_work_units {
    raise ResourceLimitExceeded("provider work_units_used exceeds ceiling")
  }
}

///|
fn SessionProvider::allocate_token(self : SessionProvider) -> String {
  let seq = self.next_token_seq
  self.next_token_seq = seq + 1L
  "req:" + self.recovery_epoch.to_string() + ":" + seq.to_string()
}

///|
pub fn SessionProvider::phase_of(
  self : SessionProvider,
  nonce : @ct.NonceIdentity,
) -> NoncePhase {
  match self.journal.get(nonce_canonical_key(nonce)) {
    Some(entry) => entry.phase
    None => Ready
  }
}

///|
pub fn SessionProvider::outcome_of(
  self : SessionProvider,
  nonce : @ct.NonceIdentity,
) -> @ct.ProviderOutcome? {
  match self.journal.get(nonce_canonical_key(nonce)) {
    Some(entry) => Some(entry.provider_outcome)
    None => None
  }
}

///|
pub fn SessionProvider::entry_snapshot(
  self : SessionProvider,
  nonce : @ct.NonceIdentity,
) -> JournalEntry? {
  self.journal.get(nonce_canonical_key(nonce))
}

///|
pub fn SessionProvider::has_open_request(
  self : SessionProvider,
  nonce : @ct.NonceIdentity,
) -> Bool {
  self.open_requests.contains(nonce_canonical_key(nonce))
}

///|
pub fn SessionProvider::recovery_epoch(self : SessionProvider) -> Int32 {
  self.recovery_epoch
}

///|
pub fn SessionProvider::work_units_used(self : SessionProvider) -> Int64 {
  self.work_units_used
}

///|
/// Reserves a physical nonce identity once with an explicit commitment (`pilot.reserve`).
pub fn SessionProvider::reserve_with_commitment(
  self : SessionProvider,
  effect_alias : String,
  context : SigningContext,
  commitment : String,
) -> Signer raise SessionError {
  if commitment.length() == 0 {
    raise InvalidConfig("commitment must be non-empty")
  }
  check_str_bytes(commitment, self.ceiling.max_bytes, "commitment")
  if context_byte_size(context) > self.ceiling.max_bytes {
    raise ResourceLimitExceeded("signing context exceeds ceiling.max_bytes")
  }
  if context.role != Signer {
    raise WrongContext("signer context must carry Signer role")
  }
  let nonce = self.require_identity(effect_alias)
  self.require_policy(nonce, context.suite, @ct.KeyOperation::ThresholdCommit)
  if self.journal.length() >= self.ceiling.max_items {
    raise ResourceLimitExceeded("provider journal reached ceiling.max_items")
  }
  self.check_work_budget(1L)
  let nkey = nonce_canonical_key(nonce)
  if self.journal.contains(nkey) {
    raise NonceAlreadyReserved("physical nonce already reserved")
  }
  let phase = advance_phase(Ready, Reserve, FreshNonce)
  self.journal.set(nkey, {
    nonce,
    context,
    commitment,
    phase,
    accepted: None,
    request_identity: None,
    completed_package_id: None,
    share_receipt: None,
    provider_outcome: Pending,
    reservations: 1,
    launches: 0,
    completions: 0,
    recovery_count: 0,
  })
  self.work_units_used = self.work_units_used + 1L
  { provider: self, nonce, alias_name: effect_alias, context, }
}

///|
/// Reserves a physical nonce identity once and derives its canonical domain-separated commitment.
pub fn SessionProvider::reserve(
  self : SessionProvider,
  effect_alias : String,
  context : SigningContext,
) -> Signer raise SessionError {
  let nonce = self.require_identity(effect_alias)
  let commitment = derive_commitment(context, nonce)
  self.reserve_with_commitment(effect_alias, context, commitment)
}

///|
/// Reconstructs a `Signer` handle bound to a durable journal reservation after restart.
pub fn SessionProvider::recover_signer(
  self : SessionProvider,
  effect_alias : String,
  context : SigningContext,
) -> Signer raise SessionError {
  let nonce = self.require_identity(effect_alias)
  let entry = self.require_entry(nonce)
  if entry.context != context {
    raise WrongContext("recovery context does not match durable reservation")
  }
  { provider: self, nonce, alias_name: effect_alias, context, }
}

///|
/// Marks an in-flight `Pending` signing dispatch as unresolved (e.g., transport timeout
/// or crash before knowing whether provider completed) and drops its volatile handle (`sign.recover`).
pub fn SessionProvider::mark_uncertain_dispatch(
  self : SessionProvider,
  nonce : @ct.NonceIdentity,
  reason : String,
) -> Unit raise SessionError {
  let entry = self.require_entry(nonce)
  if entry.phase != Pending {
    raise InvalidPhase(
      "can only mark uncertain dispatch on a Pending reservation",
    )
  }
  let nkey = nonce_canonical_key(nonce)
  self.open_requests.remove(nkey)
  self.journal.set(nkey, {
    ..entry,
    provider_outcome: @ct.ProviderOutcome::Unresolved(reason),
  })
}

///|
fn validate_active_commitments(
  context : SigningContext,
  own_commitment : String,
  active_commitments : Array[ParticipantCommitment],
) -> Unit raise SessionError {
  if active_commitments.length() < context.threshold ||
    active_commitments.length() > context.roster.length() {
    raise WrongPackage(
      "active_commitments size outside threshold/roster bounds",
    )
  }
  let mut found_self = false
  for i = 0; i < active_commitments.length(); i = i + 1 {
    let pc = active_commitments[i]
    if pc.signer_id.length() == 0 || pc.commitment.length() == 0 {
      raise WrongPackage("empty signer_id or commitment in active_commitments")
    }
    if i > 0 &&
      lexical_compare_str(pc.signer_id, active_commitments[i - 1].signer_id) <=
      0 {
      raise WrongPackage(
        "active_commitments must be strictly sorted and unique",
      )
    }
    if !roster_contains(context.roster, pc.signer_id) {
      raise WrongPackage("active_commitments contains non-roster participant")
    }
    if pc.signer_id == context.signer_id {
      if pc.commitment != own_commitment {
        raise CommitmentMismatch(
          "own commitment in active_commitments does not match durable reservation",
        )
      }
      found_self = true
    }
  }
  if !found_self {
    raise CommitmentMismatch(
      "signer commitment missing from package active_commitments",
    )
  }
}

///|
fn validate_signing_package(
  context : SigningContext,
  stored_commitment : String,
  ceiling : @ct.ResourceCeiling,
  envelope : AuthenticatedPackage,
) -> Unit raise SessionError {
  if package_byte_size(envelope) > ceiling.max_bytes {
    raise ResourceLimitExceeded("signing package exceeds ceiling.max_bytes")
  }
  if envelope.package_id.length() == 0 {
    raise WrongPackage("package_id must be non-empty")
  }
  if envelope.context.suite != context.suite ||
    envelope.binding.suite != context.suite {
    raise WrongContext("package suite mismatch")
  }
  if envelope.context.session_id != context.session_id ||
    envelope.binding.session_id != context.session_id {
    raise WrongSession("cross-session package rejected")
  }
  if envelope.context.attempt_id != context.attempt_id ||
    envelope.binding.attempt_id != context.attempt_id {
    raise StaleAttempt("cross-attempt or stale package rejected")
  }
  if envelope.context != context {
    raise WrongContext("package signing context mismatch")
  }
  if envelope.binding.role != Signer {
    raise RouteMismatch("package binding role must be Signer")
  }
  let expected_route : MessageRoute = {
    sender: context.coordinator_id,
    sender_role: Coordinator,
    recipient: context.signer_id,
    recipient_role: Signer,
  }
  if envelope.binding.route != expected_route {
    raise RouteMismatch("package route mismatch")
  }
  if envelope.binding.round != 2 {
    raise RoundMismatch("signing package must target round 2")
  }
  if envelope.binding.commitment != stored_commitment {
    raise CommitmentMismatch(
      "package commitment does not match stored reservation",
    )
  }
  validate_active_commitments(
    context,
    stored_commitment,
    envelope.active_commitments,
  )
  let expected_transcript = compute_round2_transcript_digest(
    context,
    envelope.active_commitments,
  )
  if envelope.binding.transcript_digest != expected_transcript {
    raise TranscriptMismatch("round 2 transcript digest mismatch")
  }
}

///|
/// Completes the exact bound request once (`pilot.finish`).
/// - Rejects any mismatched envelope (even one with identical guards and different `package_id`).
/// - Marks durable state `Spent` with recorded `ShareReceipt` BEFORE returning.
/// - Re-returns the exact recorded `ShareReceipt` idempotently with ZERO mutation if already `Spent`
///   for the exact accepted envelope.
pub fn SessionProvider::complete(
  self : SessionProvider,
  request : SigningRequest,
) -> CompletionOutcome raise SessionError {
  let entry = self.require_entry(request.nonce)
  if entry.accepted != Some(request.envelope) {
    raise WrongPackage("completion envelope does not match accepted package")
  }
  if entry.request_identity != Some(request.request_identity) {
    raise WrongPackage("completion request identity mismatch")
  }
  if entry.phase == Spent {
    match (entry.completed_package_id, entry.share_receipt) {
      (Some(cid), Some(rcpt)) if cid == request.envelope.package_id &&
        rcpt.package_id == request.envelope.package_id =>
        return { receipt: rcpt, idempotent_replay: true, }
      _ =>
        raise CorruptedJournal(
          "spent journal entry inconsistent with recorded share receipt",
        )
    }
  }
  let nkey = nonce_canonical_key(request.nonce)
  if request.dispatch_epoch != self.recovery_epoch {
    raise StaleVolatileHandle(
      "volatile request handle predates recovery epoch; call restore_request",
    )
  }
  match self.open_requests.get(nkey) {
    Some(active_tok) if active_tok == request.token => ()
    _ =>
      raise StaleVolatileHandle(
        "volatile request handle not open; call restore_request",
      )
  }
  self.require_policy(
    request.nonce,
    entry.context.suite,
    @ct.KeyOperation::ThresholdSign,
  )
  self.check_work_budget(1L)
  let phase = advance_phase(entry.phase, Finish, BoundRequest)
  let receipt = derive_share_receipt(request.nonce, request.envelope)
  self.journal.set(nkey, {
    ..entry,
    phase,
    completed_package_id: Some(request.envelope.package_id),
    share_receipt: Some(receipt),
    provider_outcome: @ct.ProviderOutcome::Resolved(receipt.share_digest),
    completions: entry.completions + 1,
  })
  self.open_requests.remove(nkey)
  self.work_units_used = self.work_units_used + 1L
  { receipt, idempotent_replay: false, }
}

///|
fn verify_entry_invariants(
  entry : JournalEntry,
  ceiling : @ct.ResourceCeiling,
) -> Unit raise SessionError {
  if entry.reservations != 1 {
    raise CorruptedJournal("journal entry violates reservations == 1")
  }
  if entry.launches < 0 || entry.launches > entry.reservations {
    raise CorruptedJournal("journal entry violates launches <= reservations")
  }
  if entry.completions < 0 || entry.completions > entry.launches {
    raise CorruptedJournal("journal entry violates completions <= launches")
  }
  match entry.phase {
    Ready => raise CorruptedJournal("Ready phase cannot be stored in journal")
    Reserved | Committed => {
      if entry.launches != 0 || entry.completions != 0 {
        raise CorruptedJournal(
          "pre-begin entry has non-zero launch/completion count",
        )
      }
      if entry.accepted is Some(_) ||
        entry.completed_package_id is Some(_) ||
        entry.share_receipt is Some(_) {
        raise CorruptedJournal(
          "pre-begin entry unexpectedly holds package or share",
        )
      }
    }
    Pending => {
      if entry.launches != 1 || entry.completions != 0 {
        raise CorruptedJournal(
          "Pending entry must have launches == 1 and completions == 0",
        )
      }
      match (entry.accepted, entry.request_identity) {
        (Some(pkg), Some(req_id)) => {
          validate_signing_package(
            entry.context,
            entry.commitment,
            ceiling,
            pkg,
          )
          if req_id.request_id != pkg.package_id ||
            req_id.intent_digest != derive_intent_digest(pkg) ||
            req_id.key_id != entry.nonce.key_id ||
            req_id.key_epoch != entry.nonce.key_epoch {
            raise CorruptedJournal("Pending entry request_identity mismatch")
          }
        }
        _ =>
          raise CorruptedJournal(
            "Pending entry missing accepted package or request_identity",
          )
      }
      if entry.completed_package_id is Some(_) || entry.share_receipt is Some(_) {
        raise CorruptedJournal("Pending entry must not expose completed share")
      }
      match entry.provider_outcome {
        Pending | Unresolved(_) => ()
        _ =>
          raise CorruptedJournal(
            "Pending entry must have Pending or Unresolved provider_outcome",
          )
      }
    }
    Spent => {
      if entry.launches != 1 || entry.completions != 1 {
        raise CorruptedJournal(
          "Spent entry must have launches == 1 and completions == 1",
        )
      }
      match
        (
          entry.accepted,
          entry.request_identity,
          entry.completed_package_id,
          entry.share_receipt,
        ) {
        (Some(pkg), Some(req_id), Some(cid), Some(rcpt)) => {
          validate_signing_package(
            entry.context,
            entry.commitment,
            ceiling,
            pkg,
          )
          if cid != pkg.package_id ||
            rcpt.package_id != pkg.package_id ||
            req_id.request_id != pkg.package_id {
            raise CorruptedJournal(
              "Spent entry violates exact completion binding",
            )
          }
          let expected_rcpt = derive_share_receipt(entry.nonce, pkg)
          if rcpt != expected_rcpt {
            raise CorruptedJournal(
              "Spent entry share_receipt does not match canonical derivation",
            )
          }
          if entry.provider_outcome !=
            @ct.ProviderOutcome::Resolved(rcpt.share_digest) {
            raise CorruptedJournal(
              "Spent entry provider_outcome does not match share_digest",
            )
          }
        }
        _ =>
          raise CorruptedJournal(
            "Spent entry missing accepted/completed/share fields",
          )
      }
    }
  }
}

///|
/// Verifies all safety invariants (`oncePerPhysicalNonce`, `boundPackage`,
/// `shareAfterSpend`, `exactCompletion`) across every entry in the provider journal.
pub fn SessionProvider::verify_invariants(
  self : SessionProvider,
) -> Unit raise SessionError {
  let keys : Array[String] = []
  self.journal.each(fn(k, _v) { keys.push(k) })
  sort_strings_lex(keys)
  for k in keys {
    match self.journal.get(k) {
      Some(entry) => verify_entry_invariants(entry, self.ceiling)
      None => ()
    }
  }
}

///|
/// Exports the pure durable journal snapshot with ZERO volatile handles (`sign.recover`, `pilot.recover`).
pub fn SessionProvider::export_journal(
  self : SessionProvider,
) -> JournalSnapshot raise SessionError {
  if self.snapshot_count >= self.ceiling.max_snapshots {
    raise ResourceLimitExceeded("provider reached ceiling.max_snapshots")
  }
  self.verify_invariants()
  self.snapshot_count = self.snapshot_count + 1

  let alias_keys : Array[String] = []
  self.aliases.each(fn(k, _v) { alias_keys.push(k) })
  sort_strings_lex(alias_keys)
  let aliases : Array[AliasBinding] = []
  for k in alias_keys {
    match self.aliases.get(k) {
      Some(nonce) => aliases.push({ alias_name: k, nonce, })
      None => ()
    }
  }

  let policy_keys : Array[String] = []
  self.policies.each(fn(k, _v) { policy_keys.push(k) })
  sort_strings_lex(policy_keys)
  let policies : Array[@ct.KeyPolicy] = []
  for k in policy_keys {
    match self.policies.get(k) {
      Some(pol) => policies.push(pol)
      None => ()
    }
  }

  let entry_keys : Array[String] = []
  self.journal.each(fn(k, _v) { entry_keys.push(k) })
  sort_strings_lex(entry_keys)
  let entries : Array[JournalEntry] = []
  for k in entry_keys {
    match self.journal.get(k) {
      Some(e) => entries.push(e)
      None => ()
    }
  }

  {
    version: CRYPTO_SESSIONS_VERSION,
    recovery_epoch: self.recovery_epoch,
    snapshot_count: self.snapshot_count,
    work_units_used: self.work_units_used,
    ceiling: self.ceiling,
    aliases,
    policies,
    entries,
  }
}

///|
/// Rebuilds a fresh `SessionProvider` solely from a durable `JournalSnapshot`.
/// Discards ALL volatile handles (`open_requests` starts empty) and advances `recovery_epoch`.
pub fn SessionProvider::restore_from_journal(
  snapshot : JournalSnapshot,
) -> SessionProvider raise SessionError {
  if snapshot.version != CRYPTO_SESSIONS_VERSION {
    raise CorruptedJournal("unsupported journal snapshot version")
  }
  if snapshot.ceiling.max_items <= 0 ||
    snapshot.ceiling.max_bytes <= 0 ||
    snapshot.ceiling.max_snapshots <= 0 ||
    snapshot.ceiling.max_work_units <= 0L {
    raise CorruptedJournal("invalid ceiling in journal snapshot")
  }
  if snapshot.snapshot_count < 0 ||
    snapshot.snapshot_count > snapshot.ceiling.max_snapshots {
    raise CorruptedJournal("snapshot_count exceeds ceiling")
  }
  if snapshot.entries.length() > snapshot.ceiling.max_items {
    raise CorruptedJournal("journal entries exceed ceiling.max_items")
  }
  if snapshot.work_units_used < 0L ||
    snapshot.work_units_used > snapshot.ceiling.max_work_units {
    raise CorruptedJournal("work_units_used outside ceiling bounds")
  }

  let bindings : Array[(String, @ct.NonceIdentity)] = []
  for a in snapshot.aliases {
    bindings.push((a.alias_name, a.nonce))
  }
  let provider = SessionProvider::new(
    bindings,
    snapshot.policies,
    snapshot.ceiling,
  )
  provider.recovery_epoch = snapshot.recovery_epoch + 1
  provider.snapshot_count = snapshot.snapshot_count
  provider.work_units_used = snapshot.work_units_used

  for entry in snapshot.entries {
    verify_entry_invariants(entry, snapshot.ceiling)
    let nkey = nonce_canonical_key(entry.nonce)
    if provider.journal.contains(nkey) {
      raise CorruptedJournal(
        "duplicate physical nonce entry in journal snapshot",
      )
    }
    provider.journal.set(nkey, entry)
  }
  provider
}

///|
pub fn Signer::nonce(self : Signer) -> @ct.NonceIdentity {
  self.nonce
}

///|
pub fn Signer::alias_name(self : Signer) -> String {
  self.alias_name
}

///|
pub fn Signer::context(self : Signer) -> SigningContext {
  self.context
}

///|
pub fn Signer::phase(self : Signer) -> NoncePhase {
  self.provider.phase_of(self.nonce)
}

///|
pub fn Signer::commitment(self : Signer) -> String raise SessionError {
  self.provider.require_entry(self.nonce).commitment
}

///|
/// Publishes the Round 1 commitment (`pilot.publish`, `DurableReservation`).
pub fn Signer::publish(self : Signer) -> CommitmentMessage raise SessionError {
  let entry = self.provider.require_entry(self.nonce)
  self.provider.require_policy(
    self.nonce,
    self.context.suite,
    @ct.KeyOperation::ThresholdCommit,
  )
  self.provider.check_work_budget(1L)
  let phase = advance_phase(entry.phase, Publish, DurableReservation)
  let nkey = nonce_canonical_key(self.nonce)
  self.provider.journal.set(nkey, { ..entry, phase, })
  self.provider.work_units_used = self.provider.work_units_used + 1L
  {
    profile_name: self.context.profile_name,
    message_digest: self.context.message_digest,
    binding: {
      suite: self.context.suite,
      session_id: self.context.session_id,
      attempt_id: self.context.attempt_id,
      round: 1,
      role: Signer,
      route: {
        sender: self.context.signer_id,
        sender_role: Signer,
        recipient: self.context.coordinator_id,
        recipient_role: Coordinator,
      },
      transcript_digest: self.context.transcript_digest,
      commitment: entry.commitment,
    },
  }
}

///|
/// Validates and accepts a Round 2 authenticated signing package (`sign.bind`, `pilot.bind`).
pub fn Signer::begin(
  self : Signer,
  envelope : AuthenticatedPackage,
) -> SigningRequest raise SessionError {
  let entry = self.provider.require_entry(self.nonce)
  self.provider.require_policy(
    self.nonce,
    self.context.suite,
    @ct.KeyOperation::ThresholdSign,
  )
  self.provider.check_work_budget(1L)
  validate_signing_package(
    self.context,
    entry.commitment,
    self.provider.ceiling,
    envelope,
  )
  let phase = advance_phase(entry.phase, Begin, BoundPackage)
  let req_id : @ct.RequestIdentity = {
    request_id: envelope.package_id,
    intent_digest: derive_intent_digest(envelope),
    key_id: self.nonce.key_id,
    key_epoch: self.nonce.key_epoch,
  }
  let token = self.provider.allocate_token()
  let nkey = nonce_canonical_key(self.nonce)
  self.provider.journal.set(nkey, {
    ..entry,
    phase,
    accepted: Some(envelope),
    request_identity: Some(req_id),
    provider_outcome: Pending,
    launches: entry.launches + 1,
  })
  self.provider.open_requests.set(nkey, token)
  self.provider.work_units_used = self.provider.work_units_used + 1L
  {
    nonce: self.nonce,
    envelope,
    request_identity: req_id,
    dispatch_epoch: self.provider.recovery_epoch,
    token,
  }
}

///|
/// Reconstructs the exact original pending `SigningRequest` solely from the durable journal
/// after volatile state loss (`sign.recover`, `pilot.recover`).
pub fn Signer::restore_request(
  self : Signer,
) -> SigningRequest raise SessionError {
  let entry = self.provider.require_entry(self.nonce)
  self.provider.check_work_budget(1L)
  let _ = advance_phase(entry.phase, Restore, StoredRequest)
  match (entry.accepted, entry.request_identity) {
    (Some(envelope), Some(req_id)) => {
      let token = self.provider.allocate_token()
      let nkey = nonce_canonical_key(self.nonce)
      self.provider.open_requests.set(nkey, token)
      self.provider.journal.set(nkey, {
        ..entry,
        recovery_count: entry.recovery_count + 1,
      })
      self.provider.work_units_used = self.provider.work_units_used + 1L
      {
        nonce: self.nonce,
        envelope,
        request_identity: req_id,
        dispatch_epoch: self.provider.recovery_epoch,
        token,
      }
    }
    _ =>
      raise CorruptedJournal(
        "Pending entry missing accepted package or request_identity",
      )
  }
}

///|
/// Completes the bound signing request for this signer.
pub fn Signer::complete(
  self : Signer,
  request : SigningRequest,
) -> CompletionOutcome raise SessionError {
  if request.nonce != self.nonce {
    raise WrongPackage("request belongs to a different physical nonce")
  }
  self.provider.complete(request)
}

///|
/// Journal-only crash reconciliation without any retained volatile request handles.
/// - `Reserved` -> `NeedsPublish`
/// - `Committed` -> `AwaitingPackage`
/// - `Pending` -> restores original request (`ResumePending`) without reopening nonce
/// - `Spent` -> re-returns recorded share receipt idempotently (`AlreadySpent`)
pub fn Signer::reconcile_after_crash(
  self : Signer,
) -> RecoveryAction raise SessionError {
  let entry = self.provider.require_entry(self.nonce)
  match entry.phase {
    Reserved => NeedsPublish(entry.commitment)
    Committed => AwaitingPackage(entry.commitment)
    Pending => ResumePending(self.restore_request())
    Spent =>
      match (entry.accepted, entry.completed_package_id, entry.share_receipt) {
        (Some(pkg), Some(cid), Some(rcpt)) if cid == pkg.package_id &&
          rcpt.package_id == pkg.package_id => AlreadySpent(rcpt)
        _ =>
          raise CorruptedJournal(
            "Spent entry missing valid completed share receipt",
          )
      }
    Ready => raise CorruptedJournal("unexpected Ready phase in journal")
  }
}

///|
/// Reconciles an uncertain provider dispatch solely from durable journal state:
/// finishes a `Pending` request once or re-returns an already-`Spent` share receipt idempotently.
pub fn Signer::finish_or_recover_share(
  self : Signer,
) -> CompletionOutcome raise SessionError {
  match self.reconcile_after_crash() {
    ResumePending(req) => self.complete(req)
    AlreadySpent(receipt) => { receipt, idempotent_replay: true, }
    NeedsPublish(_) | AwaitingPackage(_) =>
      raise InvalidPhase("nonce has no pending or spent signing request")
  }
}

///|
/// Reads the durable share receipt if and only if the reservation is `Spent`
/// for the exact matching `AuthenticatedPackage` (including `package_id`).
pub fn Signer::read_share(
  self : Signer,
  envelope : AuthenticatedPackage,
) -> ShareReceipt? raise SessionError {
  let entry = self.provider.require_entry(self.nonce)
  validate_signing_package(
    self.context,
    entry.commitment,
    self.provider.ceiling,
    envelope,
  )
  if entry.phase == Spent && entry.accepted == Some(envelope) {
    match entry.share_receipt {
      Some(rcpt) if rcpt.package_id == envelope.package_id => Some(rcpt)
      _ =>
        raise CorruptedJournal(
          "spent journal entry missing matching share receipt",
        )
    }
  } else {
    None
  }
}
