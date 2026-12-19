///|
/// Exact 10-state evidence status vocabulary (Architecture Sec 8, CONTRACTS.md Sec 3).
/// No process may ever turn one status into a stronger one.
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
/// Policy and integrity errors raised by evidence verification.
#derive(Eq, Debug)
pub(all) enum EvidenceError {
  InvalidStatus(String)
  InvalidSchema(String)
  StatusUpgradeForbidden(from~ : EvidenceStatus, to~ : EvidenceStatus)
  SubjectCandidateMismatch(expected~ : String, actual~ : String)
  SubjectClosureMismatch(expected~ : String, actual~ : String)
  EvidenceIdMismatch(expected~ : String, actual~ : String)
  CacheReuseMismatch(field~ : String, expected~ : String, actual~ : String)
  SchemaValidationFailed(String)
  RecordNotFound(String)
  AttestationError(String)
}

///|
/// Policy requirement specifying which evidence statuses satisfy an obligation.
#derive(Eq, Debug)
pub(all) enum ObligationRequirement {
  /// Strictest gate: accepts ONLY `Proved` (never `Passed`, never `Timeout`, etc.).
  RequireProved
  /// Standard gate: accepts `Passed` or `Proved` (never inconclusive or failing statuses).
  RequirePassedOrProved
  /// Accepts ONLY `Passed`.
  RequirePassed
}

///|
/// Canonical wire string for EvidenceStatus.
pub fn EvidenceStatus::as_str(self : EvidenceStatus) -> String {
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
/// Parse canonical wire string strictly; rejects any unknown value.
pub fn EvidenceStatus::parse(s : String) -> Result[EvidenceStatus, EvidenceError] {
  match s {
    "proved" => Ok(Proved)
    "passed" => Ok(Passed)
    "failed" => Ok(Failed)
    "disproved" => Ok(Disproved)
    "counterexample" => Ok(Counterexample)
    "timeout" => Ok(Timeout)
    "unknown" => Ok(Unknown)
    "unsupported" => Ok(Unsupported)
    "cancelled" => Ok(Cancelled)
    "tool-error" => Ok(ToolError)
    _ => Err(InvalidStatus(s))
  }
}

///|
/// All 10 status variants in canonical order.
pub fn all_statuses() -> Array[EvidenceStatus] {
  [
    Proved,
    Passed,
    Failed,
    Disproved,
    Counterexample,
    Timeout,
    Unknown,
    Unsupported,
    Cancelled,
    ToolError,
  ]
}

///|
/// Strength rank used to enforce the strict no-upgrade invariant.
/// Positive verdicts > inconclusive non-verdicts > failures > formal refutations.
pub fn EvidenceStatus::strength_rank(self : EvidenceStatus) -> Int {
  match self {
    Proved => 100
    Passed => 80
    Unknown | Unsupported | Timeout | Cancelled | ToolError => 40
    Failed => 20
    Disproved | Counterexample => 10
  }
}

///|
/// True iff this status is a positive acceptance verdict (`Proved` or `Passed`),
/// delegated directly to the dual-prelude proved kernel `@proofs.q01_verdict_is_passing`.
pub fn EvidenceStatus::is_positive(self : EvidenceStatus) -> Bool {
  @proofs.q01_verdict_is_passing(self.code())
}

///|
/// True iff this status is a deterministic verdict determined solely by
/// (obligation, closure_digest, toolchain_digest, flags) and eligible for cache serving.
/// Timeouts, tool-errors, cancelled, unknown, and unsupported are NEVER served from cache.
/// Delegated directly to the dual-prelude proved kernel `@proofs.q01_verdict_is_cache_servable`.
pub fn EvidenceStatus::is_cache_servable(self : EvidenceStatus) -> Bool {
  @proofs.q01_verdict_is_cache_servable(self.code())
}

///|
/// Enforce the Architecture Sec 8 No-Upgrade Invariant via `@proofs.q01_verdict_no_upgrade`.
/// Rejects ANY transition that strengthens a status:
/// - e.g. Timeout -> Passed, Passed -> Proved, Failed -> Passed, Unknown -> Passed,
///   Unsupported -> Passed, Cancelled -> Passed, ToolError -> Passed,
///   Disproved -> Failed/Unknown/Passed, Counterexample -> Failed/Unknown/Passed.
/// Only identical status (from == to) or strictly weakening / lateral non-positive
/// audit transitions are permitted; promotion to Passed or Proved is always rejected.
pub fn verify_no_upgrade(
  from : EvidenceStatus,
  to : EvidenceStatus,
) -> Result[Unit, EvidenceError] {
  if @proofs.q01_verdict_no_upgrade(from.code(), to.code()) {
    Ok(())
  } else {
    Err(StatusUpgradeForbidden(from~, to~))
  }
}

///|
/// Policy check: determines whether a recorded status satisfies an obligation requirement.
/// Never upgrades: Timeout, ToolError, Cancelled, Unknown, Unsupported, Failed, Disproved,
/// and Counterexample NEVER satisfy any acceptance requirement; Passed NEVER satisfies RequireProved.
pub fn ObligationRequirement::is_satisfied_by(
  self : ObligationRequirement,
  status : EvidenceStatus,
) -> Bool {
  match self {
    RequireProved =>
      match status {
        Proved => true
        _ => false
      }
    RequirePassedOrProved =>
      match status {
        Proved | Passed => true
        _ => false
      }
    RequirePassed =>
      match status {
        Passed => true
        _ => false
      }
  }
}
