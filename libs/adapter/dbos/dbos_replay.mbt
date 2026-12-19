///|
/// In-tree DBOS `ReplayVerifier`, `CellRunner`, and `ArtifactStore` adapter residing
/// under `libs/adapter/dbos/` strictly outside the Silverfire core libraries
/// (`Q06-08`, `Q06-09`).
///
/// Implements the Silverfire core interfaces:
///   - `@rt.CellRunner` (`hoskinson/agentic_runtime`, real process execution)
///   - `@rt.ArtifactStore` (`hoskinson/agentic_runtime`, SHA-256 content-addressed store)
///   - `@ev.ReplayVerifier` (`hoskinson/agentic_evidence`, gate Receipt issuance)
///   - `@coord.ReplayVerifier` (`hoskinson/selune_coordinator`, cell closure)
///   - `@rt.ReplayVerifier` (`hoskinson/agentic_runtime`, runtime claim replay)
///
/// Soundness invariants (`W2-06`):
///   1. Never reports `Matched` without verified raw `ReceiptV2` bytes present in
///      the entry AND content-verified in the `ArtifactStore`.
///   2. Never reports `Matched` from a caller-supplied literal log + self-computed
///      hash alone: requires EITHER an opaque `DbosCompletedRun` produced by
///      `DbosCellRunner` OR an actual live replay execution via the configured
///      `@rt.ProcessService`.
///   3. Actively binds workflow_id, cell_id, command, subject, raw receipt bytes &
///      SHA-256, row, method_name, backend, tree_oid, toolchain_digest, exit_code
///      (both receipt provenance and verdict consistency), and observations.

///|
#derive(Eq, Debug)
pub(all) struct DbosAgendaEntry {
  workflow_id : String
  cell_id : String
  row : String
  subject : String
  command : Array[String]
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
  completed : Bool
}

///|
/// Content-addressed artifact store backing DBOS receipt and replay-log bytes.
pub struct DbosArtifactStore {
  priv blobs : Map[String, Bytes]
}

///|
pub fn DbosArtifactStore::new() -> DbosArtifactStore {
  { blobs: Map([]) }
}

///|
/// Inject corrupted bytes under a mismatched digest (for negative tamper tests).
pub fn DbosArtifactStore::put_corrupt_for_test(
  self : DbosArtifactStore,
  sha256 : String,
  bytes : Bytes,
) -> Unit {
  self.blobs[sha256] = bytes
}

///|
pub impl @rt.ArtifactStore for DbosArtifactStore with put_artifact(self, data) {
  if data.length() == 0 {
    return Err("artifact bytes must be non-empty")
  }
  let sha = @ev.sha256_bytes_hex(data)
  self.blobs[sha] = data
  Ok(sha)
}

///|
pub impl @rt.ArtifactStore for DbosArtifactStore with get_artifact(self, sha) {
  let bytes = match self.blobs.get(sha) {
    Some(b) => b
    None => return Err("artifact not found in DBOS ArtifactStore: " + sha)
  }
  if bytes.length() == 0 {
    return Err("stored artifact bytes are empty for " + sha)
  }
  let actual = @ev.sha256_bytes_hex(bytes)
  if actual != sha {
    return Err(
      "artifact digest mismatch in DBOS ArtifactStore: expected=" +
      sha +
      " actual=" +
      actual,
    )
  }
  Ok(bytes)
}

///|
pub impl @rt.ArtifactStore for DbosArtifactStore with has_artifact(self, sha) {
  self.blobs.contains(sha)
}

///|
/// Deterministic structured execution log format captured from a real runner execution.
pub fn format_cell_run_log(
  workflow_id : String,
  cell_id : String,
  subject : String,
  command : Array[String],
  exit_code : Int,
  stdout : String,
  stderr : String,
) -> Bytes {
  let sb = StringBuilder()
  sb.write_string("workflow_id=")
  sb.write_string(workflow_id)
  sb.write_string("\ncell_id=")
  sb.write_string(cell_id)
  sb.write_string("\nsubject=")
  sb.write_string(subject)
  sb.write_string("\ncommand=")
  for i = 0; i < command.length(); i = i + 1 {
    if i > 0 {
      sb.write_string("\u001f")
    }
    sb.write_string(command[i])
  }
  sb.write_string("\nexit_code=")
  sb.write_string(exit_code.to_string())
  sb.write_string("\nstdout_len=")
  sb.write_string(@utf8.encode(stdout).length().to_string())
  sb.write_string("\nstdout:\n")
  sb.write_string(stdout)
  sb.write_string("\nstderr_len=")
  sb.write_string(@utf8.encode(stderr).length().to_string())
  sb.write_string("\nstderr:\n")
  sb.write_string(stderr)
  sb.write_string("\n")
  @utf8.encode(sb.to_string())
}

