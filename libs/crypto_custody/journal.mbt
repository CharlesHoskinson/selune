// Durable Keyed Hash-Chained Post-Dispatch RequestIdentity Journal,
// Rollback-Resistant DurableAnchor, Mandatory DurableJournalSink Trait,
// and Canonical Nonce Ledger.
// Covers SCR-015, SCR-022, SCR-035, and Round-2 RB-17 remediation.

///|
/// Cryptographic durability anchor persisted by a `DurableJournalSink` (`RB-17`).
/// Binds lineage identity, monotonic high-water sequence, and exact SHA-256 digest
/// of the last persisted authenticated snapshot to defeat rollback and fork attacks.
#derive(Eq, Debug)
pub(all) struct DurableAnchor {
  lineage_id : String
  high_water_seq : UInt64
  last_snapshot_digest : @crypto_types.Digest32
}

///|
/// Mandatory durable storage sink invoked fail-closed on every custody journal
/// transition (immediately after `record_pending` BEFORE executing any secret
/// operation, and again after recording the outcome) (`RB-17`, `SCR-015`, `SCR-035`).
///
/// The provider calls `read_anchor()` immediately after every `persist_snapshot()`
/// to verify read-back persistence and reject no-op or lying sinks.
#warnings("-result_error_return")
pub trait DurableJournalSink {
  persist_snapshot(Self, Bytes, UInt64) -> Result[Unit, CustodyError]
  high_water_sequence(Self) -> UInt64
  latest_snapshot(Self) -> Bytes?
  read_anchor(Self) -> Result[DurableAnchor?, CustodyError] = _
  is_persistent_storage(Self) -> Bool = _
}

///|
impl DurableJournalSink with is_persistent_storage(_self) {
  false
}

///|
#warnings("-result_error_return")
impl DurableJournalSink with read_anchor(self) {
  match self.latest_snapshot() {
    Some(bytes) =>
      match extract_anchor_from_snapshot_bytes(bytes) {
        Some(anchor) =>
          if anchor.high_water_seq == self.high_water_sequence() {
            Ok(Some(anchor))
          } else {
            Err(
              CustodyError::sink_failure(
                "sink_high_water_mismatch_with_snapshot",
              ),
            )
          }
        None =>
          Err(CustodyError::sink_failure("sink_stored_snapshot_malformed"))
      }
    None =>
      if self.high_water_sequence() > 0UL {
        Err(
          CustodyError::sink_failure(
            "sink_anchor_missing_with_nonzero_high_water",
          ),
        )
      } else {
        Ok(None)
      }
  }
}

///|
/// Reference portable in-memory `DurableJournalSink` enforcing lineage continuity
/// and strictly monotonic high-water sequence numbers for deterministic multi-target
/// testing and simulation. Native production hosts use `FileJournalSink` (POSIX fsync).
pub struct MemoryJournalSink {
  priv mut anchor : DurableAnchor?
  priv mut latest : Bytes?
  priv mut persist_calls : Int
}

///|
pub fn MemoryJournalSink::new() -> MemoryJournalSink {
  { anchor: None, latest: None, persist_calls: 0 }
}

///|
pub fn MemoryJournalSink::persist_count(self : MemoryJournalSink) -> Int {
  self.persist_calls
}

///|
#warnings("-result_error_return")
pub fn MemoryJournalSink::read_anchor(
  self : MemoryJournalSink,
) -> Result[DurableAnchor?, CustodyError] {
  Ok(self.anchor)
}

///|
pub fn MemoryJournalSink::high_water_sequence(
  self : MemoryJournalSink,
) -> UInt64 {
  match self.anchor {
    Some(a) => a.high_water_seq
    None => 0UL
  }
}

///|
pub fn MemoryJournalSink::latest_snapshot(self : MemoryJournalSink) -> Bytes? {
  self.latest
}

///|
pub fn MemoryJournalSink::is_persistent_storage(
  self : MemoryJournalSink,
) -> Bool {
  let _ = self.persist_calls
  false
}

///|
#warnings("-result_error_return")
pub impl DurableJournalSink for MemoryJournalSink with persist_snapshot(
  self,
  snapshot_bytes,
  sequence,
) {
  if snapshot_bytes.length() == 0 {
    return Err(
      CustodyRejected(
        code=@crypto_types.InvalidEncoding,
        key_id="",
        request_id="",
        reason="empty_snapshot_bytes_rejected",
      ),
    )
  }
  let candidate = match extract_anchor_from_snapshot_bytes(snapshot_bytes) {
    Some(a) => a
    None =>
      return Err(
        CustodyRejected(
          code=@crypto_types.InvalidEncoding,
          key_id="",
          request_id="",
          reason="unframed_snapshot_rejected_by_memory_sink",
        ),
      )
  }
  if candidate.high_water_seq != sequence {
    return Err(
      CustodyRejected(
        code=@crypto_types.BoundaryMismatch,
        key_id="",
        request_id="",
        reason="snapshot_header_seq_mismatch",
      ),
    )
  }
  match self.anchor {
    Some(cur) => {
      if candidate.lineage_id != cur.lineage_id {
        return Err(
          CustodyRejected(
            code=@crypto_types.ConflictDetected,
            key_id="",
            request_id="",
            reason="sink_lineage_mismatch",
          ),
        )
      }
      if sequence < cur.high_water_seq {
        return Err(
          CustodyError::rollback_rejected("sink_sequence_rollback_rejected"),
        )
      }
    }
    None => ()
  }
  self.anchor = Some(candidate)
  self.latest = Some(snapshot_bytes)
  self.persist_calls = self.persist_calls + 1
  Ok(())
}

///|
pub impl DurableJournalSink for MemoryJournalSink with high_water_sequence(self) {
  MemoryJournalSink::high_water_sequence(self)
}

///|
pub impl DurableJournalSink for MemoryJournalSink with latest_snapshot(self) {
  MemoryJournalSink::latest_snapshot(self)
}

///|
#warnings("-result_error_return")
pub impl DurableJournalSink for MemoryJournalSink with read_anchor(self) {
  MemoryJournalSink::read_anchor(self)
}

///|
pub impl DurableJournalSink for MemoryJournalSink with is_persistent_storage(
  self,
) {
  MemoryJournalSink::is_persistent_storage(self)
}

///|
#derive(Eq, Debug)
pub(all) struct JournalRecord {
  identity : @crypto_types.RequestIdentity
  op : @crypto_types.KeyOperation
  nonce : @crypto_types.NonceIdentity?
  physical_key_hex : String
  outcome : @crypto_types.ProviderOutcome
  holder_epoch : Int64
  provider_id : String
  dispatched : Bool
}

///|
#derive(Eq, Debug)
pub(all) struct ReservedNonceRecord {
  key_id : String
  physical_key_hex : String
  key_epoch : Int64
  nonce_hex : String
  request_id : String
}

///|
#derive(Eq, Debug)
pub(all) struct PersistedKeyMeta {
  key_id : String
  physical_key_hex : String
  current_epoch : Int64
  revoked : Bool
}

///|
priv struct ChainAnchorRecord {
  seq : UInt64
  snapshot_digest_hex : String
}

///|
#derive(Eq, Debug)
pub(all) enum ReconciliationDecision {
  ConfirmResolved(@crypto_types.Digest32)
  ConfirmAborted(@crypto_types.ProtocolErrorCode)
}

///|
#derive(Eq, Debug)
pub(all) struct ReconciliationAuthority {
  operator_id : String
  fresh_recall_epoch : Int64
  reason : String
}

///|
let g_lineage_counter : Ref[UInt64] = { val: 1UL }

