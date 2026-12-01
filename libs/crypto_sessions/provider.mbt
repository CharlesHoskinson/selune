///|
/// Durable `SessionProvider` and `Signer` state machine with:
/// - Strictly encapsulated (`priv`) `ParticipantCredentials` custody (`identity_seed`,
///   `nonce_secret_seed`, threshold `secret_share` `x_i`) and `priv` journal/store state
/// - Genuine RFC 9591 FROST(Ed25519, SHA-512) 2-nonce hiding/binding `(d_i, e_i)` derivation
///   and commitment pair `(D_i = [d_i]B, E_i = [e_i]B)`
/// - Real Ed25519 transport authentication on Round 1 commitments & Round 3 shares
/// - Real Ed25519 verification of Round 2 coordinator packages
/// - Real RFC 9591 FROST share computation `s_i = (d_i + e_i * rho_i + c * lambda_i * x_i) mod L`
/// - Write-ahead hash-chained `DurableJournalStore` persistence BEFORE state exposure/share release
/// - Monotonic lineage + sequence + hash-chain rollback protection surviving POSIX restarts (`RB-22`).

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
    128
  for m in ctx.roster {
    total = total + utf8_bytes(m).length()
  }
  total = total + ctx.group_keys.participants.length() * 64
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
    128
  for pc in pkg.active_commitments {
    total = total +
      utf8_bytes(pc.signer_id).length() +
      utf8_bytes(pc.commitment).length() +
      pc.hiding_point.length() +
      pc.binding_point.length()
  }
  total
}

///|
/// Independently constructs an authorized `SigningContext` for a signer participant
/// in a named threshold signing session attempt, pinned to validated `group_keys`.
pub fn SigningContext::new(
  profile : ThresholdProfile,
  session_id : String,
  attempt_id : Int32,
  signer_id : String,
  coordinator_id : String,
  message_digest : @ct.Digest32,
  group_keys : GroupKeyConfig,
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
  if group_keys.threshold != profile.threshold {
    raise InvalidConfig("group_keys threshold does not match profile threshold")
  }
  let canonical_roster = group_keys.roster()
  if canonical_roster.length() < profile.threshold ||
    canonical_roster.length() > profile.max_participants {
    raise InvalidConfig("roster length outside profile threshold bounds")
  }
  if !roster_contains(canonical_roster, signer_id) {
    raise UnknownParticipant("signer_id not present in group_keys roster")
  }
  let transcript_digest = compute_initial_transcript_digest(
    profile, session_id, attempt_id, coordinator_id, group_keys, message_digest,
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
    group_keys,
    transcript_digest,
  }
  if context_byte_size(ctx) > profile.ceiling.max_bytes {
    raise ResourceLimitExceeded("signing context exceeds ceiling.max_bytes")
  }
  ctx
}

