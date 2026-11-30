// Durable Post-Dispatch RequestIdentity Journal, Framed Integrity Snapshots,
// Mandatory DurableJournalSink Trait, and Canonical Nonce Ledger.
// Covers SCR-015, SCR-022, SCR-035, and RB-17 remediation.

///|
/// Mandatory durable storage sink invoked fail-closed on every custody journal
/// transition (immediately after `record_pending` BEFORE executing any secret
/// operation, and again after recording the outcome) (`RB-17`, `SCR-015`, `SCR-035`).
#warnings("-result_error_return")
pub(open) trait DurableJournalSink {
  persist_snapshot(Self, Bytes, UInt64) -> Result[Unit, CustodyError]
  high_water_sequence(Self) -> UInt64
  latest_snapshot(Self) -> Bytes?
}

///|
/// Reference portable in-memory `DurableJournalSink` enforcing strictly monotonic
/// high-water sequence numbers for deterministic multi-target testing and simulation.
/// Production native hosts supply an fsynced WAL/SQLite/HSM-NV implementation of
/// `DurableJournalSink`.
pub struct MemoryJournalSink {
  priv mut high_water : UInt64
  priv mut latest : Bytes?
  priv mut persist_calls : Int
}

///|
pub fn MemoryJournalSink::new() -> MemoryJournalSink {
  { high_water: 0UL, latest: None, persist_calls: 0 }
}

///|
pub fn MemoryJournalSink::persist_count(self : MemoryJournalSink) -> Int {
  self.persist_calls
}

///|
pub fn MemoryJournalSink::high_water_sequence(
  self : MemoryJournalSink,
) -> UInt64 {
  self.high_water
}

///|
pub fn MemoryJournalSink::latest_snapshot(self : MemoryJournalSink) -> Bytes? {
  self.latest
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
  if sequence < self.high_water {
    return Err(
      CustodyRejected(
        code=@crypto_types.StaleTicket,
        key_id="",
        request_id="",
        reason="sink_sequence_rollback_rejected",
      ),
    )
  }
  self.high_water = sequence
  self.latest = Some(snapshot_bytes)
  self.persist_calls = self.persist_calls + 1
  Ok(())
}

///|
pub impl DurableJournalSink for MemoryJournalSink with high_water_sequence(self) {
  self.high_water
}

