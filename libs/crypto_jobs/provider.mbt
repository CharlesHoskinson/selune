///|
/// Opaque cryptographic key provider, physical key+nonce resolution across aliases,
/// and durable one-use physical nonce reservation history surviving restart and key reimport
/// (`SCR-036`, `seal.admit`, `seal.reserve`).

///|
const JOURNAL_MAGIC_0 : Byte = b'S'
const JOURNAL_MAGIC_1 : Byte = b'C'
const JOURNAL_MAGIC_2 : Byte = b'J'
const JOURNAL_MAGIC_3 : Byte = b'1'
const JOURNAL_VERSION : Int = 1

///|
/// Durable lifecycle state of a physical `(key_id, nonce)` reservation.
/// Once created, a reservation entry is NEVER deleted — even on cancellation,
/// worker crash, provider restart, or key reimport (`seal.reserve`).
#derive(Eq, Debug)
pub(all) enum ReservationState {
  Reserved
  SealingInProgress
  Committed
  BurnedOnCancel
  BurnedOnCrash
}

///|
pub fn ReservationState::wire_tag(self : ReservationState) -> Int {
  match self {
    Reserved => 1
    SealingInProgress => 2
    Committed => 3
    BurnedOnCancel => 4
    BurnedOnCrash => 5
  }
}

///|
pub fn ReservationState::from_wire_tag(tag : Int) -> ReservationState? {
  match tag {
    1 => Some(Reserved)
    2 => Some(SealingInProgress)
    3 => Some(Committed)
    4 => Some(BurnedOnCancel)
    5 => Some(BurnedOnCrash)
    _ => None
  }
}

///|
/// Public metadata for an opaque key handle (never contains secret bytes).
#derive(Eq, Debug)
pub(all) struct KeyHandleInfo {
  alias_name : String
  physical_key_id : String
  policy : @ct.KeyPolicy
  public_key_hex : String
}

///|
/// Durable record binding one physical `(key_id, key_epoch, nonce_hex)` to its unique request owner.
#derive(Eq, Debug)
pub(all) struct NonceReservation {
  identity : @ct.NonceIdentity
  request_id : String
  intent_digest : @ct.Digest32
  state : ReservationState
  alias_used : String
  detail : String
}

///|
/// Durable request record tracked by the provider (`SCR-035`, `SCR-036`, `seal.reserve`).
#derive(Eq, Debug)
pub(all) struct ProviderRequestRecord {
  identity : @ct.RequestIdentity
  nonce_identity : @ct.NonceIdentity?
  outcome : @ct.ProviderOutcome
}

///|
/// Per-recipient X25519 + HKDF-SHA256 + ChaCha20-Poly1305 wrapped CEK envelope.
#derive(Eq, Debug)
pub(all) struct RecipientEnvelope {
  recipient_id : String
  wrap_suite : @ct.CryptoSuite
  ephemeral_public_key : FixedArray[Byte]
  wrap_nonce : FixedArray[Byte]
  wrapped_cek_ciphertext : Bytes
  wrapped_cek_tag : FixedArray[Byte]
}

///|
/// Authorized recipient specification (public key only).
#derive(Eq, Debug)
pub(all) struct RecipientSpec {
  recipient_id : String
  x25519_public_key : FixedArray[Byte]
}

///|
/// Output of opaque provider AEAD sealing + per-recipient CEK wrapping.
#derive(Eq, Debug)
pub(all) struct SealedPayloadResult {
  reservation : NonceReservation
  nonce : FixedArray[Byte]
  ciphertext : Bytes
  aead_tag : FixedArray[Byte]
  envelopes : Array[RecipientEnvelope]
}

///|
/// Output of opaque provider Ed25519 signing.
#derive(Eq, Debug)
pub(all) struct ReleaseSignatureResult {
  signer_key_id : String
  signer_key_epoch : Int64
  signer_public_key : FixedArray[Byte]
  signature : FixedArray[Byte]
}

///|
priv struct PhysicalKeyEntry {
  physical_key_id : String
  suite : @ct.CryptoSuite
  mut current_epoch : Int64
  mut exportable : Bool
  mut revoked : Bool
  mut allowed_ops : Array[@ct.KeyOperation]
  mut secret_bytes : FixedArray[Byte]?
  mut public_key_bytes : FixedArray[Byte]?
}

///|
priv struct AliasBinding {
  alias_name : String
  physical_key_id : String
  bound_epoch : Int64
  mut active : Bool
}

///|
/// Isolated cryptographic key provider owning key policy, alias resolution,
/// physical key+nonce identity, and durable reservation history.
pub struct KeyProvider {
  provider_id : String
  mut journal_epoch : Int64
  priv physical_keys : Map[String, PhysicalKeyEntry]
  priv aliases : Map[String, AliasBinding]
  priv nonce_history : Map[String, NonceReservation]
  priv requests : Map[String, ProviderRequestRecord]
}

///|
/// Compute canonical content-addressed physical key identity from suite + raw secret material.
/// Ensures aliases and reimports of the exact same physical key bytes ALWAYS resolve
/// to the identical `physical_key_id`.
pub fn compute_physical_key_id(
  suite : @ct.CryptoSuite,
  raw_key : FixedArray[Byte],
) -> String {
  let enc = CanonicalEncoder::new()
  enc.write_string("selune:v0.3.0:physical-key-id")
  enc.write_u32_be(suite.wire_tag())
  enc.write_fixed(raw_key)
  "phys:" + sha256_digest(enc.to_bytes()).to_hex()
}

///|
fn reservation_map_key(physical_key_id : String, nonce_hex : String) -> String {
  physical_key_id + "|" + nonce_hex
}

///|
fn clone_ops(ops : Array[@ct.KeyOperation]) -> Array[@ct.KeyOperation] {
  let out : Array[@ct.KeyOperation] = []
  for op in ops {
    out.push(op)
  }
  out
}

///|
fn make_key_policy(entry : PhysicalKeyEntry, epoch : Int64) -> @ct.KeyPolicy {
  {
    key_id: entry.physical_key_id,
    suite: entry.suite,
    key_epoch: epoch,
    exportable: entry.exportable,
    revoked: entry.revoked,
    allowed_ops: clone_ops(entry.allowed_ops),
  }
}

///|
fn make_handle_info(
  alias_name : String,
  entry : PhysicalKeyEntry,
  epoch : Int64,
) -> KeyHandleInfo {
  let pub_hex = match entry.public_key_bytes {
    None => ""
    Some(pk) => fixed_to_hex(pk)
  }
  {
    alias_name,
    physical_key_id: entry.physical_key_id,
    policy: make_key_policy(entry, epoch),
    public_key_hex: pub_hex,
  }
}

