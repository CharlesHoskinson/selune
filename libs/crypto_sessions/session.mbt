///|
/// Multi-signer RFC 9591 FROST(Ed25519, SHA-512) distributed threshold signing
/// coordinator (`CoordinatorSession`) and concurrent multi-session router (`SessionHub`).
/// All internal fields are `priv` (`RB-22` encapsulation).
/// Enforces:
/// - Ed25519 transport authentication on every Round 1 `(D_i, E_i)` commitment and Round 3 share
/// - Coordinator Ed25519 signing of every Round 2 package with group commitment `R = sum(D_j + [rho_j]E_j)`
/// - Per-share RFC 9591 FROST verification `[s_i]B == D_i + [rho_i]E_i + [c * lambda_i]Y_i` BEFORE aggregation
/// - Standard RFC 8032 Ed25519 aggregate signature verification `[S]B == R + [c]Y`
/// - Dropout policies, duplicate/delayed/cross-session/cross-attempt rejection, and crash recovery.

///|
pub struct CoordinatorSession {
  priv credentials : CoordinatorCredentials
  priv profile : ThresholdProfile
  priv session_id : String
  priv attempt_id : Int32
  priv coordinator_id : String
  priv message_digest : @ct.Digest32
  priv group_keys : GroupKeyConfig
  priv roster : Array[String]
  priv initial_transcript_digest : @ct.Digest32
  priv mut phase : CoordinatorPhase
  priv commitments : Map[String, ParticipantCommitment]
  priv dropped_signers : Map[String, String]
  priv mut active_commitments : Array[ParticipantCommitment]
  priv mut group_commitment_point : Bytes?
  priv mut round2_transcript_digest : @ct.Digest32?
  priv issued_packages : Map[String, AuthenticatedPackage]
  priv shares : Map[String, ShareReceipt]
  priv mut work_units_used : Int64
  priv mut snapshot_count : Int32
}

