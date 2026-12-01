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
/// External anti-rollback anchor stored in a separate atomic/fsynced `.anchor`
/// file outside `journal.v3` to defeat journal deletion, truncation, rollback,
/// and chain-head divergence across restarts.
#derive(Eq, Debug)
pub(all) struct ExternalRollbackAnchor {
  lineage_id : String
  seq_no : UInt64
  chain_head_sha256 : @crypto_types.Digest32
  revocation_count : Int32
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
  fn persist_snapshot(Self, Bytes, UInt64) -> Result[Unit, CustodyError]
  fn high_water_sequence(Self) -> UInt64
  fn latest_snapshot(Self) -> Bytes?
  fn read_anchor(Self) -> Result[DurableAnchor?, CustodyError] = _
  fn is_persistent_storage(Self) -> Bool = _
}

///|
impl DurableJournalSink with fn is_persistent_storage(_self) {
  false
}

///|
#warnings("-result_error_return")
impl DurableJournalSink with fn read_anchor(self) {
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
  priv mut revocation_count : Int32
  priv mut latest : Bytes?
  priv mut persist_calls : Int32
}

///|
pub fn MemoryJournalSink::new() -> MemoryJournalSink {
  { anchor: None, revocation_count: 0, latest: None, persist_calls: 0, }
}

///|
pub fn MemoryJournalSink::persist_count(self : MemoryJournalSink) -> Int32 {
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
fn chain_records_contain(
  ancestors : Array[ChainAnchorRecord],
  seq_no : UInt64,
  digest : @crypto_types.Digest32,
) -> Bool {
  let target_hex = digest.to_hex()
  for rec in ancestors {
    if rec.seq == seq_no && rec.snapshot_digest_hex == target_hex {
      return true
    }
  }
  false
}

///|
#warnings("-result_error_return")
pub impl DurableJournalSink for MemoryJournalSink with fn persist_snapshot(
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
  let candidate_meta = match extract_snapshot_anchor_meta(snapshot_bytes) {
    Some(m) => m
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
  let candidate = candidate_meta.anchor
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
      if candidate_meta.revocation_count < self.revocation_count {
        return Err(
          CustodyError::rollback_rejected(
            "sink_revocation_count_rollback_rejected",
          ),
        )
      }
      if sequence == cur.high_water_seq {
        let same_bytes = match self.latest {
          Some(prev_raw) => ct_equal_bytes_internal(snapshot_bytes, prev_raw)
          None => false
        }
        if !same_bytes ||
          !ct_equal_bytes_internal(
            candidate.last_snapshot_digest.to_bytes(),
            cur.last_snapshot_digest.to_bytes(),
          ) {
          return Err(
            CustodyError::rollback_rejected(
              "sink_same_sequence_bytes_divergence",
            ),
          )
        }
      } else if !chain_records_contain(
          candidate_meta.chain_ancestors,
          cur.high_water_seq,
          cur.last_snapshot_digest,
        ) {
        return Err(
          CustodyRejected(
            code=@crypto_types.ConflictDetected,
            key_id="",
            request_id="",
            reason="sink_fork_missing_anchor_ancestor",
          ),
        )
      }
    }
    None => ()
  }
  self.anchor = Some(candidate)
  self.revocation_count = candidate_meta.revocation_count
  self.latest = Some(snapshot_bytes)
  self.persist_calls = self.persist_calls + 1
  Ok(())
}

///|
pub impl DurableJournalSink for MemoryJournalSink with fn high_water_sequence(
  self,
) {
  MemoryJournalSink::high_water_sequence(self)
}

///|
pub impl DurableJournalSink for MemoryJournalSink with fn latest_snapshot(self) {
  MemoryJournalSink::latest_snapshot(self)
}

///|
#warnings("-result_error_return")
pub impl DurableJournalSink for MemoryJournalSink with fn read_anchor(self) {
  MemoryJournalSink::read_anchor(self)
}

///|
pub impl DurableJournalSink for MemoryJournalSink with fn is_persistent_storage(
  self,
) {
  MemoryJournalSink::is_persistent_storage(self)
}

///|
/// Default automatic compaction threshold (4 MiB — well below the 16 MiB native file cap).
pub const JOURNAL_AUTO_COMPACT_THRESHOLD_BYTES : Int32 = 4 * 1024 * 1024

///|
/// Maximum retained chain-history ancestor records after compaction (always keeps latest tip).
pub const JOURNAL_MAX_CHAIN_HISTORY : Int32 = 32

///|
/// Durable attribution recorded on a reconciled `JournalRecord` (`07-09`).
#derive(Eq, Debug)
pub(all) struct ReconciliationAttribution {
  operator_id : String
  fresh_recall_epoch : Int64
  reason : String
}

