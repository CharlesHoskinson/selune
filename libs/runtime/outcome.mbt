///|
/// Structured reason a computation or candidate was interrupted/cancelled.
#derive(Eq, Debug)
pub(all) enum CancelReason {
  UserRequested(String)
  SiblingFailed(String)
  TimedOut(Int64)
  Superseded(String)
  Shutdown(String)
}

///|
/// Unexpected internal defect (bug, invariant break, or unrecoverable cleanup fault).
#derive(Eq, Debug)
pub(all) struct Defect {
  message : String
  location : String
}

///|
/// A failure encountered while releasing a resource during protected cleanup.
#derive(Eq, Debug)
pub(all) struct CleanupFailure {
  resource : String
  message : String
  timed_out : Bool
}

///|
/// Rich outcome type keeping expected failures, interruption, defects,
/// and cleanup failures distinct so the first failure is never lost.
/// Matches Architecture Sec 14 and CONTRACTS.md Sec 3.
#derive(Eq, Debug)
pub(all) enum Outcome[A, E] {
  Success(A)
  Failure(E)
  Interrupted(CancelReason)
  InterruptedWithCleanup(CancelReason, Array[CleanupFailure])
  Defect(Defect)
  FailureWithCleanup(E, Array[CleanupFailure])
}

///|
/// Exact 10-value Evidence status vocabulary (Architecture Sec 8 & CONTRACTS.md Sec 3).
/// Statuses are NEVER upgraded (e.g. Timeout never becomes Passed).
#derive(Eq, Debug)
pub(all) enum EvidenceStatus {
  Proved
  Passed
  Failed
  Disproved
  Counterexample
  Timeout
  Unknown
  Unsupported
  Cancelled
  ToolError
}

///|
pub fn EvidenceStatus::is_acceptable_terminal(self : EvidenceStatus) -> Bool {
  match self {
    Proved | Passed => true
    Failed
    | Disproved
    | Counterexample
    | Timeout
    | Unknown
    | Unsupported
    | Cancelled
    | ToolError => false
  }
}

///|
pub fn EvidenceStatus::as_wire_string(self : EvidenceStatus) -> String {
  match self {
    Proved => "proved"
    Passed => "passed"
    Failed => "failed"
    Disproved => "disproved"
    Counterexample => "counterexample"
    Timeout => "timeout"
    Unknown => "unknown"
    Unsupported => "unsupported"
    Cancelled => "cancelled"
    ToolError => "tool-error"
  }
}

///|
pub fn EvidenceStatus::from_wire_string(s : String) -> EvidenceStatus? {
  match s {
    "proved" => Some(Proved)
    "passed" => Some(Passed)
    "failed" => Some(Failed)
    "disproved" => Some(Disproved)
    "counterexample" => Some(Counterexample)
    "timeout" => Some(Timeout)
    "unknown" => Some(Unknown)
    "unsupported" => Some(Unsupported)
    "cancelled" => Some(Cancelled)
    "tool-error" => Some(ToolError)
    _ => None
  }
}

///|
pub fn[A, E] Outcome::is_success(self : Outcome[A, E]) -> Bool {
  match self {
    Success(_) => true
    _ => false
  }
}

///|
pub fn[A, E] Outcome::is_failure(self : Outcome[A, E]) -> Bool {
  match self {
    Failure(_) | FailureWithCleanup(_, _) => true
    _ => false
  }
}

///|
pub fn[A, E] Outcome::is_interrupted(self : Outcome[A, E]) -> Bool {
  match self {
    Interrupted(_) | InterruptedWithCleanup(_, _) => true
    _ => false
  }
}

///|
pub fn[A, E] Outcome::cancel_reason(self : Outcome[A, E]) -> CancelReason? {
  match self {
    Interrupted(r) | InterruptedWithCleanup(r, _) => Some(r)
    _ => None
  }
}

///|
pub fn[A, E] Outcome::is_defect(self : Outcome[A, E]) -> Bool {
  match self {
    Defect(_) => true
    _ => false
  }
}