///|
pub fn CoordinatorSession::new(
  credentials : CoordinatorCredentials,
  profile : ThresholdProfile,
  session_id : String,
  attempt_id : Int32,
  message_digest : @ct.Digest32,
  group_keys : GroupKeyConfig,
) -> CoordinatorSession raise SessionError {
  if session_id.length() == 0 {
    raise InvalidConfig("session_id must be non-empty")
  }
  if attempt_id <= 0 {
    raise InvalidConfig("attempt_id must be positive")
  }
  let coordinator_id = credentials.coordinator_id
  check_str_bytes(session_id, profile.ceiling.max_bytes, "session_id")
  check_str_bytes(coordinator_id, profile.ceiling.max_bytes, "coordinator_id")
  if group_keys.threshold() != profile.threshold {
    raise InvalidConfig("group_keys threshold does not match profile threshold")
  }
  if credentials.public_key() != group_keys.coordinator_public_key() {
    raise AuthenticationFailed(
      "coordinator credentials public key does not match group_keys.coordinator_public_key",
    )
  }
  let canonical_roster = group_keys.roster()
  if canonical_roster.length() < profile.threshold ||
    canonical_roster.length() > profile.max_participants {
    raise InvalidConfig("roster length outside profile threshold bounds")
  }
  if roster_contains(canonical_roster, coordinator_id) {
    raise InvalidConfig("coordinator_id must not appear in signer roster")
  }
  let initial_transcript_digest = compute_initial_transcript_digest(
    profile, session_id, attempt_id, coordinator_id, group_keys, message_digest,
  )
  {
    credentials,
    profile,
    session_id,
    attempt_id,
    coordinator_id,
    message_digest,
    group_keys,
    roster: canonical_roster,
    initial_transcript_digest,
    phase: CollectingCommitments,
    commitments: Map([]),
    dropped_signers: Map([]),
    active_commitments: [],
    group_commitment_point: None,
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
pub fn CoordinatorSession::group_keys(
  self : CoordinatorSession,
) -> GroupKeyConfig {
  self.group_keys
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
pub fn CoordinatorSession::group_commitment_point(
  self : CoordinatorSession,
) -> Bytes? {
  self.group_commitment_point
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
    self.group_keys,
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
/// Signs an `AuthenticatedPackage` with this coordinator's Ed25519 identity key.
pub fn CoordinatorSession::sign_package(
  self : CoordinatorSession,
  context : SigningContext,
  binding : StepBinding,
  active_commitments : Array[ParticipantCommitment],
  group_commitment_point : Bytes,
  package_id : String,
) -> AuthenticatedPackage raise SessionError {
  let auth_bytes = canonical_package_auth_bytes(
    context, binding, active_commitments, group_commitment_point, package_id,
  )
  let coordinator_signature = ed25519_sign(
    self.credentials.identity_seed,
    auth_bytes,
  )
  {
    context,
    binding,
    active_commitments,
    group_commitment_point,
    package_id,
    coordinator_signature,
  }
}

///|
/// Admits a Round 1 `CommitmentMessage` after validating full step binding,
/// canonical non-small-order RFC 9591 `(D_i, E_i)` pair, and participant Ed25519 signature.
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
  let sender = msg.binding.route.sender
  let p_pub = match self.group_keys.participant(sender) {
    Some(p) => p
    None =>
      raise UnknownParticipant("commitment sender not in roster: " + sender)
  }
  // Validate canonical non-identity prime-order Ed25519 commitment pair (D_i, E_i) (RFC 9591 §6.1).
  frost_validate_prime_order_point(msg.hiding_point)
  frost_validate_prime_order_point(msg.binding_point)
  if msg.binding.commitment !=
    format_commitment_pair(msg.hiding_point, msg.binding_point) {
    raise CommitmentMismatch(
      "commitment string does not match encoded (D_i, E_i) curve point pair",
    )
  }
  // Cryptographically authenticate sender with registered Ed25519 transport identity key.
  let auth_bytes = canonical_commitment_auth_bytes(
    msg.profile_name,
    msg.message_digest,
    msg.binding,
    msg.hiding_point,
    msg.binding_point,
  )
  ed25519_verify_strict(
    p_pub.identity_public_key,
    auth_bytes,
    msg.transport_signature,
  )

  if self.dropped_signers.contains(sender) {
    raise ParticipantDropped("commitment sender already dropped: " + sender)
  }
  let pc : ParticipantCommitment = {
    signer_id: sender,
    participant_index: p_pub.participant_index,
    commitment: msg.binding.commitment,
    hiding_point: msg.hiding_point,
    binding_point: msg.binding_point,
  }
  match self.commitments.get(sender) {
    Some(prev) =>
      if prev == pc {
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
      self.commitments.set(sender, pc)
      self.charge_work(1L)
      Accepted
    }
    _ =>
      raise InvalidPhase("session is no longer collecting round 1 commitments")
  }
}

///|
fn CoordinatorSession::verify_share_cryptographically(
  self : CoordinatorSession,
  share : ShareReceipt,
  group_r : Bytes,
) -> Unit raise SessionError {
  let p_pub = match self.group_keys.participant(share.signer_id) {
    Some(p) => p
    None =>
      raise UnknownParticipant(
        "share signer missing from group_keys: " + share.signer_id,
      )
  }
  let mut expected_d = Bytes::from_array([])
  let mut expected_e = Bytes::from_array([])
  for pc in self.active_commitments {
    if pc.signer_id == share.signer_id {
      expected_d = pc.hiding_point
      expected_e = pc.binding_point
    }
  }
  if share.hiding_point != expected_d || share.binding_point != expected_e {
    raise CommitmentMismatch(
      "share (D_i, E_i) points do not match Round 1 commitments",
    )
  }
  let msg_bytes = self.message_digest.to_bytes()
  let group_pk = self.group_keys.group_public_key()
  let expected_rho = frost_binding_factor(
    p_pub.participant_index,
    group_pk,
    msg_bytes,
    self.active_commitments,
  )
  if share.binding_factor != expected_rho {
    raise InvalidShareSignature("share binding factor rho_i mismatch")
  }
  let expected_share_digest = compute_share_digest(
    share.signer_id,
    share.package_id,
    share.binding,
    share.hiding_point,
    share.binding_point,
    share.binding_factor,
    share.share_scalar,
  )
  if share.share_digest != expected_share_digest ||
    share.share_ref != "share:" + expected_share_digest.to_hex() {
    raise WrongPackage(
      "share_digest or share_ref does not match share contents",
    )
  }
  // 1. Verify per-participant Ed25519 transport signature.
  let auth_bytes = canonical_share_auth_bytes(
    share.signer_id,
    share.package_id,
    share.binding,
    share.hiding_point,
    share.binding_point,
    share.binding_factor,
    share.share_scalar,
    share.share_ref,
    share.share_digest,
  )
  ed25519_verify_strict(
    p_pub.identity_public_key,
    auth_bytes,
    share.transport_signature,
  )
  // 2. Verify individual RFC 9591 FROST share equation:
  // `[s_i]B == D_i + [rho_i]E_i + [c * lambda_i]Y_i`.
  let active_indices : Array[Int32] = []
  for pc in self.active_commitments {
    active_indices.push(pc.participant_index)
  }
  let lambda_i = lagrange_coefficient(p_pub.participant_index, active_indices)
  let challenge = frost_challenge(group_r, group_pk, msg_bytes)
  frost_verify_share(
    share.share_scalar,
    share.hiding_point,
    share.binding_point,
    share.binding_factor,
    p_pub.verifying_share,
    challenge,
    lambda_i,
  )
}

///|
fn CoordinatorSession::finalize_internal(
  self : CoordinatorSession,
) -> ThresholdSignature raise SessionError {
  let r2 = match self.round2_transcript_digest {
    Some(d) => d
    None => raise InvalidPhase("cannot finalize without round 2 transcript")
  }
  let group_r = match self.group_commitment_point {
    Some(pt) => pt
    None => raise InvalidPhase("cannot finalize without group commitment R")
  }
  if self.shares.length() != self.active_commitments.length() ||
    self.shares.length() < self.profile.threshold {
    raise InsufficientCommitments(
      "all locked active round 2 shares are required to aggregate valid FROST signature",
    )
  }
  let signers : Array[String] = []
  let sorted_shares : Array[ShareReceipt] = []
  let share_scalars : Array[Bytes] = []
  for pc in self.active_commitments {
    match self.shares.get(pc.signer_id) {
      Some(s) => {
        signers.push(pc.signer_id)
        sorted_shares.push(s)
        share_scalars.push(s.share_scalar)
      }
      None =>
        raise InsufficientCommitments(
          "missing share for locked participant: " + pc.signer_id,
        )
    }
  }
  // Aggregate S = sum_i s_i mod L and strictly verify RFC 8032 Ed25519 equation `[S]B == R + [c]Y`.
  let group_pk = self.group_keys.group_public_key()
  let (s_agg, sig_bytes) = frost_aggregate_and_verify(
    group_r,
    group_pk,
    self.message_digest.to_bytes(),
    share_scalars,
  )
  let sig_digest = compute_threshold_signature_digest(
    self.profile,
    self.session_id,
    self.attempt_id,
    r2,
    group_pk,
    sig_bytes,
    sorted_shares,
  )
  let sig : ThresholdSignature = {
    profile_name: self.profile.profile_name,
    suite: self.profile.suite,
    session_id: self.session_id,
    attempt_id: self.attempt_id,
    message_digest: self.message_digest,
    round2_transcript_digest: r2,
    group_public_key: group_pk,
    aggregate_nonce_point: group_r,
    aggregate_scalar: s_agg,
    signature_bytes: sig_bytes,
    participating_signers: signers,
    share_receipts: sorted_shares,
    signature_ref: "tsig:" + sig_digest.to_hex(),
    signature_digest: sig_digest,
  }
  self.phase = Completed(sig)
  sig
}

///|
/// Locks the active non-dropped commitment set (`>= threshold`), computes RFC 9591
/// group commitment `R = sum(D_j + [rho_j]E_j)`, computes the Round 2 transcript digest,
/// and emits coordinator-signed `AuthenticatedPackage`s.
pub fn CoordinatorSession::begin_round2(
  self : CoordinatorSession,
) -> Array[AuthenticatedPackage] raise SessionError {
  self.check_work(1L)
  match self.phase {
    CollectingCommitments => ()
    _ => raise InvalidPhase("begin_round2 requires CollectingCommitments phase")
  }
  let eligible : Array[ParticipantCommitment] = []
  for participant in self.roster {
    if !self.dropped_signers.contains(participant) {
      match self.commitments.get(participant) {
        Some(pc) => eligible.push(pc)
        None => ()
      }
    }
  }
  if eligible.length() < self.profile.threshold {
    raise InsufficientCommitments(
      "fewer than threshold non-dropped commitments collected",
    )
  }
  let active : Array[ParticipantCommitment] = match
    self.profile.dropout_policy {
    AllowThresholdSubset => {
      let chosen : Array[ParticipantCommitment] = []
      for i = 0; i < self.profile.threshold; i = i + 1 {
        chosen.push(eligible[i])
      }
      chosen
    }
    RequireFullSigningSetOrRetry => eligible
  }
  let group_r = frost_group_commitment(
    self.group_keys.group_public_key(),
    self.message_digest.to_bytes(),
    active,
  )
  let sample_ctx = self.signer_context(active[0].signer_id)
  let r2_digest = compute_round2_transcript_digest(sample_ctx, active, group_r)

  let packages : Array[AuthenticatedPackage] = []
  for pc in active {
    let ctx = self.signer_context(pc.signer_id)
    let package_id = derive_package_id(
      self.session_id,
      self.attempt_id,
      pc.signer_id,
      r2_digest,
    )
    let binding : StepBinding = {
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
    }
    let pkg = self.sign_package(
      ctx,
      binding,
      active.copy(),
      group_r,
      package_id,
    )
    self.issued_packages.set(pc.signer_id, pkg)
    packages.push(pkg)
  }

  self.active_commitments = active
  self.group_commitment_point = Some(group_r)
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
            self.phase = Aborted(Round2ParticipantDropout(signer_id))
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
/// optionally excluding previously dropped signers while keeping the same threshold group key `Y`.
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
  let next_keys = self.group_keys.subset(next_roster)
  CoordinatorSession::new(
    self.credentials,
    self.profile,
    self.session_id,
    self.attempt_id + 1,
    self.message_digest,
    next_keys,
  )
}

///|
/// Admits a Round 3 `ShareReceipt` ONLY after:
/// 1. Validating full `StepBinding`, issued package match, and commitment pair match
/// 2. Verifying the participant's Ed25519 transport signature against registered `identity_public_key`
/// 3. Verifying the RFC 9591 FROST equation `[s_i]B == D_i + [rho_i]E_i + [c * lambda_i]Y_i`
/// Handles idempotent exact duplicates and aggregates + RFC 8032 verifies final `(R, S)` when complete.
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
  let group_r = match self.group_commitment_point {
    Some(pt) => pt
    None => raise InvalidPhase("session missing group commitment point")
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
  self.verify_share_cryptographically(share, group_r)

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
      if self.shares.length() == self.active_commitments.length() &&
        self.shares.length() >= self.profile.threshold {
        let _ = self.finalize_internal()
      }
      Accepted
    }
    _ => raise InvalidPhase("session is not accepting new shares")
  }
}

///|
/// Finalizes once all locked active shares have been cryptographically verified
/// (or returns the already-finalized `ThresholdSignature` idempotently).
pub fn CoordinatorSession::try_finalize(
  self : CoordinatorSession,
) -> ThresholdSignature raise SessionError {
  match self.phase {
    Completed(sig) => sig
    Aborted(_) => raise InvalidPhase("cannot finalize an aborted session")
    CollectingCommitments =>
      raise InvalidPhase("cannot finalize before round 2")
    CollectingShares => self.finalize_internal()
  }
}

///|
/// Exports durable coordinator state for crash recovery (contains ZERO private keys).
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
      Some(pc) => commitments.push(pc)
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
    group_keys: self.group_keys,
    roster: self.roster.copy(),
    initial_transcript_digest: self.initial_transcript_digest,
    phase: self.phase,
    commitments,
    dropped_signers,
    active_commitments: self.active_commitments.copy(),
    group_commitment_point: self.group_commitment_point,
    round2_transcript_digest: self.round2_transcript_digest,
    issued_packages,
    shares,
    work_units_used: self.work_units_used,
    snapshot_count: self.snapshot_count,
  }
}