///|
fn generate_lineage_id(
  provider_id : String,
  signer_instance_id : String,
  auth_seed : Bytes?,
) -> String {
  let ctr = g_lineage_counter.val
  g_lineage_counter.val = ctr + 1UL
  let entropy = platform_entropy_32(ctr)
  let seed_bytes = match auth_seed {
    Some(s) => s
    None => b""
  }
  let input = concat_chunks([
    @utf8.encode("selune:custody:lineage:v3:"),
    encode_i64_be(ctr.reinterpret_as_int64()),
    length_prefixed(@utf8.encode(provider_id)),
    length_prefixed(@utf8.encode(signer_instance_id)),
    length_prefixed(entropy),
    length_prefixed(seed_bytes),
  ])
  sha256_digest32(input).to_hex()
}

///|
fn derive_standalone_journal_auth_key(
  auth_seed : Bytes,
) -> FixedArray[Byte] raise CustodyError {
  validate_32byte_nonzero_seed(auth_seed, "")
  let key_mat = bytes_to_fixed(auth_seed)
  let derived = hmac_sha256_internal(
    key_mat,
    @utf8.encode("selune:custody:standalone-journal-key:v3"),
  )
  zeroize_fixed(key_mat)
  derived
}

///|
/// Durable zero-secret, lineage-bound, keyed hash-chained journal (`RB-17`).
pub struct CustodyJournal {
  priv lineage_id : String
  priv auth_key : FixedArray[Byte]
  priv entries : Array[JournalRecord]
  priv reserved_nonces : Array[ReservedNonceRecord]
  priv key_meta : Array[PersistedKeyMeta]
  priv chain_history : Array[ChainAnchorRecord]
  priv mut prev_snapshot_digest : @crypto_types.Digest32
  priv mut last_persisted_snapshot : Bytes?
  priv mut journal_seq : UInt64
}

///|
fn CustodyJournal::new_authenticated(
  lineage_id : String,
  auth_key : FixedArray[Byte],
) -> CustodyJournal {
  let key_copy : FixedArray[Byte] = FixedArray::make(auth_key.length(), b'\x00')
  for i = 0; i < auth_key.length(); i = i + 1 {
    key_copy[i] = auth_key[i]
  }
  {
    lineage_id,
    auth_key: key_copy,
    entries: [],
    reserved_nonces: [],
    key_meta: [],
    chain_history: [],
    prev_snapshot_digest: @crypto_types.Digest32::zero(),
    last_persisted_snapshot: None,
    journal_seq: 0UL,
  }
}

///|
/// Creates a standalone keyed `CustodyJournal` bound to a caller-supplied 32-byte
/// non-zero secret `auth_seed` (`RB-17`, zero public-constant MAC keys).
pub fn CustodyJournal::new_with_seed(
  auth_seed : Bytes,
) -> CustodyJournal raise CustodyError {
  let auth_key = derive_standalone_journal_auth_key(auth_seed)
  let j = CustodyJournal::new_authenticated(
    generate_lineage_id("standalone", "standalone", Some(auth_seed)),
    auth_key,
  )
  zeroize_fixed(auth_key)
  j
}

///|
pub fn CustodyJournal::lineage_id(self : CustodyJournal) -> String {
  self.lineage_id
}

///|
pub fn CustodyJournal::seq(self : CustodyJournal) -> Int64 {
  self.journal_seq.reinterpret_as_int64()
}

///|
pub fn CustodyJournal::sequence_u64(self : CustodyJournal) -> UInt64 {
  self.journal_seq
}

///|
pub fn CustodyJournal::entry_count(self : CustodyJournal) -> Int {
  self.entries.length()
}

///|
pub fn CustodyJournal::reserved_nonce_count(self : CustodyJournal) -> Int {
  self.reserved_nonces.length()
}

///|
pub fn CustodyJournal::entries(self : CustodyJournal) -> Array[JournalRecord] {
  self.entries.copy()
}

///|
fn CustodyJournal::invalidate_cached_snapshot(self : CustodyJournal) -> Unit {
  self.last_persisted_snapshot = None
}

///|
fn CustodyJournal::commit_persisted_snapshot(
  self : CustodyJournal,
  bytes : Bytes,
  digest : @crypto_types.Digest32,
) -> Unit {
  let hex = digest.to_hex()
  let mut already_recorded = false
  for rec in self.chain_history {
    if rec.seq == self.journal_seq && rec.snapshot_digest_hex == hex {
      already_recorded = true
      break
    }
  }
  if !already_recorded {
    self.chain_history.push({ seq: self.journal_seq, snapshot_digest_hex: hex })
  }
  self.prev_snapshot_digest = digest
  self.last_persisted_snapshot = Some(bytes)
}

///|
fn CustodyJournal::chain_contains(
  self : CustodyJournal,
  seq : UInt64,
  digest : @crypto_types.Digest32,
) -> Bool {
  let target_hex = digest.to_hex()
  for rec in self.chain_history {
    if rec.seq == seq && rec.snapshot_digest_hex == target_hex {
      return true
    }
  }
  false
}

///|
fn CustodyJournal::clone_state(self : CustodyJournal) -> CustodyJournal {
  let key_copy : FixedArray[Byte] = FixedArray::make(
    self.auth_key.length(),
    b'\x00',
  )
  for i = 0; i < self.auth_key.length(); i = i + 1 {
    key_copy[i] = self.auth_key[i]
  }
  {
    lineage_id: self.lineage_id,
    auth_key: key_copy,
    entries: self.entries.copy(),
    reserved_nonces: self.reserved_nonces.copy(),
    key_meta: self.key_meta.copy(),
    chain_history: self.chain_history.copy(),
    prev_snapshot_digest: self.prev_snapshot_digest,
    last_persisted_snapshot: self.last_persisted_snapshot,
    journal_seq: self.journal_seq,
  }
}

///|
fn CustodyJournal::restore_state(
  self : CustodyJournal,
  saved : CustodyJournal,
) -> Unit {
  self.entries.clear()
  for e in saved.entries {
    self.entries.push(e)
  }
  self.reserved_nonces.clear()
  for n in saved.reserved_nonces {
    self.reserved_nonces.push(n)
  }
  self.key_meta.clear()
  for m in saved.key_meta {
    self.key_meta.push(m)
  }
  self.chain_history.clear()
  for c in saved.chain_history {
    self.chain_history.push(c)
  }
  self.prev_snapshot_digest = saved.prev_snapshot_digest
  self.last_persisted_snapshot = saved.last_persisted_snapshot
  self.journal_seq = saved.journal_seq
}

///|
pub fn CustodyJournal::lookup_request(
  self : CustodyJournal,
  request_id : String,
) -> JournalRecord? {
  for entry in self.entries {
    if entry.identity.request_id == request_id {
      return Some(entry)
    }
  }
  None
}

///|
pub fn CustodyJournal::lookup_key_meta(
  self : CustodyJournal,
  key_id : String,
) -> PersistedKeyMeta? {
  for meta in self.key_meta {
    if meta.key_id == key_id {
      return Some(meta)
    }
  }
  None
}

///|
/// Return a defensive copy of all persisted key metadata records (`SOL-02`).
pub fn CustodyJournal::key_metas(
  self : CustodyJournal,
) -> Array[PersistedKeyMeta] {
  let out : Array[PersistedKeyMeta] = []
  for meta in self.key_meta {
    out.push(meta)
  }
  out
}

///|
/// Return a defensive copy of all durably reserved nonce records (`SOL-02`).
pub fn CustodyJournal::reserved_nonces(
  self : CustodyJournal,
) -> Array[ReservedNonceRecord] {
  let out : Array[ReservedNonceRecord] = []
  for nr in self.reserved_nonces {
    out.push(nr)
  }
  out
}

///|
/// Capture an in-memory rollback checkpoint before attempting a durable sink flush.
pub fn CustodyJournal::clone_snapshot(self : CustodyJournal) -> CustodyJournal {
  self.clone_state()
}