///|
/// Create a fresh empty `KeyProvider`.
pub fn KeyProvider::new(provider_id : String) -> KeyProvider {
  {
    provider_id,
    journal_epoch: 0L,
    physical_keys: Map([]),
    aliases: Map([]),
    nonce_history: Map([]),
    requests: Map([]),
  }
}

///|
pub fn KeyProvider::provider_id(self : KeyProvider) -> String {
  self.provider_id
}

///|
pub fn KeyProvider::journal_epoch(self : KeyProvider) -> Int64 {
  self.journal_epoch
}

///|
pub fn KeyProvider::reservation_count(self : KeyProvider) -> Int {
  self.nonce_history.length()
}

///|
pub fn KeyProvider::request_count(self : KeyProvider) -> Int {
  self.requests.length()
}

///|
/// Import or reimport a 32-byte `ChaCha20Poly1305` symmetric sealing/wrapping key.
/// Reimporting the same key material under any alias binds to the SAME `physical_key_id`,
/// preserves all prior nonce reservation history, and never clears a prior revocation.
pub fn KeyProvider::import_aead_key(
  self : KeyProvider,
  alias_name : String,
  key_bytes : FixedArray[Byte],
  key_epoch : Int64,
  allowed_ops : Array[@ct.KeyOperation],
  exportable? : Bool = false,
) -> Result[KeyHandleInfo, @ct.ProtocolErrorCode] {
  if alias_name.length() == 0 || key_bytes.length() != 32 || key_epoch <= 0L {
    return Err(InvalidEncoding)
  }
  let phys_id = compute_physical_key_id(ChaCha20Poly1305, key_bytes)
  match self.aliases.get(alias_name) {
    Some(existing_alias) =>
      if existing_alias.active &&
        existing_alias.physical_key_id != phys_id &&
        key_epoch <= existing_alias.bound_epoch {
        return Err(ConflictDetected)
      }
    None => ()
  }
  let copied = clone_fixed(key_bytes)
  let entry = match self.physical_keys.get(phys_id) {
    Some(existing) => {
      if existing.suite != ChaCha20Poly1305 {
        return Err(ConflictDetected)
      }
      if key_epoch > existing.current_epoch {
        existing.current_epoch = key_epoch
      }
      // Never resurrect a revoked key and never weaken non-exportability.
      if !exportable {
        existing.exportable = false
      }
      existing.allowed_ops = clone_ops(allowed_ops)
      existing.secret_bytes = Some(copied)
      existing
    }
    None => {
      let created : PhysicalKeyEntry = {
        physical_key_id: phys_id,
        suite: ChaCha20Poly1305,
        current_epoch: key_epoch,
        exportable,
        revoked: false,
        allowed_ops: clone_ops(allowed_ops),
        secret_bytes: Some(copied),
        public_key_bytes: None,
      }
      self.physical_keys.set(phys_id, created)
      created
    }
  }
  self.aliases.set(alias_name, {
    alias_name,
    physical_key_id: phys_id,
    bound_epoch: key_epoch,
    active: true,
  })
  self.journal_epoch = self.journal_epoch + 1L
  Ok(make_handle_info(alias_name, entry, key_epoch))
}

///|
/// Import or reimport a 32-byte `Ed25519Pure` release signing key seed.
pub fn KeyProvider::import_signing_key(
  self : KeyProvider,
  alias_name : String,
  seed_bytes : FixedArray[Byte],
  key_epoch : Int64,
  allowed_ops : Array[@ct.KeyOperation],
  exportable? : Bool = false,
) -> Result[KeyHandleInfo, @ct.ProtocolErrorCode] {
  if alias_name.length() == 0 || seed_bytes.length() != 32 || key_epoch <= 0L {
    return Err(InvalidEncoding)
  }
  let pub_key = match ed25519_public_key(seed_bytes) {
    None => return Err(InvalidEncoding)
    Some(pk) => pk
  }
  let phys_id = compute_physical_key_id(Ed25519Pure, seed_bytes)
  match self.aliases.get(alias_name) {
    Some(existing_alias) =>
      if existing_alias.active &&
        existing_alias.physical_key_id != phys_id &&
        key_epoch <= existing_alias.bound_epoch {
        return Err(ConflictDetected)
      }
    None => ()
  }
  let copied = clone_fixed(seed_bytes)
  let entry = match self.physical_keys.get(phys_id) {
    Some(existing) => {
      if existing.suite != Ed25519Pure {
        return Err(ConflictDetected)
      }
      if key_epoch > existing.current_epoch {
        existing.current_epoch = key_epoch
      }
      if !exportable {
        existing.exportable = false
      }
      existing.allowed_ops = clone_ops(allowed_ops)
      existing.secret_bytes = Some(copied)
      existing.public_key_bytes = Some(pub_key)
      existing
    }
    None => {
      let created : PhysicalKeyEntry = {
        physical_key_id: phys_id,
        suite: Ed25519Pure,
        current_epoch: key_epoch,
        exportable,
        revoked: false,
        allowed_ops: clone_ops(allowed_ops),
        secret_bytes: Some(copied),
        public_key_bytes: Some(pub_key),
      }
      self.physical_keys.set(phys_id, created)
      created
    }
  }
  self.aliases.set(alias_name, {
    alias_name,
    physical_key_id: phys_id,
    bound_epoch: key_epoch,
    active: true,
  })
  self.journal_epoch = self.journal_epoch + 1L
  Ok(make_handle_info(alias_name, entry, key_epoch))
}

///|
/// Bind an additional logical alias to the exact same physical key (`seal.admit`).
pub fn KeyProvider::add_alias(
  self : KeyProvider,
  existing_alias : String,
  new_alias : String,
) -> Result[KeyHandleInfo, @ct.ProtocolErrorCode] {
  if new_alias.length() == 0 {
    return Err(InvalidEncoding)
  }
  let src = match self.aliases.get(existing_alias) {
    None => return Err(StaleKeyHandle)
    Some(b) => if !b.active { return Err(StaleKeyHandle) } else { b }
  }
  match self.aliases.get(new_alias) {
    Some(dst) =>
      if dst.active && dst.physical_key_id != src.physical_key_id {
        return Err(ConflictDetected)
      }
    None => ()
  }
  let entry = match self.physical_keys.get(src.physical_key_id) {
    None => return Err(StaleKeyHandle)
    Some(e) => e
  }
  if entry.revoked {
    return Err(RevokedKey)
  }
  self.aliases.set(new_alias, {
    alias_name: new_alias,
    physical_key_id: src.physical_key_id,
    bound_epoch: src.bound_epoch,
    active: true,
  })
  self.journal_epoch = self.journal_epoch + 1L
  Ok(make_handle_info(new_alias, entry, src.bound_epoch))
}

