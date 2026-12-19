///|
/// Silverfire v1.0.0 Q11-24 & Q11-25 Append-Only Hash-Chained `SoundnessRecord`
/// Ledger and Release-Gate Blocker (`hoskinson/agentic_evidence`).
///
/// Every kind check, entry verification, append-only history comparison, and
/// release-gate decision is directly governed by the dual-prelude `moon prove`
/// kernels in `hoskinson/agentic_evidence/proofs` (`WD-SF-007`, `WD-SF-008`).

///|
pub const SCHEMA_SOUNDNESS_RECORD_V1 : String = "silverfire-soundness-record/1"

///|
pub const SOUNDNESS_GENESIS_SHA256 : String = "genesis"

///|
/// Reject malformed or 40/64-zero placeholder git tree OIDs (`W2-17`).
pub fn is_valid_nonzero_tree_sha(s : String) -> Bool {
  if !is_valid_tree_sha(s) {
    return false
  }
  let mut all_zero = true
  for i = 0; i < s.length(); i = i + 1 {
    if s.code_unit_at(i).to_int() != 48 {
      all_zero = false
      break
    }
  }
  !all_zero
}

///|
/// Closed 4-kind SoundnessRecord finding classification (`Q11-24`):
/// - `F`: Soundness Fault / Falsification
/// - `S`: Specification / Statement Defect
/// - `N`: Non-Vacuity / Negative-Control Fault
/// - `Q`: Qualification / Tool / Checker Fault
#derive(Eq, Debug)
pub(all) enum SoundnessKind {
  F
  S
  N
  Q
}

///|
pub fn SoundnessKind::as_str(self : SoundnessKind) -> String {
  match self {
    F => "F"
    S => "S"
    N => "N"
    Q => "Q"
  }
}

///|
pub fn SoundnessKind::code(self : SoundnessKind) -> Int {
  match self {
    F => 0
    S => 1
    N => 2
    Q => 3
  }
}

///|
pub fn SoundnessKind::parse(
  raw : String,
) -> Result[SoundnessKind, SoundnessRecordError] {
  let code = match raw {
    "F" => 0
    "S" => 1
    "N" => 2
    "Q" => 3
    _ => -1
  }
  if !@proofs.q11_soundness_kind_valid(code) {
    return Err(
      InvalidKind(
        "unknown SoundnessRecord kind '" + raw + "'; expected F, S, N, or Q",
      ),
    )
  }
  match code {
    0 => Ok(F)
    1 => Ok(S)
    2 => Ok(N)
    _ => Ok(Q)
  }
}

///|
/// Lifecycle status for an append-only `SoundnessRecordEntry` (`Q11-24`, `Q11-25`).
/// An `Open` fault is NEVER mutated in place; closing it appends a new `Resolved`
/// entry whose `resolves_entry_id` points to the historical `Open` entry.
#derive(Eq, Debug)
pub(all) enum SoundnessStatus {
  Open
  Resolved
}

///|
pub fn SoundnessStatus::as_str(self : SoundnessStatus) -> String {
  match self {
    Open => "open"
    Resolved => "resolved"
  }
}

///|
pub fn SoundnessStatus::code(self : SoundnessStatus) -> Int {
  match self {
    Open => 0
    Resolved => 1
  }
}

///|
pub fn SoundnessStatus::parse(
  raw : String,
) -> Result[SoundnessStatus, SoundnessRecordError] {
  match raw {
    "open" => Ok(Open)
    "resolved" => Ok(Resolved)
    _ =>
      Err(
        InvalidStatus(
          "unknown SoundnessRecord status '" +
          raw +
          "'; expected open or resolved",
        ),
      )
  }
}

///|
#derive(Eq, Debug)
pub(all) enum SoundnessRecordError {
  InvalidSchema(String)
  InvalidKind(String)
  InvalidStatus(String)
  MissingField(String)
  InvalidTreeOid(String)
  DuplicateEntryId(String)
  SequenceMismatch(expected~ : Int, actual~ : Int)
  ChainLinkBroken(seq~ : Int, expected~ : String, actual~ : String)
  EntryDigestMismatch(entry_id~ : String, expected~ : String, actual~ : String)
  HeadDigestMismatch(expected~ : String, actual~ : String)
  HistoryTruncated(prior_len~ : Int, next_len~ : Int)
  HistoryMutated(seq~ : Int, entry_id~ : String)
  InvalidResolutionTarget(String)
  InvalidJson(String)
}