///|
/// Strictly encapsulated volatile in-memory signing request handle invalidated by crash/restart.
#derive(Eq, Debug)
pub struct SigningRequest {
  priv nonce : @ct.NonceIdentity
  priv envelope : AuthenticatedPackage
  priv request_identity : @ct.RequestIdentity
  priv dispatch_epoch : Int32
  priv token : String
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
/// Strictly encapsulated durable signing provider (`priv` fields prevent external
/// inspection of credentials or mutation/erasure of one-use nonce journal state).
pub struct SessionProvider {
  priv credentials : ParticipantCredentials
  priv store : DurableJournalStore
  priv aliases : Map[String, @ct.NonceIdentity]
  priv policies : Map[String, @ct.KeyPolicy]
  priv journal : Map[String, JournalEntry]
  priv open_requests : Map[String, String]
  priv ceiling : @ct.ResourceCeiling
  priv mut seq : Int64
  priv mut prev_checksum : @ct.Digest32
  priv mut last_checksum : @ct.Digest32
  priv recovery_epoch : Int32
  priv mut written_epoch : Int32
  priv mut snapshot_count : Int32
  priv mut work_units_used : Int64
  priv mut next_token_seq : Int64
}

///|
/// Strictly encapsulated signer handle bound to one physical nonce reservation.
pub struct Signer {
  priv provider : SessionProvider
  priv nonce : @ct.NonceIdentity
  priv alias_name : String
  priv context : SigningContext
}

///|
pub fn SessionProvider::new(
  credentials : ParticipantCredentials,
  bindings : Array[(String, @ct.NonceIdentity)],
  policies : Array[@ct.KeyPolicy],
  ceiling : @ct.ResourceCeiling,
  store : DurableJournalStore,
) -> SessionProvider raise SessionError {
  if ceiling.max_items <= 0 ||
    ceiling.max_bytes <= 0 ||
    ceiling.max_snapshots <= 0 ||
    ceiling.max_work_units <= 0L {
    raise InvalidConfig("resource ceiling bounds must be positive")
  }
  if store.is_closed() {
    raise JournalPersistFailed(
      "cannot initialize SessionProvider onto a closed DurableJournalStore",
    )
  }
  if store.high_water_seq() != 0L {
    raise RollbackRejected(
      "cannot initialize a fresh SessionProvider onto a non-empty DurableJournalStore; use restore_from_journal",
    )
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
  let zero = @ct.Digest32::zero()
  {
    credentials,
    store,
    aliases,
    policies: policy_map,
    journal: Map([]),
    open_requests: Map([]),
    ceiling,
    seq: 0L,
    prev_checksum: zero,
    last_checksum: zero,
    recovery_epoch: 0,
    written_epoch: 0,
    snapshot_count: 0,
    work_units_used: 0L,
    next_token_seq: 1L,
  }
}

///|
pub fn SessionProvider::credentials_signer_id(self : SessionProvider) -> String {
  self.credentials.signer_id
}

///|
pub fn SessionProvider::identity_public_key(self : SessionProvider) -> Bytes {
  self.credentials.identity_public_key
}

///|
pub fn SessionProvider::verifying_share(self : SessionProvider) -> Bytes {
  self.credentials.verifying_share
}

///|
pub fn SessionProvider::seq(self : SessionProvider) -> Int64 {
  self.seq
}

///|
pub fn SessionProvider::lineage_id(self : SessionProvider) -> @ct.Digest32 {
  self.store.lineage_id()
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
fn SessionProvider::require_credentials_match_context(
  self : SessionProvider,
  nonce : @ct.NonceIdentity,
  context : SigningContext,
) -> ParticipantPublicKey raise SessionError {
  if context.signer_id != self.credentials.signer_id {
    raise WrongContext("context signer_id does not match provider credentials")
  }
  if nonce.key_id != self.credentials.key_id ||
    nonce.key_epoch != self.credentials.key_epoch {
    raise UnauthorizedOperation(
      "nonce key_id/key_epoch does not match participant threshold credentials",
    )
  }
  match context.group_keys.participant(self.credentials.signer_id) {
    None =>
      raise UnknownParticipant(
        "provider participant missing from context group_keys",
      )
    Some(p_pub) => {
      if p_pub.participant_index != self.credentials.participant_index {
        raise WrongContext("participant_index mismatch against group_keys")
      }
      if p_pub.identity_public_key != self.credentials.identity_public_key {
        raise AuthenticationFailed(
          "provider identity_public_key does not match registered group_keys",
        )
      }
      if p_pub.verifying_share != self.credentials.verifying_share {
        raise InvalidShareSignature(
          "provider verifying_share does not match registered group_keys",
        )
      }
      p_pub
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

///|
fn bytes_all_zero(b : Bytes) -> Bool {
  let mut acc = 0
  for i = 0; i < b.length(); i = i + 1 {
    acc = acc | b[i].to_int()
  }
  acc == 0
}

///|
fn SessionProvider::nonce_seal_mask(
  self : SessionProvider,
  nonce : @ct.NonceIdentity,
  context : SigningContext,
) -> Bytes {
  let buf : Array[Byte] = []
  push_str(buf, "selune.frost.nonce-seal.v4")
  push_bytes_lp(buf, self.credentials.nonce_secret_seed)
  push_nonce(buf, nonce)
  push_context(buf, context)
  sha512(Bytes::from_array(buf))
}

///|
fn SessionProvider::seal_nonce_salt(
  self : SessionProvider,
  nonce : @ct.NonceIdentity,
  context : SigningContext,
  rand_64 : Bytes,
) -> Bytes raise SessionError {
  if rand_64.length() != 64 {
    raise InvalidConfig("nonce seal requires 64-byte randomness pair")
  }
  let mask = self.nonce_seal_mask(nonce, context)
  let out = FixedArray::make(64, b'\x00')
  for i = 0; i < 64; i = i + 1 {
    out[i] = (rand_64[i].to_int() ^ mask[i].to_int()).to_byte()
  }
  Bytes::from_array(out)
}

///|
fn SessionProvider::unseal_nonce_salt(
  self : SessionProvider,
  nonce : @ct.NonceIdentity,
  context : SigningContext,
  sealed_salt : Bytes,
) -> (Bytes, Bytes) raise SessionError {
  if sealed_salt.length() != 64 {
    raise CorruptedJournal(
      "pre-spend journal entry missing 64-byte sealed_nonce_salt",
    )
  }
  let mask = self.nonce_seal_mask(nonce, context)
  let raw = FixedArray::make(64, b'\x00')
  for i = 0; i < 64; i = i + 1 {
    raw[i] = (sealed_salt[i].to_int() ^ mask[i].to_int()).to_byte()
  }
  let raw_bytes = Bytes::from_array(raw)
  (slice_bytes(raw_bytes, 0, 32), slice_bytes(raw_bytes, 32, 32))
}

///|
/// RFC 9591 Section 4.1 randomized `nonce_generate` inside custody:
/// Draws 64 bytes of fresh entropy (`rand_d || rand_e`) from OS `getrandom(2)`
/// (native) or monotonic DRBG (wasm/js) on EVERY call, deriving
/// `d_i = H3(rand_d || secret_share)` and `e_i = H3(rand_e || secret_share)`.
/// Kills Probe N: wiping the journal and re-instantiating fresh providers yields
/// independent `(D_i, E_i)` pairs, making linear nonce-reuse key recovery impossible.
fn SessionProvider::generate_random_frost_nonces(
  self : SessionProvider,
) -> (Bytes, Bytes, Bytes) raise SessionError {
  for _attempt = 0; _attempt < 16; _attempt = _attempt + 1 {
    let raw_64 = wal_io_getrandom(64)
    let rand_d = slice_bytes(raw_64, 0, 32)
    let rand_e = slice_bytes(raw_64, 32, 32)
    if bytes_all_zero(rand_d) || bytes_all_zero(rand_e) || rand_d == rand_e {
      continue
    }
    let d_i = frost_nonce_generate(self.credentials.secret_share, rand_d)
    let e_i = frost_nonce_generate(self.credentials.secret_share, rand_e)
    if !scalar_is_zero(d_i) && !scalar_is_zero(e_i) && d_i != e_i {
      return (d_i, e_i, raw_64)
    }
  }
  raise JournalPersistFailed(
    "failed to sample valid non-zero RFC 9591 FROST nonce pair from entropy source",
  )
}

///|
/// RFC 9591 Section 4.1 `nonce_generate` with caller-supplied 64-byte auxiliary
/// randomness `(rand_d || rand_e)` for deterministic KAT and cross-target parity tests.
fn SessionProvider::derive_frost_nonces_from_aux(
  self : SessionProvider,
  aux_rand_64 : Bytes,
) -> (Bytes, Bytes) raise SessionError {
  if aux_rand_64.length() != 64 {
    raise InvalidConfig(
      "aux_rand_64 must be exactly 64 bytes (32 hiding + 32 binding randomness)",
    )
  }
  let rand_d = slice_bytes(aux_rand_64, 0, 32)
  let rand_e = slice_bytes(aux_rand_64, 32, 32)
  if bytes_all_zero(rand_d) || bytes_all_zero(rand_e) {
    raise InvalidConfig(
      "aux_rand_64 hiding and binding randomness halves must be non-zero",
    )
  }
  if rand_d == rand_e {
    raise InvalidConfig(
      "aux_rand_64 hiding and binding randomness halves must be distinct",
    )
  }
  let d_i = frost_nonce_generate(self.credentials.secret_share, rand_d)
  let e_i = frost_nonce_generate(self.credentials.secret_share, rand_e)
  if scalar_is_zero(d_i) || scalar_is_zero(e_i) || d_i == e_i {
    raise InvalidConfig(
      "aux_rand_64 produced degenerate zero or equal FROST nonces",
    )
  }
  (d_i, e_i)
}

///|
fn SessionProvider::build_snapshot(
  self : SessionProvider,
  target_seq : Int64,
  target_prev_checksum : @ct.Digest32,
  target_written_epoch : Int32,
  target_work : Int64,
  override_entry : (String, JournalEntry)?,
) -> JournalSnapshot raise SessionError {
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

  let entry_key_set : Map[String, Bool] = Map([])
  self.journal.each(fn(k, _v) { entry_key_set.set(k, true) })
  match override_entry {
    Some((ok, _)) => entry_key_set.set(ok, true)
    None => ()
  }
  let entry_keys : Array[String] = []
  entry_key_set.each(fn(k, _v) { entry_keys.push(k) })
  sort_strings_lex(entry_keys)

  let entries : Array[JournalEntry] = []
  for k in entry_keys {
    match override_entry {
      Some((ok, oe)) if ok == k => entries.push(oe)
      _ =>
        match self.journal.get(k) {
          Some(e) => entries.push(e)
          None => ()
        }
    }
  }

  let unsigned : JournalSnapshot = {
    version: CRYPTO_SESSIONS_VERSION,
    lineage_id: self.store.lineage_id(),
    seq: target_seq,
    entry_count: entries.length(),
    recovery_epoch: target_written_epoch,
    snapshot_count: 0,
    work_units_used: target_work,
    signer_id: self.credentials.signer_id,
    identity_public_key: self.credentials.identity_public_key,
    ceiling: self.ceiling,
    aliases,
    policies,
    entries,
    prev_checksum: target_prev_checksum,
    checksum: @ct.Digest32::zero(),
    chain_digest: @ct.Digest32::zero(),
    journal_signature: Bytes::from_array([]),
  }
  let frame = frame_journal_snapshot(unsigned)
  let auth_bytes = canonical_journal_auth_bytes(
    self.credentials.signer_id,
    frame,
  )
  let journal_signature = ed25519_sign(
    self.credentials.identity_seed,
    auth_bytes,
  )
  {
    ..unsigned,
    checksum: frame.checksum,
    chain_digest: frame.chain_digest,
    journal_signature,
  }
}

///|
/// Write-ahead durable commit: persists hash-chained framed snapshot to `DurableJournalStore`
/// BEFORE updating in-memory `self.journal`, `self.seq`, `self.last_checksum`, or `self.work_units_used`.
fn SessionProvider::commit_entry_wal(
  self : SessionProvider,
  nkey : String,
  next_entry : JournalEntry,
  work_delta : Int64,
) -> Unit raise SessionError {
  let next_seq = self.seq + 1L
  let next_work = self.work_units_used + work_delta
  let next_prev = self.last_checksum
  let candidate = self.build_snapshot(
    next_seq,
    next_prev,
    self.recovery_epoch,
    next_work,
    Some((nkey, next_entry)),
  )
  let frame = self.store.persist_snapshot(candidate)
  self.journal.set(nkey, next_entry)
  self.seq = next_seq
  self.prev_checksum = next_prev
  self.last_checksum = frame.checksum
  self.written_epoch = self.recovery_epoch
  self.work_units_used = next_work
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
fn SessionProvider::reserve_internal(
  self : SessionProvider,
  effect_alias : String,
  context : SigningContext,
  aux_rand_64 : Bytes?,
) -> Signer raise SessionError {
  if context_byte_size(context) > self.ceiling.max_bytes {
    raise ResourceLimitExceeded("signing context exceeds ceiling.max_bytes")
  }
  if context.role != Signer {
    raise WrongContext("signer context must carry Signer role")
  }
  let nonce = self.require_identity(effect_alias)
  let _ = self.require_credentials_match_context(nonce, context)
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
  let (d_i, e_i, raw_64) = match aux_rand_64 {
    None => self.generate_random_frost_nonces()
    Some(aux) => {
      let (d_k, e_k) = self.derive_frost_nonces_from_aux(aux)
      (d_k, e_k, aux)
    }
  }
  let hiding_point = point_base_mult_bytes(d_i)
  let binding_point = point_base_mult_bytes(e_i)
  let sealed_nonce_salt = self.seal_nonce_salt(nonce, context, raw_64)
  let commitment = format_commitment_pair(hiding_point, binding_point)
  check_str_bytes(commitment, self.ceiling.max_bytes, "commitment")

  let next_entry : JournalEntry = {
    nonce,
    context,
    commitment,
    hiding_point,
    binding_point,
    sealed_nonce_salt,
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
  }
  self.commit_entry_wal(nkey, next_entry, 1L)
  { provider: self, nonce, alias_name: effect_alias, context, }
}

///|
/// Reserves a physical nonce identity once, generates a fresh randomized RFC 9591 §4.1
/// FROST hiding + binding nonce pair `(d_i, e_i)` via OS `getrandom(2)` (native) /
/// monotonic DRBG (wasm/js), publishes `(D_i = [d_i]B, E_i = [e_i]B)`, and writes the
/// reservation (with XOR-sealed nonce salt) ahead to `DurableJournalStore` (`pilot.reserve`).
pub fn SessionProvider::reserve(
  self : SessionProvider,
  effect_alias : String,
  context : SigningContext,
) -> Signer raise SessionError {
  self.reserve_internal(effect_alias, context, None)
}

///|
/// Reserves a physical nonce identity using explicit caller-supplied 64-byte RFC 9591 §4.1
/// auxiliary randomness (`32-byte hiding_rand || 32-byte binding_rand`) for deterministic
/// RFC 9591 KAT verification and cross-target parity testing.
pub fn SessionProvider::reserve_with_aux_rand(
  self : SessionProvider,
  effect_alias : String,
  context : SigningContext,
  aux_rand_64 : Bytes,
) -> Signer raise SessionError {
  self.reserve_internal(effect_alias, context, Some(aux_rand_64))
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
/// Marks an in-flight `Pending` signing dispatch as unresolved and drops its volatile
/// handle, writing the `Unresolved` state ahead to the durable journal (`sign.recover`).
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
  let next_entry : JournalEntry = {
    ..entry,
    provider_outcome: @ct.ProviderOutcome::Unresolved(reason),
  }
  self.commit_entry_wal(nkey, next_entry, 0L)
  self.open_requests.remove(nkey)
}

///|
fn validate_active_commitments(
  context : SigningContext,
  own_commitment : String,
  own_hiding_point : Bytes,
  own_binding_point : Bytes,
  active_commitments : Array[ParticipantCommitment],
  group_commitment_point : Bytes,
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
    let p_pub = match context.group_keys.participant(pc.signer_id) {
      Some(p) => p
      None =>
        raise WrongPackage("active_commitments contains non-roster participant")
    }
    if pc.participant_index != p_pub.participant_index {
      raise WrongPackage("active_commitments participant_index mismatch")
    }
    frost_validate_prime_order_point(pc.hiding_point)
    frost_validate_prime_order_point(pc.binding_point)
    if pc.commitment !=
      format_commitment_pair(pc.hiding_point, pc.binding_point) {
      raise CommitmentMismatch(
        "active_commitments string does not match encoded (D_j, E_j) pair",
      )
    }
    if pc.signer_id == context.signer_id {
      if pc.commitment != own_commitment ||
        pc.hiding_point != own_hiding_point ||
        pc.binding_point != own_binding_point {
        raise CommitmentMismatch(
          "own commitment pair in active_commitments does not match durable reservation",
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
  let expected_group_r = frost_group_commitment(
    context.group_keys.group_public_key(),
    context.message_digest.to_bytes(),
    active_commitments,
  )
  if group_commitment_point != expected_group_r {
    raise CommitmentMismatch(
      "package group_commitment_point R does not equal RFC 9591 sum(D_j + [rho_j]E_j)",
    )
  }
}

///|
fn validate_signing_package(
  context : SigningContext,
  stored_commitment : String,
  stored_hiding_point : Bytes,
  stored_binding_point : Bytes,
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
  // Verify coordinator's Ed25519 signature over the canonical Round 2 package payload.
  let auth_bytes = canonical_package_auth_bytes(
    envelope.context,
    envelope.binding,
    envelope.active_commitments,
    envelope.group_commitment_point,
    envelope.package_id,
  )
  ed25519_verify_strict(
    context.group_keys.coordinator_public_key(),
    auth_bytes,
    envelope.coordinator_signature,
  )
  validate_active_commitments(
    context,
    stored_commitment,
    stored_hiding_point,
    stored_binding_point,
    envelope.active_commitments,
    envelope.group_commitment_point,
  )
  let expected_transcript = compute_round2_transcript_digest(
    context,
    envelope.active_commitments,
    envelope.group_commitment_point,
  )
  if envelope.binding.transcript_digest != expected_transcript {
    raise TranscriptMismatch("round 2 transcript digest mismatch")
  }
}

///|
/// Completes the exact bound request once (`pilot.finish`):
/// - Computes genuine RFC 9591 FROST share `s_i = (d_i + e_i * rho_i + c * lambda_i * x_i) mod L`
/// - Self-verifies `[s_i]B == D_i + [rho_i]E_i + [c * lambda_i]Y_i`
/// - Signs the `ShareReceipt` with the participant's Ed25519 transport identity key
/// - Persists the hash-chained `Spent` journal frame WRITE-AHEAD BEFORE releasing the share
/// - Re-returns an already-`Spent` share receipt idempotently with ZERO mutation if called again.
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
  let p_pub = self.require_credentials_match_context(
    request.nonce,
    entry.context,
  )
  self.require_policy(
    request.nonce,
    entry.context.suite,
    @ct.KeyOperation::ThresholdSign,
  )
  self.check_work_budget(1L)
  let phase = advance_phase(entry.phase, Finish, BoundRequest)

  // Unseal custodied RFC 9591 §4.1 randomness (rand_d, rand_e), re-derive (d_i, e_i),
  // and verify [d_i]B == D_i and [e_i]B == E_i before producing the signature share.
  let (rand_d, rand_e) = self.unseal_nonce_salt(
    request.nonce,
    entry.context,
    entry.sealed_nonce_salt,
  )
  let d_i = frost_nonce_generate(self.credentials.secret_share, rand_d)
  let e_i = frost_nonce_generate(self.credentials.secret_share, rand_e)
  if scalar_is_zero(d_i) ||
    scalar_is_zero(e_i) ||
    point_base_mult_bytes(d_i) != entry.hiding_point ||
    point_base_mult_bytes(e_i) != entry.binding_point {
    raise CorruptedJournal(
      "custodied FROST nonce pair (D_i, E_i) does not match durable reservation",
    )
  }
  let msg_bytes = entry.context.message_digest.to_bytes()
  let group_pk = entry.context.group_keys.group_public_key()
  let rho_i = frost_binding_factor(
    p_pub.participant_index,
    group_pk,
    msg_bytes,
    request.envelope.active_commitments,
  )
  let active_indices : Array[Int32] = []
  for pc in request.envelope.active_commitments {
    active_indices.push(pc.participant_index)
  }
  let lambda_i = lagrange_coefficient(p_pub.participant_index, active_indices)
  let challenge = frost_challenge(
    request.envelope.group_commitment_point,
    group_pk,
    msg_bytes,
  )
  let share_scalar = frost_compute_share(
    d_i,
    e_i,
    rho_i,
    self.credentials.secret_share,
    challenge,
    lambda_i,
  )
  frost_verify_share(
    share_scalar,
    entry.hiding_point,
    entry.binding_point,
    rho_i,
    p_pub.verifying_share,
    challenge,
    lambda_i,
  )

  let round3_binding : StepBinding = {
    suite: request.envelope.context.suite,
    session_id: request.envelope.context.session_id,
    attempt_id: request.envelope.context.attempt_id,
    round: 3,
    role: Signer,
    route: {
      sender: request.envelope.context.signer_id,
      sender_role: Signer,
      recipient: request.envelope.context.coordinator_id,
      recipient_role: Coordinator,
    },
    transcript_digest: request.envelope.binding.transcript_digest,
    commitment: request.envelope.binding.commitment,
  }
  let share_digest = compute_share_digest(
    request.envelope.context.signer_id,
    request.envelope.package_id,
    round3_binding,
    entry.hiding_point,
    entry.binding_point,
    rho_i,
    share_scalar,
  )
  let share_ref = "share:" + share_digest.to_hex()
  let auth_bytes = canonical_share_auth_bytes(
    request.envelope.context.signer_id,
    request.envelope.package_id,
    round3_binding,
    entry.hiding_point,
    entry.binding_point,
    rho_i,
    share_scalar,
    share_ref,
    share_digest,
  )
  let transport_signature = ed25519_sign(
    self.credentials.identity_seed,
    auth_bytes,
  )
  let receipt : ShareReceipt = {
    signer_id: request.envelope.context.signer_id,
    package_id: request.envelope.package_id,
    binding: round3_binding,
    hiding_point: entry.hiding_point,
    binding_point: entry.binding_point,
    binding_factor: rho_i,
    share_scalar,
    share_ref,
    share_digest,
    transport_signature,
  }

  let next_entry : JournalEntry = {
    ..entry,
    sealed_nonce_salt: Bytes::from_array([]),
    phase,
    completed_package_id: Some(request.envelope.package_id),
    share_receipt: Some(receipt),
    provider_outcome: @ct.ProviderOutcome::Resolved(receipt.share_digest),
    completions: entry.completions + 1,
  }
  // WRITE-AHEAD: persist Spent state to DurableJournalStore BEFORE releasing share.
  self.commit_entry_wal(nkey, next_entry, 1L)
  self.open_requests.remove(nkey)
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
  frost_validate_prime_order_point(entry.hiding_point)
  frost_validate_prime_order_point(entry.binding_point)
  if entry.commitment !=
    format_commitment_pair(entry.hiding_point, entry.binding_point) {
    raise CorruptedJournal(
      "journal entry commitment does not match encoded (D_i, E_i) pair",
    )
  }
  match entry.phase {
    Ready => raise CorruptedJournal("Ready phase cannot be stored in journal")
    Reserved | Committed => {
      if entry.sealed_nonce_salt.length() != 64 {
        raise CorruptedJournal(
          "pre-begin entry missing 64-byte sealed_nonce_salt",
        )
      }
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
      if entry.sealed_nonce_salt.length() != 64 {
        raise CorruptedJournal(
          "Pending entry missing 64-byte sealed_nonce_salt",
        )
      }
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
            entry.hiding_point,
            entry.binding_point,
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
      if entry.sealed_nonce_salt.length() != 0 {
        raise CorruptedJournal(
          "Spent entry must wipe sealed_nonce_salt to empty bytes",
        )
      }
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
            entry.hiding_point,
            entry.binding_point,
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
          if rcpt.hiding_point != entry.hiding_point ||
            rcpt.binding_point != entry.binding_point {
            raise CorruptedJournal("Spent entry share (D_i, E_i) mismatch")
          }
          let p_pub = match
            entry.context.group_keys.participant(rcpt.signer_id) {
            Some(p) => p
            None =>
              raise CorruptedJournal(
                "Spent entry signer missing from group_keys",
              )
          }
          let auth_bytes = canonical_share_auth_bytes(
            rcpt.signer_id,
            rcpt.package_id,
            rcpt.binding,
            rcpt.hiding_point,
            rcpt.binding_point,
            rcpt.binding_factor,
            rcpt.share_scalar,
            rcpt.share_ref,
            rcpt.share_digest,
          )
          ed25519_verify_strict(
            p_pub.identity_public_key,
            auth_bytes,
            rcpt.transport_signature,
          )
          let msg_bytes = entry.context.message_digest.to_bytes()
          let group_pk = entry.context.group_keys.group_public_key()
          let expected_rho = frost_binding_factor(
            p_pub.participant_index,
            group_pk,
            msg_bytes,
            pkg.active_commitments,
          )
          if rcpt.binding_factor != expected_rho {
            raise CorruptedJournal("Spent entry share binding_factor mismatch")
          }
          let active_indices : Array[Int32] = []
          for pc in pkg.active_commitments {
            active_indices.push(pc.participant_index)
          }
          let lambda_i = lagrange_coefficient(
            p_pub.participant_index,
            active_indices,
          )
          let challenge = frost_challenge(
            pkg.group_commitment_point,
            group_pk,
            msg_bytes,
          )
          frost_verify_share(
            rcpt.share_scalar,
            rcpt.hiding_point,
            rcpt.binding_point,
            rcpt.binding_factor,
            p_pub.verifying_share,
            challenge,
            lambda_i,
          )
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
/// Verifies all safety and cryptographic invariants across every entry in the provider journal.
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
/// Exports the framed, hash-chained, Ed25519-authenticated durable journal snapshot
/// with ZERO secrets and ZERO volatile handles (`sign.recover`, `pilot.recover`).
pub fn SessionProvider::export_journal(
  self : SessionProvider,
) -> JournalSnapshot raise SessionError {
  if self.snapshot_count >= self.ceiling.max_snapshots {
    raise ResourceLimitExceeded("provider reached ceiling.max_snapshots")
  }
  self.verify_invariants()
  self.snapshot_count = self.snapshot_count + 1
  self.build_snapshot(
    self.seq,
    self.prev_checksum,
    self.written_epoch,
    self.work_units_used,
    None,
  )
}

///|
/// Rebuilds a fresh `SessionProvider` solely from a framed, hash-chained, Ed25519-authenticated
/// `JournalSnapshot` attached to its `DurableJournalStore` and custodied `ParticipantCredentials`.
/// - REFUSES any snapshot whose `lineage_id != store.lineage_id()` (`RollbackRejected`, kills probe S).
/// - REFUSES any snapshot with `seq < store.high_water_seq()` (`RollbackRejected`, survives POSIX restart).
/// - REFUSES any snapshot at `seq == store.high_water_seq()` whose `checksum` or `chain_digest`
///   diverges from the durable store's fsynced record.
/// - REFUSES any snapshot with `seq > store.high_water_seq()` unless it is the exact next
///   hash-chained successor (`seq == high_water_seq + 1 && prev_checksum == last_checksum`).
/// - Discards ALL volatile handles (`open_requests` starts empty) and increments `recovery_epoch`.
pub fn SessionProvider::restore_from_journal(
  credentials : ParticipantCredentials,
  snapshot : JournalSnapshot,
  store : DurableJournalStore,
) -> SessionProvider raise SessionError {
  if store.is_closed() {
    raise JournalPersistFailed(
      "cannot restore SessionProvider onto a closed DurableJournalStore",
    )
  }
  if snapshot.version != CRYPTO_SESSIONS_VERSION {
    raise CorruptedJournal("unsupported journal snapshot version")
  }
  if snapshot.signer_id != credentials.signer_id ||
    snapshot.identity_public_key != credentials.identity_public_key {
    raise AuthenticationFailed(
      "journal snapshot identity does not match participant credentials",
    )
  }
  if snapshot.ceiling.max_items <= 0 ||
    snapshot.ceiling.max_bytes <= 0 ||
    snapshot.ceiling.max_snapshots <= 0 ||
    snapshot.ceiling.max_work_units <= 0L {
    raise CorruptedJournal("invalid ceiling in journal snapshot")
  }
  if snapshot.entries.length() > snapshot.ceiling.max_items {
    raise CorruptedJournal("journal entries exceed ceiling.max_items")
  }
  if snapshot.entry_count != snapshot.entries.length() {
    raise CorruptedJournal("journal snapshot entry_count mismatch")
  }
  if snapshot.work_units_used < 0L ||
    snapshot.work_units_used > snapshot.ceiling.max_work_units {
    raise CorruptedJournal("work_units_used outside ceiling bounds")
  }

  // 1. Verify framing SHA-256 checksum, hash-chain digest, and provider Ed25519 signature.
  let frame = frame_journal_snapshot(snapshot)
  if snapshot.checksum != frame.checksum ||
    snapshot.chain_digest != frame.chain_digest {
    raise CorruptedJournal(
      "journal snapshot SHA-256 checksum or chain mismatch",
    )
  }
  let auth_bytes = canonical_journal_auth_bytes(credentials.signer_id, frame)
  ed25519_verify_strict(
    credentials.identity_public_key,
    auth_bytes,
    snapshot.journal_signature,
  )

  // 2. Enforce lineage binding, monotonic high-water mark, and hash-chain continuity (`RB-22`).
  if snapshot.lineage_id != store.lineage_id() {
    raise RollbackRejected(
      "refused journal restore across mismatched durable store lineage_id",
    )
  }
  if snapshot.seq < store.high_water_seq() {
    raise RollbackRejected(
      "refused rollback to older journal snapshot: snapshot.seq < durable high_water_seq",
    )
  }
  if snapshot.seq == store.high_water_seq() {
    if snapshot.seq == 0L {
      if !snapshot.entries.is_empty() ||
        snapshot.prev_checksum != @ct.Digest32::zero() {
        raise CorruptedJournal("non-empty genesis snapshot at seq 0")
      }
    } else if frame.checksum != store.last_checksum() ||
      frame.chain_digest != store.chain_digest() {
      raise RollbackRejected(
        "refused divergent journal snapshot at durable high_water_seq",
      )
    }
  } else if snapshot.seq != store.high_water_seq() + 1L ||
    snapshot.prev_checksum != store.last_checksum() {
    raise RollbackRejected(
      "refused non-contiguous or broken hash-chain journal snapshot",
    )
  }

  // 3. Reconstruct provider state and verify every entry invariant before accepting restore.
  let aliases : Map[String, @ct.NonceIdentity] = Map([])
  for a in snapshot.aliases {
    if a.alias_name.length() == 0 ||
      a.nonce.key_id.length() == 0 ||
      a.nonce.nonce_hex.length() == 0 {
      raise CorruptedJournal("invalid alias binding in journal snapshot")
    }
    match aliases.get(a.alias_name) {
      Some(prev) if prev != a.nonce =>
        raise CorruptedJournal("conflicting alias in journal snapshot")
      _ => aliases.set(a.alias_name, a.nonce)
    }
  }
  let policy_map : Map[String, @ct.KeyPolicy] = Map([])
  for pol in snapshot.policies {
    if pol.key_id.length() == 0 {
      raise CorruptedJournal("invalid key policy in journal snapshot")
    }
    let pkey = policy_canonical_key(pol.key_id, pol.key_epoch)
    match policy_map.get(pkey) {
      Some(prev) if prev != pol =>
        raise CorruptedJournal("conflicting key policy in journal snapshot")
      _ => policy_map.set(pkey, pol)
    }
  }
  let journal : Map[String, JournalEntry] = Map([])
  for entry in snapshot.entries {
    verify_entry_invariants(entry, snapshot.ceiling)
    let nkey = nonce_canonical_key(entry.nonce)
    if journal.contains(nkey) {
      raise CorruptedJournal(
        "duplicate physical nonce entry in journal snapshot",
      )
    }
    journal.set(nkey, entry)
  }

  if snapshot.seq == store.high_water_seq() + 1L {
    let _ = store.persist_snapshot(snapshot)
  }

  let effective_last_checksum = if snapshot.seq == 0L {
    @ct.Digest32::zero()
  } else {
    frame.checksum
  }
  {
    credentials,
    store,
    aliases,
    policies: policy_map,
    journal,
    open_requests: Map([]),
    ceiling: snapshot.ceiling,
    seq: snapshot.seq,
    prev_checksum: snapshot.prev_checksum,
    last_checksum: effective_last_checksum,
    recovery_epoch: snapshot.recovery_epoch + 1,
    written_epoch: snapshot.recovery_epoch,
    snapshot_count: 0,
    work_units_used: snapshot.work_units_used,
    next_token_seq: 1L,
  }
}

///|
/// Restores directly from the latest durable snapshot persisted in `store`.
pub fn SessionProvider::restore_latest(
  credentials : ParticipantCredentials,
  store : DurableJournalStore,
) -> SessionProvider raise SessionError {
  match store.latest_snapshot() {
    Some(snap) =>
      SessionProvider::restore_from_journal(credentials, snap, store)
    None =>
      raise CorruptedJournal(
        "durable journal store contains no persisted snapshot",
      )
  }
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
pub fn Signer::hiding_point(self : Signer) -> Bytes raise SessionError {
  self.provider.require_entry(self.nonce).hiding_point
}

///|
pub fn Signer::binding_point(self : Signer) -> Bytes raise SessionError {
  self.provider.require_entry(self.nonce).binding_point
}

///|
/// Publishes the Round 1 RFC 9591 commitment pair `(D_i, E_i)` (`pilot.publish`, `DurableReservation`),
/// persisting `Committed` write-ahead and authenticating the message with the signer's Ed25519 key.
pub fn Signer::publish(self : Signer) -> CommitmentMessage raise SessionError {
  let entry = self.provider.require_entry(self.nonce)
  self.provider.require_policy(
    self.nonce,
    self.context.suite,
    @ct.KeyOperation::ThresholdCommit,
  )
  self.provider.check_work_budget(1L)
  let phase = advance_phase(entry.phase, Publish, DurableReservation)
  let binding : StepBinding = {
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
  }
  let auth_bytes = canonical_commitment_auth_bytes(
    self.context.profile_name,
    self.context.message_digest,
    binding,
    entry.hiding_point,
    entry.binding_point,
  )
  let transport_signature = ed25519_sign(
    self.provider.credentials.identity_seed,
    auth_bytes,
  )
  let nkey = nonce_canonical_key(self.nonce)
  let next_entry : JournalEntry = { ..entry, phase, }
  self.provider.commit_entry_wal(nkey, next_entry, 1L)
  {
    profile_name: self.context.profile_name,
    message_digest: self.context.message_digest,
    binding,
    hiding_point: entry.hiding_point,
    binding_point: entry.binding_point,
    transport_signature,
  }
}

///|
/// Validates and accepts an Ed25519-authenticated Round 2 signing package (`sign.bind`, `pilot.bind`),
/// writing `Pending` ahead to the durable journal before returning a volatile `SigningRequest`.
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
    entry.hiding_point,
    entry.binding_point,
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
  let nkey = nonce_canonical_key(self.nonce)
  let next_entry : JournalEntry = {
    ..entry,
    phase,
    accepted: Some(envelope),
    request_identity: Some(req_id),
    provider_outcome: Pending,
    launches: entry.launches + 1,
  }
  self.provider.commit_entry_wal(nkey, next_entry, 1L)
  let token = self.provider.allocate_token()
  self.provider.open_requests.set(nkey, token)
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
      let nkey = nonce_canonical_key(self.nonce)
      let next_entry : JournalEntry = {
        ..entry,
        recovery_count: entry.recovery_count + 1,
      }
      self.provider.commit_entry_wal(nkey, next_entry, 1L)
      let token = self.provider.allocate_token()
      self.provider.open_requests.set(nkey, token)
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
    entry.hiding_point,
    entry.binding_point,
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
