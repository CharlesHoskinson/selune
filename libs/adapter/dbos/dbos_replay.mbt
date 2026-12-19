///|
/// In-tree DBOS `ReplayVerifier` adapter residing under `libs/adapter/dbos/`
/// strictly outside the Silverfire core libraries (`Q06-08`, `Q06-09`).
///
/// Implements all three Silverfire core `ReplayVerifier` traits:
///   - `@ev.ReplayVerifier` (`hoskinson/agentic_evidence`, gate Receipt issuance)
///   - `@coord.ReplayVerifier` (`hoskinson/selune_coordinator`, cell closure)
///   - `@rt.ReplayVerifier` (`hoskinson/agentic_runtime`, runtime claim replay)
///
/// Every replay check independently verifies raw `replay_log_bytes` SHA-256 and,
/// when present, decodes and verifies `ReceiptV2` bytes through `@ev.parse_receipt_v2_bytes`.

///|
#derive(Eq, Debug)
pub(all) struct DbosAgendaEntry {
  workflow_id : String
  cell_id : String
  row : String
  method_name : String
  backend : String
  tree_oid : String
  toolchain_digest : String
  evidence_receipt_sha256 : String
  raw_receipt_bytes : Bytes?
  observed_result : @ev.EvidenceStatus
  observed_level : @ev.EvidenceLevel
  replay_log_bytes : Bytes
  replay_log_sha256 : String
  exit_code : Int
}

///|
pub struct DbosReplayAdapter {
  priv agenda_id : String
  priv by_receipt_sha : Map[String, DbosAgendaEntry]
  priv by_cell_id : Map[String, DbosAgendaEntry]
}

///|
pub fn DbosReplayAdapter::new(agenda_id~ : String) -> DbosReplayAdapter {
  { agenda_id, by_receipt_sha: Map([]), by_cell_id: Map([]) }
}

///|
pub fn DbosReplayAdapter::agenda_id(self : DbosReplayAdapter) -> String {
  self.agenda_id
}

///|
pub fn DbosReplayAdapter::record_entry(
  self : DbosReplayAdapter,
  entry : DbosAgendaEntry,
) -> Result[Unit, String] {
  if entry.workflow_id == "" ||
    entry.tree_oid == "" ||
    entry.toolchain_digest == "" {
    return Err("DBOS entry missing workflow_id, tree_oid, or toolchain_digest")
  }
  if entry.replay_log_bytes.length() == 0 {
    return Err("DBOS entry requires non-empty replay_log_bytes")
  }
  let computed_log_sha = @ev.sha256_bytes_hex(entry.replay_log_bytes)
  if computed_log_sha != entry.replay_log_sha256 {
    return Err(
      "DBOS entry replay_log_sha256 mismatch: expected=" +
      entry.replay_log_sha256 +
      " computed=" +
      computed_log_sha,
    )
  }
  match entry.raw_receipt_bytes {
    None => ()
    Some(raw) => {
      let rec = match @ev.parse_receipt_v2_bytes(raw) {
        Ok(r) => r
        Err(e) =>
          return Err(
            "DBOS entry raw_receipt_bytes failed ReceiptV2 decode: " +
            @debug.to_string(e),
          )
      }
      match rec.verify_self_digest() {
        Ok(_) => ()
        Err(e) =>
          return Err(
            "DBOS entry raw_receipt_bytes failed self-digest: " +
            @debug.to_string(e),
          )
      }
      if rec.receipt_sha256() != entry.evidence_receipt_sha256 &&
        @ev.sha256_bytes_hex(raw) != entry.evidence_receipt_sha256 {
        return Err(
          "DBOS entry raw_receipt_bytes digest does not match evidence_receipt_sha256",
        )
      }
    }
  }
  if entry.evidence_receipt_sha256 != "" {
    self.by_receipt_sha[entry.evidence_receipt_sha256] = entry
  }
  if entry.cell_id != "" {
    self.by_cell_id[entry.cell_id] = entry
  }
  Ok(())
}