///|
pub fn SoundnessRecordError::code(self : SoundnessRecordError) -> String {
  match self {
    InvalidSchema(_) => "soundness-invalid-schema"
    InvalidKind(_) => "soundness-invalid-kind"
    InvalidStatus(_) => "soundness-invalid-status"
    MissingField(_) => "soundness-missing-field"
    InvalidTreeOid(_) => "soundness-invalid-tree-oid"
    DuplicateEntryId(_) => "soundness-duplicate-entry-id"
    SequenceMismatch(..) => "soundness-sequence-mismatch"
    ChainLinkBroken(..) => "soundness-chain-link-broken"
    EntryDigestMismatch(..) => "soundness-entry-digest-mismatch"
    HeadDigestMismatch(..) => "soundness-head-digest-mismatch"
    HistoryTruncated(..) => "soundness-history-truncated"
    HistoryMutated(..) => "soundness-history-mutated"
    InvalidResolutionTarget(_) => "soundness-invalid-resolution-target"
    InvalidJson(_) => "soundness-invalid-json"
  }
}

///|
pub fn SoundnessRecordError::to_string(self : SoundnessRecordError) -> String {
  match self {
    InvalidSchema(m) => "soundness-invalid-schema: " + m
    InvalidKind(m) => "soundness-invalid-kind: " + m
    InvalidStatus(m) => "soundness-invalid-status: " + m
    MissingField(m) => "soundness-missing-field: " + m
    InvalidTreeOid(m) => "soundness-invalid-tree-oid: " + m
    DuplicateEntryId(m) => "soundness-duplicate-entry-id: " + m
    SequenceMismatch(expected~, actual~) =>
      "soundness-sequence-mismatch: expected=" +
      expected.to_string() +
      " actual=" +
      actual.to_string()
    ChainLinkBroken(seq~, expected~, actual~) =>
      "soundness-chain-link-broken: seq=" +
      seq.to_string() +
      " expected=" +
      expected +
      " actual=" +
      actual
    EntryDigestMismatch(entry_id~, expected~, actual~) =>
      "soundness-entry-digest-mismatch: entry_id=" +
      entry_id +
      " expected=" +
      expected +
      " actual=" +
      actual
    HeadDigestMismatch(expected~, actual~) =>
      "soundness-head-digest-mismatch: expected=" +
      expected +
      " actual=" +
      actual
    HistoryTruncated(prior_len~, next_len~) =>
      "soundness-history-truncated: prior=" +
      prior_len.to_string() +
      " next=" +
      next_len.to_string()
    HistoryMutated(seq~, entry_id~) =>
      "soundness-history-mutated: seq=" +
      seq.to_string() +
      " entry_id=" +
      entry_id
    InvalidResolutionTarget(m) => "soundness-invalid-resolution-target: " + m
    InvalidJson(m) => "soundness-invalid-json: " + m
  }
}

///|
/// One immutable hash-chained finding or resolution record in `SoundnessRecord`.
#derive(Eq, Debug)
pub(all) struct SoundnessRecordEntry {
  entry_id : String
  seq : Int
  kind : SoundnessKind
  backend : String
  status : SoundnessStatus
  resolves_entry_id : String
  reviewer_model_family : String
  summary : String
  tree_oid : String
  created_at : String
  prev_entry_sha256 : String
  entry_sha256 : String
}

///|
fn sr_trim(s : String) -> String {
  s.trim().to_owned()
}

///|
fn sr_canonical_backend(s : String) -> String {
  sr_trim(s).to_lower()
}

///|
/// Canonical JSON body for hashing a `SoundnessRecordEntry` (alphabetical keys,
/// excluding `entry_sha256`).
pub fn SoundnessRecordEntry::to_canonical_body_json(
  self : SoundnessRecordEntry,
) -> String {
  let sb = StringBuilder(capacity=256)
  sb.write_string("{\"backend\":")
  sb.write_string(json_string(self.backend))
  sb.write_string(",\"created_at\":")
  sb.write_string(json_string(self.created_at))
  sb.write_string(",\"entry_id\":")
  sb.write_string(json_string(self.entry_id))
  sb.write_string(",\"kind\":")
  sb.write_string(json_string(self.kind.as_str()))
  sb.write_string(",\"prev_entry_sha256\":")
  sb.write_string(json_string(self.prev_entry_sha256))
  sb.write_string(",\"resolves_entry_id\":")
  sb.write_string(json_string(self.resolves_entry_id))
  sb.write_string(",\"reviewer_model_family\":")
  sb.write_string(json_string(self.reviewer_model_family))
  sb.write_string(",\"seq\":")
  sb.write_string(self.seq.to_string())
  sb.write_string(",\"status\":")
  sb.write_string(json_string(self.status.as_str()))
  sb.write_string(",\"summary\":")
  sb.write_string(json_string(self.summary))
  sb.write_string(",\"tree_oid\":")
  sb.write_string(json_string(self.tree_oid))
  sb.write_char('}')
  sb.to_string()
}

