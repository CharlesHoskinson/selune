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
priv struct SupersededWalBinding {
  start_seq : UInt64
  start_digest_hex : String
  end_seq : UInt64
  end_digest_hex : String
  record_count : Int32
  byte_len : Int32
  raw_sha256_hex : String
}

///|
priv struct SnapshotAnchorMeta {
  anchor : DurableAnchor
  revocation_count : Int32
  chain_ancestors : Array[ChainAnchorRecord]
  superseded_wal : SupersededWalBinding?
}

///|
/// Package-private sealed capability (`R1-04`) proving that the exact replacement
/// snapshot bytes passed keyed HMAC-SHA256 authentication AND monotonic anti-rollback
/// anchor continuity verification before ANY destructive `wal.v3` cleanup may execute.
/// Constructible ONLY inside `CustodyJournal::import_framed_bytes_authenticated_with_proof`.
#warnings("-unused_field")
priv struct AuthenticatedCompactionProof {
  lineage_id : String
  sequence : UInt64
  snapshot_digest : @crypto_types.Digest32
  revocation_count : Int32
  superseded_wal : SupersededWalBinding?
  authenticated_bytes_len : Int32
}

///|
let active_compaction_proof : Ref[AuthenticatedCompactionProof?] = { val: None }

///|
fn[T] with_authenticated_compaction_proof(
  proof : AuthenticatedCompactionProof,
  f : () -> T,
) -> T {
  let prev = active_compaction_proof.val
  active_compaction_proof.val = Some(proof)
  let res = f()
  active_compaction_proof.val = prev
  res
}

///|
#warnings("-unused_value")
fn take_authenticated_compaction_proof() -> AuthenticatedCompactionProof? {
  let p = active_compaction_proof.val
  active_compaction_proof.val = None
  p
}

///|
/// Authoritative owner-side scalar snapshot captured inside `UndoSavepointFrame`
/// (`R1-06`). Restoration reads all scalar fields strictly from this immutable record
/// rather than trusting mutable fields on any caller-held value.
priv struct UndoCapturedScalars {
  prev_snapshot_digest : @crypto_types.Digest32
  last_persisted_snapshot : Bytes?
  journal_seq : UInt64
  compaction_count : Int32
  checkpoint_seq : UInt64
  compacted_entry_count : Int32
  compacted_nonce_count : Int32
  compacted_chain_count : Int32
  checkpoint_digest : @crypto_types.Digest32
  compaction_threshold_bytes : Int32
  holder_transfer_epoch : Int64
  wal_base_snapshot : Bytes?
  wal_clean : Bool
  wal_force_checkpoint : Bool
  wal_estimated_bytes : Int32
  pinned_checkpoint_anchor : ChainAnchorRecord?
  has_superseded_wal_binding : Bool
  saved_wal_len : Int32
}

///|
/// Immutable, opaque, sealed rollback token (`R1-06`) with ZERO public setters and
/// ZERO mutable fields. Bound strictly to its owning `CustodyJournal`'s unique
/// `journal_id` and savepoint `epoch`.
pub struct RollbackToken {
  priv owner_journal_id : UInt64
  priv epoch : UInt64
  priv lineage_id : String
  priv sequence : UInt64
  priv export_snapshot : Bytes?
  priv wal_base_snapshot : Bytes?
  priv wal_records_ref : Array[Bytes]
  priv saved_wal_len : Int32
}

///|
pub fn RollbackToken::sequence_u64(self : RollbackToken) -> UInt64 {
  self.sequence
}

///|
pub fn RollbackToken::lineage_id(self : RollbackToken) -> String {
  self.lineage_id
}

///|
pub fn RollbackToken::export_framed_bytes(self : RollbackToken) -> Bytes {
  match self.export_snapshot {
    Some(cached) => cached
    None =>
      match self.wal_base_snapshot {
        Some(base) if self.wal_records_ref.length() >= self.saved_wal_len => {
          let chunks : Array[Bytes] = Array(capacity=1 + self.saved_wal_len)
          chunks.push(base)
          for i = 0; i < self.saved_wal_len; i = i + 1 {
            chunks.push(self.wal_records_ref[i])
          }
          concat_chunks(chunks)
        }
        Some(base) => base
        None => b""
      }
  }
}

///|
priv struct ColdUndoBackup {
  entries : Array[JournalRecord]
  reserved_nonces : Array[ReservedNonceRecord]
  key_meta : Array[PersistedKeyBinding]
  revoked_physical_keys : Array[String]
  chain_history : Array[ChainAnchorRecord]
  wal_records : Array[Bytes]
  pending_wal_ops : Array[WalDeltaOp]
  wal_sha_state : Sha256StreamState?
  has_superseded_wal_binding : Bool
}

///|
priv struct UndoSavepointFrame {
  epoch : UInt64
  ops_start : Int32
  mut has_cold_backup : Bool
  captured : UndoCapturedScalars
}

///|
let next_journal_id_counter : Ref[UInt64] = { val: 1UL }

///|
fn alloc_unique_journal_id() -> UInt64 {
  let id = next_journal_id_counter.val
  next_journal_id_counter.val = id + 1UL
  id
}

///|
priv enum JournalUndoOp {
  UndoTruncateEntries(Int32)
  UndoReplaceEntry(Int32, JournalRecord)
  UndoTruncateNonces(Int32)
  UndoTruncatePendingWal(Int32)
  UndoColdBackup(ColdUndoBackup)
}

///|
#warnings("-unused_value")
fn compute_superseded_wal_sha256(raw : Bytes) -> @crypto_types.Digest32 {
  let st = Sha256StreamState::new()
  st.update_bytes(@utf8.encode("selune:custody:superseded-wal:v3:"))
  st.update_bytes(raw)
  st.finalize_digest()
}