///|
/// Insert a raw entry without pre-validation (for negative tamper tests verifying
/// that `replay` / `verify_replay` / `verify_replay_claim` independently re-verify bytes).
pub fn DbosReplayAdapter::record_unverified_entry_for_test(
  self : DbosReplayAdapter,
  entry : DbosAgendaEntry,
) -> Unit {
  if entry.evidence_receipt_sha256 != "" {
    self.by_receipt_sha[entry.evidence_receipt_sha256] = entry
  }
  if entry.cell_id != "" {
    self.by_cell_id[entry.cell_id] = entry
  }
}

///|
fn ev_to_rt_status(s : @ev.EvidenceStatus) -> @rt.EvidenceStatus {
  match s {
    @ev.EvidenceStatus::Proved => @rt.EvidenceStatus::Proved
    @ev.EvidenceStatus::Passed => @rt.EvidenceStatus::Passed
    @ev.EvidenceStatus::Failed => @rt.EvidenceStatus::Failed
    @ev.EvidenceStatus::Disproved => @rt.EvidenceStatus::Disproved
    @ev.EvidenceStatus::Counterexample => @rt.EvidenceStatus::Counterexample
    @ev.EvidenceStatus::Timeout => @rt.EvidenceStatus::Timeout
    @ev.EvidenceStatus::Unknown => @rt.EvidenceStatus::Unknown
    @ev.EvidenceStatus::Unsupported => @rt.EvidenceStatus::Unsupported
    @ev.EvidenceStatus::Cancelled => @rt.EvidenceStatus::Cancelled
    @ev.EvidenceStatus::ToolError => @rt.EvidenceStatus::ToolError
  }
}

///|
fn verify_entry_bytes_integrity(entry : DbosAgendaEntry) -> Result[String, String] {
  if entry.replay_log_bytes.length() == 0 {
    return Err("empty replay_log_bytes")
  }
  let actual_log_sha = @ev.sha256_bytes_hex(entry.replay_log_bytes)
  if actual_log_sha != entry.replay_log_sha256 {
    return Err(
      "replay_log_sha256 tamper detected: recorded=" +
      entry.replay_log_sha256 +
      " actual=" +
      actual_log_sha,
    )
  }
  match entry.raw_receipt_bytes {
    None => ()
    Some(raw) => {
      let rec = match @ev.parse_receipt_v2_bytes(raw) {
        Ok(r) => r
        Err(e) =>
          return Err("raw_receipt_bytes decode failed: " + @debug.to_string(e))
      }
      match rec.verify_self_digest() {
        Ok(_) => ()
        Err(e) =>
          return Err("raw_receipt_bytes self-digest failed: " + @debug.to_string(e))
      }
      if rec.tree() != entry.tree_oid {
        return Err("receipt tree does not match DBOS entry tree_oid")
      }
      if rec.toolchain_digest() != entry.toolchain_digest {
        return Err(
          "receipt toolchain_digest does not match DBOS entry toolchain_digest",
        )
      }
      if rec.result() != entry.observed_result {
        return Err("receipt verdict does not match DBOS entry observed_result")
      }
      if rec.evidence_level() != entry.observed_level {
        return Err(
          "receipt evidence_level does not match DBOS entry observed_level",
        )
      }
    }
  }
  Ok(actual_log_sha)
}