///|
/// Opaque proof token of a completed execution produced exclusively by `DbosCellRunner`.
/// Cannot be forged from caller-supplied literal log bytes outside the runner.
pub struct DbosCompletedRun {
  priv record : @rt.CellRunRecord
  priv log_artifact_sha256 : String
}

///|
pub fn DbosCompletedRun::record(self : DbosCompletedRun) -> @rt.CellRunRecord {
  self.record
}

///|
pub fn DbosCompletedRun::log_artifact_sha256(self : DbosCompletedRun) -> String {
  self.log_artifact_sha256
}

///|
/// DBOS implementation of `@rt.CellRunner`, backed by a `@rt.ProcessService`.
pub struct DbosCellRunner {
  priv process_service : @rt.ProcessService
}

///|
pub fn DbosCellRunner::new(
  process_service~ : @rt.ProcessService,
) -> DbosCellRunner {
  { process_service, }
}

///|
pub impl @rt.CellRunner for DbosCellRunner with run_cell(self, spec) {
  if spec.workflow_id == "" ||
    spec.cell_id == "" ||
    spec.subject == "" ||
    spec.command.length() == 0 ||
    spec.command[0] == "" {
    return Err(
      "CellRunSpec requires non-empty workflow_id, cell_id, subject, and command",
    )
  }
  let args : Array[String] = []
  for i = 1; i < spec.command.length(); i = i + 1 {
    args.push(spec.command[i])
  }
  let req : @rt.ProcessRequest = {
    program: spec.command[0],
    args,
    cwd: spec.cwd,
    env: spec.env,
    timeout_ms: if spec.timeout_ms <= 0L { 60000L } else { spec.timeout_ms },
  }
  match (self.process_service.exec)(req) {
    @rt.Outcome::Success(out) => {
      let log_bytes = format_cell_run_log(
        spec.workflow_id,
        spec.cell_id,
        spec.subject,
        spec.command,
        out.exit_code,
        out.stdout,
        out.stderr,
      )
      let log_sha256 = @ev.sha256_bytes_hex(log_bytes)
      Ok({
        workflow_id: spec.workflow_id,
        cell_id: spec.cell_id,
        subject: spec.subject,
        command: spec.command,
        exit_code: out.exit_code,
        stdout: out.stdout,
        stderr: out.stderr,
        log_bytes,
        log_sha256,
        completed: true,
      })
    }
    @rt.Outcome::Failure(err) | @rt.Outcome::FailureWithCleanup(err, _) =>
      Err("DBOS cell execution failed: " + err.message)
    @rt.Outcome::Interrupted(r) | @rt.Outcome::InterruptedWithCleanup(r, _) =>
      Err("DBOS cell execution interrupted: " + @debug.to_string(r))
    @rt.Outcome::Defect(d) =>
      Err("DBOS cell execution defect: " + d.message)
  }
}

///|
/// Execute a cell spec through this runner and persist the resulting execution log
/// in `store`, minting an unforgeable `DbosCompletedRun`.
pub fn DbosCellRunner::execute_completed(
  self : DbosCellRunner,
  spec : @rt.CellRunSpec,
  store : DbosArtifactStore,
) -> Result[DbosCompletedRun, String] {
  let rec = match @rt.CellRunner::run_cell(self, spec) {
    Ok(r) => r
    Err(e) => return Err(e)
  }
  if !rec.completed {
    return Err("DBOS cell run did not complete")
  }
  let sha = match @rt.ArtifactStore::put_artifact(store, rec.log_bytes) {
    Ok(s) => s
    Err(e) => return Err("failed to persist replay log artifact: " + e)
  }
  if sha != rec.log_sha256 {
    return Err("persisted replay log digest mismatch")
  }
  Ok({ record: rec, log_artifact_sha256: sha })
}

///|
pub struct DbosReplayAdapter {
  priv agenda_id : String
  priv by_receipt_sha : Map[String, DbosAgendaEntry]
  priv by_cell_id : Map[String, DbosAgendaEntry]
  priv artifact_store : DbosArtifactStore
  priv runner : DbosCellRunner?
  priv default_cwd : String?
  priv verified_completed_runs : Map[String, @rt.CellRunRecord]
}

///|
pub fn DbosReplayAdapter::new(agenda_id~ : String) -> DbosReplayAdapter {
  {
    agenda_id,
    by_receipt_sha: Map([]),
    by_cell_id: Map([]),
    artifact_store: DbosArtifactStore::new(),
    runner: None,
    default_cwd: None,
    verified_completed_runs: Map([]),
  }
}

///|
/// Construct an adapter wired to a live `@rt.ProcessService` so `CellRunner` runs
/// and live `ReplayVerifier` replays execute real commands.
pub fn DbosReplayAdapter::with_process_service(
  agenda_id~ : String,
  process_service~ : @rt.ProcessService,
  cwd? : String? = None,
) -> DbosReplayAdapter {
  {
    agenda_id,
    by_receipt_sha: Map([]),
    by_cell_id: Map([]),
    artifact_store: DbosArtifactStore::new(),
    runner: Some(DbosCellRunner::new(process_service~)),
    default_cwd: cwd,
    verified_completed_runs: Map([]),
  }
}