///|
/// Roll back in-memory journal state to a previously captured checkpoint on sink failure.
pub fn CustodyJournal::restore_snapshot(
  self : CustodyJournal,
  saved : CustodyJournal,
) -> Unit {
  self.restore_state(saved)
}

///|
/// Persist the current journal state to `sink` fail-closed and verify read-back anchor continuity.
pub fn CustodyJournal::flush_to_sink(
  self : CustodyJournal,
  sink : &DurableJournalSink,
  key_id? : String = "",
  request_id? : String = "",
) -> Unit raise CustodyError {
  let bytes = @utf8.encode(self.build_next_snapshot_text())
  let seq = self.sequence_u64()
  let digest = sha256_digest32(bytes)
  match sink.persist_snapshot(bytes, seq) {
    Ok(_) => ()
    Err(err) => raise err
  }
  let expected_anchor : DurableAnchor = {
    lineage_id: self.lineage_id(),
    high_water_seq: seq,
    last_snapshot_digest: digest,
  }
  match sink.read_anchor() {
    Ok(Some(actual)) if actual == expected_anchor => ()
    Ok(_) =>
      raise CustodyRejected(
        code=@crypto_types.UnresolvedProviderOutcome,
        key_id~,
        request_id~,
        reason="sink_readback_anchor_mismatch",
      )
    Err(err) => raise err
  }
  self.commit_persisted_snapshot(bytes, digest)
}

///|
/// Recover and authenticate a durable journal from `sink`, promoting any crash-interrupted
/// `Pending` entries to `Unresolved` and flushing the promoted state back to `sink` fail-closed.
pub fn CustodyJournal::restore_from_sink(
  sink : &DurableJournalSink,
  auth_seed : Bytes,
) -> CustodyJournal raise CustodyError {
  let anchor = match sink.read_anchor() {
    Ok(a) => a
    Err(err) => raise err
  }
  let raw = match sink.latest_snapshot() {
    Some(b) => b
    None =>
      match anchor {
        Some(_) =>
          raise CustodyError::rollback_rejected(
            "missing_snapshot_for_existing_anchor",
          )
        None =>
          raise CustodyRejected(
            code=@crypto_types.InvalidEncoding,
            key_id="",
            request_id="",
            reason="no_journal_snapshot_in_sink",
          )
      }
  }
  let auth_key = derive_standalone_journal_auth_key(auth_seed)
  let res : Result[CustodyJournal, CustodyError] = try {
    Ok(
      CustodyJournal::import_framed_bytes_authenticated(
        raw,
        auth_key,
        expected_anchor=anchor,
        min_high_water_seq=sink.high_water_sequence(),
      ),
    )
  } catch {
    err => Err(err)
  }
  zeroize_fixed(auth_key)
  let journal = match res {
    Ok(j) => j
    Err(err) => raise err
  }
  let promoted = journal.promote_pending_to_unresolved()
  if promoted > 0 {
    journal.flush_to_sink(sink)
  }
  journal
}

///|
pub fn CustodyJournal::upsert_key_meta(
  self : CustodyJournal,
  key_id : String,
  physical_key_hex : String,
  current_epoch : Int64,
  revoked : Bool,
) -> Unit {
  self.invalidate_cached_snapshot()
  for i = 0; i < self.key_meta.length(); i = i + 1 {
    if self.key_meta[i].key_id == key_id {
      let merged_revoked = self.key_meta[i].revoked || revoked
      let merged_epoch = if current_epoch > self.key_meta[i].current_epoch {
        current_epoch
      } else {
        self.key_meta[i].current_epoch
      }
      self.key_meta[i] = {
        key_id,
        physical_key_hex,
        current_epoch: merged_epoch,
        revoked: merged_revoked,
      }
      self.journal_seq = self.journal_seq + 1UL
      return
    }
  }
  self.key_meta.push({ key_id, physical_key_hex, current_epoch, revoked })
  self.journal_seq = self.journal_seq + 1UL
}

///|
pub fn CustodyJournal::has_unresolved_for_key_epoch(
  self : CustodyJournal,
  key_id : String,
  key_epoch : Int64,
) -> Bool {
  for entry in self.entries {
    if entry.identity.key_id == key_id && entry.identity.key_epoch == key_epoch {
      match entry.outcome {
        @crypto_types.Unresolved(_) | @crypto_types.Pending => return true
        _ => ()
      }
    }
  }
  false
}

///|
pub fn CustodyJournal::unresolved_count(self : CustodyJournal) -> Int {
  let mut count = 0
  for entry in self.entries {
    match entry.outcome {
      @crypto_types.Unresolved(_) => count = count + 1
      _ => ()
    }
  }
  count
}

///|
/// Checks whether a canonicalized nonce is already reserved under either the logical key ID
/// OR the physical key fingerprint (survives key reimport, case changes, and restart).
pub fn CustodyJournal::is_nonce_reserved(
  self : CustodyJournal,
  physical_key_hex : String,
  nonce : @crypto_types.NonceIdentity,
) -> Bool raise CustodyError {
  let canon_hex = canonicalize_nonce_hex(nonce.nonce_hex)
  for rec in self.reserved_nonces {
    if rec.nonce_hex == canon_hex {
      if rec.key_id == nonce.key_id && rec.key_epoch == nonce.key_epoch {
        return true
      }
      // Physical key match protects against reimporting the same key material under a new key_id.
      if rec.physical_key_hex == physical_key_hex {
        return true
      }
    }
  }
  false
}

///|
fn contains_wire_delimiter(s : String) -> Bool {
  for ch in s {
    if ch == '|' || ch == '\n' || ch == '\r' {
      return true
    }
  }
  false
}

///|
/// Promotes any crash-interrupted `Pending` entries to `Unresolved` upon restart recovery
/// so they stay fenced against automatic redispatch and can be explicitly reconciled.
pub fn CustodyJournal::promote_pending_to_unresolved(
  self : CustodyJournal,
) -> Int {
  let mut promoted = 0
  for i = 0; i < self.entries.length(); i = i + 1 {
    match self.entries[i].outcome {
      @crypto_types.Pending => {
        self.entries[i] = {
          ..self.entries[i],
          outcome: @crypto_types.Unresolved("crash_recovered_pending"),
          dispatched: true,
        }
        promoted = promoted + 1
      }
      _ => ()
    }
  }
  if promoted > 0 {
    self.invalidate_cached_snapshot()
    self.journal_seq = self.journal_seq + 1UL
  }
  promoted
}

///|
fn CustodyJournal::reserve_nonce(
  self : CustodyJournal,
  physical_key_hex : String,
  nonce : @crypto_types.NonceIdentity,
  request_id : String,
) -> @crypto_types.NonceIdentity raise CustodyError {
  let canon_hex = canonicalize_nonce_hex(nonce.nonce_hex)
  let canon_nonce : @crypto_types.NonceIdentity = { ..nonce, nonce_hex: canon_hex }
  if self.is_nonce_reserved(physical_key_hex, canon_nonce) {
    raise CustodyRejected(
      code=@crypto_types.NonceAlreadyReserved,
      key_id=nonce.key_id,
      request_id~,
      reason="nonce_already_reserved",
    )
  }
  self.invalidate_cached_snapshot()
  self.reserved_nonces.push({
    key_id: nonce.key_id,
    physical_key_hex,
    key_epoch: nonce.key_epoch,
    nonce_hex: canon_hex,
    request_id,
  })
  self.journal_seq = self.journal_seq + 1UL
  canon_nonce
}

