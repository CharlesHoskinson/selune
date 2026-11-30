// Durable Post-Dispatch RequestIdentity Journal & Nonce/Epoch Ledger
// Covers SCR-022 (request binding, restart persistence, automatic redispatch refusal)
// and SCR-035 (unresolved outcome preservation across restart, physical key nonce history).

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
  priv mut journal_seq : Int64
}

///|
pub fn CustodyJournal::new() -> CustodyJournal {
  { entries: [], reserved_nonces: [], key_meta: [], journal_seq: 0L }
}

///|
pub fn CustodyJournal::seq(self : CustodyJournal) -> Int64 {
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
      self.journal_seq = self.journal_seq + 1L
      return
    }
  }
  self.key_meta.push({ key_id, physical_key_hex, current_epoch, revoked })
  self.journal_seq = self.journal_seq + 1L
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
/// Checks whether a nonce is already reserved under either the logical key ID
/// OR the physical key fingerprint (survives key reimport and restart).
pub fn CustodyJournal::is_nonce_reserved(
  self : CustodyJournal,
  physical_key_hex : String,
  nonce : @crypto_types.NonceIdentity,
) -> Bool {
  for rec in self.reserved_nonces {
    if rec.nonce_hex == nonce.nonce_hex {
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
    self.journal_seq = self.journal_seq + 1L
  }
  promoted
}

///|
fn CustodyJournal::reserve_nonce(
  self : CustodyJournal,
  physical_key_hex : String,
  nonce : @crypto_types.NonceIdentity,
  request_id : String,
) -> Unit raise CustodyError {
  if nonce.nonce_hex.length() == 0 || contains_wire_delimiter(nonce.nonce_hex) {
    raise CustodyRejected(
      code=@crypto_types.InvalidEncoding,
      key_id=nonce.key_id,
      request_id~,
      reason="invalid_nonce_hex",
    )
  }
  if self.is_nonce_reserved(physical_key_hex, nonce) {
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
    nonce_hex: nonce.nonce_hex,
    request_id,
  })
  self.journal_seq = self.journal_seq + 1L
}

///|
/// Records a pre-dispatch `Pending` journal entry and atomically checks request ID binding
/// and nonce uniqueness. Refuses automatic redispatch on any existing `Unresolved` entry.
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

  match nonce {
    Some(n) => self.reserve_nonce(physical_key_hex, n, identity.request_id)
    None => ()
  }

  self.entries.push({
    identity,
    op,
    nonce,
    physical_key_hex,
    outcome: @crypto_types.Pending,
    holder_epoch,
    provider_id,
    dispatched: false,
  })
  self.journal_seq = self.journal_seq + 1L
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
      self.journal_seq = self.journal_seq + 1L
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
    acc = acc * 10L + digit
  }
  if neg {
    Some(-acc)
  } else {
    Some(acc)
  }
}

