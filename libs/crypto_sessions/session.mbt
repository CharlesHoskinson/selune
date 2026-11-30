///|
/// Multi-signer distributed threshold signing coordinator (`CoordinatorSession`)
/// and concurrent multi-session router (`SessionHub`).
/// Covers `SCR-037`, `sign.bind`, `sign.recover`, allowed participant dropout,
/// duplicate/delayed/cross-session/cross-attempt rejection, and journal-only recovery.

///|
pub struct CoordinatorSession {
  profile : ThresholdProfile
  session_id : String
  attempt_id : Int32
  coordinator_id : String
  message_digest : @ct.Digest32
  roster : Array[String]
  initial_transcript_digest : @ct.Digest32
  mut phase : CoordinatorPhase
  commitments : Map[String, String]
  dropped_signers : Map[String, String]
  mut active_commitments : Array[ParticipantCommitment]
  mut round2_transcript_digest : @ct.Digest32?
  issued_packages : Map[String, AuthenticatedPackage]
  shares : Map[String, ShareReceipt]
  mut work_units_used : Int64
  mut snapshot_count : Int32
}

///|
pub fn CoordinatorSession::new(
  profile : ThresholdProfile,
  session_id : String,
  attempt_id : Int32,
  coordinator_id : String,
  message_digest : @ct.Digest32,
  roster : Array[String],
) -> CoordinatorSession raise SessionError {
  if session_id.length() == 0 {
    raise InvalidConfig("session_id must be non-empty")
  }
  if attempt_id <= 0 {
    raise InvalidConfig("attempt_id must be positive")
  }
  if coordinator_id.length() == 0 {
    raise InvalidConfig("coordinator_id must be non-empty")
  }
  check_str_bytes(session_id, profile.ceiling.max_bytes, "session_id")
  check_str_bytes(coordinator_id, profile.ceiling.max_bytes, "coordinator_id")
  let canonical_roster = canonicalize_roster(roster)
  if canonical_roster.length() < profile.threshold ||
    canonical_roster.length() > profile.max_participants {
    raise InvalidConfig("roster length outside profile threshold bounds")
  }
  if roster_contains(canonical_roster, coordinator_id) {
    raise InvalidConfig("coordinator_id must not appear in signer roster")
  }
  let initial_transcript_digest = compute_initial_transcript_digest(
    profile, session_id, attempt_id, coordinator_id, canonical_roster, message_digest,
  )
  {
    profile,
    session_id,
    attempt_id,
    coordinator_id,
    message_digest,
    roster: canonical_roster,
    initial_transcript_digest,
    phase: CollectingCommitments,
    commitments: Map([]),
    dropped_signers: Map([]),
    active_commitments: [],
    round2_transcript_digest: None,
    issued_packages: Map([]),
    shares: Map([]),
    work_units_used: 0L,
    snapshot_count: 0,
  }
}

///|
pub fn CoordinatorSession::profile(
  self : CoordinatorSession,
) -> ThresholdProfile {
  self.profile
}

///|
pub fn CoordinatorSession::session_id(self : CoordinatorSession) -> String {
  self.session_id
}

///|
pub fn CoordinatorSession::attempt_id(self : CoordinatorSession) -> Int32 {
  self.attempt_id
}

///|
pub fn CoordinatorSession::coordinator_id(self : CoordinatorSession) -> String {
  self.coordinator_id
}

///|
pub fn CoordinatorSession::roster(self : CoordinatorSession) -> Array[String] {
  self.roster.copy()
}

///|
pub fn CoordinatorSession::initial_transcript_digest(
  self : CoordinatorSession,
) -> @ct.Digest32 {
  self.initial_transcript_digest
}

///|
pub fn CoordinatorSession::round2_transcript_digest(
  self : CoordinatorSession,
) -> @ct.Digest32? {
  self.round2_transcript_digest
}

///|
pub fn CoordinatorSession::phase(self : CoordinatorSession) -> CoordinatorPhase {
  self.phase
}

///|
pub fn CoordinatorSession::work_units_used(self : CoordinatorSession) -> Int64 {
  self.work_units_used
}

///|
pub fn CoordinatorSession::commitment_count(self : CoordinatorSession) -> Int32 {
  self.commitments.length()
}

