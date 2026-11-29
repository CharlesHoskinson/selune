///|
/// Isolated worktree / overlay handle managed by ProjectStore.
#derive(Eq, Debug)
pub(all) struct WorktreeHandle {
  id : String
  path : String
  base_rev : String
}

///|
/// Store operation error.
#derive(Eq, Debug)
pub(all) struct StoreError {
  code : String
  message : String
}

///|
/// Result of running `moon check` (package-level or mandatory whole-program batch head).
#derive(Eq, Debug)
pub(all) struct CheckResult {
  status : EvidenceStatus
  subject_candidate : String
  closure_digest : String
  toolchain_digest : String
  receipt_digest : String
  diagnostics : Array[String]
  duration_ms : Int64
}

///|
/// Kind of validation obligation executed by compiler, test, or proof services.
#derive(Eq, Debug)
pub(all) enum ObligationKind {
  TypeCheck
  UnitTest
  PropertyTest
  ProofContract
  WholeProgramCheck
  IntegrityGate
}

///|
/// Specification of a single obligation to validate for a candidate.
#derive(Eq, Debug)
pub(all) struct ObligationSpec {
  id : String
  kind : ObligationKind
  subject_candidate : String
  closure_digest : String
  target_pkg : String
}

///|
/// Scoped, content-addressed verdict returned by validation services.
/// Matches Architecture Sec 8 (`moonbit-evidence/1`).
#derive(Eq, Debug)
pub(all) struct EvidenceVerdict {
  evidence_id : String
  subject_candidate : String
  closure_digest : String
  obligation_id : String
  status : EvidenceStatus
  verification_method : String
  toolchain_digest : String
  receipt_digest : String
  duration_ms : Int64
  superseded : Bool
}

///|
/// Process execution request (used by real Git/moon adapters and simulated in DST).
#derive(Eq, Debug)
pub(all) struct ProcessRequest {
  program : String
  args : Array[String]
  cwd : String?
  env : Map[String, String]
  timeout_ms : Int64
}

///|
/// Process execution output.
#derive(Eq, Debug)
pub(all) struct ProcessOutput {
  exit_code : Int
  stdout : String
  stderr : String
  duration_ms : Int64
}

///|
/// Process execution error.
#derive(Eq, Debug)
pub(all) struct ProcessError {
  message : String
  timed_out : Bool
}

///|
/// Structured trace event emitted through TraceService.
#derive(Eq, Debug)
pub(all) struct TraceEvent {
  timestamp_ms : Int64
  span : String
  kind : String
  candidate_id : String?
  detail : String
}

///|
/// Closure-injectable project / Git repository store service.
/// Zero direct syscalls: swap in real Git worktree store or pure in-memory DST store.
pub(all) struct ProjectStore {
  head_revision : () -> String
  digest_at : (String, String) -> String?
  head_digests : () -> Map[String, String]
  create_worktree : (String, String) -> Result[WorktreeHandle, StoreError]
  remove_worktree : (WorktreeHandle) -> Result[Unit, StoreError]
  publish_atomic : (String, String, Array[String], Map[String, String]) -> Result[
    String,
    StoreError,
  ]
  accepted_history : () -> Array[String]
  expire_overlay : (String) -> Result[Unit, StoreError]
}

///|
/// Closure-injectable compiler checking service (`moon check` and batch whole-program check).
pub(all) struct CompilerService {
  check_package : (WorktreeHandle, String, String, String) -> CheckResult
  check_whole_program : (WorktreeHandle, Array[String], String) -> CheckResult
}

///|
/// Closure-injectable test runner service (`moon test` inside sandbox).
pub(all) struct TestService {
  run_obligation : (WorktreeHandle, ObligationSpec) -> EvidenceVerdict
}

///|
/// Closure-injectable formal proof runner service (`moon prove` / Why3).
pub(all) struct ProofService {
  run_proof : (WorktreeHandle, ObligationSpec) -> EvidenceVerdict
}