///|
/// Retire an alias without clearing the underlying physical key's nonce history.
pub fn KeyProvider::retire_alias(
  self : KeyProvider,
  alias_name : String,
) -> Result[Unit, @ct.ProtocolErrorCode] {
  match self.aliases.get(alias_name) {
    None => Err(StaleKeyHandle)
    Some(b) => {
      b.active = false
      self.journal_epoch = self.journal_epoch + 1L
      Ok(())
    }
  }
}

///|
/// Revoke the physical key referenced by `alias_name` across ALL its aliases.
pub fn KeyProvider::revoke_key(
  self : KeyProvider,
  alias_name : String,
) -> Result[Unit, @ct.ProtocolErrorCode] {
  let b = match self.aliases.get(alias_name) {
    None => return Err(StaleKeyHandle)
    Some(binding) => binding
  }
  match self.physical_keys.get(b.physical_key_id) {
    None => Err(StaleKeyHandle)
    Some(entry) => {
      entry.revoked = true
      self.journal_epoch = self.journal_epoch + 1L
      Ok(())
    }
  }
}

///|
/// Attempt to export secret material; non-exportable keys strictly return `ExportForbidden`.
pub fn KeyProvider::export_secret(
  self : KeyProvider,
  alias_name : String,
) -> Result[Bytes, @ct.ProtocolErrorCode] {
  let b = match self.aliases.get(alias_name) {
    None => return Err(StaleKeyHandle)
    Some(binding) => if !binding.active { return Err(StaleKeyHandle) } else { binding }
  }
  let entry = match self.physical_keys.get(b.physical_key_id) {
    None => return Err(StaleKeyHandle)
    Some(e) => e
  }
  if entry.revoked {
    return Err(RevokedKey)
  }
  if !entry.exportable {
    return Err(ExportForbidden)
  }
  match entry.secret_bytes {
    None => Err(StaleKeyHandle)
    Some(raw) => Ok(Bytes::from_array(clone_fixed(raw)))
  }
}

///|
/// Resolve a logical alias (and optional expected epoch) into its active `KeyHandleInfo`.
pub fn KeyProvider::resolve_handle(
  self : KeyProvider,
  alias_name : String,
  expected_epoch : Int64?,
) -> Result[KeyHandleInfo, @ct.ProtocolErrorCode] {
  let b = match self.aliases.get(alias_name) {
    None => return Err(StaleKeyHandle)
    Some(binding) => if !binding.active { return Err(StaleKeyHandle) } else { binding }
  }
  let entry = match self.physical_keys.get(b.physical_key_id) {
    None => return Err(StaleKeyHandle)
    Some(e) => e
  }
  if entry.revoked {
    return Err(RevokedKey)
  }
  match expected_epoch {
    Some(ep) => if ep != b.bound_epoch { return Err(StaleKeyHandle) }
    None => ()
  }
  match entry.secret_bytes {
    None => return Err(StaleKeyHandle)
    Some(_) => ()
  }
  Ok(make_handle_info(alias_name, entry, b.bound_epoch))
}

///|
/// Resolve `(alias_name, expected_epoch, nonce12)` into canonical physical `@ct.NonceIdentity`.
pub fn KeyProvider::resolve_nonce_identity(
  self : KeyProvider,
  alias_name : String,
  expected_epoch : Int64?,
  nonce : FixedArray[Byte],
) -> Result[@ct.NonceIdentity, @ct.ProtocolErrorCode] {
  if nonce.length() != 12 {
    return Err(InvalidEncoding)
  }
  match self.resolve_handle(alias_name, expected_epoch) {
    Err(code) => Err(code)
    Ok(info) =>
      Ok({
        key_id: info.physical_key_id,
        key_epoch: info.policy.key_epoch,
        nonce_hex: fixed_to_hex(nonce),
      })
  }
}

///|
/// Resolve a hex-encoded 12-byte nonce (case-insensitive) into canonical physical `@ct.NonceIdentity`.
pub fn KeyProvider::resolve_nonce_identity_hex(
  self : KeyProvider,
  alias_name : String,
  expected_epoch : Int64?,
  nonce_hex : String,
) -> Result[@ct.NonceIdentity, @ct.ProtocolErrorCode] {
  match hex_to_fixed(nonce_hex, 12) {
    None => Err(InvalidEncoding)
    Some(nonce) => self.resolve_nonce_identity(alias_name, expected_epoch, nonce)
  }
}

///|
/// Query whether a physical `(physical_key_id, nonce_hex)` has ever been reserved.
pub fn KeyProvider::lookup_reservation(
  self : KeyProvider,
  physical_key_id : String,
  nonce_hex : String,
) -> NonceReservation? {
  match hex_to_fixed(nonce_hex, 12) {
    None => None
    Some(nonce) =>
      self.nonce_history.get(
        reservation_map_key(physical_key_id, fixed_to_hex(nonce)),
      )
  }
}

///|
/// Query a durable provider request record by `request_id`.
pub fn KeyProvider::lookup_request(
  self : KeyProvider,
  request_id : String,
) -> ProviderRequestRecord? {
  self.requests.get(request_id)
}

///|
/// Strictly reserve a physical `(key_id, nonce)` for a new encryption request (`seal.reserve`).
/// Rejects before encryption if:
/// - key handle is stale/missing (`StaleKeyHandle`) or revoked (`RevokedKey`)
/// - key lacks `ChaCha20Poly1305` suite or `Seal` permission (`UnauthorizedOperation`)
/// - physical `(key_id, nonce)` was ALREADY reserved by ANY prior request, alias,
///   before restart, or before key reimport (`NonceAlreadyReserved`)
/// - `request_id` was already used (`ConflictDetected`).
pub fn KeyProvider::reserve_nonce(
  self : KeyProvider,
  request_id : String,
  intent_digest : @ct.Digest32,
  alias_name : String,
  expected_epoch : Int64?,
  nonce : FixedArray[Byte],
) -> Result[NonceReservation, @ct.ProtocolErrorCode] {
  if request_id.length() == 0 || nonce.length() != 12 {
    return Err(InvalidEncoding)
  }
  let handle = match self.resolve_handle(alias_name, expected_epoch) {
    Err(code) => return Err(code)
    Ok(h) => h
  }
  if handle.policy.suite != ChaCha20Poly1305 || !handle.policy.allows(Seal) {
    return Err(UnauthorizedOperation)
  }
  let canon_nonce_hex = fixed_to_hex(nonce)
  let rkey = reservation_map_key(handle.physical_key_id, canon_nonce_hex)
  if self.nonce_history.contains(rkey) {
    return Err(NonceAlreadyReserved)
  }
  if self.requests.contains(request_id) {
    return Err(ConflictDetected)
  }
  let nid : @ct.NonceIdentity = {
    key_id: handle.physical_key_id,
    key_epoch: handle.policy.key_epoch,
    nonce_hex: canon_nonce_hex,
  }
  let reservation : NonceReservation = {
    identity: nid,
    request_id,
    intent_digest,
    state: Reserved,
    alias_used: alias_name,
    detail: "",
  }
  let req_rec : ProviderRequestRecord = {
    identity: {
      request_id,
      intent_digest,
      key_id: handle.physical_key_id,
      key_epoch: handle.policy.key_epoch,
    },
    nonce_identity: Some(nid),
    outcome: Pending,
  }
  self.nonce_history.set(rkey, reservation)
  self.requests.set(request_id, req_rec)
  self.journal_epoch = self.journal_epoch + 1L
  Ok(reservation)
}