///|
pub fn DbosReplayAdapter::agenda_id(self : DbosReplayAdapter) -> String {
  self.agenda_id
}

///|
pub fn DbosReplayAdapter::artifact_store(
  self : DbosReplayAdapter,
) -> DbosArtifactStore {
  self.artifact_store
}

///|
pub impl @rt.ArtifactStore for DbosReplayAdapter with put_artifact(self, data) {
  @rt.ArtifactStore::put_artifact(self.artifact_store, data)
}

///|
pub impl @rt.ArtifactStore for DbosReplayAdapter with get_artifact(self, sha) {
  @rt.ArtifactStore::get_artifact(self.artifact_store, sha)
}

///|
pub impl @rt.ArtifactStore for DbosReplayAdapter with has_artifact(self, sha) {
  @rt.ArtifactStore::has_artifact(self.artifact_store, sha)
}

///|
pub impl @rt.CellRunner for DbosReplayAdapter with run_cell(self, spec) {
  match self.runner {
    Some(r) => @rt.CellRunner::run_cell(r, spec)
    None => Err("DBOS adapter has no ProcessService/CellRunner configured")
  }
}

///|
fn commands_equal(a : Array[String], b : Array[String]) -> Bool {
  if a.length() != b.length() {
    return false
  }
  for i = 0; i < a.length(); i = i + 1 {
    if a[i] != b[i] {
      return false
    }
  }
  true
}

///|
fn format_command(cmd : Array[String]) -> String {
  let sb = StringBuilder()
  sb.write_char('[')
  for i = 0; i < cmd.length(); i = i + 1 {
    if i > 0 {
      sb.write_string(", ")
    }
    sb.write_string(cmd[i])
  }
  sb.write_char(']')
  sb.to_string()
}

///|
fn exit_code_consistent_with_verdict(
  exit_code : Int,
  verdict : @ev.EvidenceStatus,
) -> Bool {
  if verdict.is_positive() {
    exit_code == 0
  } else {
    exit_code != 0
  }
}

///|
priv enum EntryVerifyFailure {
  Unavailable(String)
  Diverged(field~ : String, expected~ : String, actual~ : String)
}

///|
priv struct VerifiedReplayData {
  replay_log_bytes : Bytes
  replay_log_sha256 : String
}