///|
pub fn CoordinatorSession::share_count(self : CoordinatorSession) -> Int32 {
  self.shares.length()
}

///|
pub fn CoordinatorSession::is_dropped(
  self : CoordinatorSession,
  signer_id : String,
) -> Bool {
  self.dropped_signers.contains(signer_id)
}

///|
pub fn CoordinatorSession::issued_package_for(
  self : CoordinatorSession,
  signer_id : String,
) -> AuthenticatedPackage? {
  self.issued_packages.get(signer_id)
}

///|
/// Builds the authorized Round 1 `SigningContext` for a roster participant.
pub fn CoordinatorSession::signer_context(
  self : CoordinatorSession,
  signer_id : String,
) -> SigningContext raise SessionError {
  SigningContext::new(
    self.profile,
    self.session_id,
    self.attempt_id,
    signer_id,
    self.coordinator_id,
    self.message_digest,
    self.roster,
  )
}

///|
fn CoordinatorSession::charge_work(
  self : CoordinatorSession,
  units : Int64,
) -> Unit raise SessionError {
  if self.work_units_used + units > self.profile.ceiling.max_work_units {
    raise ResourceLimitExceeded("coordinator work_units_used exceeds ceiling")
  }
  self.work_units_used = self.work_units_used + units
}

///|
fn CoordinatorSession::check_work(
  self : CoordinatorSession,
  units : Int64,
) -> Unit raise SessionError {
  if self.work_units_used + units > self.profile.ceiling.max_work_units {
    raise ResourceLimitExceeded("coordinator work_units_used exceeds ceiling")
  }
}

///|
/// Admits a Round 1 `CommitmentMessage` after validating full step binding.
/// Exact duplicate delivery returns `DuplicateIgnored`; conflicting commitment raises `ConflictingCommitment`.
pub fn CoordinatorSession::receive_commitment(
  self : CoordinatorSession,
  msg : CommitmentMessage,
) -> AdmissionStatus raise SessionError {
  self.check_work(1L)
  check_str_bytes(
    msg.binding.commitment,
    self.profile.ceiling.max_bytes,
    "commitment",
  )
  if msg.profile_name != self.profile.profile_name {
    raise WrongContext("commitment profile_name mismatch")
  }
  if msg.binding.suite != self.profile.suite {
    raise WrongContext("commitment suite mismatch")
  }
  if msg.binding.session_id != self.session_id {
    raise WrongSession("cross-session commitment rejected")
  }
  if msg.binding.attempt_id != self.attempt_id {
    raise StaleAttempt("cross-attempt commitment rejected")
  }
  if msg.binding.round != 1 {
    raise RoundMismatch("commitment message must target round 1")
  }
  if msg.binding.role != Signer {
    raise RouteMismatch("commitment role must be Signer")
  }
  if msg.binding.route.sender_role != Signer ||
    msg.binding.route.recipient != self.coordinator_id ||
    msg.binding.route.recipient_role != Coordinator {
    raise RouteMismatch("commitment route mismatch")
  }
  if msg.message_digest != self.message_digest {
    raise WrongContext("commitment message_digest mismatch")
  }
  if msg.binding.transcript_digest != self.initial_transcript_digest {
    raise TranscriptMismatch("round 1 transcript digest mismatch")
  }
  if msg.binding.commitment.length() == 0 {
    raise CommitmentMismatch("commitment must be non-empty")
  }
  let sender = msg.binding.route.sender
  if !roster_contains(self.roster, sender) {
    raise UnknownParticipant("commitment sender not in roster: " + sender)
  }
  if self.dropped_signers.contains(sender) {
    raise ParticipantDropped("commitment sender already dropped: " + sender)
  }
  match self.commitments.get(sender) {
    Some(prev) =>
      if prev == msg.binding.commitment {
        return DuplicateIgnored
      } else {
        raise ConflictingCommitment(
          "conflicting round 1 commitment from " + sender,
        )
      }
    None => ()
  }
  match self.phase {
    CollectingCommitments => {
      self.commitments.set(sender, msg.binding.commitment)
      self.charge_work(1L)
      Accepted
    }
    _ =>
      raise InvalidPhase("session is no longer collecting round 1 commitments")
  }
}