///|
pub fn SoundnessRecordEntry::compute_entry_sha256(
  self : SoundnessRecordEntry,
) -> String {
  sha256_utf8_hex(self.to_canonical_body_json())
}

///|
pub fn SoundnessRecordEntry::to_canonical_json(
  self : SoundnessRecordEntry,
) -> String {
  let sb = StringBuilder(capacity=320)
  sb.write_string("{\"backend\":")
  sb.write_string(json_string(self.backend))
  sb.write_string(",\"created_at\":")
  sb.write_string(json_string(self.created_at))
  sb.write_string(",\"entry_id\":")
  sb.write_string(json_string(self.entry_id))
  sb.write_string(",\"entry_sha256\":")
  sb.write_string(json_string(self.entry_sha256))
  sb.write_string(",\"kind\":")
  sb.write_string(json_string(self.kind.as_str()))
  sb.write_string(",\"prev_entry_sha256\":")
  sb.write_string(json_string(self.prev_entry_sha256))
  sb.write_string(",\"resolves_entry_id\":")
  sb.write_string(json_string(self.resolves_entry_id))
  sb.write_string(",\"reviewer_model_family\":")
  sb.write_string(json_string(self.reviewer_model_family))
  sb.write_string(",\"seq\":")
  sb.write_string(self.seq.to_string())
  sb.write_string(",\"status\":")
  sb.write_string(json_string(self.status.as_str()))
  sb.write_string(",\"summary\":")
  sb.write_string(json_string(self.summary))
  sb.write_string(",\"tree_oid\":")
  sb.write_string(json_string(self.tree_oid))
  sb.write_char('}')
  sb.to_string()
}

///|
/// Construct and seal a canonical `SoundnessRecordEntry` governed by `@proofs`.
pub fn SoundnessRecordEntry::create(
  entry_id~ : String,
  seq~ : Int,
  kind~ : SoundnessKind,
  backend~ : String,
  status~ : SoundnessStatus,
  resolves_entry_id? : String = "",
  reviewer_model_family~ : String,
  summary~ : String,
  tree_oid~ : String,
  created_at~ : String,
  prev_entry_sha256~ : String,
) -> Result[SoundnessRecordEntry, SoundnessRecordError] {
  let clean_id = sr_trim(entry_id)
  let clean_backend = sr_canonical_backend(backend)
  let clean_family = sr_trim(reviewer_model_family)
  let clean_summary = sr_trim(summary)
  let clean_tree = sr_trim(tree_oid)
  let clean_created = sr_trim(created_at)
  let clean_resolves = sr_trim(resolves_entry_id)
  let clean_prev = sr_trim(prev_entry_sha256)
  if clean_id == "" {
    return Err(MissingField("entry_id"))
  }
  if clean_backend == "" {
    return Err(MissingField("backend"))
  }
  if clean_family == "" {
    return Err(MissingField("reviewer_model_family"))
  }
  if clean_summary == "" {
    return Err(MissingField("summary"))
  }
  if clean_created == "" {
    return Err(MissingField("created_at"))
  }
  if !is_valid_nonzero_tree_sha(clean_tree) {
    return Err(
      InvalidTreeOid(
        "tree_oid '" +
        clean_tree +
        "' must be a non-zero 40- or 64-char lowercase hex git tree OID",
      ),
    )
  }
  if seq < 0 {
    return Err(SequenceMismatch(expected=0, actual=seq))
  }
  let prev_valid = if seq == 0 {
    clean_prev == SOUNDNESS_GENESIS_SHA256
  } else {
    is_raw_sha256_hex(clean_prev)
  }
  if !prev_valid {
    return Err(
      ChainLinkBroken(
        seq~,
        expected=if seq == 0 { SOUNDNESS_GENESIS_SHA256 } else { "<64-hex>" },
        actual=clean_prev,
      ),
    )
  }
  let res_valid = match status {
    Open => clean_resolves == ""
    Resolved => clean_resolves != "" && clean_resolves != clean_id
  }
  if !res_valid {
    return Err(
      InvalidResolutionTarget(
        "open entries must have empty resolves_entry_id; resolved entries must cite an earlier open entry_id",
      ),
    )
  }
  let draft : SoundnessRecordEntry = {
    entry_id: clean_id,
    seq,
    kind,
    backend: clean_backend,
    status,
    resolves_entry_id: clean_resolves,
    reviewer_model_family: clean_family,
    summary: clean_summary,
    tree_oid: clean_tree,
    created_at: clean_created,
    prev_entry_sha256: clean_prev,
    entry_sha256: "",
  }
  let digest = draft.compute_entry_sha256()
  let entry_rec : SoundnessRecordEntry = { ..draft, entry_sha256: digest }
  let ok = @proofs.q11_soundness_entry_admissible(
    entry_rec.kind.code(),
    entry_rec.status.code(),
    entry_rec.entry_id != "",
    entry_rec.backend != "",
    entry_rec.reviewer_model_family != "",
    entry_rec.summary != "",
    is_valid_nonzero_tree_sha(entry_rec.tree_oid),
    entry_rec.seq == seq,
    prev_valid,
    res_valid,
    entry_rec.entry_sha256 == digest &&
    is_raw_sha256_hex(entry_rec.entry_sha256),
  )
  if !ok {
    return Err(InvalidJson("entry failed proved soundness admission kernel"))
  }
  Ok(entry_rec)
}