///|
/// Closure-injectable subprocess service.
pub(all) struct ProcessService {
  exec : (ProcessRequest) -> Outcome[ProcessOutput, ProcessError]
}

///|
/// Closure-injectable clock service (simulated deterministic clock in DST).
pub(all) struct ClockService {
  now_ms : () -> Int64
  advance_ms : (Int64) -> Unit
}

///|
/// Closure-injectable trace/telemetry collector service.
pub(all) struct TraceService {
  emit : (TraceEvent) -> Unit
  events : () -> Array[TraceEvent]
}

///|
/// Explicit dependency-injected service record passed to the validation and queue engine.
/// Matches Architecture Sec 14 and CONTRACTS.md Sec 3 verbatim (NO Effect-TS monad port).
///
/// Fault injection is NOT built into `ValidationServices` fields: deterministic fault
/// injectors (such as `libs/sim`'s `SimEnv::new`) build a `ValidationServices` record
/// whose closures inject seeded compiler, test, proof, store, or process faults, while
/// `ValidationServices::deterministic_mock` supplies a fault-free in-memory baseline.
pub(all) struct ValidationServices {
  store : ProjectStore
  compiler : CompilerService
  tests : TestService
  proofs : ProofService
  processes : ProcessService
  clock : ClockService
  trace : TraceService
}

///|
/// Deterministic simulated clock with zero system calls.
pub fn ClockService::fake(start_ms : Int64) -> ClockService {
  let current : Ref[Int64] = { val: start_ms }
  {
    now_ms: () => current.val,
    advance_ms: delta => {
      if delta > 0L {
        current.val = current.val + delta
      }
    },
  }
}

///|
/// Deterministic in-memory trace recorder with zero system calls.
pub fn TraceService::in_memory() -> TraceService {
  let log : Array[TraceEvent] = []
  { emit: ev => log.push(ev), events: () => log.copy() }
}

///|
/// Helper to emit a trace event stamped by the injected ClockService.
pub fn ValidationServices::record_trace(
  self : ValidationServices,
  span : String,
  kind : String,
  candidate_id : String?,
  detail : String,
) -> Unit {
  (self.trace.emit)({
    timestamp_ms: (self.clock.now_ms)(),
    span,
    kind,
    candidate_id,
    detail,
  })
}

///|
/// Deterministic in-memory ProjectStore for unit tests and 1M-schedule DST.
/// Enforces CAS head matching on `publish_atomic` and monotonic accepted history.
pub fn ProjectStore::in_memory(
  initial_rev : String,
  initial_digests : Map[String, String],
) -> ProjectStore {
  let head_ref : Ref[String] = { val: initial_rev }
  let history : Array[String] = [initial_rev]
  let rev_snapshots : Map[String, Map[String, String]] = Map([])
  rev_snapshots[initial_rev] = clone_string_map(initial_digests)
  let active_worktrees : Map[String, WorktreeHandle] = Map([])
  let expired_overlays : Array[String] = []
  let next_wt_seq : Ref[Int] = { val: 0 }
  {
    head_revision: () => head_ref.val,
    digest_at: (rev, def_id) => {
      match rev_snapshots.get(rev) {
        Some(snap) => snap.get(def_id)
        None => None
      }
    },
    head_digests: () => {
      match rev_snapshots.get(head_ref.val) {
        Some(snap) => clone_string_map(snap)
        None => Map([])
      }
    },
    create_worktree: (cand_id, base_rev) => {
      if rev_snapshots.get(base_rev) is None {
        Err({
          code: "UNKNOWN_BASE_REV",
          message: "unknown base revision: \{base_rev}",
        })
      } else {
        next_wt_seq.val = next_wt_seq.val + 1
        let wt_id = "wt-\{cand_id}-\{next_wt_seq.val}"
        let handle : WorktreeHandle = {
          id: wt_id,
          path: "/sim/worktrees/\{wt_id}",
          base_rev,
        }
        active_worktrees[wt_id] = handle
        Ok(handle)
      }
    },
    remove_worktree: handle => {
      ignore(active_worktrees.remove(handle.id))
      Ok(())
    },
    publish_atomic: (expected_head, new_rev, _cand_ids, new_digests) => {
      if head_ref.val != expected_head {
        Err({
          code: "HEAD_MOVED",
          message: "CAS publish failed: expected \{expected_head}, actual \{head_ref.val}",
        })
      } else {
        let merged = match rev_snapshots.get(expected_head) {
          Some(snap) => clone_string_map(snap)
          None => Map([])
        }
        new_digests.each((k, v) => merged[k] = v)
        rev_snapshots[new_rev] = merged
        head_ref.val = new_rev
        history.push(new_rev)
        Ok(new_rev)
      }
    },
    accepted_history: () => history.copy(),
    expire_overlay: cand_id => {
      expired_overlays.push(cand_id)
      Ok(())
    },
  }
}