///|
fn CoordinatorSession::finalize_internal(
  self : CoordinatorSession,
) -> ThresholdSignature raise SessionError {
  let r2 = match self.round2_transcript_digest {
    Some(d) => d
    None => raise InvalidPhase("cannot finalize without round 2 transcript")
  }
  let signers : Array[String] = []
  self.shares.each(fn(k, _v) { signers.push(k) })
  sort_strings_lex(signers)
  if signers.length() < self.profile.threshold {
    raise InsufficientCommitments("fewer than threshold shares available")
  }
  let sorted_shares : Array[ShareReceipt] = []
  for sid in signers {
    match self.shares.get(sid) {
      Some(s) => sorted_shares.push(s)
      None => ()
    }
  }
  let sig_digest = compute_threshold_signature_digest(
    self.profile,
    self.session_id,
    self.attempt_id,
    r2,
    sorted_shares,
  )
  let sig : ThresholdSignature = {
    profile_name: self.profile.profile_name,
    suite: self.profile.suite,
    session_id: self.session_id,
    attempt_id: self.attempt_id,
    message_digest: self.message_digest,
    round2_transcript_digest: r2,
    participating_signers: signers,
    share_receipts: sorted_shares,
    signature_ref: "tsig:" + sig_digest.to_hex(),
    signature_digest: sig_digest,
  }
  self.phase = Completed(sig)
  sig
}

///|
fn CoordinatorSession::active_viable_round2_count(
  self : CoordinatorSession,
) -> Int32 {
  let mut count = 0
  for pc in self.active_commitments {
    if !self.dropped_signers.contains(pc.signer_id) ||
      self.shares.contains(pc.signer_id) {
      count = count + 1
    }
  }
  count
}

///|
/// Locks the active non-dropped commitment set (>= threshold), computes the
/// Round 2 transcript digest, and emits bound `AuthenticatedPackage`s for each active signer.
pub fn CoordinatorSession::begin_round2(
  self : CoordinatorSession,
) -> Array[AuthenticatedPackage] raise SessionError {
  self.check_work(1L)
  match self.phase {
    CollectingCommitments => ()
    _ => raise InvalidPhase("begin_round2 requires CollectingCommitments phase")
  }
  let active : Array[ParticipantCommitment] = []
  for participant in self.roster {
    if !self.dropped_signers.contains(participant) {
      match self.commitments.get(participant) {
        Some(commitment) => active.push({ signer_id: participant, commitment, })
        None => ()
      }
    }
  }
  if active.length() < self.profile.threshold {
    raise InsufficientCommitments(
      "fewer than threshold non-dropped commitments collected",
    )
  }
  let sample_ctx = self.signer_context(active[0].signer_id)
  let r2_digest = compute_round2_transcript_digest(sample_ctx, active)

  let packages : Array[AuthenticatedPackage] = []
  for pc in active {
    let ctx = self.signer_context(pc.signer_id)
    let package_id = derive_package_id(
      self.session_id,
      self.attempt_id,
      pc.signer_id,
      r2_digest,
    )
    let pkg : AuthenticatedPackage = {
      context: ctx,
      binding: {
        suite: self.profile.suite,
        session_id: self.session_id,
        attempt_id: self.attempt_id,
        round: 2,
        role: Signer,
        route: {
          sender: self.coordinator_id,
          sender_role: Coordinator,
          recipient: pc.signer_id,
          recipient_role: Signer,
        },
        transcript_digest: r2_digest,
        commitment: pc.commitment,
      },
      active_commitments: active.copy(),
      package_id,
    }
    self.issued_packages.set(pc.signer_id, pkg)
    packages.push(pkg)
  }

  self.active_commitments = active
  self.round2_transcript_digest = Some(r2_digest)
  self.phase = CollectingShares
  self.charge_work(1L)
  packages
}