///|
/// Deterministic summary returned by `CustodyJournal::compact` (`07-07`).
#derive(Eq, Debug)
pub(all) struct CompactionSummary {
  compaction_count : Int32
  checkpoint_seq : UInt64
  pruned_entries : Int32
  pruned_nonces : Int32
  pruned_chain_records : Int32
  retained_entries : Int32
  retained_nonces : Int32
  retained_keys : Int32
  retained_revocations : Int32
  checkpoint_digest : @crypto_types.Digest32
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
  reconciliation : ReconciliationAttribution?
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
/// Durable key metadata extended with optional cryptographic curve, canonical
/// public-key hex, and per-key prehashed-signing policy bindings so custody
/// reloads verify all three fields across restarts.
#derive(Eq, Debug)
pub(all) struct PersistedKeyBinding {
  key_id : String
  physical_key_hex : String
  current_epoch : Int64
  revoked : Bool
  curve : String?
  public_key_hex : String?
  allow_prehashed : Bool?
}

///|
priv struct ChainAnchorRecord {
  seq : UInt64
  snapshot_digest_hex : String
}

///|
priv struct SnapshotAnchorMeta {
  anchor : DurableAnchor
  revocation_count : Int32
  chain_ancestors : Array[ChainAnchorRecord]
}

///|
#derive(Eq, Debug)
pub(all) enum ReconciliationDecision {
  ConfirmResolved(@crypto_types.Digest32)
  ConfirmAborted(@crypto_types.ProtocolErrorCode)
}

///|
/// Authenticated holder-transfer record binding a journal lineage and monotonic
/// holder-transfer epoch (`D2`, `07-09`). Minted ONLY via
/// `CustodyJournal::record_holder_transfer` / `KeyProvider::record_holder_transfer`.
#derive(Eq, Debug)
pub struct HolderTransferRecord {
  priv lineage_id : String
  priv transfer_epoch : Int64
  priv transfer_mac_hex : String
}

///|
pub fn HolderTransferRecord::lineage_id(self : HolderTransferRecord) -> String {
  self.lineage_id
}

///|
pub fn HolderTransferRecord::holder_epoch(self : HolderTransferRecord) -> Int64 {
  self.transfer_epoch
}

///|
/// Authenticated operator credential bound to a custody journal lineage (`D2`).
/// Minted ONLY via `CustodyJournal::issue_reconciliation_credential` /
/// `KeyProvider::issue_reconciliation_credential`.
#derive(Eq, Debug)
pub struct ReconciliationCredential {
  priv operator_id : String
  priv lineage_id : String
  priv credential_mac_hex : String
}

///|
pub fn ReconciliationCredential::operator_id(
  self : ReconciliationCredential,
) -> String {
  self.operator_id
}

///|
pub fn ReconciliationCredential::lineage_id(
  self : ReconciliationCredential,
) -> String {
  self.lineage_id
}

///|
/// Unforgeable operator reconciliation authority (`D2`, `07-09`).
/// All fields are private (external struct literals fail with compile error `[4036]`).
/// Minted ONLY via `ReconciliationCredential::authorize_reconciliation(holder_transfer, reason)`,
/// which derives `fresh_recall_epoch` strictly from the authenticated `HolderTransferRecord`.
#derive(Eq, Debug)
pub struct ReconciliationAuthority {
  priv operator_id : String
  priv fresh_recall_epoch : Int64
  priv reason : String
  priv lineage_id : String
  priv credential_mac_hex : String
  priv transfer_mac_hex : String
}

///|
pub fn ReconciliationAuthority::operator_id(
  self : ReconciliationAuthority,
) -> String {
  self.operator_id
}

///|
pub fn ReconciliationAuthority::fresh_recall_epoch(
  self : ReconciliationAuthority,
) -> Int64 {
  self.fresh_recall_epoch
}

///|
pub fn ReconciliationAuthority::reason(self : ReconciliationAuthority) -> String {
  self.reason
}

///|
pub fn ReconciliationAuthority::lineage_id(
  self : ReconciliationAuthority,
) -> String {
  self.lineage_id
}

///|
fn compute_reconciliation_credential_mac_hex(
  auth_key : FixedArray[Byte],
  lineage_id : String,
  operator_id : String,
) -> String {
  let msg = concat_chunks([
    @utf8.encode("selune:custody:reconcile-cred:v1:"),
    length_prefixed(@utf8.encode(lineage_id)),
    length_prefixed(@utf8.encode(operator_id)),
  ])
  let mac = hmac_sha256_internal(auth_key, msg)
  let hex = match @crypto_types.Digest32::from_fixed(mac) {
    Some(d) => d.to_hex()
    None => ""
  }
  zeroize_fixed(mac)
  hex
}

///|
fn compute_holder_transfer_mac_hex(
  auth_key : FixedArray[Byte],
  lineage_id : String,
  transfer_epoch : Int64,
) -> String {
  let msg = concat_chunks([
    @utf8.encode("selune:custody:holder-transfer:v1:"),
    length_prefixed(@utf8.encode(lineage_id)),
    encode_i64_be(transfer_epoch),
  ])
  let mac = hmac_sha256_internal(auth_key, msg)
  let hex = match @crypto_types.Digest32::from_fixed(mac) {
    Some(d) => d.to_hex()
    None => ""
  }
  zeroize_fixed(mac)
  hex
}

///|
/// Mint an unforgeable `ReconciliationAuthority` from an authenticated operator
/// `ReconciliationCredential` and an authenticated `HolderTransferRecord` (`D2`).
/// Derives `fresh_recall_epoch` strictly from `holder_transfer` and verifies lineage binding.
pub fn ReconciliationCredential::authorize_reconciliation(
  self : ReconciliationCredential,
  holder_transfer : HolderTransferRecord,
  reason : String,
) -> ReconciliationAuthority raise CustodyError {
  if !has_non_whitespace_text(self.operator_id) {
    raise CustodyRejected(
      code=@crypto_types.ForbiddenCapability,
      key_id="",
      request_id="",
      reason="reconciliation_requires_operator_identity",
    )
  }
  if self.lineage_id != holder_transfer.lineage_id {
    raise CustodyRejected(
      code=@crypto_types.BoundaryMismatch,
      key_id="",
      request_id="",
      reason="reconciliation_holder_transfer_lineage_mismatch",
    )
  }
  if holder_transfer.transfer_epoch <= 0L {
    raise CustodyRejected(
      code=@crypto_types.InvalidEncoding,
      key_id="",
      request_id="",
      reason="invalid_holder_transfer_epoch",
    )
  }
  if !has_non_whitespace_text(reason) || contains_wire_delimiter(reason) {
    raise CustodyRejected(
      code=@crypto_types.InvalidEncoding,
      key_id="",
      request_id="",
      reason="reconciliation_requires_valid_reason",
    )
  }
  {
    operator_id: self.operator_id,
    fresh_recall_epoch: holder_transfer.transfer_epoch,
    reason,
    lineage_id: self.lineage_id,
    credential_mac_hex: self.credential_mac_hex,
    transfer_mac_hex: holder_transfer.transfer_mac_hex,
  }
}

///|
let g_lineage_counter : Ref[UInt64] = { val: 1UL, }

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
  priv key_meta : Array[PersistedKeyBinding]
  priv revoked_physical_keys : Array[String]
  priv chain_history : Array[ChainAnchorRecord]
  priv mut prev_snapshot_digest : @crypto_types.Digest32
  priv mut last_persisted_snapshot : Bytes?
  priv mut journal_seq : UInt64
  priv mut compaction_count : Int32
  priv mut checkpoint_seq : UInt64
  priv mut compacted_entry_count : Int32
  priv mut compacted_nonce_count : Int32
  priv mut compacted_chain_count : Int32
  priv mut checkpoint_digest : @crypto_types.Digest32
  priv mut compaction_threshold_bytes : Int32
  priv mut holder_transfer_epoch : Int64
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
    revoked_physical_keys: [],
    chain_history: [],
    prev_snapshot_digest: @crypto_types.Digest32::zero(),
    last_persisted_snapshot: None,
    journal_seq: 0UL,
    compaction_count: 0,
    checkpoint_seq: 0UL,
    compacted_entry_count: 0,
    compacted_nonce_count: 0,
    compacted_chain_count: 0,
    checkpoint_digest: @crypto_types.Digest32::zero(),
    compaction_threshold_bytes: JOURNAL_AUTO_COMPACT_THRESHOLD_BYTES,
    holder_transfer_epoch: 0L,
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
pub fn CustodyJournal::entry_count(self : CustodyJournal) -> Int32 {
  self.entries.length()
}

///|
pub fn CustodyJournal::reserved_nonce_count(self : CustodyJournal) -> Int32 {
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
    self.chain_history.push({ seq: self.journal_seq, snapshot_digest_hex: hex, })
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
    revoked_physical_keys: self.revoked_physical_keys.copy(),
    chain_history: self.chain_history.copy(),
    prev_snapshot_digest: self.prev_snapshot_digest,
    last_persisted_snapshot: self.last_persisted_snapshot,
    journal_seq: self.journal_seq,
    compaction_count: self.compaction_count,
    checkpoint_seq: self.checkpoint_seq,
    compacted_entry_count: self.compacted_entry_count,
    compacted_nonce_count: self.compacted_nonce_count,
    compacted_chain_count: self.compacted_chain_count,
    checkpoint_digest: self.checkpoint_digest,
    compaction_threshold_bytes: self.compaction_threshold_bytes,
    holder_transfer_epoch: self.holder_transfer_epoch,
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
  self.revoked_physical_keys.clear()
  for r in saved.revoked_physical_keys {
    self.revoked_physical_keys.push(r)
  }
  self.chain_history.clear()
  for c in saved.chain_history {
    self.chain_history.push(c)
  }
  self.prev_snapshot_digest = saved.prev_snapshot_digest
  self.last_persisted_snapshot = saved.last_persisted_snapshot
  self.journal_seq = saved.journal_seq
  self.compaction_count = saved.compaction_count
  self.checkpoint_seq = saved.checkpoint_seq
  self.compacted_entry_count = saved.compacted_entry_count
  self.compacted_nonce_count = saved.compacted_nonce_count
  self.compacted_chain_count = saved.compacted_chain_count
  self.checkpoint_digest = saved.checkpoint_digest
  self.compaction_threshold_bytes = saved.compaction_threshold_bytes
  self.holder_transfer_epoch = saved.holder_transfer_epoch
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
fn binding_to_persisted_meta(b : PersistedKeyBinding) -> PersistedKeyMeta {
  {
    key_id: b.key_id,
    physical_key_hex: b.physical_key_hex,
    current_epoch: b.current_epoch,
    revoked: b.revoked,
  }
}

///|
fn canonicalize_physical_hex_lossless(raw : String) -> String {
  match canonicalize_physical_hex_opt(raw) {
    Some(c) => c
    None => raw
  }
}

///|
fn CustodyJournal::add_revoked_physical_key_dedup(
  self : CustodyJournal,
  physical_key_hex : String,
) -> Unit {
  let canon = canonicalize_physical_hex_lossless(physical_key_hex)
  if canonicalize_physical_hex_opt(canon) is None {
    return
  }
  for existing in self.revoked_physical_keys {
    if existing == canon {
      return
    }
  }
  self.revoked_physical_keys.push(canon)
}

///|
fn CustodyJournal::record_revoked_physical_key_internal(
  self : CustodyJournal,
  physical_key_hex : String,
) -> Unit {
  let canon = canonicalize_physical_hex_lossless(physical_key_hex)
  self.add_revoked_physical_key_dedup(canon)
  for i = 0; i < self.key_meta.length(); i = i + 1 {
    if canonicalize_physical_hex_lossless(self.key_meta[i].physical_key_hex) ==
      canon &&
      !self.key_meta[i].revoked {
      self.key_meta[i] = { ..self.key_meta[i], revoked: true, }
    }
  }
}

///|
pub fn CustodyJournal::lookup_key_meta(
  self : CustodyJournal,
  key_id : String,
) -> PersistedKeyMeta? {
  for meta in self.key_meta {
    if meta.key_id == key_id {
      return Some(binding_to_persisted_meta(meta))
    }
  }
  None
}

///|
/// Return all persisted key metadata entries bound to `physical_key_hex`
/// (canonical lowercase 64-hex comparison).
pub fn CustodyJournal::lookup_key_meta_by_physical_key(
  self : CustodyJournal,
  physical_key_hex : String,
) -> Array[PersistedKeyMeta] {
  let canon = canonicalize_physical_hex_lossless(physical_key_hex)
  let out : Array[PersistedKeyMeta] = []
  for meta in self.key_meta {
    if canonicalize_physical_hex_lossless(meta.physical_key_hex) == canon {
      out.push(binding_to_persisted_meta(meta))
    }
  }
  out
}

///|
/// Lookup full persisted key metadata including curve, public key hex, and
/// prehashed-signing policy by `key_id`.
pub fn CustodyJournal::lookup_key_binding(
  self : CustodyJournal,
  key_id : String,
) -> PersistedKeyBinding? {
  for meta in self.key_meta {
    if meta.key_id == key_id {
      return Some(meta)
    }
  }
  None
}

///|
/// Lookup all persisted key bindings associated with `physical_key_hex`.
pub fn CustodyJournal::lookup_key_binding_by_physical_key(
  self : CustodyJournal,
  physical_key_hex : String,
) -> Array[PersistedKeyBinding] {
  let canon = canonicalize_physical_hex_lossless(physical_key_hex)
  let out : Array[PersistedKeyBinding] = []
  for meta in self.key_meta {
    if canonicalize_physical_hex_lossless(meta.physical_key_hex) == canon {
      out.push(meta)
    }
  }
  out
}

///|
/// Return a defensive copy of all persisted key metadata records (`SOL-02`).
pub fn CustodyJournal::key_metas(
  self : CustodyJournal,
) -> Array[PersistedKeyMeta] {
  let out : Array[PersistedKeyMeta] = []
  for meta in self.key_meta {
    out.push(binding_to_persisted_meta(meta))
  }
  out
}

///|
/// Return a defensive copy of all persisted key bindings (including curve,
/// public key hex, and prehash policy metadata).
pub fn CustodyJournal::key_bindings(
  self : CustodyJournal,
) -> Array[PersistedKeyBinding] {
  let out : Array[PersistedKeyBinding] = []
  for meta in self.key_meta {
    out.push(meta)
  }
  out
}

///|
/// Returns `true` iff key material with cryptographic fingerprint `physical_key_hex`
/// has been permanently revoked in this durable journal (regardless of `key_id`).
pub fn CustodyJournal::is_physical_key_revoked(
  self : CustodyJournal,
  physical_key_hex : String,
) -> Bool {
  let canon = canonicalize_physical_hex_lossless(physical_key_hex)
  for rev_hex in self.revoked_physical_keys {
    if rev_hex == canon {
      return true
    }
  }
  for meta in self.key_meta {
    if meta.revoked &&
      canonicalize_physical_hex_lossless(meta.physical_key_hex) == canon {
      return true
    }
  }
  false
}

///|
/// Returns a defensive copy of all revoked physical key-material SHA-256 fingerprints.
pub fn CustodyJournal::revoked_physical_keys(
  self : CustodyJournal,
) -> Array[String] {
  self.revoked_physical_keys.copy()
}

///|
/// Returns the monotonic count of distinct revoked key-material fingerprints
/// recorded in this journal.
pub fn CustodyJournal::revocation_count(self : CustodyJournal) -> Int32 {
  let seen : Array[String] = []
  for rev_hex in self.revoked_physical_keys {
    let mut found = false
    for s in seen {
      if s == rev_hex {
        found = true
        break
      }
    }
    if !found {
      seen.push(rev_hex)
    }
  }
  for meta in self.key_meta {
    if meta.revoked {
      let canon = canonicalize_physical_hex_lossless(meta.physical_key_hex)
      let mut found = false
      for s in seen {
        if s == canon {
          found = true
          break
        }
      }
      if !found {
        seen.push(canon)
      }
    }
  }
  seen.length()
}

///|
/// Permanently records a key-material SHA-256 fingerprint as revoked in the
/// durable journal, propagating revocation to all matching key_id aliases.
pub fn CustodyJournal::revoke_physical_key(
  self : CustodyJournal,
  physical_key_hex : String,
) -> Unit raise CustodyError {
  let canon = match canonicalize_physical_hex_opt(physical_key_hex) {
    Some(c) => c
    None =>
      raise CustodyRejected(
        code=@crypto_types.InvalidEncoding,
        key_id="",
        request_id="",
        reason="invalid_physical_key_hex",
      )
  }
  self.invalidate_cached_snapshot()
  self.record_revoked_physical_key_internal(canon)
  self.journal_seq = self.journal_seq + 1UL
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
pub fn CustodyJournal::compaction_count(self : CustodyJournal) -> Int32 {
  self.compaction_count
}

///|
pub fn CustodyJournal::checkpoint_digest(
  self : CustodyJournal,
) -> @crypto_types.Digest32 {
  self.checkpoint_digest
}

///|
pub fn CustodyJournal::serialized_size_bytes(self : CustodyJournal) -> Int32 {
  self.export_framed_bytes().length()
}

///|
/// Configures the automatic compaction byte threshold enforced during `flush_to_sink`
/// (must be within `[512, 12 MiB]` so compaction always runs well before the 16 MiB native file cap).
pub fn CustodyJournal::set_compaction_threshold(
  self : CustodyJournal,
  threshold_bytes : Int32,
) -> Unit raise CustodyError {
  if threshold_bytes < 512 || threshold_bytes > 12 * 1024 * 1024 {
    raise CustodyRejected(
      code=@crypto_types.InvalidEncoding,
      key_id="",
      request_id="",
      reason="invalid_compaction_threshold_bytes",
    )
  }
  self.compaction_threshold_bytes = threshold_bytes
}

///|
fn CustodyJournal::is_nonce_epoch_superseded(
  self : CustodyJournal,
  nr : ReservedNonceRecord,
) -> Bool {
  for meta in self.key_meta {
    if meta.key_id == nr.key_id && meta.current_epoch > nr.key_epoch {
      return true
    }
  }
  false
}

///|
fn string_array_contains(arr : Array[String], target : String) -> Bool {
  for item in arr {
    if item == target {
      return true
    }
  }
  false
}

///|
fn CustodyJournal::compact_internal(
  self : CustodyJournal,
  advance_seq : Bool,
  max_settled_nonces : Int32,
) -> CompactionSummary {
  let next_seq = if advance_seq {
    self.journal_seq + 1UL
  } else {
    self.journal_seq
  }
  let fold = StringBuilder(capacity=512)
  fold.write_string("selune:custody:checkpoint:v3|")
  fold.write_string(self.lineage_id)
  fold.write_char('|')
  fold.write_string(self.checkpoint_digest.to_hex())
  fold.write_char('|')
  fold.write_string(next_seq.to_string())
  fold.write_char('\n')

  // 1. Retain ALL Pending and Unresolved entries; fold settled (Resolved/Rejected) into checkpoint.
  let kept_entries : Array[JournalRecord] = []
  let active_req_ids : Array[String] = []
  let mut pruned_entries = 0
  for e in self.entries {
    match e.outcome {
      @crypto_types.Pending | @crypto_types.Unresolved(_) => {
        kept_entries.push(e)
        active_req_ids.push(e.identity.request_id)
      }
      @crypto_types.Resolved(d) => {
        pruned_entries = pruned_entries + 1
        fold.write_string("PRUNE_REQ|")
        fold.write_string(e.identity.request_id)
        fold.write_char('|')
        fold.write_string(e.identity.intent_digest.to_hex())
        fold.write_char('|')
        fold.write_string(e.physical_key_hex)
        fold.write_char('|')
        fold.write_string(e.identity.key_epoch.to_string())
        fold.write_string("|RESOLVED|")
        fold.write_string(d.to_hex())
        match e.reconciliation {
          Some(attr) => {
            fold.write_char('|')
            fold.write_string(attr.operator_id)
            fold.write_char('|')
            fold.write_string(attr.fresh_recall_epoch.to_string())
            fold.write_char('|')
            fold.write_string(attr.reason)
          }
          None => ()
        }
        fold.write_char('\n')
      }
      @crypto_types.Rejected(code) => {
        pruned_entries = pruned_entries + 1
        fold.write_string("PRUNE_REQ|")
        fold.write_string(e.identity.request_id)
        fold.write_char('|')
        fold.write_string(e.identity.intent_digest.to_hex())
        fold.write_char('|')
        fold.write_string(e.physical_key_hex)
        fold.write_char('|')
        fold.write_string(e.identity.key_epoch.to_string())
        fold.write_string("|REJECTED|")
        fold.write_string(code.code().to_string())
        match e.reconciliation {
          Some(attr) => {
            fold.write_char('|')
            fold.write_string(attr.operator_id)
            fold.write_char('|')
            fold.write_string(attr.fresh_recall_epoch.to_string())
            fold.write_char('|')
            fold.write_string(attr.reason)
          }
          None => ()
        }
        fold.write_char('\n')
      }
    }
  }

  // 2. Retain ALL nonces tied to active Pending/Unresolved requests, plus active-epoch nonces
  //    (pruning revoked-key and superseded-epoch nonces, and trimming oldest settled nonces FIFO
  //    when `max_settled_nonces >= 0` is supplied for strict byte-budget enforcement).
  let mandatory_nonces : Array[ReservedNonceRecord] = []
  let active_settled_nonces : Array[ReservedNonceRecord] = []
  let mut pruned_nonces = 0
  for nr in self.reserved_nonces {
    if string_array_contains(active_req_ids, nr.request_id) {
      mandatory_nonces.push(nr)
    } else if self.is_physical_key_revoked(nr.physical_key_hex) ||
      self.is_nonce_epoch_superseded(nr) {
      pruned_nonces = pruned_nonces + 1
      fold.write_string("PRUNE_NONCE|")
      fold.write_string(nr.physical_key_hex)
      fold.write_char('|')
      fold.write_string(nr.key_epoch.to_string())
      fold.write_char('|')
      fold.write_string(nr.nonce_hex)
      fold.write_char('|')
      fold.write_string(nr.request_id)
      fold.write_char('\n')
    } else {
      active_settled_nonces.push(nr)
    }
  }
  let kept_nonces : Array[ReservedNonceRecord] = []
  for nr in mandatory_nonces {
    kept_nonces.push(nr)
  }
  let drop_settled_count = if max_settled_nonces >= 0 &&
    active_settled_nonces.length() > max_settled_nonces {
    active_settled_nonces.length() - max_settled_nonces
  } else {
    0
  }
  for i = 0; i < active_settled_nonces.length(); i = i + 1 {
    let nr = active_settled_nonces[i]
    if i < drop_settled_count {
      pruned_nonces = pruned_nonces + 1
      fold.write_string("PRUNE_NONCE|")
      fold.write_string(nr.physical_key_hex)
      fold.write_char('|')
      fold.write_string(nr.key_epoch.to_string())
      fold.write_char('|')
      fold.write_string(nr.nonce_hex)
      fold.write_char('|')
      fold.write_string(nr.request_id)
      fold.write_char('\n')
    } else {
      kept_nonces.push(nr)
    }
  }

  // 3. Bound chain_history to the latest `JOURNAL_MAX_CHAIN_HISTORY` records (ALWAYS preserving tip).
  let kept_chain : Array[ChainAnchorRecord] = []
  let mut pruned_chains = 0
  let drop_chain_count = if self.chain_history.length() >
    JOURNAL_MAX_CHAIN_HISTORY {
    self.chain_history.length() - JOURNAL_MAX_CHAIN_HISTORY
  } else {
    0
  }
  for i = 0; i < self.chain_history.length(); i = i + 1 {
    let c = self.chain_history[i]
    if i < drop_chain_count {
      pruned_chains = pruned_chains + 1
      fold.write_string("PRUNE_CHAIN|")
      fold.write_string(c.seq.to_string())
      fold.write_char('|')
      fold.write_string(c.snapshot_digest_hex)
      fold.write_char('\n')
    } else {
      kept_chain.push(c)
    }
  }

  self.entries.clear()
  for e in kept_entries {
    self.entries.push(e)
  }
  self.reserved_nonces.clear()
  for nr in kept_nonces {
    self.reserved_nonces.push(nr)
  }
  self.chain_history.clear()
  for c in kept_chain {
    self.chain_history.push(c)
  }
  self.compacted_entry_count = self.compacted_entry_count + pruned_entries
  self.compacted_nonce_count = self.compacted_nonce_count + pruned_nonces
  self.compacted_chain_count = self.compacted_chain_count + pruned_chains
  self.compaction_count = self.compaction_count + 1
  self.journal_seq = next_seq
  self.checkpoint_seq = next_seq
  self.checkpoint_digest = sha256_digest32(@utf8.encode(fold.to_string()))
  self.invalidate_cached_snapshot()

  {
    compaction_count: self.compaction_count,
    checkpoint_seq: self.checkpoint_seq,
    pruned_entries,
    pruned_nonces,
    pruned_chain_records: pruned_chains,
    retained_entries: self.entries.length(),
    retained_nonces: self.reserved_nonces.length(),
    retained_keys: self.key_meta.length(),
    retained_revocations: self.revocation_count(),
    checkpoint_digest: self.checkpoint_digest,
  }
}

///|
/// Deterministically compacts settled journal history into an authenticated `CHECKPOINT`
/// record while preserving 100% of `REVKEY` revocations, `PersistedKeyBinding` key metadata,
/// `high_water_seq`, lineage/chain-tip continuity, ALL `Pending`/`Unresolved` fences, and
/// active-epoch duplicate-reservation protection (`07-07`).
pub fn CustodyJournal::compact(
  self : CustodyJournal,
  max_settled_nonces~ : Int32 = -1,
) -> CompactionSummary {
  self.compact_internal(true, max_settled_nonces)
}

///|
fn is_ambiguous_journal_sink_error(err : CustodyError) -> Bool {
  match err {
    CustodyRejected(reason~, ..) =>
      reason.contains("ambiguous_") ||
      reason.contains("file_sink_fenced_ambiguous_commit") ||
      reason == "sink_readback_anchor_mismatch"
    IntentDigestMismatch(..) => false
  }
}

///|
/// Persist the current journal state to `sink` fail-closed and verify read-back anchor continuity.
/// Automatically compacts settled history well before the 16 MiB native file cap when the
/// serialized snapshot reaches `compaction_threshold_bytes`.
pub fn CustodyJournal::flush_to_sink(
  self : CustodyJournal,
  sink : &DurableJournalSink,
  key_id~ : String = "",
  request_id~ : String = "",
) -> Unit raise CustodyError {
  let mut bytes = @utf8.encode(self.build_next_snapshot_text())
  let mut pre_compact : CustodyJournal? = None
  if bytes.length() >= self.compaction_threshold_bytes {
    pre_compact = Some(self.clone_state())
    let _ = self.compact_internal(false, -1)
    bytes = @utf8.encode(self.build_next_snapshot_text())
    if bytes.length() >= self.compaction_threshold_bytes {
      let mut budget_cap = self.reserved_nonces.length() / 2
      while bytes.length() >= self.compaction_threshold_bytes && budget_cap >= 0 {
        let _ = self.compact_internal(false, budget_cap)
        bytes = @utf8.encode(self.build_next_snapshot_text())
        if budget_cap == 0 {
          break
        }
        budget_cap = budget_cap / 2
      }
    }
  }
  let seq = self.sequence_u64()
  let digest = sha256_digest32(bytes)
  match sink.persist_snapshot(bytes, seq) {
    Ok(_) => ()
    Err(err) => {
      if !is_ambiguous_journal_sink_error(err) {
        match pre_compact {
          Some(saved_state) => self.restore_state(saved_state)
          None => ()
        }
      }
      raise err
    }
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
/// Cross-checks the external anti-rollback anchor via `sink.read_anchor()` and fails closed
/// on any rollback, missing journal, truncation, or chain-head divergence.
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
  let res : Result[CustodyJournal, CustodyError] = Ok(
    CustodyJournal::import_framed_bytes_authenticated(
      raw,
      auth_key,
      expected_anchor=anchor,
      min_high_water_seq=sink.high_water_sequence(),
    ),
  ) catch {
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
  } else {
    let need_anchor_sync = match anchor {
      Some(a) => journal.sequence_u64() > a.high_water_seq
      None => false
    }
    if need_anchor_sync {
      let seq = journal.sequence_u64()
      let digest = sha256_digest32(raw)
      match sink.persist_snapshot(raw, seq) {
        Ok(_) => ()
        Err(err) => raise err
      }
      let expected : DurableAnchor = {
        lineage_id: journal.lineage_id(),
        high_water_seq: seq,
        last_snapshot_digest: digest,
      }
      match sink.read_anchor() {
        Ok(Some(actual)) if actual == expected => ()
        Ok(_) =>
          raise CustodyRejected(
            code=@crypto_types.UnresolvedProviderOutcome,
            key_id="",
            request_id="",
            reason="sink_readback_anchor_mismatch",
          )
        Err(err) => raise err
      }
    }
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
  let canon_phys = canonicalize_physical_hex_lossless(physical_key_hex)
  let phys_already_revoked = self.is_physical_key_revoked(canon_phys)
  let effective_revoked = revoked || phys_already_revoked
  if effective_revoked {
    self.record_revoked_physical_key_internal(canon_phys)
  }
  for i = 0; i < self.key_meta.length(); i = i + 1 {
    if self.key_meta[i].key_id == key_id {
      let merged_revoked = self.key_meta[i].revoked || effective_revoked
      let merged_epoch = if current_epoch > self.key_meta[i].current_epoch {
        current_epoch
      } else {
        self.key_meta[i].current_epoch
      }
      let prev_phys = canonicalize_physical_hex_lossless(
        self.key_meta[i].physical_key_hex,
      )
      if merged_revoked {
        self.record_revoked_physical_key_internal(canon_phys)
        if prev_phys != canon_phys {
          self.record_revoked_physical_key_internal(prev_phys)
        }
      }
      self.key_meta[i] = {
        key_id,
        physical_key_hex: canon_phys,
        current_epoch: merged_epoch,
        revoked: merged_revoked,
        curve: self.key_meta[i].curve,
        public_key_hex: if prev_phys == canon_phys {
          self.key_meta[i].public_key_hex
        } else {
          None
        },
        allow_prehashed: self.key_meta[i].allow_prehashed,
      }
      self.journal_seq = self.journal_seq + 1UL
      return
    }
  }
  self.key_meta.push({
    key_id,
    physical_key_hex: canon_phys,
    current_epoch,
    revoked: effective_revoked,
    curve: None,
    public_key_hex: None,
    allow_prehashed: None,
  })
  self.journal_seq = self.journal_seq + 1UL
}

///|
/// Additive durable key-metadata helper persisting `curve`, canonical `public_key_hex`,
/// and per-key `allow_prehashed` policy alongside `PersistedKeyMeta`.
/// Enforces fail-closed immutability across aliases/reloads for the same physical key
/// and rejects re-importing revoked key material under any `key_id`.
pub fn CustodyJournal::upsert_key_meta_with_binding(
  self : CustodyJournal,
  key_id : String,
  physical_key_hex : String,
  current_epoch : Int64,
  revoked : Bool,
  curve~ : String? = None,
  public_key_hex~ : String? = None,
  allow_prehashed~ : Bool? = None,
) -> Unit raise CustodyError {
  if key_id.length() == 0 || contains_wire_delimiter(key_id) {
    raise CustodyRejected(
      code=@crypto_types.InvalidEncoding,
      key_id~,
      request_id="",
      reason="invalid_key_id",
    )
  }
  if current_epoch <= 0L {
    raise CustodyRejected(
      code=@crypto_types.InvalidEncoding,
      key_id~,
      request_id="",
      reason="invalid_key_epoch",
    )
  }
  let canon_phys = match canonicalize_physical_hex_opt(physical_key_hex) {
    Some(c) => c
    None =>
      raise CustodyRejected(
        code=@crypto_types.InvalidEncoding,
        key_id~,
        request_id="",
        reason="invalid_physical_key_hex",
      )
  }
  let valid_curve : String? = match curve {
    None => None
    Some(c) =>
      if c.length() == 0 || c == "-" || contains_wire_delimiter(c) {
        raise CustodyRejected(
          code=@crypto_types.InvalidEncoding,
          key_id~,
          request_id="",
          reason="invalid_key_meta_curve",
        )
      } else {
        Some(c)
      }
  }
  let valid_pk : String? = match public_key_hex {
    None => None
    Some(pk) =>
      match canonicalize_hex_bytes_opt(pk) {
        Some(c) => Some(c)
        None =>
          raise CustodyRejected(
            code=@crypto_types.InvalidEncoding,
            key_id~,
            request_id="",
            reason="invalid_key_meta_public_key_hex",
          )
      }
  }

  // Enforce physical-key revocation before allowing non-revoked upsert under any key_id.
  if !revoked && self.is_physical_key_revoked(canon_phys) {
    raise CustodyRejected(
      code=@crypto_types.RevokedKey,
      key_id~,
      request_id="",
      reason="key_material_revoked_in_durable_journal",
    )
  }

  // Check immutability invariants against any existing record sharing `canon_phys`.
  let mut inherited_curve = valid_curve
  let mut inherited_pk = valid_pk
  let mut inherited_prehash = allow_prehashed
  for m in self.key_meta {
    if canonicalize_physical_hex_lossless(m.physical_key_hex) == canon_phys {
      match (m.curve, inherited_curve) {
        (Some(ec), Some(nc)) if ec != nc =>
          raise CustodyRejected(
            code=@crypto_types.ConflictDetected,
            key_id~,
            request_id="",
            reason="persisted_key_curve_mismatch",
          )
        (Some(ec), None) => inherited_curve = Some(ec)
        _ => ()
      }
      match (m.public_key_hex, inherited_pk) {
        (Some(epk), Some(npk)) if !ct_equal_bytes_internal(
            @utf8.encode(epk),
            @utf8.encode(npk),
          ) =>
          raise CustodyRejected(
            code=@crypto_types.ConflictDetected,
            key_id~,
            request_id="",
            reason="persisted_public_key_mismatch",
          )
        (Some(epk), None) => inherited_pk = Some(epk)
        _ => ()
      }
      match (m.allow_prehashed, inherited_prehash) {
        (Some(eap), Some(nap)) if eap != nap =>
          raise CustodyRejected(
            code=@crypto_types.ForbiddenCapability,
            key_id~,
            request_id="",
            reason="persisted_prehash_policy_mismatch",
          )
        (Some(eap), None) => inherited_prehash = Some(eap)
        _ => ()
      }
    }
  }

  let mut existing_idx = -1
  for i = 0; i < self.key_meta.length(); i = i + 1 {
    if self.key_meta[i].key_id == key_id {
      existing_idx = i
      break
    }
  }
  if existing_idx >= 0 {
    let cur = self.key_meta[existing_idx]
    if !revoked && cur.revoked {
      raise CustodyRejected(
        code=@crypto_types.RevokedKey,
        key_id~,
        request_id="",
        reason="key_revoked_in_durable_journal",
      )
    }
    if current_epoch < cur.current_epoch {
      raise CustodyRejected(
        code=@crypto_types.StaleKeyHandle,
        key_id~,
        request_id="",
        reason="key_epoch_older_than_durable_journal",
      )
    }
    let prev_phys = canonicalize_physical_hex_lossless(cur.physical_key_hex)
    let merged_revoked = cur.revoked || revoked
    let final_curve = match (cur.curve, inherited_curve) {
      (Some(ec), Some(nc)) => {
        if ec != nc {
          raise CustodyRejected(
            code=@crypto_types.ConflictDetected,
            key_id~,
            request_id="",
            reason="persisted_key_curve_mismatch",
          )
        }
        Some(ec)
      }
      (Some(ec), None) => Some(ec)
      (None, Some(nc)) => Some(nc)
      (None, None) => None
    }
    let final_prehash = match (cur.allow_prehashed, inherited_prehash) {
      (Some(eap), Some(nap)) => {
        if eap != nap {
          raise CustodyRejected(
            code=@crypto_types.ForbiddenCapability,
            key_id~,
            request_id="",
            reason="persisted_prehash_policy_mismatch",
          )
        }
        Some(eap)
      }
      (Some(eap), None) => Some(eap)
      (None, Some(nap)) => Some(nap)
      (None, None) => None
    }
    let final_pk = if prev_phys == canon_phys {
      match (cur.public_key_hex, inherited_pk) {
        (Some(epk), Some(npk)) => {
          if !ct_equal_bytes_internal(@utf8.encode(epk), @utf8.encode(npk)) {
            raise CustodyRejected(
              code=@crypto_types.ConflictDetected,
              key_id~,
              request_id="",
              reason="persisted_public_key_mismatch",
            )
          }
          Some(epk)
        }
        (Some(epk), None) => Some(epk)
        (None, Some(npk)) => Some(npk)
        (None, None) => None
      }
    } else {
      inherited_pk
    }
    self.invalidate_cached_snapshot()
    if merged_revoked {
      self.record_revoked_physical_key_internal(canon_phys)
      if prev_phys != canon_phys {
        self.record_revoked_physical_key_internal(prev_phys)
      }
    }
    self.key_meta[existing_idx] = {
      key_id,
      physical_key_hex: canon_phys,
      current_epoch,
      revoked: merged_revoked,
      curve: final_curve,
      public_key_hex: final_pk,
      allow_prehashed: final_prehash,
    }
    self.journal_seq = self.journal_seq + 1UL
    return
  }

  self.invalidate_cached_snapshot()
  if revoked {
    self.record_revoked_physical_key_internal(canon_phys)
  }
  self.key_meta.push({
    key_id,
    physical_key_hex: canon_phys,
    current_epoch,
    revoked,
    curve: inherited_curve,
    public_key_hex: inherited_pk,
    allow_prehashed: inherited_prehash,
  })
  self.journal_seq = self.journal_seq + 1UL
}

///|
/// Verifies fail-closed on custody reload that `(key_id, physical_key_hex)` is
/// active (not revoked) and matches its durably persisted `curve`, canonical
/// `public_key_hex`, and `allow_prehashed` policy across restarts.
pub fn CustodyJournal::verify_key_reload_binding(
  self : CustodyJournal,
  key_id : String,
  physical_key_hex : String,
  curve : String,
  public_key_hex : String,
  allow_prehashed : Bool,
) -> PersistedKeyBinding raise CustodyError {
  if key_id.length() == 0 || contains_wire_delimiter(key_id) {
    raise CustodyRejected(
      code=@crypto_types.InvalidEncoding,
      key_id~,
      request_id="",
      reason="invalid_key_id",
    )
  }
  if curve.length() == 0 || curve == "-" || contains_wire_delimiter(curve) {
    raise CustodyRejected(
      code=@crypto_types.InvalidEncoding,
      key_id~,
      request_id="",
      reason="invalid_key_meta_curve",
    )
  }
  let canon_phys = match canonicalize_physical_hex_opt(physical_key_hex) {
    Some(c) => c
    None =>
      raise CustodyRejected(
        code=@crypto_types.InvalidEncoding,
        key_id~,
        request_id="",
        reason="invalid_physical_key_hex",
      )
  }
  let canon_pk = match canonicalize_hex_bytes_opt(public_key_hex) {
    Some(c) => c
    None =>
      raise CustodyRejected(
        code=@crypto_types.InvalidEncoding,
        key_id~,
        request_id="",
        reason="invalid_key_meta_public_key_hex",
      )
  }
  if self.is_physical_key_revoked(canon_phys) {
    raise CustodyRejected(
      code=@crypto_types.RevokedKey,
      key_id~,
      request_id="",
      reason="key_material_revoked_in_durable_journal",
    )
  }
  let record = match self.lookup_key_binding(key_id) {
    Some(meta) => {
      if meta.revoked {
        raise CustodyRejected(
          code=@crypto_types.RevokedKey,
          key_id~,
          request_id="",
          reason="key_revoked_in_durable_journal",
        )
      }
      if canonicalize_physical_hex_lossless(meta.physical_key_hex) != canon_phys {
        raise CustodyRejected(
          code=@crypto_types.ConflictDetected,
          key_id~,
          request_id="",
          reason="reload_physical_key_mismatch",
        )
      }
      meta
    }
    None => {
      let by_phys = self.lookup_key_binding_by_physical_key(canon_phys)
      if by_phys.is_empty() {
        raise CustodyRejected(
          code=@crypto_types.InvalidEncoding,
          key_id~,
          request_id="",
          reason="persisted_key_binding_not_found",
        )
      }
      for m in by_phys {
        if m.revoked {
          raise CustodyRejected(
            code=@crypto_types.RevokedKey,
            key_id~,
            request_id="",
            reason="key_material_revoked_in_durable_journal",
          )
        }
      }
      by_phys[0]
    }
  }
  match record.curve {
    Some(persisted_curve) =>
      if persisted_curve != curve {
        raise CustodyRejected(
          code=@crypto_types.ConflictDetected,
          key_id~,
          request_id="",
          reason="reload_curve_mismatch",
        )
      }
    None =>
      raise CustodyRejected(
        code=@crypto_types.BoundaryMismatch,
        key_id~,
        request_id="",
        reason="missing_persisted_curve_binding",
      )
  }
  match record.public_key_hex {
    Some(persisted_pk) =>
      if !ct_equal_bytes_internal(
          @utf8.encode(persisted_pk),
          @utf8.encode(canon_pk),
        ) {
        raise CustodyRejected(
          code=@crypto_types.ConflictDetected,
          key_id~,
          request_id="",
          reason="reload_public_key_mismatch",
        )
      }
    None =>
      raise CustodyRejected(
        code=@crypto_types.BoundaryMismatch,
        key_id~,
        request_id="",
        reason="missing_persisted_public_key_binding",
      )
  }
  match record.allow_prehashed {
    Some(persisted_prehash) =>
      if persisted_prehash != allow_prehashed {
        raise CustodyRejected(
          code=@crypto_types.ForbiddenCapability,
          key_id~,
          request_id="",
          reason="reload_prehash_policy_mismatch",
        )
      }
    None =>
      raise CustodyRejected(
        code=@crypto_types.BoundaryMismatch,
        key_id~,
        request_id="",
        reason="missing_persisted_prehash_policy",
      )
  }
  record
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
pub fn CustodyJournal::unresolved_count(self : CustodyJournal) -> Int32 {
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
) -> Int32 {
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
  let canon_nonce : @crypto_types.NonceIdentity = {
    ..nonce,
    nonce_hex: canon_hex,
  }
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
    Some(n) =>
      Some(self.reserve_nonce(physical_key_hex, n, identity.request_id))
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
    reconciliation: None,
  })
  self.journal_seq = self.journal_seq + 1UL
}

///|
fn has_non_whitespace_text(s : String) -> Bool {
  for ch in s {
    if ch != ' ' && ch != '\t' && ch != '\n' && ch != '\r' {
      return true
    }
  }
  false
}

///|
fn CustodyJournal::update_entry(
  self : CustodyJournal,
  request_id : String,
  outcome : @crypto_types.ProviderOutcome,
  dispatched : Bool,
  reconciliation~ : ReconciliationAttribution? = None,
) -> JournalRecord raise CustodyError {
  for i = 0; i < self.entries.length(); i = i + 1 {
    if self.entries[i].identity.request_id == request_id {
      let cur = self.entries[i]
      let next_rec = match reconciliation {
        Some(attr) => Some(attr)
        None => cur.reconciliation
      }
      let updated : JournalRecord = {
        ..cur,
        outcome,
        dispatched: cur.dispatched || dispatched,
        reconciliation: next_rec,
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
/// Return the highest holder-transfer or entry holder epoch observed by this journal (`D2`).
pub fn CustodyJournal::current_holder_epoch(self : CustodyJournal) -> Int64 {
  let mut max_ep = self.holder_transfer_epoch
  for e in self.entries {
    if e.holder_epoch > max_ep {
      max_ep = e.holder_epoch
    }
  }
  max_ep
}

///|
/// Issue a lineage- and MAC-authenticated operator credential for reconciling
/// `Unresolved` entries on this journal (`D2`).
pub fn CustodyJournal::issue_reconciliation_credential(
  self : CustodyJournal,
  operator_id : String,
) -> ReconciliationCredential raise CustodyError {
  if !has_non_whitespace_text(operator_id) {
    raise CustodyRejected(
      code=@crypto_types.ForbiddenCapability,
      key_id="",
      request_id="",
      reason="reconciliation_requires_operator_identity",
    )
  }
  if contains_wire_delimiter(operator_id) {
    raise CustodyRejected(
      code=@crypto_types.InvalidEncoding,
      key_id="",
      request_id="",
      reason="invalid_reconciliation_operator_id_chars",
    )
  }
  let credential_mac_hex = compute_reconciliation_credential_mac_hex(
    self.auth_key,
    self.lineage_id,
    operator_id,
  )
  { operator_id, lineage_id: self.lineage_id, credential_mac_hex }
}

///|
/// Record a monotonic holder-transfer epoch and mint an authenticated
/// `HolderTransferRecord` bound to this journal's lineage and MAC key (`D2`).
/// Rejects non-positive epochs (`InvalidEncoding`) and epoch regression below
/// `current_holder_epoch()` (`StaleTicket`).
pub fn CustodyJournal::record_holder_transfer(
  self : CustodyJournal,
  transfer_epoch : Int64,
) -> HolderTransferRecord raise CustodyError {
  if transfer_epoch <= 0L {
    raise CustodyRejected(
      code=@crypto_types.InvalidEncoding,
      key_id="",
      request_id="",
      reason="invalid_holder_transfer_epoch",
    )
  }
  let floor_ep = self.current_holder_epoch()
  if transfer_epoch < floor_ep {
    raise CustodyRejected(
      code=@crypto_types.StaleTicket,
      key_id="",
      request_id="",
      reason="holder_transfer_epoch_regression",
    )
  }
  self.holder_transfer_epoch = transfer_epoch
  let transfer_mac_hex = compute_holder_transfer_mac_hex(
    self.auth_key,
    self.lineage_id,
    transfer_epoch,
  )
  { lineage_id: self.lineage_id, transfer_epoch, transfer_mac_hex }
}

///|
/// Explicitly reconciles a persisted `Unresolved` post-dispatch outcome.
/// Validates operator identity, reconciliation reason, cryptographic lineage & MAC
/// binding of the `ReconciliationAuthority`, and holder-transfer recall fencing,
/// and durably records `ReconciliationAttribution` (`operator_id`, `fresh_recall_epoch`,
/// `reason`) inside the committed `JournalRecord` (`07-09`, `D2`).
pub fn CustodyJournal::reconcile_unresolved(
  self : CustodyJournal,
  request_id : String,
  decision : ReconciliationDecision,
  authority : ReconciliationAuthority,
) -> JournalRecord raise CustodyError {
  if !has_non_whitespace_text(authority.operator_id) {
    raise CustodyRejected(
      code=@crypto_types.ForbiddenCapability,
      key_id="",
      request_id~,
      reason="reconciliation_requires_operator_identity",
    )
  }
  if contains_wire_delimiter(authority.operator_id) {
    raise CustodyRejected(
      code=@crypto_types.InvalidEncoding,
      key_id="",
      request_id~,
      reason="invalid_reconciliation_operator_id_chars",
    )
  }
  if !has_non_whitespace_text(authority.reason) ||
    contains_wire_delimiter(authority.reason) {
    raise CustodyRejected(
      code=@crypto_types.InvalidEncoding,
      key_id="",
      request_id~,
      reason="reconciliation_requires_valid_reason",
    )
  }
  if authority.lineage_id != self.lineage_id {
    raise CustodyRejected(
      code=@crypto_types.UnauthorizedOperation,
      key_id="",
      request_id~,
      reason="reconciliation_authority_lineage_mismatch",
    )
  }
  let expected_cred_mac = compute_reconciliation_credential_mac_hex(
    self.auth_key,
    self.lineage_id,
    authority.operator_id,
  )
  let expected_transfer_mac = compute_holder_transfer_mac_hex(
    self.auth_key,
    self.lineage_id,
    authority.fresh_recall_epoch,
  )
  if !ct_equal_bytes_internal(
      @utf8.encode(authority.credential_mac_hex),
      @utf8.encode(expected_cred_mac),
    ) ||
    !ct_equal_bytes_internal(
      @utf8.encode(authority.transfer_mac_hex),
      @utf8.encode(expected_transfer_mac),
    ) {
    raise CustodyRejected(
      code=@crypto_types.UnauthorizedOperation,
      key_id="",
      request_id~,
      reason="reconciliation_authority_mac_invalid",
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
  let attribution : ReconciliationAttribution = {
    operator_id: authority.operator_id,
    fresh_recall_epoch: authority.fresh_recall_epoch,
    reason: authority.reason,
  }
  match decision {
    ConfirmResolved(digest) =>
      self.update_entry(
        request_id,
        @crypto_types.Resolved(digest),
        true,
        reconciliation=Some(attribution),
      )
    ConfirmAborted(code) =>
      self.update_entry(
        request_id,
        @crypto_types.Rejected(code),
        true,
        reconciliation=Some(attribution),
      )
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
fn err_code_from_int(n : Int32) -> @crypto_types.ProtocolErrorCode? {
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
fn parse_count_strict(s : String) -> Int32? {
  match parse_uint64_strict(s) {
    Some(v) if v <= 1000000UL => Some(v.to_int())
    _ => None
  }
}

///|
fn extract_snapshot_anchor_meta(raw : Bytes) -> SnapshotAnchorMeta? {
  let decoded = @utf8.decode(raw) catch { _ => return None }
  let lines = split_by_char(decoded, '\n')
  if lines.length() < 3 {
    return None
  }
  let hdr = split_by_char(lines[0], '|')
  if (hdr.length() != 10 && hdr.length() != 11 && hdr.length() != 12) ||
    hdr[0] != "SELUNE_CUSTODY_JOURNAL_V3" ||
    hdr[1] != "3" {
    return None
  }
  if digest32_from_hex(hdr[2]) is None {
    return None
  }
  let seq = match parse_uint64_strict(hdr[3]) {
    Some(v) => v
    None => return None
  }
  let revoked_phys : Array[String] = []
  let chain_ancestors : Array[ChainAnchorRecord] = []
  for i = 1; i < lines.length(); i = i + 1 {
    let line = lines[i]
    if line.length() == 0 {
      continue
    }
    let parts = split_by_char(line, '|')
    if parts.is_empty() {
      continue
    }
    match parts[0] {
      "KEY" =>
        if (parts.length() == 5 || parts.length() == 8) && parts[4] == "1" {
          let canon = canonicalize_physical_hex_lossless(parts[2])
          let mut seen = false
          for r in revoked_phys {
            if r == canon {
              seen = true
              break
            }
          }
          if !seen {
            revoked_phys.push(canon)
          }
        }
      "REVKEY" =>
        if parts.length() == 2 {
          match canonicalize_physical_hex_opt(parts[1]) {
            Some(canon) => {
              let mut seen = false
              for r in revoked_phys {
                if r == canon {
                  seen = true
                  break
                }
              }
              if !seen {
                revoked_phys.push(canon)
              }
            }
            None => return None
          }
        }
      "CHAIN" =>
        if parts.length() == 3 {
          let c_seq = match parse_uint64_strict(parts[1]) {
            Some(v) => v
            None => return None
          }
          let c_hex = match canonicalize_physical_hex_opt(parts[2]) {
            Some(h) => h
            None => return None
          }
          chain_ancestors.push({ seq: c_seq, snapshot_digest_hex: c_hex, })
        }
      _ => ()
    }
  }
  Some({
    anchor: {
      lineage_id: hdr[2],
      high_water_seq: seq,
      last_snapshot_digest: sha256_digest32(raw),
    },
    revocation_count: revoked_phys.length(),
    chain_ancestors,
  })
}

///|
fn extract_anchor_from_snapshot_bytes(raw : Bytes) -> DurableAnchor? {
  match extract_snapshot_anchor_meta(raw) {
    Some(meta) => Some(meta.anchor)
    None => None
  }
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
  let revkey_count = self.revoked_physical_keys.length()
  let checkpoint_count = if self.compaction_count > 0 { 1 } else { 0 }
  let total_entries = key_count +
    nonce_count +
    req_count +
    chain_count +
    revkey_count +
    checkpoint_count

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
  if checkpoint_count > 0 {
    body.write_char('|')
    body.write_string(revkey_count.to_string())
    body.write_char('|')
    body.write_string(checkpoint_count.to_string())
  } else if revkey_count > 0 {
    body.write_char('|')
    body.write_string(revkey_count.to_string())
  }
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
    match (meta.curve, meta.public_key_hex, meta.allow_prehashed) {
      (None, None, None) => ()
      _ => {
        body.write_char('|')
        match meta.curve {
          Some(c) => body.write_string(sanitize_wire_field(c))
          None => body.write_string("-")
        }
        body.write_char('|')
        match meta.public_key_hex {
          Some(pk) => body.write_string(pk)
          None => body.write_string("-")
        }
        body.write_char('|')
        match meta.allow_prehashed {
          Some(true) => body.write_string("1")
          Some(false) => body.write_string("0")
          None => body.write_string("-")
        }
      }
    }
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
    match e.reconciliation {
      Some(attr) => {
        body.write_char('|')
        body.write_string(sanitize_wire_field(attr.operator_id))
        body.write_char('|')
        body.write_string(attr.fresh_recall_epoch.to_string())
        body.write_char('|')
        body.write_string(sanitize_wire_field(attr.reason))
      }
      None => ()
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
  for rev_hex in self.revoked_physical_keys {
    body.write_string("REVKEY|")
    body.write_string(rev_hex)
    body.write_char('\n')
  }
  if self.compaction_count > 0 {
    body.write_string("CHECKPOINT|")
    body.write_string(self.compaction_count.to_string())
    body.write_char('|')
    body.write_string(self.checkpoint_seq.to_string())
    body.write_char('|')
    body.write_string(self.compacted_entry_count.to_string())
    body.write_char('|')
    body.write_string(self.compacted_nonce_count.to_string())
    body.write_char('|')
    body.write_string(self.compacted_chain_count.to_string())
    body.write_char('|')
    body.write_string(self.checkpoint_digest.to_hex())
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
  @utf8.decode(bytes) catch {
    _ => self.build_next_snapshot_text()
  }
}

///|
/// Restores a standalone V3 framed snapshot authenticated by a 32-byte non-zero `auth_seed`.
pub fn CustodyJournal::import_framed_bytes(
  raw : Bytes,
  auth_seed : Bytes,
  min_high_water_seq~ : UInt64 = 0UL,
) -> CustodyJournal raise CustodyError {
  let auth_key = derive_standalone_journal_auth_key(auth_seed)
  let res : Result[CustodyJournal, CustodyError] = Ok(
    CustodyJournal::import_framed_bytes_authenticated(
      raw,
      auth_key,
      expected_anchor=None,
      min_high_water_seq~,
    ),
  ) catch {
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
  expected_anchor~ : DurableAnchor? = None,
  min_high_water_seq~ : UInt64 = 0UL,
) -> CustodyJournal raise CustodyError {
  let decoded = @utf8.decode(raw) catch {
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
  if (hdr.length() != 10 && hdr.length() != 11 && hdr.length() != 12) ||
    hdr[0] != "SELUNE_CUSTODY_JOURNAL_V3" ||
    hdr[1] != "3" {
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
  let (expected_revkeys, expected_checkpoints, expected_total) : (
    Int32,
    Int32,
    Int32,
  ) = if hdr.length() == 12 {
    let rk = match parse_count_strict(hdr[9]) {
      Some(v) => v
      None =>
        raise CustodyRejected(
          code=@crypto_types.InvalidEncoding,
          key_id="",
          request_id="",
          reason="invalid_header_revoked_key_count",
        )
    }
    let cp = match parse_count_strict(hdr[10]) {
      Some(v) if v <= 1 => v
      _ =>
        raise CustodyRejected(
          code=@crypto_types.InvalidEncoding,
          key_id="",
          request_id="",
          reason="invalid_header_checkpoint_count",
        )
    }
    let tot = match parse_count_strict(hdr[11]) {
      Some(v) => v
      None =>
        raise CustodyRejected(
          code=@crypto_types.InvalidEncoding,
          key_id="",
          request_id="",
          reason="invalid_header_total_count",
        )
    }
    (rk, cp, tot)
  } else if hdr.length() == 11 {
    let rk = match parse_count_strict(hdr[9]) {
      Some(v) => v
      None =>
        raise CustodyRejected(
          code=@crypto_types.InvalidEncoding,
          key_id="",
          request_id="",
          reason="invalid_header_revoked_key_count",
        )
    }
    let tot = match parse_count_strict(hdr[10]) {
      Some(v) => v
      None =>
        raise CustodyRejected(
          code=@crypto_types.InvalidEncoding,
          key_id="",
          request_id="",
          reason="invalid_header_total_count",
        )
    }
    (rk, 0, tot)
  } else {
    let tot = match parse_count_strict(hdr[9]) {
      Some(v) => v
      None =>
        raise CustodyRejected(
          code=@crypto_types.InvalidEncoding,
          key_id="",
          request_id="",
          reason="invalid_header_total_count",
        )
    }
    (0, 0, tot)
  }
  if expected_keys +
    expected_nonces +
    expected_reqs +
    expected_chain +
    expected_revkeys +
    expected_checkpoints !=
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
  if end_parts.length() != 3 || end_parts[0] != "END_SELUNE_CUSTODY_JOURNAL_V3" {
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
  let mut parsed_revkeys = 0
  let mut parsed_checkpoints = 0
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
        if parts.length() != 5 && parts.length() != 8 {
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
        let canon_phys = match canonicalize_physical_hex_opt(parts[2]) {
          Some(c) => c
          None =>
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
        let (curve, public_key_hex, allow_prehashed) : (String?, String?, Bool?) = if parts.length() ==
          8 {
          let c = if parts[5] == "-" {
            None
          } else if parts[5].length() == 0 || contains_wire_delimiter(parts[5]) {
            raise CustodyRejected(
              code=@crypto_types.InvalidEncoding,
              key_id=parts[1],
              request_id="",
              reason="invalid_key_meta_curve",
            )
          } else {
            Some(parts[5])
          }
          let pk = if parts[6] == "-" {
            None
          } else {
            match canonicalize_hex_bytes_opt(parts[6]) {
              Some(canon_pk) => Some(canon_pk)
              None =>
                raise CustodyRejected(
                  code=@crypto_types.InvalidEncoding,
                  key_id=parts[1],
                  request_id="",
                  reason="invalid_key_meta_public_key_hex",
                )
            }
          }
          let ap = match parts[7] {
            "-" => None
            "1" => Some(true)
            "0" => Some(false)
            _ =>
              raise CustodyRejected(
                code=@crypto_types.InvalidEncoding,
                key_id=parts[1],
                request_id="",
                reason="invalid_key_meta_allow_prehashed",
              )
          }
          (c, pk, ap)
        } else {
          (None, None, None)
        }
        j.key_meta.push({
          key_id: parts[1],
          physical_key_hex: canon_phys,
          current_epoch: ep,
          revoked: rev,
          curve,
          public_key_hex,
          allow_prehashed,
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
        if parts.length() != 13 && parts.length() != 16 {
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
          Some({ key_id, key_epoch, nonce_hex: canon_hex, })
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
        let reconciliation : ReconciliationAttribution? = if parts.length() == 16 {
          let op_id = parts[13]
          if !has_non_whitespace_text(op_id) || contains_wire_delimiter(op_id) {
            raise CustodyRejected(
              code=@crypto_types.InvalidEncoding,
              key_id~,
              request_id=req_id,
              reason="invalid_reconciliation_operator_id",
            )
          }
          let rec_epoch = match parse_int64_strict(parts[14]) {
            Some(v) if v >= holder_epoch => v
            _ =>
              raise CustodyRejected(
                code=@crypto_types.InvalidEncoding,
                key_id~,
                request_id=req_id,
                reason="invalid_reconciliation_recall_epoch",
              )
          }
          let rec_reason = parts[15]
          if !has_non_whitespace_text(rec_reason) ||
            contains_wire_delimiter(rec_reason) {
            raise CustodyRejected(
              code=@crypto_types.InvalidEncoding,
              key_id~,
              request_id=req_id,
              reason="invalid_reconciliation_reason",
            )
          }
          match outcome {
            @crypto_types.Resolved(_) | @crypto_types.Rejected(_) =>
              Some({
                operator_id: op_id,
                fresh_recall_epoch: rec_epoch,
                reason: rec_reason,
              })
            _ =>
              raise CustodyRejected(
                code=@crypto_types.InvalidEncoding,
                key_id~,
                request_id=req_id,
                reason="reconciliation_attribution_on_non_settled_outcome",
              )
          }
        } else {
          None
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
          reconciliation,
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
        j.chain_history.push({ seq: c_seq, snapshot_digest_hex: parts[2], })
      }
      "REVKEY" => {
        if parts.length() != 2 {
          raise CustodyRejected(
            code=@crypto_types.InvalidEncoding,
            key_id="",
            request_id="",
            reason="malformed_revoked_physical_key_record",
          )
        }
        let canon_rev = match canonicalize_physical_hex_opt(parts[1]) {
          Some(c) => c
          None =>
            raise CustodyRejected(
              code=@crypto_types.InvalidEncoding,
              key_id="",
              request_id="",
              reason="invalid_revoked_physical_key_hex",
            )
        }
        for existing in j.revoked_physical_keys {
          if existing == canon_rev {
            raise CustodyRejected(
              code=@crypto_types.ConflictDetected,
              key_id="",
              request_id="",
              reason="duplicate_revoked_physical_key_in_snapshot",
            )
          }
        }
        j.revoked_physical_keys.push(canon_rev)
        parsed_revkeys = parsed_revkeys + 1
      }
      "CHECKPOINT" => {
        if parts.length() != 7 {
          raise CustodyRejected(
            code=@crypto_types.InvalidEncoding,
            key_id="",
            request_id="",
            reason="malformed_checkpoint_record",
          )
        }
        if parsed_checkpoints >= 1 {
          raise CustodyRejected(
            code=@crypto_types.ConflictDetected,
            key_id="",
            request_id="",
            reason="duplicate_checkpoint_record_in_snapshot",
          )
        }
        let cp_count = match parse_count_strict(parts[1]) {
          Some(v) if v > 0 => v
          _ =>
            raise CustodyRejected(
              code=@crypto_types.InvalidEncoding,
              key_id="",
              request_id="",
              reason="invalid_checkpoint_compaction_count",
            )
        }
        let cp_seq = match parse_uint64_strict(parts[2]) {
          Some(v) if v <= seq => v
          _ =>
            raise CustodyRejected(
              code=@crypto_types.InvalidEncoding,
              key_id="",
              request_id="",
              reason="invalid_checkpoint_seq",
            )
        }
        let cp_reqs = match parse_count_strict(parts[3]) {
          Some(v) => v
          None =>
            raise CustodyRejected(
              code=@crypto_types.InvalidEncoding,
              key_id="",
              request_id="",
              reason="invalid_checkpoint_pruned_reqs",
            )
        }
        let cp_nonces = match parse_count_strict(parts[4]) {
          Some(v) => v
          None =>
            raise CustodyRejected(
              code=@crypto_types.InvalidEncoding,
              key_id="",
              request_id="",
              reason="invalid_checkpoint_pruned_nonces",
            )
        }
        let cp_chains = match parse_count_strict(parts[5]) {
          Some(v) => v
          None =>
            raise CustodyRejected(
              code=@crypto_types.InvalidEncoding,
              key_id="",
              request_id="",
              reason="invalid_checkpoint_pruned_chains",
            )
        }
        let cp_digest = match digest32_from_hex(parts[6]) {
          Some(d) => d
          None =>
            raise CustodyRejected(
              code=@crypto_types.InvalidEncoding,
              key_id="",
              request_id="",
              reason="invalid_checkpoint_digest",
            )
        }
        j.compaction_count = cp_count
        j.checkpoint_seq = cp_seq
        j.compacted_entry_count = cp_reqs
        j.compacted_nonce_count = cp_nonces
        j.compacted_chain_count = cp_chains
        j.checkpoint_digest = cp_digest
        parsed_checkpoints = parsed_checkpoints + 1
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
    j.chain_history.length() != expected_chain ||
    parsed_revkeys != expected_revkeys ||
    parsed_checkpoints != expected_checkpoints {
    raise CustodyRejected(
      code=@crypto_types.InvalidEncoding,
      key_id="",
      request_id="",
      reason="journal_snapshot_typed_count_mismatch",
    )
  }

  // Seed revoked physical-key set from any revoked KEY record (backwards compatible
  // with legacy 10-field snapshots) and propagate revocation across matching aliases.
  for meta in j.key_meta {
    if meta.revoked {
      j.add_revoked_physical_key_dedup(meta.physical_key_hex)
    }
  }
  for rev_hex in j.revoked_physical_keys {
    for i = 0; i < j.key_meta.length(); i = i + 1 {
      if j.key_meta[i].physical_key_hex == rev_hex && !j.key_meta[i].revoked {
        j.key_meta[i] = { ..j.key_meta[i], revoked: true, }
      }
    }
  }

  // Verify no two KEY records for the same physical key disagree on persisted
  // curve, public key hex, or prehash policy.
  for i = 0; i < j.key_meta.length(); i = i + 1 {
    let a = j.key_meta[i]
    for k = i + 1; k < j.key_meta.length(); k = k + 1 {
      let b = j.key_meta[k]
      if a.physical_key_hex == b.physical_key_hex {
        match (a.curve, b.curve) {
          (Some(ca), Some(cb)) if ca != cb =>
            raise CustodyRejected(
              code=@crypto_types.ConflictDetected,
              key_id=b.key_id,
              request_id="",
              reason="conflicting_curve_binding_in_snapshot",
            )
          _ => ()
        }
        match (a.public_key_hex, b.public_key_hex) {
          (Some(pa), Some(pb)) if !ct_equal_bytes_internal(
              @utf8.encode(pa),
              @utf8.encode(pb),
            ) =>
            raise CustodyRejected(
              code=@crypto_types.ConflictDetected,
              key_id=b.key_id,
              request_id="",
              reason="conflicting_public_key_binding_in_snapshot",
            )
          _ => ()
        }
        match (a.allow_prehashed, b.allow_prehashed) {
          (Some(apa), Some(apb)) if apa != apb =>
            raise CustodyRejected(
              code=@crypto_types.ConflictDetected,
              key_id=b.key_id,
              request_id="",
              reason="conflicting_prehash_policy_in_snapshot",
            )
          _ => ()
        }
      }
    }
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