///|
/// Build a deterministic all-passing ValidationServices bundle with zero system calls.
/// Individual services can be overridden via struct update syntax for fault injection.
pub fn ValidationServices::deterministic_mock(
  initial_rev : String,
  initial_digests : Map[String, String],
  toolchain_digest : String,
) -> ValidationServices {
  let store = ProjectStore::in_memory(initial_rev, initial_digests)
  let clock = ClockService::fake(1000L)
  let trace = TraceService::in_memory()
  let compiler : CompilerService = {
    check_package: (_wt, cand_id, pkg, closure_digest) => {
      {
        status: Passed,
        subject_candidate: cand_id,
        closure_digest,
        toolchain_digest,
        receipt_digest: "rcpt:pkg:\{cand_id}:\{pkg}:\{closure_digest}",
        diagnostics: [],
        duration_ms: 5L,
      }
    },
    check_whole_program: (_wt, cand_ids, batch_closure_digest) => {
      let joined = join_strings(cand_ids, "+")
      {
        status: Passed,
        subject_candidate: joined,
        closure_digest: batch_closure_digest,
        toolchain_digest,
        receipt_digest: "rcpt:wp:\{joined}:\{batch_closure_digest}",
        diagnostics: [],
        duration_ms: 10L,
      }
    },
  }
  let tests : TestService = {
    run_obligation: (_wt, spec) => {
      {
        evidence_id: "ev:test:\{spec.subject_candidate}:\{spec.id}:\{spec.closure_digest}",
        subject_candidate: spec.subject_candidate,
        closure_digest: spec.closure_digest,
        obligation_id: spec.id,
        status: Passed,
        verification_method: "moon-test",
        toolchain_digest,
        receipt_digest: "rcpt:test:\{spec.subject_candidate}:\{spec.id}",
        duration_ms: 10L,
        superseded: false,
      }
    },
  }
  let proofs : ProofService = {
    run_proof: (_wt, spec) => {
      {
        evidence_id: "ev:proof:\{spec.subject_candidate}:\{spec.id}:\{spec.closure_digest}",
        subject_candidate: spec.subject_candidate,
        closure_digest: spec.closure_digest,
        obligation_id: spec.id,
        status: Unsupported,
        verification_method: "moon-prove",
        toolchain_digest,
        receipt_digest: "rcpt:proof:\{spec.subject_candidate}:\{spec.id}",
        duration_ms: 1L,
        superseded: false,
      }
    },
  }
  let processes : ProcessService = {
    exec: req => {
      Success({
        exit_code: 0,
        stdout: "sim:\{req.program}",
        stderr: "",
        duration_ms: 1L,
      })
    },
  }
  { store, compiler, tests, proofs, processes, clock, trace }
}

///|
fn clone_string_map(src : Map[String, String]) -> Map[String, String] {
  let out : Map[String, String] = Map([])
  src.each((k, v) => out[k] = v)
  out
}

///|
fn join_strings(items : Array[String], sep : String) -> String {
  let sb = StringBuilder()
  for i in 0..<items.length() {
    if i > 0 {
      sb.write_string(sep)
    }
    sb.write_string(items[i])
  }
  sb.to_string()
}