///|
/// Burn a previously reserved nonce on cancellation so it can NEVER be reused by any later request.
pub fn KeyProvider::mark_reservation_cancelled(
  self : KeyProvider,
  reservation : NonceReservation,
  reason : String,
) -> Result[NonceReservation, @ct.ProtocolErrorCode] {
  let rkey = reservation_map_key(
    reservation.identity.key_id,
    reservation.identity.nonce_hex,
  )
  let cur = match self.nonce_history.get(rkey) {
    None => return Err(StaleKeyHandle)
    Some(r) => r
  }
  if cur.request_id != reservation.request_id {
    return Err(ConflictDetected)
  }
  if cur.state == Committed {
    return Err(ConflictDetected)
  }
  let updated : NonceReservation = { ..cur, state: BurnedOnCancel, detail: reason }
  self.nonce_history.set(rkey, updated)
  match self.requests.get(cur.request_id) {
    Some(req) =>
      self.requests.set(cur.request_id, {
        ..req,
        outcome: Rejected(ConflictDetected),
      })
    None => ()
  }
  self.journal_epoch = self.journal_epoch + 1L
  Ok(updated)
}

///|
/// Burn a previously reserved nonce on mid-encryption worker crash/restart (`SCR-036`, `seal.reserve`).
pub fn KeyProvider::mark_reservation_crashed(
  self : KeyProvider,
  reservation : NonceReservation,
  stage : String,
) -> Result[NonceReservation, @ct.ProtocolErrorCode] {
  let rkey = reservation_map_key(
    reservation.identity.key_id,
    reservation.identity.nonce_hex,
  )
  let cur = match self.nonce_history.get(rkey) {
    None => return Err(StaleKeyHandle)
    Some(r) => r
  }
  if cur.request_id != reservation.request_id {
    return Err(ConflictDetected)
  }
  if cur.state == Committed {
    return Err(ConflictDetected)
  }
  let updated : NonceReservation = { ..cur, state: BurnedOnCrash, detail: stage }
  self.nonce_history.set(rkey, updated)
  match self.requests.get(cur.request_id) {
    Some(req) =>
      self.requests.set(cur.request_id, { ..req, outcome: Unresolved(stage) })
    None => ()
  }
  self.journal_epoch = self.journal_epoch + 1L
  Ok(updated)
}

///|
/// Mark a reserved nonce and its provider request durably committed with `result_digest`.
pub fn KeyProvider::mark_reservation_committed(
  self : KeyProvider,
  reservation : NonceReservation,
  result_digest : @ct.Digest32,
) -> Result[NonceReservation, @ct.ProtocolErrorCode] {
  let rkey = reservation_map_key(
    reservation.identity.key_id,
    reservation.identity.nonce_hex,
  )
  let cur = match self.nonce_history.get(rkey) {
    None => return Err(StaleKeyHandle)
    Some(r) => r
  }
  if cur.request_id != reservation.request_id {
    return Err(ConflictDetected)
  }
  if cur.state != SealingInProgress && cur.state != Reserved {
    return Err(ConflictDetected)
  }
  let updated : NonceReservation = {
    ..cur,
    state: Committed,
    detail: result_digest.to_hex(),
  }
  self.nonce_history.set(rkey, updated)
  match self.requests.get(cur.request_id) {
    Some(req) =>
      self.requests.set(cur.request_id, { ..req, outcome: Resolved(result_digest) })
    None => ()
  }
  self.journal_epoch = self.journal_epoch + 1L
  Ok(updated)
}

///|
/// Canonically sort recipients by `recipient_id` using UTF-8 `lex_compare` and reject duplicates.
pub fn canonicalize_recipients(
  recipients : Array[RecipientSpec],
) -> Result[Array[RecipientSpec], @ct.ProtocolErrorCode] {
  if recipients.is_empty() {
    return Err(InvalidEncoding)
  }
  let out : Array[RecipientSpec] = []
  for r in recipients {
    if r.recipient_id.length() == 0 || r.x25519_public_key.length() != 32 {
      return Err(InvalidEncoding)
    }
    out.push({
      recipient_id: r.recipient_id,
      x25519_public_key: clone_fixed(r.x25519_public_key),
    })
  }
  // Insertion sort using explicit UTF-8 lexicographical order
  for i = 1; i < out.length(); i = i + 1 {
    let key = out[i]
    let mut j = i - 1
    while j >= 0 && lex_compare(out[j].recipient_id, key.recipient_id) > 0 {
      out[j + 1] = out[j]
      j = j - 1
    }
    out[j + 1] = key
  }
  for i = 1; i < out.length(); i = i + 1 {
    if out[i - 1].recipient_id == out[i].recipient_id {
      return Err(ConflictDetected)
    }
  }
  Ok(out)
}

///|
/// Build canonical wrap AAD binding context digest, recipient identity, ephemeral key,
/// recipient key, and exact wrap + payload suites.
pub fn build_recipient_wrap_aad(
  wrap_context_digest : @ct.Digest32,
  recipient_id : String,
  ephemeral_public_key : FixedArray[Byte],
  recipient_public_key : FixedArray[Byte],
) -> Bytes {
  let enc = CanonicalEncoder::new()
  enc.write_string("selune:v0.3.0:recipient-wrap-aad")
  enc.write_u32_be(@ct.CryptoSuite::X25519Wrap.wire_tag())
  enc.write_u32_be(@ct.CryptoSuite::ChaCha20Poly1305.wire_tag())
  enc.write_bytes(wrap_context_digest.to_bytes())
  enc.write_string(recipient_id)
  enc.write_fixed(ephemeral_public_key)
  enc.write_fixed(recipient_public_key)
  enc.to_bytes()
}