///|
/// Serializes the durable journal to a canonical zero-secret restart snapshot.
/// Contains only request identities, physical key fingerprints, nonce reservations,
/// key epoch/revocation metadata, and outcome records — never secret key bytes.
pub fn CustodyJournal::serialize(self : CustodyJournal) -> String {
  let sb = StringBuilder(capacity=256)
  sb.write_string("SELUNE_CUSTODY_JOURNAL_V1|")
  sb.write_string(self.journal_seq.to_string())
  sb.write_char('\n')
  for meta in self.key_meta {
    sb.write_string("KEY|")
    sb.write_string(sanitize_wire_field(meta.key_id))
    sb.write_char('|')
    sb.write_string(meta.physical_key_hex)
    sb.write_char('|')
    sb.write_string(meta.current_epoch.to_string())
    sb.write_char('|')
    sb.write_string(if meta.revoked { "1" } else { "0" })
    sb.write_char('\n')
  }
  for nr in self.reserved_nonces {
    sb.write_string("NONCE|")
    sb.write_string(sanitize_wire_field(nr.key_id))
    sb.write_char('|')
    sb.write_string(nr.physical_key_hex)
    sb.write_char('|')
    sb.write_string(nr.key_epoch.to_string())
    sb.write_char('|')
    sb.write_string(sanitize_wire_field(nr.nonce_hex))
    sb.write_char('|')
    sb.write_string(sanitize_wire_field(nr.request_id))
    sb.write_char('\n')
  }
  for e in self.entries {
    sb.write_string("REQ|")
    sb.write_string(sanitize_wire_field(e.identity.request_id))
    sb.write_char('|')
    sb.write_string(e.identity.intent_digest.to_hex())
    sb.write_char('|')
    sb.write_string(sanitize_wire_field(e.identity.key_id))
    sb.write_char('|')
    sb.write_string(e.identity.key_epoch.to_string())
    sb.write_char('|')
    sb.write_string(op_to_wire(e.op))
    sb.write_char('|')
    match e.nonce {
      Some(n) => sb.write_string(sanitize_wire_field(n.nonce_hex))
      None => sb.write_string("-")
    }
    sb.write_char('|')
    sb.write_string(e.physical_key_hex)
    sb.write_char('|')
    sb.write_string(e.holder_epoch.to_string())
    sb.write_char('|')
    sb.write_string(sanitize_wire_field(e.provider_id))
    sb.write_char('|')
    sb.write_string(if e.dispatched { "1" } else { "0" })
    sb.write_char('|')
    match e.outcome {
      @crypto_types.Pending => sb.write_string("PENDING|")
      @crypto_types.Resolved(d) => {
        sb.write_string("RESOLVED|")
        sb.write_string(d.to_hex())
      }
      @crypto_types.Rejected(code) => {
        sb.write_string("REJECTED|")
        sb.write_string(code.code().to_string())
      }
      @crypto_types.Unresolved(reason) => {
        sb.write_string("UNRESOLVED|")
        sb.write_string(sanitize_wire_field(reason))
      }
    }
    sb.write_char('\n')
  }
  sb.to_string()
}

///|
/// Restores a durable journal from a persisted restart snapshot with strict validation.
pub fn CustodyJournal::deserialize(
  raw : String,
) -> CustodyJournal raise CustodyError {
  let lines = split_by_char(raw, '\n')
  if lines.is_empty() {
    raise CustodyRejected(
      code=@crypto_types.InvalidEncoding,
      key_id="",
      request_id="",
      reason="empty_journal_snapshot",
    )
  }
  let hdr = split_by_char(lines[0], '|')
  if hdr.length() != 2 || hdr[0] != "SELUNE_CUSTODY_JOURNAL_V1" {
    raise CustodyRejected(
      code=@crypto_types.InvalidEncoding,
      key_id="",
      request_id="",
      reason="invalid_journal_header",
    )
  }
  let seq = match parse_int64_strict(hdr[1]) {
    Some(v) if v >= 0L => v
    _ =>
      raise CustodyRejected(
        code=@crypto_types.InvalidEncoding,
        key_id="",
        request_id="",
        reason="invalid_journal_seq",
      )
  }
  let j = CustodyJournal::new()
  j.journal_seq = seq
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
      "KEY" => {
        if parts.length() != 5 {
          raise CustodyRejected(
            code=@crypto_types.InvalidEncoding,
            key_id="",
            request_id="",
            reason="malformed_key_meta_record",
          )
        }
        let ep = match parse_int64_strict(parts[3]) {
          Some(v) => v
          None =>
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
        let ep = match parse_int64_strict(parts[3]) {
          Some(v) => v
          None =>
            raise CustodyRejected(
              code=@crypto_types.InvalidEncoding,
              key_id=parts[1],
              request_id=parts[5],
              reason="invalid_nonce_epoch",
            )
        }
        j.reserved_nonces.push({
          key_id: parts[1],
          physical_key_hex: parts[2],
          key_epoch: ep,
          nonce_hex: parts[4],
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
          Some(v) => v
          None =>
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
          Some({ key_id, key_epoch, nonce_hex: parts[6] })
        }
        let physical_key_hex = parts[7]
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
  j
}