///|
/// Records a participant dropout and updates session phase according to the profile's `DropoutPolicy`.
pub fn CoordinatorSession::record_dropout(
  self : CoordinatorSession,
  signer_id : String,
  reason : String,
) -> CoordinatorPhase raise SessionError {
  if !roster_contains(self.roster, signer_id) {
    raise UnknownParticipant("cannot drop non-roster signer: " + signer_id)
  }
  match self.phase {
    Completed(_) | Aborted(_) => return self.phase
    _ => ()
  }
  self.check_work(1L)
  if !self.dropped_signers.contains(signer_id) {
    self.dropped_signers.set(signer_id, reason)
    self.charge_work(1L)
  }
  match self.phase {
    CollectingCommitments => {
      let remaining = self.roster.length() - self.dropped_signers.length()
      if remaining < self.profile.threshold {
        self.phase = Aborted(InsufficientParticipants)
      }
    }
    CollectingShares =>
      match self.issued_packages.get(signer_id) {
        None => ()
        Some(_) =>
          if !self.shares.contains(signer_id) {
            match self.profile.dropout_policy {
              RequireFullSigningSetOrRetry =>
                self.phase = Aborted(Round2ParticipantDropout(signer_id))
              AllowThresholdSubset => {
                let viable = self.active_viable_round2_count()
                if viable < self.profile.threshold {
                  self.phase = Aborted(InsufficientParticipants)
                } else if self.shares.length() == viable &&
                  self.shares.length() >= self.profile.threshold {
                  let _ = self.finalize_internal()
                }
              }
            }
          }
      }
    Completed(_) | Aborted(_) => ()
  }
  self.phase
}

///|
/// Explicitly aborts a non-completed session.
pub fn CoordinatorSession::abort(
  self : CoordinatorSession,
  reason : String,
) -> CoordinatorPhase raise SessionError {
  match self.phase {
    Completed(_) =>
      raise InvalidPhase("cannot abort an already completed session")
    Aborted(_) => self.phase
    _ => {
      self.phase = Aborted(ExplicitAbort(reason))
      self.phase
    }
  }
}

///|
/// Creates a fresh next attempt (`attempt_id + 1`) for retry after dropout/abort,
/// optionally excluding previously dropped signers while keeping prior attempt nonces untouched.
pub fn CoordinatorSession::next_attempt(
  self : CoordinatorSession,
  exclude_dropped : Bool,
) -> CoordinatorSession raise SessionError {
  let next_roster : Array[String] = []
  for participant in self.roster {
    if !exclude_dropped || !self.dropped_signers.contains(participant) {
      next_roster.push(participant)
    }
  }
  if next_roster.length() < self.profile.threshold {
    raise InsufficientCommitments(
      "too few non-dropped participants remaining for next attempt",
    )
  }
  CoordinatorSession::new(
    self.profile,
    self.session_id,
    self.attempt_id + 1,
    self.coordinator_id,
    self.message_digest,
    next_roster,
  )
}

///|
/// Admits a Round 3 `ShareReceipt` bound to the exact issued Round 2 package,
/// handling idempotent duplicates and rejecting cross-session/stale/dropped/conflicting shares.
pub fn CoordinatorSession::receive_share(
  self : CoordinatorSession,
  share : ShareReceipt,
) -> AdmissionStatus raise SessionError {
  self.check_work(1L)
  check_str_bytes(share.share_ref, self.profile.ceiling.max_bytes, "share_ref")
  if share.binding.suite != self.profile.suite {
    raise WrongContext("share suite mismatch")
  }
  if share.binding.session_id != self.session_id {
    raise WrongSession("cross-session share rejected")
  }
  if share.binding.attempt_id != self.attempt_id {
    raise StaleAttempt("cross-attempt share rejected")
  }
  if share.binding.round != 3 {
    raise RoundMismatch("share message must target round 3")
  }
  if share.binding.role != Signer {
    raise RouteMismatch("share role must be Signer")
  }
  let expected_route : MessageRoute = {
    sender: share.signer_id,
    sender_role: Signer,
    recipient: self.coordinator_id,
    recipient_role: Coordinator,
  }
  if share.binding.route != expected_route {
    raise RouteMismatch("share route mismatch")
  }
  let r2 = match self.round2_transcript_digest {
    Some(d) => d
    None => raise InvalidPhase("session has not entered round 2")
  }
  if share.binding.transcript_digest != r2 {
    raise TranscriptMismatch("share transcript digest mismatch")
  }
  let expected_pkg = match self.issued_packages.get(share.signer_id) {
    Some(p) => p
    None =>
      raise UnknownParticipant(
        "share signer not in active round 2 signing set: " + share.signer_id,
      )
  }
  if share.package_id != expected_pkg.package_id {
    raise WrongPackage("share package_id does not match issued package")
  }
  if share.binding.commitment != expected_pkg.binding.commitment {
    raise CommitmentMismatch("share commitment does not match issued package")
  }
  match self.shares.get(share.signer_id) {
    Some(prev) =>
      if prev == share {
        return DuplicateIgnored
      } else {
        raise ConflictingShare("conflicting share from " + share.signer_id)
      }
    None => ()
  }
  if self.dropped_signers.contains(share.signer_id) {
    raise ParticipantDropped(
      "share arrived from dropped signer: " + share.signer_id,
    )
  }
  match self.phase {
    CollectingShares => {
      self.shares.set(share.signer_id, share)
      self.charge_work(1L)
      let target_count = match self.profile.dropout_policy {
        RequireFullSigningSetOrRetry => self.active_commitments.length()
        AllowThresholdSubset => self.active_viable_round2_count()
      }
      if self.shares.length() >= self.profile.threshold &&
        self.shares.length() == target_count {
        let _ = self.finalize_internal()
      }
      Accepted
    }
    _ => raise InvalidPhase("session is not accepting new shares")
  }
}