///|
/// Q06-09: Implementation of Silverfire core `@ev.ReplayVerifier` for gate Receipt issuance.
pub impl @ev.ReplayVerifier for DbosReplayAdapter with replay(self, req) {
  let entry = match self.by_receipt_sha.get(req.evidence_receipt_sha256) {
    Some(e) => e
    None =>
      return Err(
        @ev.ReceiptError::ReplayMismatch(
          field="evidence_receipt_sha256",
          expected=req.evidence_receipt_sha256,
          actual="<not found in DBOS agenda '" + self.agenda_id + "'>",
        ),
      )
  }
  let verified_log_sha = match verify_entry_bytes_integrity(entry) {
    Ok(s) => s
    Err(msg) =>
      return Err(
        @ev.ReceiptError::ReplayMismatch(
          field="replay_log_bytes",
          expected="verified sha256",
          actual=msg,
        ),
      )
  }
  if entry.tree_oid != req.tree {
    return Err(
      @ev.ReceiptError::ReplayMismatch(
        field="tree",
        expected=req.tree,
        actual=entry.tree_oid,
      ),
    )
  }
  if entry.toolchain_digest != req.toolchain_digest {
    return Err(
      @ev.ReceiptError::ReplayMismatch(
        field="toolchain_digest",
        expected=req.toolchain_digest,
        actual=entry.toolchain_digest,
      ),
    )
  }
  if entry.row != req.row {
    return Err(
      @ev.ReceiptError::ReplayMismatch(
        field="row",
        expected=req.row,
        actual=entry.row,
      ),
    )
  }
  if entry.method_name != req.method_name {
    return Err(
      @ev.ReceiptError::ReplayMismatch(
        field="method_name",
        expected=req.method_name,
        actual=entry.method_name,
      ),
    )
  }
  if entry.backend != req.backend {
    return Err(
      @ev.ReceiptError::ReplayMismatch(
        field="backend",
        expected=req.backend,
        actual=entry.backend,
      ),
    )
  }
  if entry.observed_result != req.expected_result {
    return Err(
      @ev.ReceiptError::ReplayMismatch(
        field="result",
        expected=req.expected_result.as_str(),
        actual=entry.observed_result.as_str(),
      ),
    )
  }
  if entry.observed_level != req.expected_level {
    return Err(
      @ev.ReceiptError::ReplayMismatch(
        field="evidence_level",
        expected=req.expected_level.as_str(),
        actual=entry.observed_level.as_str(),
      ),
    )
  }
  Ok({
    tree: entry.tree_oid,
    toolchain_digest: entry.toolchain_digest,
    result: entry.observed_result,
    evidence_level: entry.observed_level,
    replay_log_bytes: entry.replay_log_bytes,
    replay_log_sha256: verified_log_sha,
  })
}

///|
/// Q06-09: Implementation of Silverfire core `@coord.ReplayVerifier` for coordinator cell closure.
pub impl @coord.ReplayVerifier for DbosReplayAdapter with verify_replay(
  self,
  cell_id,
  tree_oid,
  toolchain_digest,
) {
  let entry = match self.by_cell_id.get(cell_id) {
    Some(e) => e
    None => return @coord.ReplayOutcome::NotReplayed
  }
  let verified_log_sha = match verify_entry_bytes_integrity(entry) {
    Ok(s) => s
    Err(msg) => return @coord.ReplayOutcome::Diverged(reason=msg)
  }
  if entry.tree_oid != tree_oid {
    return @coord.ReplayOutcome::Diverged(
      reason="tree_oid mismatch: expected=" +
      tree_oid +
      " actual=" +
      entry.tree_oid,
    )
  }
  if entry.toolchain_digest != toolchain_digest {
    return @coord.ReplayOutcome::Diverged(
      reason="toolchain_digest mismatch: expected=" +
      toolchain_digest +
      " actual=" +
      entry.toolchain_digest,
    )
  }
  if !entry.observed_result.is_positive() {
    return @coord.ReplayOutcome::Diverged(
      reason="non-positive DBOS replay verdict: " +
      entry.observed_result.as_str(),
    )
  }
  @coord.ReplayOutcome::Matched(replay_log_sha256=verified_log_sha)
}