///|
/// Records a pre-dispatch `Pending` journal entry and atomically checks request ID binding
/// and canonical nonce uniqueness. Refuses automatic redispatch on any existing `Unresolved` entry.
pub fn CustodyJournal::record_pending(
  self : CustodyJournal,
  identity : @crypto_types.RequestIdentity,
  op : @crypto_types.KeyOperation,
  nonce : @crypto_types.NonceIdentity?,
  physical_key_hex : String,
  holder_epoch : Int64,
  provider_id : String,
) -> Unit raise CustodyError {
  if identity.request_id.length() == 0 ||
    contains_wire_delimiter(identity.request_id) ||
    contains_wire_delimiter(identity.key_id) {
    raise CustodyRejected(
      code=@crypto_types.InvalidEncoding,
      key_id=identity.key_id,
      request_id=identity.request_id,
      reason="invalid_request_identity_chars",
    )
  }
  match self.lookup_request(identity.request_id) {
    Some(existing) => {
      if existing.identity.intent_digest != identity.intent_digest ||
        existing.identity.key_id != identity.key_id ||
        existing.identity.key_epoch != identity.key_epoch {
        raise CustodyRejected(
          code=@crypto_types.ConflictDetected,
          key_id=identity.key_id,
          request_id=identity.request_id,
          reason="request_id_bound_to_different_intent_or_epoch",
        )
      }
      match existing.outcome {
        @crypto_types.Unresolved(_) =>
          raise CustodyRejected(
            code=@crypto_types.UnresolvedProviderOutcome,
            key_id=identity.key_id,
            request_id=identity.request_id,
            reason="automatic_redispatch_refused_for_unresolved_outcome",
          )
        @crypto_types.Pending =>
          raise CustodyRejected(
            code=@crypto_types.UnresolvedProviderOutcome,
            key_id=identity.key_id,
            request_id=identity.request_id,
            reason="request_already_pending",
          )
        @crypto_types.Resolved(_) =>
          raise CustodyRejected(
            code=@crypto_types.ConflictDetected,
            key_id=identity.key_id,
            request_id=identity.request_id,
            reason="request_already_resolved_no_reexecution",
          )
        @crypto_types.Rejected(err_code) =>
          raise CustodyRejected(
            code=err_code,
            key_id=identity.key_id,
            request_id=identity.request_id,
            reason="request_previously_rejected",
          )
      }
    }
    None => ()
  }

  let stored_nonce : @crypto_types.NonceIdentity? = match nonce {
    Some(n) => Some(self.reserve_nonce(physical_key_hex, n, identity.request_id))
    None => None
  }

  self.invalidate_cached_snapshot()
  self.entries.push({
    identity,
    op,
    nonce: stored_nonce,
    physical_key_hex,
    outcome: @crypto_types.Pending,
    holder_epoch,
    provider_id,
    dispatched: false,
  })
  self.journal_seq = self.journal_seq + 1UL
}

///|
fn CustodyJournal::update_entry(
  self : CustodyJournal,
  request_id : String,
  outcome : @crypto_types.ProviderOutcome,
  dispatched : Bool,
) -> JournalRecord raise CustodyError {
  for i = 0; i < self.entries.length(); i = i + 1 {
    if self.entries[i].identity.request_id == request_id {
      let cur = self.entries[i]
      let updated : JournalRecord = {
        ..cur,
        outcome,
        dispatched: cur.dispatched || dispatched,
      }
      self.invalidate_cached_snapshot()
      self.entries[i] = updated
      self.journal_seq = self.journal_seq + 1UL
      return updated
    }
  }
  raise CustodyRejected(
    code=@crypto_types.BoundaryMismatch,
    key_id="",
    request_id~,
    reason="journal_entry_not_found",
  )
}

///|
pub fn CustodyJournal::mark_resolved(
  self : CustodyJournal,
  request_id : String,
  output_digest : @crypto_types.Digest32,
) -> JournalRecord raise CustodyError {
  self.update_entry(request_id, @crypto_types.Resolved(output_digest), true)
}

///|
pub fn CustodyJournal::mark_rejected(
  self : CustodyJournal,
  request_id : String,
  code : @crypto_types.ProtocolErrorCode,
  dispatched : Bool,
) -> JournalRecord raise CustodyError {
  self.update_entry(request_id, @crypto_types.Rejected(code), dispatched)
}

///|
pub fn CustodyJournal::mark_unresolved(
  self : CustodyJournal,
  request_id : String,
  reason : String,
) -> JournalRecord raise CustodyError {
  self.update_entry(request_id, @crypto_types.Unresolved(reason), true)
}

///|
/// Explicitly reconciles a persisted `Unresolved` post-dispatch outcome.
/// Requires non-empty operator identity and enforces holder-transfer recall fencing.
pub fn CustodyJournal::reconcile_unresolved(
  self : CustodyJournal,
  request_id : String,
  decision : ReconciliationDecision,
  authority : ReconciliationAuthority,
) -> JournalRecord raise CustodyError {
  if authority.operator_id.length() == 0 {
    raise CustodyRejected(
      code=@crypto_types.ForbiddenCapability,
      key_id="",
      request_id~,
      reason="reconciliation_requires_operator_identity",
    )
  }
  let entry = match self.lookup_request(request_id) {
    Some(e) => e
    None =>
      raise CustodyRejected(
        code=@crypto_types.BoundaryMismatch,
        key_id="",
        request_id~,
        reason="unresolved_request_not_found",
      )
  }
  match entry.outcome {
    @crypto_types.Unresolved(_) => ()
    _ =>
      raise CustodyRejected(
        code=@crypto_types.ConflictDetected,
        key_id=entry.identity.key_id,
        request_id~,
        reason="request_is_not_unresolved",
      )
  }
  if authority.fresh_recall_epoch < entry.holder_epoch {
    raise CustodyRejected(
      code=@crypto_types.StaleTicket,
      key_id=entry.identity.key_id,
      request_id~,
      reason="reconciliation_recall_epoch_fenced",
    )
  }
  match decision {
    ConfirmResolved(digest) =>
      self.update_entry(request_id, @crypto_types.Resolved(digest), true)
    ConfirmAborted(code) =>
      self.update_entry(request_id, @crypto_types.Rejected(code), true)
  }
}

///|
fn op_to_wire(op : @crypto_types.KeyOperation) -> String {
  match op {
    @crypto_types.Sign => "Sign"
    @crypto_types.Verify => "Verify"
    @crypto_types.Seal => "Seal"
    @crypto_types.Open => "Open"
    @crypto_types.Wrap => "Wrap"
    @crypto_types.Unwrap => "Unwrap"
    @crypto_types.Derive => "Derive"
    @crypto_types.ThresholdCommit => "ThresholdCommit"
    @crypto_types.ThresholdSign => "ThresholdSign"
  }
}

///|
fn op_from_wire(s : String) -> @crypto_types.KeyOperation? {
  match s {
    "Sign" => Some(@crypto_types.Sign)
    "Verify" => Some(@crypto_types.Verify)
    "Seal" => Some(@crypto_types.Seal)
    "Open" => Some(@crypto_types.Open)
    "Wrap" => Some(@crypto_types.Wrap)
    "Unwrap" => Some(@crypto_types.Unwrap)
    "Derive" => Some(@crypto_types.Derive)
    "ThresholdCommit" => Some(@crypto_types.ThresholdCommit)
    "ThresholdSign" => Some(@crypto_types.ThresholdSign)
    _ => None
  }
}