///|
/// Restores a `CoordinatorSession` solely from a durable `CoordinatorSnapshot`,
/// re-attaching `CoordinatorCredentials` and re-verifying all cryptographic invariants.
pub fn CoordinatorSession::restore_from_snapshot(
  credentials : CoordinatorCredentials,
  snap : CoordinatorSnapshot,
) -> CoordinatorSession raise SessionError {
  if snap.version != CRYPTO_SESSIONS_VERSION {
    raise CorruptedJournal("unsupported coordinator snapshot version")
  }
  if snap.coordinator_id != credentials.coordinator_id {
    raise AuthenticationFailed("coordinator snapshot id mismatch")
  }
  let session = CoordinatorSession::new(
    credentials,
    snap.profile,
    snap.session_id,
    snap.attempt_id,
    snap.message_digest,
    snap.group_keys,
  )
  if session.roster != snap.roster {
    raise CorruptedJournal("coordinator snapshot roster mismatch")
  }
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
    frost_validate_prime_order_point(pc.hiding_point)
    frost_validate_prime_order_point(pc.binding_point)
    session.commitments.set(pc.signer_id, pc)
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
  session.group_commitment_point = snap.group_commitment_point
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
      let group_r = match snap.group_commitment_point {
        Some(pt) => pt
        None =>
          raise CorruptedJournal(
            "coordinator snapshot missing group_commitment_point",
          )
      }
      if snap.active_commitments.length() < snap.profile.threshold {
        raise CorruptedJournal(
          "coordinator snapshot active_commitments below threshold",
        )
      }
      let expected_r = frost_group_commitment(
        snap.group_keys.group_public_key(),
        snap.message_digest.to_bytes(),
        snap.active_commitments,
      )
      if group_r != expected_r {
        raise CorruptedJournal(
          "coordinator snapshot group_commitment_point mismatch",
        )
      }
      let sample_ctx = session.signer_context(
        snap.active_commitments[0].signer_id,
      )
      let expected_r2 = compute_round2_transcript_digest(
        sample_ctx,
        snap.active_commitments,
        group_r,
      )
      if r2 != expected_r2 {
        raise CorruptedJournal(
          "coordinator snapshot round2_transcript_digest mismatch",
        )
      }
      for s in snap.shares {
        match session.issued_packages.get(s.signer_id) {
          Some(pkg) => {
            if s.package_id != pkg.package_id ||
              s.binding.transcript_digest != r2 ||
              s.binding.commitment != pkg.binding.commitment {
              raise CorruptedJournal(
                "coordinator snapshot share mismatches issued package",
              )
            }
            session.verify_share_cryptographically(s, group_r)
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
            sig.group_public_key != snap.group_keys.group_public_key() ||
            sig.aggregate_nonce_point != group_r ||
            sig.share_receipts.length() < snap.profile.threshold {
            raise CorruptedJournal(
              "coordinator snapshot completed signature invalid",
            )
          }
          sig.verify()
          let expected_sig_digest = compute_threshold_signature_digest(
            snap.profile,
            snap.session_id,
            snap.attempt_id,
            r2,
            sig.group_public_key,
            sig.signature_bytes,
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
/// Strictly encapsulated concurrent multi-session hub (`priv` fields) enforcing
/// shared `@ct.ResourceCeiling` and strict `(session_id, attempt_id)` isolation.
pub struct SessionHub {
  priv credentials : CoordinatorCredentials
  priv ceiling : @ct.ResourceCeiling
  priv sessions : Map[String, CoordinatorSession]
  priv mut work_units_used : Int64
  priv mut snapshot_count : Int32
}

///|
pub fn SessionHub::new(
  credentials : CoordinatorCredentials,
  ceiling : @ct.ResourceCeiling,
) -> SessionHub raise SessionError {
  if ceiling.max_items <= 0 ||
    ceiling.max_bytes <= 0 ||
    ceiling.max_snapshots <= 0 ||
    ceiling.max_work_units <= 0L {
    raise InvalidConfig("hub resource ceiling bounds must be positive")
  }
  {
    credentials,
    ceiling,
    sessions: Map([]),
    work_units_used: 0L,
    snapshot_count: 0,
  }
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
  message_digest : @ct.Digest32,
  group_keys : GroupKeyConfig,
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
    self.credentials,
    profile,
    session_id,
    attempt_id,
    message_digest,
    group_keys,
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
  credentials : CoordinatorCredentials,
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
  let hub = SessionHub::new(credentials, snap.ceiling)
  hub.work_units_used = snap.work_units_used
  hub.snapshot_count = snap.snapshot_count
  for cs in snap.sessions {
    let restored = CoordinatorSession::restore_from_snapshot(credentials, cs)
    let key = session_attempt_key(restored.session_id, restored.attempt_id)
    if hub.sessions.contains(key) {
      raise CorruptedJournal("duplicate session/attempt in hub snapshot")
    }
    hub.sessions.set(key, restored)
  }
  hub
}