///|
/// Finalizes once at least `threshold` valid bound shares have been received
/// (or returns the already-finalized `ThresholdSignature` idempotently).
pub fn CoordinatorSession::try_finalize(
  self : CoordinatorSession,
) -> ThresholdSignature raise SessionError {
  match self.phase {
    Completed(sig) => sig
    Aborted(_) => raise InvalidPhase("cannot finalize an aborted session")
    CollectingCommitments =>
      raise InvalidPhase("cannot finalize before round 2")
    CollectingShares => {
      match self.profile.dropout_policy {
        RequireFullSigningSetOrRetry =>
          if self.shares.length() < self.active_commitments.length() {
            raise InsufficientCommitments(
              "strict profile requires shares from all active round 2 signers",
            )
          }
        AllowThresholdSubset =>
          if self.shares.length() < self.profile.threshold {
            raise InsufficientCommitments(
              "fewer than threshold shares collected",
            )
          }
      }
      self.finalize_internal()
    }
  }
}

///|
/// Exports durable coordinator state for crash recovery.
pub fn CoordinatorSession::export_snapshot(
  self : CoordinatorSession,
) -> CoordinatorSnapshot raise SessionError {
  if self.snapshot_count >= self.profile.ceiling.max_snapshots {
    raise ResourceLimitExceeded("coordinator reached ceiling.max_snapshots")
  }
  self.snapshot_count = self.snapshot_count + 1

  let commitments : Array[ParticipantCommitment] = []
  let dropped_signers : Array[DroppedSignerRecord] = []
  let issued_packages : Array[IssuedPackageRecord] = []
  let shares : Array[ShareReceipt] = []

  for participant in self.roster {
    match self.commitments.get(participant) {
      Some(c) => commitments.push({ signer_id: participant, commitment: c, })
      None => ()
    }
    match self.dropped_signers.get(participant) {
      Some(reason) => dropped_signers.push({ signer_id: participant, reason, })
      None => ()
    }
    match self.issued_packages.get(participant) {
      Some(pkg) => issued_packages.push({ signer_id: participant, pkg, })
      None => ()
    }
    match self.shares.get(participant) {
      Some(s) => shares.push(s)
      None => ()
    }
  }

  {
    version: CRYPTO_SESSIONS_VERSION,
    profile: self.profile,
    session_id: self.session_id,
    attempt_id: self.attempt_id,
    coordinator_id: self.coordinator_id,
    message_digest: self.message_digest,
    roster: self.roster.copy(),
    initial_transcript_digest: self.initial_transcript_digest,
    phase: self.phase,
    commitments,
    dropped_signers,
    active_commitments: self.active_commitments.copy(),
    round2_transcript_digest: self.round2_transcript_digest,
    issued_packages,
    shares,
    work_units_used: self.work_units_used,
    snapshot_count: self.snapshot_count,
  }
}