///|
fn validate_entry_and_receipt(
  entry : DbosAgendaEntry,
) -> Result[(@ev.ReceiptV2, Bytes, String), EntryVerifyFailure] {
  if entry.workflow_id == "" {
    return Err(
      EntryVerifyFailure::Unavailable("DBOS entry missing workflow_id"),
    )
  }
  if entry.cell_id == "" {
    return Err(EntryVerifyFailure::Unavailable("DBOS entry missing cell_id"))
  }
  if entry.row == "" ||
    entry.subject == "" ||
    entry.method_name == "" ||
    entry.backend == "" ||
    entry.tree_oid == "" ||
    entry.toolchain_digest == "" ||
    entry.evidence_receipt_sha256 == "" {
    return Err(
      EntryVerifyFailure::Unavailable(
        "DBOS entry missing required identity field (row/subject/method_name/backend/tree_oid/toolchain_digest/evidence_receipt_sha256)",
      ),
    )
  }
  if entry.command.length() == 0 || entry.command[0] == "" {
    return Err(
      EntryVerifyFailure::Unavailable("DBOS entry missing non-empty command"),
    )
  }
  if !entry.completed {
    return Err(
      EntryVerifyFailure::Unavailable(
        "DBOS run for workflow '" + entry.workflow_id + "' is not completed",
      ),
    )
  }
  if entry.replay_log_bytes.length() == 0 {
    return Err(EntryVerifyFailure::Unavailable("empty replay_log_bytes"))
  }
  let actual_log_sha = @ev.sha256_bytes_hex(entry.replay_log_bytes)
  if actual_log_sha != entry.replay_log_sha256 {
    return Err(
      EntryVerifyFailure::Diverged(
        field="replay_log_bytes",
        expected=entry.replay_log_sha256,
        actual=actual_log_sha,
      ),
    )
  }
  let raw = match entry.raw_receipt_bytes {
    None =>
      return Err(
        EntryVerifyFailure::Unavailable(
          "missing raw_receipt_bytes: DBOS replay requires verified ReceiptV2 bytes",
        ),
      )
    Some(b) =>
      if b.length() == 0 {
        return Err(
          EntryVerifyFailure::Unavailable("empty raw_receipt_bytes"),
        )
      } else {
        b
      }
  }
  let rec = match @ev.parse_receipt_v2_bytes(raw) {
    Ok(r) => r
    Err(e) =>
      return Err(
        EntryVerifyFailure::Diverged(
          field="raw_receipt_bytes",
          expected="valid ReceiptV2 bytes",
          actual="decode failed: " + @debug.to_string(e),
        ),
      )
  }
  match rec.verify_self_digest() {
    Ok(_) => ()
    Err(e) =>
      return Err(
        EntryVerifyFailure::Diverged(
          field="raw_receipt_bytes",
          expected="valid ReceiptV2 self-digest",
          actual="self-digest failed: " + @debug.to_string(e),
        ),
      )
  }
  let raw_sha = @ev.sha256_bytes_hex(raw)
  if rec.receipt_sha256() != entry.evidence_receipt_sha256 &&
    raw_sha != entry.evidence_receipt_sha256 {
    return Err(
      EntryVerifyFailure::Diverged(
        field="evidence_receipt_sha256",
        expected=entry.evidence_receipt_sha256,
        actual=rec.receipt_sha256(),
      ),
    )
  }
  if rec.tree() != entry.tree_oid {
    return Err(
      EntryVerifyFailure::Diverged(
        field="tree",
        expected=entry.tree_oid,
        actual=rec.tree(),
      ),
    )
  }
  if rec.toolchain_digest() != entry.toolchain_digest {
    return Err(
      EntryVerifyFailure::Diverged(
        field="toolchain_digest",
        expected=entry.toolchain_digest,
        actual=rec.toolchain_digest(),
      ),
    )
  }
  if rec.row() != entry.row {
    return Err(
      EntryVerifyFailure::Diverged(
        field="row",
        expected=entry.row,
        actual=rec.row(),
      ),
    )
  }
  let subject_matches_receipt = entry.subject == rec.row() ||
    (match rec.reference_subject() {
      Some(rs) => entry.subject == rs.artifact_id
      None => false
    })
  if !subject_matches_receipt {
    return Err(
      EntryVerifyFailure::Diverged(
        field="subject",
        expected=rec.row(),
        actual=entry.subject,
      ),
    )
  }
  if rec.method_name() != entry.method_name {
    return Err(
      EntryVerifyFailure::Diverged(
        field="method_name",
        expected=entry.method_name,
        actual=rec.method_name(),
      ),
    )
  }
  if rec.backend() != entry.backend {
    return Err(
      EntryVerifyFailure::Diverged(
        field="backend",
        expected=entry.backend,
        actual=rec.backend(),
      ),
    )
  }
  if rec.result() != entry.observed_result {
    return Err(
      EntryVerifyFailure::Diverged(
        field="result",
        expected=entry.observed_result.as_str(),
        actual=rec.result().as_str(),
      ),
    )
  }
  if rec.evidence_level() != entry.observed_level {
    return Err(
      EntryVerifyFailure::Diverged(
        field="evidence_level",
        expected=entry.observed_level.as_str(),
        actual=rec.evidence_level().as_str(),
      ),
    )
  }
  let prov = rec.provenance()
  if !commands_equal(prov.command, entry.command) {
    return Err(
      EntryVerifyFailure::Diverged(
        field="command",
        expected=format_command(prov.command),
        actual=format_command(entry.command),
      ),
    )
  }
  if prov.exit_code != entry.exit_code {
    return Err(
      EntryVerifyFailure::Diverged(
        field="exit_code",
        expected=prov.exit_code.to_string(),
        actual=entry.exit_code.to_string(),
      ),
    )
  }
  if !exit_code_consistent_with_verdict(entry.exit_code, entry.observed_result) {
    return Err(
      EntryVerifyFailure::Diverged(
        field="exit_code",
        expected=if entry.observed_result.is_positive() {
          "0"
        } else {
          "non-zero"
        },
        actual=entry.exit_code.to_string(),
      ),
    )
  }
  Ok((rec, raw, actual_log_sha))
}

///|
/// Execute a cell command through this adapter's `CellRunner`, persist both
/// the raw receipt bytes and execution log bytes in `ArtifactStore`, bind all
/// receipt and execution fields, and record the verified completed run.
pub fn DbosReplayAdapter::execute_and_record(
  self : DbosReplayAdapter,
  spec : @rt.CellRunSpec,
  row~ : String,
  method_name~ : String,
  backend~ : String,
  tree_oid~ : String,
  toolchain_digest~ : String,
  raw_receipt_bytes~ : Bytes,
  observed_result~ : @ev.EvidenceStatus,
  observed_level~ : @ev.EvidenceLevel,
) -> Result[DbosAgendaEntry, String] {
  let runner = match self.runner {
    Some(r) => r
    None =>
      return Err(
        "execute_and_record requires DbosReplayAdapter::with_process_service",
      )
  }
  let completed_run = match
    runner.execute_completed(spec, self.artifact_store) {
    Ok(cr) => cr
    Err(e) => return Err(e)
  }
  self.record_completed_run(
    completed_run,
    row~,
    method_name~,
    backend~,
    tree_oid~,
    toolchain_digest~,
    raw_receipt_bytes~,
    observed_result~,
    observed_level~,
  )
}