///|
fn err_code_from_int(n : Int) -> @crypto_types.ProtocolErrorCode? {
  match n {
    0 => Some(@crypto_types.Ok)
    1001 => Some(@crypto_types.InvalidEncoding)
    1002 => Some(@crypto_types.TrailingBytes)
    1003 => Some(@crypto_types.NonMinimalLength)
    1004 => Some(@crypto_types.InvalidFieldOrder)
    1005 => Some(@crypto_types.DepthLimitExceeded)
    1006 => Some(@crypto_types.SizeLimitExceeded)
    2001 => Some(@crypto_types.UnauthorizedOperation)
    2002 => Some(@crypto_types.ExportForbidden)
    2003 => Some(@crypto_types.StaleKeyHandle)
    2004 => Some(@crypto_types.RevokedKey)
    2005 => Some(@crypto_types.NonceAlreadyReserved)
    2006 => Some(@crypto_types.UnresolvedProviderOutcome)
    3001 => Some(@crypto_types.OutOfGas)
    3002 => Some(@crypto_types.MemoryLimitExceeded)
    3003 => Some(@crypto_types.StackLimitExceeded)
    3004 => Some(@crypto_types.HostCallLimitExceeded)
    3005 => Some(@crypto_types.OutputLimitExceeded)
    3006 => Some(@crypto_types.ForbiddenCapability)
    4001 => Some(@crypto_types.StaleParent)
    4002 => Some(@crypto_types.StaleTicket)
    4003 => Some(@crypto_types.InvalidProof)
    5001 => Some(@crypto_types.BoundaryMismatch)
    5002 => Some(@crypto_types.ConflictDetected)
    _ => None
  }
}

///|
fn sanitize_wire_field(s : String) -> String {
  let sb = StringBuilder(capacity=s.length())
  for ch in s {
    if ch == '|' || ch == '\n' || ch == '\r' {
      sb.write_char('_')
    } else {
      sb.write_char(ch)
    }
  }
  sb.to_string()
}

///|
fn split_by_char(s : String, sep : Char) -> Array[String] {
  let parts : Array[String] = []
  let sb = StringBuilder(capacity=32)
  for ch in s {
    if ch == sep {
      parts.push(sb.to_string())
      sb.reset()
    } else {
      sb.write_char(ch)
    }
  }
  parts.push(sb.to_string())
  parts
}

///|
fn parse_int64_strict(s : String) -> Int64? {
  if s.length() == 0 {
    return None
  }
  let mut neg = false
  let mut started = false
  let mut digits = 0
  let mut acc : Int64 = 0L
  for ch in s {
    if !started && ch == '-' {
      neg = true
      started = true
      continue
    }
    started = true
    let digit = match ch {
      '0' => 0L
      '1' => 1L
      '2' => 2L
      '3' => 3L
      '4' => 4L
      '5' => 5L
      '6' => 6L
      '7' => 7L
      '8' => 8L
      '9' => 9L
      _ => return None
    }
    digits = digits + 1
    acc = acc * 10L + digit
  }
  if digits == 0 {
    return None
  }
  if neg {
    Some(-acc)
  } else {
    Some(acc)
  }
}

///|
fn parse_uint64_strict(s : String) -> UInt64? {
  if s.length() == 0 {
    return None
  }
  let mut acc : UInt64 = 0UL
  let max_div10 : UInt64 = 1844674407370955161UL
  let max_mod10 : UInt64 = 5UL
  for ch in s {
    let digit : UInt64 = match ch {
      '0' => 0UL
      '1' => 1UL
      '2' => 2UL
      '3' => 3UL
      '4' => 4UL
      '5' => 5UL
      '6' => 6UL
      '7' => 7UL
      '8' => 8UL
      '9' => 9UL
      _ => return None
    }
    if acc > max_div10 || (acc == max_div10 && digit > max_mod10) {
      return None
    }
    acc = acc * 10UL + digit
  }
  Some(acc)
}

///|
/// Bounded unsigned record-count parser (rejects overflow / Int64->Int truncation).
fn parse_count_strict(s : String) -> Int? {
  match parse_uint64_strict(s) {
    Some(v) if v <= 1000000UL => Some(v.to_int())
    _ => None
  }
}

///|
fn extract_anchor_from_snapshot_bytes(raw : Bytes) -> DurableAnchor? {
  let decoded = try {
    @utf8.decode(raw)
  } catch {
    _ => return None
  }
  let lines = split_by_char(decoded, '\n')
  if lines.length() < 3 {
    return None
  }
  let hdr = split_by_char(lines[0], '|')
  if hdr.length() != 10 || hdr[0] != "SELUNE_CUSTODY_JOURNAL_V3" || hdr[1] != "3" {
    return None
  }
  if digest32_from_hex(hdr[2]) is None {
    return None
  }
  let seq = match parse_uint64_strict(hdr[3]) {
    Some(v) => v
    None => return None
  }
  Some({
    lineage_id: hdr[2],
    high_water_seq: seq,
    last_snapshot_digest: sha256_digest32(raw),
  })
}

///|
fn compute_journal_hmac(
  auth_key : FixedArray[Byte],
  body_str : String,
) -> @crypto_types.Digest32 {
  let mac_input = concat_chunks([
    @utf8.encode("selune:custody:journal-mac:v3:"),
    @utf8.encode(body_str),
  ])
  let mac_fixed = hmac_sha256_internal(auth_key, mac_input)
  let digest = @crypto_types.Digest32::from_fixed(mac_fixed).unwrap()
  zeroize_fixed(mac_fixed)
  digest
}

///|
/// Builds a fresh V3 keyed hash-chained snapshot for the current journal state
/// without mutating `chain_history`.
fn CustodyJournal::build_next_snapshot_text(self : CustodyJournal) -> String {
  let key_count = self.key_meta.length()
  let nonce_count = self.reserved_nonces.length()
  let req_count = self.entries.length()
  let chain_count = self.chain_history.length()
  let total_entries = key_count + nonce_count + req_count + chain_count

  let body = StringBuilder(capacity=512)
  body.write_string("SELUNE_CUSTODY_JOURNAL_V3|3|")
  body.write_string(self.lineage_id)
  body.write_char('|')
  body.write_string(self.journal_seq.to_string())
  body.write_char('|')
  body.write_string(self.prev_snapshot_digest.to_hex())
  body.write_char('|')
  body.write_string(key_count.to_string())
  body.write_char('|')
  body.write_string(nonce_count.to_string())
  body.write_char('|')
  body.write_string(req_count.to_string())
  body.write_char('|')
  body.write_string(chain_count.to_string())
  body.write_char('|')
  body.write_string(total_entries.to_string())
  body.write_char('\n')
  for meta in self.key_meta {
    body.write_string("KEY|")
    body.write_string(sanitize_wire_field(meta.key_id))
    body.write_char('|')
    body.write_string(meta.physical_key_hex)
    body.write_char('|')
    body.write_string(meta.current_epoch.to_string())
    body.write_char('|')
    body.write_string(if meta.revoked { "1" } else { "0" })
    body.write_char('\n')
  }
  for nr in self.reserved_nonces {
    body.write_string("NONCE|")
    body.write_string(sanitize_wire_field(nr.key_id))
    body.write_char('|')
    body.write_string(nr.physical_key_hex)
    body.write_char('|')
    body.write_string(nr.key_epoch.to_string())
    body.write_char('|')
    body.write_string(nr.nonce_hex)
    body.write_char('|')
    body.write_string(sanitize_wire_field(nr.request_id))
    body.write_char('\n')
  }
  for e in self.entries {
    body.write_string("REQ|")
    body.write_string(sanitize_wire_field(e.identity.request_id))
    body.write_char('|')
    body.write_string(e.identity.intent_digest.to_hex())
    body.write_char('|')
    body.write_string(sanitize_wire_field(e.identity.key_id))
    body.write_char('|')
    body.write_string(e.identity.key_epoch.to_string())
    body.write_char('|')
    body.write_string(op_to_wire(e.op))
    body.write_char('|')
    match e.nonce {
      Some(n) => body.write_string(n.nonce_hex)
      None => body.write_string("-")
    }
    body.write_char('|')
    body.write_string(e.physical_key_hex)
    body.write_char('|')
    body.write_string(e.holder_epoch.to_string())
    body.write_char('|')
    body.write_string(sanitize_wire_field(e.provider_id))
    body.write_char('|')
    body.write_string(if e.dispatched { "1" } else { "0" })
    body.write_char('|')
    match e.outcome {
      @crypto_types.Pending => body.write_string("PENDING|")
      @crypto_types.Resolved(d) => {
        body.write_string("RESOLVED|")
        body.write_string(d.to_hex())
      }
      @crypto_types.Rejected(code) => {
        body.write_string("REJECTED|")
        body.write_string(code.code().to_string())
      }
      @crypto_types.Unresolved(reason) => {
        body.write_string("UNRESOLVED|")
        body.write_string(sanitize_wire_field(reason))
      }
    }
    body.write_char('\n')
  }
  for c in self.chain_history {
    body.write_string("CHAIN|")
    body.write_string(c.seq.to_string())
    body.write_char('|')
    body.write_string(c.snapshot_digest_hex)
    body.write_char('\n')
  }

  let body_str = body.to_string()
  let hmac_hex = compute_journal_hmac(self.auth_key, body_str).to_hex()
  let framed = StringBuilder(capacity=body_str.length() + 128)
  framed.write_string(body_str)
  framed.write_string("HMAC|")
  framed.write_string(hmac_hex)
  framed.write_char('\n')
  framed.write_string("END_SELUNE_CUSTODY_JOURNAL_V3|")
  framed.write_string(total_entries.to_string())
  framed.write_char('|')
  framed.write_string(self.journal_seq.to_string())
  framed.write_char('\n')
  framed.to_string()
}