///|
/// Restores a `CoordinatorSession` solely from a durable `CoordinatorSnapshot`.
pub fn CoordinatorSession::restore_from_snapshot(
  snap : CoordinatorSnapshot,
) -> CoordinatorSession raise SessionError {
  if snap.version != CRYPTO_SESSIONS_VERSION {
    raise CorruptedJournal("unsupported coordinator snapshot version")
  }
  let session = CoordinatorSession::new(
    snap.profile,
    snap.session_id,
    snap.attempt_id,
    snap.coordinator_id,
    snap.message_digest,
    snap.roster,
  )
  if session.initial_transcript_digest != snap.initial_transcript_digest {
    raise CorruptedJournal(
      "coordinator snapshot initial_transcript_digest mismatch",
    )
  }
  if snap.work_units_used < 0L ||
    snap.work_units_used > snap.profile.ceiling.max_work_units {
    raise CorruptedJournal(
      "coordinator snapshot work_units_used outside ceiling",
    )
  }
  if snap.snapshot_count < 0 ||
    snap.snapshot_count > snap.profile.ceiling.max_snapshots {
    raise CorruptedJournal("coordinator snapshot count outside ceiling")
  }
  for pc in snap.commitments {
    if !roster_contains(session.roster, pc.signer_id) {
      raise CorruptedJournal(
        "unknown commitment signer in coordinator snapshot",
      )
    }
    if session.commitments.contains(pc.signer_id) {
      raise CorruptedJournal(
        "duplicate commitment signer in coordinator snapshot",
      )
    }
    session.commitments.set(pc.signer_id, pc.commitment)
  }
  for ds in snap.dropped_signers {
    if !roster_contains(session.roster, ds.signer_id) {
      raise CorruptedJournal("unknown dropped signer in coordinator snapshot")
    }
    if session.dropped_signers.contains(ds.signer_id) {
      raise CorruptedJournal("duplicate dropped signer in coordinator snapshot")
    }
    session.dropped_signers.set(ds.signer_id, ds.reason)
  }
  for ip in snap.issued_packages {
    if !roster_contains(session.roster, ip.signer_id) {
      raise CorruptedJournal(
        "unknown issued package signer in coordinator snapshot",
      )
    }
    if session.issued_packages.contains(ip.signer_id) {
      raise CorruptedJournal(
        "duplicate issued package signer in coordinator snapshot",
      )
    }
    session.issued_packages.set(ip.signer_id, ip.pkg)
  }
  for s in snap.shares {
    if !roster_contains(session.roster, s.signer_id) {
      raise CorruptedJournal("unknown share signer in coordinator snapshot")
    }
    if session.shares.contains(s.signer_id) {
      raise CorruptedJournal("duplicate share signer in coordinator snapshot")
    }
    session.shares.set(s.signer_id, s)
  }
  session.active_commitments = snap.active_commitments.copy()
  session.round2_transcript_digest = snap.round2_transcript_digest
  session.phase = snap.phase
  session.work_units_used = snap.work_units_used
  session.snapshot_count = snap.snapshot_count

  match snap.phase {
    CollectingShares | Completed(_) => {
      let r2 = match snap.round2_transcript_digest {
        Some(d) => d
        None =>
          raise CorruptedJournal(
            "coordinator snapshot missing round2_transcript_digest",
          )
      }
      if snap.active_commitments.length() < snap.profile.threshold {
        raise CorruptedJournal(
          "coordinator snapshot active_commitments below threshold",
        )
      }
      let sample_ctx = session.signer_context(
        snap.active_commitments[0].signer_id,
      )
      let expected_r2 = compute_round2_transcript_digest(
        sample_ctx,
        snap.active_commitments,
      )
      if r2 != expected_r2 {
        raise CorruptedJournal(
          "coordinator snapshot round2_transcript_digest mismatch",
        )
      }
      for s in snap.shares {
        match session.issued_packages.get(s.signer_id) {
          Some(pkg) =>
            if s.package_id != pkg.package_id ||
              s.binding.transcript_digest != r2 ||
              s.binding.commitment != pkg.binding.commitment {
              raise CorruptedJournal(
                "coordinator snapshot share mismatches issued package",
              )
            }
          None =>
            raise CorruptedJournal(
              "coordinator snapshot share missing issued package",
            )
        }
      }
      match snap.phase {
        Completed(sig) => {
          if sig.round2_transcript_digest != r2 ||
            sig.share_receipts.length() < snap.profile.threshold {
            raise CorruptedJournal(
              "coordinator snapshot completed signature invalid",
            )
          }
          let expected_sig_digest = compute_threshold_signature_digest(
            snap.profile,
            snap.session_id,
            snap.attempt_id,
            r2,
            sig.share_receipts,
          )
          if sig.signature_digest != expected_sig_digest ||
            sig.signature_ref != "tsig:" + expected_sig_digest.to_hex() {
            raise CorruptedJournal(
              "coordinator snapshot threshold signature digest mismatch",
            )
          }
        }
        _ => ()
      }
    }
    _ => ()
  }
  session
}