///|
pub fn[A, E] Outcome::has_cleanup_failures(self : Outcome[A, E]) -> Bool {
  match self {
    FailureWithCleanup(_, fs) | InterruptedWithCleanup(_, fs) => !fs.is_empty()
    _ => false
  }
}

///|
/// Returns the primary domain error for BOTH `Failure(e)` and
/// `FailureWithCleanup(e, _)` so callers never lose the first failure.
pub fn[A, E] Outcome::primary_error(self : Outcome[A, E]) -> E? {
  match self {
    Failure(e) => Some(e)
    FailureWithCleanup(e, _) => Some(e)
    _ => None
  }
}

///|
pub fn[A, E] Outcome::cleanup_failures(
  self : Outcome[A, E],
) -> Array[CleanupFailure] {
  match self {
    FailureWithCleanup(_, fs) | InterruptedWithCleanup(_, fs) => fs.copy()
    _ => []
  }
}

///|
pub fn[A, B, E] Outcome::map(
  self : Outcome[A, E],
  f : (A) -> B,
) -> Outcome[B, E] {
  match self {
    Success(a) => Success(f(a))
    Failure(e) => Failure(e)
    Interrupted(r) => Interrupted(r)
    InterruptedWithCleanup(r, fs) => InterruptedWithCleanup(r, fs)
    Defect(d) => Defect(d)
    FailureWithCleanup(e, fs) => FailureWithCleanup(e, fs)
  }
}

///|
pub fn[A, E, F] Outcome::map_err(
  self : Outcome[A, E],
  f : (E) -> F,
) -> Outcome[A, F] {
  match self {
    Success(a) => Success(a)
    Failure(e) => Failure(f(e))
    Interrupted(r) => Interrupted(r)
    InterruptedWithCleanup(r, fs) => InterruptedWithCleanup(r, fs)
    Defect(d) => Defect(d)
    FailureWithCleanup(e, fs) => FailureWithCleanup(f(e), fs)
  }
}

///|
/// Combine cleanup failures with a primary outcome while strictly preserving
/// the first failure (never overwriting `Failure(e)` with a finalizer error)
/// and preserving BOTH cancellation AND cleanup failures (`InterruptedWithCleanup`).
pub fn[A, E] Outcome::attach_cleanup_failures(
  self : Outcome[A, E],
  cleanup_failures : Array[CleanupFailure],
  location? : String = "bracket_protected",
) -> Outcome[A, E] {
  if cleanup_failures.is_empty() {
    return self
  }
  match self {
    Failure(e) => FailureWithCleanup(e, cleanup_failures.copy())
    FailureWithCleanup(e, existing) => {
      let merged = existing.copy()
      for item in cleanup_failures {
        merged.push(item)
      }
      FailureWithCleanup(e, merged)
    }
    Interrupted(reason) =>
      InterruptedWithCleanup(reason, cleanup_failures.copy())
    InterruptedWithCleanup(reason, existing) => {
      let merged = existing.copy()
      for item in cleanup_failures {
        merged.push(item)
      }
      InterruptedWithCleanup(reason, merged)
    }
    Defect(d) => {
      let summary = format_cleanup_summary(cleanup_failures)
      Defect({
        message: "\{d.message}; cleanup failures: \{summary}",
        location: d.location,
      })
    }
    Success(_) => {
      let summary = format_cleanup_summary(cleanup_failures)
      Defect({
        message: "cleanup failed after primary success: \{summary}",
        location,
      })
    }
  }
}

///|
fn format_cleanup_summary(failures : Array[CleanupFailure]) -> String {
  let sb = StringBuilder()
  for i in 0..<failures.length() {
    if i > 0 {
      sb.write_string(", ")
    }
    let f = failures[i]
    sb.write_string(f.resource)
    sb.write_string(":")
    sb.write_string(f.message)
    if f.timed_out {
      sb.write_string("(timed_out)")
    }
  }
  sb.to_string()
}