///|
pub impl DurableJournalSink for MemoryJournalSink with latest_snapshot(self) {
  self.latest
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
/// Durable zero-secret journal persisted across provider restarts.
pub struct CustodyJournal {
  priv entries : Array[JournalRecord]
  priv reserved_nonces : Array[ReservedNonceRecord]
  priv key_meta : Array[PersistedKeyMeta]
  priv mut journal_seq : UInt64
}

///|
pub fn CustodyJournal::new() -> CustodyJournal {
  { entries: [], reserved_nonces: [], key_meta: [], journal_seq: 0UL }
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
fn CustodyJournal::clone_state(self : CustodyJournal) -> CustodyJournal {
  {
    entries: self.entries.copy(),
    reserved_nonces: self.reserved_nonces.copy(),
    key_meta: self.key_meta.copy(),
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
pub fn CustodyJournal::upsert_key_meta(
  self : CustodyJournal,
  key_id : String,
  physical_key_hex : String,
  current_epoch : Int64,
  revoked : Bool,
) -> Unit {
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
/// Serializes the durable journal into a framed, checksummed, zero-secret snapshot (`RB-17`).
/// Format:
/// - Magic header + version (`2`) + monotonic sequence + exact counts (`key`, `nonce`, `req`, `total`)
/// - Body records (`KEY`, `NONCE`, `REQ`)
/// - `SHA256|<hex>` digest over header + body
/// - Explicit `END_SELUNE_CUSTODY_JOURNAL_V2|<total>|<seq>` marker
pub fn CustodyJournal::export_framed_text(self : CustodyJournal) -> String {
  let key_count = self.key_meta.length()
  let nonce_count = self.reserved_nonces.length()
  let req_count = self.entries.length()
  let total_entries = key_count + nonce_count + req_count

  let body = StringBuilder(capacity=256)
  body.write_string("SELUNE_CUSTODY_JOURNAL_V2|2|")
  body.write_string(self.journal_seq.to_string())
  body.write_char('|')
  body.write_string(key_count.to_string())
  body.write_char('|')
  body.write_string(nonce_count.to_string())
  body.write_char('|')
  body.write_string(req_count.to_string())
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

  let body_str = body.to_string()
  let checksum = sha256_digest32(@utf8.encode(body_str)).to_hex()
  let framed = StringBuilder(capacity=body_str.length() + 128)
  framed.write_string(body_str)
  framed.write_string("SHA256|")
  framed.write_string(checksum)
  framed.write_char('\n')
  framed.write_string("END_SELUNE_CUSTODY_JOURNAL_V2|")
  framed.write_string(total_entries.to_string())
  framed.write_char('|')
  framed.write_string(self.journal_seq.to_string())
  framed.write_char('\n')
  framed.to_string()
}

///|
pub fn CustodyJournal::export_framed_bytes(self : CustodyJournal) -> Bytes {
  @utf8.encode(self.export_framed_text())
}

///|
/// Restores a framed, checksummed journal snapshot (`RB-17`).
/// Verifies magic header, version, monotonic sequence >= `min_high_water_seq`,
/// SHA-256 checksum over header+body, explicit END marker, exact record counts,
/// zero duplicate keys/nonces/requests, and canonical nonce hex formatting.
pub fn CustodyJournal::import_framed_bytes(
  raw : Bytes,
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
  CustodyJournal::import_framed_text(decoded, min_high_water_seq~)
}

///|
pub fn CustodyJournal::import_framed_text(
  raw : String,
  min_high_water_seq? : UInt64 = 0UL,
) -> CustodyJournal raise CustodyError {
  if raw.length() == 0 {
    raise CustodyRejected(
      code=@crypto_types.InvalidEncoding,
      key_id="",
      request_id="",
      reason="empty_journal_snapshot",
    )
  }
  let raw_lines = split_by_char(raw, '\n')
  // Trim exactly one trailing empty element caused by final '\n'; reject extra trailing data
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
  // Minimum framed snapshot has header + SHA256 + END = 3 lines
  if lines.length() < 3 {
    raise CustodyRejected(
      code=@crypto_types.InvalidEncoding,
      key_id="",
      request_id="",
      reason="truncated_journal_snapshot",
    )
  }

  let hdr = split_by_char(lines[0], '|')
  if hdr.length() != 7 || hdr[0] != "SELUNE_CUSTODY_JOURNAL_V2" || hdr[1] != "2" {
    raise CustodyRejected(
      code=@crypto_types.InvalidEncoding,
      key_id="",
      request_id="",
      reason="invalid_journal_header_or_version",
    )
  }
  let seq = match parse_uint64_strict(hdr[2]) {
    Some(v) => v
    None =>
      raise CustodyRejected(
        code=@crypto_types.InvalidEncoding,
        key_id="",
        request_id="",
        reason="invalid_journal_seq",
      )
  }
  if seq < min_high_water_seq {
    raise CustodyRejected(
      code=@crypto_types.StaleTicket,
      key_id="",
      request_id="",
      reason="snapshot_sequence_below_high_water_mark",
    )
  }
  let expected_keys = match parse_int64_strict(hdr[3]) {
    Some(v) if v >= 0L => v.to_int()
    _ =>
      raise CustodyRejected(
        code=@crypto_types.InvalidEncoding,
        key_id="",
        request_id="",
        reason="invalid_header_key_count",
      )
  }
  let expected_nonces = match parse_int64_strict(hdr[4]) {
    Some(v) if v >= 0L => v.to_int()
    _ =>
      raise CustodyRejected(
        code=@crypto_types.InvalidEncoding,
        key_id="",
        request_id="",
        reason="invalid_header_nonce_count",
      )
  }
  let expected_reqs = match parse_int64_strict(hdr[5]) {
    Some(v) if v >= 0L => v.to_int()
    _ =>
      raise CustodyRejected(
        code=@crypto_types.InvalidEncoding,
        key_id="",
        request_id="",
        reason="invalid_header_req_count",
      )
  }
  let expected_total = match parse_int64_strict(hdr[6]) {
    Some(v) if v >= 0L => v.to_int()
    _ =>
      raise CustodyRejected(
        code=@crypto_types.InvalidEncoding,
        key_id="",
        request_id="",
        reason="invalid_header_total_count",
      )
  }
  if expected_keys + expected_nonces + expected_reqs != expected_total {
    raise CustodyRejected(
      code=@crypto_types.InvalidEncoding,
      key_id="",
      request_id="",
      reason="header_entry_count_inconsistent",
    )
  }

  let end_line_idx = lines.length() - 1
  let sha_line_idx = lines.length() - 2
  let end_parts = split_by_char(lines[end_line_idx], '|')
  if end_parts.length() != 3 ||
    end_parts[0] != "END_SELUNE_CUSTODY_JOURNAL_V2" {
    raise CustodyRejected(
      code=@crypto_types.InvalidEncoding,
      key_id="",
      request_id="",
      reason="missing_or_malformed_journal_end_marker",
    )
  }
  let end_total = match parse_int64_strict(end_parts[1]) {
    Some(v) if v >= 0L => v.to_int()
    _ =>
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

  let sha_parts = split_by_char(lines[sha_line_idx], '|')
  if sha_parts.length() != 2 || sha_parts[0] != "SHA256" {
    raise CustodyRejected(
      code=@crypto_types.InvalidEncoding,
      key_id="",
      request_id="",
      reason="missing_or_malformed_journal_checksum",
    )
  }
  let declared_digest = match digest32_from_hex(sha_parts[1]) {
    Some(d) => d
    None =>
      raise CustodyRejected(
        code=@crypto_types.InvalidEncoding,
        key_id="",
        request_id="",
        reason="invalid_journal_checksum_hex",
      )
  }

  // Reconstruct canonical header + body and verify SHA-256 checksum in constant time
  let body_buf = StringBuilder(capacity=raw.length())
  for i = 0; i < sha_line_idx; i = i + 1 {
    body_buf.write_string(lines[i])
    body_buf.write_char('\n')
  }
  let computed_digest = sha256_digest32(@utf8.encode(body_buf.to_string()))
  if computed_digest != declared_digest {
    raise CustodyRejected(
      code=@crypto_types.InvalidProof,
      key_id="",
      request_id="",
      reason="journal_snapshot_checksum_mismatch",
    )
  }

  let body_record_count = sha_line_idx - 1
  if body_record_count != expected_total {
    raise CustodyRejected(
      code=@crypto_types.InvalidEncoding,
      key_id="",
      request_id="",
      reason="journal_snapshot_record_count_mismatch",
    )
  }

  let j = CustodyJournal::new()
  j.journal_seq = seq
  for i = 1; i < sha_line_idx; i = i + 1 {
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
    j.entries.length() != expected_reqs {
    raise CustodyRejected(
      code=@crypto_types.InvalidEncoding,
      key_id="",
      request_id="",
      reason="journal_snapshot_typed_count_mismatch",
    )
  }
  j
}