///|
/// Concurrent multi-session hub enforcing shared `@ct.ResourceCeiling` and
/// strict `(session_id, attempt_id)` isolation across concurrent threshold sessions.
pub struct SessionHub {
  ceiling : @ct.ResourceCeiling
  sessions : Map[String, CoordinatorSession]
  mut work_units_used : Int64
  mut snapshot_count : Int32
}

///|
pub fn SessionHub::new(
  ceiling : @ct.ResourceCeiling,
) -> SessionHub raise SessionError {
  if ceiling.max_items <= 0 ||
    ceiling.max_bytes <= 0 ||
    ceiling.max_snapshots <= 0 ||
    ceiling.max_work_units <= 0L {
    raise InvalidConfig("hub resource ceiling bounds must be positive")
  }
  { ceiling, sessions: Map([]), work_units_used: 0L, snapshot_count: 0, }
}

///|
pub fn SessionHub::session_count(self : SessionHub) -> Int32 {
  self.sessions.length()
}

///|
pub fn SessionHub::work_units_used(self : SessionHub) -> Int64 {
  self.work_units_used
}

///|
fn SessionHub::check_and_charge(
  self : SessionHub,
  units : Int64,
) -> Unit raise SessionError {
  if self.work_units_used + units > self.ceiling.max_work_units {
    raise ResourceLimitExceeded("session hub work_units_used exceeds ceiling")
  }
  self.work_units_used = self.work_units_used + units
}

///|
fn SessionHub::require_session(
  self : SessionHub,
  session_id : String,
  attempt_id : Int32,
) -> CoordinatorSession raise SessionError {
  let key = session_attempt_key(session_id, attempt_id)
  match self.sessions.get(key) {
    Some(s) => s
    None => raise SessionNotFound("unknown session/attempt: " + session_id)
  }
}

///|
pub fn SessionHub::open_session(
  self : SessionHub,
  profile : ThresholdProfile,
  session_id : String,
  attempt_id : Int32,
  coordinator_id : String,
  message_digest : @ct.Digest32,
  roster : Array[String],
) -> CoordinatorSession raise SessionError {
  if self.sessions.length() >= self.ceiling.max_items {
    raise ResourceLimitExceeded("session hub reached ceiling.max_items")
  }
  if self.work_units_used + 1L > self.ceiling.max_work_units {
    raise ResourceLimitExceeded("session hub work_units_used exceeds ceiling")
  }
  let key = session_attempt_key(session_id, attempt_id)
  if self.sessions.contains(key) {
    raise DuplicateSession("session/attempt already registered: " + session_id)
  }
  let session = CoordinatorSession::new(
    profile, session_id, attempt_id, coordinator_id, message_digest, roster,
  )
  self.sessions.set(key, session)
  self.work_units_used = self.work_units_used + 1L
  session
}

///|
pub fn SessionHub::get_session(
  self : SessionHub,
  session_id : String,
  attempt_id : Int32,
) -> CoordinatorSession? {
  self.sessions.get(session_attempt_key(session_id, attempt_id))
}

///|
/// Delivers a Round 1 `CommitmentMessage` to the explicitly targeted `(session_id, attempt_id)`.
/// Rejects misrouted cross-session or cross-attempt messages.
pub fn SessionHub::deliver_commitment(
  self : SessionHub,
  target_session_id : String,
  target_attempt_id : Int32,
  msg : CommitmentMessage,
) -> AdmissionStatus raise SessionError {
  let session = self.require_session(target_session_id, target_attempt_id)
  if self.work_units_used + 1L > self.ceiling.max_work_units {
    raise ResourceLimitExceeded("session hub work_units_used exceeds ceiling")
  }
  let status = session.receive_commitment(msg)
  if status == Accepted {
    self.check_and_charge(1L)
  }
  status
}