///|
/// Q06-09: Implementation of Silverfire core `@rt.ReplayVerifier` for runtime claim verification.
pub impl @rt.ReplayVerifier for DbosReplayAdapter with verify_replay_claim(
  self,
  claim,
) {
  let entry = match self.by_receipt_sha.get(claim.evidence_receipt_sha256) {
    Some(e) => e
    None =>
      return @rt.ReplayCheckOutcome::ReplayUnavailable(
        reason="no DBOS replay entry for receipt " +
        claim.evidence_receipt_sha256,
      )
  }
  let verified_log_sha = match verify_entry_bytes_integrity(entry) {
    Ok(s) => s
    Err(msg) =>
      return @rt.ReplayCheckOutcome::ReplayDiverged(
        field="replay_log_bytes",
        expected="verified sha256",
        actual=msg,
        replay_log_sha256=entry.replay_log_sha256,
      )
  }
  if entry.tree_oid != claim.tree_oid {
    return @rt.ReplayCheckOutcome::ReplayDiverged(
      field="tree_oid",
      expected=claim.tree_oid,
      actual=entry.tree_oid,
      replay_log_sha256=verified_log_sha,
    )
  }
  if entry.toolchain_digest != claim.toolchain_digest {
    return @rt.ReplayCheckOutcome::ReplayDiverged(
      field="toolchain_digest",
      expected=claim.toolchain_digest,
      actual=entry.toolchain_digest,
      replay_log_sha256=verified_log_sha,
    )
  }
  let rt_status = ev_to_rt_status(entry.observed_result)
  if rt_status != claim.expected_result {
    return @rt.ReplayCheckOutcome::ReplayDiverged(
      field="result",
      expected=claim.expected_result.as_wire_string(),
      actual=rt_status.as_wire_string(),
      replay_log_sha256=verified_log_sha,
    )
  }
  if entry.observed_level.as_str() != claim.expected_level {
    return @rt.ReplayCheckOutcome::ReplayDiverged(
      field="evidence_level",
      expected=claim.expected_level,
      actual=entry.observed_level.as_str(),
      replay_log_sha256=verified_log_sha,
    )
  }
  @rt.ReplayCheckOutcome::ReplayMatched(
    tree_oid=entry.tree_oid,
    toolchain_digest=entry.toolchain_digest,
    result=rt_status,
    evidence_level=entry.observed_level.as_str(),
    replay_log_bytes=entry.replay_log_bytes,
    replay_log_sha256=verified_log_sha,
  )
}

///|
/// Parse a DBOS replay agenda JSON record for native CLI execution.
pub fn parse_dbos_entry_json(
  raw_json : String,
  raw_receipt_bytes : Bytes?,
) -> Result[DbosAgendaEntry, String] {
  let parsed = @json.parse(raw_json) catch {
    err => return Err("invalid DBOS entry JSON: " + err.to_string())
  }
  let obj = match parsed {
    Object(m) => m
    _ => return Err("DBOS entry JSON root must be an object")
  }
  let req_str = fn(k : String) -> Result[String, String] {
    match obj.get(k) {
      Some(String(s)) => Ok(s)
      _ => Err("missing string field: " + k)
    }
  }
  let workflow_id = match req_str("workflow_id") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let cell_id = match obj.get("cell_id") {
    Some(String(s)) => s
    _ => ""
  }
  let row = match req_str("row") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let method_name = match req_str("method_name") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let backend = match req_str("backend") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let tree_oid = match req_str("tree_oid") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let toolchain_digest = match req_str("toolchain_digest") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let evidence_receipt_sha256 = match req_str("evidence_receipt_sha256") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let verdict_s = match req_str("observed_result") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let observed_result = match @ev.parse_evidence_verdict_v2(verdict_s) {
    Ok(v) => v
    Err(e) => return Err("invalid observed_result: " + @debug.to_string(e))
  }
  let level_s = match req_str("observed_level") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let observed_level = match @ev.EvidenceLevel::parse(level_s) {
    Ok(l) => l
    Err(e) => return Err("invalid observed_level: " + @debug.to_string(e))
  }
  let replay_log_text = match req_str("replay_log") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let replay_log_bytes = @utf8.encode(replay_log_text)
  let replay_log_sha256 = match req_str("replay_log_sha256") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let exit_code = match obj.get("exit_code") {
    Some(Number(n, ..)) => n.to_int()
    _ => 0
  }
  Ok({
    workflow_id,
    cell_id,
    row,
    method_name,
    backend,
    tree_oid,
    toolchain_digest,
    evidence_receipt_sha256,
    raw_receipt_bytes,
    observed_result,
    observed_level,
    replay_log_bytes,
    replay_log_sha256,
    exit_code,
  })
}