///|
/// Derive 32-byte recipient wrap key from X25519 shared secret via HKDF-SHA256.
pub fn derive_recipient_wrap_key(
  shared_secret : FixedArray[Byte],
  wrap_context_digest : @ct.Digest32,
  recipient_id : String,
  ephemeral_public_key : FixedArray[Byte],
  recipient_public_key : FixedArray[Byte],
) -> FixedArray[Byte]? {
  let info = CanonicalEncoder::new()
  info.write_string("selune:v0.3.0:x25519-wrap-cek")
  info.write_string(recipient_id)
  info.write_fixed(ephemeral_public_key)
  info.write_fixed(recipient_public_key)
  match
    hkdf_sha256(
      Bytes::from_array(shared_secret),
      wrap_context_digest.to_bytes(),
      info.to_bytes(),
      32,
    ) {
    None => None
    Some(b) => bytes_to_fixed(b, 32)
  }
}

///|
/// Execute opaque AEAD payload sealing + per-recipient X25519 CEK wrapping using
/// a previously reserved physical `(key_id, nonce)`.
/// Enforces single-execution on the reservation (`Reserved -> SealingInProgress`) so the same
/// physical `(key, nonce)` can NEVER be passed to ChaCha20-Poly1305 twice.
pub fn KeyProvider::seal_and_wrap_reserved(
  self : KeyProvider,
  reservation : NonceReservation,
  aad : Bytes,
  plaintext : Bytes,
  recipients : Array[RecipientSpec],
  wrap_context_digest : @ct.Digest32,
  wrap_seed : FixedArray[Byte],
) -> Result[SealedPayloadResult, @ct.ProtocolErrorCode] {
  if wrap_seed.length() != 32 {
    return Err(InvalidEncoding)
  }
  let rkey = reservation_map_key(
    reservation.identity.key_id,
    reservation.identity.nonce_hex,
  )
  let cur = match self.nonce_history.get(rkey) {
    None => return Err(StaleKeyHandle)
    Some(r) => r
  }
  if cur.request_id != reservation.request_id || cur.state != Reserved {
    return Err(NonceAlreadyReserved)
  }
  let entry = match self.physical_keys.get(cur.identity.key_id) {
    None => return Err(StaleKeyHandle)
    Some(e) => e
  }
  if entry.revoked {
    return Err(RevokedKey)
  }
  let policy = make_key_policy(entry, cur.identity.key_epoch)
  if entry.suite != ChaCha20Poly1305 ||
    !policy.allows(Seal) ||
    !policy.allows(Wrap) {
    return Err(UnauthorizedOperation)
  }
  let raw_key = match entry.secret_bytes {
    None => return Err(StaleKeyHandle)
    Some(k) => k
  }
  let nonce = match hex_to_fixed(cur.identity.nonce_hex, 12) {
    None => return Err(InvalidEncoding)
    Some(n) => n
  }
  let sorted_recipients = match canonicalize_recipients(recipients) {
    Err(code) => return Err(code)
    Ok(rs) => rs
  }

  // Transition state BEFORE invoking AEAD sealing so a second invocation on the
  // same reservation is strictly impossible.
  let in_progress : NonceReservation = { ..cur, state: SealingInProgress }
  self.nonce_history.set(rkey, in_progress)
  self.journal_epoch = self.journal_epoch + 1L

  // RB-21: Derive a fresh, unique 32-byte per-artifact Content Encryption Key (CEK)
  // via HKDF-SHA256 from the provider's long-lived key + unique physical (key_id, epoch, nonce)
  // + request_id + artifact context digest + wrap_seed.
  // The provider's long-lived `raw_key` is NEVER used directly to seal payloads and NEVER wrapped
  // for recipients, so unwrapping CEK_A for Artifact A reveals zero bits of `raw_key` or CEK_B.
  let cek_salt = CanonicalEncoder::new()
  cek_salt.write_fixed(nonce)
  cek_salt.write_bytes(wrap_context_digest.to_bytes())
  cek_salt.write_fixed(wrap_seed)

  let cek_info = CanonicalEncoder::new()
  cek_info.write_string("selune.v030.artifact.cek.v1")
  cek_info.write_string(cur.identity.key_id)
  cek_info.write_i64_be(cur.identity.key_epoch)
  cek_info.write_string(cur.request_id)
  cek_info.write_bytes(wrap_context_digest.to_bytes())
  cek_info.write_fixed(nonce)

  let per_artifact_cek_bytes = match
    hkdf_sha256(
      Bytes::from_array(raw_key),
      cek_salt.to_bytes(),
      cek_info.to_bytes(),
      32,
    ) {
    None => return Err(InvalidEncoding)
    Some(okm) => okm
  }
  let per_artifact_cek = match bytes_to_fixed(per_artifact_cek_bytes, 32) {
    None => return Err(InvalidEncoding)
    Some(k) => k
  }
  // Defense-in-depth: refuse if derived CEK ever matches provider master key.
  if ct_equal_fixed(per_artifact_cek, raw_key) {
    zeroize_fixed(per_artifact_cek)
    return Err(ConflictDetected)
  }

  let (ciphertext, aead_tag) = match
    chacha20_poly1305_seal(per_artifact_cek, nonce, aad, plaintext) {
    None => {
      zeroize_fixed(per_artifact_cek)
      return Err(InvalidEncoding)
    }
    Some(pair) => pair
  }

  let cek_wrap_plaintext = Bytes::from_array(per_artifact_cek)
  let envelopes : Array[RecipientEnvelope] = []
  for r in sorted_recipients {
    let ephem_info = CanonicalEncoder::new()
    ephem_info.write_string("selune:v0.3.0:wrap-ephem-material")
    ephem_info.write_string(cur.request_id)
    ephem_info.write_string(r.recipient_id)
    ephem_info.write_fixed(r.x25519_public_key)
    ephem_info.write_fixed(nonce)
    let ephem_okm = match
      hkdf_sha256(
        Bytes::from_array(wrap_seed),
        wrap_context_digest.to_bytes(),
        ephem_info.to_bytes(),
        44,
      ) {
      None => {
        zeroize_fixed(per_artifact_cek)
        return Err(InvalidEncoding)
      }
      Some(okm) => okm
    }
    let ephem_sk = FixedArray::make(32, b'\x00')
    let wrap_nonce = FixedArray::make(12, b'\x00')
    for i = 0; i < 32; i = i + 1 {
      ephem_sk[i] = ephem_okm[i]
    }
    for i = 0; i < 12; i = i + 1 {
      wrap_nonce[i] = ephem_okm[32 + i]
    }
    let ephem_pk = match x25519_public_key(ephem_sk) {
      None => {
        zeroize_fixed(ephem_sk)
        zeroize_fixed(per_artifact_cek)
        return Err(InvalidEncoding)
      }
      Some(pk) => pk
    }
    let shared = match x25519_scalarmult(ephem_sk, r.x25519_public_key) {
      None => {
        zeroize_fixed(ephem_sk)
        zeroize_fixed(per_artifact_cek)
        return Err(InvalidEncoding)
      }
      Some(s) => s
    }
    zeroize_fixed(ephem_sk)
    let wrap_key = match
      derive_recipient_wrap_key(
        shared,
        wrap_context_digest,
        r.recipient_id,
        ephem_pk,
        r.x25519_public_key,
      ) {
      None => {
        zeroize_fixed(shared)
        zeroize_fixed(per_artifact_cek)
        return Err(InvalidEncoding)
      }
      Some(wk) => wk
    }
    zeroize_fixed(shared)
    let wrap_aad = build_recipient_wrap_aad(
      wrap_context_digest,
      r.recipient_id,
      ephem_pk,
      r.x25519_public_key,
    )
    let (wrapped_ct, wrapped_tag) = match
      chacha20_poly1305_seal(wrap_key, wrap_nonce, wrap_aad, cek_wrap_plaintext) {
      None => {
        zeroize_fixed(wrap_key)
        zeroize_fixed(per_artifact_cek)
        return Err(InvalidEncoding)
      }
      Some(pair) => pair
    }
    zeroize_fixed(wrap_key)
    envelopes.push({
      recipient_id: r.recipient_id,
      wrap_suite: X25519Wrap,
      ephemeral_public_key: ephem_pk,
      wrap_nonce,
      wrapped_cek_ciphertext: wrapped_ct,
      wrapped_cek_tag: wrapped_tag,
    })
  }
  zeroize_fixed(per_artifact_cek)

  Ok({
    reservation: in_progress,
    nonce,
    ciphertext,
    aead_tag,
    envelopes,
  })
}

