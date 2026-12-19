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
/// Commits run-time captured `execution_tree_oid`, `execution_toolchain_digest`,
/// `execution_command`, and `execution_receipt_sha256` directly into the hashed log bytes (`W2-06`).
pub fn format_cell_run_log(
  workflow_id : String,
  cell_id : String,
  subject : String,
  command : Array[String],
  execution_tree_oid : String,
  execution_toolchain_digest : String,
  execution_receipt_sha256 : String,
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
  sb.write_string("\nexecution_tree_oid=")
  sb.write_string(execution_tree_oid)
  sb.write_string("\nexecution_toolchain_digest=")
  sb.write_string(execution_toolchain_digest)
  sb.write_string("\nexecution_receipt_sha256=")
  sb.write_string(execution_receipt_sha256)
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
/// Typed replay error returned by DBOS replay import and verification (`W2-06`).
#derive(Eq, Debug)
pub(all) enum DbosReplayError {
  Unavailable(String)
  Diverged(
    kind~ : @rt.ReplayDivergenceKind,
    expected~ : String,
    actual~ : String
  )
}

///|
pub fn DbosReplayError::code(self : DbosReplayError) -> String {
  match self {
    Unavailable(_) => "replay-unavailable"
    Diverged(kind~, ..) => kind.code()
  }
}

///|
pub fn DbosReplayError::message(self : DbosReplayError) -> String {
  match self {
    Unavailable(msg) => "replay-unavailable: " + msg
    Diverged(kind~, expected~, actual~) =>
      kind.code() + ": expected=" + expected + " actual=" + actual
  }
}

///|
fn trim_ascii_ws(s : String) -> String {
  let mut start = 0
  let mut end = s.length()
  while start < end {
    let c = s.code_unit_at(start).to_int()
    if c == 32 || c == 9 || c == 10 || c == 13 {
      start = start + 1
    } else {
      break
    }
  }
  while end > start {
    let c = s.code_unit_at(end - 1).to_int()
    if c == 32 || c == 9 || c == 10 || c == 13 {
      end = end - 1
    } else {
      break
    }
  }
  s[start:end].to_owned()
}

///|
fn toolchain_digests_match(a : String, b : String) -> Bool {
  match
    (@rt.normalize_replay_sha256_hex(a), @rt.normalize_replay_sha256_hex(b)) {
    (Some(na), Some(nb)) => na == nb
    _ => false
  }
}

///|
fn capture_live_execution_identity(
  process_service : @rt.ProcessService,
  cwd : String?,
) -> Result[(String, String), String] {
  let tree_out = match
    (process_service.exec)({
      program: "git",
      args: ["rev-parse", "HEAD^{tree}"],
      cwd,
      env: Map([]),
      timeout_ms: 10000L,
    }) {
    @rt.Outcome::Success(o) => o
    @rt.Outcome::Failure(err) | @rt.Outcome::FailureWithCleanup(err, _) =>
      return Err(
        "failed to capture live execution_tree_oid via git rev-parse HEAD^{tree}: " +
        err.message,
      )
    @rt.Outcome::Interrupted(r) | @rt.Outcome::InterruptedWithCleanup(r, _) =>
      return Err(
        "interrupted capturing live execution_tree_oid: " + @debug.to_string(r),
      )
    @rt.Outcome::Defect(d) =>
      return Err("defect capturing live execution_tree_oid: " + d.message)
  }
  if tree_out.exit_code != 0 {
    return Err(
      "git rev-parse HEAD^{tree} exited " +
      tree_out.exit_code.to_string() +
      ": " +
      trim_ascii_ws(tree_out.stderr),
    )
  }
  let execution_tree_oid = trim_ascii_ws(tree_out.stdout)
  if !@ev.is_valid_tree_sha(execution_tree_oid) {
    return Err(
      "git rev-parse HEAD^{tree} returned invalid tree OID: '" +
      execution_tree_oid +
      "'",
    )
  }
  let top_out = match
    (process_service.exec)({
      program: "git",
      args: ["rev-parse", "--show-toplevel"],
      cwd,
      env: Map([]),
      timeout_ms: 10000L,
    }) {
    @rt.Outcome::Success(o) => o
    @rt.Outcome::Failure(err) | @rt.Outcome::FailureWithCleanup(err, _) =>
      return Err(
        "failed to resolve repo root for toolchain.lock: " + err.message,
      )
    @rt.Outcome::Interrupted(r) | @rt.Outcome::InterruptedWithCleanup(r, _) =>
      return Err(
        "interrupted resolving repo root for toolchain.lock: " +
        @debug.to_string(r),
      )
    @rt.Outcome::Defect(d) =>
      return Err("defect resolving repo root for toolchain.lock: " + d.message)
  }
  if top_out.exit_code != 0 {
    return Err(
      "git rev-parse --show-toplevel exited " +
      top_out.exit_code.to_string() +
      ": " +
      trim_ascii_ws(top_out.stderr),
    )
  }
  let repo_root = trim_ascii_ws(top_out.stdout)
  if repo_root == "" {
    return Err("git rev-parse --show-toplevel returned empty path")
  }
  let lock_path = if repo_root.has_suffix("/") {
    repo_root + "toolchain.lock"
  } else {
    repo_root + "/toolchain.lock"
  }
  let lock_out = match
    (process_service.exec)({
      program: "cat",
      args: [lock_path],
      cwd,
      env: Map([]),
      timeout_ms: 10000L,
    }) {
    @rt.Outcome::Success(o) => o
    @rt.Outcome::Failure(err) | @rt.Outcome::FailureWithCleanup(err, _) =>
      return Err(
        "failed to read live toolchain.lock at '" + lock_path + "': " + err.message,
      )
    @rt.Outcome::Interrupted(r) | @rt.Outcome::InterruptedWithCleanup(r, _) =>
      return Err(
        "interrupted reading live toolchain.lock: " + @debug.to_string(r),
      )
    @rt.Outcome::Defect(d) =>
      return Err("defect reading live toolchain.lock: " + d.message)
  }
  if lock_out.exit_code != 0 {
    return Err(
      "failed to read live toolchain.lock at '" +
      lock_path +
      "' (exit " +
      lock_out.exit_code.to_string() +
      "): " +
      trim_ascii_ws(lock_out.stderr),
    )
  }
  let lock_bytes = @utf8.encode(lock_out.stdout)
  if lock_bytes.length() == 0 {
    return Err("live toolchain.lock at '" + lock_path + "' is empty")
  }
  let execution_toolchain_digest = @ev.sha256_bytes_hex(lock_bytes)
  Ok((execution_tree_oid, execution_toolchain_digest))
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
  if spec.execution_receipt_sha256 == "" ||
    !@ev.is_valid_sha256_digest(spec.execution_receipt_sha256) {
    return Err(
      "CellRunSpec requires valid SHA-256 execution_receipt_sha256 bound at launch",
    )
  }
  let (execution_tree_oid, execution_toolchain_digest) = match
    capture_live_execution_identity(self.process_service, spec.cwd) {
    Ok(v) => v
    Err(e) => return Err(e)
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
        execution_tree_oid,
        execution_toolchain_digest,
        spec.execution_receipt_sha256,
        out.exit_code,
        out.stdout,
        out.stderr,
      )
      let log_sha256 = @ev.sha256_bytes_hex(log_bytes)
      Ok({
        workflow_id: spec.workflow_id,
        cell_id: spec.cell_id,
        subject: spec.subject,
        execution_command: spec.command,
        execution_tree_oid,
        execution_toolchain_digest,
        execution_receipt_sha256: spec.execution_receipt_sha256,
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
priv struct VerifiedReplayData {
  replay_log_bytes : Bytes
  replay_log_sha256 : String
}

///|
fn join_command_log(cmd : Array[String]) -> String {
  let sb = StringBuilder()
  for i = 0; i < cmd.length(); i = i + 1 {
    if i > 0 {
      sb.write_string("\u001f")
    }
    sb.write_string(cmd[i])
  }
  sb.to_string()
}

///|
fn check_run_record_vs_expected(
  run_rec : @rt.CellRunRecord,
  expected_command~ : Array[String],
  expected_tree_oid~ : String,
  expected_toolchain_digest~ : String,
  expected_receipt_sha256~ : String,
  alternate_receipt_sha256? : String = "",
) -> Result[Unit, DbosReplayError] {
  match
    @rt.verify_cell_run_identity(
      run_rec,
      expected_command~,
      expected_tree_oid~,
      expected_toolchain_digest~,
      expected_receipt_sha256~,
      alternate_receipt_sha256~,
    ) {
    Ok(_) => Ok(())
    Err(@rt.ReplayDivergenceKind::ReplayCommandDivergence) =>
      Err(
        DbosReplayError::Diverged(
          kind=@rt.ReplayDivergenceKind::ReplayCommandDivergence,
          expected=format_command(expected_command),
          actual=format_command(run_rec.execution_command),
        ),
      )
    Err(@rt.ReplayDivergenceKind::ReplayTreeDivergence) =>
      Err(
        DbosReplayError::Diverged(
          kind=@rt.ReplayDivergenceKind::ReplayTreeDivergence,
          expected=expected_tree_oid,
          actual=run_rec.execution_tree_oid,
        ),
      )
    Err(@rt.ReplayDivergenceKind::ReplayToolchainDivergence) =>
      Err(
        DbosReplayError::Diverged(
          kind=@rt.ReplayDivergenceKind::ReplayToolchainDivergence,
          expected=expected_toolchain_digest,
          actual=run_rec.execution_toolchain_digest,
        ),
      )
    Err(@rt.ReplayDivergenceKind::ReplayReceiptDivergence) =>
      Err(
        DbosReplayError::Diverged(
          kind=@rt.ReplayDivergenceKind::ReplayReceiptDivergence,
          expected=expected_receipt_sha256,
          actual=run_rec.execution_receipt_sha256,
        ),
      )
    Err(other) =>
      Err(
        DbosReplayError::Diverged(
          kind=other,
          expected="matching run identity",
          actual=other.code(),
        ),
      )
  }
}

///|
fn verify_structured_log_identity(
  log_bytes : Bytes,
  entry : DbosAgendaEntry,
  rec : @ev.ReceiptV2,
  raw_sha : String,
) -> Result[Unit, DbosReplayError] {
  let text = @utf8.decode_lossy(log_bytes[:])
  if !text.has_prefix("workflow_id=") {
    return Ok(())
  }
  let mut log_cmd : String? = None
  let mut log_tree : String? = None
  let mut log_tc : String? = None
  let mut log_rcpt : String? = None
  for line_view in text.split("\n") {
    let line = line_view.to_owned()
    if line == "stdout:" {
      break
    }
    if line.has_prefix("command=") {
      log_cmd = Some(line[8:].to_owned())
    } else if line.has_prefix("execution_tree_oid=") {
      log_tree = Some(line[19:].to_owned())
    } else if line.has_prefix("execution_toolchain_digest=") {
      log_tc = Some(line[27:].to_owned())
    } else if line.has_prefix("execution_receipt_sha256=") {
      log_rcpt = Some(line[25:].to_owned())
    }
  }
  let expected_cmd_str = join_command_log(entry.command)
  match log_cmd {
    Some(c) =>
      if c != expected_cmd_str {
        return Err(
          DbosReplayError::Diverged(
            kind=@rt.ReplayDivergenceKind::ReplayCommandDivergence,
            expected=format_command(entry.command),
            actual=c,
          ),
        )
      }
    None =>
      return Err(
        DbosReplayError::Diverged(
          kind=@rt.ReplayDivergenceKind::ReplayCommandDivergence,
          expected=format_command(entry.command),
          actual="<missing in structured replay log>",
        ),
      )
  }
  match log_tree {
    Some(t) =>
      if t != entry.tree_oid {
        return Err(
          DbosReplayError::Diverged(
            kind=@rt.ReplayDivergenceKind::ReplayTreeDivergence,
            expected=entry.tree_oid,
            actual=t,
          ),
        )
      }
    None =>
      return Err(
        DbosReplayError::Diverged(
          kind=@rt.ReplayDivergenceKind::ReplayTreeDivergence,
          expected=entry.tree_oid,
          actual="<missing in structured replay log>",
        ),
      )
  }
  match log_tc {
    Some(tc) =>
      if !toolchain_digests_match(tc, entry.toolchain_digest) {
        return Err(
          DbosReplayError::Diverged(
            kind=@rt.ReplayDivergenceKind::ReplayToolchainDivergence,
            expected=entry.toolchain_digest,
            actual=tc,
          ),
        )
      }
    None =>
      return Err(
        DbosReplayError::Diverged(
          kind=@rt.ReplayDivergenceKind::ReplayToolchainDivergence,
          expected=entry.toolchain_digest,
          actual="<missing in structured replay log>",
        ),
      )
  }
  match log_rcpt {
    Some(r) =>
      if r != entry.evidence_receipt_sha256 &&
        r != rec.receipt_sha256() &&
        r != raw_sha {
        return Err(
          DbosReplayError::Diverged(
            kind=@rt.ReplayDivergenceKind::ReplayReceiptDivergence,
            expected=entry.evidence_receipt_sha256,
            actual=r,
          ),
        )
      }
    None =>
      return Err(
        DbosReplayError::Diverged(
          kind=@rt.ReplayDivergenceKind::ReplayReceiptDivergence,
          expected=entry.evidence_receipt_sha256,
          actual="<missing in structured replay log>",
        ),
      )
  }
  Ok(())
}

///|
fn validate_entry_and_receipt(
  entry : DbosAgendaEntry,
) -> Result[(@ev.ReceiptV2, Bytes, String), DbosReplayError] {
  if entry.workflow_id == "" {
    return Err(
      DbosReplayError::Unavailable("DBOS entry missing workflow_id"),
    )
  }
  if entry.cell_id == "" {
    return Err(DbosReplayError::Unavailable("DBOS entry missing cell_id"))
  }
  if entry.row == "" ||
    entry.subject == "" ||
    entry.method_name == "" ||
    entry.backend == "" ||
    entry.tree_oid == "" ||
    entry.toolchain_digest == "" ||
    entry.evidence_receipt_sha256 == "" {
    return Err(
      DbosReplayError::Unavailable(
        "DBOS entry missing required identity field (row/subject/method_name/backend/tree_oid/toolchain_digest/evidence_receipt_sha256)",
      ),
    )
  }
  if entry.command.length() == 0 || entry.command[0] == "" {
    return Err(
      DbosReplayError::Unavailable("DBOS entry missing non-empty command"),
    )
  }
  if !entry.completed {
    return Err(
      DbosReplayError::Unavailable(
        "DBOS run for workflow '" + entry.workflow_id + "' is not completed",
      ),
    )
  }
  if entry.replay_log_bytes.length() == 0 {
    return Err(DbosReplayError::Unavailable("empty replay_log_bytes"))
  }
  let actual_log_sha = @ev.sha256_bytes_hex(entry.replay_log_bytes)
  if actual_log_sha != entry.replay_log_sha256 {
    return Err(
      DbosReplayError::Diverged(
        kind=@rt.ReplayDivergenceKind::ReplayObservationsDivergence,
        expected=entry.replay_log_sha256,
        actual=actual_log_sha,
      ),
    )
  }
  let raw = match entry.raw_receipt_bytes {
    None =>
      return Err(
        DbosReplayError::Unavailable(
          "missing raw_receipt_bytes: DBOS replay requires verified ReceiptV2 bytes",
        ),
      )
    Some(b) =>
      if b.length() == 0 {
        return Err(
          DbosReplayError::Unavailable("empty raw_receipt_bytes"),
        )
      } else {
        b
      }
  }
  let rec = match @ev.parse_receipt_v2_bytes(raw) {
    Ok(r) => r
    Err(e) =>
      return Err(
        DbosReplayError::Diverged(
          kind=@rt.ReplayDivergenceKind::ReplayReceiptDivergence,
          expected="valid ReceiptV2 bytes",
          actual="decode failed: " + @debug.to_string(e),
        ),
      )
  }
  match rec.verify_self_digest() {
    Ok(_) => ()
    Err(e) =>
      return Err(
        DbosReplayError::Diverged(
          kind=@rt.ReplayDivergenceKind::ReplayReceiptDivergence,
          expected="valid ReceiptV2 self-digest",
          actual="self-digest failed: " + @debug.to_string(e),
        ),
      )
  }
  let raw_sha = @ev.sha256_bytes_hex(raw)
  let prov = rec.provenance()
  // Check exact execution identity fields BEFORE aggregate receipt digest so
  // single-field mutations always report their specific divergence kind.
  if !commands_equal(prov.command, entry.command) {
    return Err(
      DbosReplayError::Diverged(
        kind=@rt.ReplayDivergenceKind::ReplayCommandDivergence,
        expected=format_command(prov.command),
        actual=format_command(entry.command),
      ),
    )
  }
  if rec.tree() != entry.tree_oid {
    return Err(
      DbosReplayError::Diverged(
        kind=@rt.ReplayDivergenceKind::ReplayTreeDivergence,
        expected=entry.tree_oid,
        actual=rec.tree(),
      ),
    )
  }
  if rec.toolchain_digest() != entry.toolchain_digest {
    return Err(
      DbosReplayError::Diverged(
        kind=@rt.ReplayDivergenceKind::ReplayToolchainDivergence,
        expected=entry.toolchain_digest,
        actual=rec.toolchain_digest(),
      ),
    )
  }
  if rec.receipt_sha256() != entry.evidence_receipt_sha256 &&
    raw_sha != entry.evidence_receipt_sha256 {
    return Err(
      DbosReplayError::Diverged(
        kind=@rt.ReplayDivergenceKind::ReplayReceiptDivergence,
        expected=entry.evidence_receipt_sha256,
        actual=rec.receipt_sha256(),
      ),
    )
  }
  if rec.row() != entry.row {
    return Err(
      DbosReplayError::Diverged(
        kind=@rt.ReplayDivergenceKind::ReplayMetadataDivergence("row"),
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
      DbosReplayError::Diverged(
        kind=@rt.ReplayDivergenceKind::ReplaySubjectDivergence,
        expected=rec.row(),
        actual=entry.subject,
      ),
    )
  }
  if rec.method_name() != entry.method_name {
    return Err(
      DbosReplayError::Diverged(
        kind=@rt.ReplayDivergenceKind::ReplayMetadataDivergence("method_name"),
        expected=entry.method_name,
        actual=rec.method_name(),
      ),
    )
  }
  if rec.backend() != entry.backend {
    return Err(
      DbosReplayError::Diverged(
        kind=@rt.ReplayDivergenceKind::ReplayMetadataDivergence("backend"),
        expected=entry.backend,
        actual=rec.backend(),
      ),
    )
  }
  if rec.result() != entry.observed_result {
    return Err(
      DbosReplayError::Diverged(
        kind=@rt.ReplayDivergenceKind::ReplayVerdictDivergence,
        expected=entry.observed_result.as_str(),
        actual=rec.result().as_str(),
      ),
    )
  }
  if rec.evidence_level() != entry.observed_level {
    return Err(
      DbosReplayError::Diverged(
        kind=@rt.ReplayDivergenceKind::ReplayLevelDivergence,
        expected=entry.observed_level.as_str(),
        actual=rec.evidence_level().as_str(),
      ),
    )
  }
  if prov.exit_code != entry.exit_code {
    return Err(
      DbosReplayError::Diverged(
        kind=@rt.ReplayDivergenceKind::ReplayExitCodeDivergence,
        expected=prov.exit_code.to_string(),
        actual=entry.exit_code.to_string(),
      ),
    )
  }
  if !exit_code_consistent_with_verdict(entry.exit_code, entry.observed_result) {
    return Err(
      DbosReplayError::Diverged(
        kind=@rt.ReplayDivergenceKind::ReplayExitCodeDivergence,
        expected=if entry.observed_result.is_positive() {
          "0"
        } else {
          "non-zero"
        },
        actual=entry.exit_code.to_string(),
      ),
    )
  }
  match verify_structured_log_identity(entry.replay_log_bytes, entry, rec, raw_sha) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  Ok((rec, raw, actual_log_sha))
}

///|
/// Execute a cell command through this adapter's `CellRunner`, capturing live
/// `execution_tree_oid` and `execution_toolchain_digest` at run time (never
/// caller-supplied after the fact), persist both raw receipt bytes and execution
/// log bytes in `ArtifactStore`, and record the verified completed run (`W2-06`).
pub fn DbosReplayAdapter::execute_and_record(
  self : DbosReplayAdapter,
  spec : @rt.CellRunSpec,
  row~ : String,
  method_name~ : String,
  backend~ : String,
  raw_receipt_bytes~ : Bytes,
  observed_result~ : @ev.EvidenceStatus,
  observed_level~ : @ev.EvidenceLevel,
) -> Result[DbosAgendaEntry, DbosReplayError] {
  let runner = match self.runner {
    Some(r) => r
    None =>
      return Err(
        DbosReplayError::Unavailable(
          "execute_and_record requires DbosReplayAdapter::with_process_service",
        ),
      )
  }
  let effective_spec : @rt.CellRunSpec = match spec.cwd {
    Some(_) => spec
    None => { ..spec, cwd: self.default_cwd }
  }
  let completed_run = match
    runner.execute_completed(effective_spec, self.artifact_store) {
    Ok(cr) => cr
    Err(e) => return Err(DbosReplayError::Unavailable(e))
  }
  self.record_completed_run(
    completed_run,
    row~,
    method_name~,
    backend~,
    raw_receipt_bytes~,
    observed_result~,
    observed_level~,
  )
}

///|
/// Record an independently obtained `DbosCompletedRun` (minted by `DbosCellRunner`)
/// together with its verified raw `ReceiptV2` bytes into this adapter and its `ArtifactStore`.
///
/// NEVER allows caller-supplied tree, toolchain, command, or receipt identity to
/// overwrite the run-time captured `CellRunRecord`: compares run-time captured
/// `execution_command`, `execution_tree_oid`, `execution_toolchain_digest`, and
/// `execution_receipt_sha256` against the decoded receipt and rejects fail-closed
/// with exact typed divergence errors (`W2-06`).
pub fn DbosReplayAdapter::record_completed_run(
  self : DbosReplayAdapter,
  completed_run : DbosCompletedRun,
  row~ : String,
  method_name~ : String,
  backend~ : String,
  raw_receipt_bytes~ : Bytes,
  observed_result~ : @ev.EvidenceStatus,
  observed_level~ : @ev.EvidenceLevel,
) -> Result[DbosAgendaEntry, DbosReplayError] {
  if raw_receipt_bytes.length() == 0 {
    return Err(DbosReplayError::Unavailable("raw_receipt_bytes must be non-empty"))
  }
  let rec = match @ev.parse_receipt_v2_bytes(raw_receipt_bytes) {
    Ok(r) => r
    Err(e) =>
      return Err(
        DbosReplayError::Diverged(
          kind=@rt.ReplayDivergenceKind::ReplayReceiptDivergence,
          expected="valid ReceiptV2 bytes",
          actual="decode failed: " + @debug.to_string(e),
        ),
      )
  }
  match rec.verify_self_digest() {
    Ok(_) => ()
    Err(e) =>
      return Err(
        DbosReplayError::Diverged(
          kind=@rt.ReplayDivergenceKind::ReplayReceiptDivergence,
          expected="valid ReceiptV2 self-digest",
          actual="self-digest failed: " + @debug.to_string(e),
        ),
      )
  }
  let run_rec = completed_run.record
  if !run_rec.completed {
    return Err(DbosReplayError::Unavailable("completed_run is not marked completed"))
  }
  if run_rec.execution_tree_oid == "" ||
    !@ev.is_valid_tree_sha(run_rec.execution_tree_oid) {
    return Err(
      DbosReplayError::Unavailable(
        "completed_run missing valid run-time captured execution_tree_oid",
      ),
    )
  }
  if run_rec.execution_toolchain_digest == "" ||
    !@ev.is_valid_sha256_digest(run_rec.execution_toolchain_digest) {
    return Err(
      DbosReplayError::Unavailable(
        "completed_run missing valid run-time captured execution_toolchain_digest",
      ),
    )
  }
  if run_rec.execution_command.length() == 0 || run_rec.execution_command[0] == "" {
    return Err(
      DbosReplayError::Unavailable(
        "completed_run missing non-empty run-time captured execution_command",
      ),
    )
  }
  if run_rec.execution_receipt_sha256 == "" {
    return Err(
      DbosReplayError::Unavailable(
        "completed_run missing bound execution_receipt_sha256",
      ),
    )
  }
  let raw_sha = @ev.sha256_bytes_hex(raw_receipt_bytes)
  // Compare run-time captured execution identity against imported receipt (fail-closed, exact divergence kind).
  match
    check_run_record_vs_expected(
      run_rec,
      expected_command=rec.provenance().command,
      expected_tree_oid=rec.tree(),
      expected_toolchain_digest=rec.toolchain_digest(),
      expected_receipt_sha256=rec.receipt_sha256(),
      alternate_receipt_sha256=raw_sha,
    ) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  // Preserve exact receipt prefix representation ONLY after proving 256-bit digest equality above.
  let verified_toolchain_digest = if toolchain_digests_match(
      run_rec.execution_toolchain_digest,
      rec.toolchain_digest(),
    ) {
    rec.toolchain_digest()
  } else {
    run_rec.execution_toolchain_digest
  }
  let entry : DbosAgendaEntry = {
    workflow_id: run_rec.workflow_id,
    cell_id: run_rec.cell_id,
    row,
    subject: run_rec.subject,
    command: run_rec.execution_command,
    method_name,
    backend,
    tree_oid: run_rec.execution_tree_oid,
    toolchain_digest: verified_toolchain_digest,
    evidence_receipt_sha256: run_rec.execution_receipt_sha256,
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
    Err(e) => return Err(e)
  }
  match @rt.ArtifactStore::put_artifact(self.artifact_store, raw_receipt_bytes) {
    Ok(_) => ()
    Err(e) =>
      return Err(
        DbosReplayError::Unavailable("failed to persist receipt artifact: " + e),
      )
  }
  match @rt.ArtifactStore::put_artifact(self.artifact_store, run_rec.log_bytes) {
    Ok(_) => ()
    Err(e) =>
      return Err(
        DbosReplayError::Unavailable("failed to persist log artifact: " + e),
      )
  }
  self.verified_completed_runs[entry.workflow_id] = run_rec
  self.by_receipt_sha[entry.evidence_receipt_sha256] = entry
  if rec.receipt_sha256() != entry.evidence_receipt_sha256 {
    self.by_receipt_sha[rec.receipt_sha256()] = entry
  }
  if raw_sha != rec.receipt_sha256() && raw_sha != entry.evidence_receipt_sha256 {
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
) -> Result[Unit, DbosReplayError] {
  let (rec, raw, _) = match validate_entry_and_receipt(entry) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  match @rt.ArtifactStore::put_artifact(self.artifact_store, raw) {
    Ok(_) => ()
    Err(e) =>
      return Err(
        DbosReplayError::Unavailable("failed to store receipt artifact: " + e),
      )
  }
  match
    @rt.ArtifactStore::put_artifact(self.artifact_store, entry.replay_log_bytes) {
    Ok(_) => ()
    Err(e) =>
      return Err(
        DbosReplayError::Unavailable("failed to store replay log artifact: " + e),
      )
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
) -> Result[VerifiedReplayData, DbosReplayError] {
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
        DbosReplayError::Unavailable(
          "raw receipt bytes absent or corrupt in ArtifactStore: " + msg,
        ),
      )
  }
  if stored_raw != raw {
    return Err(
      DbosReplayError::Diverged(
        kind=@rt.ReplayDivergenceKind::ReplayReceiptDivergence,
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
        execution_receipt_sha256: entry.evidence_receipt_sha256,
      }
      let live_run = match @rt.CellRunner::run_cell(runner, replay_spec) {
        Ok(r) => r
        Err(msg) =>
          return Err(
            DbosReplayError::Unavailable(
              "live DBOS replay execution unavailable: " + msg,
            ),
          )
      }
      if !live_run.completed {
        return Err(
          DbosReplayError::Unavailable(
            "live DBOS replay execution did not complete",
          ),
        )
      }
      // Compare run-time captured live execution identity against entry AND receipt (W2-06)
      match
        check_run_record_vs_expected(
          live_run,
          expected_command=entry.command,
          expected_tree_oid=entry.tree_oid,
          expected_toolchain_digest=entry.toolchain_digest,
          expected_receipt_sha256=entry.evidence_receipt_sha256,
          alternate_receipt_sha256=raw_sha,
        ) {
        Ok(_) => ()
        Err(e) => return Err(e)
      }
      match
        check_run_record_vs_expected(
          live_run,
          expected_command=rec.provenance().command,
          expected_tree_oid=rec.tree(),
          expected_toolchain_digest=rec.toolchain_digest(),
          expected_receipt_sha256=rec.receipt_sha256(),
          alternate_receipt_sha256=raw_sha,
        ) {
        Ok(_) => ()
        Err(e) => return Err(e)
      }
      if live_run.exit_code != entry.exit_code {
        return Err(
          DbosReplayError::Diverged(
            kind=@rt.ReplayDivergenceKind::ReplayExitCodeDivergence,
            expected=entry.exit_code.to_string(),
            actual=live_run.exit_code.to_string(),
          ),
        )
      }
      if live_run.exit_code != rec.provenance().exit_code {
        return Err(
          DbosReplayError::Diverged(
            kind=@rt.ReplayDivergenceKind::ReplayExitCodeDivergence,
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
          DbosReplayError::Diverged(
            kind=@rt.ReplayDivergenceKind::ReplayExitCodeDivergence,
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
          DbosReplayError::Diverged(
            kind=@rt.ReplayDivergenceKind::ReplayObservationsDivergence,
            expected=verified_entry_log_sha,
            actual=live_run.log_sha256,
          ),
        )
      }
      // If a completed run was also recorded, cross-check every recorded identity field
      match self.verified_completed_runs.get(entry.workflow_id) {
        Some(prev) => {
          match
            check_run_record_vs_expected(
              prev,
              expected_command=entry.command,
              expected_tree_oid=entry.tree_oid,
              expected_toolchain_digest=entry.toolchain_digest,
              expected_receipt_sha256=entry.evidence_receipt_sha256,
              alternate_receipt_sha256=raw_sha,
            ) {
            Ok(_) => ()
            Err(e) => return Err(e)
          }
          if prev.cell_id != entry.cell_id {
            return Err(
              DbosReplayError::Diverged(
                kind=@rt.ReplayDivergenceKind::ReplayMetadataDivergence("cell_id"),
                expected=entry.cell_id,
                actual=prev.cell_id,
              ),
            )
          }
          if prev.subject != entry.subject {
            return Err(
              DbosReplayError::Diverged(
                kind=@rt.ReplayDivergenceKind::ReplaySubjectDivergence,
                expected=entry.subject,
                actual=prev.subject,
              ),
            )
          }
          if prev.exit_code != live_run.exit_code {
            return Err(
              DbosReplayError::Diverged(
                kind=@rt.ReplayDivergenceKind::ReplayExitCodeDivergence,
                expected=prev.exit_code.to_string(),
                actual=live_run.exit_code.to_string(),
              ),
            )
          }
          if prev.log_sha256 != live_run.log_sha256 {
            return Err(
              DbosReplayError::Diverged(
                kind=@rt.ReplayDivergenceKind::ReplayObservationsDivergence,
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
            DbosReplayError::Unavailable(
              "unverified caller-supplied entry for workflow '" +
              entry.workflow_id +
              "': no completed DBOS runner execution or live replay executor",
            ),
          )
      }
      if !run_rec.completed {
        return Err(
          DbosReplayError::Unavailable("recorded DBOS run is not completed"),
        )
      }
      if run_rec.workflow_id != entry.workflow_id {
        return Err(
          DbosReplayError::Diverged(
            kind=@rt.ReplayDivergenceKind::ReplayMetadataDivergence("workflow_id"),
            expected=entry.workflow_id,
            actual=run_rec.workflow_id,
          ),
        )
      }
      if run_rec.cell_id != entry.cell_id {
        return Err(
          DbosReplayError::Diverged(
            kind=@rt.ReplayDivergenceKind::ReplayMetadataDivergence("cell_id"),
            expected=entry.cell_id,
            actual=run_rec.cell_id,
          ),
        )
      }
      if run_rec.subject != entry.subject {
        return Err(
          DbosReplayError::Diverged(
            kind=@rt.ReplayDivergenceKind::ReplaySubjectDivergence,
            expected=entry.subject,
            actual=run_rec.subject,
          ),
        )
      }
      // Compare run-time captured identity against entry AND receipt (W2-06)
      match
        check_run_record_vs_expected(
          run_rec,
          expected_command=entry.command,
          expected_tree_oid=entry.tree_oid,
          expected_toolchain_digest=entry.toolchain_digest,
          expected_receipt_sha256=entry.evidence_receipt_sha256,
          alternate_receipt_sha256=raw_sha,
        ) {
        Ok(_) => ()
        Err(e) => return Err(e)
      }
      match
        check_run_record_vs_expected(
          run_rec,
          expected_command=rec.provenance().command,
          expected_tree_oid=rec.tree(),
          expected_toolchain_digest=rec.toolchain_digest(),
          expected_receipt_sha256=rec.receipt_sha256(),
          alternate_receipt_sha256=raw_sha,
        ) {
        Ok(_) => ()
        Err(e) => return Err(e)
      }
      if run_rec.exit_code != entry.exit_code {
        return Err(
          DbosReplayError::Diverged(
            kind=@rt.ReplayDivergenceKind::ReplayExitCodeDivergence,
            expected=entry.exit_code.to_string(),
            actual=run_rec.exit_code.to_string(),
          ),
        )
      }
      if run_rec.log_bytes != entry.replay_log_bytes ||
        run_rec.log_sha256 != verified_entry_log_sha {
        return Err(
          DbosReplayError::Diverged(
            kind=@rt.ReplayDivergenceKind::ReplayObservationsDivergence,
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
            DbosReplayError::Unavailable(
              "completed run log absent or corrupt in ArtifactStore: " + msg,
            ),
          )
      }
      if stored_log != run_rec.log_bytes {
        return Err(
          DbosReplayError::Diverged(
            kind=@rt.ReplayDivergenceKind::ReplayObservationsDivergence,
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
          field=@rt.ReplayDivergenceKind::ReplayReceiptDivergence.code(),
          expected=req.evidence_receipt_sha256,
          actual="<not found in DBOS agenda '" + self.agenda_id + "'>",
        ),
      )
  }
  let verified = match self.verify_entry_and_execute_or_bind_run(entry) {
    Ok(v) => v
    Err(DbosReplayError::Unavailable(msg)) =>
      return Err(
        @ev.ReceiptError::ReplayMismatch(
          field="replay_execution",
          expected="completed DBOS run or live replay",
          actual=msg,
        ),
      )
    Err(DbosReplayError::Diverged(kind~, expected~, actual~)) =>
      return Err(
        @ev.ReceiptError::ReplayMismatch(
          field=kind.code(),
          expected~,
          actual~,
        ),
      )
  }
  if entry.tree_oid != req.tree {
    return Err(
      @ev.ReceiptError::ReplayMismatch(
        field=@rt.ReplayDivergenceKind::ReplayTreeDivergence.code(),
        expected=req.tree,
        actual=entry.tree_oid,
      ),
    )
  }
  if entry.toolchain_digest != req.toolchain_digest {
    return Err(
      @ev.ReceiptError::ReplayMismatch(
        field=@rt.ReplayDivergenceKind::ReplayToolchainDivergence.code(),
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
        field=@rt.ReplayDivergenceKind::ReplayVerdictDivergence.code(),
        expected=req.expected_result.as_str(),
        actual=entry.observed_result.as_str(),
      ),
    )
  }
  if entry.observed_level != req.expected_level {
    return Err(
      @ev.ReceiptError::ReplayMismatch(
        field=@rt.ReplayDivergenceKind::ReplayLevelDivergence.code(),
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
    Err(DbosReplayError::Unavailable(_)) =>
      return @coord.ReplayOutcome::NotReplayed
    Err(DbosReplayError::Diverged(kind~, expected~, actual~)) =>
      return @coord.ReplayOutcome::Diverged(
        reason=kind.code() + ": expected=" + expected + " actual=" + actual,
      )
  }
  if entry.tree_oid != tree_oid {
    return @coord.ReplayOutcome::Diverged(
      reason=@rt.ReplayDivergenceKind::ReplayTreeDivergence.code() +
      ": expected=" +
      tree_oid +
      " actual=" +
      entry.tree_oid,
    )
  }
  if entry.toolchain_digest != toolchain_digest {
    return @coord.ReplayOutcome::Diverged(
      reason=@rt.ReplayDivergenceKind::ReplayToolchainDivergence.code() +
      ": expected=" +
      toolchain_digest +
      " actual=" +
      entry.toolchain_digest,
    )
  }
  if !entry.observed_result.is_positive() {
    return @coord.ReplayOutcome::Diverged(
      reason=@rt.ReplayDivergenceKind::ReplayVerdictDivergence.code() +
      ": non-positive DBOS replay verdict: " +
      entry.observed_result.as_str(),
    )
  }
  if entry.exit_code != 0 {
    return @coord.ReplayOutcome::Diverged(
      reason=@rt.ReplayDivergenceKind::ReplayExitCodeDivergence.code() +
      ": non-zero DBOS replay exit_code: " +
      entry.exit_code.to_string(),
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
      field=@rt.ReplayDivergenceKind::ReplaySubjectDivergence.code(),
      expected=claim.subject,
      actual=entry.subject,
      replay_log_sha256=entry.replay_log_sha256,
    )
  }
  if !commands_equal(entry.command, claim.command) {
    return @rt.ReplayCheckOutcome::ReplayDiverged(
      field=@rt.ReplayDivergenceKind::ReplayCommandDivergence.code(),
      expected=format_command(claim.command),
      actual=format_command(entry.command),
      replay_log_sha256=entry.replay_log_sha256,
    )
  }
  let verified = match self.verify_entry_and_execute_or_bind_run(entry) {
    Ok(v) => v
    Err(DbosReplayError::Unavailable(reason)) =>
      return @rt.ReplayCheckOutcome::ReplayUnavailable(reason~)
    Err(DbosReplayError::Diverged(kind~, expected~, actual~)) =>
      return @rt.ReplayCheckOutcome::ReplayDiverged(
        field=kind.code(),
        expected~,
        actual~,
        replay_log_sha256=entry.replay_log_sha256,
      )
  }
  if entry.tree_oid != claim.tree_oid {
    return @rt.ReplayCheckOutcome::ReplayDiverged(
      field=@rt.ReplayDivergenceKind::ReplayTreeDivergence.code(),
      expected=claim.tree_oid,
      actual=entry.tree_oid,
      replay_log_sha256=verified.replay_log_sha256,
    )
  }
  if entry.toolchain_digest != claim.toolchain_digest {
    return @rt.ReplayCheckOutcome::ReplayDiverged(
      field=@rt.ReplayDivergenceKind::ReplayToolchainDivergence.code(),
      expected=claim.toolchain_digest,
      actual=entry.toolchain_digest,
      replay_log_sha256=verified.replay_log_sha256,
    )
  }
  let rt_status = ev_to_rt_status(entry.observed_result)
  if rt_status != claim.expected_result {
    return @rt.ReplayCheckOutcome::ReplayDiverged(
      field=@rt.ReplayDivergenceKind::ReplayVerdictDivergence.code(),
      expected=claim.expected_result.as_wire_string(),
      actual=rt_status.as_wire_string(),
      replay_log_sha256=verified.replay_log_sha256,
    )
  }
  if entry.observed_level.as_str() != claim.expected_level {
    return @rt.ReplayCheckOutcome::ReplayDiverged(
      field=@rt.ReplayDivergenceKind::ReplayLevelDivergence.code(),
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