///|
pub fn SessionHub::begin_round2(
  self : SessionHub,
  session_id : String,
  attempt_id : Int32,
) -> Array[AuthenticatedPackage] raise SessionError {
  let session = self.require_session(session_id, attempt_id)
  if self.work_units_used + 1L > self.ceiling.max_work_units {
    raise ResourceLimitExceeded("session hub work_units_used exceeds ceiling")
  }
  let pkgs = session.begin_round2()
  self.check_and_charge(1L)
  pkgs
}

///|
/// Delivers a Round 3 `ShareReceipt` to the explicitly targeted `(session_id, attempt_id)`.
pub fn SessionHub::deliver_share(
  self : SessionHub,
  target_session_id : String,
  target_attempt_id : Int32,
  share : ShareReceipt,
) -> AdmissionStatus raise SessionError {
  let session = self.require_session(target_session_id, target_attempt_id)
  if self.work_units_used + 1L > self.ceiling.max_work_units {
    raise ResourceLimitExceeded("session hub work_units_used exceeds ceiling")
  }
  let status = session.receive_share(share)
  if status == Accepted {
    self.check_and_charge(1L)
  }
  status
}

///|
pub fn SessionHub::record_dropout(
  self : SessionHub,
  session_id : String,
  attempt_id : Int32,
  signer_id : String,
  reason : String,
) -> CoordinatorPhase raise SessionError {
  let session = self.require_session(session_id, attempt_id)
  if self.work_units_used + 1L > self.ceiling.max_work_units {
    raise ResourceLimitExceeded("session hub work_units_used exceeds ceiling")
  }
  let phase = session.record_dropout(signer_id, reason)
  self.check_and_charge(1L)
  phase
}

///|
pub fn SessionHub::try_finalize(
  self : SessionHub,
  session_id : String,
  attempt_id : Int32,
) -> ThresholdSignature raise SessionError {
  let session = self.require_session(session_id, attempt_id)
  session.try_finalize()
}

///|
pub fn SessionHub::export_snapshot(
  self : SessionHub,
) -> SessionHubSnapshot raise SessionError {
  if self.snapshot_count >= self.ceiling.max_snapshots {
    raise ResourceLimitExceeded("session hub reached ceiling.max_snapshots")
  }
  self.snapshot_count = self.snapshot_count + 1
  let keys : Array[String] = []
  self.sessions.each(fn(k, _v) { keys.push(k) })
  sort_strings_lex(keys)
  let snaps : Array[CoordinatorSnapshot] = []
  for k in keys {
    match self.sessions.get(k) {
      Some(s) => snaps.push(s.export_snapshot())
      None => ()
    }
  }
  {
    version: CRYPTO_SESSIONS_VERSION,
    ceiling: self.ceiling,
    work_units_used: self.work_units_used,
    snapshot_count: self.snapshot_count,
    sessions: snaps,
  }
}

///|
pub fn SessionHub::restore_from_snapshot(
  snap : SessionHubSnapshot,
) -> SessionHub raise SessionError {
  if snap.version != CRYPTO_SESSIONS_VERSION {
    raise CorruptedJournal("unsupported session hub snapshot version")
  }
  if snap.sessions.length() > snap.ceiling.max_items {
    raise CorruptedJournal("session hub snapshot exceeds ceiling.max_items")
  }
  if snap.work_units_used < 0L ||
    snap.work_units_used > snap.ceiling.max_work_units {
    raise CorruptedJournal(
      "session hub snapshot work_units_used outside ceiling",
    )
  }
  if snap.snapshot_count < 0 || snap.snapshot_count > snap.ceiling.max_snapshots {
    raise CorruptedJournal("session hub snapshot_count outside ceiling")
  }
  let hub = SessionHub::new(snap.ceiling)
  hub.work_units_used = snap.work_units_used
  hub.snapshot_count = snap.snapshot_count
  for cs in snap.sessions {
    let restored = CoordinatorSession::restore_from_snapshot(cs)
    let key = session_attempt_key(restored.session_id, restored.attempt_id)
    if hub.sessions.contains(key) {
      raise CorruptedJournal("duplicate session/attempt in hub snapshot")
    }
    hub.sessions.set(key, restored)
  }
  hub
}