///|
/// Serializes the durable journal into a V3 keyed hash-chained, zero-secret snapshot (`RB-17`).
/// Returns the exact last-persisted bytes when no unpersisted mutations occurred so exported
/// snapshot digests match `DurableAnchor.last_snapshot_digest` bit-for-bit.
pub fn CustodyJournal::export_framed_bytes(self : CustodyJournal) -> Bytes {
  match self.last_persisted_snapshot {
    Some(cached) => cached
    None => @utf8.encode(self.build_next_snapshot_text())
  }
}

///|
pub fn CustodyJournal::export_framed_text(self : CustodyJournal) -> String {
  let bytes = self.export_framed_bytes()
  try {
    @utf8.decode(bytes)
  } catch {
    _ => self.build_next_snapshot_text()
  }
}

///|
/// Restores a standalone V3 framed snapshot authenticated by a 32-byte non-zero `auth_seed`.
pub fn CustodyJournal::import_framed_bytes(
  raw : Bytes,
  auth_seed : Bytes,
  min_high_water_seq? : UInt64 = 0UL,
) -> CustodyJournal raise CustodyError {
  let auth_key = derive_standalone_journal_auth_key(auth_seed)
  let res : Result[CustodyJournal, CustodyError] = try {
    Ok(
      CustodyJournal::import_framed_bytes_authenticated(
        raw,
        auth_key,
        expected_anchor=None,
        min_high_water_seq~,
      ),
    )
  } catch {
    err => Err(err)
  }
  zeroize_fixed(auth_key)
  match res {
    Ok(j) => j
    Err(err) => raise err
  }
}