///|
/// Sign a canonical release transcript using an opaque `Ed25519Pure` signing key in the provider.
pub fn KeyProvider::sign_release_transcript(
  self : KeyProvider,
  signer_alias : String,
  expected_epoch : Int64?,
  transcript : Bytes,
) -> Result[ReleaseSignatureResult, @ct.ProtocolErrorCode] {
  let handle = match self.resolve_handle(signer_alias, expected_epoch) {
    Err(code) => return Err(code)
    Ok(h) => h
  }
  if handle.policy.suite != Ed25519Pure || !handle.policy.allows(Sign) {
    return Err(UnauthorizedOperation)
  }
  let entry = match self.physical_keys.get(handle.physical_key_id) {
    None => return Err(StaleKeyHandle)
    Some(e) => e
  }
  let seed = match entry.secret_bytes {
    None => return Err(StaleKeyHandle)
    Some(s) => s
  }
  let pub_key = match entry.public_key_bytes {
    None => return Err(StaleKeyHandle)
    Some(pk) => clone_fixed(pk)
  }
  let sig = match ed25519_sign(seed, transcript) {
    None => return Err(InvalidEncoding)
    Some(s) => s
  }
  Ok({
    signer_key_id: handle.physical_key_id,
    signer_key_epoch: handle.policy.key_epoch,
    signer_public_key: pub_key,
    signature: sig,
  })
}

// ============================================================================
// Durable Journal Serialization & Restart Recovery (zero secret leakage)
// ============================================================================

///|
fn sort_strings_lex(xs : Array[String]) -> Unit {
  for i = 1; i < xs.length(); i = i + 1 {
    let key = xs[i]
    let mut j = i - 1
    while j >= 0 && lex_compare(xs[j], key) > 0 {
      xs[j + 1] = xs[j]
      j = j - 1
    }
    xs[j + 1] = key
  }
}

///|
/// Serialize durable provider metadata, physical key revocation status, nonce reservation
/// history, and durable request records into a canonical checksummed binary journal.
/// Intentionally excludes raw secret key bytes so restart + key reimport can be verified cleanly.
pub fn KeyProvider::export_durable_journal(self : KeyProvider) -> Bytes {
  let enc = CanonicalEncoder::new()
  enc.buf.push(JOURNAL_MAGIC_0)
  enc.buf.push(JOURNAL_MAGIC_1)
  enc.buf.push(JOURNAL_MAGIC_2)
  enc.buf.push(JOURNAL_MAGIC_3)
  enc.write_u32_be(JOURNAL_VERSION)
  enc.write_string(self.provider_id)
  enc.write_i64_be(self.journal_epoch)

  // 1. Physical key metadata (no secrets)
  let pk_ids : Array[String] = []
  self.physical_keys.each(fn(k, _v) { pk_ids.push(k) })
  sort_strings_lex(pk_ids)
  enc.write_u32_be(pk_ids.length())
  for k in pk_ids {
    let e = self.physical_keys.get(k).unwrap()
    enc.write_string(e.physical_key_id)
    enc.write_u32_be(e.suite.wire_tag())
    enc.write_i64_be(e.current_epoch)
    enc.write_u32_be(if e.revoked { 1 } else { 0 })
    enc.write_u32_be(if e.exportable { 1 } else { 0 })
  }

  // 2. Nonce reservation history (append-only, survives restart + reimport)
  let rkeys : Array[String] = []
  self.nonce_history.each(fn(k, _v) { rkeys.push(k) })
  sort_strings_lex(rkeys)
  enc.write_u32_be(rkeys.length())
  for rk in rkeys {
    let r = self.nonce_history.get(rk).unwrap()
    enc.write_string(r.identity.key_id)
    enc.write_i64_be(r.identity.key_epoch)
    enc.write_string(r.identity.nonce_hex)
    enc.write_string(r.request_id)
    enc.write_bytes(r.intent_digest.to_bytes())
    enc.write_u32_be(r.state.wire_tag())
    enc.write_string(r.alias_used)
    enc.write_string(r.detail)
  }

  // 3. Durable request outcomes
  let req_ids : Array[String] = []
  self.requests.each(fn(k, _v) { req_ids.push(k) })
  sort_strings_lex(req_ids)
  enc.write_u32_be(req_ids.length())
  for rid in req_ids {
    let rec = self.requests.get(rid).unwrap()
    enc.write_string(rec.identity.request_id)
    enc.write_bytes(rec.identity.intent_digest.to_bytes())
    enc.write_string(rec.identity.key_id)
    enc.write_i64_be(rec.identity.key_epoch)
    match rec.nonce_identity {
      None => enc.write_u32_be(0)
      Some(nid) => {
        enc.write_u32_be(1)
        enc.write_string(nid.nonce_hex)
      }
    }
    match rec.outcome {
      Pending => enc.write_u32_be(1)
      Resolved(d) => {
        enc.write_u32_be(2)
        enc.write_bytes(d.to_bytes())
      }
      Rejected(code) => {
        enc.write_u32_be(3)
        enc.write_u32_be(code.code())
      }
      Unresolved(msg) => {
        enc.write_u32_be(4)
        enc.write_string(msg)
      }
    }
  }

  let body = enc.to_bytes()
  let mac = sha256_raw(body)
  let out = FixedArray::make(body.length() + 32, b'\x00')
  for i = 0; i < body.length(); i = i + 1 {
    out[i] = body[i]
  }
  for i = 0; i < 32; i = i + 1 {
    out[body.length() + i] = mac[i]
  }
  Bytes::from_array(out)
}