///|
/// Record an independently obtained `DbosCompletedRun` (minted by `DbosCellRunner`)
/// together with its verified raw `ReceiptV2` bytes into this adapter and its `ArtifactStore`.
pub fn DbosReplayAdapter::record_completed_run(
  self : DbosReplayAdapter,
  completed_run : DbosCompletedRun,
  row~ : String,
  method_name~ : String,
  backend~ : String,
  tree_oid~ : String,
  toolchain_digest~ : String,
  raw_receipt_bytes~ : Bytes,
  observed_result~ : @ev.EvidenceStatus,
  observed_level~ : @ev.EvidenceLevel,
) -> Result[DbosAgendaEntry, String] {
  if raw_receipt_bytes.length() == 0 {
    return Err("raw_receipt_bytes must be non-empty")
  }
  let rec = match @ev.parse_receipt_v2_bytes(raw_receipt_bytes) {
    Ok(r) => r
    Err(e) =>
      return Err(
        "raw_receipt_bytes failed ReceiptV2 decode: " + @debug.to_string(e),
      )
  }
  let run_rec = completed_run.record
  let entry : DbosAgendaEntry = {
    workflow_id: run_rec.workflow_id,
    cell_id: run_rec.cell_id,
    row,
    subject: run_rec.subject,
    command: run_rec.command,
    method_name,
    backend,
    tree_oid,
    toolchain_digest,
    evidence_receipt_sha256: rec.receipt_sha256(),
    raw_receipt_bytes: Some(raw_receipt_bytes),
    observed_result,
    observed_level,
    replay_log_bytes: run_rec.log_bytes,
    replay_log_sha256: run_rec.log_sha256,
    exit_code: run_rec.exit_code,
    completed: run_rec.completed,
  }
  match validate_entry_and_receipt(entry) {
    Ok(_) => ()
    Err(EntryVerifyFailure::Unavailable(msg)) => return Err(msg)
    Err(EntryVerifyFailure::Diverged(field~, expected~, actual~)) =>
      return Err(
        "DBOS completed run diverged on " +
        field +
        ": expected=" +
        expected +
        " actual=" +
        actual,
      )
  }
  match @rt.ArtifactStore::put_artifact(self.artifact_store, raw_receipt_bytes) {
    Ok(_) => ()
    Err(e) => return Err("failed to persist receipt artifact: " + e)
  }
  match @rt.ArtifactStore::put_artifact(self.artifact_store, run_rec.log_bytes) {
    Ok(_) => ()
    Err(e) => return Err("failed to persist log artifact: " + e)
  }
  self.verified_completed_runs[entry.workflow_id] = run_rec
  self.by_receipt_sha[rec.receipt_sha256()] = entry
  let raw_sha = @ev.sha256_bytes_hex(raw_receipt_bytes)
  if raw_sha != rec.receipt_sha256() {
    self.by_receipt_sha[raw_sha] = entry
  }
  self.by_cell_id[entry.cell_id] = entry
  Ok(entry)
}