///|
/// Append-only hash-chained `SoundnessRecord` ledger (`silverfire-soundness-record/1`).
#derive(Eq, Debug)
pub(all) struct SoundnessRecordLedger {
  schema : String
  entries : Array[SoundnessRecordEntry]
  head_sha256 : String
}

///|
pub fn SoundnessRecordLedger::empty() -> SoundnessRecordLedger {
  {
    schema: SCHEMA_SOUNDNESS_RECORD_V1,
    entries: [],
    head_sha256: SOUNDNESS_GENESIS_SHA256,
  }
}

///|
/// Append a new entry to the ledger, returning a new verified hash-chained ledger.
/// Never mutates or deletes any prior entry (`Q11-24`).
pub fn SoundnessRecordLedger::append(
  self : SoundnessRecordLedger,
  entry_id~ : String,
  kind~ : SoundnessKind,
  backend~ : String,
  status~ : SoundnessStatus,
  resolves_entry_id? : String = "",
  reviewer_model_family~ : String,
  summary~ : String,
  tree_oid~ : String,
  created_at~ : String,
) -> Result[SoundnessRecordLedger, SoundnessRecordError] {
  match self.verify() {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  let next_seq = self.entries.length()
  let expected_prev = if next_seq == 0 {
    SOUNDNESS_GENESIS_SHA256
  } else {
    self.entries[next_seq - 1].entry_sha256
  }
  let entry = match
    SoundnessRecordEntry::create(
      entry_id~,
      seq=next_seq,
      kind~,
      backend~,
      status~,
      resolves_entry_id~,
      reviewer_model_family~,
      summary~,
      tree_oid~,
      created_at~,
      prev_entry_sha256=expected_prev,
    ) {
    Ok(e) => e
    Err(err) => return Err(err)
  }
  let next_entries : Array[SoundnessRecordEntry] = []
  for prev in self.entries {
    next_entries.push(prev)
  }
  next_entries.push(entry)
  let next_ledger : SoundnessRecordLedger = {
    schema: SCHEMA_SOUNDNESS_RECORD_V1,
    entries: next_entries,
    head_sha256: entry.entry_sha256,
  }
  match verify_soundness_history_append_only(self, next_ledger) {
    Ok(_) => Ok(next_ledger)
    Err(e) => Err(e)
  }
}

///|
/// Verify full structural, chain-link, resolution-target, and digest integrity
/// of a `SoundnessRecordLedger` (`Q11-24`).
pub fn SoundnessRecordLedger::verify(
  self : SoundnessRecordLedger,
) -> Result[Unit, SoundnessRecordError] {
  if self.schema != SCHEMA_SOUNDNESS_RECORD_V1 {
    return Err(
      InvalidSchema(
        "expected '" +
        SCHEMA_SOUNDNESS_RECORD_V1 +
        "' got '" +
        self.schema +
        "'",
      ),
    )
  }
  let seen_ids : Map[String, SoundnessRecordEntry] = Map([])
  let resolved_targets : Map[String, Bool] = Map([])
  let mut expected_prev = SOUNDNESS_GENESIS_SHA256
  for i = 0; i < self.entries.length(); i = i + 1 {
    let e = self.entries[i]
    let has_id = sr_trim(e.entry_id) != ""
    if !has_id {
      return Err(MissingField("entries[" + i.to_string() + "].entry_id"))
    }
    if seen_ids.contains(e.entry_id) {
      return Err(DuplicateEntryId(e.entry_id))
    }
    let has_backend = sr_canonical_backend(e.backend) != ""
    if !has_backend {
      return Err(MissingField("entries[" + i.to_string() + "].backend"))
    }
    let has_family = sr_trim(e.reviewer_model_family) != ""
    if !has_family {
      return Err(
        MissingField("entries[" + i.to_string() + "].reviewer_model_family"),
      )
    }
    let has_summary = sr_trim(e.summary) != ""
    if !has_summary {
      return Err(MissingField("entries[" + i.to_string() + "].summary"))
    }
    if sr_trim(e.created_at) == "" {
      return Err(MissingField("entries[" + i.to_string() + "].created_at"))
    }
    let tree_ok = is_valid_nonzero_tree_sha(e.tree_oid)
    if !tree_ok {
      return Err(InvalidTreeOid(e.tree_oid))
    }
    let seq_ok = e.seq == i
    if !seq_ok {
      return Err(SequenceMismatch(expected=i, actual=e.seq))
    }
    let prev_ok = e.prev_entry_sha256 == expected_prev
    if !prev_ok {
      return Err(
        ChainLinkBroken(
          seq=i,
          expected=expected_prev,
          actual=e.prev_entry_sha256,
        ),
      )
    }
    let res_ok = match e.status {
      Open => e.resolves_entry_id == ""
      Resolved =>
        match seen_ids.get(e.resolves_entry_id) {
          Some(target) =>
            target.status == Open &&
            sr_canonical_backend(target.backend) ==
            sr_canonical_backend(e.backend) &&
            !resolved_targets.contains(target.entry_id)
          None => false
        }
    }
    if !res_ok {
      return Err(
        InvalidResolutionTarget(
          "entry '" +
          e.entry_id +
          "' has invalid resolves_entry_id '" +
          e.resolves_entry_id +
          "'",
        ),
      )
    }
    let recomputed = e.compute_entry_sha256()
    let digest_ok = is_raw_sha256_hex(e.entry_sha256) &&
      constant_time_eq_bytes(
        @utf8.encode(e.entry_sha256),
        @utf8.encode(recomputed),
      )
    if !digest_ok {
      return Err(
        EntryDigestMismatch(
          entry_id=e.entry_id,
          expected=recomputed,
          actual=e.entry_sha256,
        ),
      )
    }
    let admissible = @proofs.q11_soundness_entry_admissible(
      e.kind.code(),
      e.status.code(),
      has_id,
      has_backend,
      has_family,
      has_summary,
      tree_ok,
      seq_ok,
      prev_ok,
      res_ok,
      digest_ok,
    )
    if !admissible {
      return Err(
        InvalidJson(
          "entry '" + e.entry_id + "' rejected by soundness admission kernel",
        ),
      )
    }
    seen_ids[e.entry_id] = e
    if e.status == Resolved {
      resolved_targets[e.resolves_entry_id] = true
    }
    expected_prev = e.entry_sha256
  }
  if self.head_sha256 != expected_prev {
    return Err(
      HeadDigestMismatch(expected=expected_prev, actual=self.head_sha256),
    )
  }
  Ok(())
}

///|
/// Verify append-only commit history between a historical `prior` SoundnessRecord
/// and a candidate `next` SoundnessRecord (`Q11-24`).
/// Rejects deletions, truncations, or edits to any historical entry.
pub fn verify_soundness_history_append_only(
  prior : SoundnessRecordLedger,
  next : SoundnessRecordLedger,
) -> Result[Unit, SoundnessRecordError] {
  let prior_ok = match prior.verify() {
    Ok(_) => true
    Err(e) => return Err(e)
  }
  let next_ok = match next.verify() {
    Ok(_) => true
    Err(e) => return Err(e)
  }
  let prior_len = prior.entries.length()
  let next_len = next.entries.length()
  let mut prefix_ok = next_len >= prior_len
  let mut mutated_seq = -1
  let mut mutated_id = ""
  if prefix_ok {
    for i = 0; i < prior_len; i = i + 1 {
      let pe = prior.entries[i]
      let ne = next.entries[i]
      if pe != ne || pe.entry_sha256 != ne.entry_sha256 {
        prefix_ok = false
        mutated_seq = i
        mutated_id = pe.entry_id
        break
      }
    }
  }
  let allowed = @proofs.q11_soundness_history_append_only(
    prior_len, next_len, prior_ok, next_ok, prefix_ok,
  )
  if !allowed {
    if next_len < prior_len {
      return Err(HistoryTruncated(prior_len~, next_len~))
    }
    if mutated_seq >= 0 {
      return Err(HistoryMutated(seq=mutated_seq, entry_id=mutated_id))
    }
    return Err(
      HistoryMutated(
        seq=0,
        entry_id="append-only history check rejected by proved kernel",
      ),
    )
  }
  Ok(())
}

///|
/// Alias for `verify_soundness_history_append_only` (`W3-05`).
pub fn verify_append_only_extension(
  prior : SoundnessRecordLedger,
  next : SoundnessRecordLedger,
) -> Result[Unit, SoundnessRecordError] {
  verify_soundness_history_append_only(prior, next)
}

///|
/// Mandatory anchored SoundnessRecord release gate (`Q11-24`, `Q11-25`, `W3-05`).
/// - Rejects omitted prior checkpoint OR omitted current ledger fail-closed with
///   `Q11-24/25[missing-soundness-history]`.
/// - Verifies append-only prefix continuity (`verify_append_only_extension`)
///   BEFORE computing open faults for `used_backends`.
/// - Directly governed by `@proofs.q11_soundness_anchored_gate_allowed`.
pub fn check_release_gate_soundness_anchored(
  prior~ : SoundnessRecordLedger?,
  next~ : SoundnessRecordLedger?,
  used_backends~ : Array[String],
) -> SoundnessReleaseGateResult {
  let norm_used_raw : Array[String] = []
  for b in used_backends {
    let nb = sr_canonical_backend(b)
    if nb != "" {
      norm_used_raw.push(nb)
    }
  }
  let norm_used = sort_strings_lex(norm_used_raw, dedup=true)
  match (prior, next) {
    (Some(prior_ledger), Some(current_ledger)) =>
      match verify_append_only_extension(prior_ledger, current_ledger) {
        Err(err) => {
          let allowed = @proofs.q11_soundness_anchored_gate_allowed(
            true, true, false, 0,
          )
          {
            allowed,
            verdict: if allowed { Passed } else { Failed },
            ledger_valid: false,
            used_backends: norm_used,
            blocking_faults: [],
            unused_backend_open_faults: [],
            error_detail: err.to_string(),
          }
        }
        Ok(_) => {
          let inner = check_release_gate_soundness(
            current_ledger, norm_used,
          )
          let allowed = @proofs.q11_soundness_anchored_gate_allowed(
            true,
            true,
            inner.ledger_valid,
            inner.blocking_faults.length(),
          )
          {
            ..inner,
            allowed,
            verdict: if allowed { Passed } else { Failed },
          }
        }
      }
    (prior_opt, current_opt) => {
      let has_p = !(prior_opt is None)
      let has_c = !(current_opt is None)
      let allowed = @proofs.q11_soundness_anchored_gate_allowed(
        has_p, has_c, false, 0,
      )
      {
        allowed,
        verdict: if allowed { Passed } else { Failed },
        ledger_valid: false,
        used_backends: norm_used,
        blocking_faults: [],
        unused_backend_open_faults: [],
        error_detail: "Q11-24/25[missing-soundness-history]: release requires both repository prior checkpoint and current SoundnessRecord ledger",
      }
    }
  }
}

///|
/// Return all currently open soundness faults in the ledger (every `Open` entry
/// not closed by a subsequent valid `Resolved` entry).
pub fn open_soundness_faults(
  ledger : SoundnessRecordLedger,
) -> Result[Array[SoundnessRecordEntry], SoundnessRecordError] {
  match ledger.verify() {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  let resolved : Map[String, Bool] = Map([])
  for e in ledger.entries {
    if e.status == Resolved {
      resolved[e.resolves_entry_id] = true
    }
  }
  let open_list : Array[SoundnessRecordEntry] = []
  for e in ledger.entries {
    if e.status == Open && !resolved.contains(e.entry_id) {
      open_list.push(e)
    }
  }
  Ok(open_list)
}

///|
/// Release Gate soundness check output (`Q11-24`, `Q11-25`).
#derive(Eq, Debug)
pub(all) struct SoundnessReleaseGateResult {
  allowed : Bool
  verdict : EvidenceStatus
  ledger_valid : Bool
  used_backends : Array[String]
  blocking_faults : Array[SoundnessRecordEntry]
  unused_backend_open_faults : Array[SoundnessRecordEntry]
  error_detail : String
}

///|
/// Evaluate release eligibility against `SoundnessRecordLedger` (`Q11-25`).
/// Blocks iff the ledger is invalid OR any Backend in `used_backends` has an
/// open soundness fault; open faults on UNUSED Backends are reported as
/// informational and do NOT block release.
pub fn check_release_gate_soundness(
  ledger : SoundnessRecordLedger,
  used_backends : Array[String],
) -> SoundnessReleaseGateResult {
  let norm_used_raw : Array[String] = []
  for b in used_backends {
    let nb = sr_canonical_backend(b)
    if nb != "" {
      norm_used_raw.push(nb)
    }
  }
  let norm_used = sort_strings_lex(norm_used_raw, dedup=true)
  let used_set : Map[String, Bool] = Map([])
  for b in norm_used {
    used_set[b] = true
  }
  match open_soundness_faults(ledger) {
    Err(err) => {
      let allowed = @proofs.q11_soundness_release_gate_allowed(false, 0)
      {
        allowed,
        verdict: if allowed {
          Passed
        } else {
          Failed
        },
        ledger_valid: false,
        used_backends: norm_used,
        blocking_faults: [],
        unused_backend_open_faults: [],
        error_detail: err.to_string(),
      }
    }
    Ok(all_open) => {
      let blocking : Array[SoundnessRecordEntry] = []
      let unused_open : Array[SoundnessRecordEntry] = []
      for f in all_open {
        if used_set.contains(sr_canonical_backend(f.backend)) {
          blocking.push(f)
        } else {
          unused_open.push(f)
        }
      }
      let allowed = @proofs.q11_soundness_release_gate_allowed(
        true,
        blocking.length(),
      )
      {
        allowed,
        verdict: if allowed {
          Passed
        } else {
          Failed
        },
        ledger_valid: true,
        used_backends: norm_used,
        blocking_faults: blocking,
        unused_backend_open_faults: unused_open,
        error_detail: if allowed {
          ""
        } else {
          "open soundness fault(s) on used Backend(s)"
        },
      }
    }
  }
}

///|
/// Emit a real `silverfire-evidence/2` `ReceiptV2` recording a `SoundnessRecord`
/// release-gate check using strictly typed `x-*` Q01-05 extension slots.
pub fn issue_soundness_check_receipt_v2(
  ledger : SoundnessRecordLedger,
  used_backends : Array[String],
  tree~ : String,
  dirty_count~ : Int,
  row~ : String,
  checker_digest~ : String,
  toolchain_digest~ : String,
  issuer~ : ReceiptIssuer,
  provenance~ : ReceiptProvenance,
) -> Result[ReceiptV2, ReceiptError] {
  if !is_valid_nonzero_tree_sha(tree) {
    return Err(
      InvalidFieldValue(
        field="tree",
        detail="tree OID is malformed or an all-zero placeholder",
      ),
    )
  }
  let gate = check_release_gate_soundness(ledger, used_backends)
  let blocking_ids : Array[String] = []
  for f in gate.blocking_faults {
    blocking_ids.push(f.entry_id + ":" + f.backend + ":" + f.kind.as_str())
  }
  let exts : Array[ExtensionSlot] = [
    { key: "x-soundness.ledger-head", value: ExtString(ledger.head_sha256) },
    {
      key: "x-soundness.entry-count",
      value: ExtInt(ledger.entries.length()),
    },
    { key: "x-soundness.ledger-valid", value: ExtBool(gate.ledger_valid) },
    {
      key: "x-soundness.used-backends",
      value: ExtStringArray(gate.used_backends),
    },
    {
      key: "x-soundness.blocking-faults",
      value: ExtStringArray(blocking_ids),
    },
  ]
  ReceiptV2::create(
    kind=Evidence,
    result=gate.verdict,
    evidence_level=L0,
    tree~,
    dirty_count~,
    row~,
    method_name="soundness-record-gate",
    backend="mars-soundness-record",
    checker_digest~,
    toolchain_digest~,
    limits={ timeout_s: 30, memory_mb: Some(512), cpu_cores: Some(1) },
    reads=[],
    attachments=[],
    per_goal_axioms=[],
    named_assumptions=[],
    issuer~,
    provenance~,
    extensions=exts,
  )
}

///|
/// Canonical JSON serialization of `SoundnessRecordLedger`.
pub fn SoundnessRecordLedger::to_canonical_json(
  self : SoundnessRecordLedger,
) -> String {
  let sb = StringBuilder(capacity=512)
  sb.write_string("{\"entries\":[")
  for i = 0; i < self.entries.length(); i = i + 1 {
    if i > 0 {
      sb.write_char(',')
    }
    sb.write_string(self.entries[i].to_canonical_json())
  }
  sb.write_string("],\"head_sha256\":")
  sb.write_string(json_string(self.head_sha256))
  sb.write_string(",\"schema\":")
  sb.write_string(json_string(self.schema))
  sb.write_char('}')
  sb.to_string()
}

///|
pub fn SoundnessRecordLedger::to_canonical_bytes(
  self : SoundnessRecordLedger,
) -> Bytes {
  @utf8.encode(self.to_canonical_json())
}

///|
fn sr_req_string(
  obj : Map[String, Json],
  key : String,
) -> Result[String, SoundnessRecordError] {
  match obj.get(key) {
    Some(String(s)) => Ok(s)
    Some(_) => Err(InvalidJson("field '" + key + "' must be a string"))
    None => Err(MissingField(key))
  }
}

///|
fn sr_req_int(
  obj : Map[String, Json],
  key : String,
) -> Result[Int, SoundnessRecordError] {
  match obj.get(key) {
    Some(Number(n, ..)) => {
      let i = n.to_int()
      if i.to_double() != n {
        Err(InvalidJson("field '" + key + "' must be an integer"))
      } else {
        Ok(i)
      }
    }
    Some(_) => Err(InvalidJson("field '" + key + "' must be an integer"))
    None => Err(MissingField(key))
  }
}

///|
fn sr_parse_entry_json(
  j : Json,
) -> Result[SoundnessRecordEntry, SoundnessRecordError] {
  let obj = match j {
    Object(m) => m
    _ => return Err(InvalidJson("SoundnessRecordEntry must be a JSON object"))
  }
  // Reject unknown keys fail-closed
  let allowed_keys : Map[String, Bool] = Map([
    ("backend", true),
    ("created_at", true),
    ("entry_id", true),
    ("entry_sha256", true),
    ("kind", true),
    ("prev_entry_sha256", true),
    ("resolves_entry_id", true),
    ("reviewer_model_family", true),
    ("seq", true),
    ("status", true),
    ("summary", true),
    ("tree_oid", true),
  ])
  for k, _ in obj {
    if !allowed_keys.contains(k) {
      return Err(InvalidJson("unknown entry key '" + k + "'"))
    }
  }
  let entry_id = match sr_req_string(obj, "entry_id") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let seq = match sr_req_int(obj, "seq") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let kind_s = match sr_req_string(obj, "kind") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let kind = match SoundnessKind::parse(kind_s) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let backend = match sr_req_string(obj, "backend") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let status_s = match sr_req_string(obj, "status") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let status = match SoundnessStatus::parse(status_s) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let resolves_entry_id = match obj.get("resolves_entry_id") {
    Some(String(s)) => s
    Some(_) =>
      return Err(InvalidJson("field 'resolves_entry_id' must be a string"))
    None => ""
  }
  let reviewer_model_family = match
    sr_req_string(obj, "reviewer_model_family") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let summary = match sr_req_string(obj, "summary") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let tree_oid = match sr_req_string(obj, "tree_oid") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let created_at = match sr_req_string(obj, "created_at") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let prev_entry_sha256 = match sr_req_string(obj, "prev_entry_sha256") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let entry_sha256 = match sr_req_string(obj, "entry_sha256") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  Ok({
    entry_id,
    seq,
    kind,
    backend,
    status,
    resolves_entry_id,
    reviewer_model_family,
    summary,
    tree_oid,
    created_at,
    prev_entry_sha256,
    entry_sha256,
  })
}

///|
/// Parse and cryptographically verify a `SoundnessRecordLedger` JSON string (`Q11-24`).
pub fn parse_soundness_record_json(
  raw : String,
) -> Result[SoundnessRecordLedger, SoundnessRecordError] {
  let j = @json.parse(raw, reject_duplicate_keys=true) catch {
    e => return Err(InvalidJson(e.to_string()))
  }
  let obj = match j {
    Object(m) => m
    _ => return Err(InvalidJson("SoundnessRecordLedger must be a JSON object"))
  }
  for k, _ in obj {
    if k != "schema" && k != "entries" && k != "head_sha256" {
      return Err(InvalidJson("unknown ledger key '" + k + "'"))
    }
  }
  let schema = match sr_req_string(obj, "schema") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let head_sha256 = match sr_req_string(obj, "head_sha256") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let entries_arr = match obj.get("entries") {
    Some(Array(xs)) => xs
    Some(_) => return Err(InvalidJson("field 'entries' must be an array"))
    None => return Err(MissingField("entries"))
  }
  let entries : Array[SoundnessRecordEntry] = []
  for item in entries_arr {
    match sr_parse_entry_json(item) {
      Ok(e) => entries.push(e)
      Err(err) => return Err(err)
    }
  }
  let ledger : SoundnessRecordLedger = { schema, entries, head_sha256 }
  match ledger.verify() {
    Ok(_) => Ok(ledger)
    Err(err) => Err(err)
  }
}

///|
pub fn parse_soundness_record_bytes(
  raw : Bytes,
) -> Result[SoundnessRecordLedger, SoundnessRecordError] {
  let s = @utf8.decode(raw) catch {
    _ => return Err(InvalidJson("SoundnessRecord bytes are not valid UTF-8"))
  }
  parse_soundness_record_json(s)
}