///|
priv struct BinaryReader {
  data : Bytes
  end : Int
  mut pos : Int
}

///|
fn BinaryReader::read_u32_be(self : BinaryReader) -> Int? {
  if self.pos + 4 > self.end {
    return None
  }
  let v = (self.data[self.pos].to_uint() << 24) |
    (self.data[self.pos + 1].to_uint() << 16) |
    (self.data[self.pos + 2].to_uint() << 8) |
    self.data[self.pos + 3].to_uint()
  self.pos = self.pos + 4
  Some(v.reinterpret_as_int())
}

///|
fn BinaryReader::read_i64_be(self : BinaryReader) -> Int64? {
  if self.pos + 8 > self.end {
    return None
  }
  let mut u = 0UL
  for i = 0; i < 8; i = i + 1 {
    u = (u << 8) | self.data[self.pos + i].to_uint64()
  }
  self.pos = self.pos + 8
  Some(u.reinterpret_as_int64())
}

///|
fn BinaryReader::read_bytes(self : BinaryReader) -> Bytes? {
  let len = match self.read_u32_be() {
    None => return None
    Some(n) => n
  }
  if len < 0 || self.pos + len > self.end {
    return None
  }
  let out = FixedArray::make(len, b'\x00')
  for i = 0; i < len; i = i + 1 {
    out[i] = self.data[self.pos + i]
  }
  self.pos = self.pos + len
  Some(Bytes::from_array(out))
}

///|
fn BinaryReader::read_string(self : BinaryReader) -> String? {
  match self.read_bytes() {
    None => None
    Some(b) => {
      let decoded : String? = Some(@utf8.decode(b)) catch { _ => None }
      decoded
    }
  }
}

///|
fn error_code_from_int(c : Int) -> @ct.ProtocolErrorCode? {
  match c {
    0 => Some(Ok)
    1001 => Some(InvalidEncoding)
    1002 => Some(TrailingBytes)
    1003 => Some(NonMinimalLength)
    1004 => Some(InvalidFieldOrder)
    1005 => Some(DepthLimitExceeded)
    1006 => Some(SizeLimitExceeded)
    2001 => Some(UnauthorizedOperation)
    2002 => Some(ExportForbidden)
    2003 => Some(StaleKeyHandle)
    2004 => Some(RevokedKey)
    2005 => Some(NonceAlreadyReserved)
    2006 => Some(UnresolvedProviderOutcome)
    3001 => Some(OutOfGas)
    3002 => Some(MemoryLimitExceeded)
    3003 => Some(StackLimitExceeded)
    3004 => Some(HostCallLimitExceeded)
    3005 => Some(OutputLimitExceeded)
    3006 => Some(ForbiddenCapability)
    4001 => Some(StaleParent)
    4002 => Some(StaleTicket)
    4003 => Some(InvalidProof)
    5001 => Some(BoundaryMismatch)
    5002 => Some(ConflictDetected)
    _ => None
  }
}