///|
/// Register a parsed DBOS agenda entry (for example from JSON in CLI replay mode).
/// Validates full receipt and identity consistency upfront and persists raw artifacts,
/// but does NOT mark the workflow as runner-executed; verifying this entry requires
/// a live replay execution via `DbosReplayAdapter::with_process_service`.
pub fn DbosReplayAdapter::record_entry(
  self : DbosReplayAdapter,
  entry : DbosAgendaEntry,
) -> Result[Unit, String] {
  let (rec, raw, _) = match validate_entry_and_receipt(entry) {
    Ok(v) => v
    Err(EntryVerifyFailure::Unavailable(msg)) => return Err(msg)
    Err(EntryVerifyFailure::Diverged(field~, expected~, actual~)) =>
      return Err(
        "DBOS entry diverged on " +
        field +
        ": expected=" +
        expected +
        " actual=" +
        actual,
      )
  }
  match @rt.ArtifactStore::put_artifact(self.artifact_store, raw) {
    Ok(_) => ()
    Err(e) => return Err("failed to store receipt artifact: " + e)
  }
  match
    @rt.ArtifactStore::put_artifact(self.artifact_store, entry.replay_log_bytes) {
    Ok(_) => ()
    Err(e) => return Err("failed to store replay log artifact: " + e)
  }
  self.by_receipt_sha[entry.evidence_receipt_sha256] = entry
  if rec.receipt_sha256() != entry.evidence_receipt_sha256 {
    self.by_receipt_sha[rec.receipt_sha256()] = entry
  }
  let raw_sha = @ev.sha256_bytes_hex(raw)
  if raw_sha != entry.evidence_receipt_sha256 {
    self.by_receipt_sha[raw_sha] = entry
  }
  self.by_cell_id[entry.cell_id] = entry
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
fn DbosReplayAdapter::verify_entry_and_execute_or_bind_run(
  self : DbosReplayAdapter,
  entry : DbosAgendaEntry,
) -> Result[VerifiedReplayData, EntryVerifyFailure] {
  let (rec, raw, verified_entry_log_sha) = match
    validate_entry_and_receipt(entry) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  // Verify exact raw receipt bytes in ArtifactStore (fail closed if missing or tampered)
  let raw_sha = @ev.sha256_bytes_hex(raw)
  let stored_raw = match
    @rt.ArtifactStore::get_artifact(self.artifact_store, raw_sha) {
    Ok(b) => b
    Err(msg) =>
      return Err(
        EntryVerifyFailure::Unavailable(
          "raw receipt bytes absent or corrupt in ArtifactStore: " + msg,
        ),
      )
  }
  if stored_raw != raw {
    return Err(
      EntryVerifyFailure::Diverged(
        field="raw_receipt_bytes",
        expected=raw_sha,
        actual=@ev.sha256_bytes_hex(stored_raw),
      ),
    )
  }

  // Require EITHER live replay execution via configured ProcessService OR an
  // independently obtained completed DBOS run minted by DbosCellRunner.
  match self.runner {
    Some(runner) => {
      let replay_spec : @rt.CellRunSpec = {
        workflow_id: entry.workflow_id,
        cell_id: entry.cell_id,
        subject: entry.subject,
        command: entry.command,
        cwd: self.default_cwd,
        env: Map([]),
        timeout_ms: 60000L,
      }
      let live_run = match @rt.CellRunner::run_cell(runner, replay_spec) {
        Ok(r) => r
        Err(msg) =>
          return Err(
            EntryVerifyFailure::Unavailable(
              "live DBOS replay execution unavailable: " + msg,
            ),
          )
      }
      if !live_run.completed {
        return Err(
          EntryVerifyFailure::Unavailable(
            "live DBOS replay execution did not complete",
          ),
        )
      }
      if live_run.exit_code != entry.exit_code {
        return Err(
          EntryVerifyFailure::Diverged(
            field="exit_code",
            expected=entry.exit_code.to_string(),
            actual=live_run.exit_code.to_string(),
          ),
        )
      }
      if live_run.exit_code != rec.provenance().exit_code {
        return Err(
          EntryVerifyFailure::Diverged(
            field="exit_code",
            expected=rec.provenance().exit_code.to_string(),
            actual=live_run.exit_code.to_string(),
          ),
        )
      }
      if !exit_code_consistent_with_verdict(
          live_run.exit_code,
          entry.observed_result,
        ) {
        return Err(
          EntryVerifyFailure::Diverged(
            field="exit_code",
            expected=if entry.observed_result.is_positive() {
              "0"
            } else {
              "non-zero"
            },
            actual=live_run.exit_code.to_string(),
          ),
        )
      }
      // Compare live observations against recorded entry log bytes
      // (accepts exact structured run log OR exact raw stdout match)
      let live_stdout_bytes = @utf8.encode(live_run.stdout)
      if live_run.log_bytes != entry.replay_log_bytes &&
        live_stdout_bytes != entry.replay_log_bytes {
        return Err(
          EntryVerifyFailure::Diverged(
            field="observations",
            expected=verified_entry_log_sha,
            actual=live_run.log_sha256,
          ),
        )
      }
      // If a completed run was also recorded, cross-check every recorded field
      match self.verified_completed_runs.get(entry.workflow_id) {
        Some(prev) => {
          if prev.cell_id != entry.cell_id ||
            prev.subject != entry.subject ||
            !commands_equal(prev.command, entry.command) ||
            prev.exit_code != live_run.exit_code ||
            prev.log_sha256 != live_run.log_sha256 {
            return Err(
              EntryVerifyFailure::Diverged(
                field="observations",
                expected=prev.log_sha256,
                actual=live_run.log_sha256,
              ),
            )
          }
        }
        None => ()
      }
      let _ = @rt.ArtifactStore::put_artifact(
        self.artifact_store,
        live_run.log_bytes,
      )
      Ok({
        replay_log_bytes: live_run.log_bytes,
        replay_log_sha256: live_run.log_sha256,
      })
    }
    None => {
      let run_rec = match self.verified_completed_runs.get(entry.workflow_id) {
        Some(r) => r
        None =>
          return Err(
            EntryVerifyFailure::Unavailable(
              "unverified caller-supplied entry for workflow '" +
              entry.workflow_id +
              "': no completed DBOS runner execution or live replay executor",
            ),
          )
      }
      if !run_rec.completed {
        return Err(
          EntryVerifyFailure::Unavailable("recorded DBOS run is not completed"),
        )
      }
      if run_rec.workflow_id != entry.workflow_id {
        return Err(
          EntryVerifyFailure::Diverged(
            field="workflow_id",
            expected=entry.workflow_id,
            actual=run_rec.workflow_id,
          ),
        )
      }
      if run_rec.cell_id != entry.cell_id {
        return Err(
          EntryVerifyFailure::Diverged(
            field="cell_id",
            expected=entry.cell_id,
            actual=run_rec.cell_id,
          ),
        )
      }
      if run_rec.subject != entry.subject {
        return Err(
          EntryVerifyFailure::Diverged(
            field="subject",
            expected=entry.subject,
            actual=run_rec.subject,
          ),
        )
      }
      if !commands_equal(run_rec.command, entry.command) {
        return Err(
          EntryVerifyFailure::Diverged(
            field="command",
            expected=format_command(entry.command),
            actual=format_command(run_rec.command),
          ),
        )
      }
      if run_rec.exit_code != entry.exit_code {
        return Err(
          EntryVerifyFailure::Diverged(
            field="exit_code",
            expected=entry.exit_code.to_string(),
            actual=run_rec.exit_code.to_string(),
          ),
        )
      }
      if run_rec.log_bytes != entry.replay_log_bytes ||
        run_rec.log_sha256 != verified_entry_log_sha {
        return Err(
          EntryVerifyFailure::Diverged(
            field="observations",
            expected=verified_entry_log_sha,
            actual=run_rec.log_sha256,
          ),
        )
      }
      let stored_log = match
        @rt.ArtifactStore::get_artifact(self.artifact_store, run_rec.log_sha256) {
        Ok(b) => b
        Err(msg) =>
          return Err(
            EntryVerifyFailure::Unavailable(
              "completed run log absent or corrupt in ArtifactStore: " + msg,
            ),
          )
      }
      if stored_log != run_rec.log_bytes {
        return Err(
          EntryVerifyFailure::Diverged(
            field="observations",
            expected=run_rec.log_sha256,
            actual=@ev.sha256_bytes_hex(stored_log),
          ),
        )
      }
      Ok({
        replay_log_bytes: stored_log,
        replay_log_sha256: run_rec.log_sha256,
      })
    }
  }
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
  let verified = match self.verify_entry_and_execute_or_bind_run(entry) {
    Ok(v) => v
    Err(EntryVerifyFailure::Unavailable(msg)) =>
      return Err(
        @ev.ReceiptError::ReplayMismatch(
          field="replay_execution",
          expected="completed DBOS run or live replay",
          actual=msg,
        ),
      )
    Err(EntryVerifyFailure::Diverged(field~, expected~, actual~)) =>
      return Err(@ev.ReceiptError::ReplayMismatch(field~, expected~, actual~))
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
    replay_log_bytes: verified.replay_log_bytes,
    replay_log_sha256: verified.replay_log_sha256,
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
  if entry.cell_id != cell_id {
    return @coord.ReplayOutcome::Diverged(
      reason="cell_id mismatch: expected=" +
      cell_id +
      " actual=" +
      entry.cell_id,
    )
  }
  let verified = match self.verify_entry_and_execute_or_bind_run(entry) {
    Ok(v) => v
    Err(EntryVerifyFailure::Unavailable(_)) =>
      return @coord.ReplayOutcome::NotReplayed
    Err(EntryVerifyFailure::Diverged(field~, expected~, actual~)) =>
      return @coord.ReplayOutcome::Diverged(
        reason=field + " mismatch: expected=" + expected + " actual=" + actual,
      )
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
  if entry.exit_code != 0 {
    return @coord.ReplayOutcome::Diverged(
      reason="non-zero DBOS replay exit_code: " + entry.exit_code.to_string(),
    )
  }
  @coord.ReplayOutcome::Matched(replay_log_sha256=verified.replay_log_sha256)
}

///|
/// Q06-09: Implementation of Silverfire core `@rt.ReplayVerifier` for runtime claim verification.
pub impl @rt.ReplayVerifier for DbosReplayAdapter with verify_replay_claim(
  self,
  claim,
) {
  if claim.subject == "" ||
    claim.command.length() == 0 ||
    claim.command[0] == "" {
    return @rt.ReplayCheckOutcome::ReplayUnavailable(
      reason="replay claim missing required subject or command",
    )
  }
  let entry = match self.by_receipt_sha.get(claim.evidence_receipt_sha256) {
    Some(e) => e
    None =>
      return @rt.ReplayCheckOutcome::ReplayUnavailable(
        reason="no DBOS replay entry for receipt " +
        claim.evidence_receipt_sha256,
      )
  }
  // Check subject & command before replay so mismatched commands never execute
  if entry.subject != claim.subject {
    return @rt.ReplayCheckOutcome::ReplayDiverged(
      field="subject",
      expected=claim.subject,
      actual=entry.subject,
      replay_log_sha256=entry.replay_log_sha256,
    )
  }
  if !commands_equal(entry.command, claim.command) {
    return @rt.ReplayCheckOutcome::ReplayDiverged(
      field="command",
      expected=format_command(claim.command),
      actual=format_command(entry.command),
      replay_log_sha256=entry.replay_log_sha256,
    )
  }
  let verified = match self.verify_entry_and_execute_or_bind_run(entry) {
    Ok(v) => v
    Err(EntryVerifyFailure::Unavailable(reason)) =>
      return @rt.ReplayCheckOutcome::ReplayUnavailable(reason~)
    Err(EntryVerifyFailure::Diverged(field~, expected~, actual~)) =>
      return @rt.ReplayCheckOutcome::ReplayDiverged(
        field~,
        expected~,
        actual~,
        replay_log_sha256=entry.replay_log_sha256,
      )
  }
  if entry.tree_oid != claim.tree_oid {
    return @rt.ReplayCheckOutcome::ReplayDiverged(
      field="tree_oid",
      expected=claim.tree_oid,
      actual=entry.tree_oid,
      replay_log_sha256=verified.replay_log_sha256,
    )
  }
  if entry.toolchain_digest != claim.toolchain_digest {
    return @rt.ReplayCheckOutcome::ReplayDiverged(
      field="toolchain_digest",
      expected=claim.toolchain_digest,
      actual=entry.toolchain_digest,
      replay_log_sha256=verified.replay_log_sha256,
    )
  }
  let rt_status = ev_to_rt_status(entry.observed_result)
  if rt_status != claim.expected_result {
    return @rt.ReplayCheckOutcome::ReplayDiverged(
      field="result",
      expected=claim.expected_result.as_wire_string(),
      actual=rt_status.as_wire_string(),
      replay_log_sha256=verified.replay_log_sha256,
    )
  }
  if entry.observed_level.as_str() != claim.expected_level {
    return @rt.ReplayCheckOutcome::ReplayDiverged(
      field="evidence_level",
      expected=claim.expected_level,
      actual=entry.observed_level.as_str(),
      replay_log_sha256=verified.replay_log_sha256,
    )
  }
  @rt.ReplayCheckOutcome::ReplayMatched(
    tree_oid=entry.tree_oid,
    toolchain_digest=entry.toolchain_digest,
    result=rt_status,
    evidence_level=entry.observed_level.as_str(),
    replay_log_bytes=verified.replay_log_bytes,
    replay_log_sha256=verified.replay_log_sha256,
  )
}

///|
/// Parse a DBOS replay agenda JSON record for native CLI execution.
/// Requires non-empty raw `ReceiptV2` bytes, explicit `command`, `subject`, `cell_id`,
/// `exit_code`, and `completed` fields (no silent defaults).
pub fn parse_dbos_entry_json(
  raw_json : String,
  raw_receipt_bytes : Bytes?,
) -> Result[DbosAgendaEntry, String] {
  match raw_receipt_bytes {
    None =>
      return Err("parse_dbos_entry_json requires raw_receipt_bytes (--receipt)")
    Some(b) =>
      if b.length() == 0 {
        return Err("parse_dbos_entry_json requires non-empty raw_receipt_bytes")
      }
  }
  let parsed = @json.parse(raw_json) catch {
    err => return Err("invalid DBOS entry JSON: " + err.to_string())
  }
  let obj = match parsed {
    Object(m) => m
    _ => return Err("DBOS entry JSON root must be an object")
  }
  let req_str = fn(k : String) -> Result[String, String] {
    match obj.get(k) {
      Some(String(s)) =>
        if s == "" {
          Err("empty string field: " + k)
        } else {
          Ok(s)
        }
      _ => Err("missing string field: " + k)
    }
  }
  let workflow_id = match req_str("workflow_id") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let cell_id = match req_str("cell_id") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let row = match req_str("row") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let subject = match req_str("subject") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let command : Array[String] = match obj.get("command") {
    Some(Array(items)) => {
      if items.length() == 0 {
        return Err("command array must be non-empty")
      }
      let out : Array[String] = []
      for item in items {
        match item {
          String(s) => out.push(s)
          _ => return Err("command array elements must be strings")
        }
      }
      if out[0] == "" {
        return Err("command[0] must be non-empty")
      }
      out
    }
    _ => return Err("missing non-empty array field: command")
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
    _ => return Err("missing integer field: exit_code")
  }
  let completed = match obj.get("completed") {
    Some(True) => true
    Some(False) => false
    _ => return Err("missing boolean field: completed")
  }
  Ok({
    workflow_id,
    cell_id,
    row,
    subject,
    command,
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
    completed,
  })
}