///|
fn compute_superseded_wal_binding_from_records(
  pin : ChainAnchorRecord,
  end_digest : @crypto_types.Digest32,
  records : Array[Bytes],
) -> SupersededWalBinding? {
  if records.is_empty() {
    return None
  }
  let last_rec = records[records.length() - 1]
  if last_rec.length() < WAL_MIN_RECORD_SIZE {
    return None
  }
  let end_seq = wal_read_u64_be(last_rec, 8)
  if end_seq <= pin.seq {
    return None
  }
  let st = Sha256StreamState::new()
  st.update_bytes(@utf8.encode("selune:custody:superseded-wal:v3:"))
  let mut total_bytes = 0
  for w in records {
    st.update_bytes(w)
    total_bytes = total_bytes + w.length()
  }
  Some({
    start_seq: pin.seq,
    start_digest_hex: pin.snapshot_digest_hex,
    end_seq,
    end_digest_hex: end_digest.to_hex(),
    record_count: records.length(),
    byte_len: total_bytes,
    raw_sha256_hex: st.finalize_digest().to_hex(),
  })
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
const WAL_COMPACT_INTERVAL : Int32 = 256

///|
const WAL_MAX_OPS_PER_RECORD : Int32 = 32

///|
const WAL_HEADER_SIZE : Int32 = 88

///|
const WAL_TRAILER_SIZE : Int32 = 64

///|
const WAL_MIN_RECORD_SIZE : Int32 = 152

///|
const WAL_MAX_PAYLOAD_LEN : Int32 = 1048576

///|
/// Incremental SHA-256 streaming state allowing O(1) rolling `SHA-256(B || W_1 || ... || W_k)`
/// updates per WAL append without re-hashing the base snapshot `B` or prior WAL records.
priv struct Sha256StreamState {
  h : FixedArray[UInt32]
  buf : FixedArray[Byte]
  mut buf_len : Int32
  mut total_bytes : UInt64
}

///|
fn Sha256StreamState::new() -> Sha256StreamState {
  {
    h: [
      0x6a09e667U, 0xbb67ae85U, 0x3c6ef372U, 0xa54ff53aU,
      0x510e527fU, 0x9b05688cU, 0x1f83d9abU, 0x5be0cd19U,
    ],
    buf: FixedArray::make(64, b'\x00'),
    buf_len: 0,
    total_bytes: 0UL,
  }
}

///|
fn Sha256StreamState::clone(self : Sha256StreamState) -> Sha256StreamState {
  let h_copy : FixedArray[UInt32] = FixedArray::make(8, 0U)
  for i = 0; i < 8; i = i + 1 {
    h_copy[i] = self.h[i]
  }
  let b_copy : FixedArray[Byte] = FixedArray::make(64, b'\x00')
  for i = 0; i < self.buf_len; i = i + 1 {
    b_copy[i] = self.buf[i]
  }
  {
    h: h_copy,
    buf: b_copy,
    buf_len: self.buf_len,
    total_bytes: self.total_bytes,
  }
}

///|
fn sha256_compress_fixed_block(
  h : FixedArray[UInt32],
  block : FixedArray[Byte],
  off : Int32,
  w : FixedArray[UInt32],
) -> Unit {
  for i = 0; i < 16; i = i + 1 {
    let idx = off + i * 4
    w[i] = (block[idx].to_uint() << 24) |
      (block[idx + 1].to_uint() << 16) |
      (block[idx + 2].to_uint() << 8) |
      block[idx + 3].to_uint()
  }
  for i = 16; i < 64; i = i + 1 {
    let s0 = rotr32(w[i - 15], 7) ^ rotr32(w[i - 15], 18) ^ (w[i - 15] >> 3)
    let s1 = rotr32(w[i - 2], 17) ^ rotr32(w[i - 2], 19) ^ (w[i - 2] >> 10)
    w[i] = w[i - 16] + s0 + w[i - 7] + s1
  }
  let mut a = h[0]
  let mut b = h[1]
  let mut c = h[2]
  let mut d = h[3]
  let mut e = h[4]
  let mut f = h[5]
  let mut g = h[6]
  let mut hh = h[7]
  for i = 0; i < 64; i = i + 1 {
    let s1 = rotr32(e, 6) ^ rotr32(e, 11) ^ rotr32(e, 25)
    let ch = (e & f) ^ (e.lnot() & g)
    let temp1 = hh + s1 + ch + sha256_k[i] + w[i]
    let s0 = rotr32(a, 2) ^ rotr32(a, 13) ^ rotr32(a, 22)
    let maj = (a & b) ^ (a & c) ^ (b & c)
    let temp2 = s0 + maj
    hh = g
    g = f
    f = e
    e = d + temp1
    d = c
    c = b
    b = a
    a = temp1 + temp2
  }
  h[0] = h[0] + a
  h[1] = h[1] + b
  h[2] = h[2] + c
  h[3] = h[3] + d
  h[4] = h[4] + e
  h[5] = h[5] + f
  h[6] = h[6] + g
  h[7] = h[7] + hh
}

///|
fn sha256_compress_bytes_block(
  h : FixedArray[UInt32],
  src : Bytes,
  off : Int32,
  w : FixedArray[UInt32],
) -> Unit {
  for i = 0; i < 16; i = i + 1 {
    let idx = off + i * 4
    w[i] = (src[idx].to_uint() << 24) |
      (src[idx + 1].to_uint() << 16) |
      (src[idx + 2].to_uint() << 8) |
      src[idx + 3].to_uint()
  }
  for i = 16; i < 64; i = i + 1 {
    let s0 = rotr32(w[i - 15], 7) ^ rotr32(w[i - 15], 18) ^ (w[i - 15] >> 3)
    let s1 = rotr32(w[i - 2], 17) ^ rotr32(w[i - 2], 19) ^ (w[i - 2] >> 10)
    w[i] = w[i - 16] + s0 + w[i - 7] + s1
  }
  let mut a = h[0]
  let mut b = h[1]
  let mut c = h[2]
  let mut d = h[3]
  let mut e = h[4]
  let mut f = h[5]
  let mut g = h[6]
  let mut hh = h[7]
  for i = 0; i < 64; i = i + 1 {
    let s1 = rotr32(e, 6) ^ rotr32(e, 11) ^ rotr32(e, 25)
    let ch = (e & f) ^ (e.lnot() & g)
    let temp1 = hh + s1 + ch + sha256_k[i] + w[i]
    let s0 = rotr32(a, 2) ^ rotr32(a, 13) ^ rotr32(a, 22)
    let maj = (a & b) ^ (a & c) ^ (b & c)
    let temp2 = s0 + maj
    hh = g
    g = f
    f = e
    e = d + temp1
    d = c
    c = b
    b = a
    a = temp1 + temp2
  }
  h[0] = h[0] + a
  h[1] = h[1] + b
  h[2] = h[2] + c
  h[3] = h[3] + d
  h[4] = h[4] + e
  h[5] = h[5] + f
  h[6] = h[6] + g
  h[7] = h[7] + hh
}

///|
fn zeroize_u32_64(w : FixedArray[UInt32]) -> Unit {
  for i = 0; i < 64; i = i + 1 {
    w[i] = 0U
  }
}

///|
fn Sha256StreamState::update_slice(
  self : Sha256StreamState,
  data : Bytes,
  start : Int32,
  len : Int32,
) -> Unit {
  if len <= 0 {
    return
  }
  self.total_bytes = self.total_bytes + len.to_uint64()
  let mut pos = start
  let end = start + len
  let w : FixedArray[UInt32] = FixedArray::make(64, 0U)
  let mut compressed = false
  if self.buf_len > 0 {
    let need = 64 - self.buf_len
    let take = if end - pos < need { end - pos } else { need }
    for i = 0; i < take; i = i + 1 {
      self.buf[self.buf_len + i] = data[pos + i]
    }
    self.buf_len = self.buf_len + take
    pos = pos + take
    if self.buf_len == 64 {
      sha256_compress_fixed_block(self.h, self.buf, 0, w)
      compressed = true
      self.buf_len = 0
    }
  }
  while end - pos >= 64 {
    sha256_compress_bytes_block(self.h, data, pos, w)
    compressed = true
    pos = pos + 64
  }
  while pos < end {
    self.buf[self.buf_len] = data[pos]
    self.buf_len = self.buf_len + 1
    pos = pos + 1
  }
  if compressed {
    zeroize_u32_64(w)
  }
}

///|
fn Sha256StreamState::update_fixed_slice(
  self : Sha256StreamState,
  data : FixedArray[Byte],
  start : Int32,
  len : Int32,
) -> Unit {
  if len <= 0 {
    return
  }
  self.total_bytes = self.total_bytes + len.to_uint64()
  let mut pos = start
  let end = start + len
  let w : FixedArray[UInt32] = FixedArray::make(64, 0U)
  let mut compressed = false
  if self.buf_len > 0 {
    let need = 64 - self.buf_len
    let take = if end - pos < need { end - pos } else { need }
    for i = 0; i < take; i = i + 1 {
      self.buf[self.buf_len + i] = data[pos + i]
    }
    self.buf_len = self.buf_len + take
    pos = pos + take
    if self.buf_len == 64 {
      sha256_compress_fixed_block(self.h, self.buf, 0, w)
      compressed = true
      self.buf_len = 0
    }
  }
  while end - pos >= 64 {
    sha256_compress_fixed_block(self.h, data, pos, w)
    compressed = true
    pos = pos + 64
  }
  while pos < end {
    self.buf[self.buf_len] = data[pos]
    self.buf_len = self.buf_len + 1
    pos = pos + 1
  }
  if compressed {
    zeroize_u32_64(w)
  }
}

///|
fn Sha256StreamState::update_bytes(
  self : Sha256StreamState,
  data : Bytes,
) -> Unit {
  self.update_slice(data, 0, data.length())
}

///|
fn Sha256StreamState::from_bytes(data : Bytes) -> Sha256StreamState {
  let st = Sha256StreamState::new()
  st.update_bytes(data)
  st
}

///|
fn Sha256StreamState::finalize_into_fixed(
  self : Sha256StreamState,
  out : FixedArray[Byte],
  out_off : Int32,
) -> Unit {
  let h : FixedArray[UInt32] = [
    self.h[0], self.h[1], self.h[2], self.h[3],
    self.h[4], self.h[5], self.h[6], self.h[7],
  ]
  let blen = self.buf_len
  let pad_blocks = if blen + 9 <= 64 { 64 } else { 128 }
  let pad : FixedArray[Byte] = FixedArray::make(pad_blocks, b'\x00')
  for i = 0; i < blen; i = i + 1 {
    pad[i] = self.buf[i]
  }
  pad[blen] = b'\x80'
  let bit_len = self.total_bytes * 8UL
  for i = 0; i < 8; i = i + 1 {
    let shift = (7 - i) * 8
    pad[pad_blocks - 8 + i] = ((bit_len >> shift) & 0xFFUL).to_byte()
  }
  let w : FixedArray[UInt32] = FixedArray::make(64, 0U)
  sha256_compress_fixed_block(h, pad, 0, w)
  if pad_blocks == 128 {
    sha256_compress_fixed_block(h, pad, 64, w)
  }
  for i = 0; i < 8; i = i + 1 {
    let v = h[i]
    out[out_off + i * 4] = ((v >> 24) & 0xFFU).to_byte()
    out[out_off + i * 4 + 1] = ((v >> 16) & 0xFFU).to_byte()
    out[out_off + i * 4 + 2] = ((v >> 8) & 0xFFU).to_byte()
    out[out_off + i * 4 + 3] = (v & 0xFFU).to_byte()
    h[i] = 0U
  }
  zeroize_u32_64(w)
  zeroize_fixed(pad)
}

///|
fn Sha256StreamState::finalize_digest(
  self : Sha256StreamState,
) -> @crypto_types.Digest32 {
  let out : FixedArray[Byte] = FixedArray::make(32, b'\x00')
  self.finalize_into_fixed(out, 0)
  let dig = @crypto_types.Digest32::from_fixed(out).unwrap()
  zeroize_fixed(out)
  dig
}

///|
let wal_rec_domain_sha_base : Sha256StreamState = Sha256StreamState::from_bytes(
  @utf8.encode("selune:custody:wal-rec:v3:"),
)

///|
fn build_hmac_base_states(
  auth_key : FixedArray[Byte],
  domain_prefix : Bytes,
) -> (Sha256StreamState, Sha256StreamState) {
  let k0 : FixedArray[Byte] = FixedArray::make(64, b'\x00')
  if auth_key.length() > 64 {
    let hk = sha256_fixed(auth_key)
    for i = 0; i < 32; i = i + 1 {
      k0[i] = hk[i]
    }
    zeroize_fixed(hk)
  } else {
    for i = 0; i < auth_key.length(); i = i + 1 {
      k0[i] = auth_key[i]
    }
  }
  let ipad : FixedArray[Byte] = FixedArray::make(64, b'\x00')
  let opad : FixedArray[Byte] = FixedArray::make(64, b'\x00')
  for i = 0; i < 64; i = i + 1 {
    ipad[i] = (k0[i].to_int() ^ 0x36).to_byte()
    opad[i] = (k0[i].to_int() ^ 0x5c).to_byte()
  }
  let inner = Sha256StreamState::new()
  inner.update_fixed_slice(ipad, 0, 64)
  inner.update_bytes(domain_prefix)
  let outer = Sha256StreamState::new()
  outer.update_fixed_slice(opad, 0, 64)
  zeroize_fixed(k0)
  zeroize_fixed(ipad)
  zeroize_fixed(opad)
  (inner, outer)
}

///|
priv enum WalDeltaOp {
  WalOpRecordPending(
    @crypto_types.RequestIdentity,
    @crypto_types.KeyOperation,
    @crypto_types.NonceIdentity?,
    String,
    Int64,
    String,
  )
  WalOpUpdateEntry(
    String,
    @crypto_types.ProviderOutcome,
    Bool,
    ReconciliationAttribution?,
  )
}

///|
priv struct ParsedWalRecord {
  seq_no : UInt64
  revocation_count : Int32
  lineage_id : String
  prev_chain_hash : @crypto_types.Digest32
  op_count : Int32
  payload_start : Int32
  payload_len : Int32
  hmac_tag : @crypto_types.Digest32
  total_len : Int32
}

///|
fn is_wal_record_prefix(raw : Bytes, offset : Int32) -> Bool {
  raw.length() - offset >= 6 &&
  raw[offset] == b'S' &&
  raw[offset + 1] == b'W' &&
  raw[offset + 2] == b'A' &&
  raw[offset + 3] == b'L' &&
  raw[offset + 4] == b'\x00' &&
  raw[offset + 5] == b'\x03'
}

///|
fn bytes_slice_copy(raw : Bytes, start : Int32, len : Int32) -> Bytes {
  let arr : FixedArray[Byte] = FixedArray::make(len, b'\x00')
  for i = 0; i < len; i = i + 1 {
    arr[i] = raw[start + i]
  }
  Bytes::from_array(arr)
}

///|
fn op_to_wal_byte(op : @crypto_types.KeyOperation) -> Byte {
  match op {
    @crypto_types.Sign => b'\x01'
    @crypto_types.Verify => b'\x02'
    @crypto_types.Seal => b'\x03'
    @crypto_types.Open => b'\x04'
    @crypto_types.Wrap => b'\x05'
    @crypto_types.Unwrap => b'\x06'
    @crypto_types.Derive => b'\x07'
    @crypto_types.ThresholdCommit => b'\x08'
    @crypto_types.ThresholdSign => b'\x09'
  }
}

///|
fn op_from_wal_byte(b : Byte) -> @crypto_types.KeyOperation? {
  match b {
    b'\x01' => Some(@crypto_types.Sign)
    b'\x02' => Some(@crypto_types.Verify)
    b'\x03' => Some(@crypto_types.Seal)
    b'\x04' => Some(@crypto_types.Open)
    b'\x05' => Some(@crypto_types.Wrap)
    b'\x06' => Some(@crypto_types.Unwrap)
    b'\x07' => Some(@crypto_types.Derive)
    b'\x08' => Some(@crypto_types.ThresholdCommit)
    b'\x09' => Some(@crypto_types.ThresholdSign)
    _ => None
  }
}

///|
fn wal_push_u16_be(out : Array[Byte], v : Int32) -> Unit {
  out.push(((v >> 8) & 0xFF).to_byte())
  out.push((v & 0xFF).to_byte())
}

///|
fn wal_push_u32_be(out : Array[Byte], v : Int32) -> Unit {
  let u = v.reinterpret_as_uint()
  out.push(((u >> 24) & 0xFFU).to_byte())
  out.push(((u >> 16) & 0xFFU).to_byte())
  out.push(((u >> 8) & 0xFFU).to_byte())
  out.push((u & 0xFFU).to_byte())
}

///|
fn wal_push_u64_be(out : Array[Byte], u : UInt64) -> Unit {
  for i = 0; i < 8; i = i + 1 {
    let shift = (7 - i) * 8
    out.push(((u >> shift) & 0xFFUL).to_byte())
  }
}

///|
fn wal_push_bytes(out : Array[Byte], src : Bytes) -> Unit {
  for i = 0; i < src.length(); i = i + 1 {
    out.push(src[i])
  }
}

///|
fn wal_push_str(out : Array[Byte], s : String) -> Unit raise CustodyError {
  let slen = s.length()
  let mut all_ascii = true
  for i = 0; i < slen; i = i + 1 {
    if s.code_unit_at(i).to_int() >= 0x80 {
      all_ascii = false
      break
    }
  }
  if all_ascii {
    if slen > 65535 {
      raise CustodyRejected(
        code=@crypto_types.SizeLimitExceeded,
        key_id="",
        request_id="",
        reason="wal_string_field_too_large",
      )
    }
    wal_push_u16_be(out, slen)
    for i = 0; i < slen; i = i + 1 {
      out.push(s.code_unit_at(i).to_int().to_byte())
    }
    return
  }
  let b = @utf8.encode(s)
  if b.length() > 65535 {
    raise CustodyRejected(
      code=@crypto_types.SizeLimitExceeded,
      key_id="",
      request_id="",
      reason="wal_string_field_too_large",
    )
  }
  wal_push_u16_be(out, b.length())
  wal_push_bytes(out, b)
}

///|
fn wal_read_u16_be(buf : Bytes, pos : Int32) -> Int32 {
  (buf[pos].to_int() << 8) | buf[pos + 1].to_int()
}

///|
fn wal_read_u32_be(buf : Bytes, pos : Int32) -> UInt32 {
  (buf[pos].to_uint() << 24) |
  (buf[pos + 1].to_uint() << 16) |
  (buf[pos + 2].to_uint() << 8) |
  buf[pos + 3].to_uint()
}

///|
fn wal_read_u64_be(buf : Bytes, pos : Int32) -> UInt64 {
  let mut u = 0UL
  for i = 0; i < 8; i = i + 1 {
    u = (u << 8) | buf[pos + i].to_uint64()
  }
  u
}

///|
fn wal_read_digest32(buf : Bytes, pos : Int32) -> @crypto_types.Digest32 {
  let arr : FixedArray[Byte] = FixedArray::make(32, b'\x00')
  for i = 0; i < 32; i = i + 1 {
    arr[i] = buf[pos + i]
  }
  @crypto_types.Digest32::from_fixed(arr).unwrap()
}

///|
fn wal_read_str(
  buf : Bytes,
  pos : Int32,
  end : Int32,
) -> (String, Int32) raise CustodyError {
  if pos + 2 > end {
    raise CustodyRejected(
      code=@crypto_types.InvalidEncoding,
      key_id="",
      request_id="",
      reason="wal_truncated_string_len",
    )
  }
  let slen = wal_read_u16_be(buf, pos)
  let next_pos = pos + 2 + slen
  if next_pos > end {
    raise CustodyRejected(
      code=@crypto_types.InvalidEncoding,
      key_id="",
      request_id="",
      reason="wal_truncated_string_body",
    )
  }
  let raw_s = bytes_slice_copy(buf, pos + 2, slen)
  let s = @utf8.decode(raw_s) catch {
    _ =>
      raise CustodyRejected(
        code=@crypto_types.InvalidEncoding,
        key_id="",
        request_id="",
        reason="wal_invalid_utf8_string",
      )
  }
  (s, next_pos)
}

///|
fn compute_wal_record_sha256(
  buf : Bytes,
  start : Int32,
  len_without_sha : Int32,
) -> @crypto_types.Digest32 {
  let st = wal_rec_domain_sha_base.clone()
  st.update_slice(buf, start, len_without_sha)
  st.finalize_digest()
}

///|
fn compute_wal_record_hmac(
  auth_key : FixedArray[Byte],
  buf : Bytes,
  start : Int32,
  len_without_mac : Int32,
) -> @crypto_types.Digest32 {
  let (inner, outer) = build_hmac_base_states(
    auth_key,
    @utf8.encode("selune:custody:wal-mac:v3:"),
  )
  inner.update_slice(buf, start, len_without_mac)
  let inner_dig : FixedArray[Byte] = FixedArray::make(32, b'\x00')
  inner.finalize_into_fixed(inner_dig, 0)
  outer.update_fixed_slice(inner_dig, 0, 32)
  zeroize_fixed(inner_dig)
  outer.finalize_digest()
}

///|
fn encode_wal_record_fast(
  lineage_id_bytes : Bytes,
  hmac_inner_base : Sha256StreamState,
  hmac_outer_base : Sha256StreamState,
  seq_no : UInt64,
  revocation_count : Int32,
  prev_chain_hash : @crypto_types.Digest32,
  ops : Array[WalDeltaOp],
) -> Bytes raise CustodyError {
  if ops.is_empty() || ops.length() > WAL_MAX_OPS_PER_RECORD {
    raise CustodyRejected(
      code=@crypto_types.InvalidEncoding,
      key_id="",
      request_id="",
      reason="wal_invalid_op_count",
    )
  }
  if lineage_id_bytes.length() != 32 {
    raise CustodyRejected(
      code=@crypto_types.InvalidEncoding,
      key_id="",
      request_id="",
      reason="wal_invalid_lineage_id",
    )
  }
  let payload : Array[Byte] = Array(capacity=256)
  for op in ops {
    match op {
      WalOpRecordPending(
        identity,
        key_op,
        nonce_opt,
        physical_key_hex,
        holder_epoch,
        provider_id
      ) => {
        payload.push(b'\x01')
        wal_push_str(payload, identity.request_id)
        wal_push_bytes(payload, identity.intent_digest.to_bytes())
        wal_push_str(payload, identity.key_id)
        wal_push_u64_be(payload, identity.key_epoch.reinterpret_as_uint64())
        payload.push(op_to_wal_byte(key_op))
        match nonce_opt {
          Some(n) => {
            payload.push(b'\x01')
            wal_push_str(payload, n.key_id)
            wal_push_u64_be(payload, n.key_epoch.reinterpret_as_uint64())
            wal_push_str(payload, n.nonce_hex)
          }
          None => payload.push(b'\x00')
        }
        wal_push_str(payload, physical_key_hex)
        wal_push_u64_be(payload, holder_epoch.reinterpret_as_uint64())
        wal_push_str(payload, provider_id)
      }
      WalOpUpdateEntry(request_id, outcome, dispatched, reconciliation_opt) => {
        payload.push(b'\x02')
        wal_push_str(payload, request_id)
        payload.push(if dispatched { b'\x01' } else { b'\x00' })
        match outcome {
          @crypto_types.Pending => payload.push(b'\x00')
          @crypto_types.Resolved(d) => {
            payload.push(b'\x01')
            wal_push_bytes(payload, d.to_bytes())
          }
          @crypto_types.Rejected(code) => {
            payload.push(b'\x02')
            wal_push_u32_be(payload, code.code())
          }
          @crypto_types.Unresolved(reason) => {
            payload.push(b'\x03')
            wal_push_str(payload, reason)
          }
        }
        match reconciliation_opt {
          Some(attr) => {
            payload.push(b'\x01')
            wal_push_str(payload, attr.operator_id)
            wal_push_u64_be(
              payload,
              attr.fresh_recall_epoch.reinterpret_as_uint64(),
            )
            wal_push_str(payload, attr.reason)
          }
          None => payload.push(b'\x00')
        }
      }
    }
  }
  let payload_len = payload.length()
  if payload_len <= 0 || payload_len > WAL_MAX_PAYLOAD_LEN {
    raise CustodyRejected(
      code=@crypto_types.SizeLimitExceeded,
      key_id="",
      request_id="",
      reason="wal_payload_length_out_of_bounds",
    )
  }
  let total_len = WAL_HEADER_SIZE + payload_len + WAL_TRAILER_SIZE
  let frame : FixedArray[Byte] = FixedArray::make(total_len, b'\x00')
  frame[0] = b'S'
  frame[1] = b'W'
  frame[2] = b'A'
  frame[3] = b'L'
  frame[4] = b'\x00'
  frame[5] = b'\x03'
  frame[6] = ops.length().to_byte()
  frame[7] = b'\x00'
  for i = 0; i < 8; i = i + 1 {
    frame[8 + i] = ((seq_no >> ((7 - i) * 8)) & 0xFFUL).to_byte()
  }
  let rev_u = revocation_count.reinterpret_as_uint()
  frame[16] = ((rev_u >> 24) & 0xFFU).to_byte()
  frame[17] = ((rev_u >> 16) & 0xFFU).to_byte()
  frame[18] = ((rev_u >> 8) & 0xFFU).to_byte()
  frame[19] = (rev_u & 0xFFU).to_byte()
  for i = 0; i < 32; i = i + 1 {
    frame[20 + i] = lineage_id_bytes[i]
  }
  let prev_b = prev_chain_hash.to_bytes()
  for i = 0; i < 32; i = i + 1 {
    frame[52 + i] = prev_b[i]
  }
  let plen_u = payload_len.reinterpret_as_uint()
  frame[84] = ((plen_u >> 24) & 0xFFU).to_byte()
  frame[85] = ((plen_u >> 16) & 0xFFU).to_byte()
  frame[86] = ((plen_u >> 8) & 0xFFU).to_byte()
  frame[87] = (plen_u & 0xFFU).to_byte()
  for i = 0; i < payload_len; i = i + 1 {
    frame[88 + i] = payload[i]
  }
  let mac_off = WAL_HEADER_SIZE + payload_len
  let inner = hmac_inner_base.clone()
  inner.update_fixed_slice(frame, 0, mac_off)
  let inner_dig : FixedArray[Byte] = FixedArray::make(32, b'\x00')
  inner.finalize_into_fixed(inner_dig, 0)
  let outer = hmac_outer_base.clone()
  outer.update_fixed_slice(inner_dig, 0, 32)
  zeroize_fixed(inner_dig)
  outer.finalize_into_fixed(frame, mac_off)

  let sha_off = mac_off + 32
  let rec_sha = wal_rec_domain_sha_base.clone()
  rec_sha.update_fixed_slice(frame, 0, sha_off)
  rec_sha.finalize_into_fixed(frame, sha_off)
  Bytes::from_array(frame)
}

///|
fn parse_and_verify_wal_record_at(
  buf : Bytes,
  offset : Int32,
) -> ParsedWalRecord raise CustodyError {
  let rem = buf.length() - offset
  if rem < WAL_MIN_RECORD_SIZE {
    raise CustodyRejected(
      code=@crypto_types.InvalidEncoding,
      key_id="",
      request_id="",
      reason="wal_record_truncated_header",
    )
  }
  if !is_wal_record_prefix(buf, offset) {
    raise CustodyRejected(
      code=@crypto_types.InvalidEncoding,
      key_id="",
      request_id="",
      reason="wal_record_invalid_magic_or_version",
    )
  }
  let op_count = buf[offset + 6].to_int()
  let flags = buf[offset + 7].to_int()
  if op_count <= 0 || op_count > WAL_MAX_OPS_PER_RECORD || flags != 0 {
    raise CustodyRejected(
      code=@crypto_types.InvalidEncoding,
      key_id="",
      request_id="",
      reason="wal_record_invalid_op_count_or_flags",
    )
  }
  let seq_no = wal_read_u64_be(buf, offset + 8)
  let rev_u = wal_read_u32_be(buf, offset + 16)
  let revocation_count = rev_u.reinterpret_as_int()
  if revocation_count < 0 {
    raise CustodyRejected(
      code=@crypto_types.InvalidEncoding,
      key_id="",
      request_id="",
      reason="wal_record_negative_revocation_count",
    )
  }
  let lineage_id = wal_read_digest32(buf, offset + 20).to_hex()
  let prev_chain_hash = wal_read_digest32(buf, offset + 52)
  let plen_u = wal_read_u32_be(buf, offset + 84)
  if plen_u == 0U || plen_u > WAL_MAX_PAYLOAD_LEN.reinterpret_as_uint() {
    raise CustodyRejected(
      code=@crypto_types.InvalidEncoding,
      key_id="",
      request_id="",
      reason="wal_record_invalid_payload_len",
    )
  }
  let payload_len = plen_u.reinterpret_as_int()
  let total_len = WAL_HEADER_SIZE + payload_len + WAL_TRAILER_SIZE
  if total_len > rem {
    raise CustodyRejected(
      code=@crypto_types.InvalidEncoding,
      key_id="",
      request_id="",
      reason="wal_record_truncated_payload",
    )
  }
  let mac_off = offset + WAL_HEADER_SIZE + payload_len
  let sha_off = mac_off + 32
  let declared_sha = wal_read_digest32(buf, sha_off)
  let computed_sha = compute_wal_record_sha256(
    buf,
    offset,
    WAL_HEADER_SIZE + payload_len + 32,
  )
  if !ct_equal_bytes_internal(
      computed_sha.to_bytes(),
      declared_sha.to_bytes(),
    ) {
    raise CustodyRejected(
      code=@crypto_types.InvalidProof,
      key_id="",
      request_id="",
      reason="wal_record_checksum_mismatch",
    )
  }
  let hmac_tag = wal_read_digest32(buf, mac_off)
  {
    seq_no,
    revocation_count,
    lineage_id,
    prev_chain_hash,
    op_count,
    payload_start: offset + WAL_HEADER_SIZE,
    payload_len,
    hmac_tag,
    total_len,
  }
}

///|
fn decode_and_apply_wal_ops(
  j : CustodyJournal,
  buf : Bytes,
  offset : Int32,
  rec : ParsedWalRecord,
  auth_key : FixedArray[Byte],
) -> Unit raise CustodyError {
  let computed_mac = compute_wal_record_hmac(
    auth_key,
    buf,
    offset,
    WAL_HEADER_SIZE + rec.payload_len,
  )
  if !ct_equal_bytes_internal(
      computed_mac.to_bytes(),
      rec.hmac_tag.to_bytes(),
    ) {
    raise CustodyRejected(
      code=@crypto_types.InvalidProof,
      key_id="",
      request_id="",
      reason="wal_record_hmac_mismatch",
    )
  }
  let mut cur = rec.payload_start
  let end = rec.payload_start + rec.payload_len
  for _i = 0; _i < rec.op_count; _i = _i + 1 {
    if cur >= end {
      raise CustodyRejected(
        code=@crypto_types.InvalidEncoding,
        key_id="",
        request_id="",
        reason="wal_payload_truncated_op",
      )
    }
    let tag = buf[cur]
    cur = cur + 1
    match tag {
      b'\x01' => {
        let (request_id, p1) = wal_read_str(buf, cur, end)
        if p1 + 32 > end {
          raise CustodyRejected(
            code=@crypto_types.InvalidEncoding,
            key_id="",
            request_id="",
            reason="wal_truncated_intent_digest",
          )
        }
        let intent_digest = wal_read_digest32(buf, p1)
        let (key_id, p2) = wal_read_str(buf, p1 + 32, end)
        if p2 + 10 > end {
          raise CustodyRejected(
            code=@crypto_types.InvalidEncoding,
            key_id="",
            request_id="",
            reason="wal_truncated_pending_fields",
          )
        }
        let key_epoch = wal_read_u64_be(buf, p2).reinterpret_as_int64()
        let op = match op_from_wal_byte(buf[p2 + 8]) {
          Some(v) => v
          None =>
            raise CustodyRejected(
              code=@crypto_types.InvalidEncoding,
              key_id="",
              request_id="",
              reason="wal_invalid_key_operation",
            )
        }
        let has_nonce = buf[p2 + 9]
        let mut p3 = p2 + 10
        let nonce_opt : @crypto_types.NonceIdentity? = if has_nonce == b'\x01' {
          let (n_kid, np1) = wal_read_str(buf, p3, end)
          if np1 + 8 > end {
            raise CustodyRejected(
              code=@crypto_types.InvalidEncoding,
              key_id="",
              request_id="",
              reason="wal_truncated_nonce_epoch",
            )
          }
          let n_ep = wal_read_u64_be(buf, np1).reinterpret_as_int64()
          let (n_hex, np2) = wal_read_str(buf, np1 + 8, end)
          p3 = np2
          Some({ key_id: n_kid, key_epoch: n_ep, nonce_hex: n_hex, })
        } else if has_nonce == b'\x00' {
          None
        } else {
          raise CustodyRejected(
            code=@crypto_types.InvalidEncoding,
            key_id="",
            request_id="",
            reason="wal_invalid_has_nonce_flag",
          )
        }
        let (phys_hex, p4) = wal_read_str(buf, p3, end)
        if p4 + 8 > end {
          raise CustodyRejected(
            code=@crypto_types.InvalidEncoding,
            key_id="",
            request_id="",
            reason="wal_truncated_holder_epoch",
          )
        }
        let holder_epoch = wal_read_u64_be(buf, p4).reinterpret_as_int64()
        let (provider_id, p5) = wal_read_str(buf, p4 + 8, end)
        if contains_wire_delimiter(phys_hex) ||
          contains_wire_delimiter(provider_id) {
          raise CustodyRejected(
            code=@crypto_types.InvalidEncoding,
            key_id="",
            request_id="",
            reason="wal_invalid_pending_wire_chars",
          )
        }
        cur = p5
        j.record_pending(
          { request_id, intent_digest, key_id, key_epoch, },
          op,
          nonce_opt,
          phys_hex,
          holder_epoch,
          provider_id,
        )
      }
      b'\x02' => {
        let (request_id, p1) = wal_read_str(buf, cur, end)
        if p1 + 2 > end {
          raise CustodyRejected(
            code=@crypto_types.InvalidEncoding,
            key_id="",
            request_id="",
            reason="wal_truncated_update_flags",
          )
        }
        let disp_b = buf[p1]
        if disp_b != b'\x00' && disp_b != b'\x01' {
          raise CustodyRejected(
            code=@crypto_types.InvalidEncoding,
            key_id="",
            request_id="",
            reason="wal_invalid_dispatched_flag",
          )
        }
        let dispatched = disp_b == b'\x01'
        let out_tag = buf[p1 + 1]
        let mut p2 = p1 + 2
        let outcome : @crypto_types.ProviderOutcome = match out_tag {
          b'\x00' => @crypto_types.Pending
          b'\x01' => {
            if p2 + 32 > end {
              raise CustodyRejected(
                code=@crypto_types.InvalidEncoding,
                key_id="",
                request_id="",
                reason="wal_truncated_resolved_digest",
              )
            }
            let d = wal_read_digest32(buf, p2)
            p2 = p2 + 32
            @crypto_types.Resolved(d)
          }
          b'\x02' => {
            if p2 + 4 > end {
              raise CustodyRejected(
                code=@crypto_types.InvalidEncoding,
                key_id="",
                request_id="",
                reason="wal_truncated_rejected_code",
              )
            }
            let code_int = wal_read_u32_be(buf, p2).reinterpret_as_int()
            p2 = p2 + 4
            match err_code_from_int(code_int) {
              Some(c) => @crypto_types.Rejected(c)
              None =>
                raise CustodyRejected(
                  code=@crypto_types.InvalidEncoding,
                  key_id="",
                  request_id="",
                  reason="wal_invalid_rejected_code",
                )
            }
          }
          b'\x03' => {
            let (reason_s, np) = wal_read_str(buf, p2, end)
            if contains_wire_delimiter(reason_s) {
              raise CustodyRejected(
                code=@crypto_types.InvalidEncoding,
                key_id="",
                request_id="",
                reason="wal_invalid_unresolved_reason",
              )
            }
            p2 = np
            @crypto_types.Unresolved(reason_s)
          }
          _ =>
            raise CustodyRejected(
              code=@crypto_types.InvalidEncoding,
              key_id="",
              request_id="",
              reason="wal_invalid_outcome_tag",
            )
        }
        if p2 >= end {
          raise CustodyRejected(
            code=@crypto_types.InvalidEncoding,
            key_id="",
            request_id="",
            reason="wal_truncated_reconciliation_flag",
          )
        }
        let has_recon = buf[p2]
        p2 = p2 + 1
        let recon_opt : ReconciliationAttribution? = if has_recon == b'\x01' {
          let (op_id, rp1) = wal_read_str(buf, p2, end)
          if rp1 + 8 > end {
            raise CustodyRejected(
              code=@crypto_types.InvalidEncoding,
              key_id="",
              request_id="",
              reason="wal_truncated_reconciliation_epoch",
            )
          }
          let r_ep = wal_read_u64_be(buf, rp1).reinterpret_as_int64()
          let (r_reason, rp2) = wal_read_str(buf, rp1 + 8, end)
          if !has_non_whitespace_text(op_id) ||
            contains_wire_delimiter(op_id) ||
            !has_non_whitespace_text(r_reason) ||
            contains_wire_delimiter(r_reason) ||
            r_ep <= 0L {
            raise CustodyRejected(
              code=@crypto_types.InvalidEncoding,
              key_id="",
              request_id="",
              reason="wal_invalid_reconciliation_attribution",
            )
          }
          p2 = rp2
          Some({
            operator_id: op_id,
            fresh_recall_epoch: r_ep,
            reason: r_reason,
          })
        } else if has_recon == b'\x00' {
          None
        } else {
          raise CustodyRejected(
            code=@crypto_types.InvalidEncoding,
            key_id="",
            request_id="",
            reason="wal_invalid_reconciliation_flag",
          )
        }
        cur = p2
        let _ = j.update_entry(
          request_id,
          outcome,
          dispatched,
          reconciliation=recon_opt,
        )
      }
      _ =>
        raise CustodyRejected(
          code=@crypto_types.InvalidEncoding,
          key_id="",
          request_id="",
          reason="wal_unknown_op_tag",
        )
    }
  }
  if cur != end {
    raise CustodyRejected(
      code=@crypto_types.InvalidEncoding,
      key_id="",
      request_id="",
      reason="wal_payload_trailing_bytes",
    )
  }
  if j.journal_seq != rec.seq_no {
    raise CustodyRejected(
      code=@crypto_types.InvalidProof,
      key_id="",
      request_id="",
      reason="wal_record_sequence_mismatch_after_apply",
    )
  }
  if j.revocation_count() != rec.revocation_count {
    raise CustodyRejected(
      code=@crypto_types.InvalidProof,
      key_id="",
      request_id="",
      reason="wal_record_revocation_count_mismatch",
    )
  }
}

///|
fn split_v3_snapshot_and_wal(raw : Bytes) -> (Bytes, Bytes) {
  let needle = @utf8.encode("\nEND_SELUNE_CUSTODY_JOURNAL_V3|")
  let nlen = needle.length()
  let rlen = raw.length()
  if rlen <= nlen {
    return (raw, b"")
  }
  let mut found = -1
  let limit = rlen - nlen
  for i = 0; i <= limit; i = i + 1 {
    if raw[i] == needle[0] {
      let mut ok = true
      for j = 1; j < nlen; j = j + 1 {
        if raw[i + j] != needle[j] {
          ok = false
          break
        }
      }
      if ok {
        found = i
        break
      }
    }
  }
  if found < 0 {
    return (raw, b"")
  }
  let mut end_nl = -1
  for i = found + nlen; i < rlen; i = i + 1 {
    if raw[i] == b'\n' {
      end_nl = i
      break
    }
  }
  if end_nl < 0 || end_nl + 1 >= rlen {
    return (raw, b"")
  }
  let split_pos = end_nl + 1
  if !is_wal_record_prefix(raw, split_pos) {
    return (raw, b"")
  }
  (
    bytes_slice_copy(raw, 0, split_pos),
    bytes_slice_copy(raw, split_pos, rlen - split_pos),
  )
}

///|
fn verify_wal_tail_meta(
  base_lineage : String,
  base_seq : UInt64,
  base_rev_count : Int32,
  base_sha : Sha256StreamState,
  base_digest : @crypto_types.Digest32,
  wal_bytes : Bytes,
  ancestors : Array[ChainAnchorRecord],
) -> (DurableAnchor, Sha256StreamState, Int32) raise CustodyError {
  let sha_state = base_sha.clone()
  let mut cur_seq = base_seq
  let mut cur_digest = base_digest
  let mut offset = 0
  let mut count = 0
  let wlen = wal_bytes.length()
  while offset < wlen {
    let rec = parse_and_verify_wal_record_at(wal_bytes, offset)
    if rec.lineage_id != base_lineage {
      raise CustodyRejected(
        code=@crypto_types.ConflictDetected,
        key_id="",
        request_id="",
        reason="wal_record_lineage_mismatch",
      )
    }
    if rec.seq_no <= cur_seq {
      raise CustodyError::rollback_rejected("wal_record_sequence_not_monotonic")
    }
    if rec.revocation_count != base_rev_count {
      raise CustodyRejected(
        code=@crypto_types.InvalidProof,
        key_id="",
        request_id="",
        reason="wal_record_revocation_count_mismatch",
      )
    }
    if !ct_equal_bytes_internal(
        rec.prev_chain_hash.to_bytes(),
        cur_digest.to_bytes(),
      ) {
      raise CustodyRejected(
        code=@crypto_types.InvalidProof,
        key_id="",
        request_id="",
        reason="wal_record_chain_hash_break",
      )
    }
    let cur_hex = cur_digest.to_hex()
    let push_anc = if ancestors.is_empty() {
      true
    } else {
      let last = ancestors[ancestors.length() - 1]
      last.seq != cur_seq || last.snapshot_digest_hex != cur_hex
    }
    if push_anc {
      ancestors.push({ seq: cur_seq, snapshot_digest_hex: cur_hex, })
    }
    sha_state.update_slice(wal_bytes, offset, rec.total_len)
    cur_digest = sha_state.finalize_digest()
    cur_seq = rec.seq_no
    offset = offset + rec.total_len
    count = count + 1
  }
  (
    {
      lineage_id: base_lineage,
      high_water_seq: cur_seq,
      last_snapshot_digest: cur_digest,
    },
    sha_state,
    count,
  )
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
  priv entry_index : Map[String, Int32]
  priv entry_prev_same_id : Array[Int32]
  priv nonce_by_hex : Map[String, Array[Int32]]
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
  priv mut wal_base_snapshot : Bytes?
  priv mut wal_records : Array[Bytes]
  priv mut wal_sha_state : Sha256StreamState?
  priv mut wal_clean : Bool
  priv mut wal_force_checkpoint : Bool
  priv mut wal_estimated_bytes : Int32
  priv pending_wal_ops : Array[WalDeltaOp]
  priv mut pinned_checkpoint_anchor : ChainAnchorRecord?
  priv mut has_superseded_wal_binding : Bool
  priv lineage_id_bytes : Bytes
  priv wal_hmac_inner_base : Sha256StreamState
  priv wal_hmac_outer_base : Sha256StreamState
  priv journal_id : UInt64
  priv mut undo_epoch : UInt64
  priv undo_frames : Array[UndoSavepointFrame]
  priv undo_ops : Array[JournalUndoOp]
  priv mut ambiguous_io_fenced : Bool
  priv mut ambiguous_io_reason : String?
  priv is_undo_token : Bool
  priv mut undo_token_tampered : Bool
  priv undo_token_epoch : UInt64
  priv undo_saved_wal_len : Int32
  priv undo_owner_id : UInt64
  priv undo_wal_records_ref : Array[Bytes]
  priv mut stat_undo_snapshots : Int32
  priv mut stat_full_clones : Int32
  priv mut stat_auth_key_copies : Int32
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
  let lineage_id_bytes = match digest32_from_hex(lineage_id) {
    Some(d) => d.to_bytes()
    None => b""
  }
  let (wal_hmac_inner_base, wal_hmac_outer_base) = build_hmac_base_states(
    key_copy,
    @utf8.encode("selune:custody:wal-mac:v3:"),
  )
  let jid = alloc_unique_journal_id()
  {
    lineage_id,
    auth_key: key_copy,
    entries: [],
    reserved_nonces: [],
    key_meta: [],
    revoked_physical_keys: [],
    chain_history: [],
    entry_index: {},
    entry_prev_same_id: [],
    nonce_by_hex: {},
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
    wal_base_snapshot: None,
    wal_records: [],
    wal_sha_state: None,
    wal_clean: false,
    wal_force_checkpoint: true,
    wal_estimated_bytes: 0,
    pending_wal_ops: [],
    pinned_checkpoint_anchor: None,
    has_superseded_wal_binding: false,
    lineage_id_bytes,
    wal_hmac_inner_base,
    wal_hmac_outer_base,
    journal_id: jid,
    undo_epoch: 0UL,
    undo_frames: [],
    undo_ops: [],
    ambiguous_io_fenced: false,
    ambiguous_io_reason: None,
    is_undo_token: false,
    undo_token_tampered: false,
    undo_token_epoch: 0UL,
    undo_saved_wal_len: 0,
    undo_owner_id: 0UL,
    undo_wal_records_ref: [],
    stat_undo_snapshots: 0,
    stat_full_clones: 0,
    stat_auth_key_copies: 0,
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
fn CustodyJournal::rebuild_hot_indices(self : CustodyJournal) -> Unit {
  self.entry_index.clear()
  self.entry_prev_same_id.clear()
  for i = 0; i < self.entries.length(); i = i + 1 {
    let rid = self.entries[i].identity.request_id
    let prev = match self.entry_index.get(rid) {
      Some(p) => p
      None => -1
    }
    self.entry_prev_same_id.push(prev)
    self.entry_index.set(rid, i)
  }
  self.nonce_by_hex.clear()
  for i = 0; i < self.reserved_nonces.length(); i = i + 1 {
    let hex = self.reserved_nonces[i].nonce_hex
    match self.nonce_by_hex.get(hex) {
      Some(bucket) => bucket.push(i)
      None => self.nonce_by_hex.set(hex, [i])
    }
  }
}

///|
fn CustodyJournal::index_entry_at(self : CustodyJournal, idx : Int32) -> Unit {
  let rid = self.entries[idx].identity.request_id
  let prev = match self.entry_index.get(rid) {
    Some(p) => p
    None => -1
  }
  if idx == self.entry_prev_same_id.length() {
    self.entry_prev_same_id.push(prev)
  } else if idx >= 0 && idx < self.entry_prev_same_id.length() {
    self.entry_prev_same_id[idx] = prev
  } else {
    self.rebuild_hot_indices()
    return
  }
  self.entry_index.set(rid, idx)
}

///|
fn CustodyJournal::index_nonce_at(self : CustodyJournal, idx : Int32) -> Unit {
  let hex = self.reserved_nonces[idx].nonce_hex
  match self.nonce_by_hex.get(hex) {
    Some(bucket) => bucket.push(idx)
    None => self.nonce_by_hex.set(hex, [idx])
  }
}

///|
fn CustodyJournal::truncate_entries_to(
  self : CustodyJournal,
  target_len : Int32,
) -> Unit {
  while self.entries.length() > target_len {
    let popped_idx = self.entries.length() - 1
    let prev_idx = if self.entry_prev_same_id.length() == self.entries.length() {
      match self.entry_prev_same_id.pop() {
        Some(p) => p
        None => -1
      }
    } else {
      -2
    }
    match self.entries.pop() {
      Some(removed) => {
        let rid = removed.identity.request_id
        match self.entry_index.get(rid) {
          Some(cur_idx) if cur_idx == popped_idx => {
            // B-09: O(1) restore of earlier same-id index via `entry_prev_same_id`.
            if prev_idx >= 0 && prev_idx < self.entries.length() {
              self.entry_index.set(rid, prev_idx)
            } else if prev_idx == -1 {
              self.entry_index.remove(rid)
            } else {
              self.rebuild_hot_indices()
              return
            }
          }
          _ => ()
        }
      }
      None => break
    }
  }
}

///|
fn CustodyJournal::truncate_nonces_to(
  self : CustodyJournal,
  target_len : Int32,
) -> Unit {
  while self.reserved_nonces.length() > target_len {
    let popped_idx = self.reserved_nonces.length() - 1
    match self.reserved_nonces.pop() {
      Some(removed) =>
        match self.nonce_by_hex.get(removed.nonce_hex) {
          Some(bucket) => {
            if !bucket.is_empty() &&
              bucket[bucket.length() - 1] == popped_idx {
              let _ = bucket.pop()
            } else {
              let kept : Array[Int32] = []
              for b in bucket {
                if b != popped_idx {
                  kept.push(b)
                }
              }
              bucket.clear()
              for b in kept {
                bucket.push(b)
              }
            }
            if bucket.is_empty() {
              self.nonce_by_hex.remove(removed.nonce_hex)
            }
          }
          None => ()
        }
      None => break
    }
  }
}

///|
fn CustodyJournal::should_record_hot_undo_op(self : CustodyJournal) -> Bool {
  if self.undo_frames.is_empty() {
    return false
  }
  !self.undo_frames[self.undo_frames.length() - 1].has_cold_backup
}

///|
fn CustodyJournal::record_cold_undo_backup_if_active(
  self : CustodyJournal,
) -> Unit {
  if !self.undo_frames.is_empty() {
    let top_idx = self.undo_frames.length() - 1
    if !self.undo_frames[top_idx].has_cold_backup {
      let sha_copy : Sha256StreamState? = match self.wal_sha_state {
        Some(st) => Some(st.clone())
        None => None
      }
      self.undo_ops.push(
        UndoColdBackup({
          entries: self.entries.copy(),
          reserved_nonces: self.reserved_nonces.copy(),
          key_meta: self.key_meta.copy(),
          revoked_physical_keys: self.revoked_physical_keys.copy(),
          chain_history: self.chain_history.copy(),
          wal_records: self.wal_records.copy(),
          pending_wal_ops: self.pending_wal_ops.copy(),
          wal_sha_state: sha_copy,
          has_superseded_wal_binding: self.has_superseded_wal_binding,
        }),
      )
      self.undo_frames[top_idx].has_cold_backup = true
    }
  }
}

///|
fn CustodyJournal::clear_undo_mark(self : CustodyJournal) -> Unit {
  self.undo_frames.clear()
  self.undo_ops.clear()
}

///|
fn CustodyJournal::ensure_not_ambiguous_fenced(
  self : CustodyJournal,
  key_id : String,
  request_id : String,
) -> Unit raise CustodyError {
  if self.is_undo_token {
    self.undo_token_tampered = true
    raise CustodyRejected(
      code=@crypto_types.ForbiddenCapability,
      key_id~,
      request_id~,
      reason="rollback_token_is_immutable",
    )
  }
  if self.ambiguous_io_fenced {
    let detail = match self.ambiguous_io_reason {
      Some(r) => r
      None => "ambiguous_io"
    }
    raise CustodyRejected(
      code=@crypto_types.UnresolvedProviderOutcome,
      key_id~,
      request_id~,
      reason="journal_fenced_after_ambiguous_io:" + detail,
    )
  }
}

///|
fn CustodyJournal::is_ambiguous_io_fenced(self : CustodyJournal) -> Bool {
  self.ambiguous_io_fenced
}

///|
fn CustodyJournal::invalidate_cached_snapshot(self : CustodyJournal) -> Unit {
  self.record_cold_undo_backup_if_active()
  self.last_persisted_snapshot = None
  self.wal_clean = false
  self.wal_force_checkpoint = true
  self.pending_wal_ops.clear()
}

///|
fn CustodyJournal::record_wal_delta(
  self : CustodyJournal,
  op : WalDeltaOp,
  est_bytes : Int32,
) -> Unit {
  if self.should_record_hot_undo_op() {
    self.undo_ops.push(UndoTruncatePendingWal(self.pending_wal_ops.length()))
  }
  self.last_persisted_snapshot = None
  self.wal_clean = false
  self.pending_wal_ops.push(op)
  self.wal_estimated_bytes = self.wal_estimated_bytes + est_bytes
}

///|
fn CustodyJournal::commit_checkpoint_snapshot(
  self : CustodyJournal,
  bytes : Bytes,
  sha_state : Sha256StreamState,
  digest : @crypto_types.Digest32,
) -> Unit {
  let hex = digest.to_hex()
  let mut already_recorded = false
  if !self.chain_history.is_empty() {
    let last = self.chain_history[self.chain_history.length() - 1]
    if last.seq == self.journal_seq && last.snapshot_digest_hex == hex {
      already_recorded = true
    }
  }
  if !already_recorded {
    self.chain_history.push({ seq: self.journal_seq, snapshot_digest_hex: hex, })
  }
  self.prev_snapshot_digest = digest
  self.last_persisted_snapshot = Some(bytes)
  self.wal_base_snapshot = Some(bytes)
  // R1-06: Assign a fresh array instead of mutating in place so any captured
  // undo snapshot's `undo_wal_records_ref[0..<undo_saved_wal_len]` stays immutable.
  self.wal_records = []
  self.wal_sha_state = Some(sha_state)
  self.wal_clean = true
  self.wal_force_checkpoint = false
  self.wal_estimated_bytes = bytes.length()
  self.pending_wal_ops.clear()
  self.pinned_checkpoint_anchor = Some({
    seq: self.journal_seq,
    snapshot_digest_hex: hex,
  })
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
/// Deep detached copy sharing immutable `auth_key` reference (zero unzeroized key copies).
/// Used only on cold compaction fallback or explicit detached-writer tests, never on the hot path.
fn CustodyJournal::clone_state(self : CustodyJournal) -> CustodyJournal {
  self.stat_full_clones = self.stat_full_clones + 1
  let sha_copy : Sha256StreamState? = match self.wal_sha_state {
    Some(st) => Some(st.clone())
    None => None
  }
  let cloned : CustodyJournal = {
    lineage_id: self.lineage_id,
    auth_key: self.auth_key,
    entries: self.entries.copy(),
    reserved_nonces: self.reserved_nonces.copy(),
    key_meta: self.key_meta.copy(),
    revoked_physical_keys: self.revoked_physical_keys.copy(),
    chain_history: self.chain_history.copy(),
    entry_index: {},
    entry_prev_same_id: [],
    nonce_by_hex: {},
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
    wal_base_snapshot: self.wal_base_snapshot,
    wal_records: self.wal_records.copy(),
    wal_sha_state: sha_copy,
    wal_clean: self.wal_clean,
    wal_force_checkpoint: self.wal_force_checkpoint,
    wal_estimated_bytes: self.wal_estimated_bytes,
    pending_wal_ops: self.pending_wal_ops.copy(),
    pinned_checkpoint_anchor: self.pinned_checkpoint_anchor,
    has_superseded_wal_binding: self.has_superseded_wal_binding,
    lineage_id_bytes: self.lineage_id_bytes,
    wal_hmac_inner_base: self.wal_hmac_inner_base,
    wal_hmac_outer_base: self.wal_hmac_outer_base,
    journal_id: alloc_unique_journal_id(),
    undo_epoch: 0UL,
    undo_frames: [],
    undo_ops: [],
    ambiguous_io_fenced: self.ambiguous_io_fenced,
    ambiguous_io_reason: self.ambiguous_io_reason,
    is_undo_token: false,
    undo_token_tampered: false,
    undo_token_epoch: 0UL,
    undo_saved_wal_len: self.wal_records.length(),
    undo_owner_id: 0UL,
    undo_wal_records_ref: [],
    stat_undo_snapshots: 0,
    stat_full_clones: 0,
    stat_auth_key_copies: 0,
  }
  cloned.rebuild_hot_indices()
  cloned
}

///|
#warnings("-unused_value")
fn CustodyJournal::fork_detached_copy_for_test(
  self : CustodyJournal,
) -> CustodyJournal {
  self.clone_state()
}

///|
#warnings("-unused_value")
fn CustodyJournal::hot_path_stats_for_test(
  self : CustodyJournal,
) -> (Int32, Int32, Int32) {
  (self.stat_undo_snapshots, self.stat_full_clones, self.stat_auth_key_copies)
}

///|
fn CustodyJournal::capture_undo_scalars(
  self : CustodyJournal,
  immutable_export_opt : Bytes?,
) -> UndoCapturedScalars {
  {
    prev_snapshot_digest: self.prev_snapshot_digest,
    last_persisted_snapshot: immutable_export_opt,
    journal_seq: self.journal_seq,
    compaction_count: self.compaction_count,
    checkpoint_seq: self.checkpoint_seq,
    compacted_entry_count: self.compacted_entry_count,
    compacted_nonce_count: self.compacted_nonce_count,
    compacted_chain_count: self.compacted_chain_count,
    checkpoint_digest: self.checkpoint_digest,
    compaction_threshold_bytes: self.compaction_threshold_bytes,
    holder_transfer_epoch: self.holder_transfer_epoch,
    wal_base_snapshot: self.wal_base_snapshot,
    wal_clean: self.wal_clean,
    wal_force_checkpoint: self.wal_force_checkpoint,
    wal_estimated_bytes: self.wal_estimated_bytes,
    pinned_checkpoint_anchor: self.pinned_checkpoint_anchor,
    has_superseded_wal_binding: self.has_superseded_wal_binding,
    saved_wal_len: self.wal_records.length(),
  }
}

///|
fn saved_token_matches_captured(
  saved : CustodyJournal,
  cap : UndoCapturedScalars,
) -> Bool {
  saved.entries.is_empty() &&
  saved.reserved_nonces.is_empty() &&
  saved.key_meta.is_empty() &&
  saved.revoked_physical_keys.is_empty() &&
  saved.chain_history.is_empty() &&
  saved.prev_snapshot_digest == cap.prev_snapshot_digest &&
  saved.journal_seq == cap.journal_seq &&
  saved.compaction_count == cap.compaction_count &&
  saved.checkpoint_seq == cap.checkpoint_seq &&
  saved.compacted_entry_count == cap.compacted_entry_count &&
  saved.compacted_nonce_count == cap.compacted_nonce_count &&
  saved.compacted_chain_count == cap.compacted_chain_count &&
  saved.checkpoint_digest == cap.checkpoint_digest &&
  saved.compaction_threshold_bytes == cap.compaction_threshold_bytes &&
  saved.holder_transfer_epoch == cap.holder_transfer_epoch &&
  saved.wal_clean == cap.wal_clean &&
  saved.wal_force_checkpoint == cap.wal_force_checkpoint &&
  saved.wal_estimated_bytes == cap.wal_estimated_bytes &&
  saved.has_superseded_wal_binding == cap.has_superseded_wal_binding &&
  saved.undo_saved_wal_len == cap.saved_wal_len
}

///|
fn CustodyJournal::capture_rollback_token_internal(
  self : CustodyJournal,
  count_in_stats~ : Bool = true,
) -> RollbackToken {
  if self.is_undo_token {
    self.undo_token_tampered = true
    return {
      owner_journal_id: 0UL,
      epoch: 0UL,
      lineage_id: self.lineage_id,
      sequence: self.journal_seq,
      export_snapshot: None,
      wal_base_snapshot: None,
      wal_records_ref: [],
      saved_wal_len: 0,
    }
  }
  if count_in_stats {
    self.stat_undo_snapshots = self.stat_undo_snapshots + 1
  }
  self.undo_epoch = self.undo_epoch + 1UL
  let epoch = self.undo_epoch
  let immutable_export_opt : Bytes? = match self.last_persisted_snapshot {
    Some(b) => Some(b)
    None =>
      if self.wal_clean && self.wal_base_snapshot is Some(_) {
        None
      } else {
        Some(@utf8.encode(self.build_next_snapshot_text()))
      }
  }
  let captured = self.capture_undo_scalars(immutable_export_opt)
  self.undo_frames.push({
    epoch,
    ops_start: self.undo_ops.length(),
    has_cold_backup: false,
    captured,
  })
  {
    owner_journal_id: self.journal_id,
    epoch,
    lineage_id: self.lineage_id,
    sequence: self.journal_seq,
    export_snapshot: immutable_export_opt,
    wal_base_snapshot: self.wal_base_snapshot,
    wal_records_ref: self.wal_records,
    saved_wal_len: self.wal_records.length(),
  }
}

///|
/// Capture an immutable, sealed, O(1) rollback token (`R1-06`, `R1-07`) with zero public
/// setters and zero mutable fields, bound strictly to this journal's unique identity.
pub fn CustodyJournal::capture_rollback_token(
  self : CustodyJournal,
) -> RollbackToken {
  self.capture_rollback_token_internal()
}

///|
/// Bounded O(1) rollback checkpoint token: captures authoritative immutable scalar state
/// on `self.undo_frames` bound to `self.journal_id` and returns an immutable token wrapper
/// that rejects all mutators and fails closed if mutated (`V032-H-028`, `R1-06`, `R1-07`).
fn CustodyJournal::capture_bounded_undo_token(
  self : CustodyJournal,
  count_in_stats~ : Bool = true,
) -> CustodyJournal {
  let tok = self.capture_rollback_token_internal(count_in_stats~)
  let captured = if !self.undo_frames.is_empty() &&
    self.undo_frames[self.undo_frames.length() - 1].epoch == tok.epoch &&
    tok.owner_journal_id == self.journal_id {
    self.undo_frames[self.undo_frames.length() - 1].captured
  } else {
    self.capture_undo_scalars(tok.export_snapshot)
  }
  {
    lineage_id: self.lineage_id,
    auth_key: self.auth_key,
    entries: [],
    reserved_nonces: [],
    key_meta: [],
    revoked_physical_keys: [],
    chain_history: [],
    entry_index: {},
    entry_prev_same_id: [],
    nonce_by_hex: {},
    prev_snapshot_digest: captured.prev_snapshot_digest,
    last_persisted_snapshot: captured.last_persisted_snapshot,
    journal_seq: captured.journal_seq,
    compaction_count: captured.compaction_count,
    checkpoint_seq: captured.checkpoint_seq,
    compacted_entry_count: captured.compacted_entry_count,
    compacted_nonce_count: captured.compacted_nonce_count,
    compacted_chain_count: captured.compacted_chain_count,
    checkpoint_digest: captured.checkpoint_digest,
    compaction_threshold_bytes: captured.compaction_threshold_bytes,
    holder_transfer_epoch: captured.holder_transfer_epoch,
    wal_base_snapshot: captured.wal_base_snapshot,
    wal_records: [],
    wal_sha_state: None,
    wal_clean: captured.wal_clean,
    wal_force_checkpoint: captured.wal_force_checkpoint,
    wal_estimated_bytes: captured.wal_estimated_bytes,
    pending_wal_ops: [],
    pinned_checkpoint_anchor: captured.pinned_checkpoint_anchor,
    has_superseded_wal_binding: captured.has_superseded_wal_binding,
    lineage_id_bytes: self.lineage_id_bytes,
    wal_hmac_inner_base: self.wal_hmac_inner_base,
    wal_hmac_outer_base: self.wal_hmac_outer_base,
    journal_id: alloc_unique_journal_id(),
    undo_epoch: 0UL,
    undo_frames: [],
    undo_ops: [],
    ambiguous_io_fenced: self.ambiguous_io_fenced,
    ambiguous_io_reason: self.ambiguous_io_reason,
    is_undo_token: true,
    undo_token_tampered: tok.owner_journal_id == 0UL,
    undo_token_epoch: tok.epoch,
    undo_saved_wal_len: tok.saved_wal_len,
    undo_owner_id: tok.owner_journal_id,
    undo_wal_records_ref: tok.wal_records_ref,
    stat_undo_snapshots: 0,
    stat_full_clones: 0,
    stat_auth_key_copies: 0,
  }
}

///|
fn CustodyJournal::apply_undo_frame_rollback(
  self : CustodyJournal,
  found_frame : Int32,
) -> Unit {
  let frame = self.undo_frames[found_frame]
  let ops_start = frame.ops_start
  let cap = frame.captured
  let mut i = self.undo_ops.length() - 1
  while i >= ops_start {
    match self.undo_ops[i] {
      UndoTruncateEntries(old_len) => self.truncate_entries_to(old_len)
      UndoReplaceEntry(idx, old_rec) =>
        if idx >= 0 && idx < self.entries.length() {
          self.entries[idx] = old_rec
          self.entry_index.set(old_rec.identity.request_id, idx)
        }
      UndoTruncateNonces(old_len) => self.truncate_nonces_to(old_len)
      UndoTruncatePendingWal(old_len) =>
        while self.pending_wal_ops.length() > old_len {
          let _ = self.pending_wal_ops.pop()
        }
      UndoColdBackup(backup) => {
        self.entries.clear()
        for e in backup.entries {
          self.entries.push(e)
        }
        self.reserved_nonces.clear()
        for n in backup.reserved_nonces {
          self.reserved_nonces.push(n)
        }
        self.key_meta.clear()
        for m in backup.key_meta {
          self.key_meta.push(m)
        }
        self.revoked_physical_keys.clear()
        for r in backup.revoked_physical_keys {
          self.revoked_physical_keys.push(r)
        }
        self.chain_history.clear()
        for c in backup.chain_history {
          self.chain_history.push(c)
        }
        // R1-06: Copy-on-replace keeps earlier snapshot references immutable.
        self.wal_records = backup.wal_records.copy()
        self.pending_wal_ops.clear()
        for op in backup.pending_wal_ops {
          self.pending_wal_ops.push(op)
        }
        self.wal_sha_state = match backup.wal_sha_state {
          Some(st) => Some(st.clone())
          None => None
        }
        self.has_superseded_wal_binding = backup.has_superseded_wal_binding
        self.rebuild_hot_indices()
      }
    }
    i = i - 1
  }
  // Pop replayed undo ops and inner savepoint frames while PRESERVING outer frames (`R1-07`).
  while self.undo_ops.length() > ops_start {
    let _ = self.undo_ops.pop()
  }
  while self.undo_frames.length() > found_frame {
    let _ = self.undo_frames.pop()
  }
  // Restore ALL scalar fields strictly from owner-side immutable `cap` (`R1-06`).
  self.prev_snapshot_digest = cap.prev_snapshot_digest
  self.last_persisted_snapshot = cap.last_persisted_snapshot
  self.journal_seq = cap.journal_seq
  self.compaction_count = cap.compaction_count
  self.checkpoint_seq = cap.checkpoint_seq
  self.compacted_entry_count = cap.compacted_entry_count
  self.compacted_nonce_count = cap.compacted_nonce_count
  self.compacted_chain_count = cap.compacted_chain_count
  self.checkpoint_digest = cap.checkpoint_digest
  self.compaction_threshold_bytes = cap.compaction_threshold_bytes
  self.holder_transfer_epoch = cap.holder_transfer_epoch
  self.wal_base_snapshot = cap.wal_base_snapshot
  self.wal_clean = cap.wal_clean
  self.wal_force_checkpoint = cap.wal_force_checkpoint
  self.wal_estimated_bytes = cap.wal_estimated_bytes
  self.pinned_checkpoint_anchor = cap.pinned_checkpoint_anchor
  self.has_superseded_wal_binding = cap.has_superseded_wal_binding
}

///|
/// Roll back in-memory journal state to an immutable, owner-bound `RollbackToken`
/// (`R1-06`). Rejects foreign, zeroed, or stale/already-consumed tokens BEFORE any
/// journal state change and fences the journal fail-closed.
pub fn CustodyJournal::restore_rollback_token(
  self : CustodyJournal,
  token : RollbackToken,
) -> Unit {
  if self.is_undo_token {
    self.undo_token_tampered = true
    return
  }
  if self.ambiguous_io_fenced {
    return
  }
  if token.owner_journal_id == 0UL || token.owner_journal_id != self.journal_id {
    self.ambiguous_io_fenced = true
    self.ambiguous_io_reason = Some("foreign_undo_token_rejected")
    self.clear_undo_mark()
    return
  }
  if token.epoch == 0UL {
    self.ambiguous_io_fenced = true
    self.ambiguous_io_reason = Some("stale_or_unauthenticated_undo_token")
    self.clear_undo_mark()
    return
  }
  let mut found_frame = -1
  for idx = self.undo_frames.length() - 1; idx >= 0; idx = idx - 1 {
    if self.undo_frames[idx].epoch == token.epoch {
      found_frame = idx
      break
    }
  }
  if found_frame < 0 {
    self.ambiguous_io_fenced = true
    self.ambiguous_io_reason = Some("stale_or_unauthenticated_undo_token")
    self.clear_undo_mark()
    return
  }
  self.apply_undo_frame_rollback(found_frame)
}

///|
fn CustodyJournal::restore_state(
  self : CustodyJournal,
  saved : CustodyJournal,
) -> Unit {
  if self.is_undo_token {
    self.undo_token_tampered = true
    return
  }
  if self.ambiguous_io_fenced {
    // Fail-closed: never perform unauthenticated rollback after an ambiguous I/O fault.
    return
  }
  // R1-06: Reject non-token mutable clones, foreign tokens, tampered tokens, stale epochs,
  // or any scalar integrity drift BEFORE performing ANY state mutation on `self`.
  if !saved.is_undo_token {
    self.ambiguous_io_fenced = true
    self.ambiguous_io_reason = Some("non_token_snapshot_rollback_rejected")
    self.clear_undo_mark()
    return
  }
  if saved.undo_owner_id == 0UL || saved.undo_owner_id != self.journal_id {
    self.ambiguous_io_fenced = true
    self.ambiguous_io_reason = Some("foreign_undo_token_rejected")
    self.clear_undo_mark()
    return
  }
  if saved.undo_token_tampered {
    self.ambiguous_io_fenced = true
    self.ambiguous_io_reason = Some("mutated_undo_token_rejected")
    self.clear_undo_mark()
    return
  }
  let mut found_frame = -1
  for idx = self.undo_frames.length() - 1; idx >= 0; idx = idx - 1 {
    if self.undo_frames[idx].epoch == saved.undo_token_epoch {
      found_frame = idx
      break
    }
  }
  if found_frame < 0 {
    // Stale or mismatched undo token: fence route rather than performing unauthenticated rollback.
    self.ambiguous_io_fenced = true
    self.ambiguous_io_reason = Some("stale_or_unauthenticated_undo_token")
    self.clear_undo_mark()
    return
  }
  if !saved_token_matches_captured(saved, self.undo_frames[found_frame].captured) {
    self.ambiguous_io_fenced = true
    self.ambiguous_io_reason = Some("undo_token_scalar_integrity_mismatch")
    self.clear_undo_mark()
    return
  }
  self.apply_undo_frame_rollback(found_frame)
}

///|
pub fn CustodyJournal::lookup_request(
  self : CustodyJournal,
  request_id : String,
) -> JournalRecord? {
  match self.entry_index.get(request_id) {
    Some(idx) if idx >= 0 && idx < self.entries.length() =>
      if self.entries[idx].identity.request_id == request_id {
        Some(self.entries[idx])
      } else {
        for i = self.entries.length() - 1; i >= 0; i = i - 1 {
          if self.entries[i].identity.request_id == request_id {
            return Some(self.entries[i])
          }
        }
        None
      }
    _ => None
  }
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
  self.ensure_not_ambiguous_fenced("", "")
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
/// Capture an O(1) bounded per-attempt undo checkpoint before attempting a durable sink flush
/// (zero O(N) array clones and zero `auth_key` copies, `V032-H-028`).
pub fn CustodyJournal::clone_snapshot(self : CustodyJournal) -> CustodyJournal {
  self.capture_bounded_undo_token()
}

///|
/// Roll back in-memory journal state to a previously captured checkpoint on definite
/// pre-commit sink failure. Refuses unauthenticated rollback after an ambiguous I/O fault.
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
  self.ensure_not_ambiguous_fenced("", "")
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

  // 3. Bound chain_history to the latest `JOURNAL_MAX_CHAIN_HISTORY` records (ALWAYS preserving tip
  //    AND any pinned external-anchor checkpoint ancestor so crash recovery can never orphan `.anchor`).
  let kept_chain : Array[ChainAnchorRecord] = []
  let mut pruned_chains = 0
  let chain_len = self.chain_history.length()
  let mut pinned_idx = -1
  match self.pinned_checkpoint_anchor {
    Some(pin) =>
      for i = 0; i < chain_len; i = i + 1 {
        if self.chain_history[i].seq == pin.seq &&
          self.chain_history[i].snapshot_digest_hex == pin.snapshot_digest_hex {
          pinned_idx = i
          break
        }
      }
    None => ()
  }
  let keep_tail_budget = if pinned_idx >= 0 &&
    chain_len - JOURNAL_MAX_CHAIN_HISTORY > pinned_idx {
    JOURNAL_MAX_CHAIN_HISTORY - 1
  } else {
    JOURNAL_MAX_CHAIN_HISTORY
  }
  let drop_chain_count = if chain_len > keep_tail_budget {
    chain_len - keep_tail_budget
  } else {
    0
  }
  for i = 0; i < chain_len; i = i + 1 {
    let c = self.chain_history[i]
    let is_pinned_before_tail = pinned_idx == i && i < drop_chain_count
    if i < drop_chain_count && !is_pinned_before_tail {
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

  self.record_cold_undo_backup_if_active()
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
  self.rebuild_hot_indices()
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
  if self.is_undo_token {
    self.undo_token_tampered = true
    return {
      compaction_count: self.compaction_count,
      checkpoint_seq: self.checkpoint_seq,
      pruned_entries: 0,
      pruned_nonces: 0,
      pruned_chain_records: 0,
      retained_entries: self.entries.length(),
      retained_nonces: self.reserved_nonces.length(),
      retained_keys: self.key_meta.length(),
      retained_revocations: self.revocation_count(),
      checkpoint_digest: self.checkpoint_digest,
    }
  }
  if self.ambiguous_io_fenced {
    return {
      compaction_count: self.compaction_count,
      checkpoint_seq: self.checkpoint_seq,
      pruned_entries: 0,
      pruned_nonces: 0,
      pruned_chain_records: 0,
      retained_entries: self.entries.length(),
      retained_nonces: self.reserved_nonces.length(),
      retained_keys: self.key_meta.length(),
      retained_revocations: self.revocation_count(),
      checkpoint_digest: self.checkpoint_digest,
    }
  }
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
/// Uses O(1) authenticated chained binary WAL records when appending request/nonce/outcome deltas
/// to a persistent sink, and automatically checkpoints/compacts into a full V3 snapshot every
/// `WAL_COMPACT_INTERVAL` records, on key/revocation/compaction transitions, or before the
/// `compaction_threshold_bytes` cap.
pub fn CustodyJournal::flush_to_sink(
  self : CustodyJournal,
  sink : &DurableJournalSink,
  key_id~ : String = "",
  request_id~ : String = "",
) -> Unit raise CustodyError {
  self.ensure_not_ambiguous_fenced(key_id, request_id)
  let can_wal = sink.is_persistent_storage() &&
    !self.wal_force_checkpoint &&
    self.wal_base_snapshot is Some(_) &&
    self.wal_sha_state is Some(_) &&
    !self.pending_wal_ops.is_empty() &&
    self.pending_wal_ops.length() <= WAL_MAX_OPS_PER_RECORD &&
    self.wal_records.length() < WAL_COMPACT_INTERVAL &&
    self.wal_estimated_bytes < self.compaction_threshold_bytes
  if can_wal {
    let seq = self.sequence_u64()
    let wal_bytes = encode_wal_record_fast(
      self.lineage_id_bytes,
      self.wal_hmac_inner_base,
      self.wal_hmac_outer_base,
      seq,
      self.revocation_count(),
      self.prev_snapshot_digest,
      self.pending_wal_ops,
    )
    let next_sha = self.wal_sha_state.unwrap().clone()
    next_sha.update_bytes(wal_bytes)
    let next_digest = next_sha.finalize_digest()
    let mut fallback_to_checkpoint = false
    match sink.persist_snapshot(wal_bytes, seq) {
      Ok(_) => ()
      Err(CustodyRejected(reason="wal_append_requires_base_snapshot", ..)) =>
        fallback_to_checkpoint = true
      Err(err) => {
        if is_ambiguous_journal_sink_error(err) {
          self.ambiguous_io_fenced = true
          self.ambiguous_io_reason = Some(err.safe_summary())
          self.clear_undo_mark()
        }
        raise err
      }
    }
    if !fallback_to_checkpoint {
      let expected_anchor : DurableAnchor = {
        lineage_id: self.lineage_id(),
        high_water_seq: seq,
        last_snapshot_digest: next_digest,
      }
      match sink.read_anchor() {
        Ok(Some(actual)) if actual == expected_anchor => ()
        Ok(_) => {
          self.ambiguous_io_fenced = true
          self.ambiguous_io_reason = Some("sink_readback_anchor_mismatch")
          self.clear_undo_mark()
          raise CustodyRejected(
            code=@crypto_types.UnresolvedProviderOutcome,
            key_id~,
            request_id~,
            reason="sink_readback_anchor_mismatch",
          )
        }
        Err(err) => {
          if is_ambiguous_journal_sink_error(err) {
            self.ambiguous_io_fenced = true
            self.ambiguous_io_reason = Some(err.safe_summary())
            self.clear_undo_mark()
          }
          raise err
        }
      }
      let hex = next_digest.to_hex()
      let push_chain = if self.chain_history.is_empty() {
        true
      } else {
        let last = self.chain_history[self.chain_history.length() - 1]
        last.seq != seq || last.snapshot_digest_hex != hex
      }
      if push_chain {
        self.chain_history.push({ seq, snapshot_digest_hex: hex, })
      }
      self.prev_snapshot_digest = next_digest
      self.wal_sha_state = Some(next_sha)
      self.wal_records.push(wal_bytes)
      self.pending_wal_ops.clear()
      self.wal_clean = true
      self.last_persisted_snapshot = None
      self.clear_undo_mark()
      return
    }
  }

  let mut bytes = @utf8.encode(self.build_next_snapshot_text())
  let mut pre_compact_sp : RollbackToken? = None
  if bytes.length() >= self.compaction_threshold_bytes {
    // R1-07: Take a nested inner immutable savepoint token so definite persistence failure
    // restores pre-compaction state WITHOUT clearing any outer caller's active undo frame!
    pre_compact_sp = Some(
      self.capture_rollback_token_internal(count_in_stats=false),
    )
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
  let base_sha = Sha256StreamState::from_bytes(bytes)
  let digest = base_sha.finalize_digest()
  // R1-04: Mint a sealed `AuthenticatedCompactionProof` by authenticating the exact
  // replacement bytes with keyed HMAC-SHA256 + sink anchor continuity before any WAL cleanup.
  let proof_opt : AuthenticatedCompactionProof? = if sink.is_persistent_storage() {
    try {
      let pre_anchor = match sink.read_anchor() {
        Ok(a) => a
        Err(_) => None
      }
      Some(
        self.verify_and_mint_compaction_proof(
          bytes,
          pre_anchor,
          sink.high_water_sequence(),
        ),
      )
    } catch {
      _ => None
    }
  } else {
    None
  }
  let persist_res = match proof_opt {
    Some(proof) =>
      with_authenticated_compaction_proof(proof, fn() {
        sink.persist_snapshot(bytes, seq)
      })
    None => sink.persist_snapshot(bytes, seq)
  }
  match persist_res {
    Ok(_) => ()
    Err(err) => {
      if is_ambiguous_journal_sink_error(err) {
        self.ambiguous_io_fenced = true
        self.ambiguous_io_reason = Some(err.safe_summary())
        self.clear_undo_mark()
      } else {
        match pre_compact_sp {
          Some(saved_sp) => self.restore_rollback_token(saved_sp)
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
    Ok(_) => {
      self.ambiguous_io_fenced = true
      self.ambiguous_io_reason = Some("sink_readback_anchor_mismatch")
      self.clear_undo_mark()
      raise CustodyRejected(
        code=@crypto_types.UnresolvedProviderOutcome,
        key_id~,
        request_id~,
        reason="sink_readback_anchor_mismatch",
      )
    }
    Err(err) => {
      if is_ambiguous_journal_sink_error(err) {
        self.ambiguous_io_fenced = true
        self.ambiguous_io_reason = Some(err.safe_summary())
        self.clear_undo_mark()
      }
      raise err
    }
  }
  self.commit_checkpoint_snapshot(bytes, base_sha, digest)
  self.clear_undo_mark()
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
  let res : Result[(CustodyJournal, AuthenticatedCompactionProof), CustodyError] = Ok(
    CustodyJournal::import_framed_bytes_authenticated_with_proof(
      raw,
      auth_key,
      expected_anchor=anchor,
      min_high_water_seq=sink.high_water_sequence(),
    ),
  ) catch {
    err => Err(err)
  }
  zeroize_fixed(auth_key)
  let (journal, compaction_proof) = match res {
    Ok(pair) => pair
    Err(err) => raise err
  }
  let promoted = journal.promote_pending_to_unresolved()
  if promoted > 0 {
    journal.flush_to_sink(sink)
  } else {
    let need_anchor_sync = match anchor {
      Some(a) =>
        journal.sequence_u64() > a.high_water_seq ||
        (sink.is_persistent_storage() &&
          (!journal.wal_records.is_empty() || journal.has_superseded_wal_binding))
      None => false
    }
    if need_anchor_sync {
      let seq = journal.sequence_u64()
      let digest = sha256_digest32(raw)
      match
        with_authenticated_compaction_proof(compaction_proof, fn() {
          sink.persist_snapshot(raw, seq)
        }) {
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
  if self.is_undo_token {
    self.undo_token_tampered = true
    return
  }
  if self.ambiguous_io_fenced {
    return
  }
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
  self.ensure_not_ambiguous_fenced(key_id, "")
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
/// Uses O(1) indexed lookup by canonical nonce hex (`V032-H-028`).
pub fn CustodyJournal::is_nonce_reserved(
  self : CustodyJournal,
  physical_key_hex : String,
  nonce : @crypto_types.NonceIdentity,
) -> Bool raise CustodyError {
  let canon_hex = canonicalize_nonce_hex(nonce.nonce_hex)
  match self.nonce_by_hex.get(canon_hex) {
    Some(bucket) => {
      for idx in bucket {
        if idx >= 0 && idx < self.reserved_nonces.length() {
          let rec = self.reserved_nonces[idx]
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
      }
      false
    }
    None => false
  }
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
  if self.is_undo_token {
    self.undo_token_tampered = true
    return 0
  }
  if self.ambiguous_io_fenced {
    return 0
  }
  let mut has_pending = false
  for i = 0; i < self.entries.length(); i = i + 1 {
    if self.entries[i].outcome is @crypto_types.Pending {
      has_pending = true
      break
    }
  }
  if !has_pending {
    return 0
  }
  self.record_cold_undo_backup_if_active()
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
  if self.should_record_hot_undo_op() {
    self.undo_ops.push(UndoTruncateNonces(self.reserved_nonces.length()))
  }
  self.last_persisted_snapshot = None
  self.wal_clean = false
  let idx = self.reserved_nonces.length()
  self.reserved_nonces.push({
    key_id: nonce.key_id,
    physical_key_hex,
    key_epoch: nonce.key_epoch,
    nonce_hex: canon_hex,
    request_id,
  })
  self.index_nonce_at(idx)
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
  self.ensure_not_ambiguous_fenced(identity.key_id, identity.request_id)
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

  if self.should_record_hot_undo_op() {
    self.undo_ops.push(UndoTruncateEntries(self.entries.length()))
  }
  let entry_idx = self.entries.length()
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
  self.index_entry_at(entry_idx)
  self.journal_seq = self.journal_seq + 1UL
  self.record_wal_delta(
    WalOpRecordPending(
      identity,
      op,
      stored_nonce,
      physical_key_hex,
      holder_epoch,
      provider_id,
    ),
    420,
  )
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
  self.ensure_not_ambiguous_fenced("", request_id)
  let found_idx = match self.entry_index.get(request_id) {
    Some(idx) if idx >= 0 &&
      idx < self.entries.length() &&
      self.entries[idx].identity.request_id == request_id => idx
    _ => -1
  }
  if found_idx >= 0 {
    let cur = self.entries[found_idx]
    if self.should_record_hot_undo_op() {
      self.undo_ops.push(UndoReplaceEntry(found_idx, cur))
    }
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
    self.entries[found_idx] = updated
    self.journal_seq = self.journal_seq + 1UL
    self.record_wal_delta(
      WalOpUpdateEntry(request_id, outcome, updated.dispatched, next_rec),
      240,
    )
    return updated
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
  if self.is_undo_token {
    self.undo_token_tampered = true
    raise CustodyRejected(
      code=@crypto_types.ForbiddenCapability,
      key_id="",
      request_id="",
      reason="rollback_token_is_immutable",
    )
  }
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
  self.ensure_not_ambiguous_fenced("", "")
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
  self.ensure_not_ambiguous_fenced("", request_id)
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
fn parse_walsuper_parts(parts : Array[String]) -> SupersededWalBinding? {
  if parts.length() != 8 || parts[0] != "WALSUPER" {
    return None
  }
  let start_seq = match parse_uint64_strict(parts[1]) {
    Some(v) => v
    None => return None
  }
  let start_digest_hex = match canonicalize_physical_hex_opt(parts[2]) {
    Some(h) => h
    None => return None
  }
  let end_seq = match parse_uint64_strict(parts[3]) {
    Some(v) if v > start_seq => v
    _ => return None
  }
  let end_digest_hex = match canonicalize_physical_hex_opt(parts[4]) {
    Some(h) => h
    None => return None
  }
  let record_count = match parse_count_strict(parts[5]) {
    Some(v) if v > 0 => v
    _ => return None
  }
  let byte_len = match parse_uint64_strict(parts[6]) {
    Some(v) if v >= WAL_MIN_RECORD_SIZE.to_uint64() && v <= 16777216UL =>
      v.to_int()
    _ => return None
  }
  let raw_sha256_hex = match canonicalize_physical_hex_opt(parts[7]) {
    Some(h) => h
    None => return None
  }
  Some({
    start_seq,
    start_digest_hex,
    end_seq,
    end_digest_hex,
    record_count,
    byte_len,
    raw_sha256_hex,
  })
}

///|
fn extract_v3_base_meta_with_sha(
  base : Bytes,
) -> (SnapshotAnchorMeta, Sha256StreamState)? {
  let decoded = @utf8.decode(base) catch { _ => return None }
  let lines = split_by_char(decoded, '\n')
  if lines.length() < 3 {
    return None
  }
  let hdr = split_by_char(lines[0], '|')
  if (hdr.length() != 10 &&
      hdr.length() != 11 &&
      hdr.length() != 12 &&
      hdr.length() != 13) ||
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
  let mut superseded_wal : SupersededWalBinding? = None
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
      "WALSUPER" => {
        if superseded_wal is Some(_) {
          return None
        }
        match parse_walsuper_parts(parts) {
          Some(b) if b.end_seq < seq => superseded_wal = Some(b)
          _ => return None
        }
      }
      _ => ()
    }
  }
  let base_sha = Sha256StreamState::from_bytes(base)
  let base_digest = base_sha.finalize_digest()
  Some(
    (
      {
        anchor: {
          lineage_id: hdr[2],
          high_water_seq: seq,
          last_snapshot_digest: base_digest,
        },
        revocation_count: revoked_phys.length(),
        chain_ancestors,
        superseded_wal,
      },
      base_sha,
    ),
  )
}

///|
fn extract_snapshot_anchor_meta(raw : Bytes) -> SnapshotAnchorMeta? {
  let (base_bytes, wal_bytes) = split_v3_snapshot_and_wal(raw)
  let (base_meta, base_sha) = match extract_v3_base_meta_with_sha(base_bytes) {
    Some(pair) => pair
    None => return None
  }
  if wal_bytes.length() == 0 {
    return Some(base_meta)
  }
  let ancestors = base_meta.chain_ancestors.copy()
  let wal_res : Result[(DurableAnchor, Sha256StreamState, Int32), CustodyError] = try {
    Ok(
      verify_wal_tail_meta(
        base_meta.anchor.lineage_id,
        base_meta.anchor.high_water_seq,
        base_meta.revocation_count,
        base_sha,
        base_meta.anchor.last_snapshot_digest,
        wal_bytes,
        ancestors,
      ),
    )
  } catch {
    err => Err(err)
  }
  match wal_res {
    Ok((tip_anchor, _, _)) =>
      Some({
        anchor: tip_anchor,
        revocation_count: base_meta.revocation_count,
        chain_ancestors: ancestors,
        superseded_wal: base_meta.superseded_wal,
      })
    Err(_) => None
  }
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
  let (inner, outer) = build_hmac_base_states(
    auth_key,
    @utf8.encode("selune:custody:journal-mac:v3:"),
  )
  inner.update_bytes(@utf8.encode(body_str))
  let inner_dig : FixedArray[Byte] = FixedArray::make(32, b'\x00')
  inner.finalize_into_fixed(inner_dig, 0)
  outer.update_fixed_slice(inner_dig, 0, 32)
  zeroize_fixed(inner_dig)
  outer.finalize_digest()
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
  let superseded_wal_opt : SupersededWalBinding? = match
    self.pinned_checkpoint_anchor {
    Some(pin) if !self.wal_records.is_empty() =>
      match
        compute_superseded_wal_binding_from_records(
          pin,
          self.prev_snapshot_digest,
          self.wal_records,
        ) {
        Some(b) if b.end_seq < self.journal_seq => Some(b)
        _ => None
      }
    _ => None
  }
  let walsuper_count = if superseded_wal_opt is Some(_) { 1 } else { 0 }
  let total_entries = key_count +
    nonce_count +
    req_count +
    chain_count +
    revkey_count +
    checkpoint_count +
    walsuper_count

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
  if walsuper_count > 0 {
    body.write_char('|')
    body.write_string(revkey_count.to_string())
    body.write_char('|')
    body.write_string(checkpoint_count.to_string())
    body.write_char('|')
    body.write_string(walsuper_count.to_string())
  } else if checkpoint_count > 0 {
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
  match superseded_wal_opt {
    Some(sw) => {
      body.write_string("WALSUPER|")
      body.write_string(sw.start_seq.to_string())
      body.write_char('|')
      body.write_string(sw.start_digest_hex)
      body.write_char('|')
      body.write_string(sw.end_seq.to_string())
      body.write_char('|')
      body.write_string(sw.end_digest_hex)
      body.write_char('|')
      body.write_string(sw.record_count.to_string())
      body.write_char('|')
      body.write_string(sw.byte_len.to_string())
      body.write_char('|')
      body.write_string(sw.raw_sha256_hex)
      body.write_char('\n')
    }
    None => ()
  }

  let body_str = body.to_string()
  self.stat_auth_key_copies = self.stat_auth_key_copies + 1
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
/// Returns the exact last-persisted bytes (or lazily materialized base + chained WAL tail) when
/// no unpersisted mutations occurred so exported snapshot digests match
/// `DurableAnchor.last_snapshot_digest` bit-for-bit.
pub fn CustodyJournal::export_framed_bytes(self : CustodyJournal) -> Bytes {
  match self.last_persisted_snapshot {
    Some(cached) => cached
    None =>
      if self.is_undo_token {
        if self.wal_clean {
          match self.wal_base_snapshot {
            Some(base) if self.undo_wal_records_ref.length() >=
              self.undo_saved_wal_len => {
              let chunks : Array[Bytes] = Array(
                capacity=1 + self.undo_saved_wal_len,
              )
              chunks.push(base)
              for i = 0; i < self.undo_saved_wal_len; i = i + 1 {
                chunks.push(self.undo_wal_records_ref[i])
              }
              concat_chunks(chunks)
            }
            Some(base) => base
            None => b""
          }
        } else {
          b""
        }
      } else if self.wal_clean {
        match self.wal_base_snapshot {
          Some(base) => {
            let chunks : Array[Bytes] = Array(
              capacity=1 + self.wal_records.length(),
            )
            chunks.push(base)
            for w in self.wal_records {
              chunks.push(w)
            }
            let combined = concat_chunks(chunks)
            self.last_persisted_snapshot = Some(combined)
            combined
          }
          None => @utf8.encode(self.build_next_snapshot_text())
        }
      } else {
        @utf8.encode(self.build_next_snapshot_text())
      }
  }
}

///|
pub fn CustodyJournal::export_framed_text(self : CustodyJournal) -> String {
  if self.is_undo_token {
    let bytes = self.export_framed_bytes()
    if self.undo_saved_wal_len > 0 {
      let decoded = try {
        let restored = CustodyJournal::import_framed_bytes_authenticated(
          bytes,
          self.auth_key,
          expected_anchor=None,
        )
        Some(restored.build_next_snapshot_text())
      } catch {
        _ => None
      }
      match decoded {
        Some(txt) => return txt
        None => ()
      }
    }
    return @utf8.decode(bytes) catch { _ => "" }
  }
  if !self.wal_records.is_empty() {
    return self.build_next_snapshot_text()
  }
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
  CustodyJournal::import_framed_bytes_authenticated_with_proof(
    raw,
    auth_key,
    expected_anchor~,
    min_high_water_seq~,
  ).0
}

///|
fn CustodyJournal::verify_and_mint_compaction_proof(
  self : CustodyJournal,
  raw : Bytes,
  expected_anchor : DurableAnchor?,
  min_high_water_seq : UInt64,
) -> AuthenticatedCompactionProof raise CustodyError {
  CustodyJournal::import_framed_bytes_authenticated_with_proof(
    raw,
    self.auth_key,
    expected_anchor~,
    min_high_water_seq~,
  ).1
}

///|
fn CustodyJournal::import_framed_bytes_authenticated_with_proof(
  raw : Bytes,
  auth_key : FixedArray[Byte],
  expected_anchor~ : DurableAnchor? = None,
  min_high_water_seq~ : UInt64 = 0UL,
) -> (CustodyJournal, AuthenticatedCompactionProof) raise CustodyError {
  let (base_raw, wal_tail) = split_v3_snapshot_and_wal(raw)
  let decoded = @utf8.decode(base_raw) catch {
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
  if (hdr.length() != 10 &&
      hdr.length() != 11 &&
      hdr.length() != 12 &&
      hdr.length() != 13) ||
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
  let (expected_revkeys, expected_checkpoints, expected_walsuper, expected_total) : (
    Int32,
    Int32,
    Int32,
    Int32,
  ) = if hdr.length() == 13 {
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
    let ws = match parse_count_strict(hdr[11]) {
      Some(v) if v <= 1 => v
      _ =>
        raise CustodyRejected(
          code=@crypto_types.InvalidEncoding,
          key_id="",
          request_id="",
          reason="invalid_header_walsuper_count",
        )
    }
    let tot = match parse_count_strict(hdr[12]) {
      Some(v) => v
      None =>
        raise CustodyRejected(
          code=@crypto_types.InvalidEncoding,
          key_id="",
          request_id="",
          reason="invalid_header_total_count",
        )
    }
    (rk, cp, ws, tot)
  } else if hdr.length() == 12 {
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
    (rk, cp, 0, tot)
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
    (rk, 0, 0, tot)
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
    (0, 0, 0, tot)
  }
  if expected_keys +
    expected_nonces +
    expected_reqs +
    expected_chain +
    expected_revkeys +
    expected_checkpoints +
    expected_walsuper !=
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
  let mut parsed_walsuper = 0
  let mut parsed_walsuper_binding : SupersededWalBinding? = None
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
        let n_idx = j.reserved_nonces.length()
        j.reserved_nonces.push({
          key_id: parts[1],
          physical_key_hex: parts[2],
          key_epoch: ep,
          nonce_hex: canon_hex,
          request_id: parts[5],
        })
        j.index_nonce_at(n_idx)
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
        let e_idx = j.entries.length()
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
        j.index_entry_at(e_idx)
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
      "WALSUPER" => {
        if parsed_walsuper >= 1 {
          raise CustodyRejected(
            code=@crypto_types.ConflictDetected,
            key_id="",
            request_id="",
            reason="duplicate_walsuper_record_in_snapshot",
          )
        }
        match parse_walsuper_parts(parts) {
          Some(b) if b.end_seq < seq => {
            parsed_walsuper_binding = Some(b)
            parsed_walsuper = parsed_walsuper + 1
          }
          _ =>
            raise CustodyRejected(
              code=@crypto_types.InvalidEncoding,
              key_id="",
              request_id="",
              reason="malformed_walsuper_record",
            )
        }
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
    parsed_checkpoints != expected_checkpoints ||
    parsed_walsuper != expected_walsuper {
    raise CustodyRejected(
      code=@crypto_types.InvalidEncoding,
      key_id="",
      request_id="",
      reason="journal_snapshot_typed_count_mismatch",
    )
  }
  match parsed_walsuper_binding {
    Some(sw) => {
      if !ct_equal_bytes_internal(
          @utf8.encode(sw.end_digest_hex),
          @utf8.encode(prev_digest.to_hex()),
        ) {
        raise CustodyRejected(
          code=@crypto_types.InvalidProof,
          key_id="",
          request_id="",
          reason="walsuper_end_digest_mismatch",
        )
      }
      let start_ok = match digest32_from_hex(sw.start_digest_hex) {
        Some(sd) => j.chain_contains(sw.start_seq, sd)
        None => false
      }
      let end_ok = match digest32_from_hex(sw.end_digest_hex) {
        Some(ed) => j.chain_contains(sw.end_seq, ed)
        None => false
      }
      if !start_ok || !end_ok {
        raise CustodyRejected(
          code=@crypto_types.InvalidProof,
          key_id="",
          request_id="",
          reason="walsuper_ancestors_missing_from_chain",
        )
      }
    }
    None => ()
  }
  j.rebuild_hot_indices()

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

  // Replay and authenticate any trailing chained binary WAL records (`B || W_1 || ... || W_k`)
  let sha_state = Sha256StreamState::from_bytes(base_raw)
  let base_digest = sha_state.finalize_digest()
  let mut final_seq = seq
  let mut final_digest = base_digest
  if wal_tail.length() > 0 {
    let base_hex = base_digest.to_hex()
    let push_base = if j.chain_history.is_empty() {
      true
    } else {
      let last = j.chain_history[j.chain_history.length() - 1]
      last.seq != seq || last.snapshot_digest_hex != base_hex
    }
    if push_base {
      j.chain_history.push({ seq, snapshot_digest_hex: base_hex, })
    }
    j.prev_snapshot_digest = base_digest
    j.wal_base_snapshot = Some(base_raw)
    j.pinned_checkpoint_anchor = Some({ seq, snapshot_digest_hex: base_hex, })
    let mut w_off = 0
    let w_len = wal_tail.length()
    while w_off < w_len {
      let rec = parse_and_verify_wal_record_at(wal_tail, w_off)
      if rec.lineage_id != lineage_id {
        raise CustodyRejected(
          code=@crypto_types.ConflictDetected,
          key_id="",
          request_id="",
          reason="wal_record_lineage_mismatch",
        )
      }
      if rec.seq_no <= final_seq {
        raise CustodyError::rollback_rejected(
          "wal_record_sequence_not_monotonic",
        )
      }
      if !ct_equal_bytes_internal(
          rec.prev_chain_hash.to_bytes(),
          final_digest.to_bytes(),
        ) {
        raise CustodyRejected(
          code=@crypto_types.InvalidProof,
          key_id="",
          request_id="",
          reason="wal_record_chain_hash_break",
        )
      }
      decode_and_apply_wal_ops(j, wal_tail, w_off, rec, auth_key)
      sha_state.update_slice(wal_tail, w_off, rec.total_len)
      final_digest = sha_state.finalize_digest()
      final_seq = rec.seq_no
      j.wal_records.push(bytes_slice_copy(wal_tail, w_off, rec.total_len))
      let tip_hex = final_digest.to_hex()
      j.chain_history.push({ seq: final_seq, snapshot_digest_hex: tip_hex, })
      j.prev_snapshot_digest = final_digest
      w_off = w_off + rec.total_len
    }
  }

  // Enforce anti-rollback & fork-resistant hash-chain descent against DurableAnchor
  let snap_digest = final_digest
  if final_seq < min_high_water_seq {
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
      if final_seq < anchor.high_water_seq {
        raise CustodyRejected(
          code=@crypto_types.StaleTicket,
          key_id="",
          request_id="",
          reason="snapshot_sequence_below_high_water_mark",
        )
      }
      if final_seq == anchor.high_water_seq {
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

  if wal_tail.length() == 0 {
    j.commit_checkpoint_snapshot(base_raw, sha_state, snap_digest)
  } else {
    j.prev_snapshot_digest = snap_digest
    j.last_persisted_snapshot = Some(raw)
    j.wal_sha_state = Some(sha_state)
    j.wal_clean = true
    j.wal_force_checkpoint = false
    j.wal_estimated_bytes = raw.length()
    j.pending_wal_ops.clear()
  }
  j.has_superseded_wal_binding = parsed_walsuper_binding is Some(_)
  let proof : AuthenticatedCompactionProof = {
    lineage_id,
    sequence: final_seq,
    snapshot_digest: snap_digest,
    revocation_count: j.revocation_count(),
    superseded_wal: parsed_walsuper_binding,
    authenticated_bytes_len: raw.length(),
  }
  (j, proof)
}