///|
/// Cold-restore a `KeyProvider` from its serialized durable journal.
/// Any in-flight (`Reserved` or `SealingInProgress`) reservations from before the crash
/// are conservatively transitioned to `BurnedOnCrash("provider_restart")` and their
/// requests to `Unresolved("provider_restart")` so no interrupted nonce can ever be reused.
/// Volatile secret key material must be reimported after cold restart; the restored
/// reservation history and revocation flags remain strictly bound to `physical_key_id`.
pub fn KeyProvider::restore_from_durable_journal(
  journal : Bytes,
) -> Result[KeyProvider, @ct.ProtocolErrorCode] {
  if journal.length() < 40 {
    return Err(InvalidEncoding)
  }
  let body_len = journal.length() - 32
  let body_arr = FixedArray::make(body_len, b'\x00')
  for i = 0; i < body_len; i = i + 1 {
    body_arr[i] = journal[i]
  }
  let stored_mac = FixedArray::make(32, b'\x00')
  for i = 0; i < 32; i = i + 1 {
    stored_mac[i] = journal[body_len + i]
  }
  let expected_mac = sha256_raw(Bytes::from_array(body_arr))
  if !ct_equal_fixed(expected_mac, stored_mac) {
    return Err(InvalidProof)
  }
  if journal[0] != JOURNAL_MAGIC_0 ||
    journal[1] != JOURNAL_MAGIC_1 ||
    journal[2] != JOURNAL_MAGIC_2 ||
    journal[3] != JOURNAL_MAGIC_3 {
    return Err(InvalidEncoding)
  }
  let rd : BinaryReader = { data: journal, end: body_len, pos: 4 }
  let version = match rd.read_u32_be() {
    Some(v) => v
    None => return Err(InvalidEncoding)
  }
  if version != JOURNAL_VERSION {
    return Err(InvalidEncoding)
  }
  let provider_id = match rd.read_string() {
    Some(s) => s
    None => return Err(InvalidEncoding)
  }
  let journal_epoch = match rd.read_i64_be() {
    Some(e) => e
    None => return Err(InvalidEncoding)
  }
  let p = KeyProvider::new(provider_id)
  p.journal_epoch = journal_epoch + 1L

  let pk_count = match rd.read_u32_be() {
    Some(n) => if n < 0 { return Err(InvalidEncoding) } else { n }
    None => return Err(InvalidEncoding)
  }
  for _i = 0; _i < pk_count; _i = _i + 1 {
    let pid = match rd.read_string() {
      Some(s) => s
      None => return Err(InvalidEncoding)
    }
    let suite_tag = match rd.read_u32_be() {
      Some(t) => t
      None => return Err(InvalidEncoding)
    }
    let suite = match @ct.CryptoSuite::from_wire_tag(suite_tag) {
      Some(s) => s
      None => return Err(InvalidEncoding)
    }
    let cur_ep = match rd.read_i64_be() {
      Some(e) => e
      None => return Err(InvalidEncoding)
    }
    let rev_flag = match rd.read_u32_be() {
      Some(f) => f
      None => return Err(InvalidEncoding)
    }
    let exp_flag = match rd.read_u32_be() {
      Some(f) => f
      None => return Err(InvalidEncoding)
    }
    if (rev_flag != 0 && rev_flag != 1) || (exp_flag != 0 && exp_flag != 1) {
      return Err(InvalidEncoding)
    }
    p.physical_keys.set(pid, {
      physical_key_id: pid,
      suite,
      current_epoch: cur_ep,
      exportable: exp_flag == 1,
      revoked: rev_flag == 1,
      allowed_ops: [],
      secret_bytes: None,
      public_key_bytes: None,
    })
  }

  let res_count = match rd.read_u32_be() {
    Some(n) => if n < 0 { return Err(InvalidEncoding) } else { n }
    None => return Err(InvalidEncoding)
  }
  for _i = 0; _i < res_count; _i = _i + 1 {
    let kid = match rd.read_string() {
      Some(s) => s
      None => return Err(InvalidEncoding)
    }
    let kep = match rd.read_i64_be() {
      Some(e) => e
      None => return Err(InvalidEncoding)
    }
    let nhex = match rd.read_string() {
      Some(s) => s
      None => return Err(InvalidEncoding)
    }
    let req_id = match rd.read_string() {
      Some(s) => s
      None => return Err(InvalidEncoding)
    }
    let intent_b = match rd.read_bytes() {
      Some(b) => b
      None => return Err(InvalidEncoding)
    }
    let intent = match @ct.Digest32::from_bytes(intent_b) {
      Some(d) => d
      None => return Err(InvalidEncoding)
    }
    let state_tag = match rd.read_u32_be() {
      Some(t) => t
      None => return Err(InvalidEncoding)
    }
    let raw_state = match ReservationState::from_wire_tag(state_tag) {
      Some(s) => s
      None => return Err(InvalidEncoding)
    }
    let alias_used = match rd.read_string() {
      Some(s) => s
      None => return Err(InvalidEncoding)
    }
    let raw_detail = match rd.read_string() {
      Some(s) => s
      None => return Err(InvalidEncoding)
    }
    // Any in-flight reservation across a restart is conservatively burned.
    let (state, detail) = match raw_state {
      Reserved | SealingInProgress => (BurnedOnCrash, "provider_restart")
      _ => (raw_state, raw_detail)
    }
    let nid : @ct.NonceIdentity = {
      key_id: kid,
      key_epoch: kep,
      nonce_hex: nhex,
    }
    p.nonce_history.set(reservation_map_key(kid, nhex), {
      identity: nid,
      request_id: req_id,
      intent_digest: intent,
      state,
      alias_used,
      detail,
    })
  }

  let req_count = match rd.read_u32_be() {
    Some(n) => if n < 0 { return Err(InvalidEncoding) } else { n }
    None => return Err(InvalidEncoding)
  }
  for _i = 0; _i < req_count; _i = _i + 1 {
    let rid = match rd.read_string() {
      Some(s) => s
      None => return Err(InvalidEncoding)
    }
    let intent_b = match rd.read_bytes() {
      Some(b) => b
      None => return Err(InvalidEncoding)
    }
    let intent = match @ct.Digest32::from_bytes(intent_b) {
      Some(d) => d
      None => return Err(InvalidEncoding)
    }
    let kid = match rd.read_string() {
      Some(s) => s
      None => return Err(InvalidEncoding)
    }
    let kep = match rd.read_i64_be() {
      Some(e) => e
      None => return Err(InvalidEncoding)
    }
    let has_nid = match rd.read_u32_be() {
      Some(v) => v
      None => return Err(InvalidEncoding)
    }
    let nid_opt : @ct.NonceIdentity? = if has_nid == 0 {
      None
    } else if has_nid == 1 {
      match rd.read_string() {
        Some(nhex) => Some({ key_id: kid, key_epoch: kep, nonce_hex: nhex })
        None => return Err(InvalidEncoding)
      }
    } else {
      return Err(InvalidEncoding)
    }
    let out_tag = match rd.read_u32_be() {
      Some(t) => t
      None => return Err(InvalidEncoding)
    }
    let outcome : @ct.ProviderOutcome = match out_tag {
      1 => Unresolved("provider_restart")
      2 =>
        match rd.read_bytes() {
          Some(db) =>
            match @ct.Digest32::from_bytes(db) {
              Some(d) => Resolved(d)
              None => return Err(InvalidEncoding)
            }
          None => return Err(InvalidEncoding)
        }
      3 =>
        match rd.read_u32_be() {
          Some(c) =>
            match error_code_from_int(c) {
              Some(ec) => Rejected(ec)
              None => return Err(InvalidEncoding)
            }
          None => return Err(InvalidEncoding)
        }
      4 =>
        match rd.read_string() {
          Some(msg) => Unresolved(msg)
          None => return Err(InvalidEncoding)
        }
      _ => return Err(InvalidEncoding)
    }
    p.requests.set(rid, {
      identity: {
        request_id: rid,
        intent_digest: intent,
        key_id: kid,
        key_epoch: kep,
      },
      nonce_identity: nid_opt,
      outcome,
    })
  }

  if rd.pos != body_len {
    return Err(TrailingBytes)
  }
  Ok(p)
}

///|
/// Simulate a warm provider/worker restart where the vault/HSM keeps its loaded keys & aliases,
/// while the durable journal reloads and burns any in-flight uncommitted reservations.
pub fn KeyProvider::simulate_warm_restart(
  self : KeyProvider,
) -> Result[KeyProvider, @ct.ProtocolErrorCode] {
  let journal = self.export_durable_journal()
  let restored = match KeyProvider::restore_from_durable_journal(journal) {
    Err(code) => return Err(code)
    Ok(p) => p
  }
  self.physical_keys.each(fn(pid, old_e) {
    match restored.physical_keys.get(pid) {
      Some(new_e) => {
        new_e.allowed_ops = clone_ops(old_e.allowed_ops)
        new_e.secret_bytes = match old_e.secret_bytes {
          None => None
          Some(s) => Some(clone_fixed(s))
        }
        new_e.public_key_bytes = match old_e.public_key_bytes {
          None => None
          Some(pk) => Some(clone_fixed(pk))
        }
      }
      None => ()
    }
  })
  self.aliases.each(fn(aname, ab) {
    restored.aliases.set(aname, {
      alias_name: ab.alias_name,
      physical_key_id: ab.physical_key_id,
      bound_epoch: ab.bound_epoch,
      active: ab.active,
    })
  })
  Ok(restored)
}