///|
/// Restores and authenticates a V3 keyed hash-chained journal snapshot (`RB-17`).
///
/// Enforces:
/// - Magic header `SELUNE_CUSTODY_JOURNAL_V3`, version `3`, 64-hex `lineage_id`,
///   strict `UInt64` sequence, 64-hex `prev_snapshot_digest`, bounded exact counts.
/// - Constant-time keyed `HMAC-SHA256(auth_key, lineage_id || seq || prev_digest || body)`
///   verification (defeats hand-edited headers, forged ancestors, and bit flips).
/// - Explicit `END_SELUNE_CUSTODY_JOURNAL_V3|<total>|<seq>` trailer with zero trailing lines.
/// - Zero duplicate `KEY`, canonical `NONCE`, `REQ`, or `CHAIN` records.
/// - Anchor continuity & fork resistance (`expected_anchor`):
///   - `lineage_id == anchor.lineage_id`
///   - `seq >= anchor.high_water_seq`
///   - `seq == anchor.high_water_seq` => `sha256(raw) == anchor.last_snapshot_digest`
///   - `seq > anchor.high_water_seq` => `CHAIN` ancestors contain `(anchor.high_water_seq, anchor.last_snapshot_digest)`
fn CustodyJournal::import_framed_bytes_authenticated(
  raw : Bytes,
  auth_key : FixedArray[Byte],
  expected_anchor? : DurableAnchor? = None,
  min_high_water_seq? : UInt64 = 0UL,
) -> CustodyJournal raise CustodyError {
  let decoded = try {
    @utf8.decode(raw)
  } catch {
    _ =>
      raise CustodyRejected(
        code=@crypto_types.InvalidEncoding,
        key_id="",
        request_id="",
        reason="journal_snapshot_invalid_utf8",
      )
  }
  if decoded.length() == 0 {
    raise CustodyRejected(
      code=@crypto_types.InvalidEncoding,
      key_id="",
      request_id="",
      reason="empty_journal_snapshot",
    )
  }
  let raw_lines = split_by_char(decoded, '\n')
  let lines : Array[String] = []
  let last_idx = raw_lines.length() - 1
  for i = 0; i < raw_lines.length(); i = i + 1 {
    if i == last_idx && raw_lines[i].length() == 0 {
      continue
    }
    if raw_lines[i].length() == 0 {
      raise CustodyRejected(
        code=@crypto_types.InvalidEncoding,
        key_id="",
        request_id="",
        reason="unexpected_blank_line_in_journal_snapshot",
      )
    }
    lines.push(raw_lines[i])
  }
  if lines.length() < 3 {
    raise CustodyRejected(
      code=@crypto_types.InvalidEncoding,
      key_id="",
      request_id="",
      reason="truncated_journal_snapshot",
    )
  }

  let hdr = split_by_char(lines[0], '|')
  if hdr.length() != 10 || hdr[0] != "SELUNE_CUSTODY_JOURNAL_V3" || hdr[1] != "3" {
    raise CustodyRejected(
      code=@crypto_types.InvalidEncoding,
      key_id="",
      request_id="",
      reason="invalid_journal_header_or_version",
    )
  }
  let lineage_id = hdr[2]
  if digest32_from_hex(lineage_id) is None {
    raise CustodyRejected(
      code=@crypto_types.InvalidEncoding,
      key_id="",
      request_id="",
      reason="invalid_journal_lineage_id",
    )
  }
  let seq = match parse_uint64_strict(hdr[3]) {
    Some(v) => v
    None =>
      raise CustodyRejected(
        code=@crypto_types.InvalidEncoding,
        key_id="",
        request_id="",
        reason="invalid_journal_seq",
      )
  }
  let prev_digest = match digest32_from_hex(hdr[4]) {
    Some(d) => d
    None =>
      raise CustodyRejected(
        code=@crypto_types.InvalidEncoding,
        key_id="",
        request_id="",
        reason="invalid_prev_snapshot_digest",
      )
  }
  let expected_keys = match parse_count_strict(hdr[5]) {
    Some(v) => v
    None =>
      raise CustodyRejected(
        code=@crypto_types.InvalidEncoding,
        key_id="",
        request_id="",
        reason="invalid_header_key_count",
      )
  }
  let expected_nonces = match parse_count_strict(hdr[6]) {
    Some(v) => v
    None =>
      raise CustodyRejected(
        code=@crypto_types.InvalidEncoding,
        key_id="",
        request_id="",
        reason="invalid_header_nonce_count",
      )
  }
  let expected_reqs = match parse_count_strict(hdr[7]) {
    Some(v) => v
    None =>
      raise CustodyRejected(
        code=@crypto_types.InvalidEncoding,
        key_id="",
        request_id="",
        reason="invalid_header_req_count",
      )
  }
  let expected_chain = match parse_count_strict(hdr[8]) {
    Some(v) => v
    None =>
      raise CustodyRejected(
        code=@crypto_types.InvalidEncoding,
        key_id="",
        request_id="",
        reason="invalid_header_chain_count",
      )
  }
  let expected_total = match parse_count_strict(hdr[9]) {
    Some(v) => v
    None =>
      raise CustodyRejected(
        code=@crypto_types.InvalidEncoding,
        key_id="",
        request_id="",
        reason="invalid_header_total_count",
      )
  }
  if expected_keys + expected_nonces + expected_reqs + expected_chain !=
    expected_total {
    raise CustodyRejected(
      code=@crypto_types.InvalidEncoding,
      key_id="",
      request_id="",
      reason="header_entry_count_inconsistent",
    )
  }

  let end_line_idx = lines.length() - 1
  let mac_line_idx = lines.length() - 2
  let end_parts = split_by_char(lines[end_line_idx], '|')
  if end_parts.length() != 3 ||
    end_parts[0] != "END_SELUNE_CUSTODY_JOURNAL_V3" {
    raise CustodyRejected(
      code=@crypto_types.InvalidEncoding,
      key_id="",
      request_id="",
      reason="missing_or_malformed_journal_end_marker",
    )
  }
  let end_total = match parse_count_strict(end_parts[1]) {
    Some(v) => v
    None =>
      raise CustodyRejected(
        code=@crypto_types.InvalidEncoding,
        key_id="",
        request_id="",
        reason="invalid_end_marker_count",
      )
  }
  let end_seq = match parse_uint64_strict(end_parts[2]) {
    Some(v) => v
    None =>
      raise CustodyRejected(
        code=@crypto_types.InvalidEncoding,
        key_id="",
        request_id="",
        reason="invalid_end_marker_seq",
      )
  }
  if end_total != expected_total || end_seq != seq {
    raise CustodyRejected(
      code=@crypto_types.InvalidEncoding,
      key_id="",
      request_id="",
      reason="end_marker_mismatch",
    )
  }

  let mac_parts = split_by_char(lines[mac_line_idx], '|')
  if mac_parts.length() != 2 || mac_parts[0] != "HMAC" {
    raise CustodyRejected(
      code=@crypto_types.InvalidEncoding,
      key_id="",
      request_id="",
      reason="missing_or_malformed_journal_hmac",
    )
  }
  let declared_mac = match digest32_from_hex(mac_parts[1]) {
    Some(d) => d
    None =>
      raise CustodyRejected(
        code=@crypto_types.InvalidEncoding,
        key_id="",
        request_id="",
        reason="invalid_journal_hmac_hex",
      )
  }

  // Reconstruct canonical header + body and verify keyed HMAC-SHA256 in constant time
  let body_buf = StringBuilder(capacity=decoded.length())
  for i = 0; i < mac_line_idx; i = i + 1 {
    body_buf.write_string(lines[i])
    body_buf.write_char('\n')
  }
  let computed_mac = compute_journal_hmac(auth_key, body_buf.to_string())
  if !ct_equal_bytes_internal(computed_mac.to_bytes(), declared_mac.to_bytes()) {
    raise CustodyRejected(
      code=@crypto_types.InvalidProof,
      key_id="",
      request_id="",
      reason="journal_snapshot_hmac_mismatch",
    )
  }

  let body_record_count = mac_line_idx - 1
  if body_record_count != expected_total {
    raise CustodyRejected(
      code=@crypto_types.InvalidEncoding,
      key_id="",
      request_id="",
      reason="journal_snapshot_record_count_mismatch",
    )
  }

  let j = CustodyJournal::new_authenticated(lineage_id, auth_key)
  j.journal_seq = seq
  let mut last_chain_seq : UInt64 = 0UL
  let mut has_chain = false
  for i = 1; i < mac_line_idx; i = i + 1 {
    let parts = split_by_char(lines[i], '|')
    if parts.is_empty() {
      raise CustodyRejected(
        code=@crypto_types.InvalidEncoding,
        key_id="",
        request_id="",
        reason="empty_journal_record",
      )
    }
    match parts[0] {
      "KEY" => {
        if parts.length() != 5 {
          raise CustodyRejected(
            code=@crypto_types.InvalidEncoding,
            key_id="",
            request_id="",
            reason="malformed_key_meta_record",
          )
        }
        if j.lookup_key_meta(parts[1]) is Some(_) {
          raise CustodyRejected(
            code=@crypto_types.ConflictDetected,
            key_id=parts[1],
            request_id="",
            reason="duplicate_key_meta_in_snapshot",
          )
        }
        if digest32_from_hex(parts[2]) is None {
          raise CustodyRejected(
            code=@crypto_types.InvalidEncoding,
            key_id=parts[1],
            request_id="",
            reason="invalid_physical_key_hex",
          )
        }
        let ep = match parse_int64_strict(parts[3]) {
          Some(v) if v > 0L => v
          _ =>
            raise CustodyRejected(
              code=@crypto_types.InvalidEncoding,
              key_id=parts[1],
              request_id="",
              reason="invalid_key_epoch",
            )
        }
        let rev = match parts[4] {
          "1" => true
          "0" => false
          _ =>
            raise CustodyRejected(
              code=@crypto_types.InvalidEncoding,
              key_id=parts[1],
              request_id="",
              reason="invalid_revoked_flag",
            )
        }
        j.key_meta.push({
          key_id: parts[1],
          physical_key_hex: parts[2],
          current_epoch: ep,
          revoked: rev,
        })
      }
      "NONCE" => {
        if parts.length() != 6 {
          raise CustodyRejected(
            code=@crypto_types.InvalidEncoding,
            key_id="",
            request_id="",
            reason="malformed_nonce_record",
          )
        }
        if digest32_from_hex(parts[2]) is None {
          raise CustodyRejected(
            code=@crypto_types.InvalidEncoding,
            key_id=parts[1],
            request_id=parts[5],
            reason="invalid_nonce_physical_key_hex",
          )
        }
        let ep = match parse_int64_strict(parts[3]) {
          Some(v) if v > 0L => v
          _ =>
            raise CustodyRejected(
              code=@crypto_types.InvalidEncoding,
              key_id=parts[1],
              request_id=parts[5],
              reason="invalid_nonce_epoch",
            )
        }
        let canon_hex = canonicalize_nonce_hex(parts[4])
        let candidate : @crypto_types.NonceIdentity = {
          key_id: parts[1],
          key_epoch: ep,
          nonce_hex: canon_hex,
        }
        if j.is_nonce_reserved(parts[2], candidate) {
          raise CustodyRejected(
            code=@crypto_types.ConflictDetected,
            key_id=parts[1],
            request_id=parts[5],
            reason="duplicate_nonce_in_snapshot",
          )
        }
        j.reserved_nonces.push({
          key_id: parts[1],
          physical_key_hex: parts[2],
          key_epoch: ep,
          nonce_hex: canon_hex,
          request_id: parts[5],
        })
      }
      "REQ" => {
        if parts.length() != 13 {
          raise CustodyRejected(
            code=@crypto_types.InvalidEncoding,
            key_id="",
            request_id="",
            reason="malformed_request_record",
          )
        }
        let req_id = parts[1]
        if j.lookup_request(req_id) is Some(_) {
          raise CustodyRejected(
            code=@crypto_types.ConflictDetected,
            key_id=parts[3],
            request_id=req_id,
            reason="duplicate_request_id_in_snapshot",
          )
        }
        let intent = match digest32_from_hex(parts[2]) {
          Some(d) => d
          None =>
            raise CustodyRejected(
              code=@crypto_types.InvalidEncoding,
              key_id=parts[3],
              request_id=req_id,
              reason="invalid_intent_digest",
            )
        }
        let key_id = parts[3]
        let key_epoch = match parse_int64_strict(parts[4]) {
          Some(v) if v > 0L => v
          _ =>
            raise CustodyRejected(
              code=@crypto_types.InvalidEncoding,
              key_id~,
              request_id=req_id,
              reason="invalid_request_key_epoch",
            )
        }
        let op = match op_from_wire(parts[5]) {
          Some(o) => o
          None =>
            raise CustodyRejected(
              code=@crypto_types.InvalidEncoding,
              key_id~,
              request_id=req_id,
              reason="invalid_key_operation",
            )
        }
        let nonce : @crypto_types.NonceIdentity? = if parts[6] == "-" {
          None
        } else {
          let canon_hex = canonicalize_nonce_hex(parts[6])
          Some({ key_id, key_epoch, nonce_hex: canon_hex })
        }
        let physical_key_hex = parts[7]
        if digest32_from_hex(physical_key_hex) is None {
          raise CustodyRejected(
            code=@crypto_types.InvalidEncoding,
            key_id~,
            request_id=req_id,
            reason="invalid_req_physical_key_hex",
          )
        }
        let holder_epoch = match parse_int64_strict(parts[8]) {
          Some(v) => v
          None =>
            raise CustodyRejected(
              code=@crypto_types.InvalidEncoding,
              key_id~,
              request_id=req_id,
              reason="invalid_holder_epoch",
            )
        }
        let provider_id = parts[9]
        let dispatched = match parts[10] {
          "1" => true
          "0" => false
          _ =>
            raise CustodyRejected(
              code=@crypto_types.InvalidEncoding,
              key_id~,
              request_id=req_id,
              reason="invalid_dispatched_flag",
            )
        }
        let outcome : @crypto_types.ProviderOutcome = match parts[11] {
          "PENDING" => @crypto_types.Pending
          "RESOLVED" =>
            match digest32_from_hex(parts[12]) {
              Some(d) => @crypto_types.Resolved(d)
              None =>
                raise CustodyRejected(
                  code=@crypto_types.InvalidEncoding,
                  key_id~,
                  request_id=req_id,
                  reason="invalid_resolved_digest",
                )
            }
          "REJECTED" => {
            let raw_code = match parse_int64_strict(parts[12]) {
              Some(v) => v.to_int()
              None =>
                raise CustodyRejected(
                  code=@crypto_types.InvalidEncoding,
                  key_id~,
                  request_id=req_id,
                  reason="invalid_rejected_code",
                )
            }
            match err_code_from_int(raw_code) {
              Some(c) => @crypto_types.Rejected(c)
              None =>
                raise CustodyRejected(
                  code=@crypto_types.InvalidEncoding,
                  key_id~,
                  request_id=req_id,
                  reason="unknown_rejected_code",
                )
            }
          }
          "UNRESOLVED" => @crypto_types.Unresolved(parts[12])
          _ =>
            raise CustodyRejected(
              code=@crypto_types.InvalidEncoding,
              key_id~,
              request_id=req_id,
              reason="unknown_outcome_tag",
            )
        }
        j.entries.push({
          identity: {
            request_id: req_id,
            intent_digest: intent,
            key_id,
            key_epoch,
          },
          op,
          nonce,
          physical_key_hex,
          outcome,
          holder_epoch,
          provider_id,
          dispatched,
        })
      }
      "CHAIN" => {
        if parts.length() != 3 {
          raise CustodyRejected(
            code=@crypto_types.InvalidEncoding,
            key_id="",
            request_id="",
            reason="malformed_chain_record",
          )
        }
        let c_seq = match parse_uint64_strict(parts[1]) {
          Some(v) if v < seq => v
          _ =>
            raise CustodyRejected(
              code=@crypto_types.InvalidEncoding,
              key_id="",
              request_id="",
              reason="invalid_chain_ancestor_seq",
            )
        }
        if has_chain && c_seq <= last_chain_seq {
          raise CustodyRejected(
            code=@crypto_types.ConflictDetected,
            key_id="",
            request_id="",
            reason="non_monotonic_or_duplicate_chain_ancestor",
          )
        }
        if digest32_from_hex(parts[2]) is None {
          raise CustodyRejected(
            code=@crypto_types.InvalidEncoding,
            key_id="",
            request_id="",
            reason="invalid_chain_ancestor_digest",
          )
        }
        has_chain = true
        last_chain_seq = c_seq
        j.chain_history.push({ seq: c_seq, snapshot_digest_hex: parts[2] })
      }
      _ =>
        raise CustodyRejected(
          code=@crypto_types.InvalidEncoding,
          key_id="",
          request_id="",
          reason="unknown_journal_record_tag",
        )
    }
  }

  if j.key_meta.length() != expected_keys ||
    j.reserved_nonces.length() != expected_nonces ||
    j.entries.length() != expected_reqs ||
    j.chain_history.length() != expected_chain {
    raise CustodyRejected(
      code=@crypto_types.InvalidEncoding,
      key_id="",
      request_id="",
      reason="journal_snapshot_typed_count_mismatch",
    )
  }

  // Verify prev_snapshot_digest links to the tip of chain_history (or zero at genesis)
  if j.chain_history.is_empty() {
    if prev_digest != @crypto_types.Digest32::zero() {
      raise CustodyRejected(
        code=@crypto_types.InvalidProof,
        key_id="",
        request_id="",
        reason="genesis_snapshot_nonzero_prev_digest",
      )
    }
  } else {
    let tip = j.chain_history[j.chain_history.length() - 1]
    if !ct_equal_bytes_internal(
        @utf8.encode(tip.snapshot_digest_hex),
        @utf8.encode(prev_digest.to_hex()),
      ) {
      raise CustodyRejected(
        code=@crypto_types.InvalidProof,
        key_id="",
        request_id="",
        reason="prev_snapshot_digest_chain_tip_mismatch",
      )
    }
  }

  // Enforce anti-rollback & fork-resistant hash-chain descent against DurableAnchor
  let snap_digest = sha256_digest32(raw)
  if seq < min_high_water_seq {
    raise CustodyRejected(
      code=@crypto_types.StaleTicket,
      key_id="",
      request_id="",
      reason="snapshot_sequence_below_high_water_mark",
    )
  }
  match expected_anchor {
    Some(anchor) => {
      if lineage_id != anchor.lineage_id {
        raise CustodyRejected(
          code=@crypto_types.ConflictDetected,
          key_id="",
          request_id="",
          reason="snapshot_lineage_mismatch",
        )
      }
      if seq < anchor.high_water_seq {
        raise CustodyRejected(
          code=@crypto_types.StaleTicket,
          key_id="",
          request_id="",
          reason="snapshot_sequence_below_high_water_mark",
        )
      }
      if seq == anchor.high_water_seq {
        if !ct_equal_bytes_internal(
            snap_digest.to_bytes(),
            anchor.last_snapshot_digest.to_bytes(),
          ) {
          raise CustodyRejected(
            code=@crypto_types.ConflictDetected,
            key_id="",
            request_id="",
            reason="snapshot_digest_mismatch_at_high_water",
          )
        }
      } else if !j.chain_contains(
          anchor.high_water_seq,
          anchor.last_snapshot_digest,
        ) {
        raise CustodyRejected(
          code=@crypto_types.ConflictDetected,
          key_id="",
          request_id="",
          reason="snapshot_fork_detected_missing_anchor_ancestor",
        )
      }
    }
    None => ()
  }

  j.commit_persisted_snapshot(raw, snap_digest)
  j
}
